import Testing
import Foundation
@testable import Later_再度

/// 段階87:チャットの 一覧 ・ Memories(カレンダー)・ 右上の ガラスの カプセル
@MainActor
struct Stage87ChatMemoriesTests {
    private let friends: [RosterCache.Person] = [
        .init(uid: "b", handle: "bb", name: "べに", avatarUrl: nil),
        .init(uid: "a", handle: "aa", name: "あや", avatarUrl: "https://x/a.jpg"),
        .init(uid: "c", handle: "cc", name: "かい", avatarUrl: nil),
    ]

    @Test("話した 人が 上(新しい 順)・ まだの 人は 名前の 順 ・ 友だちで ない 会話は 出さない")
    func rowsOrder() {
        let chats: [DirectMessageInbox.Conversation] = [
            .init(uid: "c", lastAt: "2026-12-10T01:00:00Z", name: "かい", preview: "おはよ", from: "them"),
            .init(uid: "x", lastAt: "2026-12-10T09:00:00Z", name: "だれか", preview: "?", from: "them"),
            .init(uid: "b", lastAt: "2026-12-10T05:00:00Z", name: "べに", preview: "", from: "me", image: true),
        ]
        let rows = ChatListRulesS87.rows(friends: friends, chats: chats)
        #expect(rows.map(\.id) == ["b", "c", "a"])
        #expect(ChatListRulesS87.subline(rows[0]) == LTCopy.s82ChatPhoto)
        #expect(ChatListRulesS87.subline(rows[1]) == "おはよ")
        #expect(ChatListRulesS87.subline(rows[2]) == LTCopy.s87ChatTap)
        #expect(rows[2].avatarUrl == "https://x/a.jpg")
        #expect(rows.filter { !$0.isFriend }.isEmpty)
    }

    @Test("友だち一覧が まだ 読めない(nil)時は 会話を そのまま 出す ・ 0人 = 空")
    func rowsWithoutRoster() {
        let chats: [DirectMessageInbox.Conversation] = [.init(uid: "x", lastAt: "2026-12-10T09:00:00Z", name: "だれか", preview: "やあ", from: "them")]
        let rows = ChatListRulesS87.rows(friends: nil, chats: chats)
        #expect(rows.map(\.id) == ["x"] && rows[0].isFriend == false)
        #expect(ChatListRulesS87.rows(friends: [], chats: []).isEmpty)
    }

    @Test("段階96:行を 押すと いつも チャット(友だち一覧が まだ でも ・ プロフィールへ 飛ばない)・ 自分 ・ 空の ID は 何も しない ・ チャットが 切れて いれば 知らせ")
    func rowTapOpensChat() throws {
        let chats: [DirectMessageInbox.Conversation] = [.init(uid: "x", lastAt: "2026-12-10T09:00:00Z", name: "だれか", preview: "やあ", from: "them")]
        let noRoster = ChatListRulesS87.rows(friends: nil, chats: chats)[0]
        #expect(noRoster.isFriend == false)
        #expect(ChatListRulesS87.tap(noRoster, dmEnabled: true, selfID: "me") == .chat)
        #expect(ChatListRulesS87.tap(ChatListRulesS87.rows(friends: friends, chats: [])[0], dmEnabled: true, selfID: "me") == .chat)
        #expect(ChatListRulesS87.tap(noRoster, dmEnabled: false, selfID: "me") == .off)
        #expect(ChatListRulesS87.tap(.init(id: "me", name: "me"), dmEnabled: true, selfID: "me") == .none)
        #expect(ChatListRulesS87.tap(.init(id: "", name: "?"), dmEnabled: true, selfID: "me") == .none)
        // 行の 大きな ボタンは open(チャット)・ 顔 だけ openProfile。open の 中から プロフィールへ 行かない
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let src = try String(contentsOf: root.appendingPathComponent("Today/V64/ChatListS87View.swift"), encoding: .utf8)
        #expect(src.components(separatedBy: "Button { openProfile(r) }").count - 1 == 1)
        #expect(src.components(separatedBy: "Button { open(r) }").count - 1 == 1)
        let openBody = src.components(separatedBy: "private func open(_ r: ChatListRulesS87.Row) {").last?.components(separatedBy: "private func openProfile").first ?? ""
        #expect(!openBody.contains("openProfile("))
    }

    @Test("Memories の 月:新しい 順 ・ 記録が なければ 今月 だけ ・ S104:さかのぼりの 上限は なし(写真は ずっと のこる)")
    func months() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        let one = MemoriesRulesS87.months(first: nil, now: now, cal: cal)
        #expect(one.count == 1 && cal.component(.month, from: one[0]) == 12)
        let three = MemoriesRulesS87.months(first: cal.date(from: DateComponents(year: 2026, month: 10, day: 30)), now: now, cal: cal)
        #expect(three.map { cal.component(.month, from: $0) } == [12, 11, 10])
        let old = MemoriesRulesS87.months(first: cal.date(from: DateComponents(year: 2020, month: 1, day: 1)), now: now, cal: cal)
        #expect(old.count == 84 && cal.component(.year, from: old.last!) == 2020 && cal.component(.month, from: old.last!) == 1)
    }

    @Test("Memories の マス:きょうは 写真なし ・ 先の 日は future ・ 写真の ない 日は empty")
    func dayInfoRules() {
        let now = Date()
        let days = ProfileDayIndexS65(photos: [])
        #expect(MemoriesRulesS87.dayInfo(now, days: days, now: now).kind == .today)
        #expect(MemoriesRulesS87.dayInfo(now.addingTimeInterval(86_400 * 2), days: days, now: now).kind == .future)
        let old = Calendar.current.date(byAdding: .day, value: -400, to: now)!
        #expect(MemoriesRulesS87.dayInfo(old, days: days, now: now).kind == .empty)
    }

    @Test("ガラスの カプセル:押せる 所は 44 以上 ・ 幅は 数 × 1つぶん")
    func capsuleSize() {
        #expect(LTGlassCapsuleRules.size >= LTSpacing.minTap)
        #expect(LTGlassCapsuleRules.width(count: 3) == 3 * LTGlassCapsuleRules.size + LTGlassCapsuleRules.inset * 2)
        #expect(LTGlassCapsuleRules.width(count: 1, size: 30) == LTSpacing.minTap + LTGlassCapsuleRules.inset * 2)
    }

    @Test("入口:お知らせ = ひらく メニュー［さがす | チャット | メモリーズ］+ ×(段階90) ・ プロフィール = カレンダー ・ Friends = 吹き出し ・ Memories は 1つの 画面")
    func entries() throws {
        let inbox = try #require(Stage57Source.code("Today/V64/InboxV108View.swift"))
        #expect(inbox.contains("LTGlassExpandMenu(items:") && inbox.contains("ChatListS87View(") && inbox.contains("MemoriesS87Host()"))
        let profile = try #require(Stage57Source.code("Today/V134/ProfileV143.swift"))
        #expect(profile.contains("capsuleIcon(\"calendar\", LTCopy.s87MemoriesOpen") && profile.contains("MemoriesS87Host()"))
        #expect(!profile.contains("private var calendar: some View") && !profile.contains("private var sevenDays"))   // 前の Memories シートの 中身は のこさない
        let friendsView = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"))
        #expect(friendsView.contains("ChatListS87View(") && friendsView.contains("\"bubble.left\", label: LTCopy.s87ChatTitle"))
        let glass = try #require(Stage57Source.code("DesignSystem/LTButtons.swift"))
        #expect(glass.contains(".ltGlass(in: Capsule(), interactive: true)"))
    }
}
