import Testing
import Foundation
@testable import Later_再度

// S118K:フィルム1本(Roll of 24)と フラッシュバックの 決まり
struct RollsS118Tests {
    private static var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }()

    private static func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0, _ s: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
    }

    /// n 枚(12月1日 10:00 から 1日 3枚 ・ 2時間 おき)
    private static func shots(_ n: Int, from day: Int = 1) -> [Date] {
        (0..<n).map { i in at(2026, 11, day + i / 3, 10 + (i % 3) * 2) }
    }

    private static func empty(now: Date) -> RollLedgerS118 {
        RollRulesS118.synced(RollLedgerS118(), captures: [], now: now, calendar: cal)
    }

    @Test("24枚で 1本 ・ グループごとの 写し(同じ 時刻)は 1枚 ・ のこりは いまの 本の コマ")
    func groupsBy24() {
        let base = Self.shots(50)
        let copies = base.prefix(10).map { $0.addingTimeInterval(0.3) }        // 同じ 1枚の 写し
        let now = Self.at(2026, 12, 14, 12)
        let l = RollRulesS118.synced(Self.empty(now: Self.at(2026, 11, 1, 9)), captures: base + copies, now: now, calendar: Self.cal)
        #expect(l.rolls.count == 2)
        #expect(l.rolls.allSatisfy { $0.count == RollRulesS118.framesPerRoll })
        #expect(l.rolls[0] == l.rolls[0].sorted())
        #expect(l.rolls[0].first == base[0].timeIntervalSinceReferenceDate)
        #expect(l.rolls[1].first == base[24].timeIntervalSinceReferenceDate)
        #expect(RollRulesS118.progress(l, captures: base + copies) == 2)
        #expect(RollRulesS118.columns * RollRulesS118.rows == RollRulesS118.framesPerRoll)
    }

    @Test("へらない:本に なった あと 写真を 消しても 本は のこる ・ 休んだ 日が あっても コマは 0 に もどらない")
    func neverResets() {
        let now = Self.at(2026, 12, 20, 12)
        let first = Self.shots(30)
        var l = RollRulesS118.synced(Self.empty(now: Self.at(2026, 11, 1, 9)), captures: first, now: now, calendar: Self.cal)
        #expect(l.rolls.count == 1)
        #expect(RollRulesS118.progress(l, captures: first) == 6)
        // 本の 中の 写真を 消す → 本は そのまま
        let deleted = Array(first.dropFirst(5))
        l = RollRulesS118.synced(l, captures: deleted, now: now, calendar: Self.cal)
        #expect(l.rolls.count == 1)
        #expect(l.rolls[0].first == first[0].timeIntervalSinceReferenceDate)
        #expect(RollRulesS118.progress(l, captures: deleted) == 6)
        // 1週間 休んで また 撮る → 前の コマに 足される
        let later = deleted + [Self.at(2026, 12, 19, 15)]
        l = RollRulesS118.synced(l, captures: later, now: now, calendar: Self.cal)
        #expect(RollRulesS118.progress(l, captures: later) == 7)
        #expect(l.rolls.count == 1)
    }

    @Test("ひらくのは 24枚目の 次の 9:00(8:59 は まだ ・ 9:00 で 1回 だけ)")
    func revealsAtNine() {
        let start = Self.at(2026, 12, 1, 9)
        var l = Self.empty(now: start)
        var caps = Self.shots(23)
        caps.append(Self.at(2026, 12, 13, 22, 30))                              // 24枚目:12月13日 22:30
        let evening = Self.at(2026, 12, 13, 23)
        l = RollRulesS118.synced(l, captures: caps, now: evening, calendar: Self.cal)
        #expect(l.rolls.count == 1)
        #expect(RollRulesS118.readyAt(l.rolls[0], calendar: Self.cal) == Self.at(2026, 12, 14, 9))
        #expect(RollRulesS118.pendingReveal(l, now: evening, calendar: Self.cal) == nil)
        #expect(RollRulesS118.pendingReveal(l, now: Self.at(2026, 12, 14, 8, 59, 59), calendar: Self.cal) == nil)
        #expect(RollRulesS118.nextReadyAt(l, now: evening, calendar: Self.cal) == Self.at(2026, 12, 14, 9))
        #expect(RollRulesS118.pendingReveal(l, now: Self.at(2026, 12, 14, 9), calendar: Self.cal) == 0)
        l = RollRulesS118.markRevealed(l, index: 0)
        #expect(RollRulesS118.pendingReveal(l, now: Self.at(2026, 12, 15, 12), calendar: Self.cal) == nil)
        #expect(RollRulesS118.nextReadyAt(l, now: evening, calendar: Self.cal) == nil)
    }

    @Test("はじめて 数える 人(前から 写真が ある):たまった 本は 新しい 1本 だけ 見せる")
    func firstSyncShowsOnlyLatest() {
        let now = Self.at(2026, 12, 14, 12)
        let l = RollRulesS118.synced(RollLedgerS118(), captures: Self.shots(80), now: now, calendar: Self.cal)
        #expect(l.initialized)
        #expect(l.rolls.count == 3)
        #expect(RollRulesS118.pendingReveal(l, now: now, calendar: Self.cal) == 2)
        let seen = RollRulesS118.markRevealed(l, index: 2)
        #expect(seen.revealedThrough == 3)
        #expect(RollRulesS118.pendingReveal(seen, now: now, calendar: Self.cal) == nil)
        // 2回目の 数えでは 見せた 印を 動かさない
        #expect(RollRulesS118.synced(seen, captures: Self.shots(80), now: now, calendar: Self.cal).revealedThrough == 3)
    }

    @Test("フラッシュバック:1年前 → 1か月前 → 1週間前 の 順 ・ ひらいた 写真 だけ ・ その 日 さいごの 1枚")
    func flashbackPick() {
        let now = Self.at(2026, 12, 14, 12)
        let year = [Self.at(2025, 12, 14, 10), Self.at(2025, 12, 14, 18)]
        let week = [Self.at(2026, 12, 7, 11)]
        let pick = FlashbackRulesS118.pick(year + week, now: now, isOpen: { _ in true }, calendar: Self.cal)
        #expect(pick?.kind == .year)
        #expect(pick?.taken == Self.at(2025, 12, 14, 18))
        #expect(FlashbackRulesS118.pick(week, now: now, isOpen: { _ in true }, calendar: Self.cal)?.kind == .week)
        #expect(FlashbackRulesS118.pick(year + week, now: now, isOpen: { _ in false }, calendar: Self.cal) == nil)
        #expect(FlashbackRulesS118.pick([Self.at(2026, 12, 10, 10)], now: now, isOpen: { _ in true }, calendar: Self.cal) == nil)
    }

    @MainActor
    @Test("本人ごとに 端末へ のこす(人が 変わると 別の 記録)")
    func storePerOwner() {
        let a = "test-roll-a-\(UUID().uuidString)", b = "test-roll-b-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: RollStoreS118.key(owner: a)); UserDefaults.standard.removeObject(forKey: RollStoreS118.key(owner: b)) }
        let store = RollStoreS118.shared
        let now = Self.at(2026, 12, 14, 12)
        #expect(store.sync(owner: a, captures: Self.shots(25), now: now).rolls.count == 1)
        #expect(RollStoreS118.stored(owner: a).rolls.count == 1)
        #expect(store.sync(owner: b, captures: [], now: now).rolls.isEmpty)
        #expect(RollStoreS118.stored(owner: a).rolls.count == 1)
    }

    @Test("Home で 朝に ひらく ・ Memories に フィルムの 列 と フラッシュバック ・ 文字は 英語つき")
    func wiring() throws {
        guard Stage03aSource.available else { return }
        let root = Stage03aSource.root
        let today = try String(contentsOf: root.appendingPathComponent("Today/TodayView.swift"), encoding: .utf8)
        #expect(today.contains("RollRevealHostS118(active: !launchPromptBusy)"))
        let mem = try String(contentsOf: root.appendingPathComponent("Today/V64/MemoriesS87View.swift"), encoding: .utf8)
        #expect(mem.contains("RollShelfViewS118(") && mem.contains("FlashbackCardS118(") && mem.contains("RollRevealS118("))
        let catalog = try String(contentsOf: root.appendingPathComponent("Localizable.xcstrings"), encoding: .utf8)
        for k in ["フィルム", "フィルムを1本撮りきりました", "%@・%lld枚", "%lldコマ目", "24コマ中%lldコマ", "1年前のきょう", "1か月前のきょう", "1週間前のきょう"] {
            #expect(catalog.contains("\"\(k)\" : {"), "\(k)")
        }
    }
}
