import Testing
import Foundation
@testable import Later_再度

// おすすめの 友だち(知り合いかも ・ 2026-12-09 の 決定):Friends の 画面と Home。
// ・サーバーの 返事を 読む(形が ちがう 人 ・ 同じ 人は 落とす ・ 読めない 時は nil = 前の 分)
// ・0人なら どこにも 出さない ・ ×で 消した 人 ・ 友だちに なった 人は 出さない ・ Home は 送った 人を 除いた 3人まで
// ・人の 数(共通の 友だちの 数)は 字に しない

@MainActor
struct Stage73SuggestTests {
    private func json(_ s: String) -> Data { Data(s.utf8) }
    private func p(_ uid: String, _ name: String = "x", n: Int = 1) -> FriendSuggestionS73 { .init(uid: uid, handle: "\(uid)_h", name: name, mutualCount: n) }

    @Test("返事を 読む:名前 ・ @ID ・ アイコン ・ 数。無い 項目は 空 / 0 ・ 同じ 人と 空の uid は 落とす")
    func decode() throws {
        let d = json(#"{"suggestions":[{"uid":"a","handle":"riko_1","name":"りこ","avatarUrl":"https://api.test/m/x","mutualCount":3,"extra":1},{"uid":"b","handle":"saki","name":"さき"},{"uid":"a","handle":"dup","name":"dup","mutualCount":9},{"uid":"","handle":"z","name":"z"}]}"#)
        let s = try #require(FriendSuggestRulesS73.decode(d))
        #expect(s.map(\.uid) == ["a", "b"])
        #expect(s[0] == FriendSuggestionS73(uid: "a", handle: "riko_1", name: "りこ", avatarUrl: "https://api.test/m/x", mutualCount: 3))
        #expect(s[1].avatarUrl == nil && s[1].mutualCount == 0)
    }

    @Test("読めない 返事は nil(前の 分を のこす)・ 空の 一覧は 空(何も 出さない)")
    func decodeBadAndEmpty() {
        #expect(FriendSuggestRulesS73.decode(json("{}")) == nil)
        #expect(FriendSuggestRulesS73.decode(json("not json")) == nil)
        #expect(FriendSuggestRulesS73.decode(json(#"{"suggestions":[{"handle":"no_uid"}]}"#)) == nil)
        #expect(FriendSuggestRulesS73.decode(json(#"{"suggestions":[]}"#)) == [])
    }

    @Test("出す 人:×で 消した 人 ・ もう 友だちの 人を 除く(順は サーバーの まま)")
    func visible() {
        let items = [p("a"), p("b"), p("c"), p("d")]
        #expect(FriendSuggestRulesS73.visible(items, dismissed: ["b"], friends: ["d"]).map(\.uid) == ["a", "c"])
        #expect(FriendSuggestRulesS73.visible([], dismissed: [], friends: []).isEmpty)
    }

    @Test("Home:申請を 送った 人を 除いて 3人まで ・ 0人なら 空(カードを 出さない)")
    func home() {
        let items = [p("a"), p("b"), p("c"), p("d"), p("e")]
        #expect(FriendSuggestRulesS73.home(items, sent: ["b"]).map(\.uid) == ["a", "c", "d"])
        #expect(FriendSuggestRulesS73.home([p("a")], sent: ["a"]).isEmpty)
        #expect(FriendSuggestRulesS73.home([], sent: []).isEmpty)
        #expect(FriendSuggestRulesS73.homeMax == 3)
    }

    @Test("Home の 1行:名前は 2人まで + ほか(数は 出さない)・ だれも いなければ nil")
    func homeLine() {
        #expect(FriendSuggestRulesS73.homeLine(names: []) == nil)
        #expect(FriendSuggestRulesS73.homeLine(names: ["りこ"]) == "りこ")
        #expect(FriendSuggestRulesS73.homeLine(names: ["りこ", "さき"]) == "りこ、さき")
        #expect(FriendSuggestRulesS73.homeLine(names: ["りこ", "さき", "はると", "みお"]) == "りこ、さきほか")
        #expect(FriendSuggestRulesS73.homeLine(names: ["", "さき"]) == "友だち、さき")
    }

    @Test("行の 下の 1行は @ID だけ(理由は 見出しに 1回)。共通の 友だちの 数は 字に しない")
    func subHidesCount() {
        let s = FriendSuggestionS73(uid: "a", handle: "riko_1", name: "りこ", mutualCount: 7)
        #expect(FriendSuggestRulesS73.sub(s) == "@riko_1")
        #expect(FriendSuggestRulesS73.sub(FriendSuggestionS73(uid: "b", handle: "", name: "b")) == "")
        #expect(LTCopy.s73SuggestHeader == "知り合いかも・共通の友だちがいる人")
        for k in LTCopy.table.keys where k.hasPrefix("s73_suggest.") {
            let v = LTCopy.table[k] ?? ""
            #expect(!CopyScan.has(#"\{[a-zA-Z]+\}人"#, v) && !CopyScan.has(#"[0-9]"#, v) && !CopyScan.has(CopyScan.wakachi, v), "\(k): \(v)")
        }
    }

    @Test("取りなおす:はじめて ・ 頼まれた ・ 10分 たった 時 だけ")
    func refreshInterval() {
        let now = Date()
        #expect(FriendSuggestRulesS73.shouldRefresh(last: nil, now: now, force: false))
        #expect(!FriendSuggestRulesS73.shouldRefresh(last: now.addingTimeInterval(-60), now: now, force: false))
        #expect(FriendSuggestRulesS73.shouldRefresh(last: now.addingTimeInterval(-60), now: now, force: true))
        #expect(FriendSuggestRulesS73.shouldRefresh(last: now.addingTimeInterval(-601), now: now, force: false))
    }

    @Test("申請の 結果 → 行:すぐ 友だち = 消す ・ 申請中 = 申請中 ・ 送れない = 知らせる")
    func afterSend() {
        #expect(FriendSuggestRulesS73.after(.friends) == .remove)
        #expect(FriendSuggestRulesS73.after(.requested) == .requested)
        #expect(FriendSuggestRulesS73.after(nil) == .failed)
    }

    @Test("サーバーに つながない 時(単体テスト ・ CloudKit の モード)は 0人 → Home にも Friends にも 何も 出さない")
    func emptyStoreShowsNothing() async {
        let store = FriendSuggestStoreS73()
        await store.refresh(force: true)
        #expect(store.items.isEmpty && store.homeItems.isEmpty)
    }

    @Test("見本の 種(DEBUG):-debugSuggestions N で N人(0 = 出さない ・ 上限 5)")
    func debugSeed() {
        #expect(FriendSuggestRulesS73.debugSeed(0).isEmpty)
        #expect(FriendSuggestRulesS73.debugSeed(3).map(\.name) == ["りこ", "さき", "はると"])
        #expect(FriendSuggestRulesS73.debugSeed(99).count == 5)
    }

    @Test("画面の 置き場:Friends の 段 ・ Home の カード(友だち あり ・ 0人の 両方)は ストアの 人が いる 時 だけ")
    func placements() {
        guard let friends = Stage57Source.code("Today/V64/FriendsV68View.swift"),
              let home = Stage57Source.code("Today/V134/HomeV134View.swift") else { return }
        #expect(friends.contains("if !recommended.isEmpty { recommendBlock"))          // 2026-12-09:申請と 知り合いかもは「おすすめ」1つの 段
        // S116:0人の Home は ZeroFriendsHomeS116 の 知り合いかも(行に［＋ 追加］)・ 友だちの いる Home は 下の カード
        #expect(home.components(separatedBy: "suggestCard.padding").count - 1 == 1, "友だちの いる Home の 1か所")
        #expect(home.contains("ZeroFriendsHomeS116(inboxCount: input.inboxCount") && home.contains("await suggest.request(p, myName: $0, myUsername: $1)"))
        #expect(home.contains("if !people.isEmpty"))
    }
}
