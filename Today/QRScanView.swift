import AVFoundation
import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import Vision

// MARK: - カメラ(読みとり・追いかけ・灯り・暗さ)

/// QRの読みとり。読みとりは画面全体(窓は目印)。QRの外形を画面の座標で返し、角かっこが吸いつく。
/// VisionKit の DataScannerViewController は、灯り(トーチ)と「暗い」の判定に必要な
/// カメラの情報を扱えないため、AVCaptureSession で作る(近いQRは、超広角への自動切りかえで読む)。
@MainActor
@Observable
final class QRScanCamera: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    enum Access { case unknown, authorized, denied, unavailable }

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored weak var previewLayer: AVCaptureVideoPreviewLayer?
    @ObservationIgnored private var device: AVCaptureDevice?
    @ObservationIgnored private var monitor: Task<Void, Never>?
    @ObservationIgnored private var lastSeen: Date?

    private(set) var access: Access = .unknown
    /// いま映っているQRの中身・画面の座標での外形・見えはじめた時刻
    private(set) var code: String?
    private(set) var codeRect: CGRect?
    private(set) var codeSince: Date?
    /// 露出が上がりきっても暗い
    private(set) var isDark = false
    private(set) var isTorchOn = false
    var hasTorch: Bool { device?.hasTorch ?? false }
    /// ロックしたあとは、QRを追わない
    var isPaused = false

    #if DEBUG
    /// S107:シミュレータの 見本どり だけ(カメラが ない 端末でも 読む 画面を 出す)
    nonisolated(unsafe) static var debugForcedAccess: Access?
    #endif

    func start() async {
        #if DEBUG
        if let forced = Self.debugForcedAccess { access = forced; return }
        #endif
        var status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            status = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied
        }
        guard status == .authorized else {
            access = .denied
            return
        }
        if session.inputs.isEmpty {
            guard let device = Self.bestDevice(), let input = try? AVCaptureDeviceInput(device: device) else {
                access = .unavailable
                return
            }
            self.device = device
            let output = AVCaptureMetadataOutput()
            session.beginConfiguration()
            if session.canAddInput(input) { session.addInput(input) }
            if session.canAddOutput(output) {
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr]
            }
            session.commitConfiguration()
            configure(device)
        }
        access = .authorized
        let session = self.session
        Task.detached { if !session.isRunning { session.startRunning() } }
        startMonitor()
    }

    func stop() {
        setTorch(false)
        monitor?.cancel()
        monitor = nil
        let session = self.session
        Task.detached { session.stopRunning() }
    }

    func setTorch(_ on: Bool) {
        guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
        isTorchOn = on
    }

    /// 近いものにピントが合うカメラ(超広角を含む仮想カメラ)を優先
    private static func bestDevice() -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
            mediaType: .video,
            position: .back
        ).devices.first
    }

    private func configure(_ device: AVCaptureDevice) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        // 仮想カメラ:ふつうの画角(広角)から始める。近いQRでは、自動で超広角(マクロ)に切りかわる
        if let wide = device.virtualDeviceSwitchOverVideoZoomFactors.first {
            device.videoZoomFactor = CGFloat(truncating: wide)
        }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        device.unlockForConfiguration()
    }

    /// 見えなくなったQRを外す(0.3秒)・暗さを確かめる(0.5秒ごと)
    private func startMonitor() {
        monitor?.cancel()
        monitor = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { return }
                if let lastSeen = self.lastSeen, Date().timeIntervalSince(lastSeen) > 0.3, !self.isPaused {
                    self.code = nil
                    self.codeRect = nil
                    self.codeSince = nil
                    self.lastSeen = nil
                }
                tick += 1
                if tick % 5 == 0, let device = self.device {
                    let maxISO = device.activeFormat.maxISO
                    let dark = !self.isTorchOn && device.iso >= maxISO * 0.9 && device.exposureTargetOffset < -0.5
                    if dark != self.isDark { self.isDark = dark }
                }
            }
        }
    }

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        MainActor.assumeIsolated {
            guard !isPaused, let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject, let value = object.stringValue else { return }
            let now = Date()
            if value != code {
                code = value
                codeSince = now
            }
            codeRect = previewLayer?.transformedMetadataObject(for: object)?.bounds
            lastSeen = now
        }
    }

    /// 写真の中のQRを読む(写真ライブラリの権限は要らない:PhotosPicker で渡されたデータだけ)
    nonisolated static func detectQR(in data: Data) async -> String? {
        await Task.detached {
            guard let image = UIImage(data: data)?.cgImage else { return nil }
            let request = VNDetectBarcodesRequest()
            request.symbologies = [.qr]
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return request.results?.compactMap(\.payloadStringValue).first
        }.value
    }
}

/// カメラの絵(画面いっぱい)
struct QRCameraPreview: UIViewRepresentable {
    let camera: QRScanCamera

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = camera.session
        view.previewLayer.videoGravity = .resizeAspectFill
        camera.previewLayer = view.previewLayer
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

// MARK: - QRを読む画面

/// QRを読む画面(5-2 の置きかえ)。読みとれたら、窓が丸になって、招待を受ける画面の円(同じ264pt)の位置へ動いてつながる。
/// S107:見た目は 友だちの「QRを読む」と 同じ 部品(QRScanPartsS107):上 = ✕ ・「TripのQRを読む」・ ライト /
/// わく = ライムの 光る 角 / 下 = 状態の 1行 ・ 手がかり ・ 写真から | いまの Trip の QR(ある 時だけ)| KEY
struct QRScanView: View {
    let haptics: ExposureHaptics
    /// はじめからパスワードのシートを出す
    let startsWithPassphrase: Bool
    /// 招待の中身を取りに行く(ロックしてから。グループ名は、ロックするまで見せない)
    let prepare: (URL) async -> Result<PreparedInvitation, GroupJoinService.Failure>
    /// 招待を受ける画面 / エラー画面へ
    let onResolved: (Result<PreparedInvitation, GroupJoinService.Failure>) -> Void
    let onClose: () -> Void
    /// S107:まん中の チェキ(いまの Trip)を 外から 決める(見本どり)。nil = 端末の Trip から さがす
    var tripSlotOverride: QRTripSlotS107? = nil

    /// v148 S8:わく 250×250・角 32・中心は 上から 384pt
    static let windowSide: CGFloat = 250

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera = QRScanCamera()
    @State private var lockStart: Date?
    @State private var prepared: Result<PreparedInvitation, GroupJoinService.Failure>?
    @State private var preparedAt: Date?
    @State private var resolved = false
    /// Later の招待ではないQR:外れるまで(または2.5秒)、いちど無視する
    @State private var ignoredCode: String?
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    @State private var showingPassphrase = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoImage: UIImage?
    @State private var hasClipboardURL = false
    @State private var showingPhotoPickerFromDenied = false
    /// S107:いまの Trip(下の まん中の チェキ)。開いた 時に 1回 だけ 決める(毎コマ さがさない)
    @State private var tripSlot: QRTripSlotS107?
    @State private var showsTripQR = false
    @Query private var groups: [LaterGroup]
    @Query private var profiles: [UserProfile]

    var body: some View {
        GeometryReader { proxy in
            let safeTop = proxy.safeAreaInsets.top
            let safeBottom = proxy.safeAreaInsets.bottom
            let size = CGSize(width: proxy.size.width, height: proxy.size.height + safeTop + safeBottom)
            let layout = Layout(size: size, safeTop: safeTop, safeBottom: safeBottom)
            PausableTimeline(minimumInterval: nil, paused: camera.access != .authorized, stopsForReduceMotion: true) { context in
                let tau = lockStart.map { context.date.timeIntervalSince($0) }
                ZStack {
                    if camera.access == .denied || camera.access == .unavailable {
                        deniedView(layout: layout)
                    } else {
                        scanStage(layout: layout, tau: tau, now: context.date)
                    }
                }
                .frame(width: size.width, height: size.height)
                .onChange(of: context.date) { _, date in tick(date) }
            }
            .ignoresSafeArea()
            .sheet(isPresented: $showingPassphrase) {
                PassphraseEntryView(haptics: haptics) { url in
                    showingPassphrase = false
                    // 「見つかった」の強い1回は、パスワードの画面で鳴らしている
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { lock(url, haptic: false) }
                }
                .presentationDetents([.large])                         // F-Z-19:決めうちの 高さを やめる(中は スクロール)
                .presentationBackground(.ultraThinMaterial)
                .presentationCornerRadius(36)
                .presentationDragIndicator(.visible)
                .environment(\.colorScheme, .dark)
            }
        }
        .background(Color.black)
        .onAppear { tripSlot = tripSlotOverride ?? currentTrip.map { QRTripSlotS107(groupID: $0.id, name: $0.name, cover: V64Images.image(key: "tg\($0.id)", data: $0.iconImageData, maxPixel: 480)) } }
        .fullScreenCover(isPresented: $showsTripQR) {
            if let g = currentTrip { TripQRChekiHostV147(group: g, me: UserProfile.current(from: profiles), onClose: { showsTripQR = false }) }
        }
        .task {
            await camera.start()
            if startsWithPassphrase { showingPassphrase = true }
            try? await Task.sleep(for: .seconds(0.5))
            await checkClipboard()
        }
        .onDisappear { camera.stop() }
        .onChange(of: scenePhase) { _, phase in
            // 設定でカメラを許可してもどってきた:そのまま読みとりを始める
            if phase == .active, camera.access == .denied, AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
                Task { await camera.start() }
            }
            if phase == .active, lockStart == nil { Task { await checkClipboard() } }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await readPhoto(item) }
        }
    }

    // MARK: 位置

    struct Layout {
        let size: CGSize
        let safeTop: CGFloat
        let safeBottom: CGFloat

        var headingTop: CGFloat { safeTop + 58 }
        /// 窓の中心(見出しにかからない範囲で、画面のまん中より少し上)
        var windowCenter: CGPoint {
            CGPoint(x: size.width / 2, y: 384)
        }
        /// 招待を受ける画面の円の中心(×の行44 + INVITATION 約14 + 間14 + 半径132)
        var invitationCenter: CGPoint {
            CGPoint(x: size.width / 2, y: safeTop + 44 + 2 + 12 + 14 + QRScanView.windowSide / 2)
        }
        var dockY: CGFloat { size.height - max(safeBottom, 16) - 14 - 34 }
    }

    // MARK: 読みとりの舞台

    @ViewBuilder
    private func scanStage(layout: Layout, tau: Double?, now: Date) -> some View {
        let m = Morph(tau: tau, reduceMotion: reduceMotion || voiceOverEnabled)
        let window = layout.windowCenter
        let side = Self.windowSide
        let circleCenter = CGPoint(
            x: window.x,
            y: window.y + (layout.invitationCenter.y - window.y) * m.move
        )

        // カメラ(写真から読んだときは、窓の中にその写真)
        QRCameraPreview(camera: camera)
            .accessibilityHidden(true)
        if let photoImage {
            Image(uiImage: photoImage)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: m.cornerRadius, style: .continuous))
                .position(window)
        }

        // まわりは、ぼかして暗く(黒58%+ぼかし)。窓の中だけ、カメラの絵がそのまま
        Rectangle()
            .fill(Color.black.opacity(lockStart == nil ? 0.52 : 0.62))                       // わくの 外だけ 黒 52%(ぼかさない)
            .mask(
                Rectangle()
                    .overlay(
                        RoundedRectangle(cornerRadius: m.cornerRadius, style: .continuous)
                            .frame(width: side, height: side)
                            .position(window)
                            .blendMode(.destinationOut)
                    )
                    .compositingGroup()
            )
            .allowsHitTesting(false)

        // パスワードのシートの間は、後ろのカメラを、さらに暗く(78%)
        Color.black.opacity(showingPassphrase ? 0.78 : 0)
            .animation(.easeInOut(duration: 0.3), value: showingPassphrase)
            .allowsHitTesting(false)

        // S107:わくは 友だちの 読む 画面と 同じ ライムの 光る 角(QRScanLensS107)。ロックで 消えて 丸へ
        QRScanLensS107(side: side)
            .position(window)
            .opacity(1 - m.bracketsOut)

        // ロックのあと:まわりが黒に近づく
        Color.black.opacity(0.96 * m.blackout).allowsHitTesting(false)

        // 窓 → 丸:窓の縁がオレンジに光り、中のカメラが消えて、グループの色の丸が現れる
        if tau != nil {
            ZStack {
                RoundedRectangle(cornerRadius: m.cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(m.fill))
                RoundedRectangle(cornerRadius: m.cornerRadius, style: .continuous)
                    .strokeBorder(LTColor.lime.opacity(m.edgeGlow), lineWidth: 2)
                    .shadow(color: LTColor.lime.opacity(0.9 * m.edgeGlow), radius: 14)
                lockedCircle
                    .opacity(m.disc)
                    .scaleEffect(0.86 + 0.14 * m.disc)
            }
            .frame(width: side, height: side)
            .position(circleCenter)
            .allowsHitTesting(false)

            invitationLabels(center: circleCenter, show: m.labels)
        }

        chrome(layout: layout, m: m, now: now)
    }

    /// 取得できたらグループの色・人数の丸。間に合わないときは、ライムの丸のまま待つ
    @ViewBuilder
    private var lockedCircle: some View {
        if case .success(let prepared)? = prepared {
            GroupCircle(
                image: prepared.invitation.iconData.flatMap(UIImage.init(data:)),
                initial: GroupNameRules.initial(of: prepared.invitation.groupName),
                colorIndex: prepared.invitation.colorIndex,
                memberLimit: prepared.invitation.memberLimit,
                litCount: prepared.memberCount,
                diameter: Self.windowSide,
                seatIndex: prepared.seatIndex
            )
            .transition(.opacity)
        } else {
            Circle()
                .fill(RadialGradient(colors: [LTColor.lime, LTColor.lime.opacity(0.55)], center: .center, startRadius: 0, endRadius: 100))
                .frame(width: Self.windowSide * 0.74, height: Self.windowSide * 0.74)
        }
    }

    @ViewBuilder
    private func invitationLabels(center: CGPoint, show: Double) -> some View {
        if case .success(let prepared)? = prepared, show > 0 {
            Text("INVITATION")
                .font(.system(size: 10, design: .monospaced))
                .tracking(0.26 * 10)
                .foregroundStyle(.white.opacity(0.55))
                .position(x: center.x, y: center.y - Self.windowSide / 2 - 20)
                .opacity(show)
            VStack(spacing: 8) {
                Text(prepared.invitation.groupName)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                Text("招待を、ひらいています")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(hex: "BCBBC0"))
            }
            .position(x: center.x, y: center.y + Self.windowSide / 2 + 46)
            .opacity(show)
        }
    }

    // MARK: ×・見出し・状態・ドック

    @ViewBuilder
    private func chrome(layout: Layout, m: Morph, now: Date) -> some View {
        let locked = lockStart != nil
        // 暗い場所:ライトがゆっくり光って(1.8秒)気づかせる。自動では点けない
        let glow = camera.isDark && !camera.isTorchOn && !reduceMotion ? 0.5 + 0.5 * sin(now.timeIntervalSinceReferenceDate * 2 * .pi / 1.8) : 0
        QRScanTopBarS107(title: String(localized: "TripのQRを読む"), hasTorch: camera.hasTorch, torchOn: camera.isTorchOn, torchGlow: glow,
                         onClose: onClose, onTorch: { choose(); camera.setTorch(!camera.isTorchOn) })
            .padding(.horizontal, 16)
            .frame(width: layout.size.width)
            .position(x: layout.size.width / 2, y: layout.safeTop + 28)
            .opacity(1 - m.chromeOut)
            .disabled(locked)

        // 窓の下:状態の一行(読めないQRは 赤い 字)
        Group {
            if let notice { QRScanStatusS107(text: notice, isError: true) }
            else { QRScanStatusS107(text: locked ? String(localized: "見つけた") : String(localized: "TripのQRをわくに")) }
        }
        .frame(width: layout.size.width - 48)
        .position(x: layout.size.width / 2, y: layout.windowCenter.y + Self.windowSide / 2 + 34)
        .opacity(1 - m.headingOut)
        .animation(.easeInOut(duration: 0.25), value: notice)

        VStack(spacing: 18) {
            Spacer()
            // コピーしたリンク
            if hasClipboardURL, !locked {
                clipboardChip.transition(.opacity.combined(with: .offset(y: 8)))
            }
            Text(QRScanLookS107.hint).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2OnPhoto)
                .lineLimit(1).minimumScaleFactor(0.8)
            bottomButtons
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 40)
        .frame(width: layout.size.width, height: layout.size.height)
        .opacity(1 - m.chromeOut)
        .disabled(locked)
    }

    private var clipboardChip: some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .font(LTFont.fixed(13, weight: .semibold))
                .foregroundStyle(LTColor.ink)
            Text("コピーしたリンクが、あります")
                .font(LTFont.ui(12.5, weight: .medium))
                .foregroundStyle(LTColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            // システムの貼り付けボタン(中身を読むのは、押されたときだけ。許可のダイアログが出ない)
            PasteButton(payloadType: URL.self) { urls in
                guard let url = urls.first else { return }
                if let shareURL = InviteConfig.shareURL(from: url) {
                    hasClipboardURL = false
                    lock(shareURL, haptic: true)
                } else {
                    showNotice(String(localized: "Lattagの招待ではありません"))
                }
            }
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(.white)
            .labelStyle(.titleOnly)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(height: 44)
        .ltGlass(in: Capsule())
    }

    /// 下の 丸い ボタン:写真から | いまの Trip の QR(ある 時だけ)| KEY(v98:招待は KEY 1つ)。
    /// Trip が ない 時は まん中を 空けずに 2つを まん中に よせる
    @ViewBuilder
    private var bottomButtons: some View {
        let photo = PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
            QRScanRoundLabelS107(icon: "photo", title: String(localized: "写真から"))
        }
        .simultaneousGesture(TapGesture().onEnded { choose() })
        .accessibilityLabel("写真から")
        let key = Button { choose(); showingPassphrase = true } label: { QRScanRoundLabelS107(icon: "number", title: "KEY") }
            .buttonStyle(HVPress(scale: 0.92))
            .accessibilityLabel("KEYを入れる")
            .accessibilityIdentifier("tripscan.key")
        if let slot = tripSlot {
            HStack(alignment: .center) {
                photo
                Spacer()
                Button { choose(); showsTripQR = true } label: {
                    QRScanChekiS107(caption: slot.name) {
                        ZStack(alignment: .bottomTrailing) {
                            if let c = slot.cover { Image(uiImage: c).resizable().scaledToFill() } else { LTColor.surface3 }
                            Image(systemName: "qrcode").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.limeInk)
                                .frame(width: 22, height: 22).background(LTColor.lime, in: RoundedRectangle(cornerRadius: 5, style: .continuous)).padding(4)
                        }
                    }
                }
                .buttonStyle(HVPress(scale: 0.95))
                .disabled(slot.groupID == nil && tripSlotOverride == nil)
                .accessibilityLabel(String(localized: "このTripのQR"))
                .accessibilityIdentifier("tripscan.mytrip")
                Spacer()
                key
            }
            .padding(.horizontal, 24)
        } else {
            HStack(alignment: .center, spacing: 96) { photo; key }
        }
    }

    /// 端末の Trip から「いま」の 1つ(Trip の 一覧と 同じ きまり:いま 進んで いる Trip の うち 新しい 方)
    private var currentTrip: LaterGroup? {
        let now = Date()
        return groups.filter { !$0.isPersonalSpace && TripHubRules.phase(start: $0.tripStart, end: $0.tripEnd, created: $0.creationDate, now: now).phase == .live }
            .max { ($0.tripStart ?? $0.creationDate) < ($1.tripStart ?? $1.creationDate) }
    }

    // MARK: カメラが使えないとき

    /// S107:友だちの 読む 画面と 同じ 案内の かたまり(HintStateS107)。パスワード(KEY)か 写真からなら 入れる
    private func deniedView(layout: Layout) -> some View {
        QRScanDeniedS107(message: String(localized: "パスワードか、写真からなら、入れます。"), showsSettings: camera.access == .denied, onClose: onClose) {
            VStack(spacing: 12) {
                Button {
                    choose()
                    showingPassphrase = true
                } label: {
                    Text("パスワードで入る")
                        .font(LTFont.ui(16, weight: .bold))
                        .foregroundStyle(LTColor.bg)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Capsule().fill(LTColor.ink))
                }
                .buttonStyle(PressScaleStyle(scale: 0.97))
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    Text("写真から読みとる")
                        .font(LTFont.ui(16, weight: .semibold))
                        .foregroundStyle(LTColor.ink)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Capsule().fill(LTColor.surface3))
                }
                .simultaneousGesture(TapGesture().onEnded { choose() })
                if let notice {
                    Text(notice)
                        .font(LTFont.ui(12.5, weight: .medium))
                        .foregroundStyle(LTColor.ink2)
                }
            }
        }
    }

    // MARK: 動き

    /// ロックからの経過時間 τ(秒)で決まる見た目。Reduce Motion ではクロスフェードだけ
    struct Morph {
        var cornerRadius: CGFloat = 32
        var edgeGlow = 0.0
        var fill = 0.0
        var disc = 0.0
        var move = 0.0
        var blackout = 0.0
        var labels = 0.0
        var chromeOut = 0.0
        var headingOut = 0.0
        var bracketsOut = 0.0

        init(tau: Double?, reduceMotion: Bool) {
            guard let tau else { return }
            func seg(_ a: Double, _ b: Double) -> Double { min(1, max(0, (tau - a) / (b - a))) }
            func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }
            chromeOut = seg(0, 0.25)
            if reduceMotion {
                // 0.3秒のクロスフェードだけ(位置は動かさず、まわりを暗くして丸を出す)
                let f = seg(0, 0.3)
                cornerRadius = 132
                fill = f
                disc = f
                blackout = f
                labels = f
                headingOut = 0
                bracketsOut = f
                move = 1
                return
            }
            // 窓の縁がオレンジに(0.25秒で立ち上がり、0.6秒で消える)
            edgeGlow = tau < 0.25 ? seg(0, 0.25) : 1 - seg(0.25, 0.85)
            // +0.2秒〜:窓が丸に(0.35秒)。中のカメラが消え、グループの色の丸が現れる
            let round = ease(seg(0.2, 0.55))
            cornerRadius = 32 + (132 - 32) * round
            fill = seg(0.2, 0.55)
            disc = ease(seg(0.3, 0.7))
            bracketsOut = seg(0.2, 0.45)
            // +0.45秒〜:まわりが黒に近づき、招待の円の位置へ
            blackout = ease(seg(0.45, 1.05))
            move = ease(seg(0.45, 1.05))
            headingOut = seg(0.45, 0.75)
            // +0.9秒〜:INVITATION・グループ名・「招待を、ひらいています」
            labels = seg(0.9, 1.2)
        }
    }

    // MARK: 読みとり・ロック

    /// 同じQRが約0.25秒、安定して見えていたらロック。Later の招待でなければ、静かに文言だけ
    private func tick(_ now: Date) {
        if let lockStart {
            advanceLock(now: now, since: lockStart)
            return
        }
        guard !showingPassphrase, let code = camera.code, let since = camera.codeSince else {
            if camera.code == nil, ignoredCode != nil { ignoredCode = nil }
            return
        }
        guard now.timeIntervalSince(since) >= 0.25 else { return }
        if let url = URL(string: code), let shareURL = InviteConfig.shareURL(from: url) {
            lock(shareURL, haptic: true)
        } else if let key = TripKeyLink.key(from: code) {
            // v98:Trip の パスの QR(https://later-app-f2606.firebaseapp.com/t/<key>)
            guard ignoredCode != code else { return }
            ignoredCode = code
            Task {
                // F-F-19:/t/<KEY> の KEY → 参加。前の 版の later-social の トークンは 読むだけで KEY に する
                let resolved = await TripLinkV143.key(forToken: key).key
                if let shareURL = try? await GroupInviteService.resolve(passphrase: resolved, timeout: 10) { lock(shareURL, haptic: true) }
                else { showNotice(String(localized: "リンクの期限が切れたか、Tripが見つかりません")) }
            }
        } else if ignoredCode != code {
            // 触覚なし・音なし・揺れなし・リンクも開かない。同じQRで何度も出さない
            ignoredCode = code
            showNotice(String(localized: "Lattagの招待ではありません"))
        }
    }

    private func lock(_ shareURL: URL, haptic: Bool) {
        guard lockStart == nil else { return }
        camera.isPaused = true
        if haptic { haptics.playTransient(intensity: 1.0, sharpness: 0.7) }
        UIAccessibility.post(notification: .announcement, argument: String(localized: "招待を見つけました"))
        noticeTask?.cancel()
        notice = nil
        hasClipboardURL = false
        lockStart = Date()
        Task {
            let result = await prepare(shareURL)
            withAnimation(.easeInOut(duration: 0.3)) {
                prepared = result
                preparedAt = Date()
            }
        }
    }

    /// 丸になり、招待の中身がそろったら、招待を受ける画面へ(中身の入れかえだけ)。
    /// 取得が間に合わないときは、オレンジの丸のまま最長3秒待ち、だめならエラー画面へ
    private func advanceLock(now: Date, since: Date) {
        guard !resolved else { return }
        let tau = now.timeIntervalSince(since)
        let minimum = reduceMotion || voiceOverEnabled ? 0.35 : 1.35
        if let prepared, let preparedAt {
            let shown = now.timeIntervalSince(preparedAt)
            if case .success = prepared, tau >= minimum, shown >= 0.3 {
                resolved = true
                camera.stop()
                onResolved(prepared)
            } else if case .failure = prepared, tau >= 0.6 {
                resolved = true
                camera.stop()
                onResolved(prepared)
            }
        } else if tau >= minimum + 3 {
            resolved = true
            camera.stop()
            onResolved(.failure(.network))
        }
    }

    // MARK: 写真から・コピーしたリンク

    private func readPhoto(_ item: PhotosPickerItem) async {
        defer { photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        guard let string = await QRScanCamera.detectQR(in: data) else {
            showNotice(String(localized: "QRコードが見つかりません"))
            return
        }
        var found: URL?
        if let url = URL(string: string), let shareURL = InviteConfig.shareURL(from: url) { found = shareURL }
        else { found = await TripLinkV143.shareURL(fromScanned: string) }      // v143:Trip の 短い リンクの QR
        guard let shareURL = found else {
            showNotice(String(localized: "Lattagの招待ではありません"))
            return
        }
        // 窓の中に、選んだ写真を出して、同じ流れへ
        photoImage = UIImage(data: data)
        lock(shareURL, haptic: true)
    }

    /// URLらしいものがあるかだけを確かめる(中身は読まない:貼り付けの許可ダイアログが出ない)
    private func checkClipboard() async {
        guard UIPasteboard.general.hasURLs || UIPasteboard.general.hasStrings else {
            hasClipboardURL = false
            return
        }
        let patterns = (try? await UIPasteboard.general.detectedPatterns(for: [\.probableWebURL])) ?? []
        withAnimation(.easeOut(duration: 0.3)) { hasClipboardURL = !patterns.isEmpty }
    }

    private func showNotice(_ text: String) {
        noticeTask?.cancel()
        withAnimation(.easeOut(duration: 0.25)) { notice = text }
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { notice = nil }
        }
    }

    /// ドックを選ぶ:ごく軽く1回(えらぶ)
    private func choose() {
        haptics.playTransient(intensity: 0.3, sharpness: 0.5)
    }
}
