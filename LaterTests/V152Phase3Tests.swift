import Testing
import Foundation
@testable import Later_再度

struct V152Phase3Tests {
    @Test func recapClosedUntilDec31At9() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let before = c.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 8, minute: 59))!
        let at = c.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 9))!
        #expect(!RecapRulesV152.isOpen(now: before, calendar: c))
        #expect(RecapRulesV152.isOpen(now: at, calendar: c))
        #expect(!RecapRulesV152.isOpen(now: c.date(from: DateComponents(year: 2026, month: 12, day: 1))!, calendar: c))
    }

    @Test func mutualFriendsDefaultsToEmptyAndShowsNoCount() {
        let r = YesterdayV64Input.Request(id: "a", name: "なな", sub: "@nana")
        #expect(r.mutual.isEmpty && r.avatar == nil)
    }
}
