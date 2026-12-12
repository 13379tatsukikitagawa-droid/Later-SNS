import Foundation
import Testing
@testable import Later_再度

// 段階35:友だちの 申請 → 承認 → 一覧 → 外す の 通しテスト(アプリ側)。
// `lattag-server/test/e2e-friends.test.ts` が ローカルの 本物の Worker から 取った 返事(`LaterTests/Fixtures/e2e/e2e_friends_*.json`)を、
// アプリが 実際に 使う 型と 変換(LattagFriends.User / Req / Profile ・ LattagFriends.sendResult ・ FriendRequests.outcome / request(from:) ・
// LattagInvite.acceptResult ・ RosterCache.disk)で 読み、見える 状態(申請中 / 友だち / 何も なし)が 正しく なるかを 見る。
// サーバーと アプリの 形が ずれたら ここが 落ちる(サーバーを 変えたら `npm test` で JSON を 書き出しなおす)。

private enum FriendsFixture {
    static let a = "sim_fr_a", b = "sim_fr_b", c = "sim_fr_c"
    /// 書き出しで ならした ID(B → A の 申請)
    static let requestBA = "00000000-0000-4000-8000-000000000001"

    static func data(_ name: String) throws -> Data {
        let file = "e2e_friends_\(name)"
        let bundle = Bundle(for: BundleToken.self)
        if let u = bundle.url(forResource: file, withExtension: "json") ?? bundle.url(forResource: file, withExtension: "json", subdirectory: "Fixtures/e2e") {
            return try Data(contentsOf: u)
        }
        return try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/e2e/\(file).json"))
    }
    static func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T { try JSONDecoder().decode(T.self, from: data(name)) }
    static func raw(_ name: String) throws -> [String: Any] { try #require(try JSONSerialization.jsonObject(with: data(name)) as? [String: Any]) }
    private final class BundleToken {}
}

private struct StatusReply: Decodable { let status: String }
private struct RequestsReply: Decodable { let requests: [LattagFriends.Req] }
private struct FriendsReply: Decodable { let friends: [LattagFriends.User]; let next: String? }

@MainActor
struct StageE2EFriendsContractTests {
    private func user(_ name: String) throws -> LattagFriends.User { try FriendsFixture.decode(LattagFriends.User.self, name) }
    /// @ID で さがした 結果の 見せ方(サーバーの relation だけで 決まる 時)
    private func searchKind(_ u: LattagFriends.User) -> SearchRelationV165.Kind {
        SearchRelationV165.kind(relation: u.relation, sent: false, accepted: false, knownFriend: false)
    }
    /// 申請の 返事 → 画面の 関係(プロフィール ・ リンクの シート)
    private func afterSend(_ name: String) throws -> (FriendRequests.SendOutcome, RelationV147, FriendLinkSheetV108.Phase) {
        let s = try FriendsFixture.decode(StatusReply.self, name).status
        let o = try #require(FriendRequests.outcome(LattagFriends.sendResult(status: s)))
        return (o, FriendProfileActionsV147.relation(after: o), FriendLinkSheetV108.phase(approved: false, outcome: o))
    }

    @Test("1. 友だち前に @ID で さがす:何も なし ・ タグ ・ カバー ・ ピンは 来ない(決まり6)")
    func lookupStranger() throws {
        let u = try user("lookup_none")
        #expect(u.uid == FriendsFixture.a && u.handle == "fr_aoi" && u.name == "あおい")
        #expect(u.relation == "none")
        #expect(u.tagNames.isEmpty)
        #expect(searchKind(u) == .add)
        #expect(SearchRelationV165.label(searchKind(u)) == LTCopy.actionRequest)
        #expect(ProfileLoaderV153.relation(u.relation ?? "") == RelationV147.none)
        let keys = Set(try FriendsFixture.raw("lookup_none").keys)
        #expect(keys == ["uid", "handle", "name", "avatarUrl", "tags", "relation"], "写真 ・ カバーの 項目が ない")

        let p = try FriendsFixture.decode(LattagFriends.Profile.self, "profile_none")
        #expect(p.relation == "none")
        #expect(p.coverUrl == nil && p.pins == nil && p.stats == nil)
        #expect((p.tags ?? []).isEmpty)
    }

    @Test("2. 申請を 送る:申請中(プロフィール ・ リンクの シート とも)")
    func sendRequested() throws {
        let (o, rel, phase) = try afterSend("send_requested")
        #expect(o == .requested)
        #expect(rel == .requested)
        #expect(phase == .sent)
    }

    @Test("2. 受けた 申請の 一覧:B の 行 ・ アプリの 申請 ・ 控えに 入る ・ 友だち前なので タグは 空")
    func incomingRequests() throws {
        let list = try FriendsFixture.decode(RequestsReply.self, "requests_in").requests
        #expect(list.count == 1)
        let row = try #require(list.first)
        #expect(row.id == FriendsFixture.requestBA)
        #expect(row.user.uid == FriendsFixture.b && row.user.tagNames.isEmpty)
        let req = FriendRequests.request(from: row)
        #expect(req.id == FriendsFixture.requestBA)
        #expect(req.fromUserID == FriendsFixture.b && req.fromName == "ベン" && req.fromUsername == "fr_ben")
        #expect(req.createdAt == ISO8601DateFormatter.lattag.date(from: row.createdAt), "日時が 読めて いる(今の 時刻で 埋めて いない)")
        #expect(ISO8601DateFormatter.lattag.date(from: row.createdAt) != nil)
        let disk = RosterCache.disk(friends: [], requests: list, previous: nil)
        #expect(disk.friends.isEmpty)
        #expect(disk.requests.map(\.person.uid) == [FriendsFixture.b])
        #expect(disk.requests.first?.id == FriendsFixture.requestBA)
    }

    @Test("2. 出した 申請の 一覧と 見える 関係:B から A は 申請中 ・ A から B は 来ている")
    func outgoingAndRelations() throws {
        let out = try FriendsFixture.decode(RequestsReply.self, "requests_out").requests
        #expect(out.map(\.user.uid) == [FriendsFixture.a])
        let requested = try user("lookup_requested")
        #expect(searchKind(requested) == .requested)
        #expect(ProfileLoaderV153.relation(requested.relation ?? "") == .requested)
        #expect(!LattagFriends.cancelSettled(relation: requested.relation ?? ""), "申請中の 間は 取り消せた 事に しない")
        let incoming = try user("lookup_incoming")
        #expect(incoming.uid == FriendsFixture.b)
        #expect(searchKind(incoming) == .incoming)
        #expect(SearchRelationV165.label(searchKind(incoming)) == LTCopy.actionApprove)
        #expect(ProfileLoaderV153.relation(incoming.relation ?? "") == .incoming)
    }

    @Test("3. 承認 → 友だち:一覧に 出る ・ 数は 来ない ・ タグが 見える")
    func acceptedFriends() throws {
        #expect(try FriendsFixture.decode(StatusReply.self, "accept").status == "friends")
        let reply = try FriendsFixture.decode(FriendsReply.self, "list_b")
        #expect(reply.friends.map(\.uid) == [FriendsFixture.a])
        #expect(reply.next == nil)
        #expect(reply.friends.first?.tagNames == ["散歩"])
        #expect(Set(try FriendsFixture.raw("list_b").keys) == ["friends", "next"], "人数(total / count)は 来ない")
        let disk = RosterCache.disk(friends: reply.friends, requests: [], previous: nil)
        #expect(disk.friends.map(\.uid) == [FriendsFixture.a])
        #expect(disk.requests.isEmpty)
        let hit = try user("lookup_friend")
        #expect(searchKind(hit) == .friend)
        #expect(ProfileLoaderV153.relation(hit.relation ?? "") == .friend)
        #expect(hit.tagNames == ["散歩"])
    }

    @Test("4. 断られた あと:C から 見ると 何も なし(申請中 では ない ・ 今の 決まり)")
    func afterDecline() throws {
        let u = try user("lookup_after_decline")
        #expect(u.relation == "none")
        #expect(searchKind(u) == .add)
        #expect(u.tagNames.isEmpty)
        #expect(LattagFriends.cancelSettled(relation: u.relation ?? ""), "前の 申請を 取り消そうと した 時は 取り消せた 扱い")
    }

    @Test("5. 取り消し:返事は ok ・ 関係が none なら 取り消せた 扱い")
    func cancel() throws {
        let raw = try FriendsFixture.raw("cancel")
        #expect(raw["ok"] as? Bool == true)
        #expect(LattagFriends.cancelPath(toUID: FriendsFixture.b) == "/v1/friend-requests/to/\(FriendsFixture.b)")
    }

    @Test("6. おたがいに 申請:すぐ 友だち(「申請中」と 出さない)")
    func mutualSend() throws {
        let (o, rel, phase) = try afterSend("send_mutual")
        #expect(o == .friends)
        #expect(rel == .friend)
        #expect(phase == .connected)
    }

    @Test("7. 外した あと:B の 一覧に A は いない")
    func afterUnfriend() throws {
        let reply = try FriendsFixture.decode(FriendsReply.self, "list_after_unfriend")
        #expect(reply.friends.map(\.uid) == [FriendsFixture.c])
        #expect(!reply.friends.contains { $0.uid == FriendsFixture.a })
        let disk = RosterCache.disk(friends: reply.friends, requests: nil, previous: .init(friends: [], requests: []))
        #expect(disk.friends.map(\.uid) == [FriendsFixture.c])
    }

    @Test("8. リンク:story も direct(段階79)も 申請中(すぐ 友だちに しない)・ 承認の あとで 友だち")
    func inviteLinks() throws {
        #expect(LattagInvite.acceptResult(status: try FriendsFixture.decode(StatusReply.self, "invite_story_requested").status) == .requested)
        #expect(LattagInvite.acceptResult(status: try FriendsFixture.decode(StatusReply.self, "invite_direct_requested").status) == .requested)
        #expect(LattagInvite.acceptResult(status: "mutual") == .failed, "知らない 値で 友だちと 言わない")
        let reply = try FriendsFixture.decode(FriendsReply.self, "list_a")
        #expect(reply.friends.map(\.uid) == [FriendsFixture.c])
    }

    @Test("どの 返事にも 友だちの 数が ない(決まり3)")
    func noCounts() throws {
        for name in ["list_a", "list_b", "list_after_unfriend", "requests_in", "requests_out", "lookup_friend", "accept", "send_mutual"] {
            let s = String(decoding: try FriendsFixture.data(name), as: UTF8.self)
            #expect(!s.contains("\"total\"") && !s.contains("\"count\"") && !s.contains("friendCount"), "\(name)")
        }
    }
}
