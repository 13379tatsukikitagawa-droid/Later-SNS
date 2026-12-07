import Foundation
import Testing
@testable import Later_再度

/// 段階51(監査 1-B):DM の 入口を 閉じる ・ 送れて から 下書きを 消す ・ DM の「…」に 通報 / ブロック ・ 友だちの 数を 出さない ・ Friends の 上を VStack に
@MainActor
struct Stage51DMGateTests {
    private func code(_ path: String) throws -> String {
        let files = Stage03aSource.swiftFiles()
        let lines = try #require(files.first { $0.path == path }, "\(path) が ない").lines
        return lines.filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }

    // MARK: 下書き

    @Test("送れなかった 時は 下書きを のこす(だまって 消さない)")
    func failedSendKeepsDraft() {
        #expect(DirectMessages.draftAfterSend(current: "きのうの写真みた?", sent: "きのうの写真みた?", delivered: false) == "きのうの写真みた?")
        #expect(DirectMessages.draftAfterSend(current: "  あした  ", sent: "あした", delivered: false) == "  あした  ")
    }

    @Test("送れたら 下書きを 消す ・ 送って いる 間に 書き足した 分は 消さない")
    func deliveredClearsOnlyTheSentText() {
        #expect(DirectMessages.draftAfterSend(current: "あした", sent: "あした", delivered: true) == "")
        #expect(DirectMessages.draftAfterSend(current: "あした ", sent: "あした", delivered: true) == "")
        #expect(DirectMessages.draftAfterSend(current: "あしたね", sent: "あした", delivered: true) == "あしたね")
    }

    // MARK: 入口

    @Test("DM は 閉じて いる ・ 閉じて いる 間は 吹き出しを 出さず、友だちを 押すと プロフィール(段階57)")
    func dmEntryRules() {
        #expect(DirectMessages.isEnabled == false)
        #expect(FriendsV68Rules.showsChatButton() == false)
        #expect(FriendsV68Rules.friendTap() == .profile)
        #expect(FriendsV68Rules.friendTap(dmEnabled: true) == .chat)
        #expect(FriendsV68Rules.showsChatButton(dmEnabled: true))
    }

    @Test("DirectMessageView を ひらく 所は すべて DirectMessages.isEnabled を 見る(Debug の 見本 だけ 別)")
    func everyDMSheetIsGated() {
        guard Stage03aSource.available else { return }
        var opens: [String] = []
        for f in Stage03aSource.swiftFiles() where f.path != "Today/V64/DirectMessageView.swift" {
            for line in f.lines where !Stage03aSource.isCommentLine(line) {
                let c = Stage03aSource.codePart(line)
                guard c.contains("DirectMessageView(") else { continue }
                opens.append(f.path)
                #expect(c.contains("DirectMessages.isEnabled"), "\(f.path): ゲート なしで DM を ひらく")
            }
        }
        #expect(Set(opens) == ["Today/V64/FriendsV68View.swift", "Today/V64/HomeV64Host.swift"], "\(opens)")
    }

    @Test("DM へ 行く ボタン(行の 吹き出し ・ 検索の 友だち ・ お知らせ ・ 返信)は DM が 閉じて いる 間 出さない")
    func entryButtonsAreGated() throws {
        guard Stage03aSource.available else { return }
        let friends = try code("Today/V64/FriendsV68View.swift")
        #expect(friends.contains("if FriendsV68Rules.showsChatButton() {"))
        #expect(friends.contains("if isFriend { openFriend("))
        #expect(!friends.contains("if isFriend { chat ="))
        #expect(friends.contains("case .profile: openProfile(f)"))          // 段階57:カードの チャット ボタンは なくした(行を 押すと プロフィール)
        let inbox = try code("Today/V64/InboxV108View.swift")
        #expect(inbox.contains("if p.kind == \"friend\", !p.otherID.isEmpty, DirectMessages.isEnabled {"))
        let host = try code("Today/V64/HomeV64Host.swift")
        #expect(host.contains("onOpenChat: { id, name in guard DirectMessages.isEnabled else { return }; chatWith = (id, name) }"))
        #expect(!host.contains("onOpenChat: { id, name in chatWith = (id, name) }"))
        #expect(try code("Today/V134/HomeV134Cards.swift").contains("!post.followed, DirectMessages.isEnabled {"))
        #expect(try code("Today/V134/StoryV134.swift").contains("if !current.friendID.isEmpty, DirectMessages.isEnabled {"))
    }

    @Test("DM の 送る:先に 下書きを 消さない ・ 失敗は 知らせ + もう一度 ・「…」は 通報 / ブロック ・ 送る ボタンは 44pt")
    func dmViewSendAndMenu() throws {
        guard Stage03aSource.available else { return }
        let v = try code("Today/V64/DirectMessageView.swift")
        #expect(!v.contains("else { return }\n        draft = \"\""))       // 前の 形:送る 前に 下書きを 消して いた
        #expect(v.contains("DirectMessages.draftAfterSend(current: draft, sent: text, delivered: m != nil)"))
        #expect(v.contains("toastCenter.show(LTCopy.s51DmSendFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry)"))
        #expect(v.contains("ReportSheet(targetType: .user, targetID: friendID)"))
        #expect(v.contains("ModerationService.blockUser(cloudKitUserRecordName: friendID"))
        #expect(!v.contains("circleButton(\"ellipsis\") { Haptics.play(.tick) }"))
        // 段階61:送る ボタンは ChatKit の 入力(見た目 34 ・ 押せる 所 44)
        #expect(v.contains("ChatInputBar(text: $draft, focused: $focused, canSend: DirectMessages.clean(draft) != nil, sending: sending, onSend: send)"))
        #expect(ChatKit.sendHit >= 44)
    }

    // MARK: 数を 出さない

    @Test("撮った 友だちの 一行:名前は 2人まで + ほか ・ 数は 出さない ・ だれも いなければ nil")
    func tookLine() {
        #expect(FriendsV68Rules.tookLine(names: []) == nil)
        #expect(FriendsV68Rules.tookLine(names: ["あや"]) == "あやが撮った")
        #expect(FriendsV68Rules.tookLine(names: ["あや", "れな"]) == "あや、れなが撮った")
        #expect(FriendsV68Rules.tookLine(names: ["あや", "れな", "そら", "みお"]) == "あや、れなほかが撮った")
        #expect(FriendsV68Rules.tookLine(names: ["", "れな"]) == "\(LTCopy.wordFriend)、れなが撮った")
        for n in 1...12 {
            let line = FriendsV68Rules.tookLine(names: (0..<n).map { "f\($0)" }) ?? ""
            #expect(!line.contains("人") && !line.contains("\(n)"), "\(line)")
        }
    }

    @Test("Friends ・ カード ・ きのうの まだの 人に 人数が 出ない")
    func noFriendCounts() throws {
        guard Stage03aSource.available else { return }
        let friends = try code("Today/V64/FriendsV68View.swift")
        #expect(!friends.contains("SHOT TODAY") && !friends.contains("tookCount"))
        let card = try code("Today/V64/FriendCardV82Sheet.swift")
        #expect(!card.contains("共通の Friend") && !card.contains("mutualCount"))
        #expect(card.contains("MutualFriendsV152(faces: mutual)"))
        #expect(!(try code("Today/V64/FriendsTabV110.swift")).contains("\\(pending.count)人"))
    }

    // MARK: 置き方

    @Test("Friends の 上(もどる ・ 題 ・ 検索欄)は 決めうちの offset で 置かない")
    func friendsTopUsesStack() throws {
        guard Stage03aSource.available else { return }
        let friends = try code("Today/V64/FriendsV68View.swift")
        #expect(!friends.contains(".offset(y: 62"))
        #expect(!friends.contains("62 + 44"))
        #expect(!friends.contains(".offset(x: 74"))
        #expect(friends.contains(".safeAreaInset(edge: .top, spacing: 0) { topBar }"))
    }

    @Test("足した 文は 表に ある ・ わかち書き なし")
    func copyKeys() {
        for k in ["s51_friends_took", "s51_dm_report", "s51_dm_block", "s51_dm_block_title", "s51_dm_block_failed", "s51_dm_send_failed", "s51_dm_menu_a11y", "s51_dm_send_a11y", "s51_dm_cancel"] {
            let v = LTCopy.table[k]
            #expect(v != nil, "\(k)")
            if let v { #expect(!CopyScan.has(CopyScan.wakachi, v), "\(k): \(v)") }
        }
    }
}
