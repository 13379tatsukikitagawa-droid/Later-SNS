import Testing
import Foundation
@testable import Later_再度

// 2026-12-09(BeReal の 友だちの 画面を 取りいれた):
// ・プロフィールの 右上は［友だち］+ 歯車の 1つの カプセル(来た 申請が あれば 赤い 点)。「カバー」の チップは なくし、カバーは［編集］の 中
// ・Friends:丸い × + まんなかに ロゴ ・ 検索欄 ・ 招待の カード(顔 + 1行 + @ID ・ QR ・ 送る)・
//   おすすめ(来た 申請 → 知り合いかも ・ 白い カプセル + × ・ はじめ 5人 →［もっと見る］)・ 友だち
// ・人の 数は 出さない(共通の 友だちも「いる」だけ)・ ライムは 使わない ・ 友だちに「追加」と 言わない

@MainActor
struct Stage74FriendsBeRealTests {

    @Test("おすすめは はじめ 5人 ・［もっと見る］で ぜんぶ")
    func recommendedFirstFive() {
        #expect(FriendsV68Rules.recommendedFirst == 5)
        #expect(FriendsV68Rules.recommendedCount(total: 3, expanded: false) == 3)
        #expect(FriendsV68Rules.recommendedCount(total: 9, expanded: false) == 5)
        #expect(FriendsV68Rules.recommendedCount(total: 9, expanded: true) == 9)
        #expect(!FriendsV68Rules.showsMore(total: 5, expanded: false))
        #expect(FriendsV68Rules.showsMore(total: 6, expanded: false))
        #expect(!FriendsV68Rules.showsMore(total: 6, expanded: true))
    }

    @Test("知り合いかもに 友だち ・ 申請が 来て いる 人を 重ねない ・ 3行目は 数を 出さない")
    func suggestionsFilterAndNote() {
        let a = FriendSuggestionS73(uid: "a", handle: "aa", name: "あ", mutualCount: 4)
        let b = FriendSuggestionS73(uid: "b", handle: "bb", name: "い", mutualCount: 0)
        let c = FriendSuggestionS73(uid: "c", handle: "cc", name: "う", mutualCount: 1)
        #expect(FriendsV68Rules.suggestions([a, b, c], friends: ["b"], requesters: ["c"]).map(\.uid) == ["a"])
        #expect(FriendsV68Rules.suggestNote(a) == LTCopy.s74FriendsMutual)
        #expect(FriendsV68Rules.suggestNote(b) == nil)
        for t in [LTCopy.s74FriendsMutual, LTCopy.s74FriendsRecommended, LTCopy.s74FriendsInvite, LTCopy.s74FriendsMore, LTCopy.s74ProfileFriendsDot] {
            #expect(t.range(of: #"[0-9]"#, options: .regularExpression) == nil, "数: \(t)")
            #expect(!t.contains("追加"), "友だちに「追加」は 使わない: \(t)")
            #expect(t.range(of: #"[ぁ-んァ-ヶ一-龠] [ぁ-んァ-ヶ一-龠]"#, options: .regularExpression) == nil, "わかち書き: \(t)")
        }
        #expect(LTCopy.s74FriendsInvite == "Lattagに友だちを招待")
        #expect(LTCopy.s74FriendsMore == "もっと見る")
    }

    @Test("一覧:呼ぶ 側の 友だち + サーバーの 友だち(同じ 人は 1人 ・ 自分 ・ ブロックは 出さない ・ サーバーの 人は「撮った」と 言わない)")
    func mergedList() {
        func hf(_ id: String, me: Bool = false, shot: Bool = true) -> HomeFriend {
            HomeFriend(id: id, name: id, avatarData: nil, seed: UUID(), hasShot: shot, city: nil, mosaicTiny: nil, mosaicKey: id, tag: nil, knockOff: false, isMe: me, groupIDs: [])
        }
        let roster = [RosterCache.Person(uid: "x", handle: "xx", name: "X"), RosterCache.Person(uid: "y", handle: "yy", name: ""), RosterCache.Person(uid: "z", handle: "zz", name: "Z")]
        let out = FriendsV68Rules.merged(base: [hf("me", me: true), hf("x"), hf("w")], roster: roster, blocked: ["z"])
        #expect(out.map(\.id) == ["x", "w", "y"])
        #expect(out.first { $0.id == "x" }?.hasShot == true)                    // 呼ぶ 側の 値を のこす
        #expect(out.first { $0.id == "y" }?.hasShot == false)
        #expect(out.first { $0.id == "y" }?.name == LTCopy.wordFriend)
    }

    @Test("Friends の 画面:ロゴ ・ ×・ 招待の カード ・ おすすめ ・ 白い カプセル(ライムを 使わない)")
    func friendsScreenSource() throws {
        let s = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        #expect(s.contains("Image(\"LattagWordmark\")") && s.contains("LTCloseButton { onClose() }.accessibilityIdentifier(\"friends.back\")"))
        #expect(s.contains("private var inviteCard: some View") && s.contains("accessibilityIdentifier(\"friends.qr\")") && s.contains("accessibilityIdentifier(\"friends.myID\")"))
        #expect(s.contains("sectionLabel(LTCopy.s74FriendsRecommended"))
        #expect(s.contains("kind: sent ? .outline : .white") && s.contains("pill: true"))
        #expect(!s.contains("LTColor.lime"))
        #expect(!s.contains("limeSuggestID") && !s.contains("DisplayTitle(text: \"Friends\""))
        let row = try #require(Stage57Source.code("Today/V165/FriendRequestRowV170.swift"), "ソースが 読めない")
        #expect(row.contains("PersonRowActionLabel(title: LTCopy.actionApprove, kind: .white, systemImage: \"checkmark\""))
        #expect(row.contains("PersonRowDismissButton(label: LTCopy.friendRequestDeclineA11y(name: name)"))
    }

    @Test("プロフィールの 右上:［友だち］+ 歯車 ・ 赤い 点 ・「カバー」の チップは ない(カバーは 編集の 中)")
    func profileTopActions() throws {
        let p = try #require(Stage57Source.code("Today/V134/ProfileV143.swift"), "ソースが 読めない")
        #expect(p.contains("capsuleIcon(\"person.badge.plus\", LTCopy.wordFriend, dot: friendsDot)"))
        #expect(p.contains("accessibilityIdentifier(\"profile.friends\")") && p.contains("LTColor.badge"))
        #expect(!p.contains("CoverChipV161") && p.contains("private var coverRow: some View"))
        let cover = try #require(Stage57Source.code("Today/V161/ProfileCoverV161.swift"), "ソースが 読めない")
        #expect(!cover.contains("struct CoverChipV161"))
        let host = try #require(Stage57Source.code("Today/V64/ProfileV82View.swift"), "ソースが 読めない")
        #expect(host.contains("FriendsV68View(") && host.contains("onOpenFriends: { openFriends() }") && host.contains("FriendRequests.incomingResult()"))
    }
}
