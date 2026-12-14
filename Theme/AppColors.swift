import SwiftUI

// MARK: - 前の 色(Single Source of Truth だった 所)
//
// 今の 色の 正は LTColor(DesignSystem/LTTheme.swift)。ここには まだ 古い 画面が 使う 3つ だけ のこす。
// 段階62:使う 所が 0 の 色(緑の 別名 neonGreen ・ limeGreen ・ brandLightGreen、ネオン、コルクボード、
// 前の Later の 緑の パレット)と グラデ(AppTheme.brandHeader)は 消した(v93:UI の 緑は 使わない → ライム)。

public extension Color {
    /// 前の ブランドの 緑(#4ade6c)。古い 画面(サインインの 文字 ・ スプラッシュ ・ 規約)だけ
    static let brandGreen: Color = Color(hex: "4ade6c")

    /// 前の ブランドの 黒(ダーク背景)
    static let brandBlack: Color = Color(red: 0.05, green: 0.05, blue: 0.08)

    /// 前の ブランドの ダークグレー
    static let brandDarkGray: Color = Color(red: 0.1, green: 0.1, blue: 0.12)
}
