import SwiftUI
import UIKit

// v134 Phase 1:デザインの 決まり(トークン)。色の 数字は ここと `LattagPalette`(Shared)だけに 書く。
// 守る こと:土台は 真っ黒 ・ ライムは 押せる 物だけ ・ ガラスは 浮いている 操作だけ(`lgGlass`)・
// 字は 3つ(Barlow Condensed = 英語の 大見出し ・ システム書体 = UI ・ Space Mono Bold = 日付スタンプ)。
// S117G(ユーザー「Apple が 作った ように」):大見出しは SF Pro Bold、スタンプは SF Mono に。Barlow ・ Space Mono は 画面に 出さない
// (書体の ファイルは 入れた まま:古い 呼び名 `display` ・ `stamp` は のこし、中身だけ システム書体)。

enum LTColor {
    static let bg        = Color(hex6: 0x000000)
    static let surface1  = Color(hex6: 0x0E0E10)
    static let surface2  = Color(hex6: 0x151517)
    static let surface3  = Color(hex6: 0x1D1D20)
    static let surface4  = Color(hex6: 0x28282C)       // v135〜 押した時の 台
    // 段階22(F-Z-23):iPhone の「コントラストを上げる」の 時の 値も ここ 1か所に 持つ(字は 1段 濃く ・ ink3 は ink2 に ・ ふちの 線は 白 40% 以上)。
    // 呼ぶ 側は 今の 名前の まま(UIColor の 動的な 色なので 設定を 変えると すぐ 変わる)
    static let hairline  = highContrast(UIColor(white: 1, alpha: 0.08), high: UIColor(white: 1, alpha: 0.40))
    static let hairline2 = highContrast(UIColor(white: 1, alpha: 0.14), high: UIColor(white: 1, alpha: 0.48))
    static let ink       = highContrast(0xF5F5F7, high: 0xFFFFFF)
    static let ink2      = highContrast(0xA3A3AB, high: 0xD4D4DA)
    static let ink3      = highContrast(0x66666E, high: 0xA3A3AB)       // 飾りの 字だけ(小さい 字は ink2 以上)。コントラストを上げる では ink2 と 同じ
    /// 写真 ・ カメラ ・ ぼかし ・ ガラスの 上の 2番目の 字(下が 透けて 見える ink2。白 64%)。かたい 暗い 地では ink2 を 使う
    static let ink2OnPhoto = highContrast(UIColor(white: 1, alpha: 0.64), high: UIColor(white: 1, alpha: 0.88))
    /// 段階22(F-G-13):危険の 赤(ログアウト ・ 写真を 消す ・ Trip を ぬける ・ 入力の まちがい)。ここ 1つから 使う
    static let danger    = Color(hex6: 0xFF5A5A)

    /// 段階22(F-Z-23):ふつうの 時と「コントラストを上げる」の 時の 2つの 値を 持つ 色
    static func highContrast(_ normal: UIColor, high: UIColor) -> Color {
        Color(uiColor: UIColor { $0.accessibilityContrast == .high ? high : normal })
    }
    static func highContrast(_ normal: UInt32, high: UInt32) -> Color {
        highContrast(rgb(normal), high: rgb(high))
    }
    private static func rgb(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    static let lime      = LattagPalette.lime          // 押せる 物だけ(定義は 1か所)
    static let limeHi    = Color(hex6: 0xE9FFB0)       // ライムの 光った 所(#レンズの ハイライト)
    static let limeLo    = Color(hex6: 0x9DC93A)       // ライムの 影
    static let limeInk   = Color(hex6: 0x0B0D06)       // ライムの 上の 文字 ・ # ・ QR の 点
    static let badge     = Color(hex6: 0xFF5A5A)       // 通知の 数だけ(段階76:見本の 赤 ・ danger と 同じ 値)
    static let stamp     = Color(hex6: 0xFF9A3C)       // 写真の 日付スタンプ ・ 見るだけの タグの「#」・ 24時間ダイヤルの「9」だけ(段階20 F-C-11)

    static let tagPink   = Color(hex6: 0xFF7EB6)
    static let tagSky    = Color(hex6: 0x6FC6FF)
    static let tagYellow = Color(hex6: 0xFFD84D)
    static let tagGray   = Color(hex6: 0x8C8C94)

    static let milkTop    = Color(hex6: 0xECEAE3)
    static let milkBottom = Color(hex6: 0xD2CEC3)
    static let chekiFrame = Color(hex6: 0xF6F5F0)

    // v135〜 Trip の 紙(搭乗券 ・ Trip の 見出し ・ QR カード ・ Recap の「DAY」)
    static let paper      = Color(hex6: 0xF4F2EC)
    static let paperInk   = Color(hex6: 0x111111)      // 紙の 上の 文字
    static let paperInk2  = Color(hex6: 0x55524A)      // 紙の 上の 弱い 文字
    static let paperLabel = Color(hex6: 0x726E65)      // 紙の 上の 小さい ラベル(4.5:1 以上)

    // v152 Phase 1:仕様の 表の 足りなかった 分(足すだけ)
    static let hair       = hairline                           // 仕様の hair(= hairline。コントラストを上げる でも 同じ)
    static let hair2      = hairline2                          // 仕様の hair2(= hairline2)
    static let veil       = Color(hex6: 0xC9D4CE)              // 現像中の 膜(0.79,0.83,0.81)
    static let handInk    = Color(hex6: 0x2B2823)              // 紙の 上の 字・チェキの 手書きの 名前
    static let stampGlow  = Color(hex6: 0xFF821E, opacity: 0.75)   // スタンプの うっすら 光
    /// プロフィールの 頭の タグの シール(1枚目 ライム ・ 2枚目 ピンク ・ 3枚目 空色)。ここ だけで 使う
    static let sticker: [Color] = [Color(hex6: 0xC8F25A), Color(hex6: 0xEE5E9C), Color(hex6: 0x9ED8FF)]

    /// F-A-03:はじめての 設定の アイコンの 色の 候補(2色の グラデ)。禁止の 緑を 外し、のこりの 値は 前の まま 名前だけ ここに
    static let avatarPairs: [(Color, Color)] = [
        (lime, sticker[1]), (sticker[2], Color(hex6: 0x9B8CFF)),
        (lime, tagYellow), (tagSky, Color(hex6: 0xFFD25A)),
        (Color(hex6: 0xB28CFF), Color(hex6: 0xF27CC0)), (Color(hex6: 0x5AC8FF), Color(hex6: 0x3A4ACF)),
    ]

    /// v143 撮影:タップで ピントの 場所を えらんだ 時の カギ
    static let focusTap   = Color(hex6: 0xFFD84D)

    /// F-Z-07:シートの 地(各所に 生の hex で 書いていた #0B0B0D ・ #0A0A0B を ここ 1つに)
    static let sheet      = Color(hex6: 0x0B0B0D)

    // F-Z-07:v169 の 0人 Home(舞台 ・［撮って招待］)と v164 の シェアカードの 値。
    // 値は 変えない(依頼の 4章の 4 ・ 7)。名前だけ LTColor に 置く
    /// v169 の チェキの 字
    static let chekiInkV169    = Color(hex6: 0x1E1E1A)
    /// v169［撮って招待］の ライム(上 → 42% → 下)
    static let ctaTopV169      = Color(hex6: 0xE6FF9C)
    static let ctaMidV169      = Color(hex6: 0xCDF563)
    static let ctaBottomV169   = Color(hex6: 0xB9E546)
    /// v169 の 紙(上 → 58% → 下)
    static let paperTopV169    = Color(hex6: 0xFCFBF7)
    static let paperMidV169    = Color(hex6: 0xF2EFE7)
    static let paperBottomV169 = Color(hex6: 0xE5E0D3)
    /// v172 C2 の 0人 Home:撮る前の 暗い 窓(まんなか → 76%)・ 封蝋の ふちの 盛り上がり
    static let windowHiV172    = Color(hex6: 0x2A2620)
    static let windowLoV172    = Color(hex6: 0x0B0A08)
    static let sealRimV172     = Color(hex6: 0x3A3A3C)
    /// LINE の 色(よぶ シートの LINE の 行の 印 ・ 自分の QR の LINE と 同じ 値)
    static let lineV172        = Color(hex6: 0x06C755)
    /// v164 の カード:ライムの 上の 字 ・ 黒
    static let cardLimeInkV164 = Color(red: 0x1B / 255, green: 0x24 / 255, blue: 0x00 / 255)
    static let cardBlackV164   = Color(red: 0x0B / 255, green: 0x0B / 255, blue: 0x0A / 255)

    /// v143 Trip の フィルムの コマ(ミルク色)の 上に 書く、撮った 人の 頭文字の 色(4.5:1 以上)。
    /// メンバーの 並び順で 順に 使う(名前は 入れない)
    static let frameInitials: [Color] = [
        Color(hex6: 0x3A5C07),   // 自分
        Color(hex6: 0xA8225F), Color(hex6: 0x2850B8), Color(hex6: 0x4A2FB0),
        Color(hex6: 0x7E4A08), Color(hex6: 0x1A6B44),
    ]
}

/// 段階6(F-Z-01 ・ F-Z-02):アプリの 字は ここ 1か所から 出す(ウィジェットは `WFont`)。
/// 書体の 名前(PostScript 名)を 書くのも ここだけ。書体は 今の まま(足さない ・ 外さない ・ 置きかえない ・ 質問1 待ち)。
/// - 本文 ・ ボタン ・ ラベル(`ui` ・ `label`)= システム書体。iPhone の 文字サイズの 設定で 大きく なる(上限は ルートの accessibility2)。
///   ふつうの 大きさ(.large)では 前の `.system(size:weight:)` と 同じ 見た目(テストで 画素を くらべる)。
/// - 写真の 上の 飾り ・ 大見出し ・ 決めうちの 枠の 中の アイコン(`fixed` ・ `display` ・ `stamp` ・ `hand` ・ `serif` など)= 大きく しない。
/// - v169 の キャプションと テープ(`handV169` ・ `stampV169`)は 今の まま(質問4 の ⑥ 待ち)。
/// - S118H:日本語の 字は BeReal と 同じ 形(`LTText` の 役割 ・ システム書体 ・ 太さ 2段 ・ 行間 システムの まま)。明朝(`mincho`)は 角ゴの 太字に なった
enum LTFont {
    /// 書体の 名前(Info.plist の UIAppFonts と iOS に ある 物)。ほかの ファイルに 書かない
    enum Face: String, CaseIterable {
        case barlow = "BarlowCondensed-ExtraBold"
        case spaceMono = "SpaceMono-Bold"
        case yusei = "YuseiMagic-Regular"
        case serif = "InstrumentSerif-Regular"
        case serifItalic = "InstrumentSerif-Italic"
        case mincho = "LaterMincho-Black"
        case caveat = "Caveat-SemiBold"
        case caveatBold = "Caveat-Bold"
        case klee = "KleeOne-SemiBold"
        // iOS に ある 物(古い 画面が 使う。無い 物は システム書体に なる)
        case hiraMaru = "HiraMaruProN-W4"
        case hiraginoW6 = "HiraginoSans-W6"     // S118H:セリフの 見出しに 日本語が 入った 時の つなぎ(BeReal の 太字と 同じ 角ゴ)
        case hiraginoW8 = "HiraginoSans-W8"
        case hiraginoW7 = "HiraginoSans-W7"
        case kurenaido = "ZenKurenaido-Regular"
        case snell = "Snell Roundhand"
        case courier = "Courier New"
    }

    /// 英語の 大見出し(GOOD MORNING / FRIENDS / TRIP / 時刻の 大きい 数字)。大きく しない。
    /// S117G:Barlow Condensed を やめ SF Pro(Large Title と 同じ 系統)。大きな 数字は semibold、それ より 小さい 字は bold
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: size >= 60 ? .semibold : .bold, design: .default) }
    /// 写真の 日付スタンプ('26 11 25) ・ Trip の コード(OSA-7K2Q)。大きく しない(写真の 上の 飾り)。
    /// S117G:Space Mono を やめ SF Mono → S118T1:ふつうの システム書体(SF Pro)。数字の 幅だけ そろえる(`.monospacedDigit()`)
    static func stamp(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold).monospacedDigit() }
    /// 手書き:プリントの フチに 書く 名前。大きく しない(写真の 上の 飾り)
    static func hand(_ size: CGFloat) -> Font { .custom(Face.yusei.rawValue, fixedSize: size) }
    /// v169 の チェキの キャプション(手書き)。今の まま 文字サイズで 大きく なる(質問4 の ⑥ 待ち)
    static func handV169(_ size: CGFloat) -> Font { .custom(Face.yusei.rawValue, size: size) }
    /// v169 の テープの「9:00」。今の まま 文字サイズで 大きく なる(質問4 の ⑥ 待ち)
    static func stampV169(_ size: CGFloat) -> Font { .custom(Face.spaceMono.rawValue, size: size) }

    /// 本文 ・ ボタン ・ ラベル(システム書体)。文字サイズの 設定で 大きく なる(上限 accessibility2)。
    /// S118H:太さは BeReal の 日本語と 同じ 2段に まとめる(`jaWeight`:heavy ・ black → bold、medium 以下 → regular)。
    /// 日本語は iOS の ヒラギノ角ゴ が 太さに 合わせて 出る(regular = W3 ・ semibold / bold = W6)。
    /// 英語 だけの 字で heavy ・ black を のこす 時は `latin`
    static func ui(_ size: CGFloat, weight: Font.Weight = .bold, design: Font.Design = .default) -> Font {
        .system(size: LTTypeScale.scaled(size), weight: jaWeight(weight), design: design)
    }
    /// 段階26:決めた 環境の 文字サイズ(`@Environment(\.dynamicTypeSize)` を 読んだ 部品 ・ 上限 込み)で 大きく する。
    /// 書き出す 絵の 中(`LTTypeScale.standard`)では 標準の まま
    static func ui(_ size: CGFloat, weight: Font.Weight = .bold, design: Font.Design = .default, typeSize: DynamicTypeSize) -> Font {
        let c = LTTypeScale.override ?? LTTypeScale.category(for: typeSize)
        return .system(size: LTTypeScale.scaled(size, category: c), weight: jaWeight(weight), design: design)
    }
    /// S118H:英語 ・ 数字 だけの 小さな ラベル(「LATTAG ID」「DAY」など)で heavy ・ black を そのまま 使う 入口。
    /// 文字サイズで 大きく なる。日本語の 字には 使わない(日本語は `ui` か `LTText`)
    static func latin(_ size: CGFloat, weight: Font.Weight = .bold, design: Font.Design = .default) -> Font {
        .system(size: LTTypeScale.scaled(size), weight: weight, design: design)
    }
    /// S118H:BeReal の 日本語は 太さが 2段(W3 と W6)。ほかの 太さを いちばん 近い 方へ よせる
    /// (heavy ・ black = W7 ・ W8 → bold、medium = W4 ・ light 以下 → regular)。semibold は 日本語 W6 の まま 英字だけ 少し 細い
    nonisolated static func jaWeight(_ w: Font.Weight) -> Font.Weight {
        if w == .heavy || w == .black { return .bold }
        if w == .semibold || w == .bold { return w }
        return .regular
    }
    /// 小さな ラベル ・ 時刻(数字の 幅を そろえる)。文字サイズで 大きく なる
    static func label(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font { ui(size, weight: weight).monospacedDigit() }
    /// 大きく しない システム書体(写真の 上の 飾り ・ 決めうちの 丸や 枠の 中の アイコン)
    static func fixed(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: size, weight: weight, design: design)
    }

    /// 見出しの セリフ(Instrument Serif)。英語 だけの 飾りの 語(「First Take.」など)に 使う。大きく しない。
    /// S118H:日本語の 字は 明朝で なく ヒラギノ角ゴ W6(BeReal の 太字と 同じ 書体)へ つなぐ。日本語が 入る 見出しは `LTText.heading` に する
    static func serif(_ size: CGFloat, italic: Bool = false) -> Font {
        Font(cascaded(base: italic ? .serifItalic : .serif, fallback: .hiraginoW6, size: size))
    }
    /// 日本語の 大きな 見出し(名前 ・ Trip 名)。大きく しない。
    /// S118H:明朝(Later Mincho)を やめ、BeReal と 同じ システム書体の 太字(日本語 = ヒラギノ角ゴ W6)。
    /// 名前は 前の まま(呼ぶ 所が 多い)。新しく 書く 所は `LTText.heading(size)`
    static func mincho(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
    /// 古い 手書き(Caveat + 日本語は Klee One)。大きく しない
    static func caveat(_ size: CGFloat) -> Font { Font(cascaded(base: .caveat, fallback: .hiraginoW6, size: size)) }   // S118H:日本語は 角ゴ(Klee One を やめた)
    /// 名前で 書体を 出す(古い 画面の 飾り)。大きく しない。入って いなければ システム書体
    static func face(_ face: Face, _ size: CGFloat) -> Font { .custom(face.rawValue, fixedSize: size) }
    /// その 書体が この 端末で 使えるか
    static func has(_ face: Face) -> Bool { UIFont(name: face.rawValue, size: 12) != nil }
    /// 1行の 高さ(明朝の 行間を 合わせる 所だけ)
    static func lineHeight(_ face: Face, _ size: CGFloat) -> CGFloat? { UIFont(name: face.rawValue, size: size)?.lineHeight }

    // MARK: - 文字サイズ(Dynamic Type)

    /// pt の 大きさに いちばん 近い 文字の 役割(大きく なる 割合が 役割ごとに ちがう)。
    /// .large では 指定の 大きさの まま、AX2 では その 役割の 割合だけ 大きく なる
    nonisolated static func uiTextStyle(for size: CGFloat) -> UIFont.TextStyle {
        switch textStyle(for: size) {
        case .caption2: return .caption2
        case .caption: return .caption1
        case .footnote: return .footnote
        case .subheadline: return .subheadline
        case .callout: return .callout
        case .body: return .body
        case .title3: return .title3
        case .title2: return .title2
        case .title: return .title1
        default: return .largeTitle
        }
    }
    nonisolated static func textStyle(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<11.5: return .caption2
        case ..<12.5: return .caption
        case ..<13.5: return .footnote
        case ..<15.5: return .subheadline
        case ..<16.5: return .callout
        case ..<18.5: return .body
        case ..<21: return .title3
        case ..<25: return .title2
        case ..<31: return .title
        default: return .largeTitle
        }
    }

    /// 英語の 書体に 日本語の 字が 無い 時、`.cascadeList` で 日本語の 書体を うしろに つなぐ
    static func cascaded(base: Face, fallback: Face, size: CGFloat) -> UIFont {
        let key = "\(base.rawValue)|\(fallback.rawValue)|\(size)" as NSString
        if let hit = cascadeCache.object(forKey: key) { return hit }
        let baseFont = UIFont(name: base.rawValue, size: size) ?? .systemFont(ofSize: size)
        var font = baseFont
        if let fb = UIFont(name: fallback.rawValue, size: size) {
            font = UIFont(descriptor: baseFont.fontDescriptor.addingAttributes([.cascadeList: [fb.fontDescriptor]]), size: size)
        }
        cascadeCache.setObject(font, forKey: key)
        return font
    }
    nonisolated(unsafe) private static let cascadeCache = NSCache<NSString, UIFont>()
}

/// 段階6(F-Z-02):文字サイズ。本文 ・ ボタン ・ ラベル(`LTFont.ui` ・ `label`)は iPhone の 文字サイズの 設定で 大きく なる。
/// 大きさは 役割(`LTFont.textStyle(for:)`)ごとの 割合で、上限は accessibility2(ルートの `.dynamicTypeSize` と 同じ)。
/// `.system(size:)` の まま 大きさだけ 変える ので、ふつうの 大きさでは 前と 画素まで 同じ
/// (`.custom(relativeTo:)` で システム書体を 出すと 0.5pt きざみの 大きさで 字の 幅が かわる ため 使わない)。
/// 段階26:大きさの もとは SwiftUI の 環境(`dynamicTypeSize`)。ルート(`LTTypeScaleSync`)が 読んで `current` に 入れ、
/// `LTFont.ui` を 読んだ 画面は Observation で 見張って いる ので、開いた まま 変えても 全部の 部品が いっしょに 描きなおされる。
/// 一部だけ 上限を かける 所(`.dynamicTypeSize(...xxLarge)`)は `.ltFont(...)` か `LTFont.ui(_:typeSize:)` で その 環境を 読む。
/// 書き出す 絵(ImageRenderer)は `LTExportImage` で 標準(.large)に 固定する
enum LTTypeScale {
    static let maxSize: DynamicTypeSize = .accessibility2
    static let maxCategory: UIContentSizeCategory = .accessibilityLarge
    /// テスト用 ・ 書き出す 絵(nil = 環境の 大きさ)。ほかに もれない ように その 中だけ
    @TaskLocal static var override: UIContentSizeCategory?

    /// ルートの 環境の 大きさ(Observation で 見張る)
    @Observable @MainActor final class Current {
        var category: UIContentSizeCategory
        init(category: UIContentSizeCategory) { self.category = category }
    }
    /// はじめは iPhone の 設定(ルートが 環境を 読むまでの 1コマ目も 同じ 値)
    static let current = Current(category: UIApplication.shared.preferredContentSizeCategory)

    static var category: UIContentSizeCategory { clamp(override ?? current.category) }

    /// ルートの 環境が 変わった 時(LTTypeScaleSync から)。同じ 値なら 書かない(描きなおさない)
    static func update(_ size: DynamicTypeSize) {
        let c = UIContentSizeCategory(size)
        if current.category != c { current.category = c }
    }

    nonisolated static func clamp(_ c: UIContentSizeCategory) -> UIContentSizeCategory {
        if c == .unspecified { return .large }
        return c > maxCategory ? maxCategory : c
    }

    /// 環境の 大きさ(上限 つき)→ 計算に 使う 大きさ
    nonisolated static func category(for size: DynamicTypeSize) -> UIContentSizeCategory { clamp(UIContentSizeCategory(size)) }

    /// 書き出す 絵:中で 作る 字は 標準(.large)の 大きさ(使う 人の 文字サイズに かかわらず)
    static func standard<R>(_ body: () throws -> R) rethrows -> R {
        try $override.withValue(.large, operation: body)
    }

    /// pt → 今の 文字サイズでの pt(.large では そのまま)
    static func scaled(_ size: CGFloat) -> CGFloat { scaled(size, category: category) }

    /// pt → 決めた 文字サイズでの pt(上限 つき)
    static func scaled(_ size: CGFloat, category raw: UIContentSizeCategory) -> CGFloat {
        let c = clamp(raw)
        if c == .large { return size }
        let key = "\(c.rawValue)|\(size)" as NSString
        if let hit = cache.object(forKey: key) { return CGFloat(hit.doubleValue) }
        let v = UIFontMetrics(forTextStyle: LTFont.uiTextStyle(for: size)).scaledValue(for: size, compatibleWith: UITraitCollection(preferredContentSizeCategory: c))
        cache.setObject(NSNumber(value: Double(v)), forKey: key)
        return v
    }
    nonisolated(unsafe) private static let cache = NSCache<NSString, NSNumber>()
}

/// 段階26:ルートで 環境の 文字サイズを 読み、`LTTypeScale.current` に 入れる(上限を かけた 後の 中に 置く)
struct LTTypeScaleSync: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    func body(content: Content) -> some View {
        content.onChange(of: size, initial: true) { _, s in LTTypeScale.update(s) }
    }
}

/// 段階26:その 場所の 環境の 文字サイズ(`.dynamicTypeSize(...xxLarge)` などの 上限 込み)で `LTFont.ui` を かける
private struct LTEnvFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    let monospacedDigit: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View {
        let f = LTFont.ui(size, weight: weight, design: design, typeSize: typeSize)
        content.font(monospacedDigit ? f.monospacedDigit() : f)
    }
}

/// 段階26:書き出す 絵(ImageRenderer)。字は 使う 人の 文字サイズに かかわらず 標準(.large)の 大きさで 描く
/// (決めうちの 枠から はみ出さない)。View は `content` の 中で 作る(その 中の `LTFont.ui` も 標準に なる)
@MainActor
enum LTExportImage {
    static func uiImage<V: View>(scale: CGFloat, opaque: Bool = false, proposedSize: ProposedViewSize? = nil, @ViewBuilder _ content: () -> V) -> UIImage? {
        LTTypeScale.standard { renderer(scale: scale, opaque: opaque, proposedSize: proposedSize, content).uiImage }
    }
    static func cgImage<V: View>(scale: CGFloat, opaque: Bool = false, proposedSize: ProposedViewSize? = nil, @ViewBuilder _ content: () -> V) -> CGImage? {
        LTTypeScale.standard { renderer(scale: scale, opaque: opaque, proposedSize: proposedSize, content).cgImage }
    }
    private static func renderer<V: View>(scale: CGFloat, opaque: Bool, proposedSize: ProposedViewSize?, _ content: () -> V) -> ImageRenderer<some View> {
        let r = ImageRenderer(content: content().environment(\.dynamicTypeSize, .large))
        r.scale = scale
        r.isOpaque = opaque
        if let proposedSize { r.proposedSize = proposedSize }
        return r
    }
}

extension View {
    /// 段階26:`LTFont.ui` と 同じ 字。ただし その 場所の 環境(上限 込み)の 文字サイズで 大きく なる
    func ltFont(_ size: CGFloat, weight: Font.Weight = .bold, design: Font.Design = .default, monospacedDigit: Bool = false) -> some View {
        modifier(LTEnvFont(size: size, weight: weight, design: design, monospacedDigit: monospacedDigit))
    }
    /// S118H:日本語の 字の 役割(`LTText`)を かける:書体 ・ 太さ ・ 大きさ ・ 行間 ・ 字間。色は 呼ぶ 側(2番目の 字は `LTText.secondaryInk`)。
    /// 例:`Text("時間通りに投稿できるように通知をオンにしてね。").ltText(.caption)`
    func ltText(_ role: LTText, monospacedDigit: Bool = false) -> some View {
        modifier(LTTextModifier(role: role, monospacedDigit: monospacedDigit))
    }
}

/// S118H(ユーザー:「文字の 行間 ・ 書体は BeReal と 全く 同じ 形に。アプリの 日本語の 部分 全て」)。
/// BeReal の 日本語 画面(iPhone 393pt の スクショ)と 同じ 字を シミュレータで 描いて 重ね、幅 ・ 行の 間 ・ 濃さが 1pt 以内で 合った 値。
/// - 書体:システム書体だけ(英数字 = SF Pro ・ 日本語 = iOS の ヒラギノ角ゴ)。明朝 ・ セリフ ・ 手書き ・ 丸ゴの 日本語は 出さない
/// - 太さ:日本語は 2段。ふつう = `.regular`(W3)・ 太字 = `.bold`(W6)。heavy ・ black ・ medium は 使わない
/// - 行間:システムの まま(`lineSpacing` 0 = 1行 1.19em:15pt で 17.9pt ・ 13pt で 15.5pt)。足さない ・ 詰めない
/// - 字間:0(`tracking` を かけない)
/// - 2番目の 字の 色:BeReal は 白 62%(#9E9E9E)。いちばん 近い 今の 色 `LTColor.ink2`
/// どれも 文字サイズの 設定で 大きく なる(`LTFont.ui` と 同じ 割合 ・ 上限 accessibility2)。
enum LTText: Hashable {
    /// 本文 15 ふつう:複数行の 説明 ・ 空の 状態の 説明 ・ 投稿の ひとこと ・ 設定の 行の 名前(BeReal「あなたのBeRealをシェアして / 友達の投稿を見てみましょう。」)
    case body
    /// 補足 13 ふつう:カードの 説明 ・ 時刻 ・ 場所 ・ 一覧の 2行目 ・ 行の 下の 注意(BeReal「時間通りに投稿できるように通知をオンにしてね。」「12 時間前」)
    case caption
    /// 見出し 17 太字:かたまり ・ シート ・ 画面の 題(BeReal「投稿して表示」)
    case title
    /// 切りかえ 16 太字:上の タブ ・ 区切りの 見出し(BeReal「私の友達」「友達の友達」。えらんで いない 方は `secondaryInk`)
    case segment
    /// 名前 14 semibold:人の 名前 ・ 一覧の 1行目(BeReal の フィードの 名前「rii_9k」:幅 88 / 86px ・ 高さ 25 / 25px)
    case name
    /// ボタン 15 太字:丸い ボタン ・ 大きな ボタン(BeReal「BeRealを投稿する」)
    case button
    /// 小さな ボタン 13 太字:カードの 中の 丸い ボタン(BeReal「オンにする」)
    case buttonSmall
    /// 下の タブ 10 太字(BeReal「ホーム」「友達」「チャット」「メモリーズ」)
    case tabLabel
    /// BeReal に 無い 大きな 日本語の 見出し(名前 ・ Trip 名 ・ 画面の 大きな 題)。太字 ・ 大きさは 呼ぶ 側。明朝の 代わり
    case heading(CGFloat)

    var size: CGFloat {
        switch self {
        case .body, .button: return 15
        case .name: return 14
        case .caption, .buttonSmall: return 13
        case .title: return 17
        case .segment: return 16
        case .tabLabel: return 10
        case .heading(let s): return s
        }
    }
    var weight: Font.Weight {
        switch self {
        case .body, .caption: return .regular
        case .name: return .semibold
        case .title, .segment, .button, .buttonSmall, .tabLabel, .heading: return .bold
        }
    }
    /// 行間(足す 分)。BeReal は システムの まま
    static let lineSpacing: CGFloat = 0
    /// 字間。BeReal は 0
    static let tracking: CGFloat = 0
    /// 2番目の 字の 色(BeReal 白 62% に いちばん 近い 今の 色)
    static let secondaryInk = LTColor.ink2

    /// `Text` を `+` で つなぐ 所 ・ `.font()` しか 書けない 所の 字(行間と 字間は 0 の まま なので 同じ 見た目)
    var font: Font { LTFont.ui(size, weight: weight) }

    /// 表 ・ テスト用(役割の 名前)
    static let all: [LTText] = [.body, .caption, .title, .segment, .name, .button, .buttonSmall, .tabLabel]
}

/// S118H:`ltText` の 中身。その 場所の 環境の 文字サイズ(上限 込み)で 大きく する
private struct LTTextModifier: ViewModifier {
    let role: LTText
    let monospacedDigit: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View {
        let f = LTFont.ui(role.size, weight: role.weight, typeSize: typeSize)
        content
            .font(monospacedDigit ? f.monospacedDigit() : f)
            .lineSpacing(LTText.lineSpacing)
            .tracking(LTText.tracking)
    }
}

enum LTRadius {
    static let photo: CGFloat = 24
    static let card: CGFloat = 24
    static let button: CGFloat = 18
    static let sheet: CGFloat = 34
    static let pass: CGFloat = 26      // v135〜 搭乗券 ・ QR カード
    static let cheki: CGFloat = 6      // チェキの 白い 枠
}

enum LTSpacing {
    static let gutter: CGFloat = 16        // 画面の 左右
    static let feedPhotoInset: CGFloat = 10 // フィードの 写真の 左右
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 20
    static let minTap: CGFloat = 44        // 押せる 所の 最小
}

enum LTMotion {
    /// 仕様:ばね = cubic-bezier(.34,1.5,.64,1) ≒ spring(0.5, bounce 0.3)・ ふつう = (.2,.8,.2,1) ≒ smooth(0.35)
    static let springSpec = Animation.spring(duration: 0.5, bounce: 0.3)
    static let smoothSpec = Animation.smooth(duration: 0.35)
    /// 「あたため」「息」など の 秒数(styles.css と そろえる)
    static let breath: Double = 3.6        // まだの Friend の くもりが 息を する
    static let develop: Double = 1.5       // チェキの 現像

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)
    static let out = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.5)
    static let bounce = Animation.timingCurve(0.34, 1.5, 0.64, 1, duration: 0.45)   // ピントの カギが はずむ

    // MARK: 段階53(2-A):役の 名前の 5つの 動き。新しく 書く 動きは この 5つから えらぶ(生の .spring(…) を ふやさない ・ テストが 見張る)

    /// 押す(縮む ・ しずむ ・ もどる)。LTPressStyle ・ PrimaryButton が 使う
    static let tap = Animation.spring(response: 0.32, dampingFraction: 0.72)
    /// シート ・ 全画面 ・ 重ねた 板の 出入り
    static let sheet = Animation.spring(response: 0.4, dampingFraction: 0.88)
    /// カード ・ タイルが 出る ・ 動く ・ 大きさが 変わる(= spring と 同じ 値)
    static let card = spring
    /// ひらく(ぼかし ・ ベールが 消える。不透明度 だけに 使う ・ 0.8秒)
    static let reveal = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.8)
    /// 一覧の 行が ふえる ・ へる ・ 切りかえ
    static let list = Animation.easeOut(duration: 0.25)
    /// 視差効果を減らす 時(どの 動きも これ 1つ):0.3秒。動かすのは 不透明度 だけに する
    static let reduced = Animation.easeInOut(duration: 0.3)

    /// 視差効果を減らす を 見て 動きを えらぶ(`withAnimation(LTMotion.motion(.card, reduceMotion: rm))`)
    static func motion(_ animation: Animation, reduceMotion: Bool) -> Animation { reduceMotion ? reduced : animation }

    /// 5つの 名前(README ・ テスト)
    static let roles: [(name: String, animation: Animation)] = [
        ("tap", tap), ("sheet", sheet), ("card", card), ("reveal", reveal), ("list", list),
    ]
}

/// 英語の 大見出し:白 1色。1画面に 1つまで。
/// 段階55:白 → 灰の 金属風の グラデは 古く 見える(監査 2-5)ので やめた。強さは 字の 大きさで 出す
/// S116E:Apple の Large Title と 同じ 形に(SF Pro Bold 34 ・ 大文字に しない ・ 細長い 書体を やめる)。
/// `size` は 前の 呼び方の まま 受けとる(40〜52 → どれも 34。字の 大きさの 設定で 大きく なる)
struct DisplayTitle: View {
    let text: String
    var size: CGFloat = 52
    /// Large Title の 大きさ(Apple の 34pt)
    static let largeTitleSize: CGFloat = 34
    var body: some View {
        Text(text)
            .font(LTFont.ui(Self.largeTitleSize, weight: .bold))
            .foregroundStyle(LTColor.ink)
            .lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 写真の 上の 日付スタンプ(オレンジ ・ 少し にじむ)
/// 段階56:チェキの 白い 紙の 上は `onPaper: true`(paperInk2 ・ にじみ なし)。紙の 上に オレンジの 字を 置かない(DESIGN_SPEC:stamp / chekiFrame 1.94)
struct DateStamp: View {
    let text: String            // 例 "'26 11 25"
    var size: CGFloat = 12.5
    var onPaper = false
    /// 字の 色(テストで 見る)。紙の 上 = paperInk2 ・ 写真と 黒の 上 = stamp
    static func ink(onPaper: Bool) -> Color { onPaper ? LTColor.paperInk2 : LTColor.stamp }
    var body: some View {
        Text(text)
            .font(LTFont.stamp(size))
            .foregroundStyle(Self.ink(onPaper: onPaper))
            .shadow(color: onPaper ? .clear : .black.opacity(0.35), radius: 1.5, y: 0.5)     // S117G:にじみの 光(作り物の 質感)は やめ、写真の 上で 読める 影だけ
            .accessibilityHidden(true)   // 飾り。同じ 情報は 別の 所で 読む
    }
}

/// タグ(# だけに 色)。段階20(F-C-11):見るだけの # は スタンプの 色(v152)。押せる ・ えらんだ # だけ ライム(呼ぶ 側が 渡す)
/// 段階53:中身は LTChip(.tag)。名前は 前の まま 使える(見た目は 同じ)
struct TagChip: View {
    let text: String
    var hashColor: Color = TagHashColor.display
    var body: some View { LTChip(text, style: .tag(hash: hashColor)) }
}

/// 段階20(F-C-11):タグの「#」の 色は ここ だけで 決める。見るだけ = スタンプ(オレンジ)・ 押せる / えらんだ = ライム
enum TagHashColor {
    static let display = LTColor.stamp
    static let interactive = LTColor.lime
    static func color(interactive: Bool) -> Color { interactive ? Self.interactive : display }
}

/// カード ・ 投稿 ・ Friendの 丸を 押した 時に 少しだけ 縮む
/// 段階53:新しく 使わない。`LTPressStyle(.button)` へ 置きかえる(波2)。視差効果を減らす の 形だけ ちがう ので 今は 別名に しない
/// 段階83:action が 何も 鳴らさなかった 時 だけ 小さな tick(LTPressRules.fire)
struct PressShrinkStyle: PrimitiveButtonStyle {
    var haptic: LTHaptics.Moment? = .tap
    func makeBody(configuration: Configuration) -> some View {
        configuration.ltTap(haptic) { label, pressed in PressShrinkBody(label: label, pressed: pressed) }
    }
}

private struct PressShrinkBody: View {
    let label: ButtonStyleConfiguration.Label
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        label
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(LTMotion.spring, value: pressed)
    }
}

