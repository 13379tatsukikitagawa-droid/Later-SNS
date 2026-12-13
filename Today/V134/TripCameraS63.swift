import SwiftUI
import SwiftData
import AVFoundation

// 段階63:Trip の カメラ(setlog の 形の Lattag 版 ・ 撮影画面は 白黒)。Trip を ひらくと(期間中は)すぐ ここ。
// 画面の ほぼ 全部が 9:16 の 角丸の 窓(ライブの 映像)。窓の 中:左上 もどる ・ 上の まんなか「OSA 大阪・2日目」(= アルバム)・
// まんなかに 縦の 行き先の コード ・ 下に フラッシュ | シャッター(白い 円 + 黒い #・ タップで すぐ 撮る)| きょうの 束(鍵 + のこり)。
// 窓の 外の 下:セルフタイマー | カメラ | アルバム(数の 丸)| カメラの 切りかえ。
// アルバム = 横の 2ページ目(今の 部屋 TripRoomV143View ・「Trip で 撮る」は 出さない)。アルバム ・ トーク ・ 設定の 間は カメラを 止める。
// 撮った あとの 大きな 動きは ない(白い 光 + カシャ + 束に 小さく 落ちる)。動画は まだ 入れない(写真 だけ)。

/// 押した けど まだ 撮れて いない 1枚(カメラは 1枚ずつ なので 順番を 待つ)。押した 分は 撮りきって から カメラを 止める
@MainActor @Observable
final class TripCameraTapsS63 {
    struct Tap: Identifiable, Equatable { let id = UUID(); let at: Date }
    struct Target {
        let camera: CaptureCameraModel
        let tripID: UUID
        let context: ModelContext
        let upload: Bool
        /// DEBUG:シミュレータの 見本の 写真(本物と 同じ 列で 保存する)
        let still: UIImage?
    }

    private(set) var taps: [Tap] = []
    /// 撮れなかった たびに ふえる(画面が 知らせる)
    private(set) var failureToken = 0
    @ObservationIgnored private var target: Target?
    @ObservationIgnored private var stopWhenDrained = false

    /// 待てる 数(これ 以上は 押しても 撮らない ・ 熱 ・ メモリを ふやさない)
    var isFull: Bool { taps.count >= TripCameraRulesS63.maxWaiting }

    func press(_ t: Target, at date: Date) {
        target = t
        stopWhenDrained = false
        taps.append(Tap(at: date))
        next()
    }

    /// カメラを 止めたい(アルバム ・ トーク ・ 閉じる)。押した 分が のこって いれば 撮りきって から 止める
    func stopCamera(_ camera: CaptureCameraModel) {
        if taps.isEmpty { camera.stopWhenIdle() } else { stopWhenDrained = true }
    }

    /// カメラに もどった(止める 予定を 取りけす)
    func keepRunning() { stopWhenDrained = false }

    private func next() {
        guard let t = target else { return }
        guard let first = taps.first else {
            if stopWhenDrained { stopWhenDrained = false; t.camera.stopWhenIdle() }
            target = nil
            return
        }
        guard !t.camera.isCapturing else { return }
        #if DEBUG
        if let still = t.still {
            TripShotSaverS63.shared.add(CapturedShot(full: still, sourceData: nil), id: first.id, tripID: t.tripID, at: first.at, context: t.context, upload: t.upload)
            taps.removeAll { $0.id == first.id }
            DispatchQueue.main.async { self.next() }
            return
        }
        #endif
        // self を 強く 持つ:画面を 閉じても 押した 分は 撮りきる(completion は 時間切れでも かならず 来る)
        t.camera.takePhoto { shot in
            if let shot { TripShotSaverS63.shared.add(shot, id: first.id, tripID: t.tripID, at: first.at, context: t.context, upload: t.upload) }
            self.taps.removeAll { $0.id == first.id }
            if shot == nil { self.failureToken += 1 }
            // finishCapture が 終わって から 次へ(止める 予定と ぶつけない)
            DispatchQueue.main.async { self.next() }
        }
    }
}

struct TripCameraS63Host: View {
    let group: LaterGroup
    var me: UserProfile?
    /// トーク ・ 設定 ・ QR ・ ぬける が 上に 出て いる(カメラを 止める)
    var covered = false
    var unread = 0
    var lastChat: TripRoomV143Data.LastChat? = nil
    /// CloudKit へ 送る(DEBUG の 見本は 送らない)
    var upload = true
    var startPage: TripCameraPageS63 = .camera
    /// DEBUG:シミュレータには カメラが ない ので 見本の 写真を 窓に 出す
    var debugStill: UIImage? = nil
    var onClose: () -> Void
    var onChat: () -> Void = {}
    var onSettings: () -> Void = {}
    var onLeave: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var camera = CaptureCameraModel()
    @AppStorage("capture.flashAuto") private var flashAuto = true
    @State private var page: TripCameraPageS63?
    @State private var shooter = TripCameraTapsS63()
    @State private var selfTimer: TripCameraRulesS63.SelfTimer = .off
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @State private var shots = 0
    @State private var flipDim = false
    @State private var lastSeen: Date?
    @State private var noticeNudge = 0
    @State private var toastCenter = LTToastCenter()
    /// 0:00 と 9:00 で 1つ ふえる(夜 ↔ 昼の 見た目と カメラの 入り切りを 読みなおす)
    @State private var clockTick = 0

    private var saver: TripShotSaverS63 { .shared }
    private var cal: Calendar { .current }
    private var current: TripCameraPageS63 { page ?? startPage }
    private var cameraReady: Bool { debugStill != nil || camera.status == .ready }
    /// カメラを 動かす(カメラの ページ ・ 上に 何も ない ・ アプリが 前 ・ 撮れる 時間)。夜は 撮れない ので 動かさない(電池 ・ 熱)
    private var shouldRun: Bool {
        _ = clockTick
        let now = HomeClockV170.now()
        return current == .camera && !covered && scenePhase == .active && debugStill == nil && !DailyWindow.isNight(now) && isLive(now)
    }
    /// いまも 期間中(ひらいた まま 日を またいで おわったら 撮らない)
    private func isLive(_ now: Date) -> Bool {
        TripCameraRulesS63.isLive(start: group.tripStart, end: group.tripEnd, created: group.creationDate, now: now, cal: cal)
    }
    /// おわった Trip の 1行(「このTripは、終わりました。」を 1行で)
    private var endedLine: String { LTCopy.tripEndedTitle.replacingOccurrences(of: "\n", with: "") }
    private var myRecord: String? { me?.cloudKitUserRecordName ?? CloudKitManager.current?.currentUserRecordName }

    var body: some View {
        let _ = clockTick
        let now = HomeClockV170.now()
        let snap = TripCameraRulesS63.snapshot(group.photos.map { .init(id: $0.id, captured: $0.captureDate) }, now: now,
                                               lastSeen: current == .album ? now : lastSeen, cal: cal)
        let pend = saver.pendingShots(group.id)
        let remaining = TripCameraRulesS63.remaining(todayCount: snap.todayCount, pending: pend.count + shooter.taps.count)
        let badge = TripCameraRulesS63.albumBadge(unread: unread, newlyOpened: snap.newlyOpened)
        GeometryReader { g in
            let pageH = max(0, g.size.height - TripCameraRulesS63.bottomRowHeight)
            VStack(spacing: 0) {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        cameraPage(size: CGSize(width: g.size.width, height: pageH), now: now, today: snap.todayNewest, pending: pend, remaining: remaining)
                            .frame(width: g.size.width, height: pageH)
                            .id(TripCameraPageS63.camera)
                        albumPage
                            .frame(width: g.size.width, height: pageH)
                            .id(TripCameraPageS63.album)
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $page)
                .scrollIndicators(.hidden)
                .scrollDisabled(countdown != nil)
                .frame(height: pageH)
                bottomRow(badge: badge)
            }
        }
        .background(LTColor.bg.ignoresSafeArea())
        .onAppear(perform: appear)
        .onDisappear {
            cancelCountdown(announce: false)
            shooter.stopCamera(camera)
        }
        .onChange(of: shouldRun) { _, run in
            if run { shooter.keepRunning(); camera.start() } else { shooter.stopCamera(camera) }
        }
        .onChange(of: page) { _, p in
            guard p == .album else { return }
            cancelCountdown(announce: false)
            TripAlbumSeenS63.markSeen(group.id, now: HomeClockV170.now())
            lastSeen = HomeClockV170.now()
        }
        .onChange(of: shooter.failureToken) { _, _ in fail() }
        .onChange(of: saver.failureToken) { _, _ in fail() }
        .task(id: clockTick) {
            // つぎの 0:00 か 9:00 で 読みなおす(ひらいた まま 9:00 に なったら 鍵が とれて カメラが 動く)
            let now = HomeClockV170.now()
            guard let next = HomeV134Rules.flipTimes(after: now, count: 1).first else { return }
            try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSince(now) + 0.5)))
            guard !Task.isCancelled else { return }
            clockTick += 1
        }
    }

    private func appear() {
        if page == nil { page = startPage }
        lastSeen = TripAlbumSeenS63.lastSeen(group.id)
        if startPage == .album { TripAlbumSeenS63.markSeen(group.id, now: HomeClockV170.now()) }
        #if DEBUG
        if debugStill != nil { camera.debugForce(.ready) }
        #endif
        if debugStill == nil { camera.useBackCameraIfNeeded() }
        if shouldRun { camera.start() }
        // 前に 保存しきれなかった 1枚(落ちた 時など)を 続ける。DEBUG の 見本(送らない)では 本物の 列に さわらない
        if upload { saver.resumeLeftovers(context: context) }
    }

    // MARK: 1ページ目:窓

    private func cameraPage(size: CGSize, now: Date, today: [TripCameraRulesS63.Shot], pending: [TripPendingShotS63], remaining: Int) -> some View {
        let area = CGSize(width: size.width, height: size.height - TripCameraRulesS63.windowTopGap - TripCameraRulesS63.windowBottomGap)
        let win = TripCameraRulesS63.windowSize(in: area)
        return VStack(spacing: 0) {
            Color.clear.frame(height: TripCameraRulesS63.windowTopGap)
            window(win, now: now, today: today, pending: pending, remaining: remaining)
            Spacer(minLength: 0)
        }
    }

    private func window(_ size: CGSize, now: Date, today: [TripCameraRulesS63.Shot], pending: [TripPendingShotS63], remaining: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: TripCameraRulesS63.windowRadius, style: .continuous)
        let refusal = TripCameraRulesS63.refusal(now: now, remaining: remaining, cameraReady: cameraReady, live: isLive(now), cal: cal)
        let day = TripCameraRulesS63.dayNumber(start: group.tripStart, created: group.creationDate, now: now, cal: cal)
        return ZStack {
            LTColor.surface1
            preview
            TripShutterFlashS63(trigger: shots)
            if let countdown {
                Text("\(countdown)").font(LTFont.display(120)).foregroundStyle(LTColor.ink).monospacedDigit()
                    .shadow(color: LTColor.bg.opacity(0.4), radius: 12)
                    .contentTransition(.numericText(countsDown: true))
                    .allowsHitTesting(false)
                    .accessibilityLabel(LTCopy.s63CameraTimerOn(n: "\(countdown)"))
            } else {
                Text(verbatim: TripCameraRulesS63.centerCode(group.name))
                    .font(LTFont.display(TripCameraRulesS63.codeSize)).tracking(4).foregroundStyle(LTColor.ink)
                    .lineLimit(1).fixedSize()
                    .shadow(color: LTColor.bg.opacity(0.35), radius: 8)
                    .rotationEffect(.degrees(90))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            if debugStill == nil, let kind = CameraNoticeRulesV21.kind(for: camera.status) {
                CameraNoticeV21(kind: kind, nudge: noticeNudge, action: {
                    if kind == .denied { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } else { camera.retry() }
                }, secondaryAction: { camera.retry() })
                .transition(.opacity)
            }
            // 角丸:四すみを 地の 黒で ぬる(ライブの 映像を 毎コマ 角丸に 切らない ・ ガラスの ボタンを 切りぬきの 中に 置かない)
            TripWindowCornersS63(radius: TripCameraRulesS63.windowRadius)
                .fill(LTColor.bg, style: FillStyle(eoFill: true))
                .overlay(shape.strokeBorder(LTColor.hairline2, lineWidth: 1))
                .allowsHitTesting(false).accessibilityHidden(true)
            VStack(spacing: 0) {
                topControls(day: day)
                if let item = toastCenter.item {
                    LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                        .padding(.horizontal, 14).padding(.top, 6).id(item.id)
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                if refusal == .night || refusal == .ended {
                    Text(refusal == .ended ? endedLine : LTCopy.s63CameraNight).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .padding(.horizontal, 14).frame(minHeight: 32).ltGlass(in: Capsule())
                        .padding(.bottom, 12)
                }
                bottomControls(today: today, pending: pending, remaining: remaining, refusal: refusal)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: countdown)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tripCamera")
    }

    @ViewBuilder private var preview: some View {
        if let still = debugStill {
            // 窓の 大きさの まま(写真の はみ出しで 窓の 中の 並びを 広げない)
            Color.clear
                .overlay { Image(uiImage: still).resizable().scaledToFill() }
                .clipped()
                .opacity(flipDim ? 0.15 : 1).accessibilityHidden(true)
        } else {
            CaptureCameraPreview(
                session: camera.session,
                volumeEnabled: camera.status == .ready && current == .camera && !covered,
                onVolumePress: { pressShutter() },
                onVolumeRelease: {},
                onFocusTap: { _, devicePoint in focus(devicePoint) }
            )
            .opacity(camera.status == .ready ? (flipDim ? 0.15 : 1) : 0)
            .accessibilityHidden(true)
        }
    }

    private func topControls(day: Int) -> some View {
        HStack(spacing: 6) {
            LTCircleButton(systemImage: "chevron.left", label: String(localized: "もどる"), style: .glass, size: TripCameraRulesS63.backSize) { onClose() }
                .accessibilityIdentifier("tripCamera.back")
            Spacer(minLength: 4)
            Button { select(.album) } label: {
                Text(TripCameraRulesS63.label(name: group.name, day: day))
                    .font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 14).frame(minHeight: 34)
                    .ltGlass(in: Capsule(), interactive: true)
                    .frame(minHeight: 44).contentShape(Capsule())
            }
            .buttonStyle(.lt(.button, haptic: .select))
            .accessibilityLabel(LTCopy.s63CameraLabelA11y(name: group.name, day: "\(day)"))
            .accessibilityIdentifier("tripCamera.label")
            Spacer(minLength: 4)
            Color.clear.frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).accessibilityHidden(true)   // もどる と 同じ 幅(札を まんなかに)
        }
        .padding(.horizontal, 8).padding(.top, 8)
    }

    private func bottomControls(today: [TripCameraRulesS63.Shot], pending: [TripPendingShotS63], remaining: Int, refusal: TripCameraRulesS63.Refusal?) -> some View {
        HStack(spacing: 22) {
            Button { flashAuto.toggle() } label: {
                Image(systemName: flashAuto ? "bolt.fill" : "bolt.slash.fill")
                    .font(LTFont.fixed(22, weight: .bold)).foregroundStyle(LTColor.ink)
                    .shadow(color: LTColor.bg.opacity(0.35), radius: 4)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.icon, haptic: .select))
            .accessibilityLabel(flashAuto ? LTCopy.s63CameraFlashAuto : LTCopy.s63CameraFlashOff)
            .accessibilityIdentifier("tripCamera.flash")
            shutter(remaining: remaining, refusal: refusal)
            Button { select(.album) } label: {
                TripCameraStackS63(items: stackItems(today: today, pending: pending), remaining: remaining)
                    .frame(minWidth: 56, minHeight: 64).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.icon, haptic: .select))
            .accessibilityLabel(LTCopy.s63CameraStackA11y(n: "\(remaining)"))
            .accessibilityIdentifier("tripCamera.stack")
        }
        .padding(.bottom, 22)
    }

    private func shutter(remaining: Int, refusal: TripCameraRulesS63.Refusal?) -> some View {
        let locked = refusal == .night || refusal == .full || refusal == .ended
        return Button { pressShutter() } label: {
            ZStack {
                Circle().strokeBorder(LTColor.ink, lineWidth: 2.5).frame(width: TripCameraRulesS63.shutterRing, height: TripCameraRulesS63.shutterRing)
                Circle().fill(LTColor.ink).frame(width: TripCameraRulesS63.shutterDisc, height: TripCameraRulesS63.shutterDisc)
                if locked {
                    Image(systemName: "lock.fill").font(LTFont.fixed(24, weight: .bold)).foregroundStyle(LTColor.bg)
                } else {
                    Image("HashGlyph").renderingMode(.template).resizable().scaledToFit().foregroundStyle(LTColor.bg).frame(width: 30, height: 30)
                }
            }
            .opacity(refusal == nil || countdown != nil ? 1 : 0.45)
            .shadow(color: LTColor.bg.opacity(0.25), radius: 6, y: 2)
            .contentShape(Circle())
        }
        .buttonStyle(.lt(.icon, haptic: nil))            // 振動は 撮れた 時の カシャ(撮れない 時は 別の 振動)
        .accessibilityLabel(LTCopy.s63CameraShutterA11y(n: "\(remaining)"))
        .accessibilityIdentifier("tripCamera.shutter")
    }

    /// 束:撮って いる / 保存中(新しい 順)→ きょう 入った 写真(新しい 順)。中身は 見せない(自分の 物は 気配の 色 ・ ほかは 膜)
    private func stackItems(today: [TripCameraRulesS63.Shot], pending: [TripPendingShotS63]) -> [TripCameraStackS63.Item] {
        var out: [TripCameraStackS63.Item] = shooter.taps.reversed().map { .init(id: $0.id, latentKey: nil) }
        out += pending.reversed().map { .init(id: $0.id, latentKey: nil) }
        let need = 3 - out.count
        if need > 0 {
            let ids = Set(today.prefix(need).map(\.id))
            let ledger = TripShotLedgerS63.ids
            let photos = group.photos.filter { ids.contains($0.id) }.sorted { $0.captureDate > $1.captureDate }
            for p in photos {
                let mine = TripCameraRulesS63.isMine(ownerID: p.owner?.id, authorRecord: p.authorCloudKitUserRecordName, photoID: p.id, myID: me?.id, myRecord: myRecord, ledger: ledger)
                out.append(.init(id: p.id, latentKey: mine ? LatentKey.of(p) : nil))
            }
        }
        return Array(out.prefix(3))
    }

    // MARK: 2ページ目:アルバム(今の 部屋)

    private var albumPage: some View {
        TripRoomV143Host(group: group, me: me, unread: unread, lastChat: lastChat, onClose: onClose, onShoot: nil,
                         onChat: onChat, onSettings: onSettings, onLeave: onLeave)
    }

    // MARK: 窓の 外の 下の 列

    private func bottomRow(badge: Int) -> some View {
        let onCamera = current == .camera
        let size = TripCameraRulesS63.roundButton
        return HStack(spacing: 0) {
            if onCamera {
                LTCircleButton(systemImage: selfTimer.symbol, label: selfTimer.label, style: .glass, size: size, haptic: .select) {
                    cancelCountdown(announce: false)
                    selfTimer = selfTimer.next
                }
                .accessibilityIdentifier("tripCamera.timer")
            } else {
                Color.clear.frame(width: size, height: size).accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            TripCameraSwitchS63(page: current, badge: badge) { select($0) }
            Spacer(minLength: 8)
            if onCamera {
                LTCircleButton(systemImage: "arrow.triangle.2.circlepath", label: LTCopy.s63CameraFlip, style: .glass, size: size, haptic: .select) { flip() }
                    .accessibilityIdentifier("tripCamera.flip")
            } else {
                Color.clear.frame(width: size, height: size).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 22)
        .frame(height: TripCameraRulesS63.bottomRowHeight)
    }

    // MARK: 動き

    private func select(_ p: TripCameraPageS63) {
        guard current != p else { return }
        withAnimation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion)) { page = p }
    }

    private var remainingNow: Int {
        let now = HomeClockV170.now()
        let today = group.photos.reduce(0) { $0 + (cal.isDate($1.captureDate, inSameDayAs: now) ? 1 : 0) }
        return TripCameraRulesS63.remaining(todayCount: today, pending: saver.pendingCount(group.id) + shooter.taps.count)
    }

    private func refusalNow() -> TripCameraRulesS63.Refusal? {
        let now = HomeClockV170.now()
        return TripCameraRulesS63.refusal(now: now, remaining: remainingNow, cameraReady: cameraReady, live: isLive(now), cal: cal)
    }

    private func pressShutter() {
        if countdown != nil { cancelCountdown(announce: true); return }
        if let r = refusalNow() { refuse(r); return }
        if selfTimer != .off { startCountdown(); return }
        fire()
    }

    /// 1枚:白い 光 + カシャ → 撮る 列へ(つぎの 1枚は すぐ 押せる)
    private func fire() {
        if let r = refusalNow() { refuse(r); return }
        guard !shooter.isFull else { NotYetV171.touch(); return }        // 待つ 列が いっぱい:撮らない ・ 光らない(knock だけ)
        LTHaptics.play(.shutter)
        shots += 1
        shooter.press(.init(camera: camera, tripID: group.id, context: context, upload: upload, still: debugStill), at: Date())
    }

    private func refuse(_ r: TripCameraRulesS63.Refusal) {
        switch r {
        case .ended: NotYetV171.touch(); toastCenter.show(endedLine)
        case .night: NotYetV171.touch(condition: LTCopy.s63CameraNight); toastCenter.show(LTCopy.s63CameraNight)      // まだ の 物は 叱らない(knock)
        case .full: NotYetV171.touch(); toastCenter.show(LTCopy.s63CameraFull(n: "\(TripV143Rules.perDay)"))
        case .cameraOff: LTHaptics.play(.warning); noticeNudge += 1
        }
    }

    private func fail() {
        LTHaptics.play(.warning)
        toastCenter.show(LTCopy.s63CameraFailed, kind: .error)
    }

    private func startCountdown() {
        let total = selfTimer.rawValue
        countdownTask?.cancel()
        countdown = total
        Haptics.play(.tick)
        countdownTask = Task { @MainActor in
            var n = total
            while n > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                n -= 1
                if n == 0 { countdown = nil; countdownTask = nil; fire(); return }
                countdown = n
                Haptics.play(.tick)
            }
        }
    }

    private func cancelCountdown(announce: Bool) {
        countdownTask?.cancel()
        countdownTask = nil
        guard countdown != nil else { return }
        countdown = nil
        if announce { LTHaptics.play(.select); toastCenter.show(LTCopy.s63CameraTimerCancel) }
    }

    private func flip() {
        guard debugStill == nil else { return }
        let next: AVCaptureDevice.Position = camera.cameraPosition == .front ? .back : .front
        if reduceMotion { camera.setCameraPosition(next); return }
        withAnimation(.easeIn(duration: 0.12)) { flipDim = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            camera.setCameraPosition(next)
            withAnimation(.easeOut(duration: 0.25)) { flipDim = false }
        }
    }

    private func focus(_ devicePoint: CGPoint) {
        guard camera.status == .ready, current == .camera else { return }
        LTHaptics.play(.select)
        camera.focus(devicePoint: devicePoint)
    }
}

// MARK: - 部品

/// 窓の 四すみ(四角 − 角丸 = 4つの 角だけ)。地の 色で ぬって 角丸に 見せる(1回 描いた 形を 使い回す)
struct TripWindowCornersS63: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        p.addPath(Path(roundedRect: rect, cornerRadius: radius, style: .continuous))
        return p
    }
}

/// 撮った 時の 白い 光(窓の 中 だけ ・ 不透明度 だけ)
struct TripShutterFlashS63: View {
    let trigger: Int
    var body: some View {
        LTColor.ink
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { v, o in v.opacity(o) } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0.85, duration: 0.02)
                    CubicKeyframe(0, duration: 0.2)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// きょうの 束:小さな チェキ 3枚 まで(中身は 見せない ・ 鍵)+ のこりの 数。撮ると 上に 小さく 落ちる
struct TripCameraStackS63: View {
    struct Item: Identifiable, Equatable { let id: UUID; let latentKey: String? }
    let items: [Item]
    let remaining: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// S116A:写真は 傾けない。重なりは 少し ずらして 見せる(上から 順)
    static let stackOffset: [CGSize] = [.zero, CGSize(width: 3, height: -3), CGSize(width: 6, height: -6)]

    var body: some View {
        ZStack {
            if items.isEmpty {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(LTColor.ink.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .frame(width: 38, height: 48)
            }
            ForEach(Array(items.prefix(3).enumerated()).reversed(), id: \.element.id) { i, item in
                cheki(item)
                    .offset(Self.stackOffset[min(i, Self.stackOffset.count - 1)])
                    .zIndex(Double(3 - i))
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 1.8).combined(with: .offset(x: -44, y: -26)).combined(with: .opacity), removal: .opacity))
            }
        }
        .frame(width: 56, height: 64)
        .overlay(alignment: .topTrailing) {
            Text("\(remaining)").font(LTFont.ui(13, weight: .heavy)).monospacedDigit().foregroundStyle(LTColor.bg)
                .padding(.horizontal, 6).frame(minWidth: 24, minHeight: 22)
                .background(LTColor.ink, in: Capsule())
                .contentTransition(.numericText())
                .alignmentGuide(.top) { $0[VerticalAlignment.center] }
                .alignmentGuide(.trailing) { $0[HorizontalAlignment.center] }
        }
        .animation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion), value: items.map(\.id))
        .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: remaining)
        .accessibilityHidden(true)
    }

    private func cheki(_ item: Item) -> some View {
        VStack(spacing: 0) {
            ZStack {
                if let key = item.latentKey, let cg = TripLatentCacheS63.image(key) {
                    Image(decorative: cg, scale: 1).resizable().interpolation(.high)
                } else {
                    LTColor.veil
                }
                Image(systemName: "lock.fill").font(LTFont.fixed(10, weight: .bold)).foregroundStyle(LTColor.paperInk.opacity(0.5))
            }
            .frame(width: 32, height: 40).clipped()
            Color.clear.frame(height: 7)
        }
        .padding(.horizontal, 3).padding(.top, 3)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
        .shadow(color: LTColor.bg.opacity(0.35), radius: 3, y: 2)
    }
}

/// 窓の 外の 下の まんなか:カメラ | アルバム(えらんだ 方 = 白い カプセルに 黒い 字 ・ アルバムに 数の 丸)
struct TripCameraSwitchS63: View {
    let page: TripCameraPageS63
    let badge: Int
    var onSelect: (TripCameraPageS63) -> Void
    @Namespace private var ns
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            segment(.camera, LTCopy.s63CameraTabCamera)
            segment(.album, LTCopy.s63CameraTabAlbum)
        }
        .padding(2)
        .ltGlass(in: Capsule())
        .overlay(alignment: .topTrailing) {
            if badge > 0 {
                // 数の 丸(ベル ・ タブと 同じ LTColor.badge + 黒い ふち)
                Text(TripCameraRulesS63.badgeText(badge)).font(LTFont.ui(12, weight: .heavy)).monospacedDigit().foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22)
                    .background(LTColor.badge, in: Capsule())
                    .overlay(Capsule().strokeBorder(LTColor.bg, lineWidth: 2))
                    .alignmentGuide(.top) { $0[VerticalAlignment.center] + 2 }
                    .alignmentGuide(.trailing) { $0[HorizontalAlignment.center] + 8 }
                    .accessibilityHidden(true)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion), value: page)
    }

    private func segment(_ p: TripCameraPageS63, _ title: String) -> some View {
        let on = page == p
        return Button { onSelect(p) } label: {
            Text(title).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(on ? LTColor.bg : LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 16).frame(minWidth: 72, minHeight: 44)
                .background { if on { Capsule().fill(LTColor.ink).matchedGeometryEffect(id: "on", in: ns) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button, haptic: .select))
        .accessibilityLabel(p == .album && badge > 0 ? LTCopy.s63CameraTabAlbumA11y(n: "\(badge)") : title)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(p == .camera ? "tripCamera.tab.camera" : "tripCamera.tab.album")
    }
}

// MARK: - DEBUG

#if DEBUG
/// DEBUG:Trip の カメラ(`-debugRoute tripcamera` ・ `-debugTripPage album`)。カメラの 映像は 見本の 写真。保存は メモリの 中 だけ(送らない)
struct TripCameraDebugS63View: View {
    @State private var container: ModelContainer = {
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }()
    @State private var seeded: (group: LaterGroup, me: UserProfile)?

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            if let seeded {
                TripCameraS63Host(group: seeded.group, me: seeded.me, unread: 2, lastChat: .init(name: "ようこ", text: "道頓堀のたこ焼き、もう1回行きたい"), upload: false,
                                  startPage: UserDefaults.standard.string(forKey: "debugTripPage") == "album" ? .album : .camera,
                                  debugStill: TripCameraDebugS63.scene("c"), onClose: {})
            }
        }
        .modelContainer(container)
        .onAppear { if seeded == nil { seeded = TripCameraDebugS63.seed(in: container.mainContext) } }
    }
}

enum TripCameraDebugS63 {
    /// 見本の 写真(モックから 取り出した 物 → 無ければ アプリの 中の 見本)
    static func scene(_ k: String) -> UIImage? {
        SampleData.photo(k) ?? UIImage(named: "SampleScene_\(k)") ?? UIImage(named: "SampleScene_a")
    }

    /// 見本:大阪(きのう 〜 あした)・ 3人 ・ きのうの 6枚(ひらいた)・ きょうの 4枚(自分の 2枚は 気配 あり)
    @MainActor static func seed(in ctx: ModelContext) -> (group: LaterGroup, me: UserProfile) {
        let cal = Calendar.current
        let now = HomeClockV170.now()
        let today = cal.startOfDay(for: now)
        let yesterday = cal.date(byAdding: .day, value: -1, to: today) ?? today
        let me = UserProfile(name: "シム", username: "sim_user")
        me.cloudKitUserRecordName = "me"
        ctx.insert(me)
        let g = LaterGroup(name: "大阪")
        g.creationDate = cal.date(byAdding: .day, value: -3, to: today) ?? today
        g.tripStart = yesterday
        g.tripEnd = cal.date(byAdding: .day, value: 1, to: today)
        g.tripColor = 0
        ctx.insert(g)
        _ = g.addMember(me)
        let people = [("me", "シム"), ("yoko", "ようこ"), ("rena", "れな")]
        for (rn, n) in people.dropFirst() {
            let u = UserProfile(name: n, username: rn)
            u.cloudKitUserRecordName = rn
            ctx.insert(u)
            _ = g.addMember(u)
        }
        func add(_ k: String, at t: Date, by i: Int, data: Bool) -> LaterPhoto {
            let bytes = data ? (scene(k)?.jpegData(compressionQuality: 0.8) ?? Data()) : Data()
            let p = LaterPhoto(imageData: bytes, captureDate: t, unlockDate: t)
            p.groupID = g.id
            p.groupNameCache = g.name
            p.authorCloudKitUserRecordName = people[i % 3].0
            p.authorNameCache = people[i % 3].1
            p.isPosted = true
            ctx.insert(p)
            g.photos.append(p)
            return p
        }
        for (i, k) in ["a", "b", "e", "f", "c", "a"].enumerated() {
            _ = add(k, at: cal.date(bySettingHour: 10 + i, minute: 12, second: 0, of: yesterday) ?? yesterday, by: i, data: true)
        }
        let hour = max(9, min(cal.component(.hour, from: now) - 1, 22))
        for i in 0..<4 {
            let t = cal.date(bySettingHour: max(9, hour - i), minute: 5 + i * 9, second: 0, of: today) ?? today
            let p = add("a", at: min(t, now), by: i, data: i % 2 == 0)
            if i % 2 == 0 { try? LatentStore.save(DevelopingDebugV145.grid(i), id: LatentKey.of(p)) }
        }
        try? ctx.save()
        return (g, me)
    }

    /// UI テスト:本物の 保存先に 期間中の Trip を 1つ(`-debugSeedTrip live`)。一覧 → Trip カメラ の 道を 見る
    @MainActor static func seedRealIfRequested() {
        guard UserDefaults.standard.string(forKey: "debugSeedTrip") == "live" else { return }
        let ctx = LaterApp.sharedModelContainer.mainContext
        guard let me = UserProfile.current(from: (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? []) else { return }
        let groups = (try? ctx.fetch(FetchDescriptor<LaterGroup>())) ?? []
        guard !groups.contains(where: { !$0.isPersonalSpace && $0.name == "大阪" }) else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let g = LaterGroup(name: "大阪", host: me, autoGenerateMission: false, isPrivate: true)
        g.tripStart = cal.date(byAdding: .day, value: -1, to: today)
        g.tripEnd = cal.date(byAdding: .day, value: 1, to: today)
        g.tripColor = 0
        ctx.insert(g)
        _ = g.addMember(me)
        try? ctx.save()
    }
}
#endif
