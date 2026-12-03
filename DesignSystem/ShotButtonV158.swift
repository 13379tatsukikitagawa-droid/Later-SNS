import SwiftUI
import UIKit

// v158:「撮る」系の ボタン(共通の 部品)。Home 0人の［撮って招待］・［もう1人撮る］・撮影前の画面の［撮る］。
// 正解:Reference/v159/DESIGN_SPEC_v158_shot_button.md の「1. 撮る系のボタン」(「2. Home 0人の見た目」は v159 で置きかわった ので 使わない)

enum ShotButtonSpecV158 {
    static let height: CGFloat = 62
    static let top = Color(hex6: 0xE2FC86), mid = Color(hex6: 0xC8F25A), bottom = Color(hex6: 0xB2DE40)
    static let ink = Color(hex6: 0x0B0F02)
    static let haloPeriod = 3.2, sheenPeriod = 4.4, irisDuration = 0.42, burstDuration = 0.5

    /// まわりの 光の 強さ 0→1→0(shotHalo:50% で opacity .45・scale .96)
    static func haloBreath(time: Double) -> Double {
        let p = (time / haloPeriod).truncatingRemainder(dividingBy: 1)
        return 0.5 - 0.5 * cos(2 * Double.pi * p)
    }
    /// 光の 帯の 進み 0〜1(4.4秒の うち 最後の 38% の あいだだけ 左から 右へ。それ以外は nil=見えない)
    static func sheen(time: Double) -> Double? {
        let p = (time / sheenPeriod).truncatingRemainder(dividingBy: 1)
        guard p >= 0.62 else { return nil }
        let u = (p - 0.62) / 0.38
        return u < 0.5 ? 2 * u * u : 1 - pow(-2 * u + 2, 2) / 2         // ease-in-out
    }
    /// 輪の ライムの 丸:押して はなした あと 0.42秒で 35% まで とじて もどる(shIris)
    static func iris(elapsed: Double) -> Double {
        guard elapsed >= 0, elapsed < irisDuration else { return 1 }
        let t = elapsed / irisDuration
        return t < 0.35 ? 1 - 0.65 * (t / 0.35) : 0.35 + 0.65 * ((t - 0.35) / 0.65)
    }
}

struct ShotButton: View {
    var title: String
    var dim = false                  // 「今日は ここまで」など(30% の うすさ)
    var haptic = true                // 撮影と 同じ 振動(.rigid(1.0)→ 0.07秒後 .light(0.6))
    var action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var firedAt: Date?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion && firedAt == nil)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let since = firedAt.map { ctx.date.timeIntervalSince($0) } ?? 99
            Button { fire() } label: { label(time: t, sinceFire: since) }
                .buttonStyle(ShotPressStyleV158())
        }
        .opacity(dim ? 0.3 : 1)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }

    private func label(time: Double, sinceFire: Double) -> some View {
        let breath = reduceMotion ? 0.0 : ShotButtonSpecV158.haloBreath(time: time)
        let burst = sinceFire < ShotButtonSpecV158.burstDuration ? sinceFire / ShotButtonSpecV158.burstDuration : nil
        return HStack(spacing: 12) {
            ring(iris: ShotButtonSpecV158.iris(elapsed: sinceFire))
            Text(title).font(.system(size: 17.5, weight: .heavy)).tracking(17.5 * 0.06).foregroundStyle(ShotButtonSpecV158.ink)
        }
        .frame(maxWidth: .infinity).frame(height: ShotButtonSpecV158.height)
        .background { face(time: time) }
        .background(alignment: .center) {                                              // まわりの 光(外に はみ出す)
            Capsule().fill(RadialGradient(colors: [LTColor.lime.opacity(0.38), .clear], center: .center, startRadius: 0, endRadius: 130))
                .padding(.vertical, -14).padding(.horizontal, -10)
                .opacity(burst.map { 1 - $0 } ?? (1 - 0.55 * breath))
                .scaleEffect(burst.map { 1 + 0.35 * $0 } ?? (1 - 0.04 * breath))
                .allowsHitTesting(false)
        }
        .contentShape(Capsule())
    }

    private func face(time: Double) -> some View {
        ZStack {
            Capsule().fill(LinearGradient(stops: [.init(color: ShotButtonSpecV158.top, location: 0), .init(color: ShotButtonSpecV158.mid, location: 0.52), .init(color: ShotButtonSpecV158.bottom, location: 1)], startPoint: .top, endPoint: .bottom))
            Capsule().stroke(Color.black.opacity(0.12), lineWidth: 6).offset(y: -3).clipShape(Capsule())             // 下に 黒の ふち 3pt(内側)
            Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.2)), lineWidth: 1)   // 上に 白の 線
            if !reduceMotion, let u = ShotButtonSpecV158.sheen(time: time) {
                GeometryReader { g in
                    let w = g.size.width
                    LinearGradient(stops: [.init(color: .clear, location: 0.38), .init(color: .white.opacity(0.65), location: 0.5), .init(color: .clear, location: 0.62)], startPoint: UnitPoint(x: 0, y: 0.4), endPoint: UnitPoint(x: 1, y: 0.6))
                        .frame(width: w * 2.4)
                        .offset(x: -1.4 * w * (1.3 - 1.6 * u))                          // 背景位置 130% → -30%
                }.clipShape(Capsule()).allowsHitTesting(false)
            }
            Capsule().strokeBorder(LTColor.lime.opacity(0.55), lineWidth: 1)
        }
        .shadow(color: LTColor.lime.opacity(0.55), radius: 17, y: 11)
    }

    private func ring(iris: Double) -> some View {
        ZStack {
            Circle().fill(ShotButtonSpecV158.ink).shadow(color: .black.opacity(0.5), radius: 3, y: 2).frame(width: 32, height: 32)
            Circle().fill(LTColor.lime).frame(width: 20, height: 20)
                .overlay(Circle().strokeBorder(ShotButtonSpecV158.ink, lineWidth: 3))
                .shadow(color: LTColor.lime.opacity(0.8), radius: 5)
                .scaleEffect(iris)
        }.accessibilityHidden(true)
    }

    private func fire() {
        if haptic, AppHapticsSetting.isEnabled {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1.0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6) }
        }
        firedAt = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { firedAt = nil }
        action()
    }
}

struct ShotPressStyleV158: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.965 : 1).animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 撮影前の 画面の 下に しく ライムの 光(高さ 220pt・下から 上へ・14%)
struct ShotGlowV158: View {
    var body: some View {
        RadialGradient(colors: [LTColor.lime.opacity(0.14), .clear], center: .bottom, startRadius: 0, endRadius: 190)
            .frame(height: 220).allowsHitTesting(false)
    }
}
