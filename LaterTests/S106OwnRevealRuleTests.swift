import Foundation
import Testing
import UIKit
@testable import Later_再度

/// S106:自分の きのうの 写真は「今日 1枚 撮ったら 1枚 ひらく」だけ(撮った 順 ・ サーバーでも 今日の 枚数を こえない)
@MainActor
struct S106OwnRevealRuleTests {
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        tokyo.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    /// 0〜3枚 撮った × きのう 1〜3枚:ひらく 数 = First Take(1枚目)+ min(今日, のこり)・ 古い 順(S118M)
    @Test(arguments: [0, 1, 2, 3], [1, 2, 3])
    func opensOnePerShot(shots: Int, yesterday: Int) {
        let y = [date(20, 10), date(20, 13), date(20, 18)].prefix(yesterday).map { $0 }
        let t = [date(21, 9, 30), date(21, 10), date(21, 11)].prefix(shots).map { $0 }
        let now = date(21, 12)
        let all = y + t
        let expected = 1 + min(shots, yesterday - 1)
        #expect(OwnReveal.openedYesterdayCount(now: now, ownCaptureDates: all, calendar: tokyo) == expected)
        for (i, d) in y.enumerated() {
            let st = OwnReveal.status(takenAt: d, now: now, ownCaptureDates: all, calendar: tokyo)
            if i < expected { #expect(st == .open, "shots \(shots) y \(yesterday) #\(i)") }
            else { #expect(st == .waiting(shots: i + 1 - expected), "shots \(shots) y \(yesterday) #\(i)") }
        }
        // Home の カード(古い 順)も 同じ
        let win = DailyWindow.yesterday(for: now, calendar: tokyo)
        let cards = HomeV134Rules.myYesterdayShots(y.map { (key: "\($0.timeIntervalSince1970)", captured: $0) }, window: win) { _, d in
            OwnReveal.isOpen(takenAt: d, now: now, ownCaptureDates: all, calendar: tokyo)
        }
        #expect(cards.filter(\.opened).count == expected)
        let firstOpen = cards.prefix(expected).allSatisfy { $0.opened }
        #expect(firstOpen)
        // カードの 1行:「ぜんぶ」は 本当に ぜんぶ の 時 だけ
        let card = HomeV134Rules.yesterdayCard(opened: expected, total: yesterday, shots: shots, night: false)
        #expect((card.line1 == "昨日は、全部開いた") == (expected == yesterday))
        if expected == 0 { #expect(card.line1 == "1枚撮ると、昨日の1枚が開く") }
        if expected > 0, expected < yesterday { #expect(card.line2 == "あと1枚撮ると、もう1枚開く") }
    }

    @Test("サーバーが 2枚 ひらいても、今日 1枚 なら 1枚 だけ(サーバーの えらんだ 1枚)")
    func serverIsCappedByTodayShots() {
        let y = [date(20, 10), date(20, 13), date(20, 18)]
        // サーバーが 3枚目 → 1枚目 の 順に ひらいた 記録
        let server = [date(20, 18), date(20, 10)]
        #expect(OwnReveal.openFlags(yesterday: y, todayShots: 1, serverOpened: server) == [false, false, true])
        #expect(OwnReveal.openFlags(yesterday: y, todayShots: 2, serverOpened: server) == [true, false, true])
        #expect(OwnReveal.openFlags(yesterday: y, todayShots: 0, serverOpened: server) == [false, false, false])
        // 同じ 1枚の 記録が 2つ あっても 1枚
        #expect(OwnReveal.openFlags(yesterday: y, todayShots: 3, serverOpened: [date(20, 13), date(20, 13)]) == [false, true, false])
        // 端末の 写真と 結べない 記録は 数えない
        #expect(OwnReveal.openFlags(yesterday: y, todayShots: 3, serverOpened: [date(19, 10)]) == [false, false, false])
        // まだの 1枚の「あと 何枚」
        #expect(OwnReveal.status(at: 0, flags: [false, false, true]) == .waiting(shots: 1))
        #expect(OwnReveal.status(at: 1, flags: [false, false, true]) == .waiting(shots: 2))
        #expect(OwnReveal.status(at: 2, flags: [false, false, true]) == .open)
    }

    @Test("ビューアの まだの 1行(1枚 =「撮ると1枚ひらく」・ 2枚 以上 ・ 夜)")
    func lockedLine() {
        #expect(MyYesterdayViewerV143.lockedLine(need: 1, night: false) == LTCopy.s55CardShootShort)
        #expect(MyYesterdayViewerV143.lockedLine(need: 2, night: false) == "あと2枚撮ると開く")
        #expect(MyYesterdayViewerV143.lockedLine(need: 1, night: true) == "9:00から撮れます")
    }

    @Test("S118P:まだの 板は 32px まで 小さく して から ぼかす(形が のこらない ・ 1回 だけ)")
    func lockedPlateIsTiny() {
        let src = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400)).image { c in
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 150, height: 400))
            UIColor.blue.setFill(); c.fill(CGRect(x: 150, y: 0, width: 150, height: 400))
        }
        let plate = MyYesterdayViewerV143.lockedPlate(key: "s106-test-\(UUID().uuidString)", source: src)
        #expect(max(plate.size.width, plate.size.height) <= LockedBlurS118.workMax + 0.5)
    }

    @Test("ビューア ・ プロフィール は 9:00 の 解禁(isUnlocked / PhotoDevelop)で 自分の きのうを ひらかない")
    func noTimeOnlyUnlockForOwnYesterday() throws {
        guard Stage03aSource.available else { return }
        func text(_ p: String) throws -> String { try String(contentsOf: Stage03aSource.root.appendingPathComponent(p), encoding: .utf8) }
        let viewer = try text("Today/V134/MyYesterdayViewerV143.swift")
        #expect(!viewer.contains("filter(\\.isUnlocked)"))
        #expect(viewer.contains("OwnReveal.status(takenAt:"))
        let archive = try text("Today/V64/ProfileArchiveRules.swift")
        #expect(!archive.contains("PhotoDevelop.isDeveloped"))
        let host = try text("Today/V64/HomeV64Host.swift")
        #expect(!host.contains("openedCount: OwnReveal.openedYesterdayCount"))
    }
}
