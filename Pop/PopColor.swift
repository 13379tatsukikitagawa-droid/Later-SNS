import SwiftUI

/// v110 §3-1:ポップ 3色(ライムは `HV.lime`)。使う 所は ステッカー ・ タグ ・ Trip の 色 ・ 数の 丸 / リアクション だけ。
/// 面 ぜんぶを ぬらない ・ 字の 色に しない。
enum PopColor {
    // F-Z-07:色の 正は LTColor。ここは 名前の 付けかえ だけ(同じ 役の 少しずつ ちがう 値を LTColor に そろえた)
    static let pink = LTColor.tagPink
    static let sky = LTColor.tagSky
    static let sun = LTColor.tagYellow
    static let lime = LTColor.lime
    /// ぷっくり ボタンの 下の 濃い 色
    static let limeDeep = LTColor.limeLo
    static let skyDeep = Color(hex: "3E93C4")   // LTColor に 同じ 役の 色が ない(空色の ボタンの 影 1か所)
    /// 地(今の まま)
    static let ground = LTColor.bg
    static let card = LTColor.surface2
    static let raised = LTColor.surface3
    static let paper = LTColor.paper

    /// Trip の 色:作った 順に pink → sky → sun → lime
    static let tripCycle: [Color] = [pink, sky, sun, lime]
    static func trip(_ index: Int) -> Color { tripCycle[((index % 4) + 4) % 4] }
}
