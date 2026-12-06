import SwiftUI

// v134 Phase 1:デザインの 決まり(トークン)。色の 数字は ここと `LattagPalette`(Shared)だけに 書く。
// 守る こと:土台は 真っ黒 ・ ライムは 押せる 物だけ ・ ガラスは 浮いている 操作だけ(`lgGlass`)・
// 字は 3つ(Barlow Condensed = 英語の 大見出し ・ システム書体 = UI ・ Space Mono Bold = 日付スタンプ)。

enum LTColor {
    static let bg        = Color(hex6: 0x000000)
    static let surface1  = Color(hex6: 0x0E0E10)
    static let surface2  = Color(hex6: 0x151517)
    static let surface3  = Color(hex6: 0x1D1D20)
    static let surface4  = Color(hex6: 0x28282C)       // v135〜 押した時の 台
    static let hairline  = Color.white.opacity(0.08)
    static let hairline2 = Color.white.opacity(0.14)
    static let ink       = Color(hex6: 0xF5F5F7)
    static let ink2      = Color(hex6: 0xA3A3AB)
    static let ink3      = Color(hex6: 0x66666E)       // 飾りの 字だけ(小さい 字は ink2 以上)
    /// 写真 ・ カメラ ・ ぼかし ・ ガラスの 上の 2番目の 字(下が 透けて 見える ink2。白 64%)。かたい 暗い 地では ink2 を 使う
    static let ink2OnPhoto = Color.white.opacity(0.64)

    static let lime      = LattagPalette.lime          // 押せる 物だけ(定義は 1か所)
    static let limeHi    = Color(hex6: 0xE9FFB0)       // ライムの 光った 所(#レンズの ハイライト)
    static let limeLo    = Color(hex6: 0x9DC93A)       // ライムの 影
    static let limeInk   = Color(hex6: 0x0B0D06)       // ライムの 上の 文字 ・ # ・ QR の 点
    static let badge     = Color(hex6: 0xFF4F98)       // 通知の 数だけ
    static let stamp     = Color(hex6: 0xFF9A3C)       // 写真の 日付スタンプ ・ 24時間ダイヤルの「9」だけ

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
    static let hair       = Color.white.opacity(0.08)          // 仕様の hair(= hairline)
    static let hair2      = Color.white.opacity(0.14)          // 仕様の hair2(= hairline2)
    static let veil       = Color(hex6: 0xC9D4CE)              // 現像中の 膜(0.79,0.83,0.81)
    static let handInk    = Color(hex6: 0x2B2823)              // 紙の 上の 字・チェキの 手書きの 名前
    static let stampGlow  = Color(hex6: 0xFF821E, opacity: 0.75)   // スタンプの うっすら 光
    /// プロフィールの 頭の タグの シール(1枚目 ライム ・ 2枚目 ピンク ・ 3枚目 空色)。ここ だけで 使う
    static let sticker: [Color] = [Color(hex6: 0xC8F25A), Color(hex6: 0xEE5E9C), Color(hex6: 0x9ED8FF)]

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

enum LTFont {
    /// 英語の 大見出し(GOOD MORNING / FRIENDS / TRIP / 時刻の 大きい 数字)
    static func display(_ size: CGFloat) -> Font { .custom("BarlowCondensed-ExtraBold", size: size) }
    /// 写真の 日付スタンプ('26 11 25) ・ Trip の コード(OSA-7K2Q)
    static func stamp(_ size: CGFloat) -> Font { .custom("SpaceMono-Bold", size: size) }
    /// 手書き:はじめての 設定で、プリントの フチに 書く 名前だけ
    static func hand(_ size: CGFloat) -> Font { .custom("YuseiMagic-Regular", size: size) }
    /// それ以外は システム書体
    static func ui(_ size: CGFloat, weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight) }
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
}

/// 英語の 大見出し:大文字 ・ 白 → 灰の グラデ。1画面に 1つまで
struct DisplayTitle: View {
    let text: String
    var size: CGFloat = 52
    var body: some View {
        Text(text.uppercased())
            .font(LTFont.display(size))
            .foregroundStyle(LinearGradient(stops: [
                .init(color: .white, location: 0),
                .init(color: .white, location: 0.36),
                .init(color: LTColor.tagGray, location: 1),
            ], startPoint: .top, endPoint: .bottom))
            .accessibilityAddTraits(.isHeader)
    }
}

/// 写真の 上の 日付スタンプ(オレンジ ・ 少し にじむ)
struct DateStamp: View {
    let text: String            // 例 "'26 11 25"
    var size: CGFloat = 12.5
    var body: some View {
        Text(text)
            .font(LTFont.stamp(size))
            .foregroundStyle(LTColor.stamp)
            .shadow(color: Color(hex6: 0xFF821E, opacity: 0.75), radius: 2.5)
            .accessibilityHidden(true)   // 飾り。同じ 情報は 別の 所で 読む
    }
}

/// タグ(# だけに 色)
struct TagChip: View {
    let text: String
    var hashColor: Color = LTColor.tagGray
    var body: some View {
        (Text("#").foregroundColor(hashColor) + Text(text).foregroundColor(LTColor.ink))
            .font(LTFont.ui(13))
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Color.white.opacity(0.07), in: Capsule())
    }
}

/// 大きい ライムの ボタン(のせる ・ つぎへ)
struct LimeButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LTFont.ui(16, weight: .heavy))
            .foregroundStyle(LTColor.limeInk)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            .shadow(color: LTColor.lime.opacity(0.45), radius: 13, y: 8)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(LTMotion.spring, value: configuration.isPressed)
    }
}

/// カード ・ 投稿 ・ Friendの 丸を 押した 時に 少しだけ 縮む(振動は なし)
struct PressShrinkStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(LTMotion.spring, value: configuration.isPressed)
    }
}

extension View {
    /// ガラスは「浮いている 操作」だけに 使う。iOS 26 は Liquid Glass、それより 前は マテリアル
    @ViewBuilder
    func ltGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }
}
