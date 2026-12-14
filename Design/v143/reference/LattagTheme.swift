import SwiftUI

// Lattag v143 のデザイントークン（参考実装）
// design/v133 の LattagTheme.swift をこのファイルで置きかえる（v133 から足したものに「v135〜」と書いた）。
// 既存の色定義（Color+Neon.swift など）があれば、この値に一本化すること。
//
// 守るルール
// ・土台は真っ黒。写真がいちばん目立つ
// ・ライム(#C8F25A)は「押せる物」だけ（例外：ピントが合った瞬間のカギ。撮影の結果を知らせる一瞬だけ）
// ・ガラスは「浮いている操作」だけ（タブ・#ボタン・アクセサリ・写真の上の小さいボタン）
// ・字は3つ：英語の大見出し=Barlow Condensed ExtraBold / UI=システム書体 / 日付スタンプ=Space Mono Bold
//   手書き(Yusei Magic)は、はじめての設定でプリントのフチに書く名前だけ

enum LTColor {
    static let bg        = Color(hex: 0x000000)   // 土台
    static let surface1  = Color(hex: 0x0E0E10)   // カード
    static let surface2  = Color(hex: 0x151517)   // 入力欄・小さいボタン
    static let surface3  = Color(hex: 0x1D1D20)
    static let surface4  = Color(hex: 0x28282C)   // v135〜 押した時の台
    static let hairline  = Color.white.opacity(0.08)
    static let hairline2 = Color.white.opacity(0.14)
    static let ink       = Color(hex: 0xF5F5F7)   // 文字
    static let ink2      = Color(hex: 0xA3A3AB)   // 弱い文字（小さい字はこれ以上の濃さ。v143 で ink3 の小さい字をやめた）
    static let ink3      = Color(hex: 0x66666E)   // 飾りの字だけ（読ませる字には使わない）

    static let lime      = Color(hex: 0xC8F25A)   // 押せる物だけ
    static let limeHi    = Color(hex: 0xE9FFB0)   // ライムの光った所（#レンズのハイライト）
    static let limeLo    = Color(hex: 0x9DC93A)   // ライムの影
    static let limeInk   = Color(hex: 0x0B0D06)   // ライムの上の文字・#・QRの点
    static let badge     = Color(hex: 0xFF4F98)   // 通知の数だけ
    static let stamp     = Color(hex: 0xFF9A3C)   // 写真の日付スタンプ・24時間ダイヤルの「9」だけ

    // タグの「#」だけに色をつける
    static let tagPink   = Color(hex: 0xFF7EB6)
    static let tagSky    = Color(hex: 0x6FC6FF)
    static let tagYellow = Color(hex: 0xFFD84D)
    static let tagGray   = Color(hex: 0x8C8C94)

    // 中身の見えないフィルム（ミルク色）とチェキの枠
    static let milkTop    = Color(hex: 0xECEAE3)
    static let milkBottom = Color(hex: 0xD2CEC3)
    static let chekiFrame = Color(hex: 0xF6F5F0)

    // v135〜 Trip の紙（搭乗券・Tripの見出し・QRカード・Recapの「DAY」）
    static let paper       = Color(hex: 0xF4F2EC)
    static let paperInk    = Color(hex: 0x111111)   // 紙の上の文字
    static let paperInk2   = Color(hex: 0x55524A)   // 紙の上の弱い文字
    static let paperLabel  = Color(hex: 0x726E65)   // 紙の上の小さいラベル（FROM / TO / SEAT）。4.5:1 以上

    // v143 撮影：タップでピントの場所をえらんだ時のカギ
    static let focusTap  = Color(hex: 0xFFD84D)

    /// v143 Trip のフィルムのコマ（ミルク色）の上に書く、撮った人の頭文字の色（4.5:1 以上）
    /// 本番は、メンバーの並び順でこの6色を順に使う（名前は入れない。uid から決めてもよい）
    static let frameInitials: [Color] = [
        Color(hex: 0x3A5C07),   // 自分
        Color(hex: 0xA8225F), Color(hex: 0x2850B8), Color(hex: 0x4A2FB0),
        Color(hex: 0x7E4A08), Color(hex: 0x1A6B44)
    ]
}

enum LTFont {
    /// 英語の大見出し（NAME / FRIENDS / TRIP / DAY 1 / 時刻の大きい数字）。1画面に1つまで
    static func display(_ size: CGFloat) -> Font { .custom("BarlowCondensed-ExtraBold", size: size) }
    /// 写真の日付スタンプ（'26 11 25）・Tripのコード（OSA-7K2Q）
    static func stamp(_ size: CGFloat) -> Font { .custom("SpaceMono-Bold", size: size) }
    /// はじめての設定で、プリントのフチに書く名前だけ（アプリに同梱ずみの Yusei Magic。
    /// PostScript 名は、いまのアプリで使っている指定に合わせる）
    static func hand(_ size: CGFloat) -> Font { .custom("YuseiMagic-Regular", size: size) }
    /// それ以外はシステム書体（SF Pro＋ヒラギノ）
    static func ui(_ size: CGFloat, weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight) }
}

enum LTRadius {
    static let photo: CGFloat  = 24
    static let card: CGFloat   = 24
    static let pass: CGFloat   = 26   // v135〜 搭乗券・QRカード
    static let button: CGFloat = 18
    static let sheet: CGFloat  = 34
    static let cheki: CGFloat  = 6    // チェキの白い枠
}

enum LTMotion {
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)
    static let out    = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.5)
    static let bounce = Animation.timingCurve(0.34, 1.5, 0.64, 1, duration: 0.45)   // ピントのカギがはずむ
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red:   Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue:  Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// 英語の大見出し：大文字・白→灰のグラデ。1画面に1つまで
struct DisplayTitle: View {
    let text: String
    var size: CGFloat = 52
    var body: some View {
        Text(text.uppercased())
            .font(LTFont.display(size))
            .foregroundStyle(
                LinearGradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white, location: 0.36),
                    .init(color: Color(hex: 0x8C8C94), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            )
            .accessibilityAddTraits(.isHeader)
    }
}

/// 写真の上の日付スタンプ（オレンジ・少しにじむ）。飾りなので読み上げない（同じ情報は別の所で読む）
struct DateStamp: View {
    let text: String            // 例 "'26 11 25"
    var size: CGFloat = 12.5
    var body: some View {
        Text(text)
            .font(LTFont.stamp(size))
            .foregroundStyle(LTColor.stamp)
            .shadow(color: Color(hex: 0xFF821E).opacity(0.75), radius: 2.5)
            .accessibilityHidden(true)
    }
}

/// タグ（#だけに色）。1枚に3つまで（v135〜。v133 の「2つまで」は古い）
struct TagChip: View {
    let text: String
    var hashColor: Color = LTColor.tagGray
    var body: some View {
        (Text("#").foregroundColor(hashColor) + Text(text).foregroundColor(LTColor.ink))
            .font(LTFont.ui(13, weight: .bold))
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Color.white.opacity(0.07), in: Capsule())
    }
}

/// 大きいライムのボタン（のせる・つぎへ・これで発券する など）
struct LimeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LTFont.ui(16, weight: .heavy))
            .foregroundStyle(LTColor.limeInk)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            .shadow(color: LTColor.lime.opacity(0.45), radius: 13, y: 8)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(LTMotion.spring, value: configuration.isPressed)
    }
}

/// カード・投稿・ともだちの丸を押した時に少しだけ縮む（振動はなし）
struct PressShrinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(LTMotion.spring, value: configuration.isPressed)
    }
}

extension View {
    /// ガラスは「浮いている操作」だけに使う。iOS 26 は Liquid Glass、それより前はマテリアル
    @ViewBuilder
    func ltGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }
}
