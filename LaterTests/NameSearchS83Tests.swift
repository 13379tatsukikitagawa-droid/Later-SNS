import Testing
import Foundation
@testable import Later_再度

// 段階83:Friends の 検索欄で 名前 か @ID で さがす(質問28 = B ・ v94:名前で 見つかるのは「名前で 見つかる」が オンの 人 だけ)。
// サーバーは GET /v1/users/search(lattag-server/test/name-search.test.ts)。ここは アプリの 決まりと つなぎ方。

private enum S83Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

struct NameSearchS83RulesTests {
    @Test("さがす 形:@ を 取る ・ 全角 ・ 大文字 ・ カタカナ ・ 空白を そろえる(サーバーの nameKey と 同じ)")
    func key() {
        #expect(PeopleSearchRules.key("ＴＡＴＳＵＫＩ") == "tatsuki")
        #expect(PeopleSearchRules.key("タツキ") == "たつき")
        #expect(PeopleSearchRules.key("ﾀﾂｷ") == "たつき")
        #expect(PeopleSearchRules.key(" 北川 たつき ") == "北川たつき")
        #expect(PeopleSearchRules.key("@Yui_0412") == "yui_0412")
    }

    @Test("英数字は 2字 から ・ 日本語は 1字 から(打つ 間に ひとりでに さがすのも 同じ)")
    func length() {
        #expect(!PeopleSearchRules.longEnough(""))
        #expect(!PeopleSearchRules.longEnough("  "))
        #expect(!PeopleSearchRules.longEnough("t"))
        #expect(!PeopleSearchRules.longEnough("@t"))
        #expect(PeopleSearchRules.longEnough("ta"))
        #expect(PeopleSearchRules.longEnough("た"))
        #expect(PeopleSearchRules.longEnough("北"))
        #expect(FriendSearchV170.autoSearches("ゆ"))
        #expect(!FriendSearchV170.autoSearches("y"))
    }

    @Test("サーバーの match → 行の 種類")
    func kinds() {
        #expect(PeopleSearchRules.kind(match: "exact") == .exact)
        #expect(PeopleSearchRules.kind(match: "handle") == .idPrefix)
        #expect(PeopleSearchRules.kind(match: "name") == .name)
        #expect(PeopleSearchRules.kind(match: nil) == .name)
        #expect(PeopleSearchRules.debounce == .milliseconds(300))
    }

    @Test("自分の @ID は 通信せず「これはあなたのIDです」・ 英数字 1字は 短すぎる(notID)")
    func mineAndShort() async {
        if case .mine = await UserDirectoryService.peopleOutcome("@Me_User", myHandle: "me_user") {} else { Issue.record("自分の ID が mine に ならない") }
        if case .notID = await UserDirectoryService.peopleOutcome("m", myHandle: "me_user") {} else { Issue.record("1字の 英字が notID に ならない") }
    }

    @Test("欄の 字 ・ 注意 ・ 見つからない ・ 短すぎる ・ 設定の 行(日本語)")
    func copy() {
        #expect(FriendSearchV170.placeholder == "名前か@IDでさがす")
        #expect(FriendSearchV170.searchNote == "名前で出ない人も、@IDをぜんぶ入れると出ます")
        #expect(FriendSearchV170.notFoundText == "見つかりませんでした。招待リンクを送りましょう")
        #expect(FriendSearchV170.notIDTitle == "英数字は2字からさがせます")
        #expect(FriendSearchV170.announcement(.notFound, hits: []) == "見つかりませんでした。招待リンクを送りましょう")
        #expect(LTCopy.searchFindByName == "名前で見つかる")
        #expect(LTCopy.tableEN["friend.search.placeholder"] == "Search by name or @ID")
    }

    #if DEBUG
    @Test("DEBUG の 見本:名前(ひらがな ・ カタカナ)と @ID の 前方一致 ・ 見つからない")
    func debugSample() {
        let s = FriendNoticeDebugV165.nameSamples
        func names(_ q: String) -> [String] { if case .hits(let h) = FriendSearchV170.debugOutcome(q, sample: s, myHandle: "") { return h.map(\.profile.username) }; return [] }
        #expect(names("たつ") == ["tatsuki_k", "tatsuya.m", "tatsumi_22"])
        #expect(names("タツヤ") == ["tatsuya.m"])
        #expect(names("tatsu").count == 4)
        if case .notFound = FriendSearchV170.debugOutcome("zzz", sample: s, myHandle: "") {} else { Issue.record("見つからない に ならない") }
    }
    #endif

    @Test("「名前で 見つかる」の 控えは 初期 オン(CloudKit の UserDirectory と 同じ キー)")
    func localDefault() {
        let d = UserDefaults.standard, old = d.object(forKey: NameSearchSettingV83.key)
        defer { if let old { d.set(old, forKey: NameSearchSettingV83.key) } else { d.removeObject(forKey: NameSearchSettingV83.key) } }
        d.removeObject(forKey: NameSearchSettingV83.key)
        #expect(NameSearchSettingV83.local)
        NameSearchSettingV83.local = false
        #expect(!NameSearchSettingV83.local)
        #expect(NameSearchSettingV83.key == "privacy.discoverableByName")
    }
}

struct NameSearchS83SourceTests {
    @Test("Friends の 検索欄:名前 か @ID(peopleOutcome)・ 0.3秒 止まったら ・ 見出しで 分けない ・ 前の @ID だけの 字は 消えた")
    func friendsField() {
        guard let v = S83Source.text("Today/V64/FriendsV68View.swift") else { return }
        #expect(v.contains("UserDirectoryService.peopleOutcome("))
        #expect(!v.contains("UserDirectoryService.searchOutcome("))
        #expect(v.contains(".onChange(of: query) { _, v in queryChanged(v) }"))
        #expect(v.contains("guard FriendSearchV170.autoSearches(v) else { return }"))
        #expect(!v.contains("IDをぜんぶ入れた人だけ出ます"))
        #expect(!v.contains("@IDでさがしてください"))
        #expect(!v.contains("s57FriendsPrefix"))
        #expect(v.contains(".disabled(busy ||"))                           // 送っている 間は 押せない(前と 同じ)
    }

    @Test("API:GET /v1/users/search ・ 名前で 見つかる は GET / PUT /v1/me/discoverable。リンク ・ QR は 今までどおり @ID ぴったり")
    func api() {
        guard let f = S83Source.text("CloudKit/LattagFriends.swift"), let d = S83Source.text("CloudKit/UserDirectoryService.swift") else { return }
        #expect(f.contains("\"/v1/users/search\""))
        #expect(f.contains("\"/v1/me/discoverable\""))
        #expect(f.contains("\"/v1/users/by-handle/\\(h)\""))
        #expect(!f.contains("nameSearchNote"))
        #expect(d.contains("static func searchOutcome("))                 // FriendLinkSheetV108(リンク)は @ID だけ
    }

    @Test("設定:API の 時 だけ「名前で 見つかる」の 行(行 全体で 切りかえ ・ 失敗したら もどす)")
    func settingsRow() {
        guard let s = S83Source.text("Today/V134/SettingsV143.swift") else { return }
        #expect(s.contains("findByNameRow"))
        #expect(s.contains(".accessibilityIdentifier(\"settings.findByName\")"))
        #expect(s.contains("LattagFriends.setDiscoverable(on)"))
        #expect(s.contains("findByName = before; NameSearchSettingV83.local = before"))
    }

    @Test("サーバー:/users/search は /users/:uid より 先 ・ migration 0014 は discoverable(初期 1)と name_key")
    func server() {
        guard let app = S83Source.text("lattag-server/src/app.ts"), let m = S83Source.text("lattag-server/migrations/0014_name_search.sql") else { return }
        let a = app.range(of: "app.route(\"/v1\", searchRoutes)"), b = app.range(of: "app.route(\"/v1\", socialRoutes)")
        #expect(a != nil && b != nil && a!.lowerBound < b!.lowerBound)
        #expect(m.contains("ADD COLUMN discoverable INTEGER NOT NULL DEFAULT 1"))
        #expect(m.contains("ADD COLUMN name_key TEXT"))
    }
}
