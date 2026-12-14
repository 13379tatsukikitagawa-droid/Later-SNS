import Foundation
import Testing
@testable import Later_再度

/// ProfileShot の のこり(フィルムの 日付 ・ 共有先の 文言)
@MainActor
struct ProfileShotTests {
    static let tokyo: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    /// 2026-10-03 を基準日とする。
    static func date(_ dayOffset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        tokyo.date(from: DateComponents(year: 2026, month: 10, day: 3 + dayOffset, hour: hour, minute: minute))!
    }

    static let group = ProfileShareGroup(name: "よいしょー", otherMemberCount: 4)

    @Test func フィルムの日付() {
        #expect(ProfileShot.filmStamp(for: Self.date(0, 12), calendar: Self.tokyo) == "'26 10 03")
    }

    @Test func 共有先ピルの文言() {
        let other = ProfileShareGroup(name: "かぞく", otherMemberCount: 2)
        let third = ProfileShareGroup(name: "ゼミ", otherMemberCount: 9)
        #expect(ProfileShot.shareSummary(groups: []) == "")
        #expect(ProfileShot.shareSummary(groups: [Self.group]) == "よいしょー")
        #expect(ProfileShot.shareSummary(groups: [Self.group, other, third]) == "よいしょー ＋2")
    }
}
