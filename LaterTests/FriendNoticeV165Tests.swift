import Testing
import Foundation
@testable import Later_再度

/// v165:友だちに なった ことが 見える・@ID 検索の ボタン・自動 ID
struct FriendNoticeV165Tests {
    private func fresh() -> UserDefaults {
        let n = "friendnotice-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); return d
    }

    @Test func はじめての_取得は_知らせず_控えるだけ() {
        let d = fresh()
        #expect(FriendAnnounceStoreV165.update(friends: [("a", "あかり"), ("b", "ぼたん")], defaults: d).isEmpty)
        #expect(FriendAnnounceStoreV165.takePendingMessage(defaults: d) == nil)
        #expect(FriendAnnounceStoreV165.seen(d) == ["a", "b"])
    }

    @Test func あたらしい_友だちは_1回だけ_知らせる() {
        let d = fresh()
        _ = FriendAnnounceStoreV165.update(friends: [("a", "あかり")], defaults: d)
        #expect(FriendAnnounceStoreV165.update(friends: [("a", "あかり"), ("n", "んn")], defaults: d) == ["んn"])
        #expect(FriendAnnounceStoreV165.takePendingMessage(defaults: d) == "んnと友だちになりました")
        #expect(FriendAnnounceStoreV165.takePendingMessage(defaults: d) == nil)                       // 2回めは 出ない
        #expect(FriendAnnounceStoreV165.update(friends: [("a", "あかり"), ("n", "んn")], defaults: d).isEmpty)   // 同じ 一覧を もう一度 取っても 出ない
    }

    @Test func 自分で_承認した_直後は_知らせない() {
        let d = fresh()
        _ = FriendAnnounceStoreV165.update(friends: [("a", "あかり")], defaults: d)
        #expect(FriendAnnounceStoreV165.update(friends: [("a", "あかり"), ("n", "んn")], announce: false, defaults: d).isEmpty)
        #expect(FriendAnnounceStoreV165.takePendingMessage(defaults: d) == nil)
        #expect(FriendAnnounceStoreV165.update(friends: [("a", "あかり"), ("n", "んn")], defaults: d).isEmpty)  // あとから 来ても 出ない
    }

    @Test func 何人か_いっしょ_と_ログアウトで_消える() {
        let d = fresh()
        _ = FriendAnnounceStoreV165.update(friends: [], defaults: d)
        _ = FriendAnnounceStoreV165.update(friends: [("a", "あかり"), ("b", "ぼたん"), ("c", "ちあき")], defaults: d)
        #expect(FriendAnnounceStoreV165.takePendingMessage(defaults: d) == "あかり、ぼたんほかと友だちになりました")   // F-B-01:数は 出さない
        FriendAnnounceStoreV165.clear(defaults: d)
        #expect(FriendAnnounceStoreV165.seen(d) == nil)
    }

    @Test func 検索の_ボタンは_4つ() {
        typealias S = SearchRelationV165
        #expect(S.kind(relation: "friend", sent: false, accepted: false, knownFriend: false) == .friend)
        #expect(S.kind(relation: "none", sent: false, accepted: false, knownFriend: true) == .friend)
        #expect(S.kind(relation: "requested", sent: false, accepted: false, knownFriend: false) == .requested)
        #expect(S.kind(relation: "none", sent: true, accepted: false, knownFriend: false) == .requested)
        #expect(S.kind(relation: "incoming", sent: false, accepted: false, knownFriend: false) == .incoming)
        #expect(S.kind(relation: "incoming", sent: false, accepted: true, knownFriend: false) == .friend)   // 承認した あと
        #expect(S.kind(relation: "none", sent: false, accepted: false, knownFriend: false) == .add)
        #expect(S.label(.friend) == "友だち" && S.label(.requested) == "リクエスト済み" && S.label(.incoming) == "追加")
        #expect(S.notFound == "このIDの人はいません。招待リンクを送りましょう")      // 3b:文字列表から ・ つめて 書く
    }

    @Test func 自動で_ついた_ID_の_判定() {
        #expect(AutoHandleV165.isAuto("later_jw8g5kia"))
        #expect(AutoHandleV165.isAuto("later_6sd6dr7v"))
        #expect(!AutoHandleV165.isAuto("tatsuki_1204"))
        #expect(!AutoHandleV165.isAuto("later_taro"))                 // 自分で 決めた ID は 対象外
        #expect(!AutoHandleV165.isAuto("later_jw8g5kia1"))
        #expect(HandleRules.validate("later_jw8g5kia") == nil)        // 自動 ID も 今の ルールで 使える(あとで 変えられる)
    }
}

/// v165b:申請の 文言・NEW・リンクの 種類
struct FriendRequestWordingV165bTests {
    @Test func 申請の_ボタンは_申請する() {
        #expect(SearchRelationV165.label(.add) == "追加")         // 2026-12-12:BeReal と 同じ「追加」
        #expect(SearchRelationV165.label(.requested) == "リクエスト済み" && SearchRelationV165.label(.incoming) == "追加" && SearchRelationV165.label(.friend) == "友だち")
    }
    @Test func 新しい_友だちには_NEW_一覧を_ひらくと_消える() {
        let n = "newfriends-\(UUID().uuidString)"; let d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n)
        _ = FriendAnnounceStoreV165.update(friends: [("a", "あかり")], defaults: d)                   // はじめて = NEW なし
        #expect(FriendAnnounceStoreV165.newUIDs(d).isEmpty)
        _ = FriendAnnounceStoreV165.update(friends: [("a", "あかり"), ("b", "ぼたん")], announce: false, defaults: d)   // 自分で 承認した 人も NEW
        #expect(FriendAnnounceStoreV165.newUIDs(d) == ["b"])
        FriendAnnounceStoreV165.clearNew(d)
        #expect(FriendAnnounceStoreV165.newUIDs(d).isEmpty)
    }
    @Test func リンクの_種類() {
        #expect(LattagInvite.Kind(rawValue: "story") == .story && LattagInvite.Kind(rawValue: "direct") == .direct)
        #expect(LattagInvite.Kind(rawValue: "x") == nil)
        LattagInvite.clearCache()
        #expect(LattagInvite.cachedStoryLink == nil)
    }
}
