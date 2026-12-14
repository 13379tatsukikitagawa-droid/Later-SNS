import Testing
import Foundation
@testable import Later_再度

// 段階13:9:00の ごほうびと 返事(F-B-07 ・ F-B-08 ・ F-B-15 ・ F-B-16 ・ F-Z-12 ・ F-Z-15)。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage03aFixesTests と 同じ やり方)。

private enum Stage13Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

struct Stage13WaitedTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ h: Int, _ m: Int) -> Date { tokyo.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: h, minute: m))! }

    @Test("待った 時間は「16時間20分待った」の 1つの 書き方(見た目も 読み上げも)")
    func waitedHasOneShape() {
        #expect(HomeV134Rules.waitedText(seconds: 16 * 3600 + 20 * 60) == "16時間20分待った")
        #expect(HomeV134Rules.waitedText(seconds: 16 * 3600) == "16時間待った")
        #expect(HomeV134Rules.waitedText(seconds: 20 * 60) == "20分待った")
        #expect(HomeV134Rules.waitedText(seconds: -5) == "0分待った")
        #expect(HomeV134Rules.waitedLabel(captured: at(16, 40), calendar: tokyo) == "16時間20分待った")
        #expect(HomeV134Rules.waitedSpoken(captured: at(16, 40), calendar: tokyo) == HomeV134Rules.waitedLabel(captured: at(16, 40), calendar: tokyo))
        #expect(PinFormatV147.waited(16 * 3600 + 20 * 60) == "16時間20分待った")
        for s in [HomeV134Rules.waitedLabel(captured: at(9, 5), calendar: tokyo), PinFormatV147.waited(3600)] {
            #expect(!s.contains("h") && !s.contains("WAITED") && !s.contains("見ないで"), "\(s)")
        }
    }

    @Test("「16h20m」「見ないで待った N時間」の 書き方が 画面に のこって いない")
    func oldShapesAreGone() {
        for p in ["Today/V134/HomeV134Cards.swift", "Today/V134/StoryV134.swift", "Today/V134/MyYesterdayViewerV143.swift", "Today/V147/PeopleV147.swift", "Today/V134/ProfileV143.swift"] {
            guard let t = Stage13Source.text(p) else { continue }
            #expect(!t.contains(") 待った\""), "\(p)")
            #expect(!t.contains("h\\(String(format:"), "\(p)")
            #expect(!t.contains("見ないで待った \\("), "\(p)")
        }
    }
}

struct Stage13MorningTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ h: Int, _ m: Int) -> Date { tokyo.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: h, minute: m))! }

    @Test("GOOD MORNING の 見出しは 時間で 変わる(11:00 より 後は YESTERDAY)")
    func headlineFollowsTheClock() {
        #expect(HomeV134Rules.goodMorningHeadline(now: at(9, 0), calendar: tokyo) == ["GOOD", "MORNING"])
        #expect(HomeV134Rules.goodMorningHeadline(now: at(10, 59), calendar: tokyo) == ["GOOD", "MORNING"])
        #expect(HomeV134Rules.goodMorningHeadline(now: at(11, 0), calendar: tokyo) == ["YESTERDAY"])
        #expect(HomeV134Rules.goodMorningHeadline(now: at(21, 0), calendar: tokyo) == ["YESTERDAY"])
    }

    @Test("判定は 前面に もどった 時にも する ・ 友だちの 振動は 閉じたら 取り消す ・ DEBUG の 代用は ない")
    func checkedOnForegroundAndCancellable() {
        guard let home = Stage13Source.text("Today/V134/HomeV134View.swift"), let gm = Stage13Source.text("Today/V134/MorningNightV134.swift") else { return }
        #expect(home.contains("onChange(of: scenePhase)") && home.contains("checkGoodMorning"))
        #expect(home.contains("HomeV134Rules.canPresentGoodMorning(sheetOpen: sheetOpen, covered: covered"))   // ほかの シート ・ 撮影画面の 上では 出さない(段階28)
        #expect(home.contains("|\\(night)|"))                                              // 開いた まま 9:00 でも もう一度 見る
        #expect(!home.contains("GoodMorningStore.markShown(now: now)"))                   // 印は 本当に 出た 時(onShown)だけ
        #expect(gm.contains("onShown()"))
        #expect(!home.contains("goodMorningFriends"))
        #expect(gm.contains("cheer?.cancel()") && !gm.contains("asyncAfter(deadline: .now() + 1.3"))
    }
}

struct Stage13FilmBarTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ h: Int, _ m: Int) -> Date { tokyo.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: h, minute: m))! }

    @Test("バーを 押した 先:1枚 以上 = 現像中 ・ 0枚 = シート")
    func barRoute() {
        #expect(HomeV134Rules.filmBarRoute(shotCount: 0) == .sheet)
        for n in 1...3 { #expect(HomeV134Rules.filmBarRoute(shotCount: n) == .develop) }
    }

    @Test("0枚の 日:きのうの 写真が 待って いれば「きのうの2枚が待ってる・撮るとひらく」(短い 形は 段階7 の 文)")
    func waitingYesterdayLine() {
        let s = HomeV134Rules.filmStatus(shots: 0, now: at(12, 0), yesterdayWaiting: 2, calendar: tokyo)
        #expect(s.sub == "昨日の2枚が待ってる・撮ると開く" && s.subShort == LTCopy.filmSubWaiting && !s.lensLocked)
        #expect(HomeV134Rules.filmStatus(shots: 0, now: at(12, 0), yesterdayWaiting: 0, calendar: tokyo).sub == LTCopy.filmSubZero)
        #expect(HomeV134Rules.filmStatus(shots: 1, now: at(12, 0), yesterdayWaiting: 2, calendar: tokyo).sub == LTCopy.filmSubShot)
        #expect(HomeV134Rules.filmStatus(shots: 0, now: at(8, 0), yesterdayWaiting: 2, calendar: tokyo).sub == LTCopy.filmSubNight)
    }

    @Test("バーの 行き先は バーの 状態と 同じ 数(shotsUsed)で 決める")
    func routeUsesTheBarCount() {
        guard let home = Stage13Source.text("Today/V134/HomeV134View.swift") else { return }
        #expect(!home.contains("filmBarRoute(shotCount: input.shotTimes.count)"))
        #expect(home.contains("filmBarRoute(shotCount: input.shotsUsed)"))
    }

    @Test("今日の フィルムの シートは 0枚の 形 だけ(1枚 以上は 現像中へ)")
    func filmSheetIsZeroOnly() {
        guard let cards = Stage13Source.text("Today/V134/HomeV134Cards.swift"),
              let a = cards.range(of: "struct TodaysFilmSheetV134"), let b = cards.range(of: "struct WaitedBadgeV171") else { return }
        let sheet = String(cards[a.lowerBound..<b.lowerBound])
        #expect(!sheet.contains("shotFrame") && !sheet.contains("shotTimes"))
        #expect(sheet.contains("emptyFrame("))     // 段階20:共通の 空の 部品(EmptySlotRulesV171)
    }

    @Test("FAQ は 0人でも 行ける 場所(プロフィールの カレンダー)を 先に 書く")
    func faqPointsToCalendar() {
        let a = HelpRulesV143.faq.first { $0.id == 1 }?.a ?? ""
        #expect(a.hasPrefix("プロフィールのカレンダー"))
    }
}

@MainActor
@Suite(.serialized)
struct Stage13NotYetTests {
    @Test("まだ ひらかない 物は knock(warning を 鳴らさない)")
    func notYetIsKnock() {
        #expect(LTHaptics.kind(for: NotYetV171.moment) == .knock)
        #expect(LTHaptics.kind(for: NotYetV171.moment) != .notifyWarning)
        #expect(NotYetV171.lift == 4)
        AppHapticsSetting.level = .strong
        Haptics.recordsPlays = true; Haptics.isMuted = false; Haptics.resetForTesting()
        NotYetV171.touch(condition: LTCopy.notYetShoot)
        #expect(Haptics.playedLog == [.knock])
        Haptics.recordsPlays = false; Haptics.resetForTesting()
    }

    @Test("まだの 物の 所で warning を 鳴らさない(自分の きのう ・ Recap ・ 現像中 ・ 予告 ・ 撮りきった シャッター)")
    func notYetSitesDoNotWarn() {
        let sites: [(String, String)] = [
            ("Today/V134/HomeV134Cards.swift", "struct YesterdayCardV134"),
            ("Today/V149/RecapEntryV152.swift", "struct RecapEntryV152"),
            ("Today/V145/DevelopingView.swift", "private func tapNotYet"),
            ("Today/TodayView.swift", "private func refuseIfFilmEmpty"),
        ]
        for (p, anchor) in sites {
            guard let t = Stage13Source.text(p), let r = t.range(of: anchor) else { continue }
            let part = String(t[r.lowerBound...].prefix(6000))   // S118P:YesterdayCardV134 が BeReal の 形で 長く なった
            #expect(!part.contains("play(.warning)") && !part.contains("cannot()"), "\(p)")
            #expect(part.contains("NotYetV171.touch"), "\(p)")
        }
        if let host = Stage13Source.text("Today/V64/HomeV64Host.swift") { #expect(!host.contains("Haptics.play(.warn); src.layerActions.toast(\"今日は、ここまで\")")) }
    }

    @Test("ひらいた 画面(友だち 0人):チェキは のこりの 高さに 入る(390pt ・ 440pt で 下の 段を 押し出さない)")
    func revealChekiFitsTheHeight() {
        // 390×844:上 170 ・ ヒント 42 ・ 下の 段(招待 つき)288 → のこり 322
        let w390 = ReleaseRevealV89View.chekiWidth(room: 844 - 170 - 22 - 42 - 288, screenWidth: 390)
        #expect((w390 - 28) * 4 / 3 + 62 <= 322 + 0.5 && w390 < 300 && w390 >= 160)
        // S106:440×956 は のこりの 高さで 決まる(300 で 止めない)
        let w440 = ReleaseRevealV89View.chekiWidth(room: 956 - 170 - 22 - 42 - 288, screenWidth: 440)
        #expect(w440 > 300 && (w440 - 28) * 4 / 3 + 62 <= 956 - 170 - 22 - 42 - 288 + 0.5)
        // 高さが あれば 幅で 決まる(はば − 48)
        #expect(ReleaseRevealV89View.chekiWidth(room: 2000, screenWidth: 320) == 272)
    }

    @Test("ひらいた 画面:友だち 0人の 文と 招待は 表に ある(言葉の きまり)")
    func revealNoFriendsCopy() {
        #expect(LTCopy.revealNoFriendsLine == "今日のうちに友達になると、この1枚が見られる")
        #expect(LTCopy.revealNoFriendsInvite.hasSuffix("招待する"))
        #expect(!LTCopy.revealNoFriendsInvite.contains("よぶ"))
    }
}
