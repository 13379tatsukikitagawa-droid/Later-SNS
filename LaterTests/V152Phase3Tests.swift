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

struct V152RecapStatsTests {
    private func at(_ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Double {
        Calendar.current.date(from: DateComponents(year: 2026, month: m, day: d, hour: h, minute: min))!.timeIntervalSince1970
    }

    @Test func hoursTagsLongestAndType() {
        let e = [RecapTallyV152.Entry(at: at(11, 1, 16, 42), tags: ["エモい", "帰り道"]),     // 待ち 16h18m
                 RecapTallyV152.Entry(at: at(11, 2, 16, 10), tags: ["エモい"]),
                 RecapTallyV152.Entry(at: at(11, 3, 9, 0), tags: []),                        // 待ち 24h
                 RecapTallyV152.Entry(at: at(2025, 12, 31, 3), tags: ["古い"])]             // 2025 は 数えない
        let s = RecapStatsV152.make(entries: e, year: 2026)
        #expect(s.shots == 3)
        #expect(s.topTags.first == "エモい")
        #expect(s.longest?.h == 24 && s.longest?.m == 0)
        #expect(s.peakHour == 16 && s.type.l1 == "AFTER" && s.type.l2 == "SCHOOL")
        #expect(s.hours == 57)       // 16h18m + 16h50m + 24h = 57h08m(切りすて)
    }

    @Test func emptyHasNoPeakAndNoCrash() {
        let s = RecapStatsV152.make(entries: [])
        #expect(s.hours == 0 && s.peakHour == nil && s.longest == nil && s.topTags.isEmpty)
        #expect(s.type.l1 == "FIRST")
    }

    @Test func typeBuckets() {
        func type(_ h: Int) -> String { var s = RecapStatsV152(); s.hist[h] = 1; s.peakHour = h; return s.typeLine }
        #expect(type(7) == "MORNING"); #expect(type(12) == "LUNCH BREAK"); #expect(type(16) == "AFTER SCHOOL")
        #expect(type(21) == "AFTER DARK"); #expect(type(2) == "MIDNIGHT")
    }
}

struct V152TeaserTests {
    @Test func remainingFormat() {
        let now = Date(timeIntervalSince1970: 0)
        #expect(TeaserStoreV152.remaining(until: now.addingTimeInterval(20 * 3600 + 29 * 60), now: now) == "20H 29M")
        #expect(TeaserStoreV152.remaining(until: now.addingTimeInterval(-5), now: now) == "0H 00M")
    }

    @Test func markAndAnswer() {
        let d = Date(timeIntervalSince1970: 86_400 * Double(Int.random(in: 3000...9000)) + 3600 * 5)   // 毎回 ちがう 日(UserDefaults に のこるので)
        let other = d.addingTimeInterval(86_400 * 2)
        #expect(!TeaserStoreV152.wasTeased(shotDay: d))
        TeaserStoreV152.mark(shotDay: d)
        #expect(TeaserStoreV152.wasTeased(shotDay: d.addingTimeInterval(3600)))       // 同じ日
        #expect(!TeaserStoreV152.wasTeased(shotDay: other))
        for i in 1...70 { TeaserStoreV152.mark(shotDay: d.addingTimeInterval(-86_400 * Double(i))) }   // 60日を こえても
        TeaserStoreV152.mark(shotDay: d)
        #expect(TeaserStoreV152.wasTeased(shotDay: d))                                  // いちばん 新しく 予告した 日は のこる
    }
}

struct V156ZeroFriendsTests {
    @Test func nineLineAndHeadline() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let noon = c.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12, minute: 0))!
        #expect(ZeroFriendsRulesV156.remaining(now: noon, calendar: c) == "21:00")      // あしたの 9:00 まで
        let early = c.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 6, minute: 30))!
        #expect(ZeroFriendsRulesV156.remaining(now: early, calendar: c) == "2:30")      // きょうの 9:00 まで
        #expect(ZeroFriendsRulesV156.headline(partners: 1) == "あしたの9:00、\nふたりでひらく")
        #expect(ZeroFriendsRulesV156.headline(partners: 2) == "あしたの9:00、\nみんなでひらく")
    }
}

struct LongPassphraseTests {
    @Test func newFormatShapeAndStrength() {
        let words = GroupPassphraseWords.list
        let code = GroupInviteService.makeLongPassphrase(words: words)
        #expect(GroupInviteService.isLongPassphrase(code) && GroupInviteService.isPassphrase(code))
        #expect(code.split(separator: "-").count == 4)
        // 組み合わせ ≧ 100億
        let space = pow(Double(Set(words).count), 3) * pow(8, 4)
        #expect(space >= 1e10)
        // 数字は 2〜9 だけ
        #expect(code.suffix(4).allSatisfy { "23456789".contains($0) })
    }

    @Test func oldPassphrasesStillWork() {
        for old in ["peach408", "peach48", "hikari-2741"] { #expect(GroupInviteService.isPassphrase(old), "\(old)") }
        #expect(GroupInviteService.normalizePassphrase("hikari2741") == "hikari-2741")
        #expect(GroupInviteService.normalizePassphrase("#peach408") == "peach408")
        #expect(!GroupInviteService.isPassphrase("peach-meadow-3827"))             // ことば 2つ は 新しい 形では ない
    }

    @Test func normalizesTypingStyles() {
        for typed in ["Peach-Meadow-River-3827", "peach meadow river 3827", "#peach-meadow-river-3827", "ＰＥＡＣＨ－ＭＥＡＤＯＷ－ＲＩＶＥＲ－３８２７"] {
            #expect(GroupInviteService.normalizePassphrase(typed) == "peach-meadow-river-3827", "\(typed)")
        }
    }

    @Test func tripCodeAutoFormatLeavesLongPassphrasesAlone() {
        #expect(TripCodeV148.autoFormat("sea-gull-river-3827") == "sea-gull-river-3827")
        #expect(TripCodeV148.autoFormat("osa7q2k") == "OSA-7Q2K")
    }
}
