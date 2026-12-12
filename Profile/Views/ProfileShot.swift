import Foundation

/// その日の1枚が届いているグループ(MEは含めない)。
struct ProfileShareGroup: Equatable {
    let name: String
    /// 自分以外のメンバーの人数
    let otherMemberCount: Int
}

/// 写真の 小さな 決めごと(フィルムの 日付 ・ 共有先の 文言)。
/// 前の Profile(点の フィールド ・ 全画面 ビューア ・ レール)は どこからも 開かない ので 段階31 で 消した。
enum ProfileShot {
    /// フィルムの日付「'26 10 03」(撮った日)。
    static func filmStamp(for date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "'%02d %02d %02d", (c.year ?? 0) % 100, c.month ?? 0, c.day ?? 0)
    }

    /// 共有先の 文言:「よいしょー」「よいしょー ＋2」
    static func shareSummary(groups: [ProfileShareGroup]) -> String {
        guard let first = groups.first else { return "" }
        return groups.count > 1 ? "\(first.name) ＋\(groups.count - 1)" : first.name
    }
}
