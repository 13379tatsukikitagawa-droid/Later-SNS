import Testing
import Foundation
@testable import Later_再度

/// フェーズ 3:Friend を lattag-server に つなぐ(ID は サーバーの uid・名前では さがせない・プロフィールを 読んで 入れる)
@MainActor
struct V153FriendsTests {
    @Test func ID_らしい_入力だけ_さがす_名前は_さがさない() {
        #expect(LattagFriends.isIDLike("sim_user"))
        #expect(LattagFriends.isIDLike("@mio.2"))
        #expect(!LattagFriends.isIDLike("みお"))
        #expect(!LattagFriends.isIDLike("Mio みお"))
        #expect(!LattagFriends.isIDLike("   "))
        #expect(LattagFriends.nameSearchNote.contains("@ID"))
    }

    @Test func uid_から_決まった_UUID() {
        #expect(LattagFriends.uuid(for: "u_abc") == LattagFriends.uuid(for: "u_abc"))
        #expect(LattagFriends.uuid(for: "u_abc") != LattagFriends.uuid(for: "u_abd"))
    }

    @Test func 関係の_ことばを_画面の_関係に() {
        #expect(ProfileLoaderV153.relation("friend") == .friend)
        #expect(ProfileLoaderV153.relation("me") == .me)
        #expect(ProfileLoaderV153.relation("requested") == .requested)
        #expect(ProfileLoaderV153.relation("incoming") == .incoming)
        #expect(ProfileLoaderV153.relation("none") == .none)
        #expect(ProfileLoaderV153.relation("???") == .none)
    }

    @Test func SINCE_は_月の_1日() {
        let d = ProfileLoaderV153.sinceDate("2026-12")
        #expect(d != nil)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        #expect(d.map { cal.component(.day, from: $0) } == 1)
        #expect(ProfileLoaderV153.sinceDate(nil) == nil)
        #expect(ProfileLoaderV153.sinceDate("x") == nil)
    }

    @Test func サーバーの_Friend_一覧と_申請を_読める_形() throws {
        let json = #"""
        {"requests":[{"id":"r1","createdAt":"2026-12-02T05:00:00.000Z","user":{"uid":"u1","handle":"mio4","name":"mio4","avatarUrl":null,"tags":[{"t":"朝"}]},"mutual":[{"uid":"u2","name":"れな","avatarUrl":null}]}]}
        """#
        struct R: Decodable { let requests: [LattagFriends.Req] }
        let r = try JSONDecoder().decode(R.self, from: Data(json.utf8))
        #expect(r.requests.first?.user.handle == "mio4")
        #expect(r.requests.first?.user.tagNames == ["朝"])
        #expect(r.requests.first?.mutual?.first?.name == "れな")
        #expect(ISO8601DateFormatter.lattag.date(from: r.requests[0].createdAt) != nil)
    }

    @Test func 控えは_書いて_読める() {
        RosterCache.clear()
        let d = RosterCache.Disk(friends: [.init(uid: "u1", handle: "a_b", name: "あ", avatarUrl: nil)], requests: [])
        RosterCache.save(d)
        #expect(RosterCache.load() == d)
        RosterCache.clear()
        #expect(RosterCache.load() == nil)
    }

    @Test func テストの_中は_CloudKit_の_まま() {
        #expect(!LattagFriends.on)         // 単体テストでは API モードに ならない(今までの テストを かえない)
    }
}
