import ImageIO
import SwiftUI
import UIKit

// F-Z-20 の のこり:古い ビューア(VerticalPhotoViewer)の 画面は 消した。のこりは 今の 画面が 使う 形だけ。
// 1画面に1投稿・下スクロールだけ。同じ人の2〜3枚目だけ横スワイプ。
// いいね数・コメント・保存・共有は置かない(👍ハンコは1日1つ・数字なし)。

/// ビューアの1ページ
struct ViewerPage: Identifiable, Equatable {
    enum Source: Equatable {
        /// 端末にある写真(解禁ずみ)。データが空なら、モザイクで代用する
        case local(Data?)
        /// Mondo の公開写真(取りに行く)
        case mondo(MondoEntry)
    }

    enum Kind: Equatable {
        case photo
        /// 終わりのページ
        case end(title: String, body: String)
    }

    let id: String
    var kind: Kind = .photo
    var source: Source = .local(nil)
    var tags: [String] = []
    var capturedAt: Date?
    /// 撮った日(時刻がないとき:Mondo は「10.25」だけ)
    var dayText: String?
    /// グループの写真:撮った人の丸アイコン
    var authorSeed: UUID?
    var authorImage: Data?
    var showsAuthor = false
    /// 解禁前(鍵つきのモザイクのページ)
    var isLocked = false
    var tiny: Data?
    var tinyKey: String = ""
    /// 左上、‹ の右に出す名前(`#夕焼け` / グループ名)
    var label: String = ""
    /// 右上の「03 / 30」
    var counter: String = ""
    /// Mondo の写真:右上の ⋯(通報・ブロック・取り下げ)の対象
    var moreEntry: MondoEntry?
    /// 灯の置き場所(この場所・この日)。nil なら、灯に関わる表示を何も出さない
    var lamp: LampTarget?
    /// 発表ずみの一枚(押せない、ともったままの点灯アイコンを右下に静かに出す)
    var showsLitMark = false
    /// 世界の一枚:左下に地球のアイコン(丸、44pt)
    var showsGlobe = false
    /// 撮った人の名前(Mondo では出さない)
    var authorName: String?
    /// 街(区市町村まで)
    var city: String?
    /// 「···」の対象:撮った人(見えなくする)と、この写真(通報する)。自分の写真なら nil
    var authorRecordName: String?
    var photoRecordName: String?
}

/// ビューアのページが属する「灯の置き場所」
struct LampTarget: Equatable {
    /// 撮影日 yyyy-MM-dd
    let day: String
    /// `world` またはグループの recordName
    let scope: String
    /// ともす対象の写真。自分の写真・未解禁のときは nil(灯ボタンを出さない)
    let photoRecordName: String?
}

// MARK: - チェキ フィード(v14 ⑥ / v15)

// 1画面に1投稿。下スクロールだけ(viewAligned)。友達・グループ・Mondo で同じ部品。
// v14 以前の不具合:GeometryReader ごと .ignoresSafeArea() していたため proxy.safeAreaInsets.top が 0 になり、
// 上のバーが状態バー(ダイナミックアイランド)の位置に置かれていた。ここでは窓の安全領域を直接読む。

/// 手書きの文字(Yusei Magic・アプリに同梱。サブセットにない字は、システムの文字で出る)
enum ChekiFont {
    static let handName = LTFont.Face.yusei.rawValue
    static func hand(_ size: CGFloat) -> Font { LTFont.hand(size) }
}
