import AVFoundation
import SwiftUI

// v21 A:撮影画面(見本:Docs/Mocks/later_v21.html の 撮影。390×844 の座標。縦は画面の高さの比)。
// 窓(左右16・上112・高さ500・角30)・まわりは黒(.8)・四隅の L字・(段階22:窓の 中の 作り物の「ISO 400」の 札は 消した)・
// 段階43(案 A):ファインダーの 下に「PHOTO   VIDEO」の 列 ・ 場所 + タグの カプセルは ファインダーの 中の 左下 ・
// シャッター(写真 = 白い 丸 / 動画 = 白い 丸に 黒い 点 → 押すと 白い 角丸の 四角)・ 動画の 間は ファインダーの 上に 秒数の 札 ・ ヒント。
// 段階49:色を 足さない(白 ・ 黒 ・ 灰 だけ)。日付スタンプ(写真に 焼く 橙)は そのまま。
// 段階56:上の ロゴは 消した(ファインダーは 安全域の すぐ 下から)。カメラが 使えない 時は シャッター ・ # ・ 切りかえ ・ フラッシュ ・ モードの 列を
// うすく(0.35)して 押せなく する(シャッターは 押すと 案内が ゆれる ので 形だけ うすく)。丸い ボタンは LTCircleButton。
// 撮影中も ファインダーは ふつうの映像(動画でも加工しない。レトロは書き出しの1回だけ:C)。

struct CaptureScreenV21: View {
    @ObservedObject var camera: CaptureCameraModel
    let layout: CaptureLayout
    let tags: [String]
    let place: String?
    let left: Int
    /// v22 L-4:今日の 1曲(ピルに「♪ 曲名」を 1つだけ・短く)
    var musicTitle: String? = nil
    var playsEntrance = false
    /// S118M:今日の 最初の 1枚(First Take)。映像を 出さない 暗い ファインダー ・ 写真 だけ
    var firstTake = false
    @Binding var mode: CaptureMode
    let onBack: () -> Void
    let onEditTags: () -> Void
    /// 写真が撮れた(長押し 1.5秒・音量ボタン長押し・VoiceOver)
    let onPhoto: (ShutterSource) -> Void
    /// 動画を とめた(1秒以上のこった)
    let onRecorded: (RecordedVideo) -> Void
    #if DEBUG
    /// DEBUG:録画中の 見た目を 止めて 見る(`-debugCaptureMode recording`)
    var debugRecordingElapsed: Double? = nil
    #endif

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("capture.flashAuto") private var flashAuto = true
    @AppStorage("video.micAsked") private var micAsked = false
    @State private var gesture = ShutterGesture()
    /// 段階68:内カメを 広く 見せて いるか(外カメでは 使わない)
    @State private var frontWide = false
    private var wideOn: Bool { front && frontWide }
    @State private var appeared = false
    @State private var switchGlow = 0.0
    @State private var hintOverride: String?
    @State private var toastCenter = LTToastCenter()      // F-G-08:知らせは 1つの 部品(カメラは 上 ・ シャッターは 下)
    @State private var hasAudio = false
    @State private var countFlick = 0
    @State private var snapRing = false
    @State private var pressedScreen = false
    @State private var flipRot = 0.0
    @State private var flipIcon = 0.0
    @State private var flipBlur = 0.0
    @State private var screenFlash = false
    @AppStorage("capture.volChipSeen") private var volChipSeen = false
    @State private var showVolChip = false
    /// S117F:はじめて カメラが 動いた 時 だけ「First Take.」(撮りなおしは なし)。その 回は 音量の 案内を 出さない(はじめての 案内は 1回に 1つ)
    @AppStorage(CaptureFirstTakeIntroS117.seenKey) private var firstTakeSeen = false
    @State private var showFirstTake = false
    @State private var firstTakeThisOpen = false
    // v143:ピント合わせ(タップで 場所を 変える ・ 長押しで カギが 寄る)
    @State private var tapUnit = CGPoint(x: 0.5, y: 0.5)
    @State private var tapShown = false
    @State private var tapToken = 0
    @State private var lockedFlash = false
    /// F-C-01:カメラが 使えない 時に シャッターを 押した(案内を 少し ゆらす)
    @State private var noticeNudge = 0
    /// 段階77:場所 ・ タグ ・ 曲の カプセルの 列の 中身の 幅(日付の 左に 入らない 時は 1段 上げる)
    @State private var chipsWidth: CGFloat = 0
    private var front: Bool { camera.cameraPosition == .front }

    private var ky: CGFloat { layout.ky }
    private var win: CGRect { layout.finder }
    private var shots: Int { max(0, FilmRoll.shotsPerDay - left) }
    /// 段階56:カメラが 使えない(許可なし / 起動できない)。この 間は 撮る 道具を うすく して 押せなく する
    private var cameraOff: Bool { CaptureOffRulesS56.isOff(camera.status) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: "050506")
            // ふつうの映像(画面いっぱい。窓のまわりは黒 .8)
            CaptureCameraPreview(
                session: camera.session,
                volumeEnabled: camera.status == .ready,
                onVolumePress: { gesture.press(.volume) },
                onVolumeRelease: { gesture.release(.volume) },
                onFocusTap: { layerPoint, devicePoint in focusTapped(layerPoint: layerPoint, devicePoint: devicePoint) }
            )
            // 段階68(ユーザーの 決定 2026-12-08):内カメの「広く」= 窓の 幅で 3:4 の 全体を 見せる(左右を 切らない ・ 写る 範囲 そのまま)
            .frame(width: wideOn ? win.width : nil, height: wideOn ? win.width * 4 / 3 : nil)
            .offset(x: wideOn ? win.minX : 0, y: wideOn ? win.minY : 0)
            .opacity(camera.status == .ready ? 1 : 0)      // S118M:First Take でも 映像の 層は 消さない(音量ボタンで 撮る しくみ)。上を 黒で おおう
            .modifier(HoldZoomV21(meter: gesture.meter, holding: isHoldingPhoto && !reduceMotion))
            .brightness(switchGlow)
            .rotation3DEffect(.degrees(flipRot), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(1 - 0.1 * abs(flipRot) / 86)
            .blur(radius: flipBlur)
            .onTapGesture(count: 2) { flipCamera() }
            // F-C-09:ピントの ぼけは 強さを 固定した 膜を 1枚 重ね、不透明度だけ 動かす(映像の ぼかしの 半径は 毎コマ 変えない)
            FocusHazeV21(meter: gesture.meter, active: mode == .photo && !reduceMotion && isHoldingPhoto && !firstTake)
            firstTakeFinder
            windowMask
            if !firstTake { focusBrackets }
            if screenFlash { Color.white.ignoresSafeArea().allowsHitTesting(false).transition(.opacity) }
            // F-C-01:許可なし / 起動できない 時は、黒い ファインダーの 上に 文と ボタン(1つの 部品)
            if let kind = CameraNoticeRulesV21.kind(for: camera.status) {
                CameraNoticeV21(kind: kind, nudge: noticeNudge, action: {
                    if kind == .denied { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                    else { camera.retry() }
                }, secondaryAction: { camera.retry() })
                .frame(width: win.width, height: win.height)
                .position(x: win.midX, y: win.midY)
                .transition(.opacity)
            }
            firstTakeIntro
            finderTop
            videoTimer
            finderChips
            stamp
            volChip
            zoomRow
            bottomStack
            if let item = toastCenter.item {
                LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                    .padding(.horizontal, 16)
                    .position(x: layout.size.width / 2, y: win.minY + 100)        // 段階56:上の 列(もどる ・ のこり ・ フラッシュ)の 下
                    .id(item.id)
                    .transition(.opacity)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .ignoresSafeArea()
        .statusBarHidden()
        .animation(.easeOut(duration: 0.3), value: toastCenter.item?.id)
        .animation(.easeOut(duration: 0.25), value: camera.status)
        .onChange(of: camera.status) { _, _ in showVolChipOnceReady() }
        .onAppear(perform: appear)
        .onDisappear { gesture.interrupt(); camera.recorder.setActive(false); camera.resetFocus() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { gesture.interrupt() } }
        .onChange(of: mode) { _, m in gesture.mode = m; camera.setVideoLook(m == .video) }   // v107:動画モードの 間だけ HDR オフ ・ sRGB ・ 手ぶれ補正 .standard
        .onChange(of: left) { _, _ in countFlick += 1 }
        .onChange(of: gesture.isBusy) { _, busy in if busy && showFirstTake { withAnimation(.easeOut(duration: 0.2)) { showFirstTake = false } } }   // S117F:押したら すぐ 消す
        .onChange(of: gesture.releasedEarlyToken) { _, _ in
            hintOverride = String(localized: "もう少し長く")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { hintOverride = nil }
        }
        .onChange(of: gesture.snapToken) { _, _ in
            lockedFlash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { lockedFlash = false; tapShown = false; tapUnit = CGPoint(x: 0.5, y: 0.5); camera.resetFocus() }
            snapRing = true
            if front { fireScreenFlash() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { snapRing = false }
        }
    }

    // MARK: 窓

    /// カメラを うらがえす(0.44秒):横に 86°(0.19秒)→ 入れかえ → もどる(0.25秒)。動画の 間は 切りかえない。外カメは ひらく たびに もどる(ExposureCameraView)
    private func flipCamera() {
        guard !gesture.isRecording else { return }
        Haptics.play(.sel)
        let next: AVCaptureDevice.Position = front ? .back : .front
        if reduceMotion { camera.setCameraPosition(next); Haptics.play(.tick); return }
        withAnimation(.easeIn(duration: 0.19)) { flipRot = 86; flipBlur = 8; switchGlow = -0.3 }
        withAnimation(.easeInOut(duration: 0.44)) { flipIcon += 180 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.19) {
            camera.setCameraPosition(next)
            Haptics.play(.tick)
            flipRot = -86
            withAnimation(.easeOut(duration: 0.25)) { flipRot = 0; flipBlur = 0; switchGlow = 0 }
        }
    }

    /// インカメの フラッシュ = 画面を 白く(0.25秒 ・ 明るさ 最大 → もどす)
    private func fireScreenFlash() {
        let old = UIScreen.main.brightness
        UIScreen.main.brightness = 1
        withAnimation(.easeOut(duration: 0.05)) { screenFlash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { withAnimation(.easeOut(duration: 0.2)) { screenFlash = false }; UIScreen.main.brightness = old }
    }

    private var windowMask: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return Rectangle()
            .fill(LTColor.bg.opacity(firstTake ? 1 : (gesture.isBusy && mode == .photo ? 0.9 : 0.8)))      // S118M:First Take は 窓の 外も 見せない
            .reverseMask { shape.frame(width: win.width, height: win.height).position(x: win.midX, y: win.midY) }
            .overlay {
                shape.strokeBorder(.white.opacity(0.16), lineWidth: 1)
                    .frame(width: win.width, height: win.height)
                    .position(x: win.midX, y: win.midY)
            }
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.3), value: gesture.isBusy)
    }

    // MARK: 上

    /// v134:ファインダーの 上:もどる(→ タグ)・ フィルムの のこり ・ フラッシュ
    private var finderTop: some View {
        HStack {
            LTBackButton(style: .glass) { onBack() }
            Spacer()
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(i < shots ? Color.white : .clear)
                        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(.white.opacity(i < shots ? 0 : 0.55), lineWidth: 1.2))
                        .frame(width: 11, height: 16)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("残り\(max(0, left))枚")
            Spacer()
            LTCircleButton(systemImage: flashAuto ? "bolt.fill" : "bolt.slash", label: String(localized: "フラッシュ、\(flashAuto ? String(localized: "オート") : String(localized: "オフ"))"), style: .glass) { flashAuto.toggle() }
                .disabled(cameraOff).opacity(cameraOff ? CaptureOffRulesS56.dimmed : 1)
        }
        .padding(.horizontal, 8)
        .frame(width: win.width)
        .position(x: win.midX, y: win.minY + 34)
        .opacity(appearOpacity)
    }

    /// S118M:First Take の 暗い ファインダー(窓の 中 ・ 押す じゃまを しない ・ カメラが 使えない 時の 案内が 上に 出る)
    @ViewBuilder private var firstTakeFinder: some View {
        if firstTake {
            FirstTakeFinderS118(reduceMotion: reduceMotion)
                .frame(width: win.width, height: win.height)
                .position(x: win.midX, y: win.midY)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    /// S117F:はじめての 1回 だけ:ファインダーの まんなかに First Take.(押す じゃまを しない)
    @ViewBuilder private var firstTakeIntro: some View {
        if showFirstTake && !firstTake && CameraNoticeRulesV21.showsVolumeChip(camera.status) {
            CaptureFirstTakeIntroS117(reduceMotion: reduceMotion)
                .frame(width: win.width, height: win.height)
                .position(x: win.midX, y: win.midY)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }

    /// 初回だけ(4秒):音量ボタンでも 撮れる。F-C-01:カメラが 動いて いる 時 だけ(許可なし ・ 失敗の 案内に かぶせない)
    @ViewBuilder private var volChip: some View {
        if showVolChip && CameraNoticeRulesV21.showsVolumeChip(camera.status) {
            Label("音量ボタンの長押しでも撮れます", systemImage: "speaker.wave.2").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 14).frame(height: 36).lgGlass(radius: 18)
                .position(x: win.midX, y: win.minY + (mode == .video ? 132 : 96))   // 動画の 時は 秒数の 札の 下
                .transition(.opacity).allowsHitTesting(false)
        }
    }

    /// 段階43:動画の 間は ファインダーの 上(のこりの 下)に 秒数の 札「● 0:00 / 0:10」。段階49:点は 白(録画中は 点滅 ・ Reduce Motion では 点きっぱなし)
    @ViewBuilder
    private var videoTimer: some View {
        if mode == .video || gesture.isRecording {
            let recording = gesture.isRecording
            HStack(spacing: 7) {
                PausableTimeline(minimumInterval: 0.5, paused: !recording || reduceMotion, stopsForReduceMotion: true) { context in
                    Circle().fill(LTColor.ink).frame(width: 8, height: 8)
                        .opacity(recording && !reduceMotion && Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 != 0 ? 0.3 : 1)
                }
                Text(VideoShutterRules.timerText(recording ? gesture.elapsed : 0))
                    .font(LTFont.ui(13, weight: .bold, design: .monospaced)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(Color.black.opacity(0.45)).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1)))
            .position(x: win.midX, y: win.minY + 79)
            .opacity(appearOpacity)
            .transition(.opacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(VideoShutterRules.timerText(recording ? gesture.elapsed : 0))
            .accessibilityIdentifier("capture.videoTimer")
        }
    }

    private var stamp: some View {
        LTEveryMinute { _ in                                     // 段階68:TimelineView を 使わない(iOS 27.3 で 撮影画面が 重く なる)
            DateStamp(text: Self.stampText(Date()), size: 14)
        }
        .fixedSize()
        .position(x: win.maxX - 18 - 70, y: win.maxY - 28)
        .opacity(appearOpacity)
        .allowsHitTesting(false)
    }

    /// 「'26 11 05  20:43」
    static func stampText(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "'%02d %02d %02d  %02d:%02d", (c.year ?? 2026) % 100, c.month ?? 1, c.day ?? 1, c.hour ?? 0, c.minute ?? 0)
    }

    // MARK: 下

    /// 段階43:場所 + タグ + 曲の カプセルは ファインダーの 中の 左下(日付の 左)。多い 時は 横に すべる。押せる 高さ 44
    /// 段階77:タグの 数(「2 / 3」)は 下の # ボタンの 右上の 小さな 札へ(前は この 列の 右はしで、2つ目の タグと ぶつかって 切れて いた)。
    /// カプセルが 日付の 左に 入りきらない 時は、日付の 1つ 上の 段(ファインダーの 幅 いっぱい)に 上げる(切らない ・ 重ねない)
    private var chipsBesideWidth: CGFloat { max(0, win.width - 14 - 18 - Self.stampWidth - 8) }
    /// カプセルの 列を 日付の 1つ 上の 段に 上げて いるか(上げた 時は ズームの 列も もう 1段 上へ)
    private var chipsUp: Bool { !Self.chipsFitBeside(contentWidth: chipsWidth, besideWidth: chipsBesideWidth) }

    private var finderChips: some View {
        let up = chipsUp
        let width = up ? max(0, win.width - 28) : chipsBesideWidth
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let place, !place.isEmpty { chip(icon: "mappin", text: place, tint: .white) }
                ForEach(tags.prefix(TagRules.maxCount), id: \.self) { tag in chip(icon: nil, text: tag, tint: .white, hash: true) }     // 段階49:白黒(# は 灰)
                if let musicTitle { chip(icon: "music.note", text: musicTitle, tint: .white) }
            }
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { chipsWidth = $0 }      // 中身の 幅(置く 段を 決める)
        }
        // 右の はしは 少し うすく(さらに 多い 時に すべる ことが わかる)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: Self.chipsFitBeside(contentWidth: chipsWidth, besideWidth: width) ? 1 : 0.86), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
        .frame(width: width, height: 44)
        .position(x: win.minX + 14 + width / 2, y: win.maxY - 28 - (up ? Self.chipsRaise : 0))
        .opacity(appearOpacity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: up)
    }

    /// 段階77:カプセルの 列が 日付の 左に 入るか(はかる 前 = 0 は 入る あつかい)
    nonisolated static func chipsFitBeside(contentWidth: CGFloat, besideWidth: CGFloat) -> Bool { contentWidth <= besideWidth + 0.5 }
    /// 入らない 時に 上げる 高さ(日付の 行の 1つ 上 ・ 押せる 高さ 44 が 重ならない)
    static let chipsRaise: CGFloat = 44

    /// タグの 数(# ボタンの 右上の 小さな 札 ・ しずかな 色)。押す 物では ない(押すと # と 同じ タグ画面)
    private var tagCount: some View {
        let n = min(tags.count, TagRules.maxCount)
        return Text(Self.tagCountText(n))
            .font(LTFont.ui(11, weight: .heavy)).monospacedDigit().foregroundStyle(LTColor.ink)
            .contentTransition(.numericText(value: Double(n)))
            .lineLimit(1).fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)                       // 大きな 文字でも ボタンを かくさない
            .padding(.horizontal, 7).frame(minHeight: 22)
            .background(Capsule().fill(LTColor.surface4).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1)))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: n)
            .allowsHitTesting(false)
            .accessibilityHidden(true)                                         // 読み上げは # ボタンの 値(tagCountSpoken)
            .accessibilityIdentifier("capture.tagCount")
    }

    /// 段階77:# の 丸から 札が はみ出す 量(上 6 ・ 右 12)
    static let tagBadgeOut: CGFloat = 6

    /// 「タグ2個。3個まで」
    private var tagCountSpoken: String {
        let n = min(tags.count, TagRules.maxCount)
        return String(localized: "タグ\(n)個。\(TagRules.maxCount)個まで")
    }

    /// 「2 / 3」
    static func tagCountText(_ count: Int) -> String { "\(count) / \(TagRules.maxCount)" }

    /// 日付スタンプの 幅の めやす(「'26 12 07  19:45」・ 14pt)
    static let stampWidth: CGFloat = 156

    /// F-C-02:ファインダーの 下は 1つの 縦の 列(タグ → シャッターの 行 → 説明)。決めうちの 位置で 置かない ので、どの 高さでも 重ならない
    private var bottomStack: some View {
        VStack(spacing: 0) {
            CaptureModeRow(mode: mode, enabled: !gesture.isBusy && !cameraOff && !firstTake) { switchMode($0) }
                .padding(.top, CaptureLayout.modeRowTop)
                .opacity(firstTake ? 0 : appearOpacity * (cameraOff ? CaptureOffRulesS56.dimmed : 1))      // S118M:First Take は 写真 だけ(列は 場所 だけ のこす)
                .allowsHitTesting(!cameraOff && !firstTake)
                .accessibilityHidden(firstTake)
            Spacer(minLength: CaptureLayout.modeToShutterMin)
            ZStack {
                HStack(spacing: 0) { hashButton; Spacer(minLength: 0); flipButton }.padding(.horizontal, 40)
                shutter
            }
            .frame(height: CaptureLayout.shutterRowHeight)
            hint.frame(height: CaptureLayout.hintHeight).padding(.top, CaptureLayout.hintTop)
        }
        .frame(width: layout.size.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, win.maxY)
        .padding(.bottom, layout.bottomInset)
    }

    private func chip(icon: String?, text: String, tint: Color, hash: Bool = false) -> some View {
        Button {
            Haptics.play(.tick)
            onEditTags()
        } label: {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)) }
                (hash ? Text("#").foregroundColor(LTColor.ink2) + Text(text) : Text(text)).font(.system(size: 13, weight: .bold)).lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(Color.black.opacity(0.42)).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1)))   // 写真の 上でも 読める
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.ltPlain)
        .accessibilityHint("タグを直す")
    }

    /// 左:# → タグへ(シャッターの 行の 左はしから 40pt)
    private var hashButton: some View {
        Button { onEditTags() } label: {
            Text("#").font(LTFont.fixed(26, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 56, height: 56).background(LTColor.surface2, in: Circle())
                // 段階77:タグの 数は # の 右上の 札(ファインダーの カプセルの 列には 置かない)
                .overlay(alignment: .topTrailing) {
                    if !tags.isEmpty {
                        tagCount
                            .padding(.top, -Self.tagBadgeOut).padding(.trailing, -Self.tagBadgeOut * 2)      // 札は 丸の 右上の ふちに かかる(はみ出す 分)
                            .transition(.opacity)
                    }
                }
        }
        .buttonStyle(.lt(.icon)).accessibilityLabel("タグを直す")
        .accessibilityValue(tags.isEmpty ? "" : tagCountSpoken)
        .disabled(cameraOff)
        .opacity(appearOpacity * (cameraOff ? CaptureOffRulesS56.dimmed : 1))
    }

    /// 右:カメラ切りかえ
    private var flipButton: some View {
        Button { flipCamera() } label: {
            Image(systemName: "arrow.triangle.2.circlepath").font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(.white)
                .rotationEffect(.degrees(flipIcon)).frame(width: 56, height: 56).background(LTColor.surface2, in: Circle())
        }
        .buttonStyle(.lt(.icon, haptic: nil)).disabled(gesture.isRecording || cameraOff)      // 振動は flipCamera の 中(sel)
        .accessibilityLabel("カメラを切り替える。今\(front ? String(localized: "インカメ") : String(localized: "外カメ"))")
        .opacity(appearOpacity * (cameraOff ? CaptureOffRulesS56.dimmed : 1))
    }

    // MARK: シャッター

    /// 写真の 長押しの 最中か(phase は 押した / はなした 時しか かわらない。進みは 読まない)
    private var isHoldingPhoto: Bool { if case .holding = gesture.phase { return true } else { return false } }

    /// 長押しの 進み → なめらかな 0〜1(smoothstep)
    nonisolated static func photoEase(_ k: Double) -> Double { k * k * (3 - 2 * k) }

    private var shutter: some View {
        let video = mode == .video
        let recording = gesture.isRecording
        let holding = isHoldingPhoto
        let dead = (left <= 0 && !recording) || cameraOff      // 段階56:カメラが 使えない 時も うすく(押すと 案内が ゆれる)
        return ZStack {
            // 写真の 長押しの 後ろの 白い 光(段階49:色を 足さない ・ F-C-09:進みは この 部品だけが 読む)
            ShutterMeterReader(meter: gesture.meter) { p in
                let e = holding ? Self.photoEase(p) : 0
                Circle()
                    .fill(RadialGradient(colors: [LTColor.ink.opacity(0.34), LTColor.ink.opacity(0.12), .clear],
                        center: .center, startRadius: 0, endRadius: 125))
                    .frame(width: 250, height: 250)
                    .scaleEffect(0.5 + 0.8 * e)
                    .opacity(e * 0.95)
                    .allowsHitTesting(false)
            }
            ZStack {
                if video || recording {
                    // 段階43:動画 = 白い 輪(90)の 中に 白い 丸(58 ・ まんなかに 黒い 点)。押した 瞬間(録画が 始まる)に 白い 角丸の 四角(34)へ。輪は 10秒で 1周
                    VideoShutterFace(recording: recording, progress: recording ? min(1, gesture.elapsed / VideoRules.maxDuration) : 0, reduceMotion: reduceMotion)
                        .opacity(dead ? CaptureOffRulesS56.dimmed : 1)
                } else {
                    // v143:白い 輪(90)+ 白い 丸(70)。押している 間は 丸が 0.86倍(半押し)。リング・ゲージは 出さない
                    ZStack {
                        Circle().strokeBorder(.white, lineWidth: 4).frame(width: 90, height: 90)
                        Circle().fill(.white).frame(width: 70, height: 70)
                            .scaleEffect(gesture.phase == .idle ? 1 : 0.86)
                            .animation(gesture.phase == .idle ? LTMotion.spring : .timingCurve(0.16, 1, 0.3, 1, duration: 0.18), value: gesture.phase == .idle)
                    }.opacity(dead ? CaptureOffRulesS56.dimmed : 1)
                }
            }
            .frame(width: 104, height: 104)
            // F-C-02:はじめての 案内は 1つだけ = 上の「音量ボタンの長押しでも撮れます」(v152)。シャッターの 上の 吹き出しと オレンジの 見本の 輪は 出さない
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !pressedScreen { pressedScreen = true; gesture.press(.screen) } }
                    .onEnded { _ in pressedScreen = false; gesture.release(.screen) }
            )
            .accessibilityElement()
            .accessibilityLabel(video || recording ? (recording ? LTCopy.captureShutterRecordingA11y : LTCopy.captureShutterVideoA11y) : String(localized: "長押しで撮る。ピントが合うと撮れます"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { gesture.accessibilityActivate() }
        }
        .opacity(appeared || !playsEntrance ? 1 : 0)
    }

    private var hint: some View {
        let text = hintOverride ?? ShutterRules.hint(mode: mode, left: left, recording: gesture.isRecording, elapsed: gesture.elapsed, holdingPhoto: isHoldingPhoto)
        return Text(text)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(hintOverride != nil ? .white : LTColor.ink2)
            .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.8)
            .frame(width: layout.size.width - 20)
            .opacity(appearOpacity)
            .animation(.easeOut(duration: 0.2), value: text)
            .accessibilityIdentifier("capture.hint")
    }

    private var appearOpacity: Double { appeared || !playsEntrance ? 1 : 0 }

    // MARK: v143 ピント合わせ ・ ズーム

    private var bracketPhase: FocusBracketsV143.Phase {
        if lockedFlash { return .locked }
        if mode == .photo, case .holding = gesture.phase { return .pulling }
        if tapShown { return .tapped }
        return .idle
    }

    private var focusBrackets: some View {
        let phase = bracketPhase, focus = tapUnit
        return ShutterMeterReader(meter: gesture.meter) { p in FocusBracketsV143(phase: phase, progress: p, focus: focus) }
            .frame(width: win.width, height: win.height)
            .position(x: win.midX, y: win.midY)
    }

    /// ファインダーを タップ:ピントの 場所を 変える(黄色の カギ・コツ・1.1秒で 消える)
    private func focusTapped(layerPoint: CGPoint, devicePoint: CGPoint) {
        guard camera.status == .ready, win.contains(layerPoint), !gesture.isBusy, !firstTake else { return }
        tapUnit = CGPoint(x: min(max((layerPoint.x - win.minX) / win.width, 0.08), 0.92), y: min(max((layerPoint.y - win.minY) / win.height, 0.08), 0.92))
        tapShown = true
        tapToken += 1
        let token = tapToken
        LTHaptics.play(.select)
        camera.focus(devicePoint: devicePoint)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { if tapToken == token { tapShown = false } }
    }

    /// ズーム .5 / 1× / 2(外カメで 写真・動画の どちらでも)。超広角が ない 機種と インカメラでは 列ごと 出さない。
    /// 置き場所:ファインダーの 下の 行(左 場所 ・ タグ ・ 右 日付)の 1段 上の まん中。ズームの 下はしと 日付の 上はしを 12pt 以上 あける
    /// 段階77:カプセルの 列が 上の 段に 上がった 時は、ズームも その 上へ(重ねない)
    private var zoomRowY: CGFloat { win.maxY - 76 - (chipsUp ? Self.chipsRaise : 0) }

    @ViewBuilder private var zoomRow: some View {
        if front, !cameraOff, !gesture.isRecording, !gesture.isBusy {
            // 段階68:内カメの 広く / もどす(iPhone の カメラと 同じ 矢印)
            Button { LTHaptics.play(.select); frontWide.toggle() } label: {
                Image(systemName: frontWide ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .ltGlass(in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.ltPlain)
            .accessibilityLabel(frontWide ? "元の広さに戻す" : "広く写す")
            .accessibilityAddTraits(frontWide ? .isSelected : [])
            .position(x: win.midX, y: zoomRowY)
            .opacity(appearOpacity)
        }
        if !front, !cameraOff, camera.zoomStops.count > 1, !gesture.isRecording, !gesture.isBusy {
            HStack(spacing: 0) {
                ForEach(camera.zoomStops, id: \.self) { z in
                    Button { guard camera.zoom != z else { return }; LTHaptics.play(.select); camera.setZoom(z) } label: {
                        Text(z.label).font(.system(size: 12, weight: .heavy)).foregroundStyle(camera.zoom == z ? .white : LTColor.ink2)
                            .frame(width: 42, height: 36)
                            .background(camera.zoom == z ? Color.white.opacity(0.22) : .clear, in: Capsule())
                            .frame(width: 43, height: 40).contentShape(Rectangle())
                    }.buttonStyle(.ltPlain).accessibilityLabel("ズーム\(z.accessibility)").accessibilityAddTraits(camera.zoom == z ? .isSelected : [])
                }
            }
            .frame(width: CGFloat(camera.zoomStops.count) * 43 + (camera.zoomStops.count == 3 ? 1 : 0), height: 40)
            .ltGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .position(x: win.midX, y: zoomRowY)
            .opacity(appearOpacity)
        }
    }

    // MARK: 動き

    /// 音量ボタンの 1回だけの 案内。F-C-01:カメラが はじめて 動いた 時に 出す(許可なしの 間に 使いきらない)
    private func showVolChipOnceReady() {
        guard CameraNoticeRulesV21.showsVolumeChip(camera.status) else { return }
        // S117F:はじめては First Take.(撮りなおしは なし)を 先に。音量の 案内は 次に ひらいた 時
        // S118M:暗い ファインダー(First Take)が 説明 する ので、S117F の「First Take.」は 見た ことに して 出さない。音量の 案内も 次の ふつうの カメラで
        if firstTake { firstTakeSeen = true; return }
        if CaptureFirstTakeIntroS117.shows(seen: firstTakeSeen, left: left) {
            firstTakeSeen = true
            firstTakeThisOpen = true
            withAnimation(.easeOut(duration: 0.25)) { showFirstTake = true }
            if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: CaptureFirstTakeIntroS117.spoken) }
            DispatchQueue.main.asyncAfter(deadline: .now() + CaptureFirstTakeIntroS117.Rules.hold) {
                withAnimation(.easeOut(duration: CaptureFirstTakeIntroS117.Rules.fadeOut)) { showFirstTake = false }
            }
            return
        }
        guard !volChipSeen, !firstTakeThisOpen else { return }
        volChipSeen = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { withAnimation(.easeOut(duration: 0.3)) { showVolChip = true } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { withAnimation(.easeOut(duration: 0.3)) { showVolChip = false } }
    }

    private func appear() {
        gesture.mode = mode
        showVolChipOnceReady()
        // のこりは FilmCounter を、そのつど見る(この関数の中の left は古くなる)
        gesture.canStart = { camera.status == .ready && !camera.isCapturing && FilmCounter.shared.remaining > 0 }
        gesture.onRefused = {
            // F-C-01:カメラが 使えない 時は 出て いる 案内と 同じ 文を 読み上げ、案内を 少し ゆらす(warn は ShutterGesture の 1回だけ)
            if let kind = CameraNoticeRulesV21.kind(for: camera.status) {
                UIAccessibility.post(notification: .announcement, argument: CameraNoticeRulesV21.spoken(kind))
                noticeNudge += 1
            } else if FilmCounter.shared.remaining <= 0 { show(LTCopy.filmDoneAfter) }     // 段階20(F-C-10):「あした撮るたびに、1枚ずつひらく」
        }
        gesture.refusalHaptic = { ShutterRules.refusalHaptic(cameraReady: camera.status == .ready && !camera.isCapturing, left: FilmCounter.shared.remaining) }
        gesture.onPhoto = { source in onPhoto(source) }
        gesture.onStartRecording = {
            camera.recorder.setActive(true)
            // 段階91:えらんだ 曲の 試聴(MusicPlayback)が スピーカーから 流れた まま だと マイクが 曲を 録って しまい、
            // 友だちが 音を 出すと「その時の 音」では なく 曲が 聞こえた。録る 前に 止める(曲は 投稿の レコードで 流す)
            MusicPlayback.shared.stop()
            // 準備は メインの外。段階43:「ピッ」は 押した 瞬間に ShutterGesture が 鳴らす(ここでは 鳴らさない ・ 動画の 音に 入れない)
            camera.recorder.startRecordingAsync(audio: hasAudio) {}
        }
        gesture.onStopRecording = { took, _ in
            let tooShort = !VideoRules.keeps(duration: took)
            camera.recorder.stopRecordingAsync { video in
                DispatchQueue.main.async {
                    camera.recorder.setActive(false)
                    // 録画が 止まった あとに 鳴らす(動画の 音に 振動の 音が 入らないように)
                    guard let video, !tooShort else {
                        Haptics.play(.warn)   // みじかすぎ:やわらかく 2回
                        show(String(localized: "1秒より短いと撮れません"), .error)
                        return
                    }
                    Haptics.play(.success)   // おわった:やさしく
                    onRecorded(video)
                }
            }
        }
        if mode == .video { prepareAudio() }
        camera.setVideoLook(mode == .video)
        #if DEBUG
        if let e = debugRecordingElapsed { mode = .video; gesture.mode = .video; gesture.debugShowRecording(elapsed: e) }
        #endif
        if playsEntrance && !reduceMotion {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) { withAnimation(.easeOut(duration: 0.45)) { appeared = true } }
        } else {
            appeared = true
        }
    }

    private func switchMode(_ next: CaptureMode) {
        guard next != mode, !gesture.isBusy else { return }
        Haptics.play(.detent)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { Haptics.play(.tick, gap: 0) }
        // ごく軽く明るくなるだけ(0.24秒)。Reduce Motion では 光らせない
        if !reduceMotion {
            switchGlow = 0.12
            withAnimation(.easeOut(duration: 0.24)) { switchGlow = 0 }
        }
        mode = next
        UIAccessibility.post(notification: .announcement, argument: next == .photo ? LTCopy.captureModePhotoA11y : LTCopy.captureModeVideoA11y)
        if next == .video { prepareAudio() }
    }

    private func prepareAudio() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        if status == .notDetermined && !micAsked {
            micAsked = true
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async {
                    if granted { camera.enableAudio { ok in DispatchQueue.main.async { hasAudio = ok } } } else { show(String(localized: "音なし")) }
                }
            }
        } else if status == .authorized {
            camera.enableAudio { ok in DispatchQueue.main.async { hasAudio = ok } }
        }
    }

    /// F-G-08:知らせは 1つの 部品(ふつう 2.5秒 ・ エラー 6秒 ・ 読み上げ つき)
    private func show(_ text: String, _ kind: LTToastKind = .note) { toastCenter.show(text, kind: kind) }
}

/// 段階43:動画の シャッターの 顔。段階49(白黒):待つ 間 = 白い 輪 + 白い 丸(58)に 黒い 点(写真の 白い 丸 70 と 見分ける)・
/// 録画中 = 白い 角丸の 四角(34)+ 輪が 10秒で 1周(白)
struct VideoShutterFace: View {
    var recording: Bool
    /// 録画の 進み 0〜1(10秒で 1)
    var progress: Double
    var reduceMotion: Bool

    /// 中の 形(テストで 見る)
    static func core(recording: Bool) -> (size: CGFloat, radius: CGFloat) { recording ? (34, 9) : (58, 29) }
    /// 待つ 間の まんなかの 黒い 点(動画の しるし)
    static let dot: CGFloat = 16

    var body: some View {
        let core = Self.core(recording: recording)
        ZStack {
            Circle().strokeBorder(.white.opacity(recording ? 0.3 : 1), lineWidth: 4).frame(width: 90, height: 90)
            Circle().trim(from: 0, to: recording ? max(0.001, progress) : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 86, height: 86)
                .opacity(recording ? 1 : 0)
            RoundedRectangle(cornerRadius: core.radius, style: .continuous).fill(LTColor.ink)
                .frame(width: core.size, height: core.size)
            Circle().fill(LTColor.bg).frame(width: Self.dot, height: Self.dot)
                .scaleEffect(recording ? 0.2 : 1).opacity(recording ? 0 : 1)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.78), value: recording)
        .accessibilityHidden(true)
    }
}

/// F-C-09:シャッターの 進みを 読む 小さな 部品。進みが 16ms ごとに かわっても、この 中だけが 描きなおされる
private struct ShutterMeterReader<Content: View>: View {
    let meter: ShutterMeter
    @ViewBuilder var content: (Double) -> Content
    var body: some View { content(meter.progress) }
}

/// 写真の 長押しで 映像が 少し 寄る(最大 4.5%)。倍率だけ(進みは この 中で 読む)
private struct HoldZoomV21: ViewModifier {
    let meter: ShutterMeter
    var holding: Bool
    func body(content: Content) -> some View {
        content.scaleEffect(holding ? 1 + 0.045 * CaptureScreenV21.photoEase(meter.progress) : 1, anchor: UnitPoint(x: 0.5, y: 0.42))
    }
}

/// F-C-09:ピントの ぼけ = 強さを 固定した ぼかしの 膜(1枚)。動かすのは 不透明度だけ(p=0.3 で いちばん 濃く → p=1 で 0)
private struct FocusHazeV21: View {
    let meter: ShutterMeter
    var active: Bool
    var body: some View {
        Rectangle().fill(.ultraThinMaterial)
            .opacity(active ? FocusPullRules.hazeOpacity(progress: meter.progress) : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension View {
    /// 形の所だけ くりぬく
    func reverseMask<Mask: View>(@ViewBuilder _ mask: () -> Mask) -> some View {
        self.mask {
            Rectangle().overlay { mask().blendMode(.destinationOut) }.compositingGroup()
        }
    }
}

// MARK: - F-C-01 カメラが 使えない 時の 案内

/// 撮影画面の 案内の きまり(文は 画面と 読み上げで 同じ)
enum CameraNoticeRulesV21 {
    enum Kind: Equatable { case denied, failed }

    /// 案内を 出す 状態(準備中 ・ 動いて いる 時は 出さない)
    static func kind(for status: CaptureCameraModel.Status) -> Kind? {
        switch status {
        case .denied: return .denied
        case .failed: return .failed
        case .idle, .ready: return nil
        }
    }
    static func title(_ k: Kind) -> String { k == .denied ? String(localized: "カメラがオフになっています") : String(localized: "カメラを開けませんでした") }
    static func sub(_ k: Kind) -> String { k == .denied ? String(localized: "設定でカメラをオンにすると撮れます") : String(localized: "少し待ってから、もう一度試してください") }
    static func button(_ k: Kind) -> String { k == .denied ? String(localized: "設定を開く") : String(localized: "もう一度") }
    /// 2つ目の ボタン(字だけ)。許可なしは 設定から もどった あとに もう一度 たしかめる
    static func secondaryButton(_ k: Kind) -> String? { k == .denied ? String(localized: "もう一度") : nil }
    /// VoiceOver(シャッターを 押した 時も これを 読む)
    static func spoken(_ k: Kind) -> String { "\(title(k))。\(sub(k))" }
    /// 音量ボタンの 1回だけの 案内を 出せるか(カメラが 動いて いる 時 だけ)
    static func showsVolumeChip(_ status: CaptureCameraModel.Status) -> Bool { status == .ready }
    /// はじめての 合図「長押しで 撮る」を 出せるか(カメラが 動いて いる 時 だけ。出した 時に 見た ことに なる)
    static func showsShootHint(_ status: CaptureCameraModel.Status) -> Bool { status == .ready }
}

/// 黒い ファインダーの 上の 案内:文と ボタンを 1つの 部品に(.denied = 設定をひらく + 字の もう一度 ・ .failed = もう一度)
struct CameraNoticeV21: View {
    let kind: CameraNoticeRulesV21.Kind
    /// シャッターを 押して ことわられた 回数(ふえたら 少し ふくらむ)
    var nudge = 0
    var action: () -> Void
    /// 2つ目の ボタン(`CameraNoticeRulesV21.secondaryButton` が ある 時だけ 出す)
    var secondaryAction: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bump: CGFloat = 1

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: kind == .denied ? "video.slash" : "exclamationmark.triangle")
                .font(.system(size: 24, weight: .regular)).foregroundStyle(LTColor.ink2)
                .frame(width: 60, height: 60)
                .background(Circle().fill(LTColor.hairline))
                .overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 1))
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(CameraNoticeRulesV21.title(kind)).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.ink)
                Text(CameraNoticeRulesV21.sub(kind)).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(CameraNoticeRulesV21.spoken(kind))
            // 主ボタン(段階49:白い 面 + 黒い 字 ・ 高さ 56 ・ 角丸 18 ・ 下の 段に しずむ。撮影画面は 白黒)
            Button { action() } label: {
                Text(CameraNoticeRulesV21.button(kind)).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.bg)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 56).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.ledge(face: LTColor.ink, ledge: LTColor.ink3, radius: LTRadius.button, depth: 4)))       // 段階56:押した 形は 1つの 部品
            .frame(maxWidth: 280)
            // 字の ボタン(仕様 8.1:14 heavy ・ ink2 ・ 高さ 44 以上)
            if let label = CameraNoticeRulesV21.secondaryButton(kind), let secondaryAction {
                Button { secondaryAction() } label: {
                    Text(label).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 20).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.button))
            }
        }
        .padding(.horizontal, 24)
        .scaleEffect(bump)
        .accessibilityElement(children: .contain)
        .onChange(of: nudge) { _, _ in
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.1)) { bump = 1.04 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { bump = 1 } }
        }
    }
}

/// 段階56:カメラが 使えない 時の 撮る 道具の 形(テストで 見る)
enum CaptureOffRulesS56 {
    /// うすさ(押せない 見た目)
    static let dimmed: Double = 0.35
    /// 許可なし / 起動できない(案内が 出て いる 間)
    static func isOff(_ status: CaptureCameraModel.Status) -> Bool { CameraNoticeRulesV21.kind(for: status) != nil }
}

// MARK: - S117F First Take(撮りなおしは なし)

/// S117F:はじめて カメラが 動いた 時の 1回 だけ。ファインダーの まんなかに サインインと 同じ「First Take.」を 書いて 塗り(最後の「.」で soft 1回)、
/// 下に 1行「撮りなおしなし。いまを、そのまま。」。3.2秒で 消える ・ シャッターを 押したら すぐ 消える ・ 押す じゃまを しない。
/// うしろは ファインダーの 映像の まま(読める ように まんなか だけ 暗く する 膜 1枚)。視差効果を減らす では 不透明度 だけ(線は 書かない)
struct CaptureFirstTakeIntroS117: View {
    var reduceMotion: Bool
    @State private var write = 0.0
    @State private var inked = false
    @State private var dot = false
    @State private var lineIn = false

    static let seenKey = "capture.firstTakeSeen"

    enum Rules {
        /// 字の 大きさ(サインインの 0.62 〜 0.7 と 同じ ぐらい)
        static let k: CGFloat = 0.74
        static let writeDelay = 0.15, writeDuration = 1.0, inkDelay = 1.05, dotDelay = 1.25, lineDelay = 1.4
        /// 出して いる 時間(この あと fadeOut で 消える)
        static let hold = 3.2
        static let fadeOut = 0.45
    }

    /// 出すか:まだ 見て いない ・ 今日 まだ 撮れる(のこり 0 の 日には 言わない)
    static func shows(seen: Bool, left: Int) -> Bool { !seen && left > 0 }

    /// VoiceOver(見える 字と 同じ)
    static var spoken: String { "\(OBFirstTakeS116.keyword) \(LTCopy.s117TakeIntroLine)" }

    var body: some View {
        ZStack {
            // まんなか だけ 暗く(映像が 明るくても 字が 読める ・ ふちは 映像の まま)
            RadialGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0)], center: .center, startRadius: 0, endRadius: 210)
            VStack(spacing: 14) {
                OBFirstTakeS116(k: Rules.k, write: reduceMotion ? 1 : write, inked: inked, dot: dot, reduceMotion: reduceMotion, ink: .white)
                Text(LTCopy.s117TakeIntroLine)
                    .font(LTFont.ui(15, weight: .semibold)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .offset(y: lineIn || reduceMotion ? 0 : 6)
                    .opacity(lineIn ? 1 : 0)
            }
            .padding(.horizontal, 24)
        }
        .accessibilityHidden(true)            // 読み上げは 出した 時に 1回(押す 物では ない)
        .onAppear(perform: begin)
    }

    private func begin() {
        if reduceMotion {
            withAnimation(LTMotion.reduced) { write = 1; inked = true; dot = true; lineIn = true }
            return
        }
        withAnimation(.timingCurve(0.45, 0, 0.3, 1, duration: Rules.writeDuration).delay(Rules.writeDelay)) { write = 1 }
        withAnimation(.easeOut(duration: 0.4).delay(Rules.inkDelay)) { inked = true }
        withAnimation(.smooth(duration: 0.45, extraBounce: 0.3).delay(Rules.dotDelay)) { dot = true }
        withAnimation(.smooth(duration: 0.5).delay(Rules.lineDelay)) { lineIn = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + Rules.dotDelay + 0.08) { Haptics.play(.soft) }   // 「.」が 置かれた 時(サインインと 同じ 合図)
    }
}
