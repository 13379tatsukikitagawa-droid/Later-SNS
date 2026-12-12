import SwiftUI
import SwiftData
import CoreMotion

// F-Z-20 の のこり:古い 下の 画面は 消した。のこりは 今の 画面が 使う データの 形と 部品だけ。
// P04:Home の 下(スクロール した 所)。上から Today(今日の フィルム)→ Active → Yesterday → Albums → On this day → Friends。
// 見本:L01〜L11(mock/src/app.js の arcToday / arcActive / arcYesterday / arcMondo / arcAlbums / arcFriends)。背景は #0A0A0B。

struct HomeV64LowerData {
    struct Today { var thumbs: [UIImage?] = []; var times: [String] = []; var dates: [Date] = [] }
    struct Hero { var photo: UIImage?; var tag: String = String(localized: "#朝"); var tagColor: Color = Color(hex: "9ED8FF"); var dateLabel = "NOV 15"; var moments = 0; var people = 0; var daysLeft = 6 }
    struct Tile: Identifiable { let id = UUID(); var photo: UIImage?; var name: String; var time: String?; var own = false; var kept = false }
    struct Album: Identifiable { let id = UUID(); var label: String; var left: String; var tiles: [UIImage?]; var more: Int; var hot = false }
    var today = Today()
    var hero: Hero?
    var tiles: [Tile] = []
    var albums: [Album] = []
    var onThisDay: (photo: UIImage?, daysLeft: Int, date: String)?
    var trips: [(id: UUID?, name: String, sub: String, cover: UIImage?, day: String, unread: Int)] = []
}

enum HVL {
    static let bg = Color(hex: "0A0A0B")
    static let line = Color.white.opacity(0.08)
    static let label = Color(hex: "8E8E93")
    static let card = Color(hex: "121214")

    /// v119 5章:アルバムの のこり(「あと 6日 ・ 金」/「あした 消える」)。2日 以下は ライム
    static func albumLeft(daysLeft: Int, date: Date) -> (text: String, hot: Bool) {
        if daysLeft <= 1 { return (String(localized: "あした消える"), true) }
        let f = DateFormatter(); f.locale = LTLang.locale; f.dateFormat = "E"
        return (String(localized: "あと\(daysLeft)日・\(f.string(from: date))"), daysLeft <= 2)
    }

    /// きのうの 曜日(「土曜日」)
    static func weekdayJA(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = LTLang.locale; f.dateFormat = "EEEE"
        return f.string(from: date)
    }
}
