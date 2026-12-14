import SwiftUI
import UIKit

/// 入れて いる 書体の 名前と、明朝の 入口。字は LTFont / Typo を 使う。
/// 段階60:ほかの 入口(inter ・ serif ・ mono ・ hand ・ klee)は だれも 使って いなかったので 消した
@MainActor
enum LGFont {
    /// 日本語の 大きな 名前。S118H:明朝(Later Mincho)を やめ 角ゴの 太字(BeReal と 同じ ・ 中身は `LTFont.mincho`)
    static func mincho(_ size: CGFloat) -> Font { Typo.mincho(size) }

    /// 入れて いる 書体の PostScript 名(Info.plist の UIAppFonts で 登録した もの)
    static let postScriptNames: [String] = [LTFont.Face.serif, .serifItalic, .caveat, .caveatBold, .mincho, .klee].map(\.rawValue)

    /// 名前で 解決できない 書体の 一覧(空なら OK)
    static func missingFonts() -> [String] {
        postScriptNames.filter { LTFont.Face(rawValue: $0).map { !LTFont.has($0) } ?? true }
    }
}
