import Testing
import Foundation
@testable import Later_再度

/// 段階 B:ひらくのは サーバーが ひらいた 1枚だけ(API モード)。端末の 時計・撮った 順では ひらかない
@MainActor
struct V153RevealTests {
    private func jst(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
    }
    private func withAPI(_ body: () -> Void) {
        UserDefaults.standard.set(true, forKey: SocialBackend.overrideKey)
        LattagOpenState.clear()
        defer { UserDefaults.standard.removeObject(forKey: SocialBackend.overrideKey); LattagOpenState.clear() }
        body()
    }

    @Test func 日の区切りは日本時間() {
        #expect(LattagOpenState.day(of: jst(2026, 12, 4, 0, 30)) == "2026-12-04")
        #expect(LattagOpenState.day(of: jst(2026, 12, 4, 23, 59)) == "2026-12-04")
    }

    @Test func API_モードでは_サーバーがひらいた分だけ_ひらく() {
        withAPI {
            let cal = Calendar.current
            let y1 = jst(2026, 12, 3, 10), y2 = jst(2026, 12, 3, 15), y3 = jst(2026, 12, 3, 20)
            let now = jst(2026, 12, 4, 12)
            let shots = [y1, y2, y3]
            #expect(OwnReveal.openedYesterdayCount(now: now, ownCaptureDates: shots + [jst(2026, 12, 4, 10), jst(2026, 12, 4, 11)], calendar: cal) == 1)   // 今日 2枚 撮っても、サーバーが ひらくまで First Take(S118M)だけ
            LattagOpenState.record(serverID: "s2", captureMs: y2.timeIntervalSince1970 * 1000, at: now)              // サーバーが 2枚目を 選んだ
            // S106:サーバーが ひらいても、今日 端末で 撮って いなければ First Take だけ(1枚 撮ったら 1枚)
            #expect(OwnReveal.openedYesterdayCount(now: now, ownCaptureDates: shots, calendar: cal) == 1)
            #expect(OwnReveal.openedYesterdayCount(now: now, ownCaptureDates: shots + [jst(2026, 12, 4, 10)], calendar: cal) == 2)
            #expect(OwnReveal.isOpen(takenAt: y2, now: now, ownCaptureDates: shots + [jst(2026, 12, 4, 10)], calendar: cal))
            #expect(OwnReveal.isOpen(takenAt: y1, now: now, ownCaptureDates: shots + [jst(2026, 12, 4, 10)], calendar: cal))    // S118M:First Take は 9:00 に ひらく
            #expect(!OwnReveal.isOpen(takenAt: y3, now: now, ownCaptureDates: shots + [jst(2026, 12, 4, 10)], calendar: cal))   // サーバーが えらんで いない 1枚は まだ
        }
    }

    @Test func ひらいた記録は_別の日には持ちこさない() {
        withAPI {
            LattagOpenState.record(serverID: "s1", captureMs: jst(2026, 12, 3, 10).timeIntervalSince1970 * 1000, at: jst(2026, 12, 4, 12))
            #expect(LattagOpenState.today(jst(2026, 12, 4, 20)).count == 1)
            #expect(LattagOpenState.today(jst(2026, 12, 5, 9, 30)).isEmpty)
        }
    }

    @Test func 待ちの操作は_種類ごとの道() {
        #expect(PendingAction(kind: .post, clientID: "a", serverID: nil).path == "post")
        #expect(PendingAction(kind: .privateShot, clientID: "a", serverID: nil).path == "private")
        #expect(PendingAction(kind: .unpost, clientID: "a", serverID: nil).path == "unpost")
    }

    @Test func ひらけるはずの枚数の_めやすは_サーバーがひらいた分を引く() {
        withAPI {
            let cal = Calendar.current
            let base = cal.startOfDay(for: Date())
            let now = base.addingTimeInterval(20 * 3600)
            let own = [base.addingTimeInterval(-86_400 + 10 * 3600), base.addingTimeInterval(-86_400 + 15 * 3600), base.addingTimeInterval(10 * 3600), base.addingTimeInterval(11 * 3600)]
            #expect(OwnReveal.localExpectedOpenCount(now: now, ownCaptureDates: own, calendar: cal) == 2)
            #expect(LattagReveal.owedHint(now: now, ownCaptureDates: own) == 2)
            LattagOpenState.record(serverID: "s1", captureMs: own[0].timeIntervalSince1970 * 1000, at: now)
            #expect(LattagReveal.owedHint(now: now, ownCaptureDates: own) == 1)            // 1枚 ひらいた → あと 1枚
            LattagOpenState.record(serverID: "s2", captureMs: own[1].timeIntervalSince1970 * 1000, at: now)
            #expect(LattagReveal.owedHint(now: now, ownCaptureDates: own) == 0)
        }
    }

    @Test func 今日の撮影が0枚なら_めやすも0() {
        let cal = Calendar.current
        let base = cal.startOfDay(for: Date())
        let own = [base.addingTimeInterval(-86_400 + 10 * 3600)]
        #expect(OwnReveal.localExpectedOpenCount(now: base.addingTimeInterval(20 * 3600), ownCaptureDates: own, calendar: cal) == 0)
    }
}
