import AVFoundation
import SwiftUI

// v21 A:撮影画面(見本:Docs/Mocks/later_v21.html の 撮影。390×844 の座標。縦は画面の高さの比)。
// 窓(左右16・上112・高さ500・角30)・まわりは黒(.8)・四隅の L字・窓の中の左上「LIVE ・ ISO 400」(158pt)・
// 上のまん中「写真 / 動画」(122pt)・上のバー(もどる・Later today・7セグの のこり + のこり EXP)・
// 市区町村 + タグのカプセル・左にフラッシュ・まん中にシャッター(ガラスのリング 104・白い芯・24の目もり)・右に今日のチェキの山・
// ヒント・左のふち「VOL 長押し」(押している間、下から光でたまる)。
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
    @Binding var mode: CaptureMode
    let onBack: () -> Void
    let onEditTags: () -> Void
    /// 写真が撮れた(長押し 1.5秒・音量ボタン長押し・VoiceOver)
    let onPhoto: (ShutterSource) -> Void
    /// 動画を とめた(1秒以上のこった)
    let onRecorded: (RecordedVideo) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("capture.flashAuto") private var flashAuto = true
    @AppStorage("video.micAsked") private var micAsked = false
    @State private var gesture = ShutterGesture()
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
    // v143:ピント合わせ(タップで 場所を 変える ・ 長押しで カギが 寄る)
    @State private var tapUnit = CGPoint(x: 0.5, y: 0.5)
    @State private var tapShown = false
    @State private var tapToken = 0
    @State private var lockedFlash = false
    /// F-C-01:カメラが 使えない 時に シャッターを 押した(案内を 少し ゆらす)
    @State private var noticeNudge = 0
    private var front: Bool { camera.cameraPosition == .front }

    private var ky: CGFloat { layout.ky }
    private var win: CGRect { layout.finder }
    private var shots: Int { max(0, FilmRoll.shotsPerDay - left) }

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
            .opacity(camera.status == .ready ? 1 : 0)
            .modifier(HoldZoomV21(meter: gesture.meter, holding: isHoldingPhoto && !reduceMotion))
            .brightness(switchGlow)
            .rotation3DEffect(.degrees(flipRot), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(1 - 0.1 * abs(flipRot) / 86)
            .blur(radius: flipBlur)
            .onTapGesture(count: 2) { flipCamera() }
            // F-C-09:ピントの ぼけは 強さを 固定した 膜を 1枚 重ね、不透明度だけ 動かす(映像の ぼかしの 半径は 毎コマ 変えない)
            FocusHazeV21(meter: gesture.meter, active: mode == .photo && !reduceMotion && isHoldingPhoto)
            windowMask
            focusBrackets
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
            topBar
            finderTop
            modeOrRecording
            stamp
            volChip
            zoomRow
            bottomStack
            if let item = toastCenter.item {
                LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                    .padding(.horizontal, 16)
                    .position(x: layout.size.width / 2, y: layout.y(60) + 20)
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
        .onChange(of: gesture.releasedEarlyToken) { _, _ in
            hintOverride = "もう少し長く"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { hintOverride = nil }
        }
        .onChange(of: gesture.snapToken) { _, _ in
            lockedFlash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { lockedFlash = false; tapShown = false; tapUnit = CGPoint(x: 0.5, y: 0.5); camera.resetFocus() }
            snapRing = true
            if front { fireScreenFlash() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { snapRing = false }
        }
        // ファインダーを よこになぞって切りかえ(左へ = 動画)
        .simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                guard win.contains(value.startLocation), !gesture.isBusy,
                      let next = VideoShutterRules.swipe(dx: value.translation.width, dy: value.translation.height) else { return }
                switchMode(next)
            }
        )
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
            .fill(Color(red: 5 / 255, green: 5 / 255, blue: 7 / 255).opacity(gesture.isBusy && mode == .photo ? 0.9 : 0.8))
            .reverseMask { shape.frame(width: win.width, height: win.height).position(x: win.midX, y: win.midY) }
            .overlay {
                shape.strokeBorder(.white.opacity(0.16), lineWidth: 1)
                    .frame(width: win.width, height: win.height)
                    .position(x: win.midX, y: win.midY)
            }
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.3), value: gesture.isBusy)
    }

    private var windowLabels: some View {
        HStack(spacing: 6) {
            Circle().fill(mode == .video ? Color(hex: "FFB27A") : Color(hex: "FF4F3A")).frame(width: 6, height: 6)
            Text(mode == .video ? "LIVE ・ 30fps" : "LIVE ・ ISO 400")
                .font(.system(size: 9.5, design: .monospaced)).tracking(0.2 * 9.5)
                .foregroundStyle(.white.opacity(0.7))
        }
        .fixedSize()
        .position(x: 38 + 50, y: max(win.minY + 40, layout.y(158)) + 6)
        .opacity(appearOpacity)
        .allowsHitTesting(false)
    }

    // MARK: 上

    private var topBar: some View {
        Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 20)
            .foregroundStyle(.white.opacity(0.5))
            .frame(width: layout.size.width, height: 30)
            .position(x: layout.size.width / 2, y: layout.topBarCenterY)
            .opacity(appearOpacity)
            .accessibilityHidden(true)
    }

    /// v134:ファインダーの 上:もどる(→ タグ)・ フィルムの のこり ・ フラッシュ
    private var finderTop: some View {
        HStack {
            Button { Haptics.play(.tick); onBack() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Color.black.opacity(0.35), in: Circle())
            }
            .buttonStyle(SquishButtonStyle(pressedScale: 0.88)).accessibilityLabel("もどる")
            Spacer()
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(i < shots ? Color.white : .clear)
                        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(.white.opacity(i < shots ? 0 : 0.55), lineWidth: 1.2))
                        .frame(width: 11, height: 16)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("のこり \(max(0, left))枚")
            Spacer()
            Button { flashAuto.toggle(); Haptics.play(.click) } label: {
                Image(systemName: flashAuto ? "bolt.fill" : "bolt.slash").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Color.black.opacity(0.35), in: Circle())
            }
            .buttonStyle(.plain).accessibilityLabel("フラッシュ、\(flashAuto ? "オート" : "オフ")")
        }
        .padding(.horizontal, 12)
        .frame(width: win.width)
        .position(x: win.midX, y: win.minY + 34)
        .opacity(appearOpacity)
    }

    /// 初回だけ(4秒):音量ボタンでも 撮れる。F-C-01:カメラが 動いて いる 時 だけ(許可なし ・ 失敗の 案内に かぶせない)
    @ViewBuilder private var volChip: some View {
        if showVolChip && CameraNoticeRulesV21.showsVolumeChip(camera.status) {
            Label("音量ボタンの長押しでも撮れます", systemImage: "speaker.wave.2").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 14).frame(height: 36).lgGlass(radius: 18)
                .position(x: win.midX, y: win.minY + 96)
                .transition(.opacity).allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var modeOrRecording: some View {
        let y = max(win.minY + 10, layout.y(122)) + 15
        if gesture.isRecording {
            HStack(spacing: 7) {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Circle().fill(Color(hex: "FF3B30")).frame(width: 8, height: 8)
                        .shadow(color: Color(hex: "FF3B30"), radius: 5)
                        .opacity(Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0 ? 1 : 0.25)
                }
                Text(String(format: "%02d:%02d", Int(gesture.elapsed) / 60, Int(gesture.elapsed) % 60))
                    .font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                Text("/ 10").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.55))
            }
            .frame(width: 124, height: 30)
            .background(Capsule().fill(Color(red: 18 / 255, green: 18 / 255, blue: 22 / 255).opacity(0.55)).overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1)))
            .position(x: layout.size.width / 2, y: y)
            .transition(.opacity.combined(with: .scale(scale: 0.94)))
        } else {
            CaptureModeSwitch(mode: mode) { switchMode($0) }
                .scaleEffect(0.85)
                .position(x: win.minX + 14 + 52, y: win.maxY - 28)
                .opacity(appearOpacity)
                .transition(.opacity)
        }
    }

    private var stamp: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            DateStamp(text: Self.stampText(context.date), size: 14)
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

    // MARK: 左のふち(音量ボタン)

    private var volumeEdge: some View {
        let holdingVolume = gesture.source == .volume
        let phase = gesture.phase
        /// F-C-09:たまり具合は 進みを 読む 部品の 中で 決める(本体では 読まない)
        func fill(_ p: Double) -> Double {
            guard holdingVolume else { return 0 }
            switch phase {
            case .holding, .charging: return p
            case .recording: return 1
            case .idle: return 0
            }
        }
        let top = layout.y(150), length = layout.y(250)
        return ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion || holdingVolume)) { context in
                let breath = reduceMotion || holdingVolume ? 1 : 0.35 + 0.65 * (0.5 + 0.5 * cos(context.date.timeIntervalSinceReferenceDate * 2 * .pi / 2.8))
                ZStack(alignment: .bottom) {
                    UnevenRoundedRectangle(bottomTrailingRadius: holdingVolume ? 5 : 3, topTrailingRadius: holdingVolume ? 5 : 3)
                        .fill(LinearGradient(stops: [
                            .init(color: .clear, location: 0), .init(color: Color(red: 1, green: 0.67, blue: 0.43).opacity(0.9), location: 0.3),
                            .init(color: Color(red: 1, green: 0.47, blue: 0.63).opacity(0.9), location: 0.7), .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom))
                    ShutterMeterReader(meter: gesture.meter) { p in
                        UnevenRoundedRectangle(bottomTrailingRadius: 5, topTrailingRadius: 5)
                            .fill(LinearGradient(colors: [Color(hex: "FFD08A"), Color(hex: "FF7A4A")], startPoint: .bottom, endPoint: .top))
                            .scaleEffect(x: 1, y: fill(p), anchor: .bottom)          // 大きさは かえず、たての 倍率だけ
                    }
                }
                .frame(width: holdingVolume ? 9 : 4, height: length)
                .shadow(color: Color(red: 1, green: 0.55, blue: 0.35).opacity(holdingVolume ? 0.9 : 0.7), radius: holdingVolume ? 17 : 9)
                .opacity(breath)
            }
            .padding(.top, top)
            Text("VOL 長押し")
                .font(.system(size: 8, design: .monospaced)).tracking(0.2 * 8)
                .foregroundStyle(Color(red: 1, green: 0.75, blue: 0.59).opacity(0.55))
                .fixedSize()
                .rotationEffect(.degrees(-90))
                .frame(width: 10, height: 70)
                .padding(.leading, 9)
                .padding(.top, layout.y(258))
        }
        .animation(.easeOut(duration: 0.12), value: holdingVolume)
        .opacity(appearOpacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: 下

    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let place, !place.isEmpty { chip(icon: "mappin", text: place, tint: .white) }
                ForEach(tags.prefix(TagRules.maxCount), id: \.self) { tag in chip(icon: nil, text: tag, tint: .white, hash: true) }     // F-C-11:えらんだ(押せる)タグの # は ライム
                if let musicTitle { chip(icon: "music.note", text: musicTitle, tint: .white) }
            }.padding(.horizontal, 16).frame(minWidth: layout.size.width)
        }
        .frame(width: layout.size.width, height: CaptureLayout.tagRowHeight)
        .opacity(appearOpacity)
    }

    /// F-C-02:ファインダーの 下は 1つの 縦の 列(タグ → シャッターの 行 → 説明)。決めうちの 位置で 置かない ので、どの 高さでも 重ならない
    private var bottomStack: some View {
        VStack(spacing: 0) {
            tagRow.padding(.top, CaptureLayout.tagRowTop)
            Spacer(minLength: CaptureLayout.tagToShutterMin)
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
                (hash ? Text("#").foregroundColor(TagHashColor.interactive) + Text(text) : Text(text)).font(.system(size: 13, weight: .bold)).lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 13)
            .frame(height: 32)
            .background(GlassCapsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("タグを なおす")
    }

    /// 左:# → タグへ(シャッターの 行の 左はしから 40pt)
    private var hashButton: some View {
        Button { Haptics.play(.tick); onEditTags() } label: {
            Text("#").font(.system(size: 26, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 56, height: 56).background(Color(hex6: 0x151517), in: Circle())
        }
        .buttonStyle(SquishButtonStyle(pressedScale: 0.9)).accessibilityLabel("タグを なおす")
        .opacity(appearOpacity)
    }

    /// 右:カメラ切りかえ
    private var flipButton: some View {
        Button { flipCamera() } label: {
            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                .rotationEffect(.degrees(flipIcon)).frame(width: 56, height: 56).background(Color(hex6: 0x151517), in: Circle())
        }
        .buttonStyle(SquishButtonStyle(pressedScale: 0.9)).disabled(gesture.isRecording)
        .accessibilityLabel("カメラを きりかえる。いま \(front ? "インカメ" : "外カメ")")
        .opacity(appearOpacity)
    }

    // MARK: シャッター

    /// 写真の 長押しの 最中か(phase は 押した / はなした 時しか かわらない。進みは 読まない)
    private var isHoldingPhoto: Bool { if case .holding = gesture.phase { return true } else { return false } }

    /// 長押しの 進み → なめらかな 0〜1(smoothstep)
    nonisolated static func photoEase(_ k: Double) -> Double { k * k * (3 - 2 * k) }

    private var shutter: some View {
        let video = mode == .video
        let recording = gesture.isRecording
        let late = recording && VideoShutterRules.isWarning(elapsed: gesture.elapsed)
        let holding = isHoldingPhoto
        let dead = left <= 0 && !recording
        return ZStack {
            // 後ろの朝焼けの光(F-C-09:進みは この 部品だけが 読む)
            ShutterMeterReader(meter: gesture.meter) { p in
                let e = holding ? Self.photoEase(p) : 0
                Circle()
                    .fill(RadialGradient(colors: video
                        ? [Color(red: 1, green: 0.43, blue: 0.31).opacity(0.55), Color(red: 1, green: 0.27, blue: 0.43).opacity(0.25), .clear]
                        : [Color(red: 1, green: 0.63, blue: 0.39).opacity(0.62), Color(red: 1, green: 0.43, blue: 0.63).opacity(0.28), .clear],
                        center: .center, startRadius: 0, endRadius: 125))
                    .frame(width: 250, height: 250)
                    .scaleEffect(0.5 + 0.8 * max(e, recording ? 0.6 : 0))
                    .opacity(video || recording ? max(e * 0.95, recording ? 0.6 : 0) : 0)
                    .allowsHitTesting(false)
            }
            ZStack {
                if video || recording {
                    ShutterMeterReader(meter: gesture.meter) { p in
                        let ringProgress: Double = recording ? min(1, gesture.elapsed / VideoRules.maxDuration) : (video ? 0.06 * p : p)
                        ShutterIconV94(progress: video ? 0.06 * p : p, holding: gesture.phase != .idle && !recording, video: video, recording: recording, dead: dead, late: late, snapToken: gesture.snapToken, recordingProgress: ringProgress)
                    }
                } else {
                    // v143:白い 輪(90)+ 白い 丸(70)。押している 間は 丸が 0.86倍(半押し)。リング・ゲージは 出さない
                    ZStack {
                        Circle().strokeBorder(.white, lineWidth: 4).frame(width: 90, height: 90)
                        Circle().fill(.white).frame(width: 70, height: 70)
                            .scaleEffect(gesture.phase == .idle ? 1 : 0.86)
                            .animation(gesture.phase == .idle ? LTMotion.spring : .timingCurve(0.16, 1, 0.3, 1, duration: 0.18), value: gesture.phase == .idle)
                    }.opacity(dead ? 0.35 : 1)
                }
                // 光の輪が1つ はじける
                Circle().strokeBorder(LattagPalette.lime, lineWidth: 2)
                    .frame(width: 112, height: 112)
                    .scaleEffect(snapRing ? 2.4 : 0.6)
                    .opacity(snapRing ? 0 : 0)
                    .animation(snapRing ? .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.52) : nil, value: snapRing)
            }
            .frame(width: 104, height: 104)
            // F-C-02:はじめての 案内は 1つだけ = 上の「音量ボタンの長押しでも撮れます」(v152)。シャッターの 上の 吹き出しと オレンジの 見本の 輪は 出さない
            .animation(.spring(response: 0.38, dampingFraction: 0.6), value: recording)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !pressedScreen { pressedScreen = true; gesture.press(.screen) } }
                    .onEnded { _ in pressedScreen = false; gesture.release(.screen) }
            )
            .accessibilityElement()
            .accessibilityLabel(video ? (recording ? "録画をとめる" : "録画をはじめる") : "長押しで撮る。ピントが合うと撮れます")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { gesture.accessibilityActivate() }
        }
        .opacity(appeared || !playsEntrance ? 1 : 0)
    }

    private var hint: some View {
        let text: String = {
            if let hintOverride { return hintOverride }
            if gesture.isRecording { return VideoShutterRules.isWarning(elapsed: gesture.elapsed) ? "もうすぐ 10びょう" : "はなすと とまる" }
            if case .holding = gesture.phase { return "" }
            if case .charging = gesture.phase { return "○ ○ ○  そのまま" }
            if mode == .photo { return left <= 0 ? "今日は、ここまで" : "長押しで撮る" }
            return ShutterRules.idleHint(mode: mode, left: left)
        }()
        return Text(text)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(hintOverride != nil ? .white : LTColor.ink2)
            .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.8)
            .frame(width: layout.size.width - 20)
            .opacity(appearOpacity)
            .animation(.easeOut(duration: 0.2), value: text)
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
        guard camera.status == .ready, win.contains(layerPoint), !gesture.isBusy else { return }
        tapUnit = CGPoint(x: min(max((layerPoint.x - win.minX) / win.width, 0.08), 0.92), y: min(max((layerPoint.y - win.minY) / win.height, 0.08), 0.92))
        tapShown = true
        tapToken += 1
        let token = tapToken
        LTHaptics.play(.select)
        camera.focus(devicePoint: devicePoint)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { if tapToken == token { tapShown = false } }
    }

    /// ズーム .5 / 1× / 2(外カメで 写真・動画の どちらでも)。超広角が ない 機種と インカメラでは 列ごと 出さない。
    /// 置き場所:ファインダーの 下の 行(左「写真|動画」・右 日付)の 1段 上の まん中。ズームの 下はしと 日付の 上はしを 12pt 以上 あける
    @ViewBuilder private var zoomRow: some View {
        if !front, camera.zoomStops.count > 1, !gesture.isRecording, !gesture.isBusy {
            HStack(spacing: 0) {
                ForEach(camera.zoomStops, id: \.self) { z in
                    Button { guard camera.zoom != z else { return }; LTHaptics.play(.select); camera.setZoom(z) } label: {
                        Text(z.label).font(.system(size: 12, weight: .heavy)).foregroundStyle(camera.zoom == z ? .white : LTColor.ink2)
                            .frame(width: 42, height: 36)
                            .background(camera.zoom == z ? Color.white.opacity(0.22) : .clear, in: Capsule())
                            .frame(width: 43, height: 40).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("ズーム \(z.accessibility)").accessibilityAddTraits(camera.zoom == z ? .isSelected : [])
                }
            }
            .frame(width: CGFloat(camera.zoomStops.count) * 43 + (camera.zoomStops.count == 3 ? 1 : 0), height: 40)
            .ltGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .position(x: win.midX, y: win.maxY - 76)
            .opacity(appearOpacity)
        }
    }

    // MARK: 動き

    /// 音量ボタンの 1回だけの 案内。F-C-01:カメラが はじめて 動いた 時に 出す(許可なしの 間に 使いきらない)
    private func showVolChipOnceReady() {
        guard !volChipSeen, CameraNoticeRulesV21.showsVolumeChip(camera.status) else { return }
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
            // 準備は メインの外。最初の コマが 書けた(録画が 実際に はじまった)瞬間に「ピッ」:rigid → 0.08秒後に soft
            camera.recorder.startRecordingAsync(audio: hasAudio) {
                Haptics.pulse(intensity: 1, sharpness: 0.9)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { Haptics.play(.soft, gap: 0) }
            }
        }
        gesture.onStopRecording = { took, _ in
            let tooShort = !VideoRules.keeps(duration: took)
            camera.recorder.stopRecordingAsync { video in
                DispatchQueue.main.async {
                    camera.recorder.setActive(false)
                    // 録画が 止まった あとに 鳴らす(動画の 音に 振動の 音が 入らないように)
                    guard let video, !tooShort else {
                        Haptics.play(.warn)   // みじかすぎ:やわらかく 2回
                        show("1秒よりみじかいと撮れません", .error)
                        return
                    }
                    Haptics.play(.success)   // おわった:やさしく
                    onRecorded(video)
                }
            }
        }
        if mode == .video { prepareAudio() }
        camera.setVideoLook(mode == .video)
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
        // ごく軽く明るくなるだけ(0.24秒)
        switchGlow = 0.12
        withAnimation(.easeOut(duration: 0.24)) { switchGlow = 0 }
        mode = next
        if next == .video { prepareAudio() }
    }

    private func prepareAudio() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        if status == .notDetermined && !micAsked {
            micAsked = true
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async {
                    if granted { camera.enableAudio { ok in DispatchQueue.main.async { hasAudio = ok } } } else { show("音なし") }
                }
            }
        } else if status == .authorized {
            camera.enableAudio { ok in DispatchQueue.main.async { hasAudio = ok } }
        }
    }

    /// F-G-08:知らせは 1つの 部品(ふつう 2.5秒 ・ エラー 6秒 ・ 読み上げ つき)
    private func show(_ text: String, _ kind: LTToastKind = .note) { toastCenter.show(text, kind: kind) }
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
    static func title(_ k: Kind) -> String { k == .denied ? "カメラがオフになっています" : "カメラをひらけませんでした" }
    static func sub(_ k: Kind) -> String { k == .denied ? "設定でカメラをオンにすると撮れます" : "少し待ってから、もう一度ためしてください" }
    static func button(_ k: Kind) -> String { k == .denied ? "設定をひらく" : "もう一度" }
    /// 2つ目の ボタン(字だけ)。許可なしは 設定から もどった あとに もう一度 たしかめる
    static func secondaryButton(_ k: Kind) -> String? { k == .denied ? "もう一度" : nil }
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
            // 主ボタン(仕様 8.1 = LimeButtonStyle:高さ 56 ・ 角丸 18 ・ ライムの 影 ・ 押すと 0.97)
            Button { Haptics.play(.tick); action() } label: {
                Text(CameraNoticeRulesV21.button(kind)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .buttonStyle(LimeButtonStyle())
            .frame(maxWidth: 280)
            // 字の ボタン(仕様 8.1:14 heavy ・ ink2 ・ 高さ 44 以上)
            if let label = CameraNoticeRulesV21.secondaryButton(kind), let secondaryAction {
                Button { Haptics.play(.tick); secondaryAction() } label: {
                    Text(label).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 20).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
