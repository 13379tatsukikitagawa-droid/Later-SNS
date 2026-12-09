import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Photos
import SwiftUI
import UIKit

// MARK: - 円(グループの顔 + 点の輪)

/// グループは「点の輪」。点の数 = 人数の上限、光る点 = いる人。作成から加入まで、この見え方で一貫させる。
/// 中は(下から)オーラ → 写真 → 頭文字 → 光沢。リングは120秒で1周(視差効果を減らす=止める)。
struct GroupCircle: View {
    var image: UIImage?
    let initial: String
    let colorIndex: Int
    let memberLimit: Int
    let litCount: Int
    let diameter: CGFloat
    var rotates = true
    /// 招待を受ける画面:あなたの席(点線のオレンジの点)。nil なら出さない
    var seatIndex: Int?
    /// 席への到着(0〜1 で、オレンジに跳ねて白に)。nil なら到着前
    var arrival: Double?
    /// 到着のあと、ほかの点が時計まわりに順番にきらっと光る(秒)
    var sparkleTime: Double?
    /// 誰かが入った(③):その点がオレンジで現れて白に変わり、輪が広がる
    var popStart: Date?
    var popIndex = 0
    /// エラー画面:彩度を落として薄く
    var faded = false
    /// 円板のぽんと跳ねる量(1 = 通常)
    var discScale: CGFloat = 1
    /// 写真の「現像」(0 = ぼかし・うす白・低い彩度 → 1 = くっきり)
    var develop: Double = 1
    /// まわりの点と線の色(白い地の画面では濃い色を渡す)
    var ringInk: Color = .white

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotationStart = Date()

    private var discDiameter: CGFloat { diameter * 0.74 }

    var body: some View {
        let colors = GroupRingMath.auraPalettes[(GroupPalette.isValid(colorIndex) ? colorIndex : 0)]
        PausableTimeline(minimumInterval: nil, paused: !(rotates && !reduceMotion) && popStart == nil, stopsForReduceMotion: false) { context in
            let now = context.date
            ZStack {
                ring(now: now)
                disc(colors: colors)
                    .scaleEffect(discScale)
            }
            .frame(width: diameter, height: diameter)
        }
        .saturation(faded ? 0.2 : 1)
        .opacity(faded ? 0.5 : 1)
        .accessibilityElement()
        .accessibilityLabel("グループの顔")
        .accessibilityValue(HomeV134Rules.spokenTripSeats(litCount, of: memberLimit))     // F-Z-24:「5人中3人」
    }

    private func disc(colors: [Color]) -> some View {
        let d = discDiameter
        return ZStack {
            // オーラ
            colors[2]
            Circle().fill(colors[0]).frame(width: d * 0.85).offset(x: -d * 0.2, y: -d * 0.16).blur(radius: d * 0.2)
            Circle().fill(colors[1]).frame(width: d * 0.75).offset(x: d * 0.22, y: d * 0.2).blur(radius: d * 0.2)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .blur(radius: 16 * (1 - develop))
                    .saturation(0.3 + 0.7 * develop)
                    .overlay(Color.white.opacity(0.35 * (1 - develop)))
            } else {
                Text(initial)
                    .font(.system(size: d * 0.42, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .contentTransition(.opacity)
            }
            // 光沢:左上から白の放射+下から暗い放射
            RadialGradient(colors: [.white.opacity(0.3), .clear], center: UnitPoint(x: 0.25, y: 0.18), startRadius: 0, endRadius: d * 0.6)
            RadialGradient(colors: [.black.opacity(0.28), .clear], center: UnitPoint(x: 0.5, y: 1.05), startRadius: 0, endRadius: d * 0.55)
        }
        .frame(width: d, height: d)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func ring(now: Date) -> some View {
        let rotation = (rotates && !reduceMotion && arrival == nil && seatIndex == nil)
            ? now.timeIntervalSince(rotationStart) / 120 * 2 * .pi : 0
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = diameter / 2 - 6
            context.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(ringInk.opacity(ringInk == .white ? 0.08 : 0.16)), lineWidth: 1)
            let total = GroupPalette.clampLimit(memberLimit)
            for i in 0..<total {
                let angle = GroupRingMath.angle(index: i, total: total) + rotation
                let p = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if i == seatIndex {
                    drawSeat(at: p, in: &context)
                    continue
                }
                if i < litCount {
                    var r: CGFloat = 3
                    var color = ringInk
                    var opacity = 1.0
                    if let sparkleTime {
                        // 到着のあと、0.07秒ずつ遅れて、半径 +1.6pt
                        let u = min(1, max(0, (sparkleTime - Double(i) * 0.07) / 0.25))
                        let bump = sin(u * .pi)
                        r += 1.6 * bump
                        opacity = 0.85 + 0.15 * bump
                    }
                    if let popStart, i == popIndex, !reduceMotion {
                        let t = now.timeIntervalSince(popStart)
                        let grow = min(1, max(0, t / 0.9))
                        r *= grow < 0.35 ? 0.2 + 2.5 * (grow / 0.35) : 2.7 - 1.7 * HomeMotion.ease((grow - 0.35) / 0.65)
                        color = grow < 0.6 ? Color(hex: "FFB26E") : ringInk
                        let ringU = min(1, max(0, t / 1.2))
                        if ringU < 1 {
                            let rr = 3 * (1 + 5 * ringU)
                            context.stroke(Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2)),
                                           with: .color(Color(hex: "FFB26E").opacity(0.8 * (1 - ringU))), lineWidth: 1.3)
                        }
                    }
                    context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(opacity)))
                } else {
                    let r: CGFloat = 2
                    context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(ringInk.opacity(ringInk == .white ? 0.24 : 0.32)))
                }
            }
        }
        .frame(width: diameter + 40, height: diameter + 40)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// あなたの席:点線のオレンジの点 → 到着でオレンジに跳ねて(半径×2.7)白に
    private func drawSeat(at p: CGPoint, in context: inout GraphicsContext) {
        let orange = Color(hex: "FFB26E")
        guard let arrival else {
            let r: CGFloat = 4.5
            context.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                           with: .color(orange), style: StrokeStyle(lineWidth: 1.3, dash: [2, 2]))
            return
        }
        let u = min(1, max(0, arrival))
        let scale: CGFloat = u < 0.3 ? 1 + 1.7 * CGFloat(u / 0.3) : 2.7 - 1.7 * CGFloat(HomeMotion.ease((u - 0.3) / 0.7))
        let r = 3 * scale
        let color = u < 0.6 ? orange : Color.white
        context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
    }

    /// 席(=次に光る点)の、円の中心からの位置。光の玉の行き先の計算に使う
    static func seatOffset(index: Int, memberLimit: Int, diameter: CGFloat) -> CGSize {
        let total = GroupPalette.clampLimit(memberLimit)
        let angle = GroupRingMath.angle(index: index, total: total)
        let radius = diameter / 2 - 6
        return CGSize(width: cos(angle) * radius, height: sin(angle) * radius)
    }
}

// MARK: - 顔の画像(切り出し・色あい)

/// 色あい:そのまま / あたたか / しずか / モノクロ
enum FaceTone: String, CaseIterable, Identifiable {
    case original, warm, calm, mono
    var id: String { rawValue }
    var label: String {
        switch self {
        case .original: return String(localized: "そのまま")
        case .warm: return String(localized: "あたたか")
        case .calm: return String(localized: "しずか")
        case .mono: return String(localized: "モノクロ")
        }
    }
}

/// 顔の画像を作る。プレビューと保存で同じ関数を使う(=同じ結果になる)。
enum FaceImageRenderer {
    static let outputSide: CGFloat = 1024
    static let scaleRange: ClosedRange<CGFloat> = 1.0...2.2
    private static let context = CIContext()

    /// 中央の正方形から、大きさ(scale)と位置(offset。円板の直径に対する割合、-0.5〜0.5)で切り出す範囲(画像の座標)
    static func cropRect(imageSize: CGSize, scale: CGFloat, offset: CGSize) -> CGRect {
        let side = min(imageSize.width, imageSize.height)
        let s = min(scaleRange.upperBound, max(scaleRange.lowerBound, scale))
        let cropSide = side / s
        let clamped = clampOffset(offset, scale: s)
        let centerX = imageSize.width / 2 - clamped.width * side
        let centerY = imageSize.height / 2 - clamped.height * side
        var rect = CGRect(x: centerX - cropSide / 2, y: centerY - cropSide / 2, width: cropSide, height: cropSide)
        rect.origin.x = min(max(0, rect.origin.x), imageSize.width - cropSide)
        rect.origin.y = min(max(0, rect.origin.y), imageSize.height - cropSide)
        return rect
    }

    /// 移動できる量は、大きさに応じて上限あり(はみ出さない)。offset は正方形の一辺に対する割合
    static func clampOffset(_ offset: CGSize, scale: CGFloat) -> CGSize {
        let limit = (1 - 1 / max(1, scale)) / 2
        return CGSize(width: min(limit, max(-limit, offset.width)), height: min(limit, max(-limit, offset.height)))
    }

    /// 切り出し → 色あい → 正方形の画像
    static func render(_ image: UIImage, scale: CGFloat, offset: CGSize, tone: FaceTone, side: CGFloat = outputSide) -> UIImage? {
        guard let normalized = normalizedCGImage(image) else { return nil }
        let size = CGSize(width: normalized.width, height: normalized.height)
        let rect = cropRect(imageSize: size, scale: scale, offset: offset)
        guard let cropped = normalized.cropping(to: rect.integral) else { return nil }
        var ci = CIImage(cgImage: cropped)
        ci = apply(tone, to: ci)
        let factor = side / CGFloat(cropped.width)
        ci = ci.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
        guard let out = context.createCGImage(ci, from: CGRect(x: 0, y: 0, width: side, height: side)) else { return nil }
        return UIImage(cgImage: out)
    }

    static func apply(_ tone: FaceTone, to image: CIImage) -> CIImage {
        switch tone {
        case .original:
            return image
        case .warm:
            // セピア 32% + 彩度 +15% + 色相 −8°
            let sepia = CIFilter.sepiaTone()
            sepia.inputImage = image
            sepia.intensity = 0.32
            let color = CIFilter.colorControls()
            color.inputImage = sepia.outputImage
            color.saturation = 1.15
            let hue = CIFilter.hueAdjust()
            hue.inputImage = color.outputImage
            hue.angle = Float(-8 * Double.pi / 180)
            return hue.outputImage ?? image
        case .calm:
            // 彩度 −30% + コントラスト −4% + 色相 +12° + 明るさ +4%
            let color = CIFilter.colorControls()
            color.inputImage = image
            color.saturation = 0.7
            color.contrast = 0.96
            color.brightness = 0.04
            let hue = CIFilter.hueAdjust()
            hue.inputImage = color.outputImage
            hue.angle = Float(12 * Double.pi / 180)
            return hue.outputImage ?? image
        case .mono:
            // グレースケール + コントラスト +5%
            let color = CIFilter.colorControls()
            color.inputImage = image
            color.saturation = 0
            color.contrast = 1.05
            return color.outputImage ?? image
        }
    }

    /// 向きをなおした CGImage(長辺 2000px まで)
    static func normalizedCGImage(_ image: UIImage, maxSide: CGFloat = 2000) -> CGImage? {
        let longest = max(image.size.width, image.size.height)
        let k = min(1, maxSide / max(1, longest))
        let size = CGSize(width: (image.size.width * k).rounded(), height: (image.size.height * k).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }
}

// MARK: - 最近の写真
