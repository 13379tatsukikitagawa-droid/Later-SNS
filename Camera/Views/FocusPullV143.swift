import SwiftUI
import AVFoundation

// v143 撮影:ゲージではなく「ピント合わせ」で撮る。見本 screens/45〜48。
// 長押し 1.0秒:四すみの カギが ファインダーの ふちから ピントの 場所の 96pt の 四角へ 寄っていき、絵が いちど ぼけて くっきりする。
// 合った 瞬間 カギが ライムに なり「カシャッ」。途中で はなすと カギが 消えて「もう少し長く」。
// ファインダーを タップ:ピントの 場所を 変える(黄色の カギ・0.45秒 はずむ・コツ・1.1秒で 消える)。
// 音量ボタン(カメラコントロールも)は 既存の `ShutterGesture`(長押しの 状態機械)に 入っている。

enum FocusPullRules {
    /// 写真の 長押しの 長さ(v143:1.0秒)
    static let hold: Double = 1.0

    /// 絵の ぼけ(pt):p=0.3 で 3pt、p=1 で 0
    static func blur(progress p: Double) -> CGFloat {
        let b = p < 0.3 ? p / 0.3 * 3 : 3 * (1 - (p - 0.3) / 0.7)
        return b > 0.05 ? CGFloat(b) : 0
    }

    /// F-C-09:ぼかしの 膜(強さは 固定)の いちばん 濃い 不透明度
    static let hazePeak: Double = 0.6

    /// F-C-09:ぼかしの 膜の 不透明度。ぼけ(blur)と 同じ 形(p=0.3 で いちばん 濃く → p=1 で 0)を 不透明度で なぞる。半径は 動かさない
    static func hazeOpacity(progress p: Double) -> Double {
        Double(blur(progress: max(0, min(1, p)))) / 3 * hazePeak
    }

    /// ふち(内側 18pt)→ ピントの 場所の 96pt の 四角。easeOutCubic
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

/// 四すみの カギ。ファインダーの 上に 重ねる(タップは 下が 受ける)
struct FocusBracketsV143: View {
    enum Phase: Equatable { case idle, pulling, locked, tapped }
    var phase: Phase
    var progress: Double
    /// ファインダーの 中の 場所(0〜1)
    var focus: CGPoint

    var body: some View {
        GeometryReader { geo in
            let p = (phase == .tapped || phase == .locked) ? 1 : progress
            let r = FocusPullRules.rect(in: geo.size, focus: focus, progress: p)
            BracketCornersV143()
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .shadow(color: phase == .locked ? LTColor.lime.opacity(0.8) : .black.opacity(0.45), radius: phase == .locked ? 6 : 3)
                .frame(width: r.width, height: r.height)
                .scaleEffect(phase == .locked ? 0.9 : 1)
                .position(x: r.midX, y: r.midY)
                .opacity(phase == .idle ? 0 : 1)
                .animation(phase == .tapped ? LTMotion.bounce : .easeOut(duration: 0.25), value: phase)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var color: Color {
        switch phase {
        case .tapped: return LTColor.focusTap
        case .locked: return LTColor.lime
        default: return .white
        }
    }
}

/// 四すみだけの 線(腕 22pt・角丸 7)
struct BracketCornersV143: Shape {
    var arm: CGFloat = 22
    var radius: CGFloat = 7

    func path(in r: CGRect) -> Path {
        var p = Path()
        let a = min(arm, r.width / 2, r.height / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY + a))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + a, y: r.minY), radius: radius)
        p.addLine(to: CGPoint(x: r.minX + a, y: r.minY))
        p.move(to: CGPoint(x: r.maxX - a, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + a), radius: radius)
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + a))
        p.move(to: CGPoint(x: r.maxX, y: r.maxY - a))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - a, y: r.maxY), radius: radius)
        p.addLine(to: CGPoint(x: r.maxX - a, y: r.maxY))
        p.move(to: CGPoint(x: r.minX + a, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - a), radius: radius)
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - a))
        return p
    }
}

/// 本物の ピント(AVCaptureDevice)。point は captureDevicePointConverted で 変換した 0〜1 の 点
enum CameraFocus {
    static func focus(_ device: AVCaptureDevice, at point: CGPoint) {
        do {
            try device.lockForConfiguration()
            // 場所を 先に 入れてから、モードを 入れる(逆だと 効かない)
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
            if device.isFocusModeSupported(.autoFocus) { device.focusMode = .autoFocus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = point }
            if device.isExposureModeSupported(.autoExpose) { device.exposureMode = .autoExpose }
            device.unlockForConfiguration()
        } catch { }
    }

    /// 撮った あと・画面を 出た 時は、ふつうの ピントに もどす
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

/// ズーム(.5 / 1× / 2)。外カメだけ
enum CaptureZoom: Int, CaseIterable, Equatable {
    case half, one, two
    var label: String { switch self { case .half: ".5"; case .one: "1×"; case .two: "2" } }
    var accessibility: String { switch self { case .half: "0.5倍"; case .one: "1倍"; case .two: "2倍" } }
}
