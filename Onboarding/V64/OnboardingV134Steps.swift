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
    /// S113:出た 時は いまの 段を 空から 始めて、左から のばす(どこまで 来たかが 目で わかる)
    @State private var grown = false

    /// 見えて いる 本数(出た 直後は 1本 少ない)
    private var shown: Int { grown ? filled : max(0, filled - 1) }

    var body: some View {
        HStack(spacing: LTSpacing.s) {
            if let onBack { LTBackButton { onBack() } }
            else { Color.clear.frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).accessibilityHidden(true) }
            HStack(spacing: 6) {
                ForEach(0..<total, id: \.self) { i in
                    let on = i < shown
                    // S113:うまる 時は 左から のびる(大きさ だけ)・ 視差効果を減らす では 不透明度
                    Capsule().fill(Color.white.opacity(0.14)).frame(height: 3)
                        .overlay(Capsule().fill(LTColor.ink)
                            .scaleEffect(x: reduceMotion || on ? 1 : 0.001, anchor: .leading)
                            .opacity(!reduceMotion || on ? 1 : 0))
                }
            }
            .animation(LTMotion.motion(LTMotion.out, reduceMotion: reduceMotion), value: shown)
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { grown = true } }
            .accessibilityElement(children: .ignore).accessibilityLabel(LTCopy.s59OnbProgress(total: "\(total)", n: "\(max(1, filled))"))
            Color.clear.frame(width: LTSpacing.s, height: 1).accessibilityHidden(true)
        }.padding(.horizontal, 12)
    }
}

// F-A-18(段階19):前の「長押しで はじめる」(OBGoV134 ・ 回る 刻印の 輪)は 消した。はじめるは # の シャッター(OBShutterGoS114)だけ。
