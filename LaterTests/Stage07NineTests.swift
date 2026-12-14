import Testing
import Foundation
@testable import Later_再度

/// 段階7:9:00 の うそを なくす(F-B-04 ・ F-B-05 ・ F-B-06 ・ F-F-01 ・ F-F-04 ・ F-A-06 ・ F-Z-06)
@MainActor
struct Stage07NineTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func date(_ h: Int, _ m: Int, _ s: Int = 0, day: Int = 26) -> Date { cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: h, minute: m, second: s))! }

    // MARK: F-B-04 今日の フィルム

    @Test("filmStatus:数字の 上の 字は 何までの 時間か(0枚 = 24:00 ・ 撮った あと = ひらくまで ・ 夜 = 9:00まで)")
    func filmStatusLead() {
        let z = HomeV134Rules.filmStatus(shots: 0, now: date(16, 58), calendar: cal)
        #expect(z.lead == "今日撮れるのは、あと" && z.target == date(0, 0, day: 27) && z.endLabel == "24:00")
        #expect(!z.sub.contains("9:00") && !z.lead.contains("9:00"))           // 24:00 まで 数えて いるのに 9:00 と 言わない
        let w = HomeV134Rules.filmStatus(shots: 0, now: date(16, 58), yesterdayWaiting: 2, calendar: cal)
        // F-Z-06 ・ F-B-08(段階13 と 合わせた):長い 形は きのうの 枚数、せまい 時は「撮るとひらく・24:00まで」。数える 先は 24:00
        #expect(w.sub == "昨日の2枚が待ってる・撮ると開く" && w.subShort == "撮ると開く・24:00まで" && w.target == date(0, 0, day: 27) && w.endLabel == "24:00")
        let one = HomeV134Rules.filmStatus(shots: 1, now: date(16, 58), yesterdayWaiting: 2, calendar: cal)
        #expect(one.lead == "9:00まで" && one.target == date(9, 0, day: 27) && one.endLabel == "明日の9:00" && one.sub == LTCopy.filmSubShot)
        let n = HomeV134Rules.filmStatus(shots: 0, now: date(2, 0), calendar: cal)
        #expect(n.lead == "9:00まで" && n.target == date(9, 0) && n.night)
    }

    @Test("残り時間:ふだんは「7h 5m」、1時間を 切ったら「29m」、最後の 10分(ラストコール)だけ 秒まで「9:54」")
    func countdownText() {
        #expect(HomeV134Rules.countdownText(remaining: 7 * 3600 + 5 * 60 + 30) == "7h 5m")
        #expect(HomeV134Rules.countdownText(remaining: 3600) == "1h")
        #expect(HomeV134Rules.countdownText(remaining: 3599) == "59m")
        #expect(HomeV134Rules.countdownText(remaining: 29 * 60 + 54) == "29m")
        #expect(HomeV134Rules.countdownText(remaining: 601) == "10m")
        #expect(HomeV134Rules.countdownText(remaining: 599) == nil)
        #expect(HomeV134Rules.countdownText(remaining: 0) == nil)
    }

    @Test("読み上げ:「あと7時間5分」")
    func remainingSpoken() {
        #expect(HomeV134Rules.remainingSpoken(7 * 3600 + 5 * 60) == "あと7時間5分")
        #expect(HomeV134Rules.remainingSpoken(3600) == "あと1時間")
        #expect(HomeV134Rules.remainingSpoken(45 * 60) == "あと45分")
        #expect(HomeV134Rules.remainingSpoken(20) == "あと1分")
    }

    @Test("撮って いない 日は 線に ライムの 点を 出さない ・「撮る」は 1つ だけ")
    func emptyFilm() {
        let z = HomeV134Rules.filmStatus(shots: 0, now: date(13, 0), calendar: cal)
        #expect(HomeV134Rules.filmProgress(shotTimes: [], target: z.target, now: date(13, 0)) == 0)
        #expect(HomeV134Rules.shootSlot(shots: 0, status: z) == 0)
        let one = HomeV134Rules.filmStatus(shots: 1, now: date(13, 0), calendar: cal)
        #expect(HomeV134Rules.shootSlot(shots: 1, status: one) == 1)
        #expect(HomeV134Rules.filmProgress(shotTimes: [date(12, 0)], target: one.target, now: date(13, 0)) > 0)
        #expect(HomeV134Rules.shootSlot(shots: 3, status: HomeV134Rules.filmStatus(shots: 3, now: date(13, 0), calendar: cal)) == nil)
        #expect(HomeV134Rules.shootSlot(shots: 0, status: HomeV134Rules.filmStatus(shots: 0, now: date(2, 0), calendar: cal)) == nil)
    }

    // MARK: F-B-05 消灯の 文

    @Test("消灯の 文:0枚 ・ 1枚 ・ 3枚(max(1, n) を やめた ・ 読み上げは 同じ 文 + のこり時間)")
    func nightCopy() {
        let target = date(9, 0), now = date(1, 55)
        #expect(HomeV134Rules.nightLead(shots: 0) == "9:00から、\n今日の3枚が撮れる")
        #expect(HomeV134Rules.nightLead(shots: 1) == "9:00から、\n1枚撮るたびに1枚開く")
        #expect(HomeV134Rules.nightLead(shots: 3) == HomeV134Rules.nightLead(shots: 1))
        #expect(HomeV134Rules.nightSpoken(shots: 0, now: now, target: target) == "9:00まで、あと7時間5分。9:00から、今日の3枚が撮れる")
        #expect(HomeV134Rules.nightSpoken(shots: 1, now: now, target: target) == "9:00まで、あと7時間5分。9:00から、1枚撮るたびに1枚開く")
        #expect(HomeV134Rules.nightSpoken(shots: 3, now: now, target: target).hasSuffix("1枚撮るたびに1枚開く"))
        for n in [0, 1, 3] { #expect(!HomeV134Rules.nightLead(shots: n).contains("1枚は") && !HomeV134Rules.nightLead(shots: n).contains("{")) }
    }

    // MARK: F-B-06 9:00 の 切りかえ(デバッグの 時計と 同じ 計算)

    @Test("8:59:59 → 9:00:00 は 朝への 切りかえ 1回 ・ 0:00 は 夜へ")
    func nineFlip() {
        #expect(HomeV134Rules.flip(from: date(8, 59, 59), to: date(9, 0, 0), calendar: cal) == .morning)
        #expect(HomeV134Rules.flip(from: date(9, 0, 0), to: date(9, 0, 30), calendar: cal) == .none)
        #expect(HomeV134Rules.flip(from: date(23, 59, 59), to: date(0, 0, 0, day: 27), calendar: cal) == .night)
        #expect(HomeV134Rules.flip(from: date(10, 0), to: date(10, 0, day: 27), calendar: cal) == .none)    // 昼 → 次の 日の 昼(GOOD MORNING は 日付で 見る)
        #expect(HomeV134Rules.flip(from: date(2, 0), to: date(10, 0, day: 27), calendar: cal) == .morning)  // 裏から もどった 時も 夜 → 朝
        let t = HomeV134Rules.flipTimes(after: date(8, 59, 50), count: 4, calendar: cal)
        #expect(t == [date(9, 0), date(0, 0, day: 27), date(9, 0, day: 27), date(0, 0, day: 28)])
        #expect(HomeV134Rules.flipTimes(after: date(9, 0), count: 1, calendar: cal) == [date(0, 0, day: 27)])
        // 9:00 を すぎた 瞬間に GOOD MORNING(きのうの 写真が 待って いる 時だけ)
        #expect(!HomeV134Rules.shouldShowGoodMorning(now: date(8, 59, 59), lastShownDay: nil, hasYesterday: true, calendar: cal))
        #expect(HomeV134Rules.shouldShowGoodMorning(now: date(9, 0, 0), lastShownDay: nil, hasYesterday: true, calendar: cal))
    }

    @Test("GOOD MORNING の 数は まだ ひらいて いない 枚数(うその 数を 言わない)")
    func morningWaiting() {
        #expect(HomeV134Rules.morningWaiting(yesterday: 3, shotsToday: 0) == 2)          // S118M:First Take は 9:00 に ひらく
        #expect(HomeV134Rules.morningWaiting(yesterday: 3, shotsToday: 1) == 1)
        #expect(HomeV134Rules.morningWaiting(yesterday: 0, shotsToday: 0) == 0)
        #expect(HomeV134Rules.morningWaiting(yesterday: 1, shotsToday: 3) == 0)
        #expect(LTCopy.morningLead(count: "2") == "昨日の2枚が待ってる")
    }

    // MARK: F-F-01 ・ F-F-04 通知の 予約

    private func plan(_ now: Date, today: Int, yesterday: Int, morning: Bool = true, last: Bool = true) -> [NotifScheduleV170.Entry] {
        NotifScheduleV170.plan(now: now, shotsToday: today, shotsYesterday: yesterday, morningOn: morning, lastCallOn: last, calendar: cal)
    }

    @Test("予約は 1日ずつ(くり返さない)・7日 ぶん ・ id は 日ごと")
    func sevenDays() {
        let p = plan(date(13, 0), today: 0, yesterday: 2)
        let last = p.filter { $0.kind == .lastCall }
        #expect(last.count == 7)
        #expect(Set(p.map(\.id)).count == p.count)
        let sixth = cal.date(byAdding: .day, value: 6, to: date(23, 50))!
        #expect(last.first?.fire == date(23, 50) && last.last?.fire == sixth)
        #expect(p.allSatisfy { $0.fire > date(13, 0) && $0.fire <= sixth })
    }

    @Test("朝 9:00:きのう 0枚の 日は 送らない ・ 撮ったら 次の 朝を 入れる")
    func morningOnlyAfterShots() {
        #expect(plan(date(13, 0), today: 0, yesterday: 2).filter { $0.kind == .morning }.isEmpty)
        let after = plan(date(13, 0), today: 1, yesterday: 0).filter { $0.kind == .morning }
        #expect(after.count == 1 && after.first?.fire == date(9, 0, day: 27))
        #expect(after.first?.bodyKey == nil)                                                        // S118L:その 日の お題を 入れた 文(予約の 時に 決める)
        #expect(after.first?.body == NotifScheduleV170.morningBody(prompt: DailyQuestion.text(for: date(9, 0, day: 27), english: LTLang.isEnglish)))
        // 夜 2:00(まだ きのうの 日):前の 夕方に 撮って いれば けさ 9:00
        let night = plan(date(2, 0, day: 27), today: 1, yesterday: 0).filter { $0.kind == .morning }
        #expect(night.map(\.fire) == [date(9, 0, day: 27)])
        #expect(plan(date(13, 0), today: 1, yesterday: 0, morning: false).filter { $0.kind == .morning }.isEmpty)
    }

    @Test("ラストコール:今日 撮ったら 今日の 分を 取り消す ・ きのう 撮った 日は「撮ると、きのうの1枚がひらく」")
    func lastCall() {
        let before = plan(date(13, 0), today: 0, yesterday: 2).filter { $0.kind == .lastCall }
        #expect(before.first?.fire == date(23, 50) && before.first?.body == "あと10分。撮ると、昨日の1枚が開く")
        #expect(before.dropFirst().allSatisfy { $0.body == "あと10分。今日の1枚を撮ろう" })
        let shot = plan(date(13, 5), today: 1, yesterday: 2).filter { $0.kind == .lastCall }
        #expect(!shot.contains { $0.fire == date(23, 50) })                           // 今日の 分は ない
        #expect(shot.first?.fire == date(23, 50, day: 27) && shot.first?.body == "あと10分。撮ると、昨日の1枚が開く")
        #expect(shot.count == 6)
        #expect(plan(date(23, 55), today: 0, yesterday: 0).filter { $0.kind == .lastCall }.first?.fire == date(23, 50, day: 27))
        #expect(plan(date(13, 0), today: 0, yesterday: 0, last: false).filter { $0.kind == .lastCall }.isEmpty)
    }

    @Test("前の 日の 枚数を 1つ 覚える(朝と ラストコールの ため)")
    func rememberShots() {
        let d = UserDefaults(suiteName: "stage07.test.\(UUID().uuidString)")!
        #expect(NotifScheduleV170.rememberShots(2, now: date(20, 0), calendar: cal, defaults: d) == 0)
        #expect(NotifScheduleV170.rememberShots(0, now: date(10, 0, day: 27), calendar: cal, defaults: d) == 2)
        #expect(NotifScheduleV170.rememberShots(0, now: date(2, 0, day: 28), calendar: cal, defaults: d) == 2)   // 28日 2:00 は まだ 27日の 日(前の 日 = 26日)
        #expect(NotifScheduleV170.rememberShots(0, now: date(10, 0, day: 28), calendar: cal, defaults: d) == 0)  // 28日の 日:前の 日(27日)は 0枚
    }

    // MARK: F-A-06 ・ F-Z-06 文

    @Test("初回設定の 見本は 本物の 朝の 通知と 同じ 文字列 ・ 24:00 の 決まりは 表から")
    func copyRules() {
        #expect(NotifScheduleV170.morningBody == NSLocalizedString("notification.daily.body", comment: ""))
        #expect(!NotifScheduleV170.morningBody.contains("3枚"))
        #expect(HelpRulesV143.faq.first { $0.id == 0 }?.a == LTCopy.faqWaitA && LTCopy.faqWaitA.contains("撮るたびに") && LTCopy.faqWaitA.contains("24:00"))
        #expect(HelpRulesV143.faq.first?.a == LTCopy.s117FaqA)                  // S117F:いちばん 上は First Take(待つ わけは その 次)
        #expect(!LTCopy.faqWaitA.contains("次の朝9:00まで"))
        #expect(LTCopy.notifSettingMorningSub == "昨日撮った日だけ")
    }
}
