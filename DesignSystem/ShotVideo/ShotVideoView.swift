import SwiftUI
import AVFoundation
import UIKit
internal import Combine

// 段階40:動画を 動画として 見せる 共通の 部品。写真(ポスター)の 上に 重ねて 使う。
//  ・絵は AVPlayerLayer だけ(押せない)。押せるのは 右下の スピーカー(44pt)と、視差効果を減らす の 時の ▶ だけ
//    → 下の 写真の タップ(めくる ・ ひらく)を じゃま しない
//  ・最初の 1コマが 出せる ように なったら ふわっと 出す(opacity だけ)。それまでは 下の ポスター
//  ・流す / 止める は ShotVideoCenter が 決める(同時に 1本 ・ 見えない ・ 裏 ・ シートの 下 では 止める)
//  考え方は PausesWhenHidden(見えて いる 時 だけ 動かす)と 同じ

/// 呼ぶ 側が「この 下の 動画は 止めて」と 伝える 印(ストーリーなどを 重ねて 出して いる 間)
private struct ShotVideoCoveredKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var shotVideoCovered: Bool { get { self[ShotVideoCoveredKey.self] } set { self[ShotVideoCoveredKey.self] = newValue } }
}

struct ShotVideoView: View {
    let source: ShotVideoSource
    /// false = 1回 流して 止まる(ストーリー)
    var loops = true
    /// 呼ぶ 側の 都合で 止める(ストーリーを おさえて いる 間 など)
    var paused = false
    var showsSoundButton = true
    /// スピーカーの 位置(右下から)。ほかの 部品と 重ねない ために ずらす
    var controlPadding = EdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 6)
    /// 段階91:音あり で はじめる(大きく ひらいた 時に フィードの 音の 状態を 引きつぐ)
    var startsWithSound = false
    var onEnded: (() -> Void)? = nil

    var body: some View {
        ShotVideoPlayerView(source: source, loops: loops, paused: paused, showsSoundButton: showsSoundButton, controlPadding: controlPadding, startsWithSound: startsWithSound, onEnded: onEnded)
            .id(source.identity)          // 1本 ごとに 作りなおす(前の 動画の 絵を のこさない)
    }
}

private struct ShotVideoPlayerView: View {
    let source: ShotVideoSource
    let loops: Bool
    let paused: Bool
    let showsSoundButton: Bool
    let controlPadding: EdgeInsets
    let startsWithSound: Bool
    let onEnded: (() -> Void)?

    @StateObject private var model = ShotVideoPlayerModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.homeCoveredV169) private var homeCovered
    @Environment(\.shotVideoCovered) private var covered

    private var gateKey: [Bool] { [scenePhase == .active, reduceMotion, homeCovered || covered, paused] }

    var body: some View {
        ShotVideoLayer(model: model)
            .opacity(model.ready ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: model.ready)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay {
                if reduceMotion && !model.userStarted {
                    Button { LTHaptics.play(.tap); model.startByUser() } label: {
                        Image(systemName: "play.fill").font(LTFont.fixed(22, weight: .bold)).foregroundStyle(LTColor.ink)
                            .frame(width: 60, height: 60).background(Color.black.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(.ltPlain)
                    .accessibilityLabel(LTCopy.videoPlayA11y)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if showsSoundButton, model.active, model.ready, !model.recording {
                    Button { LTHaptics.play(.tap); model.toggleSound() } label: {
                        Image(systemName: model.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink)
                            .frame(width: 30, height: 30).background(Color.black.opacity(0.5), in: Circle())
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.ltPlain)
                    .padding(controlPadding)
                    .transition(.opacity)
                    .accessibilityLabel(model.soundOn ? LTCopy.videoSoundOffA11y : LTCopy.videoSoundOnA11y)
                    .accessibilityIdentifier("video.sound")
                }
            }
            .onAppear {
                model.configure(source: source, loops: loops, onEnded: onEnded)
                if startsWithSound { model.wantsSound = true }
                sync()
                model.appear()
            }
            .onDisappear { model.disappear() }
            .onChange(of: gateKey) { sync() }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { _ in ShotVideoCenter.shared.setNeedsUpdate() }
    }

    private func sync() {
        model.gate.sceneActive = scenePhase == .active
        model.gate.reduceMotion = reduceMotion
        model.gate.covered = homeCovered || covered
        model.gate.paused = paused
        ShotVideoCenter.shared.setNeedsUpdate()
    }
}

extension ShotVideoSource {
    /// 作りなおしの 目じるし
    var identity: String {
        switch origin {
        case .local(let u): return "\(id)|l|\(u.lastPathComponent)"
        case .remote(let s, _): return "\(id)|r|\(s)"         // URL(10分で かわる)では 作りなおさない
        case .fetch: return "\(id)|f"
        }
    }
}

// MARK: - 音

@MainActor
enum ShotVideoAudio {
    /// 録画中(カメラが 録音の ために .playAndRecord に して いる)
    static var recording: Bool { ShotVideoRules.isRecording(category: AVAudioSession.sharedInstance().category) }
    private static var soundActive = false

    static func apply(soundOn: Bool) {
        let s = AVAudioSession.sharedInstance()
        switch ShotVideoRules.audioMode(soundOn: soundOn, recording: recording, current: s.category) {
        case .leave: break
        case .ambient: try? s.setCategory(.ambient)
        case .playback:
            try? s.setCategory(.playback, mode: .moviePlayback)
            try? s.setActive(true)
            soundActive = true
        }
    }

    /// 音を 止めた:ほかの アプリの 音を もどす(録画中は さわらない)
    static func endSound() {
        guard soundActive else { return }
        soundActive = false
        guard !recording else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setActive(false, options: .notifyOthersOnDeactivation)
        try? s.setCategory(.ambient)
    }
}

// MARK: - 1本の 再生

@MainActor
final class ShotVideoPlayerModel: ObservableObject {
    private static var counter = 0
    let token: Int
    var order = 0
    @Published private(set) var ready = false
    @Published private(set) var active = false
    @Published private(set) var soundOn = false
    @Published private(set) var userStarted = false
    @Published private(set) var recording = false
    var gate = ShotVideoRules.Gate(visibleFraction: 0, sceneActive: true, covered: false, reduceMotion: false, userStarted: false)
    weak var host: ShotVideoHostView?
    /// 段階91:流れ はじめたら 音を 出す(大きく ひらいた 時)
    var wantsSound = false

    private var source: ShotVideoSource?
    private var loops = true
    private var onEnded: (() -> Void)?
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var endObserver: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?

    init() {
        Self.counter += 1
        token = Self.counter
    }

    func configure(source: ShotVideoSource, loops: Bool, onEnded: (() -> Void)?) {
        self.source = source; self.loops = loops; self.onEnded = onEnded
    }

    func attach(_ h: ShotVideoHostView) {
        host = h
        if h.playerLayer.player !== player { h.playerLayer.player = player }
        h.onReady = { [weak self] r in
            guard let self else { return }
            self.ready = r && self.player != nil
        }
    }

    func appear() { ShotVideoCenter.shared.register(self) }

    func disappear() {
        ShotVideoCenter.shared.unregister(self)
        setActive(false)
        teardown()
    }

    func startByUser() {
        userStarted = true
        gate.userStarted = true
        ShotVideoCenter.shared.setNeedsUpdate()
    }

    /// ShotVideoCenter が 呼ぶ:流す / 止める
    func setActive(_ on: Bool) {
        guard on != active else { return }
        active = on
        if on { start() } else { pause() }
    }

    func setRecording(_ r: Bool) {
        if recording != r { recording = r }
        if r, soundOn { soundOn = false; player?.isMuted = true; ShotVideoAudio.endSound() }
    }

    func toggleSound() {
        guard active, ShotVideoRules.soundAllowed(recording: ShotVideoAudio.recording) else { return }
        soundOn.toggle()
        ShotVideoCenter.shared.soundSourceID = soundOn ? source?.id : nil
        if soundOn {
            MusicPlayback.shared.stop()          // 段階91:動画の 音と 曲(レコード)は 同時に 流さない
            ShotVideoAudio.apply(soundOn: true)
            player?.isMuted = false
            player?.preventsDisplaySleepDuringVideoPlayback = true
        } else {
            player?.isMuted = true
            player?.preventsDisplaySleepDuringVideoPlayback = false
            player?.pause()                  // 流した まま では セッションを 止められない
            ShotVideoAudio.endSound()
            if active { player?.play() }
        }
    }

    private func start() {
        if let player { ShotVideoAudio.apply(soundOn: soundOn); player.play(); applyWantedSound(); return }
        guard loadTask == nil, let source else { return }
        loadTask = Task { [weak self] in
            let url = await source.resolve()
            guard let self, !Task.isCancelled else { return }
            self.loadTask = nil
            guard let url, self.source == source, self.player == nil else { return }
            self.makePlayer(url)
            if self.active { self.player?.play(); self.applyWantedSound() }
        }
    }

    private func applyWantedSound() {
        guard wantsSound, !soundOn else { return }
        wantsSound = false
        toggleSound()
    }

    /// 段階91:曲(レコード)を 流す 時:音を 出して いる 動画を 消音に もどす(流す の は そのまま)
    func muteForMusic() {
        guard soundOn else { return }
        soundOn = false
        ShotVideoCenter.shared.soundSourceID = nil
        player?.isMuted = true
        player?.preventsDisplaySleepDuringVideoPlayback = false
    }

    private func makePlayer(_ url: URL) {
        ShotVideoAudio.apply(soundOn: false)         // 消音の 間は .ambient(ほかの アプリの 音楽を 止めない)
        let item = AVPlayerItem(url: url)
        let q = AVQueuePlayer()
        q.isMuted = true
        q.preventsDisplaySleepDuringVideoPlayback = false
        if loops {
            looper = AVPlayerLooper(player: q, templateItem: item)
        } else {
            q.insert(item, after: nil)
            endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onEnded?() }
            }
        }
        player = q
        host?.playerLayer.player = q
    }

    private func pause() {
        player?.pause()
        if soundOn {
            soundOn = false
            player?.isMuted = true
            ShotVideoAudio.endSound()
        }
    }

    private func teardown() {
        loadTask?.cancel(); loadTask = nil
        player?.pause()
        looper?.disableLooping(); looper = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player = nil
        host?.playerLayer.player = nil
        ready = false
        if soundOn { soundOn = false; ShotVideoAudio.endSound() }
    }
}

// MARK: - 同時に 1本

/// 画面に 出て いる 動画を 見て、流す 1本を 決める(いちばん 大きく 見えて いる 物)。
/// 見る 時:出た ・ 消えた ・ 位置が かわった(スクロール)・ 0.4秒ごと(シートが 出た ・ 裏へ 行った を ひろう)
@MainActor
final class ShotVideoCenter {
    static let shared = ShotVideoCenter()

    private final class Box { weak var model: ShotVideoPlayerModel?; init(_ m: ShotVideoPlayerModel) { model = m } }
    private var boxes: [Int: Box] = [:]
    private var order = 0
    private(set) var activeID: Int?
    /// 段階91:いま 音を 出して いる 動画(ShotVideoSource.id)。大きく ひらく 時に 引きつぐ
    var soundSourceID: String?
    private var scheduled = false
    private var ticker: Task<Void, Never>?

    private init() {
        for n in [UIApplication.didEnterBackgroundNotification, UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { ShotVideoCenter.shared.evaluate() }
            }
        }
    }

    /// 段階91:曲を 流す 前に、音を 出して いる 動画を 消音に(セッションは 曲の 側が .playback に する)
    func muteAll() {
        for b in boxes.values { b.model?.muteForMusic() }
        soundSourceID = nil
    }

    /// テスト 用:いま 見て いる 数
    var count: Int { boxes.values.filter { $0.model != nil }.count }

    func register(_ m: ShotVideoPlayerModel) {
        order += 1
        m.order = order
        boxes[m.token] = Box(m)
        setNeedsUpdate()
        if ticker == nil {
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(400))
                    self?.evaluate()
                }
            }
        }
    }

    func unregister(_ m: ShotVideoPlayerModel) {
        boxes[m.token] = nil
        if activeID == m.token { activeID = nil }
        setNeedsUpdate()
    }

    /// 1回に まとめて 見る(スクロール中に 何度も 呼ばれても 1コマ 1回)
    func setNeedsUpdate() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.scheduled = false
            self?.evaluate()
        }
    }

    func evaluate() {
        boxes = boxes.filter { $0.value.model != nil }
        if boxes.isEmpty { ticker?.cancel(); ticker = nil; activeID = nil; return }
        let appActive = UIApplication.shared.applicationState == .active
        let recording = ShotVideoAudio.recording
        var candidates: [ShotVideoRules.Candidate] = []
        for (id, box) in boxes {
            guard let m = box.model else { continue }
            let v = m.host?.visibility ?? (area: 0, fraction: 0)
            var g = m.gate
            g.visibleFraction = v.fraction
            g.sceneActive = g.sceneActive && appActive
            g.covered = g.covered || (m.host?.isUnderPresentation ?? true)
            candidates.append(.init(id: id, visibleArea: v.area, canPlay: ShotVideoRules.canPlay(g), order: m.order))
            m.setRecording(recording)
        }
        let pick = ShotVideoRules.pickActive(candidates)
        if pick != activeID, let old = activeID { boxes[old]?.model?.setActive(false) }
        activeID = pick
        if let pick { boxes[pick]?.model?.setActive(true) }
    }
}

// MARK: - 絵(AVPlayerLayer)

struct ShotVideoLayer: UIViewRepresentable {
    let model: ShotVideoPlayerModel

    func makeUIView(context: Context) -> ShotVideoHostView {
        let v = ShotVideoHostView()
        model.attach(v)
        return v
    }

    func updateUIView(_ uiView: ShotVideoHostView, context: Context) {
        if model.host !== uiView { model.attach(uiView) }
    }

    static func dismantleUIView(_ uiView: ShotVideoHostView, coordinator: ()) {
        uiView.onReady = nil
        uiView.playerLayer.player = nil
    }
}

final class ShotVideoHostView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    var onReady: ((Bool) -> Void)?
    private var readyObservation: NSKeyValueObservation?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        playerLayer.videoGravity = .resizeAspectFill
        readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] l, _ in
            let r = l.isReadyForDisplay
            DispatchQueue.main.async { self?.onReady?(r) }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        ShotVideoCenter.shared.setNeedsUpdate()
    }

    /// 窓の 中で 見えて いる 面積と、自分の 面積に 対する 割合(画面の 外 ・ isHidden は 0)
    var visibility: (area: CGFloat, fraction: CGFloat) {
        guard let w = window, bounds.width > 0, bounds.height > 0 else { return (0, 0) }
        var v: UIView? = self
        // 不透明度は 見ない(ふわっと 出す 前の 自分は 0 = 見えない あつかいに すると 流れ はじめない)
        while let cur = v { if cur.isHidden { return (0, 0) }; v = cur.superview }
        let r = convert(bounds, to: w).intersection(w.bounds)
        guard !r.isNull, !r.isEmpty else { return (0, 0) }
        let area = r.width * r.height
        return (area, area / (bounds.width * bounds.height))
    }

    /// 上に シート ・ 全画面が 出て いる(自分の 画面が いちばん 上で ない)。
    /// いちばん 上に 出て いる 画面(presented)の 中に いれば 前。そうで なければ、窓の 直下で 自分の 方が 上に 重なって いる 時 だけ 前
    var isUnderPresentation: Bool {
        guard let w = window else { return true }
        guard var top = w.rootViewController else { return false }
        while let p = top.presentedViewController, !p.isBeingDismissed { top = p }
        guard top !== w.rootViewController, let topView = top.view else { return false }
        if isDescendant(of: topView) { return false }
        func rootChild(_ v: UIView) -> UIView? { var c = v; while let s = c.superview, s !== w { c = s }; return c.superview === w ? c : nil }
        guard let mine = rootChild(self), let theirs = rootChild(topView), mine !== theirs,
              let i = w.subviews.firstIndex(of: mine), let j = w.subviews.firstIndex(of: theirs) else { return true }
        return i < j
    }
}
