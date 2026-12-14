// CaptureFlow.swift
// 「今日を撮る」から開く流れ。タグ → 撮影 → 撮影後 を1つの入れ物で動かす(Step の持ち主はここだけ)。
// 撮影の前に、撮影画面へ直接飛ばさない(入口はかならずタグ画面)。
//
// つながる動き(9章)
// ③ タグ → 撮影:プレビュー帯のコピーが、そのままファインダーの大きさにひろがる
// ⑤ 撮る瞬間(v18.2):ブリンク → フラッシュ → ミルク色のチェキ → 0.78秒でホームへ引きつぎ、物干しへ とぶ(ShotLanding.swift)
// 動きの途中のタップは無視する(navBusy)。戻る・閉じるは、いつでもすぐ反応する。
// 画面を閉じたら(onDisappear)、かならずカメラを止める(緑の点が消える)。

import SwiftUI
import UIKit
import os

struct CaptureFlow: View {
    enum Step {
        case tags
        case capture
    }

    /// タグの画面・撮影画面の「戻る」(Home に戻る)
    var onCancel: () -> Void = {}
    /// 撮影後の動きが終わった。撮った写真(日付スタンプは焼きつけない)・タグ(# なし 0〜2個)・
    /// 場所(市区町村。取れなければ nil)・その日の何こめか(1〜3)
    /// 呼ばれるのは1回だけ。アバターに届いた瞬間(途中で閉じても・背面でも、かならず1回)。ここで保存する。画面はまだ閉じない
    var onFinish: (_ photo: UIImage, _ tags: [String], _ place: String?, _ shotIndex: Int) -> Void = { _, _, _, _ in }
    /// v18.2:撮ったチェキを、ホームへ引きつぐ(0.78秒。ここから先はホームが物干しへ とばす)
    var onShot: (ShotHandOff) -> Void = { _ in }
    /// 撮れなかった(写真が返らなかった)
    var onCaptureFailed: () -> Void = {}
    /// v20:録った動画(1秒以上)。保存だけ行う
    var onFinishVideo: (_ video: RecordedVideo, _ tags: [String], _ place: String?, _ shotIndex: Int) -> Void = { _, _, _, _ in }
    /// テスト(計測)用:はじめから 撮影画面で ひらく
    var startsAtCapture = false

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: Step = .tags
    @StateObject private var camera = CaptureCameraModel()
    @StateObject private var placeProvider = CapturePlaceProvider()
    @State private var haptics = ExposureHaptics()

    /// タグ画面で選んでいるタグ(その日の下書き。2こめ以降も最初から選ばれている)
    @State private var tags: [String] = []
    @State private var draftLoaded = false
    /// この1枚に付けるタグ(「つけずに撮る」なら空)
    @State private var shotTags: [String] = []
    /// v22 L-4:この1枚の 1曲(撮影画面の ピル)
    @State private var shotMusic: MusicPick?
    @State private var isRestTime = false

    // ③ カード → ファインダー
    @State private var cardFrame: CGRect = .zero
    @State private var isLeavingTags = false
    @State private var expandCopy = false
    @State private var expanded = false
    @State private var copyOpacity: Double = 1
    @State private var playsCaptureEntrance = false
    /// 動きの途中のタップを無視する
    @State private var navBusy = false
    @State private var transitionToken = UUID()
    /// 戻る・閉じるは 1回だけ(連打を 無視)
    @State private var cancelled = false

    // 撮ったあと(ブリンク → フラッシュ → ミルク色のチェキ)
    @State private var shotStart: Date?
    @State private var shotIsVideo: (Bool, Double?) = (false, nil)
    /// v20:写真 / 動画
    @State private var mode: CaptureMode = .photo
    /// S118M:この 撮影画面が First Take(今日の 最初の 1枚)か。撮影画面に 入る 時に 決め、撮った 後の 動きの 間も かえない
    @State private var firstTake = false

    /// のこりは FilmCounter だけを見る(シャッターが切れた瞬間に減る。ホームの「のこり」と同じ数)
    private let film = FilmCounter.shared
    private var left: Int { film.remaining }
    private var colors: CaptureColors { .for(palette) }

    var body: some View {
        GeometryReader { proxy in
            let layout = CaptureLayout.fullScreen(size: proxy.size, insets: proxy.safeAreaInsets)
            ZStack {
                if isRestTime {
                    restView
                } else {
                    content(layout)
                }
            }
        }
        .onAppear(perform: appear)
        .onDisappear {
            transitionToken = UUID()
            if shotStart != nil {
                // 撮影の途中なら、写真が返ってから止める(保存は写真が返った時点で1回)
                camera.stopWhenIdle()
            } else {
                camera.stop()
            }
            haptics.tearDown()
        }
        .onChange(of: tags) { _, newValue in
            if draftLoaded { TagDraft.save(newValue) }
        }
        #if DEBUG
        // 計測の テストから、ボタンを 押したのと 同じ 処理を 呼ぶ
        .onReceive(NotificationCenter.default.publisher(for: BackTiming.benchChip)) { _ in backToTags() }
        .onReceive(NotificationCenter.default.publisher(for: BackTiming.benchBack)) { _ in cancel() }
        #endif
    }

    @ViewBuilder
    private func content(_ layout: CaptureLayout) -> some View {
        switch step {
        case .tags:
            TagScreenV134(
                left: left,
                tags: $tags,
                placeProvider: placeProvider,
                onClose: cancel,
                onStart: { withTags in goCapture(withTags: withTags, layout: layout) }
            )
            .transition(.opacity)
        case .capture:
            ZStack {
                CaptureScreenV21(
                    camera: camera,
                    layout: layout,
                    tags: shotTags,
                    place: placeProvider.placeName,
                    left: left,
                    musicTitle: shotMusic?.shortTitle,
                    playsEntrance: playsCaptureEntrance,
                    firstTake: firstTake,
                    mode: $mode,
                    onBack: backToTags,
                    onEditTags: backToTags,
                    onPhoto: { source in shutter(layout: layout, source: source) },
                    onRecorded: { video in recorded(video, layout: layout) }
                )
                .allowsHitTesting(step == .capture && shotStart == nil)
                if expandCopy {
                    cardCopy(layout)
                }
                if let shotStart {
                    ShotSequenceOverlay(
                        start: shotStart,
                        finder: layout.finder,
                        center: CGPoint(x: layout.finder.midX, y: layout.finder.midY),
                        isVideo: shotIsVideo.0,
                        duration: shotIsVideo.1,
                        flashOn: false,
                        reduceMotion: reduceMotion
                    )
                }
            }
            .transition(.opacity)
        }
        if step == .tags && expandCopy {
            cardCopy(layout)
        }
    }

    /// ひろがるカードのコピー(画面の最上位。もとのカードは動かさない)
    private func cardCopy(_ layout: CaptureLayout) -> some View {
        let rect = expanded ? layout.finder : cardFrame
        return TagCardFace(place: placeProvider.placeName, tags: shotTags)
        .frame(width: rect.width, height: rect.height)
        .clipShape(RoundedRectangle(cornerRadius: expanded ? 28 : 30, style: .continuous))
        .position(x: rect.midX, y: rect.midY)
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .ignoresSafeArea()
        .opacity(copyOpacity)
        .allowsHitTesting(false)
    }

    private var restView: some View {
        ZStack(alignment: .topLeading) {
            TagScreenBackground().ignoresSafeArea()
            VStack(spacing: 10) {
                Text("おやすみの時間")
                    .font(CaptureFont.heading(26))
                Text("9:00になると、また撮れます")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(hex: "9A9AA2"))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button(action: cancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(.white.opacity(0.1)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(.ltPlain)
            .accessibilityLabel("閉じる")
            .padding(.leading, 18)
            .padding(.top, 7)
        }
        .preferredColorScheme(.dark)
    }

    // MARK: 流れ

    private func appear() {
        haptics.prepare()
        if startsAtCapture, step == .tags {
            shotTags = tags
            enterFirstTakeIfNeeded()
            camera.start()
            step = .capture
        }
        if CaptureClock.isRestTime() {
            isRestTime = true
            haptics.playSoftDouble()
            return
        }
        // 下書きの読み込み・場所の取得は、画面を出したあとに行う
        DispatchQueue.main.async {
            if !draftLoaded {
                tags = TagDraft.load()
                draftLoaded = true
            }
            placeProvider.request()
        }
    }

    /// 「撮影へ」「つけずに撮る」:カードがファインダーにひろがって、撮影画面へ(約1.0秒)
    private func goCapture(withTags: Bool, layout: CaptureLayout) {
        guard !navBusy, step == .tags else { return }
        if CaptureClock.isRestTime() {
            isRestTime = true
            haptics.playSoftDouble()
            return
        }
        guard left > 0 else {
            haptics.playSoftDouble()
            return
        }
        navBusy = true
        enterFirstTakeIfNeeded()
        shotTags = withTags ? tags : []
        shotMusic = MusicDraft.load()
        camera.useBackCameraIfNeeded()
        camera.start()   // 映像が早く来るよう、ひろがり始めに起動する(sessionQueue で)

        let token = UUID()
        transitionToken = token
        func after(_ seconds: Double, _ work: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                guard transitionToken == token else { return }
                work()
            }
        }

        if reduceMotion || cardFrame == .zero {
            // ひろがらず、クロスフェード(250ms)
            playsCaptureEntrance = false
            withAnimation(.easeInOut(duration: 0.25)) { step = .capture }
            after(0.25) { navBusy = false }
            return
        }

        playsCaptureEntrance = true
        copyOpacity = 1
        expanded = false
        expandCopy = true
        isLeavingTags = true
        DispatchQueue.main.async {
            withAnimation(FlowMotion.io(0.56)) { expanded = true }
        }
        after(0.52) {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { step = .capture }
        }
        after(0.7) {
            withAnimation(.easeOut(duration: 0.32)) { copyOpacity = 0 }
        }
        after(1.02) {
            expandCopy = false
            expanded = false
            isLeavingTags = false
            navBusy = false
        }
        // ウォッチドッグ:1.3秒たっても 切りかえが おわっていなければ、撮影画面へ 強制的に そろえる
        after(1.3) {
            guard navBusy || isLeavingTags || expandCopy else { return }
            resetTransition()
            step = .capture
        }
    }

    /// 進行中の 切りかえを ぜんぶ 取り消す(のこった タイマーは token で 止まる)。
    /// I(v22):これをしないと、撮影へ ひろがる途中で タグ画面へ もどったとき、のこったタイマーが
    /// あとから step = .capture にしたり、もどったタグ画面が「去る途中」(透明・タップ無視)のまま のこる
    private func resetTransition() {
        transitionToken = UUID()
        isLeavingTags = false
        expandCopy = false
        expanded = false
        copyOpacity = 1
        navBusy = false
    }

    /// 長押しが 1.0 になった / 音量ボタン2回 / VoiceOver の操作。
    /// 撮った写真は一度も見せない:ブリンク → フラッシュ → ミルク色のチェキに入れかえ、0.78秒でホームへ引きつぐ。
    /// 保存は、写真が返った時点で1回だけ(見せる動きとは つなげない)
    private func shutter(layout: CaptureLayout, source: ShutterSource) {
        guard step == .capture, shotStart == nil else { return }
        // シャッターが切れた瞬間に、のこりを1つ減らす(保存・アップロードの成否は関係ない)
        guard film.consume(captureID: UUID(), source: source == .volume ? "volume" : "screen") else {
            Haptics.play(.warn)
            return
        }
        // 段階38:ここから 物干しに とまるまで、焼く ・ 保存は 待つ(ShotMotionGate。保存は かならず あとで 1回)
        CaptureSignpost.shutter()       // 計測の 起点(DEBUG の [AfterShot] ログ ・ Instruments の signpost)
        ShotMotionGate.shared.begin()
        transitionToken = UUID()
        expandCopy = false
        let number = max(1, min(FilmRoll.shotsPerDay, film.used))   // 何こめか(この1枚の番号は変えない)
        let tags = shotTags
        let places = placeProvider
        let finish = onFinish
        let failed = onCaptureFailed
        let camera = camera
        camera.takePhoto { shot in
            if let shot {
                ShotEncoder.prepare(shot.full, sourceData: shot.sourceData)   // 保存の重い処理を 予約(焼くのは 動きが おわってから)
                finish(shot.full, tags, places.placeName, number)
            } else {
                failed()
            }
            camera.stopWhenIdle()
        }
        Haptics.play(.shutter)
        shotStart = Date()
        // S118M:First Take は フィルムの 巻き上げ(カチ カチ カチ → トン)。ふつうは ポン
        if firstTake { FirstTakeHapticsS118.wind() } else { DispatchQueue.main.asyncAfter(deadline: .now() + ShotTiming.pop) { Haptics.play(.pop) } }
        let finder = layout.finder
        let rect = CGRect(x: finder.midX - ShotTiming.chekiSize.width / 2, y: finder.midY - ShotTiming.chekiSize.height / 2,
                          width: ShotTiming.chekiSize.width, height: ShotTiming.chekiSize.height)
        let handOff = onShot
        DispatchQueue.main.asyncAfter(deadline: .now() + ShotTiming.handOff) {
            handOff(ShotHandOff(rect: rect, index: number - 1, isVideo: false, duration: nil))
        }
    }

    /// S118M:今日 まだ 撮って いなければ First Take(暗い ファインダー ・ 写真 だけ)
    private func enterFirstTakeIfNeeded() {
        firstTake = FirstTakeRulesS118.isFirstTakeMode(used: film.used, remaining: film.remaining)
        #if DEBUG
        if let forced = UserDefaults.standard.object(forKey: "debugFirstTake") as? Bool { firstTake = forced }      // 見本どり(-debugFirstTake YES / NO)
        #endif
        if firstTake { mode = .photo }
    }

    /// タグのカプセルをタップ:タグ画面へもどる(なおす)
    /// v22 A:画面を 先に 出す(時間差の 登場は しない・キーボードは そのあと)。2回目からは 無視
    private func backToTags() {
        guard shotStart == nil, step == .capture else { return }
        BackTiming.begin(.chipToTags)
        resetTransition()
        withAnimation(.easeOut(duration: Self.backFade)) { step = .tags }
        BackTiming.mark("③切り替えの開始", on: .chipToTags)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.backFade) { BackTiming.mark("⑦動きが終わる(全部見える)", on: .chipToTags) }
    }

    /// 撮影画面 → タグ画面の クロスフェード
    static let backFade = 0.2

    /// v20:録った動画(1秒以上)。保存は今すぐ(見せる動きとは つなげない)。見た目は穴あきのミルク色のチェキで、ホームへ
    private func recorded(_ video: RecordedVideo, layout: CaptureLayout) {
        guard shotStart == nil else { return }
        // 止めた瞬間(1秒以上)に、のこりを1つ減らす
        guard film.consume(captureID: UUID(), source: "movie") else {
            Haptics.play(.warn)
            try? FileManager.default.removeItem(at: video.url)
            return
        }
        let number = max(1, min(FilmRoll.shotsPerDay, film.used))
        ShotMotionGate.shared.begin()   // 段階38:SwiftData への 保存は 動きの あと
        onFinishVideo(video, shotTags, placeProvider.placeName, number)
        shotIsVideo = (true, video.duration)
        shotStart = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + ShotTiming.pop) { Haptics.play(.pop) }
        let finder = layout.finder
        let rect = CGRect(x: finder.midX - ShotTiming.chekiSize.width / 2, y: finder.midY - ShotTiming.chekiSize.height / 2,
                          width: ShotTiming.chekiSize.width, height: ShotTiming.chekiSize.height)
        let handOff = onShot
        DispatchQueue.main.asyncAfter(deadline: .now() + ShotTiming.handOff) {
            handOff(ShotHandOff(rect: rect, index: number - 1, isVideo: true, duration: video.duration))
        }
    }

    /// 戻る・閉じる:動きの途中でも、すぐやめて Home へ
    private func cancel() {
        guard !cancelled else { return }
        cancelled = true
        BackTiming.begin(.backToHome)
        resetTransition()
        camera.stop(onStopped: { BackTiming.mark("②カメラの停止(終わり)", on: .backToHome) })
        BackTiming.mark("②カメラの停止(たのんだ)", on: .backToHome)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        BackTiming.mark("④ホームへ知らせた", on: .backToHome)
        onCancel()
    }
}

// MARK: - 戻るの 計測(v22 A)

/// 撮影画面から 戻るときの 時間を、段階ごとに はかる。
/// os_signpost(Instruments の Points of Interest)と、コンソールの 1行(`[BackTiming]`)に 出す。
/// 「タグの カプセル → タグ画面」と「「<」→ ホーム」の 2つ。
enum BackTiming {
    enum Path: String, Sendable {
        case chipToTags = "タグのカプセル→タグ画面"
        case backToHome = "「<」→ホーム"
        /// 段階67(B8):Home の 撮る → タグ画面(次の 画面の 最初の コマ ・ キーボード)
        case homeToTags = "Home→タグ画面"
    }

    struct Mark: Equatable, Sendable {
        let stage: String
        let ms: Double
    }

    #if DEBUG
    static let benchChip = Notification.Name("BackTiming.benchChip")
    static let benchBack = Notification.Name("BackTiming.benchBack")
    #endif

    private static let lock = NSLock()
    nonisolated(unsafe) private static var path: Path?
    nonisolated(unsafe) private static var start: CFAbsoluteTime = 0
    nonisolated(unsafe) private static var marks: [Mark] = []
    private static let osLog = OSLog(subsystem: "jp.shotoku.later", category: .pointsOfInterest)
    private static let logger = Logger(subsystem: "jp.shotoku.later", category: "BackTiming")

    /// ボタンを 押した 瞬間
    static func begin(_ newPath: Path) {
        lock.lock()
        path = newPath
        start = CFAbsoluteTimeGetCurrent()
        marks = [Mark(stage: "①タップ", ms: 0)]
        lock.unlock()
        os_signpost(.event, log: osLog, name: "BackTiming", "%{public}s ①タップ", newPath.rawValue)
        #if DEBUG
        NotificationCenter.default.post(name: changed, object: nil)
        #endif
        if newPath == .homeToTags { watchKeyboard() }
    }

    /// 段階67(B8):キーボードが 出きった 時を 1回 だけ 記録(Home → タグ画面)
    nonisolated(unsafe) private static var keyboardObserver: NSObjectProtocol?
    private static func watchKeyboard() {
        if let old = keyboardObserver { NotificationCenter.default.removeObserver(old) }
        keyboardObserver = NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                mark("③キーボードが出た", on: .homeToTags)
                if let o = keyboardObserver { NotificationCenter.default.removeObserver(o); keyboardObserver = nil }
            }
        }
    }

    /// 段階を 記録(どのスレッドからでも よい)。その 道すじの 計測中で なければ 何もしない
    static func mark(_ stage: String, on expected: Path? = nil) {
        lock.lock()
        guard let current = path, expected == nil || expected == current else { lock.unlock(); return }
        let ms = (CFAbsoluteTimeGetCurrent() - start) * 1000
        // 1つの 計測は 3秒まで。同じ 段階は 1回だけ(あとから 来た キーボードなどを まぜない)
        guard ms < 3000, !marks.contains(where: { $0.stage == stage }) else { lock.unlock(); return }
        marks.append(Mark(stage: stage, ms: ms))
        lock.unlock()
        os_signpost(.event, log: osLog, name: "BackTiming", "%{public}s %{public}s", current.rawValue, stage)
        logger.notice("[BackTiming] \(current.rawValue, privacy: .public) \(stage, privacy: .public): \(ms, format: .fixed(precision: 1), privacy: .public)ms")
        #if DEBUG
        DispatchQueue.main.async { NotificationCenter.default.post(name: changed, object: nil) }
        #endif
    }

    /// テスト・報告用:いまの 計測の 段階
    static func snapshot() -> (path: Path?, marks: [Mark]) {
        lock.lock(); defer { lock.unlock() }
        return (path, marks)
    }

    #if DEBUG
    /// 段階67:段階が ふえた(UI テストの 読み口 BackTimingProbeS67 が 読みなおす)
    static let changed = Notification.Name("BackTiming.changed")
    /// 「Home→タグ画面|①タップ=0|②…=12.3」の 1行
    static func summary() -> String {
        let s = snapshot()
        return ([s.path?.rawValue ?? "-"] + s.marks.map { "\($0.stage)=\(String(format: "%.0f", $0.ms))" }).joined(separator: "|")
    }
    #endif
}

#if DEBUG
/// 段階67(B8):UI テストが アプリの 中の 計測(BackTiming)を 読む 口。`-debugTimingProbe YES` の 時 だけ 置く。
/// 画面には 何も 出さない(2pt の 透明 ・ 押せない)。XCUITest の タップは アプリが 落ちつく まで 待つ ので、外からは 切りかえの 途中が 測れない
struct BackTimingProbeS67: View {
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "debugTimingProbe") }
    @State private var text = BackTiming.summary()
    var body: some View {
        Color.clear.frame(width: 2, height: 2)
            .accessibilityElement()
            .accessibilityIdentifier("debug.timing")
            .accessibilityLabel(text)
            .allowsHitTesting(false)
            .onReceive(NotificationCenter.default.publisher(for: BackTiming.changed)) { _ in text = BackTiming.summary() }
    }
}
#endif

/// 次に 画面が 描かれた 瞬間に 1回だけ 呼ぶ(CADisplayLink)
@MainActor
final class NextFrame: NSObject {
    private var link: CADisplayLink?
    private var work: (() -> Void)?
    private static var alive: Set<NextFrame> = []

    static func after(_ work: @escaping () -> Void) {
        let probe = NextFrame()
        probe.work = work
        let link = CADisplayLink(target: probe, selector: #selector(fire))
        probe.link = link
        alive.insert(probe)
        link.add(to: .main, forMode: .common)
    }

    @objc private func fire() {
        link?.invalidate()
        link = nil
        work?()
        work = nil
        NextFrame.alive.remove(self)
    }
}
