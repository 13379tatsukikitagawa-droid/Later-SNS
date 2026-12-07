import SwiftUI

// v134 Phase 6:はじめての設定の 上の 進みバー(1つ)。
// 段階59(4-D):進みの 部品は これ 1つ(前の「01 / 05 NAME」の 札は 消した)。名前 → ID → タグ → 友だち → 通知 → はじめる の 6段を 通しで 数える。
// 前の 質問と 理由(OBQuestionV134 ・ OBWhyV134)は v143 で 流れから 外れ、呼ばれない ので 消した。

/// 段階59:進みの 数(通しで 6段)
enum OBProgressRulesS59 {
    static let steps: [OBStep] = [.name, .id, .tag, .fr, .nt, .go]
    static var total: Int { steps.count }
    /// その 段で うまる 本数(サインインなど 数えない 段は nil)
    static func filled(_ s: OBStep) -> Int? { steps.firstIndex(of: s).map { $0 + 1 } }
}

/// 上の 進みバー(もどる + 細い バー)。はじめての 設定の すべての 段で 同じ 形 ・ 同じ 場所
struct OBProgressV134: View {
    var filled: Int
    var total: Int = OBProgressRulesS59.total
    var onBack: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: LTSpacing.s) {
            if let onBack { LTBackButton { onBack() } }
            else { Color.clear.frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).accessibilityHidden(true) }
            HStack(spacing: 6) {
                ForEach(0..<total, id: \.self) { i in Capsule().fill(i < filled ? LTColor.ink : Color.white.opacity(0.14)).frame(height: 3) }
            }
            .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: filled)
            .accessibilityElement(children: .ignore).accessibilityLabel(LTCopy.s59OnbProgress(total: "\(total)", n: "\(max(1, filled))"))
            Color.clear.frame(width: LTSpacing.s, height: 1).accessibilityHidden(true)
        }.padding(.horizontal, 12)
    }
}

// F-A-18(段階19):前の「長押しで はじめる」(OBGoV134 ・ 回る 刻印の 輪)は 消した。はじめるは OBDialGoV143 だけ。
