import SwiftUI
import PhotosUI
import UIKit
import AVFoundation

// P25(v81):アイコン = プロフィール写真。写真を えらぶ シート(レンズの プレビュー ・ 大きさ ・ 撮る / ライブラリ / 消す ・ 最近の 写真 ・ これに する)。見本:F11 F12。
// 保存:丸く 切って 512 × 512 ・ JPEG 0.8(= `UserProfile.profileImageData`。今までの 保存 と 同じ 流れ)。写真が 無い 時は 名前の 1文字 + 色。
// 2026-12-09:見た目を Lattag に した。プレビュー = Lattag の アイコンと 同じ「# の まんなかの レンズ」(目もりの 輪 + 名前の セリフ)・
// 撮る / ライブラリ = 下に 段の ある ボタン ・ 最近の 写真 = 小さな チェキの 列。撮るは システムの カメラ でなく IconCameraView(内カメ ・ 丸の 枠 ・ Lattag の シャッター)。

struct IconPickerV81Sheet: View {
    var name: String
    var current: UIImage?
    /// F-E-02:locked = まだ ひらいて いない 写真(今日の 分など)。鍵の 四角に して 押せない(写真は 読まない)
    var recent: [(id: String, image: UIImage?, label: String?, locked: Bool)]
    /// nil = 写真を 消す(1文字 + 色に もどる)
    var onSave: (Data?) -> Void
    var onClose: () -> Void

    @State private var preview: UIImage?
    @State private var zoom: Double = 1
    @State private var picked: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var showsLibrary = false
    @State private var selected: String?
    @State private var removed = false
    /// 写真が かわった 合図(レンズが 小さく 跳ねる)
    @State private var swapToken = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(name: String, current: UIImage?, recent: [(id: String, image: UIImage?, label: String?, locked: Bool)], onSave: @escaping (Data?) -> Void, onClose: @escaping () -> Void) {
        self.name = name; self.current = current; self.recent = recent; self.onSave = onSave; self.onClose = onClose
        _preview = State(initialValue: current)
    }

    @State private var pinchBase: Double = 1
    /// 段階59:絵が 読めた 写真と 鍵の 写真 だけ(空の 四角を 並べない)
    private var shownRecent: [(id: String, image: UIImage?, label: String?, locked: Bool)] { Array(IconPickerRulesS59.shown(recent).prefix(8)) }

    var body: some View {
        VStack(spacing: 0) {
            // 段階59:頭は 部品(題 + 右上の とじる)・ つまみは システム(.ltSheet)
            LTSheetHeader(title: LTCopy.s59IconTitle, onClose: onClose)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    lens.padding(.top, 2)
                    nameAndHint.padding(.top, 2)
                    // 段階59:撮る ・ ライブラリ だけ 同じ 段。消すは 下の 赤い 字の ボタンに 分ける(まちがえて 押さない)
                    HStack(spacing: 10) { cameraButton; libraryButton }
                        .padding(.horizontal, LTSpacing.gutter).padding(.top, 16)
                    // 段階59:最近の 写真が ない 時は 見出しも マスも 出さない(空の 四角を 並べない)
                    if !shownRecent.isEmpty { recentRow.padding(.top, 16) }
                    if preview != nil || current != nil, !removed {
                        Button { LTHaptics.play(.warning); setPreview(nil, removing: true) } label: {
                            Label(LTCopy.s59IconRemove, systemImage: "trash").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.danger)
                                .padding(.horizontal, 20).frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.lt(.button, haptic: nil)).accessibilityIdentifier("icon.remove")
                    }
                }
                .frame(maxWidth: .infinity).padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14) } }   // 下の ふちで ふっと 消える(主ボタンに かからない)
            PrimaryButton(title: LTCopy.s59IconSave, size: .hero, haptic: nil) {
                LTHaptics.play(.success); onSave(removed ? nil : Self.circleData(preview, zoom: zoom)); onClose()
            }.padding(.horizontal, LTSpacing.gutter).padding(.top, 8).padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(LTColor.sheet)
        .environment(\.colorScheme, .dark)
        .photosPicker(isPresented: $showsLibrary, selection: $picked, matching: .images, photoLibrary: .shared())
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { if let d = try? await item.loadTransferable(type: Data.self), let im = UIImage(data: d) { await MainActor.run { setPreview(im); picked = nil; LTHaptics.play(.select) } } }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            IconCameraView { result in
                showsCamera = false
                switch result {
                case .photo(let im): setPreview(im)
                case .library: DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showsLibrary = true }   // カメラが とじて から
                case .cancel: break
                }
            }
        }
    }

    private func setPreview(_ im: UIImage?, id: String? = nil, removing: Bool = false) {
        withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) {
            preview = im; selected = id; removed = removing; zoom = 1; pinchBase = 1
        }
        if im != nil { swapToken &+= 1 }
    }

    // MARK: レンズ(プレビュー)

    private var lens: some View {
        IconLensV(zoom: preview == nil ? nil : zoom, pulse: reduceMotion ? 0 : swapToken) {
            ZStack {
                if let preview { Image(uiImage: preview).resizable().scaledToFill().scaleEffect(zoom).id(ObjectIdentifier(preview)).transition(.opacity) }
                else { LTAvatar(name: name, size: IconLensSpec.window).transition(.opacity) }   // 段階59:写真が ない 時は 人の 丸の 部品(1文字 + 色)
            }
        }
        .contentShape(Circle())
        .gesture(MagnifyGesture().onChanged { v in guard preview != nil else { return }; zoom = IconPickerRulesS59.zoom(base: pinchBase, scale: v.magnification) }
            .onEnded { _ in pinchBase = zoom })
        .onTapGesture(count: 2) { withAnimation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion)) { zoom = 1; pinchBase = 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s59IconTitle)
        .accessibilityValue(preview == nil ? "" : String(format: "%.1f×", zoom))
        .accessibilityAdjustableAction { d in
            zoom = IconPickerRulesS59.zoom(base: zoom, scale: d == .increment ? 1.1 : 1 / 1.1); pinchBase = zoom
        }
    }

    /// 名前(セリフ = 名前は セリフ の きまり)+ ピンチの 1行
    private var nameAndHint: some View {
        VStack(spacing: 6) {
            if !name.isEmpty {
                Text(name).font(LTFont.serif(30)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 40).accessibilityHidden(true)
            }
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.left.and.arrow.down.right").font(LTFont.fixed(10, weight: .heavy))
                Text(LTCopy.s59IconPinch).font(LTFont.ui(12, weight: .bold))
            }
            .foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            .opacity(preview == nil ? 0 : 1)
            .accessibilityHidden(preview == nil)
        }
    }

    // MARK: 撮る ・ ライブラリ(下に 段の ある ボタン)

    private var cameraButton: some View {
        Button { if IconCameraRules.hasCamera { showsCamera = true } else { showsLibrary = true } } label: {   // シミュレータ(カメラが ない)は ライブラリ
            HStack(spacing: 10) {
                LTAppMark(size: 26)
                Text(LTCopy.s59IconCamera).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.bg).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 54).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.ledge(face: LTColor.ink, ledge: LTColor.ink3, radius: LTRadius.button, depth: 4)))
        .accessibilityIdentifier("icon.camera")
    }

    private var libraryButton: some View {
        Button { showsLibrary = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "photo.on.rectangle.angled").font(LTFont.fixed(17, weight: .semibold))
                Text(LTCopy.s59IconLibrary).font(LTFont.ui(15, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(LTColor.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .overlay(RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.lt(.ledge(face: LTColor.surface3, ledge: LTColor.surface1, radius: LTRadius.button, depth: 4)))
        .accessibilityIdentifier("icon.library")
    }

    // MARK: 最近の 写真(小さな チェキ の 列)

    private var recentRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LTCopy.s59IconRecent).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .padding(.horizontal, LTSpacing.l)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Array(shownRecent.enumerated()), id: \.element.id) { i, r in
                        if r.locked { lockedCheki(r.label ?? ProfileRevealRulesV170.lockedNote, tilt: IconPickerRulesS59.tilt(i)) } else {
                            Button { setPreview(r.image, id: r.id) } label: { recentCheki(r, tilt: IconPickerRulesS59.tilt(i)) }
                                .buttonStyle(.lt(.card, haptic: .select))
                        }
                    }
                }
                .padding(.horizontal, LTSpacing.l).padding(.top, 12).padding(.bottom, 14)
            }
            .scrollClipDisabled()
        }
    }

    private func recentCheki(_ r: (id: String, image: UIImage?, label: String?, locked: Bool), tilt: Double) -> some View {
        let chosen = selected == r.id
        return chekiPaper(label: r.label) {
            ZStack {
                LTColor.surface3
                if let im = r.image { Image(uiImage: im).resizable().scaledToFill() }
            }
        }
        .overlay(alignment: .topTrailing) {
            if chosen {
                Image(systemName: "checkmark").font(LTFont.fixed(11, weight: .black)).foregroundStyle(LTColor.paperInk)
                    .frame(width: 24, height: 24).background(LTColor.ink, in: Circle())
                    .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 2))
                    .offset(x: 7, y: -7).transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .rotationEffect(.degrees(chosen ? 0 : tilt))
        .offset(y: chosen ? -6 : 0)
        .animation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion), value: chosen)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    /// F-E-02:まだ ひらいて いない 写真の 場所(鍵の チェキ・押せない)。プロフィールの 鍵の 日と 同じ ミルクの 膜 + 鍵 + その 写真の 1行
    private func lockedCheki(_ note: String, tilt: Double) -> some View {
        chekiPaper(label: nil) {
            ZStack {
                LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 4) {
                    Image(systemName: "lock.fill").font(LTFont.fixed(13, weight: .semibold))
                    Text(note).font(LTFont.ui(12, weight: .heavy)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                }
                .foregroundStyle(LTColor.paperInk2).padding(.horizontal, 5)
            }
        }
        .rotationEffect(.degrees(tilt))
        .accessibilityElement(children: .ignore).accessibilityLabel("まだひらいていない写真。\(note)")
    }

    /// チェキの 紙(写真の 窓 72 ・ 下に 1行)
    private func chekiPaper<P: View>(label: String?, @ViewBuilder photo: () -> P) -> some View {
        VStack(spacing: 0) {
            photo().frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            Text(label ?? " ").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperInk2).lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 72, height: 22)
        }
        .padding(.horizontal, 6).padding(.top, 6)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 8, y: 5)
    }

    /// F-E-02:「最近の 写真」の 中身。ひらいた 写真だけ 絵を 読み、まだの 写真は 鍵(絵を 読まない)
    @MainActor static func recent(from photos: [LaterPhoto], now: Date = Date()) -> [(id: String, image: UIImage?, label: String?, locked: Bool)] {
        let byID = Dictionary(photos.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
        return ProfileRevealRulesV170.iconPicks(photos.map { (id: $0.id.uuidString, takenAt: $0.captureDate) }, now: now).map { pick in
            guard !pick.locked, let p = byID[pick.id] else { return (id: pick.id, image: nil, label: pick.note, locked: true) }    // 鍵の 時の label = その 写真の 1行
            return (id: pick.id, image: V64Images.image(key: "ip\(p.id)", data: p.imageData, maxPixel: 240), label: Calendar.current.isDateInYesterday(p.captureDate) ? String(localized: "きのう") : nil, locked: false)
        }
    }

    /// 丸く 切って 512 × 512(JPEG 0.8)
    static func circleData(_ img: UIImage?, zoom: Double) -> Data? {
        guard let img else { return nil }
        let size = CGSize(width: 512, height: 512)
        let r = UIGraphicsImageRenderer(size: size)
        let out = r.image { _ in
            let s = max(size.width / img.size.width, size.height / img.size.height) * CGFloat(zoom)
            let w = img.size.width * s, h = img.size.height * s
            img.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        return out.jpegData(compressionQuality: 0.8)
    }
}

// MARK: - レンズ(Lattag の アイコン = # の まんなかに レンズ)

/// # の 4本(角丸の 棒を 1つの 形に まとめた 外の 線)。レンズの 外に はみ出す 所だけ 見える
struct IconLensHashShape: Shape {
    var gap: CGFloat
    var bar: CGFloat
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        var out = Path()
        for s: CGFloat in [-1, 1] {
            let h = Path(roundedRect: CGRect(x: r.minX, y: c.y + s * gap - bar / 2, width: r.width, height: bar), cornerRadius: bar / 2, style: .continuous)
            let v = Path(roundedRect: CGRect(x: c.x + s * gap - bar / 2, y: r.minY, width: bar, height: r.height), cornerRadius: bar / 2, style: .continuous)
            out = out.isEmpty ? h.union(v) : out.union(h).union(v)
        }
        return out
    }
}

/// レンズの 目もり(外から 内へ。every ごとに 長い)
struct IconLensTicks: Shape {
    var count = 60
    var every = 5
    var minor: CGFloat = 4
    var major: CGFloat = 8
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        for i in 0..<count {
            let a = Double(i) / Double(count) * 2 * .pi - .pi / 2
            let len = i % every == 0 ? major : minor
            let dx = CGFloat(cos(a)), dy = CGFloat(sin(a))
            p.move(to: CGPoint(x: c.x + dx * R, y: c.y + dy * R))
            p.addLine(to: CGPoint(x: c.x + dx * (R - len), y: c.y + dy * (R - len)))
        }
        return p
    }
}

/// レンズの 大きさ(全体 ・ 胴 ・ 写真の 窓)
enum IconLensSpec {
    static let canvas: CGFloat = 256
    static let barrel: CGFloat = 200
    static let window: CGFloat = 172
}

/// アイコンの プレビュー:# の 棒 → 目もりの 輪(レンズの 胴)→ まるい 写真の 窓。動きは 写真が かわった 時の 小さな 跳ね(scaleEffect)だけ
struct IconLensV<Photo: View>: View {
    /// nil = 大きさの 札を 出さない(写真が ない 時)
    var zoom: Double?
    /// かわった 合図(0 = 動かさない)
    var pulse: Int
    @ViewBuilder var photo: () -> Photo

    private static var canvas: CGFloat { IconLensSpec.canvas }
    private static var barrel: CGFloat { IconLensSpec.barrel }
    private static var window: CGFloat { IconLensSpec.window }

    var body: some View {
        ZStack {
            IconLensHashShape(gap: 78, bar: 25)
                .fill(LinearGradient(colors: [LTColor.surface3, LTColor.surface1], startPoint: .top, endPoint: .bottom))
                .overlay(IconLensHashShape(gap: 78, bar: 25).stroke(LTColor.hairline2, lineWidth: 1))
            ZStack {
                Circle().fill(LinearGradient(colors: [LTColor.surface4, LTColor.bg], startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(LTColor.hairline2, lineWidth: 1)
                IconLensTicks().stroke(LTColor.ink3, style: StrokeStyle(lineWidth: 1.2, lineCap: .round)).padding(3)
                photo().frame(width: Self.window, height: Self.window).clipShape(Circle())
                Circle().strokeBorder(Color.black.opacity(0.7), lineWidth: 3).frame(width: Self.window, height: Self.window)
                // ガラスの つや(上の 左に うすく 1つ)
                Circle().fill(LinearGradient(colors: [.white.opacity(0.13), .clear], startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45)))
                    .frame(width: Self.window - 6, height: Self.window - 6).allowsHitTesting(false)
            }
            .frame(width: Self.barrel, height: Self.barrel)
            .shadow(color: .black.opacity(0.6), radius: 18, y: 12)
            .keyframeAnimator(initialValue: 1.0, trigger: pulse) { c, v in c.scaleEffect(v) } keyframes: { _ in
                KeyframeTrack { CubicKeyframe(0.95, duration: 0.1); CubicKeyframe(1.02, duration: 0.16); CubicKeyframe(1, duration: 0.14) }
            }
            if let zoom {
                Text(String(format: "%.1f×", zoom)).font(LTFont.label(11)).foregroundStyle(LTColor.ink)
                    .contentTransition(.numericText(value: zoom))
                    .padding(.horizontal, 9).frame(height: 22)
                    .background(LTColor.surface1, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
                    .offset(y: -Self.barrel / 2)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: Self.canvas, height: Self.canvas)
    }
}

// MARK: - アイコンを 撮る カメラ(Lattag の カメラ)

/// アイコンの カメラの 決まり
nonisolated enum IconCameraRules {
    /// この 端末に カメラが あるか(シミュレータ = なし → ライブラリ)
    static var hasCamera: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
            || AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }
    /// タップの あと ライムが 下から たまる 時間(撮る 合図。長押しは いらない)
    static let charge: Double = 0.32
    /// 撮った 1枚の 大きさ(まんなかの 正方形 ・ 長さの 上限)。アイコンは 512 に 切る ので 大きく 持たない
    static let maxSide: CGFloat = 1080
    /// ファインダーの 中の 丸の 余白
    static let ringInset: CGFloat = 22

    /// まんなかを 正方形に 切る(ファインダーの 見えて いる 所 = 写真の まんなかの 正方形)
    nonisolated static func square(_ img: UIImage, maxSide: CGFloat = maxSide) -> UIImage {
        let side = max(1, min(maxSide, min(img.size.width, img.size.height)))
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).image { _ in
            let s = max(side / img.size.width, side / img.size.height)
            let w = img.size.width * s, h = img.size.height * s
            img.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
    }
}

/// アイコンを 撮る 画面:黒 ・ 内カメ ・ 正方形の ファインダーに 丸の 枠(目もり)・ Lattag の シャッター(タップで ライムが たまって 撮る)・ 撮りなおす / この写真にする。
/// 毎日の 3枚には 数えない:写真は この 画面から シートへ 返す だけ(撮影の 保存 ・ 送る しくみを 通らない)。
struct IconCameraView: View {
    enum Result { case photo(UIImage), library, cancel }

    /// DEBUG の 見本:カメラの かわりに 出す 絵(シミュレータには 映像が ない)
    var debugStill: UIImage? = nil
    var done: (Result) -> Void

    @StateObject private var camera = CaptureCameraModel()
    @State private var shot: UIImage?
    @State private var charge = 0.0
    @State private var charging = false
    @State private var snap = 0
    @State private var flash = 0
    @State private var flipTurns = 0.0
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var usesDebugStill: Bool { debugStill != nil }
    private var notice: CameraNoticeRulesV21.Kind? { usesDebugStill || shot != nil ? nil : CameraNoticeRulesV21.kind(for: camera.status) }
    private var canShoot: Bool { shot == nil && (usesDebugStill || camera.status == .ready) }

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width - 24, g.size.height * 0.56)
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 8)
                Text(LTCopy.s59IconCamGuide).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .lineLimit(1).minimumScaleFactor(0.8).padding(.bottom, 14)
                    .opacity(notice == nil && shot == nil ? 1 : 0)
                viewfinder(side: side)
                Spacer(minLength: 8)
                controls.frame(height: 112)
                Text(failed ? LTCopy.s63CameraFailed : LTCopy.s59IconCamHint)
                    .font(LTFont.ui(13, weight: .bold)).foregroundStyle(failed ? LTColor.ink : LTColor.ink2)
                    .lineLimit(1).minimumScaleFactor(0.8).frame(height: 20).padding(.top, 6).padding(.bottom, 10)
                    .opacity(shot == nil && notice == nil ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: failed)
            }
            .frame(maxWidth: .infinity)
        }
        .background(LTColor.bg.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "debugIconShot"), let debugStill { shot = IconCameraRules.square(debugStill) }   // 撮った あとの 見た目(`-debugIconShot YES`)
            #endif
            guard !usesDebugStill else { return }
            #if DEBUG
            switch UserDefaults.standard.string(forKey: "debugCameraStatus") {
            case "denied": camera.debugForce(.denied); return
            case "failed": camera.debugForce(.failed); return
            default: break
            }
            #endif
            camera.setCameraPosition(.front)      // 組み立ての 前に 内カメを えらぶ(鏡に して 撮る)
            camera.start()
        }
        .onDisappear { camera.stop() }
    }

    private var topBar: some View {
        HStack {
            LTCloseButton { done(.cancel) }
            Spacer(minLength: 0)
            Text(LTCopy.s59IconTitle).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Color.clear.frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize)
        }
        .padding(.horizontal, 12).padding(.top, 6)
    }

    // MARK: ファインダー

    private func viewfinder(side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        let ring = side - IconCameraRules.ringInset * 2
        return ZStack {
            LTColor.surface1
            if let shot { Image(uiImage: shot).resizable().scaledToFill().transition(.opacity) }
            else if let debugStill { Image(uiImage: debugStill).resizable().scaledToFill() }
            else if notice == nil { CameraPreviewRepresentable(session: camera.session) }
            if let notice {
                VStack(spacing: 4) {
                    CameraNoticeV21(kind: notice, action: {
                        if notice == .denied, let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } else { camera.retry() }
                    }, secondaryAction: { camera.retry() })
                    Button { done(.library) } label: {
                        Label(LTCopy.s59IconLibrary, systemImage: "photo.on.rectangle.angled").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                            .padding(.horizontal, 20).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.lt(.button))
                }
            } else {
                // 丸の 外を くらく(アイコンに なる 所 だけ あかるい)+ 丸の 線 + 目もり
                Rectangle().fill(Color.black.opacity(0.5))
                    .mask { Rectangle().overlay(Circle().frame(width: ring, height: ring).blendMode(.destinationOut)).compositingGroup() }
                    .allowsHitTesting(false)
                Circle().strokeBorder(LTColor.ink.opacity(0.9), lineWidth: 1.5).frame(width: ring, height: ring)
                IconLensTicks(count: 72, every: 6, minor: 4, major: 9).stroke(LTColor.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                    .frame(width: ring + 18, height: ring + 18).rotationEffect(.degrees(flipTurns * 30))
                    .allowsHitTesting(false)
            }
            // 撮った 瞬間の 白い 光(不透明度 だけ)
            LTColor.ink.allowsHitTesting(false)
                .keyframeAnimator(initialValue: 0.0, trigger: flash) { c, v in c.opacity(v) } keyframes: { _ in
                    KeyframeTrack { LinearKeyframe(reduceMotion ? 0.4 : 0.85, duration: 0.05); CubicKeyframe(0, duration: 0.4) }
                }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LTColor.hairline2, lineWidth: 1))
        .animation(.easeOut(duration: 0.25), value: shot != nil)
    }

    // MARK: 下の 段(撮る 前:ライブラリ ・ シャッター ・ 切りかえ / 撮った あと:撮りなおす ・ この写真にする)

    @ViewBuilder private var controls: some View {
        if shot == nil {
            ZStack {
                HStack(spacing: 0) {
                    Button { done(.library) } label: {
                        Image(systemName: "photo.on.rectangle.angled").font(LTFont.fixed(19, weight: .semibold)).foregroundStyle(LTColor.ink)
                            .frame(width: 56, height: 56).background(LTColor.surface2, in: Circle())
                            .overlay(Circle().strokeBorder(LTColor.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.lt(.icon)).accessibilityLabel(LTCopy.s59IconLibrary)
                    Spacer(minLength: 0)
                    Button { flip() } label: {
                        Image(systemName: "arrow.triangle.2.circlepath").font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(LTColor.ink)
                            .rotationEffect(.degrees(flipTurns * 180)).frame(width: 56, height: 56).background(LTColor.surface2, in: Circle())
                            .overlay(Circle().strokeBorder(LTColor.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.lt(.icon, haptic: nil)).disabled(charging || usesDebugStill == false && camera.status != .ready)
                    .accessibilityLabel(LTCopy.s63CameraFlip)
                }
                .padding(.horizontal, 40)
                Button { shoot() } label: {
                    ShutterIconV94(progress: charge, holding: charging, video: false, recording: false, dead: !canShoot, late: false, snapToken: snap)
                        .frame(width: 104, height: 104).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.icon, haptic: nil))
                .accessibilityLabel(LTCopy.tagShootA11y).accessibilityIdentifier("iconCamera.shutter")
            }
            .transition(.opacity)
        } else {
            HStack(spacing: 12) {
                PrimaryButton(title: LTCopy.s59IconCamRetake, kind: .gray) { retake() }
                PrimaryButton(title: LTCopy.s59IconCamUse, kind: .lime, haptic: .success) { if let shot { done(.photo(shot)) } }
            }
            .padding(.horizontal, 20)
            .transition(.opacity)
        }
    }

    private func flip() {
        guard !usesDebugStill, camera.status == .ready else { return }
        LTHaptics.play(.select)
        withAnimation(LTMotion.motion(LTMotion.spring, reduceMotion: reduceMotion)) { flipTurns += 1 }
        camera.setCameraPosition(camera.cameraPosition == .front ? .back : .front)
    }

    private func retake() {
        withAnimation(.easeOut(duration: 0.2)) { shot = nil; failed = false }
        charge = 0
    }

    /// タップ → ライムが 下から たまる(0.32秒 ・ 視差効果を減らす では すぐ)→ カシャッ → 撮る
    private func shoot() {
        guard canShoot, !charging else { LTHaptics.play(.warning); return }
        failed = false
        charging = true
        Task { @MainActor in
            if !reduceMotion {
                let start = Date()
                while true {
                    let k = min(1, Date().timeIntervalSince(start) / IconCameraRules.charge)
                    charge = k
                    if k >= 1 { break }
                    try? await Task.sleep(for: .milliseconds(16))
                }
            }
            snap &+= 1; flash &+= 1
            LTHaptics.play(.shutter)
            if let debugStill { finish(IconCameraRules.square(debugStill)); return }
            camera.takePhoto { s in
                guard let full = s?.full else { charging = false; charge = 0; failed = true; return }
                Task {   // 正方形に 切るのは メインの 外(4032 × 3024 を 1080 へ)
                    let sq = await Task.detached(priority: .userInitiated) { IconCameraRules.square(full) }.value
                    finish(sq)
                }
            }
        }
    }

    private func finish(_ img: UIImage) {
        withAnimation(.easeOut(duration: 0.25)) { shot = img }
        charging = false; charge = 0
    }
}

/// 段階59:アイコンの 大きさ(ピンチ)。1〜3 倍の 間
enum IconPickerRulesS59 {
    static let range: ClosedRange<Double> = 1...3
    static func zoom(base: Double, scale: Double) -> Double { min(range.upperBound, max(range.lowerBound, base * scale)) }
    /// 最近の 写真の うち 並べる 物(鍵 か 絵が ある 物)
    static func shown<T>(_ items: [(id: String, image: T?, label: String?, locked: Bool)]) -> [(id: String, image: T?, label: String?, locked: Bool)] {
        items.filter { $0.locked || $0.image != nil }
    }
    /// 最近の チェキの かたむき(紙 だけ かたむける ・ ±3° まで)
    static func tilt(_ i: Int) -> Double { [-2.5, 1.8, -1.2, 2.6, -2, 1.2][((i % 6) + 6) % 6] }
}
