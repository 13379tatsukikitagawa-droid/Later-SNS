import Testing
import Foundation
@testable import Later_再度

struct InboxRulesV136Tests {
    @Test func badgeCountsRequestsAndTripInvites() {
        #expect(InboxRulesV136.badge(requests: 2, tripInvites: 1) == 3)
        #expect(InboxRulesV136.badge(requests: 0, tripInvites: 0) == 0)
        #expect(InboxRulesV136.badge(requests: -1, tripInvites: 0) == 0)
    }
    @Test func permissionCardFollowsState() {
        #expect(InboxRulesV136.permissionCard(.on) == nil)
        #expect(InboxRulesV136.permissionCard(.unset)?.action == .turnOn)
        #expect(InboxRulesV136.permissionCard(.unset)?.button == "オンにする")
    }
    @Test func deniedPermissionOpensSettings() {
        let c = InboxRulesV136.permissionCard(.off)
        #expect(c?.action == .openSettings)
        #expect(c?.button == "設定をひらく")
    }
    @Test func bucketsTodayAndWeek() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        func d(_ day: Int, _ h: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h))! }
        #expect(InboxRulesV136.bucket(of: d(10, 0), now: now, calendar: cal) == .today)
        #expect(InboxRulesV136.bucket(of: d(9, 23), now: now, calendar: cal) == .week)
        #expect(InboxRulesV136.bucket(of: d(4, 9), now: now, calendar: cal) == .week)
        #expect(InboxRulesV136.bucket(of: d(3, 9), now: now, calendar: cal) == .older)      // 2026-12-12:それ以前
        #expect(InboxRulesV136.Bucket.allCases.map(\.title) == ["今日", "過去7日", "それ以前"])
    }
    @Test("経った 時間:今日 = 〇時間前 ・ 昨日 ・ 一昨日 ・ 〇日前")
    func activityAgo() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        func d(_ day: Int, _ h: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h))! }
        #expect(InboxRulesV136.ago(d(10, 9), now: now, calendar: cal) == "3時間前")
        #expect(InboxRulesV136.ago(d(9, 23), now: now, calendar: cal) == "昨日")
        #expect(InboxRulesV136.ago(d(8, 1), now: now, calendar: cal) == "一昨日")
        #expect(InboxRulesV136.ago(d(7, 12), now: now, calendar: cal) == "3日前")
    }
    @Test("名前だけ 太く:しるし → かたまり ・ 3人 まで「、」")
    func boldNames() {
        let s = LTCopy.activityFriend(name: InboxRulesV136.names(["りく", "さき"], mark: true))
        let seg = InboxRulesV136.segments(s)
        #expect(seg.filter(\.bold).map(\.text) == ["りく", "さき"])
        #expect(seg.map(\.text).joined() == "りく、さきと友だちになりました。")
        #expect(InboxRulesV136.plain(s) == "りく、さきと友だちになりました。")
        #expect(InboxRulesV136.names(["a", "b", "c", "d"]) == "a、b、c")
        #expect(LTCopy.activityRequestsLine(names: InboxRulesV136.names(["A", "B", "C"])) == "A、B、Cから友だちリクエストが届きました。")
    }
    @Test("同じ 日に 友だちに なった 人は 1行(同じ 人は 1回)")
    func groupFriendDays() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        func d(_ day: Int, _ h: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h))! }
        let p = [InboxV108View.Past(text: "", kind: "friend", otherID: "a", name: "A", date: d(9, 10)),
                 InboxV108View.Past(text: "", kind: "friend", otherID: "b", name: "B", date: d(9, 20)),
                 InboxV108View.Past(text: "", kind: "friend", otherID: "a", name: "A", date: d(9, 21)),
                 InboxV108View.Past(text: "", kind: "friend", otherID: "c", name: "C", date: d(7, 9))]
        let g = InboxRulesV136.groupFriendDays(p, calendar: cal)
        #expect(g.map { $0.map(\.otherID) } == [["a", "b"], ["c"]])
    }
    @Test func emptyCopyHasThreeLines() {
        #expect(InboxRulesV136.comingLines.count == 2)
        #expect(InboxRulesV136.emptyTitle == "まだ通知はありません")
    }
}
