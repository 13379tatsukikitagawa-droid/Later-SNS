import Testing
import UIKit
@testable import Later_再度

// 段階80:Trip を つくる「だれと行く?」に サーバーの 友だちが 出る ・ えらんだ 人に 招待が 届く

private enum Stage80Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
}

@MainActor
struct Stage80TripFriendsListTests {
    static func person(_ uid: String, _ name: String, avatar: Bool = false) -> RosterCache.Person {
        .init(uid: uid, handle: uid + "_h", name: name, avatarUrl: avatar ? "https://x.test/\(uid).jpg" : nil)
    }
    static func base(_ id: String, _ name: String) -> GroupCreateFriend { GroupCreateFriend(id: id, name: name, avatarData: nil, seed: UUID()) }

    @Test("原因:サーバーの 友だちだけ いる 人(呼ぶ 側の 一覧は 空)でも 一覧に 出る")
    func serverFriendsShowWhenBaseEmpty() {
        let list = TripNewFriendsS80.list(base: [], roster: [Self.person("u1", "れな"), Self.person("u2", "あや")], baseInvitable: false)
        #expect(list.map(\.id) == ["u1", "u2"])
        #expect(list.filter { !$0.viaServer }.isEmpty)
        #expect(list.map(\.name) == ["れな", "あや"])
        #expect(!TripNewFriendsS80.showsEmpty(count: list.count, loading: false))
    }

    @Test("同じ 人は 1人 ・ ブロックした 人は 出さない ・ 名前が 空なら「友だち」")
    func dedupeAndBlocked() {
        let roster = [Self.person("u1", "れな"), Self.person("u1", "れな"), Self.person("u2", ""), Self.person("u3", "そら")]
        let list = TripNewFriendsS80.list(base: [Self.base("u1", "れな"), Self.base("ck1", "かい")], roster: roster, baseInvitable: true, blocked: ["u3"])
        #expect(list.map(\.id) == ["u1", "u2", "ck1"])
        #expect(list[1].name == LTCopy.wordFriend)
        #expect(list[0].viaServer && list[1].viaServer && !list[2].viaServer)
    }

    @Test("招待カードが 届かない(サーバーモード)時は 呼ぶ 側の 一覧を 出さない(えらんでも だまって 落ちる ため)")
    func baseOnlyWhenInvitable() {
        let base = [Self.base("ck1", "かい")]
        #expect(TripNewFriendsS80.list(base: base, roster: [], baseInvitable: false).isEmpty)
        #expect(TripNewFriendsS80.list(base: base, roster: nil, baseInvitable: true).map(\.id) == ["ck1"])
    }

    @Test("アイコンは 読みおわった 画像を わたす")
    func avatars() {
        let img = UIImage(systemName: "star")!
        let list = TripNewFriendsS80.list(base: [], roster: [Self.person("u1", "れな", avatar: true), Self.person("u2", "あや")], baseInvitable: false,
                                          avatar: { $0.avatarUrl == nil ? nil : img })
        #expect(list[0].avatar === img)
        #expect(list[1].avatar == nil)
    }

    @Test("読みこみ中は 丸 ・ 本当に 0人の 時 だけ「友だちがいなくても」")
    func loadingAndEmpty() {
        #expect(TripNewFriendsS80.showsLoading(count: 0, loading: true))
        #expect(!TripNewFriendsS80.showsEmpty(count: 0, loading: true))
        #expect(TripNewFriendsS80.showsEmpty(count: 0, loading: false))
        #expect(!TripNewFriendsS80.showsLoading(count: 2, loading: true))
        #expect(!TripNewFriendsS80.showsEmpty(count: 2, loading: true))
    }

    @Test("一覧から 消えた 人の えらびは 外す")
    func pruned() {
        let list = [Self.base("a", "A"), Self.base("b", "B")]
        #expect(TripNewFriendsS80.pruned(["a", "z"], to: list) == ["a"])
    }
}

@MainActor
struct Stage80TripFriendInviteTests {
    @Test("えらんだ 人を 届け方で わける(サーバー = Worker ・ CloudKit = 招待カード ・ 一覧の 順)")
    func split() {
        let friends = [GroupCreateFriend(id: "u1", name: "れな", avatarData: nil, seed: UUID(), viaServer: true),
                       GroupCreateFriend(id: "ck1", name: "かい", avatarData: nil, seed: UUID()),
                       GroupCreateFriend(id: "u2", name: "あや", avatarData: nil, seed: UUID(), viaServer: true)]
        let s = TripFriendInviteRulesS80.split(invited: ["u2", "ck1", "u1", "gone"], friends: friends)
        #expect(s.server == ["u1", "u2"])
        #expect(s.cloud == ["ck1"])
    }

    @Test("送る uid は 空 ・ 重複を 外して 30人 まで")
    func payload() {
        #expect(TripFriendInviteRulesS80.payload(["a", "", "b", "a"]) == ["a", "b"])
        #expect(TripFriendInviteRulesS80.payload((0..<40).map { "u\($0)" }).count == 30)
    }

    @Test("返事が ない 時 だけ 送れなかった(サーバーが 外した 人は 失敗に しない)")
    func failed() {
        #expect(TripFriendInviteRulesS80.failed(requested: ["a"], sent: nil))
        #expect(!TripFriendInviteRulesS80.failed(requested: ["a", "b"], sent: ["a"]))
        #expect(!TripFriendInviteRulesS80.failed(requested: [], sent: nil))
    }

    @Test("サーバーの 招待 → お知らせの カード(共有リンクで 入る ・ id で サーバーの 行を 消せる)")
    func inboxCard() {
        let i = TripInviteAPI.InboxItem(id: "abc", tripId: "t", fromUid: "u1", fromName: "れな", groupName: "大阪", memberCount: 2,
                                        shareURL: "https://www.icloud.com/share/0x#Trip", createdAt: "2026-12-09T00:00:00Z")
        let c = TripFriendInviteRulesS80.card(i, status: .pending)
        #expect(c.id == "srv-abc" && c.groupName == "大阪" && c.fromName == "れな" && c.memberCount == 2)
        #expect(c.shareURL?.absoluteString == "https://www.icloud.com/share/0x#Trip")
        #expect(TripFriendInviteRulesS80.serverID(cardID: c.id) == "abc")
        #expect(TripFriendInviteRulesS80.serverID(cardID: "invite_x_y") == nil)
        #expect(InboxV108View.row(card: c).kind == .trip)
    }

    @Test("Trip に 招待された 通知 → お知らせ")
    func pushRoute() {
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "trip_invite", "fromUid": "U1"]) == .inbox(fromUID: "U1"))
        #expect(FriendPushRouteV170.isPersonPush(["kind": "trip_invite"]))
    }

    @Test("つなぎ:画面は サーバーの 友だちを 出し、発券で えらんだ 人へ Worker の 招待を 送る ・ 送れない 時は 知らせる")
    func wiring() {
        let view = Stage80Source.text("Today/V134/TripNewV143.swift")
        #expect(view.contains("TripNewFriendsS80.list(") && view.contains("feed.roster?.friends") && view.contains("feed.refreshRoster()"))
        #expect(view.contains("TripCreator.create(draft: draft, cover: nil, friends: pickable"))
        #expect(view.contains("LTCopy.tripNewInvitesFailed"))
        let creator = Stage80Source.text("Today/V64/TripNewV83View.swift")
        #expect(creator.contains("TripInviteAPI.sendToFriends(tripID: SocialClient.tripID(group)"))
        // KEY の 登録(passphrase)の あとに 送る(サーバーは KEY の ない Trip を 404 に する)
        let key = creator.range(of: "GroupInviteService.passphrase(for: group"), send = creator.range(of: "TripInviteAPI.sendToFriends(")
        #expect(key != nil && send != nil && key!.lowerBound < send!.lowerBound)
        let hub = Stage80Source.text("Today/FriendsHub.swift")
        #expect(hub.contains("TripInviteAPI.friendInbox()"))
    }

    @Test("文は 文字列表から(日本語 ・ 英語)")
    func copy() {
        #expect(!LTCopy.tripNewInvitesFailed.isEmpty)
        #expect(LTCopy.pushTripInvite(name: "れな").contains("れな"))
    }
}
