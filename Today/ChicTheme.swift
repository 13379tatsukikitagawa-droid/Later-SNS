import SwiftUI

/// 白 × シック(v7)の色。フェーズ1では「撮る前の今日のホーム」だけが使う。
enum ChicColor {
    static let paper = Color(hex: "FFFFFF")
    static let ink = Color(hex: "111111")
    static let sub = Color(hex: "6E6E73")
    static let fill = Color(hex: "F3F3F6")
    static let accent = Color(hex: "FF6A1A")
    /// チェキの白い紙
    static let instax = Color(hex: "FFFDF8")
    static let instaxShadow = Color(hex: "281E14")
    static let tape = Color(hex: "FFD60A")
    static let tapeLight = Color(hex: "FFEC96")
    static let stamp = Color(hex: "FF8A3D")
    static let star = Color(hex: "FFD60A")
    static let wave = Color(hex: "3D7BFF")
    static let flower = Color(hex: "FF5DA2")
    static let moonInk = Color(hex: "1A1A22")
    /// 細い線(白地の上の枠)
    static let line = Color(hex: "E4E4E8")
}

extension Palette {
    /// 夜のパレットか(昼のホームの色はそのまま、夜だけ切りかえるのに使う)
    var isNight: Bool { self == .night }
}

extension HomeState {
    /// 今日のホームは、どの状態でも「白 × シック」(ChicHomeView)。黒/白は ThemeClock(時刻)だけで決める。
    /// v14:以前は撮ったあと(deciding / ready / opened / more)だけ黒いホーム(HomeView.darkBody)に切りかえていて、
    /// 「撮影すると黒くなる」原因になっていた。
    var usesChicHome: Bool { true }
}

// MARK: - 落書き(デモのSVGのパスをそのまま写した Shape)

/// 黄色いテープ(72%の縞)。36×13。呼び出し側で回す。
struct ChicTape: View {
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<9, id: \.self) { index in
                Rectangle()
                    .fill((index % 2 == 0 ? ChicColor.tape : ChicColor.tapeLight).opacity(0.72))
                    .frame(width: 4)
            }
        }
        .frame(width: 36, height: 13)
        .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
        .accessibilityHidden(true)
    }
}

// MARK: - 文字の輪 + 点の輪
