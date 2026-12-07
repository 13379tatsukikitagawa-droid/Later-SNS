import Testing
import UIKit
import SwiftUI
@testable import Later_再度

// 段階47:鍵垢 / 公開垢(アプリ側 S4〜S6)。サーバー(stage-s46)の 通しテストが 書き出した 返事(`Fixtures/e2e/e2e_public_*.json`)を
// アプリの 型で 読む。古い サーバー(キーが 無い)でも 今の まま(鍵 ・ フォローなし ・ 友だちだけ)に なる こと。

private enum PublicFixture {
    static func data(_ name: String) throws -> Data {
        let file = "e2e_public_\(name)"
        let b = Bundle(for: Token.self)
        if let u = b.url(forResource: file, withExtension: "json") ?? b.url(forResource: file, withExtension: "json", subdirectory: "Fixtures/e2e") {
            return try Data(contentsOf: u)
        }
        return try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/e2e/\(file).json"))
    }
    static func decode<T: Decodable>(_ t: T.Type, _ name: String) throws -> T { try JSONDecoder().decode(T.self, from: data(name)) }
    static func source(_ path: String) -> String {
        (try? String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(path), encoding: .utf8)) ?? ""
    }
    private final class Token {}
}

@MainActor
struct Stage47ContractTests {
    @Test("公開垢の プロフィール:visibility ・ following ・ recent(公開の 写真)を 読める ・ place は 読まない")
    func profileRecent() throws {
        let p = try PublicFixture.decode(LattagFriends.Profile.self, "profile_recent")
        #expect(AccountVisibilityS47.from(p.visibility) == .public)
        #expect(p.following == true)
        #expect(p.recent?.locked == false)
        let shots = p.recent?.shots ?? []
        #expect(!shots.isEmpty && shots.allSatisfy { $0.url != nil })
    }

    @Test("9:00 まえ:recent は locked で 空 → 鍵の マス")
    func profileLocked() throws {
        let p = try PublicFixture.decode(LattagFriends.Profile.self, "profile_locked")
        #expect(p.recent?.locked == true && (p.recent?.shots ?? []).isEmpty)
        var person = PersonV147(id: p.uid, name: p.name, relation: .none)
        person.visibility = .from(p.visibility); person.publicRecent = p.recent
        #expect(person.publicLocked && person.publicShots.isEmpty)
    }

    @Test("鍵に もどった 人:キーが 無い = 鍵 ・ フォローなし ・ 公開の 写真なし(古い サーバーと 同じ)")
    func profileAfterPrivate() throws {
        let p = try PublicFixture.decode(LattagFriends.Profile.self, "profile_after_private")
        #expect(p.visibility == nil && p.following == nil && p.recent == nil)
        #expect(AccountVisibilityS47.from(p.visibility) == .private)
        #expect(PublicRulesS47.profileMode(isFriend: false, visibility: .from(p.visibility)) == .privateStranger)
    }

    @Test("さがす(@ID):公開垢の 印を 読める")
    func lookup() throws {
        let u = try PublicFixture.decode(LattagFriends.User.self, "lookup")
        #expect(AccountVisibilityS47.from(u.visibility) == .public && u.following != true)
    }

    @Test("フィード:followed は posted に まざらない ・ フォロー中の 投稿に なる ・ 場所は 出さない")
    func feedFollowed() throws {
        let f = try PublicFixture.decode(FeedDTO.self, "feed_followed")
        #expect((f.posted ?? []).isEmpty && !(f.followed ?? []).isEmpty)
        #expect(FeedBuilder.posts(from: f) { _ in nil }.isEmpty, "友だちの 投稿に 出さない")
        let followed = FeedBuilder.followedPosts(from: f) { _ in nil }
        #expect(followed.count == 1 && followed[0].followed && followed[0].place.isEmpty && followed[0].friendID == "sim_pub_a")
    }

    @Test("友だちに なった 公開垢は posted(友だち)に いて followed には 重ねない")
    func feedFriend() throws {
        let f = try PublicFixture.decode(FeedDTO.self, "feed_friend")
        #expect(!(f.posted ?? []).isEmpty)
        #expect(FeedBuilder.followedPosts(from: f) { _ in nil }.isEmpty)
        // サーバーが 万一 両方に 入れても 友だちを 優先
        var both = f; both.followed = f.posted
        #expect(FeedBuilder.followedPosts(from: both) { _ in nil }.isEmpty)
    }

    @Test("鍵に もどった ・ ブロック:followed が 来ない(古い サーバーの 形と 同じ)")
    func feedGone() throws {
        for n in ["feed_after_private", "feed_blocked"] {
            let f = try PublicFixture.decode(FeedDTO.self, n)
            #expect(f.followed == nil && f.followedNext == nil, "\(n)")
            #expect(FeedBuilder.followedPosts(from: f) { _ in nil }.isEmpty)
        }
    }

    @Test("フォロワー / フォロー中 の 一覧:数は 無く 人と followedAt だけ")
    func lists() throws {
        let a = try PublicFixture.decode(LattagFollowsS47.Page.self, "followers")
        let b = try PublicFixture.decode(LattagFollowsS47.Page.self, "following")
        #expect(a.all.first?.uid == "sim_pub_c" && a.all.first?.followedDate != nil)
        #expect(b.all.first?.uid == "sim_pub_a")
        let raw = String(decoding: try PublicFixture.data("followers"), as: UTF8.self)
        #expect(!raw.contains("count") && !raw.contains("total"), "数を 返さない")
    }

    @Test("切りかえ ・ フォロー ・ 撮った 返事")
    func smallReplies() throws {
        struct V: Decodable { let visibility: String }
        #expect(try PublicFixture.decode(V.self, "visibility_on").visibility == "public")
        #expect(try PublicFixture.decode(V.self, "visibility_off").visibility == "private")
        struct F: Decodable { let status: String }
        #expect(try PublicFixture.decode(F.self, "follow").status == "following")
        #expect(try PublicFixture.decode(ShotCreateReplyDTO.self, "shot_create").shot_id.count > 8)
    }
}

@MainActor
struct Stage47RulesTests {
    @Test("古い サーバー(キーなし)の 返事:鍵 ・ フォローなし ・ followed なし")
    func oldServer() throws {
        let p = try JSONDecoder().decode(LattagFriends.Profile.self, from: Data(#"{"uid":"u","handle":"h","name":"n","avatarUrl":null,"tags":[],"relation":"none"}"#.utf8))
        #expect(p.visibility == nil && p.following == nil && p.recent == nil)
        let f = try JSONDecoder().decode(FeedDTO.self, from: Data(#"{"posted":[],"pending":[]}"#.utf8))
        #expect(f.followed == nil)
        let prefs = try JSONDecoder().decode(NotifPrefs.self, from: Data(#"{"friend_request":true}"#.utf8))
        #expect(prefs.new_follower, "古い サーバーは new_follower を 返さない(初期 オン)")
    }

    @Test("撮った 1枚の 範囲:鍵垢は いつも friends ・ 公開垢は チップで 決める(初期 = 公開)")
    func audience() {
        #expect(AudienceDraftS47.audienceForQueue(visibilityRaw: nil, friendsOnly: false) == "friends")
        #expect(AudienceDraftS47.audienceForQueue(visibilityRaw: "private", friendsOnly: false) == "friends")
        #expect(AudienceDraftS47.audienceForQueue(visibilityRaw: "public", friendsOnly: false) == "public")
        #expect(AudienceDraftS47.audienceForQueue(visibilityRaw: "public", friendsOnly: true) == "friends")
        #expect(PublicRulesS47.showsFriendsOnlyChip(visibility: .public) && !PublicRulesS47.showsFriendsOnlyChip(visibility: .private))
    }

    @Test("POST /v1/shots の 本文に audience(前の 版の 列は 送らない)")
    func createBody() {
        var q = QueuedShot(clientID: "ls-1000000000000", captureMs: 0, tags: [], place: nil, song: nil)
        #expect(q.createBody["audience"] == nil)
        q.audience = "public"; #expect(q.createBody["audience"] as? String == "public")
        q.audience = "everyone"; #expect(q.createBody["audience"] == nil, "知らない 値は 送らない")
    }

    @Test("撮った 瞬間の「友だちだけ」は その 1枚に 結びつき、下書きは 空に なる")
    func stamp() {
        let d = UserDefaults(suiteName: "stage47.stamp")!
        d.removePersistentDomain(forName: "stage47.stamp")
        AudienceDraftS47.save(true, defaults: d)
        AudienceDraftS47.stamp(clientID: "ls-1", friendsOnly: AudienceDraftS47.load(defaults: d), defaults: d)
        AudienceDraftS47.clear(defaults: d)
        #expect(AudienceDraftS47.friendsOnly(clientID: "ls-1", defaults: d))
        #expect(!AudienceDraftS47.friendsOnly(clientID: "ls-2", defaults: d), "結びつけて いない 1枚は 今の 下書き(空 = 公開)")
    }

    @Test("相手の プロフィールの 形 ・ ライムは 1つ(段階57:ライムは いつも 友だち申請 / 承認 ・ フォローは 線の 2番目)")
    func profileMode() {
        #expect(PublicRulesS47.profileMode(isFriend: true, visibility: .public) == .friend)
        #expect(PublicRulesS47.profileMode(isFriend: false, visibility: .private) == .privateStranger)
        #expect(PublicRulesS47.profileMode(isFriend: false, visibility: .public) == .publicStranger)
        #expect(PublicRulesS47.showsFollow(mode: .publicStranger, relation: .none))
        #expect(PublicRulesS47.showsFollow(mode: .publicStranger, relation: .requested))
        #expect(!PublicRulesS47.showsFollow(mode: .publicStranger, relation: .incoming))
        #expect(!PublicRulesS47.showsFollow(mode: .privateStranger, relation: .none))
        #expect(!PublicRulesS47.showsFollow(mode: .friend, relation: .friend))
    }

    @Test("カバー:鍵垢の 友だち前は 読まない(決まり 6)・ 公開垢は サーバーが 返した 時 だけ")
    func cover() {
        #expect(!PublicRulesS47.readsCover(isFriend: false, visibility: .private))
        #expect(PublicRulesS47.readsCover(isFriend: false, visibility: .public))
        #expect(!PublicRulesS47.showsCover(isMe: false, isFriend: false, isPublic: true, hasCover: false))
        #expect(PublicRulesS47.showsCover(isMe: false, isFriend: false, isPublic: true, hasCover: true))
        #expect(!PublicRulesS47.showsCover(isMe: false, isFriend: false, isPublic: false, hasCover: true))
    }

    @Test("フォローの 失敗:鍵垢(409 private_account)は 申請へ")
    func followResult() {
        #expect(LattagFollowsS47.followResult(status: 409, code: "private_account") == .privateAccount)
        #expect(LattagFollowsS47.followResult(status: 404, code: "not_found") == .notFound)
        #expect(LattagFollowsS47.followResult(status: 429, code: "rate_limited") == .limited)
    }

    @Test("お知らせの 新しい フォロワー:7日 以内 ・ 新しい 順 ・ 友だちは のぞく")
    func newFollowers() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func iso(_ ago: TimeInterval) -> String { ISO8601DateFormatter().string(from: now.addingTimeInterval(-ago)) }
        let list: [LattagFollowsS47.Person] = [.init(uid: "a", followedAt: iso(3600)), .init(uid: "b", followedAt: iso(8 * 86400)),
                                                .init(uid: "c", followedAt: iso(60)), .init(uid: "f", followedAt: iso(10)), .init(uid: "x", followedAt: nil)]
        #expect(PublicRulesS47.newFollowers(list, now: now, friendIDs: ["f"]).map(\.uid) == ["c", "a"])
    }

    @Test("通知:follow は その 人の プロフィールへ ・ 通知の 設定に 新しい フォロワー")
    func push() {
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "follow", "fromUid": "u1"]) == .profile(uid: "u1"))
        #expect(FriendPushRouteV170.isPersonPush(["kind": "follow"]))
        #expect(NotifSwitchRulesV170.visibleRows(isAPI: true).contains(.newFollower))
        #expect(!NotifSwitchRulesV170.visibleRows(isAPI: false).contains(.newFollower))
    }

    @Test("確認の 文:公開 = 4行(だれでも ・ フォロー ・ 場所 ・ 戻すと 外れる)・ 鍵 = フォロワーが 外れる")
    func confirmCopy() {
        let pub = VisibilityConfirmS47.lines(to: .public).map(\.text)
        #expect(pub.count == 4)
        #expect(pub.contains(LTCopy.publicConfirmToPublicPlace) && pub.contains(LTCopy.publicConfirmToPublicBack))
        #expect(VisibilityConfirmS47.lines(to: .private).map(\.text).contains(LTCopy.publicConfirmToPrivateFollowers))
    }

    @Test("文:わかち書き なし ・ 使わない 言葉 なし ・ 数を 出さない")
    func copyRules() {
        let texts = LTCopy.table.filter { $0.key.hasPrefix("public.") }.map(\.value)
        #expect(texts.count >= 40)
        for t in texts {
            #expect(t.range(of: #"[ぁ-んァ-ヶ一-龠] [ぁ-んァ-ヶ一-龠]"#, options: .regularExpression) == nil, "わかち書き: \(t)")
            for w in ["なかま", "リクエスト", "こま"] { #expect(!t.contains(w), "\(w): \(t)") }
        }
    }

    @Test("ソース:生の 色を 足さない ・ 古い サーバーの 決まり(Optional)")
    func sources() {
        for f in ["Today/Public/PublicViewsS47.swift", "Today/Public/LattagFollowsS47.swift"] {
            let s = PublicFixture.source(f)
            #expect(!s.isEmpty)
            #expect(!s.contains("hex6:") && !s.contains("Color(hex:"), "\(f) に 生の 色")
            #expect(!s.contains("UIScreen.main"))
        }
    }

    @Test("部品が SE の 幅(320)と 大きな 字で 横に はみ出さない")
    func layoutFits() {
        func width(_ v: some View, _ size: DynamicTypeSize, w: CGFloat) -> CGFloat {
            let r = ImageRenderer(content: v.frame(width: w).fixedSize(horizontal: false, vertical: true).environment(\.dynamicTypeSize, size).preferredColorScheme(.dark))
            return r.uiImage?.size.width ?? 0
        }
        var p = PersonV147(id: "u", name: "ながいなまえのひと", relation: .none)
        p.visibility = .public
        for size in [DynamicTypeSize.large, .accessibility2] {
            #expect(width(VisibilitySheetS47(current: .private, startTarget: .public), size, w: 320) <= 320.5)
            #expect(width(HStack(spacing: 10) { FollowButtonS47(person: p, follow: { _ in .following }, unfollow: { _ in true }); Text(LTCopy.publicRequestFriend).frame(maxWidth: .infinity) }.padding(.horizontal, 20), size, w: 320) <= 320.5)
            #expect(width(NewFollowerRowS47(person: .init(uid: "c", handle: "chika_02", name: "ちか", followedAt: nil), onOpen: {}), size, w: 320) <= 320.5)
            #expect(width(FollowedSectionHeadS47(), size, w: 320) <= 320.5)
        }
    }
}
