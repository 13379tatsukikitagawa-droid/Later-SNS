import UIKit
import Testing
import Foundation
@testable import Later_再度

struct Phase5V143Tests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.firstWeekday = 1; c.locale = Locale(identifier: "ja_JP"); return c }
    private func d(_ y: Int, _ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day, hour: 12))! }

    @Test func calendarCellsStartOnSunday() {
        // 2026年11月1日は 日曜 → 先頭の 空きは 0
        let nov = ProfileCalendarRulesV143.cells(of: d(2026, 11, 15), cal: cal)
        #expect(nov.first! != nil && nov.count == 30)
        // 2026年12月1日は 火曜 → 先頭に 空き 2
        let dec = ProfileCalendarRulesV143.cells(of: d(2026, 12, 3), cal: cal)
        #expect(dec.prefix(2).allSatisfy { $0 == nil } && dec[2] != nil && dec.count == 2 + 31)
        #expect(ProfileCalendarRulesV143.title(d(2026, 11, 3)) == "NOVEMBER")
        #expect(cal.component(.month, from: ProfileCalendarRulesV143.shift(d(2026, 11, 15), by: -1, cal: cal)) == 10)
    }

    @Test func helpCopyHasNoBannedWordsAndFiveItems() {
        #expect(HelpRulesV143.faq.count == 5)                                   // S117F:先頭に「First Takeって?」
        let all = HelpRulesV143.faq.map { $0.q + $0.a }.joined()
        #expect(!BannedWordsV136Tests.words.contains(where: all.contains))
    }

    @Test @MainActor func legacyCopyRoundTrip() {
        let key = "2099-01-01"
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }.jpegData(compressionQuality: 0.8)!
        MEPickStore.setPrepared(day: key, shotID: "abc", jpeg: jpeg, tags: [])
        #expect(MEPickStore.pick(day: key) == "abc" && MEPickStore.imageData(day: key) != nil)
        MEPickStore.remove(day: key)
        #expect(MEPickStore.pick(day: key) == nil && MEPickStore.imageData(day: key) == nil)
    }
}

struct F3V144Tests {
    @Test func waitWeekHasSevenDaysLastIsToday() {
        var c = Calendar(identifier: .gregorian); c.locale = Locale(identifier: "ja_JP")
        let now = c.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 12))!   // 木曜
        let perDay = (0..<30).map { Double($0 % 5) * 3 }
        let w = WaitWeekRulesV144.days(perDay: perDay, todayIndex: 25, now: now, calendar: c)
        #expect(w.count == 7 && w.last?.label == "今日" && w.first?.label == "金")
        // 月の はじめの 日は 7日 さかのぼると 月の 外 → データ なし
        let early = WaitWeekRulesV144.days(perDay: perDay, todayIndex: 1, now: c.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12))!, calendar: c)
        #expect(early.prefix(5).allSatisfy { $0.hours == nil })
    }

    @Test func barHeightIsALowDotWithoutData() {
        #expect(WaitWeekRulesV144.barHeight(hours: nil) == 4)
        #expect(WaitWeekRulesV144.barHeight(hours: 0) == 4)
        #expect(WaitWeekRulesV144.barHeight(hours: 19) == 56)
        #expect(WaitWeekRulesV144.barHeight(hours: 1) >= 6)
    }
}
