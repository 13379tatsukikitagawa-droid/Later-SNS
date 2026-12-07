import SwiftUI

// F-Z-20 の のこり:古い ビューア(VerticalPhotoViewer)の 画面と ページの 形(ViewerPage ・ LampTarget)は 消した。
// のこりは 今の 画面が 使う 手書きの 文字 だけ。

/// 手書きの文字(Yusei Magic・アプリに同梱。サブセットにない字は、システムの文字で出る)
enum ChekiFont {
    static let handName = LTFont.Face.yusei.rawValue
    static func hand(_ size: CGFloat) -> Font { LTFont.hand(size) }
}
