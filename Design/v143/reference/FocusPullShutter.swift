import SwiftUI
import AVFoundation
import AVKit

// v143 撮影：ゲージではなく「ピント合わせ」で撮る — 参考実装（指示書 4-12 / スクショ 45〜48）
//
// ・シャッター：白い輪 90pt（内側に 4pt の白い線）＋ まんなかの白い丸 70pt。押している間は丸が 0.86倍（半押し）
//   リング・ゲージ・数字は出さない
// ・長押し 1.0秒：四すみのカギ（腕 22pt・線 2.5pt・角丸 7・白）が、ファインダーのふち（内側 18pt）から
//   ピントの場所の 96pt の四角へ寄っていく（easeOutCubic）
// ・絵は p=0.3 で 3pt までぼけて、p=1 でくっきり（ピントが合う感じ）
//   ※ 実機では本物のピント合わせ（.autoFocus）も起きるので、ぼかしは実機で見て弱めてよい
// ・合った瞬間：カギがライム＋光って 0.9倍 → カシャッ → 撮る（写真は見せない。ミルク色の板が左下のフィルムへ飛ぶ）
// ・途中ではなす：カギが消えて、下の一言が「もう少し長く」。振動はすっと止める（warning は鳴らさない）
// ・ファインダーをタップ：ピントの場所を変える（カギが黄色 #FFD84D・0.45秒はずむ・コツ）。1.1秒で消える
// ・今日の3枚を撮りきった後に押した：.warning だけ
// ・音量ボタン（カメラコントロールも）でも同じ長押しができる（下の CameraButtonHold）

@MainActor
final class FocusPullModel: ObservableObject {
    enum Phase { case idle, pulling, locked, tapped }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var progress: Double = 0            // 0→1（1.0秒）
    @Published private(set) var focus = CGPoint(x: 0.5, y: 0.5) // ファインダーの中の場所（0〜1）
    @Published private(set) var hint: String? = "長押しで撮る"

    let duration: Double = 1.0
    var canShoot: () -> Bool = { true }
    /// ピントの場所が決まった時（タップ・長押しのはじまり）。CameraFocus.focus(...) につなぐ
    var onFocusPoint: (CGPoint) -> Void = { _ in }
    /// 既存の撮影処理をそのまま使う
    var onCapture: () -> Void = {}

    private var task: Task<Void, Never>?
    private var tapReset: Task<Void, Never>?

    /// ファインダーをタップ（unit は 0〜1）
    func tap(at unit: CGPoint) {
        guard phase != .pulling else { return }
        focus = CGPoint(x: min(max(unit.x, 0.08), 0.92), y: min(max(unit.y, 0.08), 0.92))
        phase = .tapped
        LattagHaptics.shared.play(.select)
        onFocusPoint(focus)
        tapReset?.cancel()
        tapReset = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.1))
            if !Task.isCancelled, self.phase == .tapped { self.phase = .idle }
        }
    }

    /// 指が触れた（音量ボタンの押しはじめも）
    func begin() {
        guard phase != .pulling else { return }
        guard canShoot() else { LattagHaptics.shared.play(.warning); return }
        tapReset?.cancel()
        phase = .pulling; progress = 0; hint = nil
        onFocusPoint(focus)
        LattagHaptics.shared.beginHold()
        let start = Date()
        task?.cancel()
        task = Task { @MainActor in
            while !Task.isCancelled {
                let p = min(1, Date().timeIntervalSince(start) / self.duration)
                self.progress = p
                LattagHaptics.shared.updateHold(progress: p)
                if p >= 1 { self.lock(); break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    /// 指をはなした（1.0秒より前なら撮らない）
    func end() {
        guard phase == .pulling else { return }
        task?.cancel()
        LattagHaptics.shared.cancelHoldSmoothly()
        phase = .idle; progress = 0; hint = "もう少し長く"
    }

    private func lock() {
        LattagHaptics.shared.endHold()
        phase = .locked
        LattagHaptics.shared.play(.shutter)   // 白く光るのと同時
        onCapture()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.26))
            self.phase = .idle; self.progress = 0
        }
    }

    /// 絵のぼけ（pt）：p=0.3 で 3pt、p=1 で 0
    var viewfinderBlur: CGFloat {
        guard phase == .pulling else { return 0 }
        let p = progress
        let b = p < 0.3 ? p / 0.3 * 3 : 3 * (1 - (p - 0.3) / 0.7)
        return b > 0.05 ? CGFloat(b) : 0
    }
}

/// 四すみのカギ。ファインダーの上に重ねる（タップは下のファインダーが受ける）
struct FocusBrackets: View {
    @ObservedObject var model: FocusPullModel

    var body: some View {
        GeometryReader { geo in
            let p = (model.phase == .tapped || model.phase == .locked) ? 1 : model.progress
            let r = Self.rect(in: geo.size, focus: model.focus, progress: p)
            BracketCorners()
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .shadow(color: model.phase == .locked ? LTColor.lime.opacity(0.8) : .black.opacity(0.45),
                        radius: model.phase == .locked ? 6 : 3)
                .frame(width: r.width, height: r.height)
                .scaleEffect(model.phase == .locked ? 0.9 : 1)
                .position(x: r.midX, y: r.midY)
                .opacity(model.phase == .idle ? 0 : 1)
                .animation(model.phase == .tapped ? LTMotion.bounce : .easeOut(duration: 0.25), value: model.phase)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var color: Color {
        switch model.phase {
        case .tapped: return LTColor.focusTap
        case .locked: return LTColor.lime
        default:      return .white
        }
    }

    /// ふち（内側 18pt）→ ピントの場所の 96pt の四角。easeOutCubic
    static func rect(in size: CGSize, focus: CGPoint, progress p: Double) -> CGRect {
        let e = CGFloat(1 - pow(1 - p, 3))
        let s: CGFloat = 96
        let x0: CGFloat = 18, y0: CGFloat = 18, w0 = size.width - 36, h0 = size.height - 36
        let cx = min(max(focus.x * size.width, s / 2 + 10), size.width - s / 2 - 10)
        let cy = min(max(focus.y * size.height, s / 2 + 10), size.height - s / 2 - 10)
        let x1 = cx - s / 2, y1 = cy - s / 2
        return CGRect(x: x0 + (x1 - x0) * e, y: y0 + (y1 - y0) * e,
                      width: w0 + (s - w0) * e, height: h0 + (s - h0) * e)
    }
}

/// 四すみだけの線（腕 22pt・角丸 7）
struct BracketCorners: Shape {
    var arm: CGFloat = 22
    var radius: CGFloat = 7

    func path(in r: CGRect) -> Path {
        var p = Path()
        let a = min(arm, r.width / 2, r.height / 2)
        // 左上
        p.move(to: CGPoint(x: r.minX, y: r.minY + a))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + a, y: r.minY), radius: radius)
        p.addLine(to: CGPoint(x: r.minX + a, y: r.minY))
        // 右上
        p.move(to: CGPoint(x: r.maxX - a, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + a), radius: radius)
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + a))
        // 右下
        p.move(to: CGPoint(x: r.maxX, y: r.maxY - a))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - a, y: r.maxY), radius: radius)
        p.addLine(to: CGPoint(x: r.maxX - a, y: r.maxY))
        // 左下
        p.move(to: CGPoint(x: r.minX + a, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - a), radius: radius)
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - a))
        return p
    }
}

/// シャッター（リングなし）。押している間は「半押し」で丸が 0.86倍
struct FocusShutterButton: View {
    @ObservedObject var model: FocusPullModel
    @GestureState private var pressing = false

    var body: some View {
        ZStack {
            Circle().strokeBorder(.white, lineWidth: 4)
            Circle().fill(.white).frame(width: 70, height: 70)
                .scaleEffect(pressing ? 0.86 : 1)
                .animation(pressing ? .timingCurve(0.16, 1, 0.3, 1, duration: 0.18) : LTMotion.spring, value: pressing)
        }
        .frame(width: 90, height: 90)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($pressing) { _, s, _ in s = true }
                .onChanged { _ in if model.phase != .pulling && model.phase != .locked { model.begin() } }
                .onEnded { _ in model.end() }
        )
        .accessibilityLabel("長押しで撮る（ピントが合うと撮れる）")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "撮る") { model.begin() }   // VoiceOver：長押しなしでも始められる
    }
}

/// 音量ボタン（カメラコントロールも）でも同じ長押し。iOS 18〜。既存の仕組みがあればそちらを使う（Phase 0 で報告）
struct CameraButtonHold: ViewModifier {
    let model: FocusPullModel
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onCameraCaptureEvent { event in
                switch event.phase {
                case .began:              model.begin()
                case .ended, .cancelled:  model.end()
                @unknown default:         break
                }
            }
        } else {
            content
        }
    }
}

/// 本物のピント（AVCaptureDevice）
/// point は AVCaptureVideoPreviewLayer.captureDevicePointConverted(fromLayerPoint:) で変換した 0〜1 の点
enum CameraFocus {
    static func focus(_ device: AVCaptureDevice, at point: CGPoint) {
        do {
            try device.lockForConfiguration()
            // 場所を先に入れてから、モードを入れる（逆だと効かない）
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
            if device.isFocusModeSupported(.autoFocus) { device.focusMode = .autoFocus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = point }
            if device.isExposureModeSupported(.autoExpose) { device.exposureMode = .autoExpose }
            device.unlockForConfiguration()
        } catch { }
    }

    /// 撮ったあと・画面を出た時は、ふつうのピントにもどす
    static func reset(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            let center = CGPoint(x: 0.5, y: 0.5)
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = center }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = center }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            device.unlockForConfiguration()
        } catch { }
    }
}

// 組み立ての例
//
// @StateObject private var focus = FocusPullModel()
// ZStack {
//     CameraPreview(session: camera.session)              // 既存のプレビュー
//         .blur(radius: focus.viewfinderBlur)             // 効かない時は UIVisualEffectView を重ねて強さを変える
//         .onTapGesture(coordinateSpace: .local) { pt in focus.tap(at: unitPoint(pt)) }
//     FocusBrackets(model: focus)
// }
// FocusShutterButton(model: focus)
// .modifier(CameraButtonHold(model: focus))
// .onAppear {
//     focus.canShoot = { camera.shotsToday < 3 }
//     focus.onFocusPoint = { unit in camera.focus(atPreviewUnitPoint: unit) }   // 中で CameraFocus.focus(...)
//     focus.onCapture = { camera.capture() }                                     // 既存の撮影処理
// }
