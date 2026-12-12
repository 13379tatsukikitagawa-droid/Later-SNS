import SwiftUI

// S113:はじめての 設定を 1段 1つの こと に して、動きで 流れを 見せる(入力 ・ 条件 ・ 保存 ・ 進みの 保存は 前と 同じ)。
// - 段の 入れかわり:進む = 右から、もどる = 左から。見出し → 入力 → ボタン の 順に 少しずつ 遅れて 入る(offset ・ opacity だけ)
// - 進みバー:いまの 段が 左から のびる(scaleEffect だけ)
// - チェキ:段が かわると 1回 はねる ・ @ID は とれた 時に はんこの ように 押される(land)。くり返しの 動きは ない
// - 視差効果を減らす:位置 ・ 大きさ ・ 角度は 動かさない(不透明度 だけ)
// ぼかしの 半径は 動かさない ・ 生の ばねは 使わない(LTMotion と timingCurve)。

enum OBFlowRulesS113 {
    /// 見える 流れ(サインイン → 名前 → ID → タグ → 友だち → 通知 → はじめる)。段の 数 ・ 入力は 前と 同じ
    static let order: [OBStep] = [.signin, .name, .id, .tag, .fr, .nt, .go]

    /// 中身の 見え方:出て いる / 出て いく / 入る 前(見えない 位置に 置いた だけ)
    enum Phase: Equatable { case shown, leaving, arriving }

    /// 出る(0.16秒)→ 入る(0.52秒 ・ 見出し → 入力 → ボタン で 0.06秒ずつ 遅れる)
    static let leaveDuration = 0.16
    static let enterDuration = 0.52
    static let stagger = 0.06
    static let leaveDistance: CGFloat = 28
    static let enterDistance: CGFloat = 44
    /// 入る 動きの 段の 数(見出し ・ 入力 ・ ボタン)
    static let tiers = 3

    /// 進む = +1(右から 入る)・ もどる = -1(左から 入る)
    static func direction(from a: OBStep, to b: OBStep) -> CGFloat {
        guard let i = order.firstIndex(of: a), let j = order.firstIndex(of: b) else { return 1 }
        return j >= i ? 1 : -1
    }

    /// 横の ずれ。視差効果を減らす では 0(不透明度 だけで 入れかわる)
    static func offsetX(_ phase: Phase, dir: CGFloat, reduceMotion: Bool) -> CGFloat {
        guard !reduceMotion else { return 0 }
        switch phase {
        case .shown: return 0
        case .leaving: return -leaveDistance * dir
        case .arriving: return enterDistance * dir
        }
    }

    static func opacity(_ phase: Phase) -> Double { phase == .shown ? 1 : 0 }

    /// 入る 前に 置く 時は 動かさない(nil)。視差効果を減らす では 遅れも つけない
    static func animation(_ phase: Phase, order: Int, reduceMotion: Bool) -> Animation? {
        switch phase {
        case .arriving: return nil
        case .leaving: return .easeIn(duration: leaveDuration)
        case .shown:
            if reduceMotion { return LTMotion.reduced }
            return .timingCurve(0.16, 1, 0.3, 1, duration: enterDuration).delay(Double(max(0, order)) * stagger)
        }
    }

    /// 全部 入りきる まで(この 間は つぎの 移動を 受けない)
    static func settleTime(reduceMotion: Bool) -> Double {
        reduceMotion ? 0.3 : enterDuration + Double(tiers - 1) * stagger
    }
}

/// 段の 中身を 出し入れする(order = 0 見出し ・ 1 入力 ・ 2 ボタン)
struct OBRevealS113: ViewModifier {
    var phase: OBFlowRulesS113.Phase
    var dir: CGFloat
    var order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(x: OBFlowRulesS113.offsetX(phase, dir: dir, reduceMotion: reduceMotion))
            .opacity(OBFlowRulesS113.opacity(phase))
            .animation(OBFlowRulesS113.animation(phase, order: order, reduceMotion: reduceMotion), value: phase)
    }
}

extension View {
    func obReveal(_ phase: OBFlowRulesS113.Phase, dir: CGFloat, order: Int) -> some View {
        modifier(OBRevealS113(phase: phase, dir: dir, order: order))
    }
}

// MARK: - チェキの はね(段が かわった 時に 1回)

struct OBHopS113: Equatable {
    var y: CGFloat = 0
    var scale: CGFloat = 1

    /// 上へ 10pt → もどる(0.6秒 ・ 1回だけ)
    static let lift: CGFloat = -10
    static let up = 0.2, down = 0.4
    static var total: Double { up + down }
}

struct OBChekiHopS113<Trigger: Equatable>: ViewModifier {
    var trigger: Trigger
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: OBHopS113(), trigger: trigger) { v, k in
                v.offset(y: k.y).scaleEffect(k.scale)
            } keyframes: { _ in
                KeyframeTrack(\.y) {
                    CubicKeyframe(OBHopS113.lift, duration: OBHopS113.up)
                    CubicKeyframe(0, duration: OBHopS113.down)
                }
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1.03, duration: OBHopS113.up)
                    CubicKeyframe(1, duration: OBHopS113.down)
                }
            }
        }
    }
}

// MARK: - @ID の はんこ(とれた 時に 1回)

enum OBStampRulesS113 {
    /// 上から 大きく 来て(見えない 間 → 0.14秒で 押す)→ 少し 沈んで もどる
    static let wait = 0.18, slam = 0.14, settle = 0.16
    /// 押した 瞬間(land を 鳴らす)
    static var impact: Double { wait + slam }
    /// はんこを 見せてから つぎの 段へ
    static let advanceAfter = 0.62
    static let fromScale: CGFloat = 2.1
    static let fromAngle = -9.0
}

struct OBStampKeyS113: Equatable {
    var scale: CGFloat = 1
    var angle: Double = 0
    var alpha: Double = 1
}

struct OBStampS113: ViewModifier {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: OBStampKeyS113(), trigger: trigger) { v, k in
            v.scaleEffect(reduceMotion ? 1 : k.scale, anchor: .leading)
                .rotationEffect(.degrees(reduceMotion ? 0 : k.angle), anchor: .leading)
                .opacity(k.alpha)
        } keyframes: { _ in
            let R = OBStampRulesS113.self
            KeyframeTrack(\.scale) {
                LinearKeyframe(R.fromScale, duration: 0.001)
                LinearKeyframe(R.fromScale, duration: R.wait)
                CubicKeyframe(0.94, duration: R.slam)
                CubicKeyframe(1, duration: R.settle)
            }
            KeyframeTrack(\.angle) {
                LinearKeyframe(R.fromAngle, duration: 0.001)
                LinearKeyframe(R.fromAngle, duration: R.wait)
                CubicKeyframe(0, duration: R.slam)
            }
            KeyframeTrack(\.alpha) {
                LinearKeyframe(0, duration: 0.001)
                LinearKeyframe(0, duration: R.wait)
                LinearKeyframe(1, duration: R.slam * 0.5)
            }
        }
    }
}
