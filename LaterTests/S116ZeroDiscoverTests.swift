import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// S116(ユーザーの 決定 2026-12-13):友だち 0人の Home = 「Lattagにいる人」(封筒は 消した)。
// サーバーは GET /v1/users/discover(lattag-server/test/discover.test.ts)。ここは アプリの 決まりと つなぎ方。

private enum S116Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

private func person(_ uid: String, handle: String = "", names: [String] = [], count: Int = 0) -> FriendSuggestionS73 {
    .init(uid: uid, handle: handle, name: uid, mutualCount: count, mutualNames: names)
}

struct S116DiscoverRulesTests {
    @Test("返事を 読む:users と next ・ 空の uid と 同じ 人は 落とす ・ 形が ちがえば nil")
    func decode() {
        let json = #"{"users":[{"uid":"a","handle":"a_1","name":"A","avatarUrl":null},{"uid":"","handle":"x","name":"X"},{"uid":"a","handle":"a_1","name":"A"},{"uid":"b","handle":"b_1","name":"B"}],"next":"abc"}"#
        let r = DiscoverRulesS116.decode(Data(json.utf8))
        #expect(r?.people.map(\.uid) == ["a", "b"] && r?.next == "abc")
        #expect(DiscoverRulesS116.decode(Data(#"{"users":[],"next":null}"#.utf8))?.next == nil)
        #expect(DiscoverRulesS116.decode(Data(#"{"nope":1}"#.utf8)) == nil)
    }

    @Test("次の ページを 足す(もう いる 人は 足さない)・ 表示しない ・ 知り合いかもに いる 人は 2回 出さない")
    func appendAndVisible() {
        let one = [person("a"), person("b")]
        #expect(DiscoverRulesS116.append(one, [person("b"), person("c")]).map(\.uid) == ["a", "b", "c"])
        #expect(DiscoverRulesS116.visible([person("a"), person("b"), person("c")], hidden: ["a"], suggested: ["c"]).map(\.uid) == ["b"])
    }

    @Test("取りなおす 間:はじめて ・ 頼まれた 時は すぐ ・ ふだんは 5分")
    func refresh() {
        let now = Date()
        #expect(DiscoverRulesS116.shouldRefresh(last: nil, now: now, force: false))
        #expect(DiscoverRulesS116.shouldRefresh(last: now, now: now, force: true))
        #expect(!DiscoverRulesS116.shouldRefresh(last: now.addingTimeInterval(-60), now: now, force: false))
        #expect(DiscoverRulesS116.shouldRefresh(last: now.addingTimeInterval(-301), now: now, force: false))
    }
}

struct S116ZeroRulesTests {
    typealias R = ZeroFriendsRulesS116

    @Test("知り合いかも:3人 まで ・ 4人目から Friendsでもっと見る ・ 下の 1行は「〇〇と友だち」→ @ID")
    func suggest() {
        let five = (0..<5).map { person("p\($0)") }
        #expect(R.suggestRows(five).count == 3 && R.suggestHasMore(five) && !R.suggestHasMore(Array(five.prefix(3))))
        #expect(R.suggestSub(person("a", handle: "aa", names: ["ゆうな"])) == "ゆうなと友だち")
        #expect(R.suggestSub(person("a", handle: "aa")) == "@aa")
        #expect(R.suggestSub(person("a")) == nil)
        #expect(R.handleLine(person("a", handle: "mio.photo")) == "@mio.photo" && R.handleLine(person("a")) == nil)
    }

    @Test("カードの 中身:人が いれば 行 ・ 読みこみ中は 仮の 行 ・ 読めない ・ だれも いない")
    func body() {
        #expect(R.body(phase: .loading, visible: 3) == .people)
        #expect(R.body(phase: .idle, visible: 0) == .loading && R.body(phase: .loading, visible: 0) == .loading)
        #expect(R.body(phase: .failed, visible: 0) == .failed)
        #expect(R.body(phase: .loaded, visible: 0) == .empty)
    }

    @Test("形:左右 16 ・ 角丸 26 ・ 行は 44pt 以上 ・ 区切りは 顔の 右から ・ 視差効果を 減らす では 動かさない")
    func layout() {
        #expect(R.margin == 16 && R.corner == 26 && R.rowHeight >= LTSpacing.minTap)
        #expect(R.separatorInset == R.rowInset + R.avatar + 12)
        #expect(R.appear(reduceMotion: true) == nil && R.appear(reduceMotion: false) != nil)
    }

    @Test("言葉:人数を 出さない ・ 英語が ある")
    func copy() {
        for s in [LTCopy.s116ZeroSub, LTCopy.s116ZeroEveryone, LTCopy.s116ZeroEmpty, LTCopy.s116ZeroEmptySub, LTCopy.s116ZeroFootnote, LTCopy.s116ZeroInviteSub, LTCopy.s116ZeroHide] {
            // 「ほか3人」「12人」の ような 数を 出さない(「まだ、ほかにだれもいません」は 数では ない ・ 9:00 は 時刻)
            #expect(!s.contains("人数") && s.range(of: #"[0-9０-９]+\s*人"#, options: .regularExpression) == nil, "\(s)")
        }
        #expect(LTCopy.s116ZeroTitle == "Find your people")
        #expect(LTCopy.s116ZeroEveryone == "Lattagにいる人")
    }
}

struct S116ZeroSourceTests {
    @Test("つなぎ方:Home → ZeroFriendsHomeS116(さがす ・ QR ・ 招待 ・ お知らせ ・ 知り合いかも ・ Lattagにいる人の［＋ 追加］)")
    func wiring() {
        guard let home = S116Source.text("Today/V134/HomeV134View.swift"),
              let zero = S116Source.text("Today/V172/ZeroFriendsHomeS116.swift"),
              let store = S116Source.text("CloudKit/LattagFriends.swift"),
              let feed = S116Source.text("CloudKit/FriendFeedStore.swift") else { return }
        #expect(home.contains("onSearch: { actions.searchByID() }, onScanQR: { actions.scanQR() }"))
        #expect(home.contains("onInvite: { actions.openInviteCard() }, onInbox: { actions.openRequests() }, onOpenFriends: { actions.openFriends() }"))
        #expect(home.contains("await DiscoverStoreS116.shared.request(p, myName: $0, myUsername: $1)"))
        // 上の 余白 ・ 上の ふちは 友だちの いる Home と 同じ(上の バーの 下から)
        #expect(home.contains(".contentMargins(.top, top + debugPull, for: .scrollContent)") && home.contains(".modifier(TopBarEdgeV55(enabled: modern))"))
        // 無限に 読みこまない(「もっと見る」を 押した 時 だけ)
        #expect(zero.contains("await people.loadMore()") && !zero.contains(".onAppear { Task { await people.loadMore"))
        #expect(store.contains("\"/v1/users/discover\"") && store.contains("query: [\"cursor\": cursor]"))
        // 表示しない = 知り合いかもの × と 同じ 記録(相手には 知らせない)
        #expect(store.contains("func hide(_ s: FriendSuggestionS73)"))
        // ログアウト ・ 退会で 空に
        #expect(feed.contains("DiscoverStoreS116.shared.reset()"))
    }
}
