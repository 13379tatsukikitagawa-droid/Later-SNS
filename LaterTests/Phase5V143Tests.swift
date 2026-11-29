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

    @Test func daysLeftWithinSeven() {
        let now = d(2026, 11, 26)
        #expect(ProfileCalendarRulesV143.daysLeft(day: d(2026, 11, 22), now: now, cal: cal) == 3)    // 4日前 → あと3日
        #expect(ProfileCalendarRulesV143.daysLeft(day: d(2026, 11, 25), now: now, cal: cal) == 6)
        #expect(ProfileCalendarRulesV143.daysLeft(day: d(2026, 11, 26), now: now, cal: cal) == nil)  // きょう
        #expect(ProfileCalendarRulesV143.daysLeft(day: d(2026, 11, 10), now: now, cal: cal) == nil)  // 7日より 前
    }

    @Test func helpCopyHasNoBannedWordsAndFourItems() {
        #expect(HelpRulesV143.faq.count == 4)
        let all = HelpRulesV143.faq.map { $0.q + $0.a }.joined()
        #expect(!BannedWordsV136Tests.words.contains(where: all.contains))
    }

    @Test func keepPickRoundTrip() {
        let key = "2099-01-01"
        MEPickStore.set(day: key, shotID: "abc", imageData: nil, tags: [])
        #expect(MEPickStore.pick(day: key) == "abc")
        MEPickStore.remove(day: key)
        #expect(MEPickStore.pick(day: key) == nil)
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
