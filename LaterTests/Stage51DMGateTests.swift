import Foundation
import Testing
@testable import Later_再度

/// 段階51(監査 1-B):送れて から 下書きを 消す ・ DM の「…」に 通報 / ブロック ・ 友だちの 数を 出さない ・ Friends の 上を VStack に。
/// 段階81:DM を ひらいた(lattag-server ・ 相互の 友だち だけ)。入口は すべて DirectMessages の 決まりを 通る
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

    @Test("段階81:DM は lattag-server の 版(API モード)で ひらく ・ 相互の 友だち だけ")
    func dmEntryRules() {
        #expect(DirectMessages.isEnabled == SocialBackend.isAPI)
        // 相互の 友だち だけ
        #expect(DirectMessages.canChat(with: "u1", isFriend: true, enabled: true))
        #expect(!DirectMessages.canChat(with: "u1", isFriend: false, enabled: true))          // 申請中 ・ フォロー だけ ・ 知らない 人
        #expect(!DirectMessages.canChat(with: "u1", isFriend: true, enabled: false))          // CloudKit だけの 版(公開DB には 書かない)
        #expect(!DirectMessages.canChat(with: "", isFriend: true, enabled: true))
        #expect(!DirectMessages.canChat(with: DirectMessages.selfID, isFriend: true, enabled: true))
        // Friends の 行:サーバーの 友だち(相互)に いる 人 だけ 吹き出し
        #expect(FriendsV68Rules.showsChatButton(uid: "u1", friendUIDs: ["u1", "u2"], dmEnabled: true))
        #expect(!FriendsV68Rules.showsChatButton(uid: "u3", friendUIDs: ["u1", "u2"], dmEnabled: true))
        #expect(!FriendsV68Rules.showsChatButton(uid: "u1", friendUIDs: ["u1"], dmEnabled: false))
    }

    @Test("DirectMessageView を ひらく 所は すべて DirectMessages の 決まりを 通る(Debug の 見本 だけ 別)")
    func everyDMSheetIsGated() {
        guard Stage03aSource.available else { return }
        var opens: [String] = []
        for f in Stage03aSource.swiftFiles() where f.path != "Today/V64/DirectMessageView.swift" {
            for line in f.lines where !Stage03aSource.isCommentLine(line) {
                let c = Stage03aSource.codePart(line)
                guard c.contains("DirectMessageView(") else { continue }
                opens.append(f.path)
                #expect(c.contains("DirectMessages.isEnabled") || c.contains("DirectMessages.canChat("), "\(f.path): ゲート なしで DM を ひらく")
            }
        }
        #expect(Set(opens) == ["Today/V64/FriendsV68View.swift", "Today/V64/HomeV64Host.swift", "Today/V147/FriendProfileV147.swift", "Today/V64/ChatListS87View.swift"], "\(opens)")   // 段階87:チャットの 一覧
    }

    @Test("段階81:DM の 入口(行の 吹き出し ・ 長押し ・ プロフィール ・ お知らせ ・ 返信 ・ 通知)は 相互の 友だち だけ")
    func entryButtonsAreGated() throws {
        guard Stage03aSource.available else { return }
        let friends = try code("Today/V64/FriendsV68View.swift")
        #expect(friends.contains("if FriendsV68Rules.showsChatButton(uid: f.id, friendUIDs: mutualIDs) {"))
        #expect(friends.contains("if isFriend { openFriend("))
        #expect(!friends.contains("if isFriend { chat ="))
        #expect(friends.contains("onTap: { openFriend(f) }") && !friends.contains("FriendTap"))      // 段階57:行を 押すと いつも プロフィール
        #expect(friends.contains("Label(LTCopy.s81DmEntry, systemImage: \"bubble.left\")"))        // 長押しの［メッセージ］
        #expect(friends.contains("DirectMessageInbox.shared.isUnread(f.id)"))                         // 読んで いない 点
        let profile = try code("Today/V147/FriendProfileV147.swift")
        #expect(profile.contains("if DirectMessages.canChat(with: p.id, isFriend: p.isFriend) { messageButton(p)"))
        #expect(profile.contains("fromProfile: true"))                                                 // プロフィール → DM → プロフィール を 重ねない
        let inbox = try code("Today/V64/InboxV108View.swift")
        #expect(!inbox.contains("onOpenChat(p.otherID"))           // 2026-12-12:友だちに なった 行は プロフィールへ(吹き出しは 消した ・ メッセージは プロフィールから)
        let host = try code("Today/V64/HomeV64Host.swift")
        #expect(host.contains("onOpenChat: { id, name in openChat(id, name) }"))
        #expect(host.contains("guard DirectMessages.canChat(with: id) else {"))
        #expect(host.contains("case .chat(let uid):"))
        #expect(!host.contains("onOpenChat: { id, name in chatWith = (id, name) }"))
        #expect(try code("Today/V134/HomeV134Cards.swift").contains("if DirectMessages.canChat(with: post.friendID, isFriend: !post.followed) {"))
        #expect(try code("Today/V134/StoryV134.swift").contains("if DirectMessages.canChat(with: current.friendID, isFriend: !current.followed) {"))
    }

    @Test("DM の 送る:先に 下書きを 消さない ・ 失敗は 知らせ + もう一度 ・「…」は 通報 / ブロック ・ 送る ボタンは 44pt")
    func dmViewSendAndMenu() throws {
        guard Stage03aSource.available else { return }
        let v = try code("Today/V64/DirectMessageView.swift")
        #expect(!v.contains("else { return }\n        draft = \"\""))       // 前の 形:送る 前に 下書きを 消して いた
        #expect(v.contains("DirectMessages.draftAfterSend(current: draft, sent: text, delivered: m != nil)"))
        #expect(v.contains("toastCenter.show(LTCopy.s51DmSendFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry)"))
        #expect(v.contains("ReportSheet(targetType: .user, targetID: friendID)"))
        #expect(v.contains("BlockActionS50.block(uid: friendID, name: friendName, modelContext: modelContext)"))      // 段階81:API モードは サーバーで ブロック
        #expect(!v.contains("circleButton(\"ellipsis\") { Haptics.play(.tick) }"))
        // 段階61:送る ボタンは ChatKit の 入力(見た目 34 ・ 押せる 所 44)
        #expect(v.contains("ChatInputBar(text: $draft, focused: $focused, canSend: DirectMessages.clean(draft) != nil, sending: sending, photo: pickPhoto, onSend: send)"))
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
