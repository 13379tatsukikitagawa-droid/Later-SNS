import SwiftUI
import UIKit

/// v118 の 字の 呼び名(呼び出しが 多いので 名前は のこす)。中身は ぜんぶ `LTFont`(段階6:字は 1か所から 出す)。
/// - 見出し(英語)= Instrument Serif(大きく しない)。S118H:日本語の 字は 明朝で なく 角ゴの 太字(BeReal と 同じ)
/// - 本文 ・ ボタン ・ ラベル ・ 時計 = システム書体。iPhone の 文字サイズの 設定で 大きく なる(上限 accessibility2)
/// - S118H:日本語の 字は 新しく 書く 所から `LTText`(`.ltText(.body)` など)を 使う
/// 字間は 呼び出し側で `.tracking()`(`Typo.em` で pt に)。日本語には かけない(BeReal = 0)
@MainActor
enum Typo {
    /// `Later Mincho` の PostScript 名(Fonts/LaterMincho-Black.otf)。S118H:画面には もう 出さない(ファイルは 入れた まま)
    static let minchoName = LTFont.Face.mincho.rawValue

    /// 見出し:Instrument Serif(Regular / Italic)。日本語の 字は 角ゴ W6。字間は `titleTracking`(-0.015em)
    static func title(_ size: CGFloat, italic: Bool = false) -> Font { LTFont.serif(size, italic: italic) }
    static func titleTracking(_ size: CGFloat) -> CGFloat { em(size, -0.015) }

    /// 日本語の 見出し(名前 ・ Trip 名 ・「リンクを 送る」)。S118H:中身は システム書体の 太字(= `LTText.heading`)
    static func mincho(_ size: CGFloat) -> Font { LTFont.mincho(size) }

    /// 本文 ・ ボタン。前の Inter の 太さ(500〜900)を そのまま 受けて、いちばん 近い 太字に
    /// (S118H:`LTFont.ui` が 日本語の 2段 = regular / bold に よせる)
    static func ui(_ weight: Int, _ size: CGFloat) -> Font { LTFont.ui(size, weight: uiWeight(weight)) }
    static func uiWeight(_ weight: Int) -> Font.Weight {
        switch weight {
        case ..<600: return .semibold
        case 600..<750: return .bold
        case 750..<850: return .heavy
        default: return .black
        }
    }

    /// ラベル ・ 時刻 ・ 小さな 大文字(前の Space Mono の 場所)。数字の 幅を そろえる
    static func label(_ size: CGFloat, bold: Bool = true) -> Font { LTFont.label(size, weight: bold ? .heavy : .bold) }

    /// em → pt
    static func em(_ size: CGFloat, _ em: CGFloat) -> CGFloat { size * em }
}

/// 古い 手書き(チェキの 字)。中身は `LTFont.caveat`
@MainActor
enum LF {
    /// Caveat SemiBold(手書き)。S118H:日本語の 字は 角ゴ W6(Klee One は 出さない)
    static func hand(_ size: CGFloat) -> Font { LTFont.caveat(size) }
}
