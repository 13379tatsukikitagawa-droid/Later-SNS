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
        #expect(FriendAnnounceStoreV165.takePendingMessage(defaults: d) == "あかり、ぼたん ほか1人と友だちになりました")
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
        #expect(S.label(.friend) == "友だち" && S.label(.requested) == "申請中" && S.label(.incoming) == "承認する")
        #expect(S.notFound == "この ID の人は いません。招待リンクを 送りましょう")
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
