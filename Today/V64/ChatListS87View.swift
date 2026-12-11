import SwiftUI

// 段階87:チャットの 一覧(BeReal の 吹き出しの 入口)。
// 相互の 友だち 全員:話した 人が 上(最後の ことばの 新しい 順)・ まだ 話して いない 人は 名前の 順で「タップしてチャット」。
// 行を 押すと その 人との 1対1(DirectMessageView)・ 顔を 押すと その 人の プロフィール。0人 = さがす へ。
// 中身は サーバーの 友だち一覧(FriendFeedStore.roster)と 会話の 最後(DirectMessageInbox)。新しい 通信は 作らない。

enum ChatListRulesS87 {
    struct Row: Identifiable, Equatable {
        let id: String
        var name: String
        var handle: String = ""
        var avatarUrl: String? = nil
        /// 最後の 1行(話して いない 人は nil)
        var preview: String? = nil
        var lastAt: String? = nil
        /// 相互の 友だち(サーバーの 一覧に いる)。段階96:押すと どちらでも チャット(友だちで なければ サーバーが 404 ・ 画面で 知らせる)
        var isFriend = true
    }

    /// 友だち一覧 + 会話 → 行。friends = nil は 一覧が まだ 読めて いない(会話は そのまま 出す)
    static func rows(friends: [RosterCache.Person]?, chats: [DirectMessageInbox.Conversation]) -> [Row] {
        let byUID = Dictionary((friends ?? []).map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        var seen = Set<String>()
        var out: [Row] = []
        for c in chats.sorted(by: { $0.lastAt > $1.lastAt }) {
            let f = byUID[c.uid]
            guard friends == nil || f != nil, seen.insert(c.uid).inserted else { continue }
            let name = [f?.name, c.name].compactMap { $0 }.first { !$0.isEmpty } ?? LTCopy.wordFriend
            out.append(Row(id: c.uid, name: name, handle: f?.handle ?? c.handle ?? "", avatarUrl: f?.avatarUrl ?? c.avatarUrl,
                           preview: c.previewText, lastAt: c.lastAt, isFriend: f != nil))
        }
        let rest = (friends ?? []).filter { seen.insert($0.uid).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        out += rest.map { Row(id: $0.uid, name: $0.name.isEmpty ? LTCopy.wordFriend : $0.name, handle: $0.handle, avatarUrl: $0.avatarUrl) }
        return out
    }

    /// 段階96:行(名前 ・ 2行目 ・ 右の >)を 押した 先。いつも その 人との チャット(プロフィールは 顔 だけ)。
    /// 友だち一覧が まだ 読めて いない ・ 手元で 友だちと わからない 時も チャットを ひらく(前は プロフィールへ 飛んで いた)
    enum Tap: Equatable { case chat, off, none }
    static func tap(_ r: Row, dmEnabled: Bool, selfID: String?) -> Tap {
        guard !r.id.isEmpty, r.id != selfID else { return .none }
        return dmEnabled ? .chat : .off
    }

    /// 行の 2行目(話した 人 = 最後の 1行 ・ まだの 人 =「タップしてチャット」)
    static func subline(_ r: Row) -> String {
        guard let p = r.preview, r.lastAt != nil else { return LTCopy.s87ChatTap }
        return p.isEmpty ? LTCopy.s87ChatTap : p
    }
}

struct ChatListS87View: View {
    /// 0人の 時の［友だちをさがす］(この 画面を とじて から 呼ぶ)
    var onFindFriends: () -> Void = {}
    /// DEBUG の 見本どり 用(本番は nil ・ サーバーから)
    var injectedFriends: [RosterCache.Person]? = nil
    var injectedChats: [DirectMessageInbox.Conversation]? = nil
    var injectedAvatars: [String: UIImage] = [:]

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var feed = FriendFeedStore.shared
    @State private var avatars: [String: UIImage] = [:]
    @State private var chatWith: Target?
    @State private var profileID: String?
    @State private var line: String?

    struct Target: Identifiable { let id: String; let name: String; let handle: String; let avatar: UIImage? }

    private var injected: Bool { injectedFriends != nil || injectedChats != nil }
    private var inbox: DirectMessageInbox { DirectMessageInbox.shared }
    private var rows: [ChatListRulesS87.Row] {
        if injected { return ChatListRulesS87.rows(friends: injectedFriends, chats: injectedChats ?? []) }
        return ChatListRulesS87.rows(friends: SocialBackend.isAPI ? feed.roster?.friends : [], chats: inbox.conversations)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            list
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .overlay(alignment: .top) { lineView }
        .environment(\.colorScheme, .dark)
        .task { avatars.merge(injectedAvatars) { a, _ in a }; if !injected { await refresh() } }
        .task(id: rows.map(\.id)) { await loadAvatars() }
        .sheet(item: Binding(get: { DirectMessages.isEnabled || injected ? chatWith : nil }, set: { chatWith = $0 }), onDismiss: { Task { await inbox.refresh() } }) { t in DirectMessageView(friendID: t.id, friendName: t.name, friendAvatar: t.avatar, friendHandle: t.handle.isEmpty ? nil : t.handle) }
        .friendProfileCoverV147(id: $profileID)
    }

    private var header: some View {
        HStack(spacing: 4) {
            DisplayTitle(text: "Chats", size: 40).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityLabel(LTCopy.s87ChatTitle)
            Spacer(minLength: 8)
            LTCloseButton(size: InboxRulesS82.topButton) { dismiss() }.accessibilityIdentifier("chats.close")
        }
        .padding(.leading, LTSpacing.gutter).padding(.trailing, LTSpacing.gutter - 4).padding(.top, 18)
    }

    private var list: some View {
        let items = rows
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                if items.isEmpty { empty } else { ForEach(items) { r in row(r) } }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 40)
        }
        .ltRefreshable(refreshAction)
    }

    /// 引っぱって 読みなおす(見本は なし)
    private var refreshAction: (() async -> Void)? {
        if injected { return nil }
        return { await refresh() }
    }

    @ViewBuilder private var lineView: some View {
        if let line {
            Text(line).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(height: 38)
                .ltGlass(in: Capsule()).padding(.top, 70).transition(.opacity)
        }
    }

    // MARK: 行

    private func row(_ r: ChatListRulesS87.Row) -> some View {
        let unread = isUnread(r.id)
        let talked = r.lastAt != nil
        return HStack(spacing: LTSpacing.m) {
            Button { openProfile(r) } label: {
                LTAvatar(name: r.name, id: r.id, image: avatars[r.id], size: InboxRulesS82.avatar)
                    .frame(minWidth: LTSpacing.minTap, minHeight: LTSpacing.minTap).contentShape(Circle())
            }
            .buttonStyle(.lt(.button))
            .accessibilityLabel(LTCopy.s82InboxProfileA11y(name: r.name))
            .accessibilityIdentifier("chats.avatar")
            Button { open(r) } label: {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(LTFont.ui(InboxRulesS82.nameSize, weight: .heavy)).foregroundStyle(LTColor.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        HStack(spacing: 0) {
                            Text(ChatListRulesS87.subline(r)).lineLimit(1)
                            if talked, let at = r.lastAt.flatMap(DirectMessages.date) {
                                Text(" · " + PersonRowRules.ago(at)).lineLimit(1).fixedSize()
                            }
                        }
                        .font(LTFont.ui(InboxRulesS82.subSize, weight: unread ? .heavy : .bold))
                        .foregroundStyle(unread ? LTColor.ink : LTColor.ink2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if unread { Circle().fill(LTColor.badge).frame(width: 10, height: 10).accessibilityHidden(true) }
                    Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: InboxRulesS82.rowHeight).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.button))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([LTCopy.s87ChatRowA11y(name: r.name), ChatListRulesS87.subline(r)].joined(separator: LTCopy.s54Sep))
            .accessibilityValue(unread ? LTCopy.s87ChatUnread : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("chats.row")
        }
        .frame(minHeight: InboxRulesS82.rowHeight)
    }

    private func isUnread(_ uid: String) -> Bool {
        guard injected else { return inbox.isUnread(uid) }
        return injectedChats?.first(where: { $0.uid == uid })?.from == "them"
    }

    /// 0人:1行 + ライムの［友だちをさがす］1つ
    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right").font(LTFont.fixed(34, weight: .semibold)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            Text(LTCopy.s87ChatEmptyTitle).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.ink)
            Text(LTCopy.s87ChatEmptyBody).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
            PrimaryButton(title: LTCopy.s87ChatEmptyFind, systemImage: "magnifyingglass") {
                dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onFindFriends() }
            }
            .padding(.top, 8).accessibilityIdentifier("chats.find")
        }
        .frame(maxWidth: .infinity).padding(.top, 80).padding(.horizontal, 24)
    }

    // MARK: 動き

    private func open(_ r: ChatListRulesS87.Row) {
        // 段階96:行は いつも チャット(名前を 押して プロフィールへ 飛ばない)。友だちで なくなった 人は チャットの 画面で サーバーの 404 を 知らせる
        switch ChatListRulesS87.tap(r, dmEnabled: DirectMessages.isEnabled || injected, selfID: injected ? nil : DirectMessages.selfID) {
        case .chat: chatWith = Target(id: r.id, name: r.name, handle: r.handle, avatar: avatars[r.id])
        case .off: flash(LTCopy.s87ChatOff)
        case .none: break
        }
    }

    private func openProfile(_ r: ChatListRulesS87.Row) {
        guard !r.id.isEmpty else { return }
        if PeopleStoreV147.shared.person(r.id) == nil {
            PeopleStoreV147.shared.upsert(PersonV147(id: r.id, name: r.name, handle: r.handle, avatar: avatars[r.id], relation: r.isFriend ? .friend : .none))
        }
        profileID = r.id
    }

    private func refresh() async {
        guard SocialBackend.isAPI else { return }
        async let a: Void = inbox.refresh()
        async let b: Void = feed.refreshRoster(announce: false)
        _ = await (a, b)
    }

    private func loadAvatars() async {
        for r in rows where avatars[r.id] == nil {
            if let img = await InboxRulesS82.loadAvatar(uid: r.id, url: r.avatarUrl) { avatars[r.id] = img }
        }
    }

    private func flash(_ t: String) {
        LTHaptics.play(.warning)
        withAnimation { line = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { line = nil } }
    }
}
