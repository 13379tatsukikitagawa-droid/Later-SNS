import Testing
import Foundation
@testable import Later_再度

private enum Stage28Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

/// 段階28:レビューで 見つかった バグ(あなたのきのう ・ GOOD MORNING ・ 9:00 の 振動 ・ 予約 ・ 読み上げ)
@MainActor
struct Stage28ReviewFixesTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func date(_ h: Int, _ m: Int, day: Int = 26) -> Date { cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: h, minute: m))! }

    // MARK: 1. あなたのきのう は 自分の 写真から

    @Test("自分の きのう:窓の 中だけ ・ 同じ 1枚は 1つ ・ 古い 順 ・ 1枚 撮ると 古い 順に 1枚 ひらく")
    func myYesterdayShots() {
        let win = (open: date(9, 0, day: 25), close: date(9, 0, day: 26))
        let photos: [(key: String, captured: Date)] = [
            ("c", date(20, 0, day: 25)), ("a", date(10, 0, day: 25)), ("a", date(10, 0, day: 25)),   // 写し
            ("b", date(15, 0, day: 25)), ("old", date(8, 0, day: 25)), ("today", date(10, 0, day: 26))
        ]
        let s = HomeV134Rules.myYesterdayShots(photos, window: win, openedCount: 1)
        #expect(s.map(\.key) == ["a", "b", "c"])
        #expect(s.map(\.opened) == [true, false, false])
        #expect(HomeV134Rules.myYesterdayShots(photos, window: win, openedCount: 0).allSatisfy { !$0.opened })
        #expect(HomeV134Rules.myYesterdayShots(photos, window: win, openedCount: 5).allSatisfy { $0.opened })
        // カードは 枚数 ・ ひらいた 数で「はじめての1枚を撮ろう」に ならない
        let card = HomeV134Rules.yesterdayCard(opened: 1, total: s.count, shots: 1, night: false)
        #expect(card.line1 == "1枚ひらいた")
    }

    @Test("Host:あなたのきのう を 名前で しぼらず、自分の 写真(OwnReveal)から 作る")
    func hostBuildsMineFromOwnPhotos() {
        guard let host = Stage28Source.text("Today/V64/HomeV64Host.swift") else { return }
        #expect(!host.contains("$0.authorName == src.avatarName"))
        #expect(!host.contains("authorName != src.avatarName"))
        #expect(host.contains("HomeV134Rules.myYesterdayShots("))
        #expect(host.contains("OwnReveal.isOpen(takenAt: d, now: now)"))      // S106:1枚ずつ OwnReveal
    }

    // MARK: 2. 作者は ID で

    @Test("作者の キー:recordName → owner の recordName → owner の id → 名前(最後の 手段)")
    func authorKey() {
        #expect(HomeV134Rules.authorKey(recordName: "_abc", ownerRecordName: "_x", ownerID: "u", name: "ゆい") == "_abc")
        #expect(HomeV134Rules.authorKey(recordName: nil, ownerRecordName: "_x", ownerID: "u", name: "ゆい") == "_x")
        #expect(HomeV134Rules.authorKey(recordName: "", ownerRecordName: nil, ownerID: "u", name: "ゆい") == "u")
        #expect(HomeV134Rules.authorKey(recordName: nil, ownerRecordName: nil, ownerID: nil, name: "ゆい") == "name:ゆい")
        // 同じ 名前の 2人は 別の キー
        #expect(HomeV134Rules.authorKey(recordName: "_a", ownerRecordName: nil, ownerID: nil, name: "ゆい")
                != HomeV134Rules.authorKey(recordName: "_b", ownerRecordName: nil, ownerID: nil, name: "ゆい"))
    }

    // MARK: 3. 夜の せまい 形も 今日の 時刻

    @Test("夜の せまい 形 も 大きい 形と 同じ input.shotTimes")
    func compactNightUsesShotTimes() {
        guard let v = Stage28Source.text("Today/V134/HomeV134View.swift") else { return }
        #expect(v.contains("LightsOutV134(times: input.shotTimes, videoMs: input.shotVideoMs, target: status.target, now: input.now, compact: true)"))
        #expect(!v.contains("LightsOutV134(times: yesterdayTimes"))
    }

    // MARK: 4. GOOD MORNING は 覆いの 上に 出さない ・ くりかえさない

    @Test("GOOD MORNING:シート ・ 撮影画面 / 全画面(covered)・ 1回 出せなかった 間は 出さない")
    func canPresentGoodMorning() {
        #expect(HomeV134Rules.canPresentGoodMorning(sheetOpen: false, covered: false, blocked: false))
        #expect(!HomeV134Rules.canPresentGoodMorning(sheetOpen: true, covered: false, blocked: false))
        #expect(!HomeV134Rules.canPresentGoodMorning(sheetOpen: false, covered: true, blocked: false))
        #expect(!HomeV134Rules.canPresentGoodMorning(sheetOpen: false, covered: false, blocked: true))
        guard let v = Stage28Source.text("Today/V134/HomeV134View.swift") else { return }
        #expect(v.contains("@Environment(\\.homeCoveredV169) private var covered"))
        #expect(v.contains("|\\(covered)|\\(morningBlocked)\")"))
        #expect(v.contains("morningBlocked = true; showMorning = false"))
    }

    // MARK: 5. 9:00 の 振動は 1回

    @Test("9:00 の 振動:夜 → 朝 で GOOD MORNING を 出さない 時 だけ 判定で 鳴らす(出す 時は GOOD MORNING の 1回)")
    func nineAMRingsOnce() {
        // 開いた まま 9:00:前の 判定 = 夜、今 = 朝
        let flipped = HomeV134Rules.morningFlipped(lastCheckedNight: true, night: false)
        #expect(flipped)
        #expect(!HomeV134Rules.morningFlipped(lastCheckedNight: nil, night: false))     // ひらいた 時に もう 朝:鳴らさない
        #expect(!HomeV134Rules.morningFlipped(lastCheckedNight: false, night: false))
        #expect(!HomeV134Rules.morningFlipped(lastCheckedNight: false, night: true))
        // GOOD MORNING を 出す:判定では 鳴らさない(GOOD MORNING の 1回 だけ)→ 合わせて 1回
        let ringsWhenShown = (HomeV134Rules.ringsNineAMOnCheck(flipped: flipped, willShowGoodMorning: true) ? 1 : 0) + 1
        #expect(ringsWhenShown == 1)
        // 出さない:判定で 1回
        let ringsWhenNot = HomeV134Rules.ringsNineAMOnCheck(flipped: flipped, willShowGoodMorning: false) ? 1 : 0
        #expect(ringsWhenNot == 1)
        #expect(!HomeV134Rules.ringsNineAMOnCheck(flipped: false, willShowGoodMorning: false))
        // onChange(night) では 鳴らさない
        guard let v = Stage28Source.text("Today/V134/HomeV134View.swift") else { return }
        #expect(v.components(separatedBy: "LTHaptics.play(.nineAM)").count == 2)
        #expect(v.contains("ringsNineAMOnCheck("))
    }

    // MARK: 6. 戻した 1枚で 予約を 作りなおす

    @Test("rememberShots は 今の 枚数で 上書き(戻した 1枚を 数えた まま に しない)")
    func rememberShotsOverwrites() {
        let d = UserDefaults(suiteName: "stage28.\(UUID().uuidString)")!
        _ = NotifScheduleV170.rememberShots(2, now: date(20, 0), calendar: cal, defaults: d)
        _ = NotifScheduleV170.rememberShots(1, now: date(21, 0), calendar: cal, defaults: d)     // 1枚 戻した
        #expect(NotifScheduleV170.rememberShots(0, now: date(10, 0, day: 27), calendar: cal, defaults: d) == 1)
        guard let fc = Stage28Source.text("Camera/Services/FilmCounter.swift"),
              let r = fc.range(of: "func refundLast") else { return }
        let body = fc[r.lowerBound...].prefix(400)
        #expect(body.contains("NotifScheduleV170.refreshSoon()"))
    }

    // MARK: 7. 読み上げの 分は 切りすて ・ 夜の ヒント

    @Test("remainingSpoken:分は 切りすて(countdownText ・ spokenDuration と 同じ)")
    func remainingSpokenFloors() {
        let secs: TimeInterval = 7 * 3600 + 5 * 60 + 40
        #expect(HomeV134Rules.remainingSpoken(secs) == "あと7時間5分")
        #expect(HomeV134Rules.countdownText(remaining: secs) == "7h 5m")
        #expect(HomeV134Rules.remainingSpoken(secs) == LTCopy.a11yRemaining(time: HomeV134Rules.spokenDuration(secs)))
        #expect(HomeV134Rules.remainingSpoken(59 * 60 + 59) == "あと59分")
        #expect(HomeV134Rules.remainingSpoken(20) == "あと1分")
    }

    @Test("夜で 0枚の バーの ヒントは「残り時間をひらく」(夜の シートに 撮るボタンは ない)")
    func nightHint() {
        #expect(HomeV134Rules.filmBarHint(.sheet, night: true) == "残り時間をひらく")
        #expect(HomeV134Rules.filmBarHint(.sheet, night: false) == "残り時間と、撮るボタンをひらく")
        #expect(HomeV134Rules.filmBarHint(.develop, night: true) == "今日撮った写真を見る")
    }
}
