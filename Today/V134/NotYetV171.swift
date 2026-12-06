import SwiftUI
import UIKit

// F-Z-15:まだ ひらかない 物(自分の きのう ・ Recap ・ 撮りきった 日の シャッター ・ カレンダーの 先の 月 ・ 現像中の 1枚)に さわった 時の 返し方。
// 叱らない:knock を 1回 + ベールが 4pt 浮いて 戻る(offset だけ)+ ひらく 条件の 1行(VoiceOver でも 読む)。
// warning は 本当の 失敗と 消す 前の 確認 だけ(DESIGN_SPEC_final 6.5 ・ v152 の 表を 変えた)。

enum NotYetV171 {
    /// ベールが 浮く 高さ(pt)
    static let lift: CGFloat = 4
    /// 鳴らす 瞬間(knock。warning に しない)
    static let moment: LTHaptics.Moment = .notYet

    /// 振動 1回。condition(ひらく 条件の 1行)は VoiceOver の 時に 読み上げる(画面には 呼ぶ 側が 出す)
    @MainActor static func touch(condition: String? = nil) {
        LTHaptics.play(moment)
        if let condition, !condition.isEmpty, UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: condition)
        }
    }
}

extension View {
    /// trigger が 変わる たびに 4pt 浮いて 戻る(offset だけ ・ 視差効果を減らす では 動かない)
    func notYetLift(trigger: Int) -> some View { modifier(NotYetLiftV171(trigger: trigger)) }
}

struct NotYetLiftV171: ViewModifier {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let still = reduceMotion
        return content.keyframeAnimator(initialValue: CGFloat(0), trigger: trigger) { v, y in
            v.offset(y: still ? 0 : y)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-NotYetV171.lift, duration: 0.12)
                SpringKeyframe(0, duration: 0.32, spring: .init(response: 0.3, dampingRatio: 0.6))
            }
        }
    }
}
