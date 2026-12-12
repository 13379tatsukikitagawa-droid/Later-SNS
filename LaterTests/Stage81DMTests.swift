import Foundation
import Testing
@testable import Later_再度

/// 段階81:1対1(DM)を ひらく。lattag-server の /v1/dm ・ 相互の 友だち だけ ・ 7日で 消える ・ 送り直しは 同じ 印 ・ 読んで いない 点 ・ 通知の 行き先
@MainActor
struct Stage81DMTests {
    private func code(_ path: String) throws -> String {
        let lines = try #require(Stage03aSource.swiftFiles().first { $0.path == path }, "\(path) が ない").lines
        return lines.filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }

    // MARK: サーバーの 形

    @Test("サーバーの 1通:from me → 自分 ・ them → 相手 ・ 時刻は 小数つきの ISO ・ 次の after に 使う 字を のこす")
    func wireMapping() throws {
        let mine = DirectMessages.message(.init(id: "m1", from: "me", body: "やあ", createdAt: "2026-12-09T01:02:03.456Z"), other: "u2")
        let theirs = DirectMessages.message(.init(id: "m2", from: "them", body: "おはよ", createdAt: "2026-12-09T01:02:04.000Z"), other: "u2")
        #expect(mine.senderID == DirectMessages.selfID && theirs.senderID == "u2")
        #expect(mine.stamp == "2026-12-09T01:02:03.456Z")
        let d = try #require(DirectMessages.date("2026-12-09T01:02:03.456Z"))
        #expect(abs(d.timeIntervalSince1970 - 1_796_778_123.456) < 0.001)
        #expect(DirectMessages.date("2026-12-09T01:02:03Z") != nil)
        #expect(DirectMessages.cursor([mine, theirs]) == "2026-12-09T01:02:04.000Z")
        #expect(DirectMessages.cursor([]) == "")
        #expect(DirectMessages.path("u2") == "/v1/dm/u2" && DirectMessages.pageSize == 50)
    }

    @Test("読みなおし:同じ id は 1つ ・ 7日 すぎた 物は 画面からも 消す ・ 古い 順")
    func mergeDropsExpired() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let old = DirectMessages.Message(id: "a", senderID: "u2", text: "前", createdAt: now.addingTimeInterval(-7 * 86_400 - 60))
        let keep = DirectMessages.Message(id: "b", senderID: "me", text: "きのう", createdAt: now.addingTimeInterval(-86_400))
        let new = DirectMessages.Message(id: "c", senderID: "u2", text: "いま", createdAt: now)
        let out = DirectMessages.merge([old, keep], [keep, new], now: now)
        #expect(out.map(\.id) == ["b", "c"])
        #expect(DirectMessages.lifetime == 7 * 86_400)
    }

    @Test("送れなかった 文を そのまま 送り直す 時は 同じ 印(サーバーが 2通に しない)・ 文を 変えたら 新しい 印")
    func retryReusesClientID() {
        var n = 0
        let make = { n += 1; return "dm-\(n)" }
        let first = DirectMessageRules.clientID(for: "あした", pending: nil, make: make)
        #expect(first == "dm-1")
        #expect(DirectMessageRules.clientID(for: "あした", pending: ("あした", first), make: make) == "dm-1")
        #expect(DirectMessageRules.clientID(for: "あしたね", pending: ("あした", first), make: make) == "dm-2")
        let id = DirectMessages.newClientID()
        #expect((8...64).contains(id.count))       // サーバーの client_msg_id は 8〜64字
    }

    @Test("サーバーの 返事:404 = 友だち で ない(閉じる)・ 429 = 送りすぎ ・ ほかは もう一度")
    func errorMapping() {
        #expect(DirectMessages.load(error: LattagAPI.Failure.http(404, "not_found")) == .gone)
        #expect(DirectMessages.load(error: LattagAPI.Failure.offline) == .failed)
        #expect(DirectMessages.load(error: LattagAPI.Failure.http(500, "")) == .failed)
        #expect(DirectMessages.sent(error: LattagAPI.Failure.http(404, "not_found")) == .gone)
        #expect(DirectMessages.sent(error: LattagAPI.Failure.http(429, "rate_limited")) == .limited)
        #expect(DirectMessages.sent(error: LattagAPI.Failure.offline) == .failed)
        #expect(DirectMessages.sent(error: LattagAPI.Failure.http(400, "bad_input")) == .failed)
    }

    // MARK: 読んで いない 点

    @Test("読んで いない:最後の 発言が 読んだ 時刻より 新しい 時 だけ ・ 読んだ 印は もどらない ・ ブロックで 消す")
    func unread() throws {
        #expect(!DirectMessageUnread.isUnread(lastAt: nil, readAt: nil))
        #expect(DirectMessageUnread.isUnread(lastAt: "2026-12-09T01:00:00.000Z", readAt: nil))
        #expect(DirectMessageUnread.isUnread(lastAt: "2026-12-09T01:00:01.000Z", readAt: "2026-12-09T01:00:00.000Z"))
        #expect(!DirectMessageUnread.isUnread(lastAt: "2026-12-09T01:00:00.000Z", readAt: "2026-12-09T01:00:00.000Z"))

        let d = try #require(UserDefaults(suiteName: "s81.dm.\(UUID().uuidString)"))
        let box = DirectMessageInbox(defaults: d)
        box.apply([.init(uid: "u2", lastAt: "2026-12-09T01:00:01.000Z"), .init(uid: "u3", lastAt: "2026-12-09T01:00:00.000Z")])
        #expect(box.isUnread("u2") && box.isUnread("u3") && !box.isUnread("u4"))
        box.markRead("u2", stamp: "2026-12-09T01:00:01.000Z")
        #expect(!box.isUnread("u2"))
        box.markRead("u2", stamp: "2026-12-09T00:00:00.000Z")                 // 古い 時刻で もどさない
        #expect(box.readAt["u2"] == "2026-12-09T01:00:01.000Z")
        #expect(DirectMessageInbox(defaults: d).readAt["u2"] == "2026-12-09T01:00:01.000Z")     // 端末に のこる
        box.forget("u3")
        #expect(!box.isUnread("u3") && box.lastAt["u3"] == nil)
    }

    // MARK: 通知

    @Test("DM の 通知:押すと その 人との 1対1 ・ 同じ 人を ひらいて いる 間は 上に 出さない ・ 閉じない")
    func pushRules() {
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "dm", "fromUid": "U4"]) == .chat(uid: "U4"))
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "dm", "fromUid": ""]) == nil)
        #expect(FriendPushRouteV170.isPersonPush(["kind": "dm"]))
        // 上に 出すか
        #expect(!FriendPushRulesS81.presentsInForeground(userInfo: ["kind": "dm", "fromUid": "U4"], openWith: "U4"))
        #expect(FriendPushRulesS81.presentsInForeground(userInfo: ["kind": "dm", "fromUid": "U4"], openWith: "U5"))
        #expect(FriendPushRulesS81.presentsInForeground(userInfo: ["kind": "dm", "fromUid": "U4"], openWith: nil))
        #expect(FriendPushRulesS81.presentsInForeground(userInfo: ["kind": "request", "fromUid": "U4"], openWith: "U4"))
        // 押した 時に ひらいて いる 1対1 を 閉じるか
        #expect(!FriendPushRulesS81.closesChat(open: "U4", route: .chat(uid: "U4")))
        #expect(FriendPushRulesS81.closesChat(open: "U4", route: .chat(uid: "U5")))
        #expect(FriendPushRulesS81.closesChat(open: "U4", route: .inbox(fromUID: "U5")))
        #expect(!FriendPushRulesS81.closesChat(open: nil, route: .chat(uid: "U5")))
        #expect(FriendPushRulesS81.isAlreadyOpen(route: .chat(uid: "U4"), openWith: "U4"))
        #expect(!FriendPushRulesS81.isAlreadyOpen(route: .chat(uid: "U4"), openWith: "U5"))
        #expect(!FriendPushRulesS81.isAlreadyOpen(route: .profile(uid: "U4"), openWith: "U4"))
    }

    // MARK: ソース

    @Test("1対1 は サーバー だけ(公開DB に 書かない)・ 送り主を 送らない ・ 通知を 鳴らす 所 ・ 前に 出た 時に 点を 取りなおす")
    func sourceRules() throws {
        guard Stage03aSource.available else { return }
        let svc = try code("Today/V64/DirectMessageService.swift")
        #expect(svc.contains("static var isEnabled: Bool { SocialBackend.isAPI }"))
        #expect(!svc.contains("modifyRecords(saving: [record]"))                      // 新しい DM を CloudKit に 書かない
        #expect(svc.contains("[\"client_msg_id\": clientID, \"body\": t]"))            // 送り主(sender)は 送らない(サーバーが ログインから 決める)
        #expect(svc.contains("LattagAPI.get(\"/v1/dm\""))
        let view = try code("Today/V64/DirectMessageView.swift")
        #expect(view.contains("DirectMessages.fetch(with: friendID, after: DirectMessages.cursor(messages))"))
        #expect(view.contains("case .gone: close(gone: true)"))
        #expect(view.contains("DirectMessages.openWith = friendID"))
        let app = try code("App/Services/AppDelegate.swift")
        #expect(app.contains("FriendPushRulesS81.presentsInForeground(userInfo: userInfo, openWith: DirectMessages.openWith)"))
        let host = try code("Today/V64/HomeV64Host.swift")
        #expect(host.contains("await DirectMessageInbox.shared.refresh()"))
    }

    @Test("足した 文は 表に ある ・ わかち書き なし")
    func copyKeys() {
        for k in ["s81_dm.entry", "s81_dm.entry.a11y", "s81_dm.unread.a11y", "s81_dm.gone", "s81_dm.limited"] {
            let v = LTCopy.table[k]
            #expect(v != nil, "\(k)")
            if let v { #expect(!CopyScan.has(CopyScan.wakachi, v), "\(k): \(v)") }
            #expect(LTCopy.tableEN[k] != nil, "\(k) の 英語")
        }
    }
}
