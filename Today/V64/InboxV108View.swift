import SwiftUI

/// v109 §3-2:Trip の リンク(`/t/<トークン または KEY>`)を ひらいた 時の 受け渡し。ログイン前は おぼえて おく。
enum TripLinkInbox {
    static let key = "pendingTripLinkToken"
    static var pending: String? { let t = UserDefaults.standard.string(forKey: key) ?? ""; return t.isEmpty ? nil : t }
    static func set(_ token: String) { UserDefaults.standard.set(token, forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
extension Notification.Name { static let tripLinkOpened = Notification.Name("tripLinkOpened") }

/// v108 §3:お知らせ(Friend申請 + Trip の 招待)。Worker が できるまでは 今の CloudKit の 申請で 動かす(v108 つなぎ)。
struct InboxV108View: View {
    let myName: String
    /// F-F-09:申請の 通知を 押して ひらいた 時の 相手(その 行へ スクロールして ライムの ふちで 示す)
    var focusUserID: String? = nil
    var onChanged: () -> Void = {}
    var onOpenFriends: () -> Void = {}
    var onOpenChat: (_ friendID: String, _ name: String) -> Void = { _, _ in }
    /// DEBUG の 見本どり 用(本番は nil ・ サーバーと CloudKit から とる)
    var injectedRows: [Row]? = nil
    /// 段階47:DEBUG の 見本の 新しい フォロワー(本番は nil ・ サーバーから)
    var injectedFollowers: [LattagFollowsS47.Person]? = nil
    /// 段階82:DEBUG の 見本の まだ 読んで いない 1対1 ・ 履歴 ・ 顔(本番は nil)
    var injectedChats: [DirectMessageInbox.Conversation]? = nil
    var injectedPast: [Past]? = nil
    var injectedAvatars: [String: UIImage] = [:]
    @Environment(\.dismiss) private var dismiss
    /// F-G-07:iOS の ダイアログで 断った 直後
    @State private var permDenied = false

    enum Kind { case friend, trip }
    struct Row: Identifiable, Equatable {
        let id: String
        let kind: Kind
        var title: String
        var sub: String
        var handle: String = ""
        var request: FriendRequests.Request?
        var card: FriendInviteCard?
        var linkURL: URL?
        var pinned = false
        var expired = false
        var state: State = .pending
        enum State { case pending, done, gone }
        static func == (a: Row, b: Row) -> Bool { a.id == b.id && a.state == b.state }
    }
    struct Past: Codable, Identifiable { var id = UUID().uuidString; var text: String; var kind: String; var otherID: String; var name: String; var date: Date }

    @State private var perm: NotifPermission = .on
    @Environment(\.scenePhase) private var scenePhase
    @State private var rows: [Row] = []
    @State private var past: [Past] = Self.loadPast()
    @State private var loading = true
    @State private var loadInFlight = false
    @State private var loadFailed = false            // F-G-04:申請を 読めなかった(「まだ通知はありません」と 言わない)
    /// 前に 読めた 申請(読めない 時に 空に しない)。アプリが 動いて いる 間だけ
    private static var lastRequests: [FriendRequests.Request]?
    @State private var burst: String?
    @State private var profileID: String?          // v147 S5
    @State private var approving: Set<String> = []  // F-D-02:承認の 返事を 待って いる 行(その 間は × と プロフィールを ひらく を 止める)
    @State private var newFollowers: [LattagFollowsS47.Person] = []   // 段階47:7日 以内に フォローした 人(承認 なし ・ バッジに 数えない)
    /// 段階82:行の 顔(uid → 絵)。サーバーの アイコン(FeedImageCache)か 人の 置き場から
    @State private var avatars: [String: UIImage] = [:]

    private static let pastKey = "inboxPastV108"
    private static func loadPast() -> [Past] {
        let all = (UserDefaults.standard.data(forKey: pastKey)).flatMap { try? JSONDecoder().decode([Past].self, from: $0) } ?? []
        return all.filter { Date().timeIntervalSince($0.date) < 30 * 86400 }
    }
    private func savePast() { UserDefaults.standard.set(try? JSONEncoder().encode(past), forKey: Self.pastKey) }
    /// 画面の 外から 履歴に 1行 たす(Trip に 入れた あと = InboxTripJoinV108)
    static func appendPast(_ p: Past, defaults: UserDefaults = .standard) {
        var all = storedPast(defaults: defaults)
        all.insert(p, at: 0)
        defaults.set(try? JSONEncoder().encode(all), forKey: pastKey)
    }
    static func storedPast(defaults: UserDefaults = .standard) -> [Past] {
        (defaults.data(forKey: pastKey)).flatMap { try? JSONDecoder().decode([Past].self, from: $0) } ?? []
    }

    var body: some View {
        content.friendActionNoticeHostV165().friendProfileCoverV147(id: $profileID)
            // 段階87:右上の カプセルから チャットの 一覧 ・ Memories(どちらも この 画面の 上に シート)
            .sheet(isPresented: $showChats) {
                ChatListS87View(onFindFriends: { onOpenFriends() }).presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
            }
            .sheet(isPresented: $showMemories) {
                MemoriesS87Host().presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
            }
    }
    @State private var showChats = false
    @State private var showMemories = false
    /// 段階90:右上の メニューが ひらいて いるか(`-debugInboxMenuOpen YES` で ひらいた まま 出す ・ 見本どり 用)
    @State private var menuOpen: Bool = {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "debugInboxMenuOpen")
        #else
        return false
        #endif
    }()

    /// 2026-12-12(BeReal の アクティビティ 型):1枚目 = アクティビティ ・ 2枚目 = 友だちリクエストの 一覧(上の 行を 押すと 横から 入る)
    enum Page { case activity, requests }
    @State private var page: Page = .activity

    private var content: some View {
        VStack(spacing: 0) {
            header.zIndex(2)                                       // 段階90:ひらいた 帯は 下の 一覧の 上に 重なる
            ZStack {
                if page == .activity {
                    activityPage.transition(.move(edge: .leading).combined(with: .opacity))
                } else {
                    requestsPage.transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotionS90), value: page)
            // 段階90:メニューが ひらいて いる 間は 一覧に うすい 幕(不透明度 だけ ・ ぼかさない)。押すと とじる
            .overlay { menuScrim }
        }
        .background(LTColor.bg.ignoresSafeArea()).preferredColorScheme(.dark)
        .onAppear { if highlightID != nil || !(focusUserID ?? "").isEmpty { page = .requests } }     // F-F-09:リクエストの 通知から 来た 時は 一覧から
        .task { perm = await NotifPermission.current(); await load() }
        #if DEBUG
        .task {   // 段階90:`-debugInboxMenuOpen auto` = 1.5秒 あとに ひらく(動きの 見本どり 用)。`-debugInboxPage requests` = 一覧から
            if UserDefaults.standard.string(forKey: "debugInboxPage") == "requests" { page = .requests }
            guard UserDefaults.standard.string(forKey: "debugInboxMenuOpen") == "auto" else { return }
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(LTGlassExpandRules.animation(reduceMotion: reduceMotionS90)) { menuOpen = true }
        }
        #endif
        .onChange(of: scenePhase) { _, p in if p == .active { Task { perm = await NotifPermission.current() } } }
        .onReceive(NotificationCenter.default.publisher(for: ConnectivityMonitor.changed)) { n in     // F-G-04:電波が もどったら 取りなおす
            if loadFailed, n.userInfo?["online"] as? Bool ?? false { Task { await load() } }
        }
    }

    /// 頭:左に ガラスの 丸い もどる ・ まんなかに 題 ・ 右に ひらく メニュー(友だちを さがす ・ チャット ・ メモリーズ)
    private var header: some View {
        ZStack {
            Text(page == .requests ? LTCopy.friendRequests : LTCopy.activityTitle)
                .ltText(.title).foregroundStyle(LTColor.ink)
                .lineLimit(1).minimumScaleFactor(InboxRulesS90.titleMinScale)
                .padding(.horizontal, InboxRulesS90.titleInset)
                .accessibilityAddTraits(.isHeader)
                .contentTransition(.opacity)
            HStack(spacing: 6) {
                LTBackButton(style: .glass, size: InboxRulesS82.topButton) {
                    if page == .requests { page = .activity } else { dismiss() }
                }
                .accessibilityIdentifier(page == .requests ? "inbox.back" : "inbox.close")
                Spacer(minLength: 8)
                if page == .activity {
                    LTGlassExpandMenu(items: [
                        .init(id: "find", systemImage: "person.badge.plus", label: LTCopy.s87ChatEmptyFind) { onOpenFriends() },
                        .init(id: "chats", systemImage: "bubble.left", label: LTCopy.s87ChatTitle, dot: DirectMessageInbox.shared.unreadCount > 0 || injectedChats?.isEmpty == false) { showChats = true },
                        .init(id: "memories", systemImage: "calendar", label: LTCopy.s87MemoriesOpen) { showMemories = true },
                    ], expanded: $menuOpen)
                }
            }
        }
        .padding(.horizontal, LTSpacing.gutter - 4).padding(.top, 8)
    }

    // MARK: 1枚目:アクティビティ

    private var activityPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: InboxRulesS82.rowGap) {
                if !loading, loadFailed { LoadFailedBarV170 { Task { await load() } } }
                if loading { LoadingSkeletonV171(rows: 3, onRetry: { Task { await load() } }).padding(.top, 8) }     // 段階20(F-G-11):形の 見本 ・ 5秒で［もう一度］
                else if LoadStateRulesV170.showsEmpty(isEmpty: friendRows.isEmpty && tripRows.isEmpty && activities.isEmpty, failed: loadFailed) { empty }
                if !pendingFriendRows.isEmpty { requestsSummary.padding(.top, 6) }
                // 段階57:通知の 許可は リクエストの 下に 1枚(リクエストより 上に 大きく 出さない)。許可ずみなら 出さない
                if let card = InboxRulesV136.permissionCard(perm) { permissionBand(card).padding(.vertical, 6) }
                if !tripRows.isEmpty { sectionTitle(LTCopy.s57InboxTrips) }
                ForEach(tripRows) { r in tripRow(r, done: r.state == .done, primary: r.id == limeTripRowID).transition(.opacity) }
                ForEach(InboxRulesV136.Bucket.allCases, id: \.self) { b in
                    let items = activities.filter { InboxRulesV136.bucket(of: $0.date, now: Date()) == b }
                    if !items.isEmpty {
                        sectionTitle(b.title)
                        ForEach(items) { a in activityRow(a) }
                    }
                }
            }
            .padding(.horizontal, LTSpacing.gutter).padding(.top, 10).padding(.bottom, 40)
        }
        // 段階78:引っぱって リクエスト ・ Trip の 招待を 読みなおす(Home の 数の 丸も そろえる)
        .ltRefreshable({ await load(); onChanged() })
    }

    /// いちばん 上の 1行:重ねた 顔 ・「友だちリクエスト」・「A、B、C から友だちリクエストが届きました。」・ 赤い 点 ・ >
    private var requestsSummary: some View {
        let people = pendingFriendRows.compactMap { r in r.request.map { (id: $0.fromUserID, name: r.title) } }
        return Button {
            LTHaptics.play(.tap)
            page = .requests
        } label: {
            HStack(spacing: 14) {
                ActivityFacesS102(faces: people.prefix(2).map { .init(id: $0.id, name: $0.name, avatar: avatar($0.id)) }, size: InboxRulesS82.avatar)
                VStack(alignment: .leading, spacing: 3) {
                    Text(LTCopy.friendRequests).ltText(.name).foregroundStyle(LTColor.ink).lineLimit(1)
                    Text(LTCopy.activityRequestsLine(names: InboxRulesV136.names(people.map(\.name))))
                        .ltText(.caption).foregroundStyle(LTText.secondaryInk)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Circle().fill(LTColor.badge).frame(width: 9, height: 9).accessibilityHidden(true)
                Image(systemName: "chevron.right").font(LTFont.fixed(14, weight: .semibold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: InboxRulesS82.rowHeight).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.button, haptic: nil))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([LTCopy.friendRequests, LTCopy.activityRequestsLine(names: InboxRulesV136.names(people.map(\.name)))].joined(separator: LTCopy.s54Sep))
        .accessibilityHint(LTCopy.activityRequestsA11y)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("inbox.requests")
    }

    // MARK: 2枚目:友だちリクエストの 一覧

    private var requestsPage: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: InboxRulesS82.rowGap) {
                    if friendRows.isEmpty {
                        HintStateS107(symbol: "person.2.fill", sentence: LTCopy.friendRequestsEmpty).padding(.top, 24)      // S107
                    }
                    ForEach(friendRows) { r in row(r).id(r.id).transition(.opacity) }
                }
                .padding(.horizontal, LTSpacing.gutter).padding(.top, 10).padding(.bottom, 40)
            }
            .ltRefreshable({ await load(); onChanged() })
            .onChange(of: highlightID, initial: true) { _, id in        // F-F-09:通知の 相手の 行へ
                guard let id else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private var menuScrim: some View {
        LTColor.bg.opacity(menuOpen ? LTGlassExpandRules.scrim : 0)
            .ignoresSafeArea(edges: .bottom)
            .contentShape(Rectangle())
            .allowsHitTesting(menuOpen)
            .onTapGesture {
                LTHaptics.play(.select)
                withAnimation(LTGlassExpandRules.animation(reduceMotion: reduceMotionS90)) { menuOpen = false }
            }
            .accessibilityHidden(true)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotionS90

    /// F-F-09:通知から 来た 相手の 申請の 行
    private var highlightID: String? {
        guard let focusUserID, !focusUserID.isEmpty else { return nil }
        return friendRows.first { $0.request?.fromUserID == focusUserID }?.id
    }

    private var friendRows: [Row] { rows.filter { $0.kind == .friend && $0.state != .gone } }
    /// まだ 済んで いない リクエスト(上の 1行に 出す 人)
    private var pendingFriendRows: [Row] { friendRows.filter { $0.state == .pending } }
    private var tripRows: [Row] { rows.filter { $0.kind == .trip && $0.state != .gone } }
    /// 段階57 の レビュー(きまり③ ライムは 1かたまりに 1つ):Trip の 招待は まだ 済んで いない いちばん 上の 行 だけ ライム
    private var limeTripRowID: String? { PersonRowRules.limeID(tripRows.filter { $0.state != .done }.map(\.id)) }
    private var pastShown: [Past] { (injectedPast ?? past).filter { InboxRulesV136.bucket(of: $0.date, now: Date()) != nil } }
    /// 段階82:まだ 読んで いない 1対1(相手 ごと ・ 新しい 順)
    private var chats: [DirectMessageInbox.Conversation] { injectedChats ?? DirectMessageInbox.shared.unreadConversations }

    // MARK: アクティビティの 行(日付で 分ける:今日 ・ 過去7日 ・ それ以前)

    /// 1行の 出来事。人 = 顔(2人 以上は 2つ 重ねる)・ 名前は 太く ・ のこりは ふつう ・ 経った 時間は 灰色で 文の あと
    struct Activity: Identifiable {
        enum Kind { case chat, follow, friend, trip }
        let id: String
        let kind: Kind
        let date: Date
        /// 出て くる 人(uid と 名前)。Trip は 空
        var people: [(id: String, name: String)] = []
        /// Trip の 名前(trip の 時)
        var trip: String = ""
    }

    /// 出来事を 新しい 順に。同じ 日に 友だちに なった 人は 1行に まとめる(顔は 2つ まで 重ねる)
    private var activities: [Activity] {
        var out: [Activity] = []
        for c in chats {
            let name = (c.name ?? "").isEmpty ? DirectMessages.name(of: c.uid) : c.name!
            out.append(.init(id: "c-" + c.uid, kind: .chat, date: DirectMessages.date(c.lastAt) ?? Date(), people: [(c.uid, name)]))
        }
        for f in newFollowers { out.append(.init(id: "f-" + f.uid, kind: .follow, date: f.followedDate ?? Date(), people: [(f.uid, f.displayName)])) }
        for g in InboxRulesV136.groupFriendDays(pastShown.filter { $0.kind == "friend" }) {
            out.append(.init(id: "p-" + g[0].id, kind: .friend, date: g[0].date, people: g.map { ($0.otherID, $0.name) }))
        }
        for p in pastShown where p.kind != "friend" { out.append(.init(id: "p-" + p.id, kind: .trip, date: p.date, trip: p.name)) }
        return out.sorted { $0.date > $1.date }
    }

    private func sectionTitle(_ t: String) -> some View {
        Text(t).ltText(.segment).foregroundStyle(LTColor.ink2)      // S118H:BeReal の 区切りの 見出し(16 太字)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 22).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    /// 文:名前は 太く ・ のこりは ふつう ・ 最後に 経った 時間(灰色)
    private func sentence(_ marked: String, date: Date) -> Text {
        let size = InboxRulesS82.textSize
        var t = Text(verbatim: "")
        for s in InboxRulesV136.segments(marked) {
            t = t + Text(verbatim: s.text).font(LTFont.ui(size, weight: s.bold ? LTText.name.weight : LTText.body.weight)).foregroundColor(LTColor.ink)
        }
        return t + Text(verbatim: "\u{00A0}\u{00A0}" + InboxRulesV136.unbreakable(InboxRulesV136.ago(date, now: Date()))).font(LTText.caption.font).foregroundColor(LTText.secondaryInk)
    }

    private func marked(_ a: Activity) -> String {
        let names = InboxRulesV136.names(a.people.map(\.name), mark: true)
        switch a.kind {
        case .chat: return LTCopy.activityChat(name: names)
        case .follow: return LTCopy.activityFollow(name: names)
        case .friend: return LTCopy.activityFriend(name: names)
        case .trip: return LTCopy.activityTripJoined(name: InboxRulesV136.mark(a.trip.isEmpty ? "Trip" : a.trip))
        }
    }

    /// アクティビティの 1行:左に 顔 64(2人 以上は 重ねる / Trip は 角丸の 鞄)・ 文 ・ 行を 押すと チャット / プロフィール
    private func activityRow(_ a: Activity) -> some View {
        Button { open(a) } label: {
            HStack(spacing: 14) {
                if a.kind == .trip {
                    tripTile(a.trip)
                } else {
                    ActivityFacesS102(faces: a.people.prefix(2).map { .init(id: $0.id, name: $0.name, avatar: avatar($0.id)) }, size: InboxRulesS82.avatar)
                }
                sentence(marked(a), date: a.date)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, minHeight: InboxRulesS82.rowHeight).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.button, haptic: nil))
        .disabled(a.kind == .trip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(InboxRulesV136.plain(marked(a)) + LTCopy.s54Sep + InboxRulesV136.ago(a.date, now: Date()))
        .accessibilityAddTraits(a.kind == .trip ? [] : .isButton)
        .accessibilityIdentifier(a.kind == .chat ? "inbox.chat" : (a.kind == .follow ? "inbox.follower" : "inbox.past"))
    }

    private func open(_ a: Activity) {
        guard let first = a.people.first else { return }
        LTHaptics.play(.tap)
        switch a.kind {
        case .chat:
            dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onOpenChat(first.id, first.name) }
        case .follow:
            if let f = newFollowers.first(where: { $0.uid == first.id }) {
                PeopleStoreV147.shared.upsert(PersonV147(id: f.uid, name: f.displayName, handle: f.handle, relation: .none))
            }
            profileID = first.id
        case .friend:
            openProfile(uid: first.id, name: first.name)
        case .trip: break
        }
    }

    /// Trip の 絵(人の 顔と 同じ 64 ・ 角丸 + 鞄)。S116E:名前から 決まる にごった 色を やめ、灰の 板 1色(Apple の 印の 板)
    private func tripTile(_ name: String) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(LTColor.surface3)
            .frame(width: InboxRulesS82.avatar, height: InboxRulesS82.avatar)
            .overlay { Image(systemName: "suitcase.fill").font(LTFont.fixed(24, weight: .regular)).foregroundStyle(LTColor.ink) }
            .accessibilityHidden(true)
    }

    // MARK: 段階82:顔

    private func avatar(_ uid: String) -> UIImage? { avatars[uid] ?? InboxRulesS82.cachedAvatar(uid) }

    private func openProfile(uid: String, name: String) {
        guard !uid.isEmpty else { return }
        if PeopleStoreV147.shared.person(uid) == nil {                   // 名前 ・ 顔を 先に 入れて おく(読みこみ中も 名前が 出る)
            PeopleStoreV147.shared.upsert(PersonV147(id: uid, name: name, avatar: avatar(uid), relation: FriendFeedStore.shared.roster?.friends.contains { $0.uid == uid } == true ? .friend : .none))
        }
        profileID = uid
    }

    /// 段階57:許可の 1枚(ベルの 丸 + 2行 + 白い 字の ボタン)。断った 直後は 直す 道の 1行
    private func permissionBand(_ c: InboxRulesV136.PermissionCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 14) {
                Image(systemName: InboxRulesV136.bandSymbol(c)).font(LTFont.fixed(20, weight: .bold)).foregroundStyle(LTColor.ink)
                    .frame(width: 48, height: 48).background(LTColor.surface3, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).ltText(.name).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.85)
                    Text(InboxRulesV136.bandText(c)).ltText(.caption).foregroundStyle(LTText.secondaryInk)      // BeReal「時間通りに投稿できるように…」(13 ふつう)
                        .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button { permissionTapped(c.action) } label: {
                    Text(c.button).ltText(.buttonSmall).foregroundStyle(LTColor.bg).lineLimit(1).fixedSize()      // BeReal「オンにする」(13 太字)
                        .padding(.horizontal, 14).frame(minHeight: 34).background(LTColor.ink, in: Capsule())
                        .frame(minHeight: LTSpacing.minTap).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.button, haptic: nil))
            }
            if permDenied, c.action == .openSettings {
                Text(LTCopy.notifDeniedHint).ltText(.caption).foregroundStyle(LTColor.ink2)
            }
        }
        .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 10)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(c.title)
        .accessibilityIdentifier("inbox.permissionBand")
    }

    private func permissionTapped(_ a: InboxRulesV136.PermissionAction) {
        Haptics.play(.pop)
        switch a {
        case .turnOn:
            Task {                                                                              // 「許可しない」なら .off → ボタンが「設定をひらく」に かわる
                let r = await NotifAskCenter.shared.accept()
                perm = await NotifPermission.current()
                if r == .denied { permDenied = true; AccessibilityNotification.Announcement(LTCopy.notifDeniedHint).post() }   // F-G-07:直す 道を 1行
            }
        case .openSettings:
            if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
        }
    }

    /// S107:空は 案内の かたまり(印 + 題 + ここに 来る 物の 説明)
    private var empty: some View {
        HintStateS107(symbol: "bell.fill", title: InboxRulesV136.emptyTitle, message: InboxRulesV136.comingLines.joined(separator: LTCopy.s54Sep))
            .padding(.top, 24)
    }

    private func openProfile(of r: Row) {
        guard let q = r.request, !approving.contains(r.id) else { return }      // 承認の 返事を 待つ 間は ひらかない(2つめの 承認を 送らない)
        PeopleStoreV147.shared.upsert(PersonV147(id: q.fromUserID, name: r.title, handle: q.fromUsername.isEmpty ? nil : q.fromUsername, relation: .incoming))
        LTHaptics.play(.tap); profileID = q.fromUserID
    }

    /// 友だちリクエストの 行(BeReal 型 ・ FriendRequestRowV170 の pill):顔 64 ・ 名前 ・ @ID ・ 経った 時間 ・ 白い［＋ 追加］+ ×(断る ・ 4秒 もどせる)
    @ViewBuilder private func row(_ r: Row) -> some View {
        let done = r.state == .done
        if let req = r.request {
            FriendRequestRowV170(id: req.fromUserID, name: r.title, handle: r.handle, sub: r.sub, avatar: avatar(req.fromUserID),      // 段階82:本物の 顔
                                 mutual: req.mutual.map(MutualFriendsV152.Face.from), avatarSize: InboxRulesS82.avatar, done: done,
                                 approve: { await FriendRequests.respond(to: req, accept: true, myName: myName) },
                                 onApproved: { approved(r) },
                                 decline: { await FriendRequests.respond(to: req, accept: false, myName: myName) },
                                 onDeclined: { declined(r) },
                                 onOpenProfile: { openProfile(of: r) },
                                 onBusyChange: { setApproving(r.id, $0) }, pill: true)
                // 通知から 来た 行 ・ 済んだ 行 だけ うすい 面
                .padding(.horizontal, (done || r.id == highlightID) ? 10 : 0).padding(.vertical, 2)
                .background { if done || r.id == highlightID { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(LTColor.surface2) } }
                .overlay(alignment: .trailing) { if burst == r.id { Dots().padding(.trailing, 30) } }
                .animation(LTMotion.card, value: done)
        }
    }

    /// Trip の 招待の 行(アクティビティ 型):左に 角丸の 鞄 64 ・「ようこ から『大阪』への招待が届きました。」・ × ・［参加］(ライムは いちばん 上 だけ)
    private func tripRow(_ r: Row, done: Bool, primary: Bool) -> some View {
        let kind = PersonRowRules.actionKind(isFirst: primary)
        let trip = r.card?.groupName ?? ""
        let marked = r.card.map { LTCopy.activityTripInvite(name: InboxRulesV136.mark($0.fromName), trip: InboxRulesV136.mark($0.groupName)) } ?? InboxRulesV136.mark(r.title)
        return HStack(spacing: 14) {
            tripTile(trip.isEmpty ? r.title : trip)
            VStack(alignment: .leading, spacing: 3) {
                InboxRulesV136.segments(marked).reduce(Text(verbatim: "")) { t, s in
                    t + Text(verbatim: s.text).font(LTFont.ui(InboxRulesS82.textSize, weight: s.bold ? LTText.name.weight : LTText.body.weight)).foregroundColor(LTColor.ink)
                }
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Text(done ? LTCopy.s57InboxJoined : (r.card.map { String(localized: "\($0.memberCount)人") } ?? r.sub))
                    .ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if done {
                Image(systemName: "checkmark").font(LTFont.fixed(15, weight: .black)).foregroundStyle(LTColor.ink).frame(width: 40, height: 40).background(LTColor.surface3, in: Circle())
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                if r.expired {
                    Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.passphrase) } } label: {
                        PersonRowActionLabel(title: String(localized: "KEYで入る"), kind: kind)
                    }.buttonStyle(.lt(.button))
                } else {
                    // Trip:入る 画面へ わたす だけ。「参加しました」は 入れた あと(InboxTripJoinV108)
                    LTToastReader { toast in
                        Button { join(r, notice: { toast($0, kind: .error) }) } label: { PersonRowActionLabel(title: String(localized: "参加"), kind: kind) }.buttonStyle(.lt(.button))
                    }
                }
                PersonRowDismissButton(label: String(localized: "消す"), haptic: nil) { dismissRow(r) }
            }
        }
        .frame(minHeight: InboxRulesS82.rowHeight)
        .padding(.horizontal, r.pinned ? 10 : 0).padding(.vertical, 2)
        .background { if r.pinned { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(LTColor.surface2) } }
        .accessibilityIdentifier("inbox.trip")
    }

    /// 前の 知らせの 文は、出す 時に いまの 言語で 作りなおす(のこした 文は 作った 時の 言語の まま)
    static func pastText(_ p: Past) -> String {
        guard !p.name.isEmpty else { return p.text }
        switch p.kind {
        case "friend": return String(localized: "\(p.name)と友達になりました")
        case "trip": return InboxTripJoinV108.joinedText(p.name)
        default: return p.text
        }
    }

    // MARK: データ

    private func load() async {
        // 段階20:読みこみ中の［もう一度］や 電波の もどりで 2重に 走らせない(Trip の リンクを 2回 読まない)
        guard !loadInFlight else { return }
        loadInFlight = true
        defer { loadInFlight = false }
        if let injectedRows { rows = injectedRows; newFollowers = injectedFollowers ?? []; avatars = injectedAvatars; loading = false; return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugInboxFailed") { rows = []; loadFailed = true; loading = false; return }   // 見本どり 用
        #endif
        // F-G-04:読めなかった 時は 前に 読めた 分を のこして［もう一度］
        let r = LoadStateRulesV170.merge(previous: Self.lastRequests, result: await FriendRequests.incomingResult())
        if !r.failed { Self.lastRequests = r.value }
        loadFailed = r.failed
        let reqs = r.value ?? []
        let invites = await FriendCloud.inbox().filter { $0.status == .pending }
        var linkRow: Row?
        if let token = TripLinkInbox.pending {
            // F-F-19:/t/<KEY> の KEY で 探す。前の 版の later-social の トークンは 読むだけで KEY と Trip の 名前に する
            let w = await TripLinkV143.key(forToken: token)
            if let url = try? await GroupInviteService.resolve(passphrase: w.key, timeout: 10) {
                let name = (w.groupName ?? "").isEmpty ? String(localized: "Tripに招待されました") : String(localized: "『\(w.groupName!)』に招待")
                let from = (w.fromName ?? "").isEmpty ? "" : String(localized: "\(w.fromName!)から・")
                linkRow = Row(id: "l-" + token, kind: .trip, title: name, sub: from + String(localized: "参加の前に確かめてください"), linkURL: url, pinned: true)
            } else {
                linkRow = Row(id: "l-" + token, kind: .trip, title: String(localized: "リンクの期限が切れました"), sub: String(localized: "もう一度送ってもらってください"), pinned: true, expired: true)
            }
            TripLinkInbox.clear()
        }
        var out: [Row] = reqs.map(Self.row(request:))
        out += invites.map(Self.row(card:))
        if let linkRow { out.insert(linkRow, at: 0) }
        rows = out; loading = false
        await DirectMessageInbox.shared.refresh()                        // 段階82:まだ 読んで いない 1対1
        await loadNewFollowers()
        await loadAvatars()
    }

    /// 段階82:行の 人の 顔を 読む(手元 → サーバーの アイコン)。読めない 人は 頭文字 + 色の まま
    private func loadAvatars() async {
        var uids = rows.compactMap { $0.request?.fromUserID }
        uids += pastShown.filter { $0.kind == "friend" }.map(\.otherID)
        uids += chats.map(\.uid)
        uids += newFollowers.map(\.uid)
        let urls = Dictionary(chats.compactMap { c in c.avatarUrl.map { (c.uid, $0) } } + newFollowers.compactMap { f in f.avatarUrl.map { (f.uid, $0) } }, uniquingKeysWith: { a, _ in a })
        for uid in Set(uids) where !uid.isEmpty && avatars[uid] == nil {
            if let img = await InboxRulesS82.loadAvatar(uid: uid, url: urls[uid]) { avatars[uid] = img }
        }
    }

    /// 段階47:公開垢 だけ。7日 以内の フォロワー(友だちは のぞく)。読めない 時は 前の まま
    private func loadNewFollowers() async {
        guard SocialBackend.isAPI, MyVisibilityS47.shared.isPublic, let page = await LattagFollowsS47.followers() else { if !MyVisibilityS47.shared.isPublic { newFollowers = [] }; return }
        let friends = Set(FriendFeedStore.shared.roster?.friends.map(\.uid) ?? [])
        newFollowers = PublicRulesS47.newFollowers(page.all, now: Date(), friendIDs: friends)
    }

    static func row(request r: FriendRequests.Request) -> Row {
        Row(id: "f-" + r.id, kind: .friend, title: r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName, sub: PersonRowRules.ago(r.createdAt), handle: r.fromUsername, request: r)   // 段階57:「2時間前」(見出しが「申請」なので「申請・」は つけない)
    }

    static func row(card c: FriendInviteCard) -> Row {
        Row(id: "t-" + c.id, kind: .trip, title: String(localized: "『\(c.groupName)』に招待"), sub: String(localized: "\(c.fromName)から・\(c.memberCount)人"), card: c)
    }

    /// F-D-02:承認の 返事を 待つ 間(FriendActionButtonV165 の onBusyChange)
    private func setApproving(_ id: String, _ on: Bool) {
        if on { approving.insert(id) } else { approving.remove(id) }
    }

    /// 承認の 返事が 来た 時に「友だちになりました」に して よい 行か。待つ 間に 消えた(.gone)行・もう 終わった 行は よみがえらせない
    static func approvalLands(on state: Row.State?) -> Bool { state == .pending }

    /// F-D-02:サーバーが 承認を 受けた あと だけ(振動は FriendActionButtonV165 が 鳴らす)
    private func approved(_ r: Row) {
        guard Self.approvalLands(on: rows.first(where: { $0.id == r.id })?.state) else { return }
        mark(r, .done)
        finish(r, text: String(localized: "\(r.title)と友達になりました"), kind: "friend", other: r.request?.fromUserID ?? "")
        onChanged()
    }

    /// F-D-02:Trip の 招待は 入る 画面(JoinFlowView)へ わたす だけ。ここでは 成功の 振動も「参加しました」も 出さない。
    /// 入れたら(.groupJoined)InboxTripJoinV108 が 履歴に「『名前』に参加しました」を のこし、カードを 参加ずみに する。入らなければ 行は のこる
    private func join(_ r: Row, notice: (String) -> Void) {
        var target: URL?
        if let url = r.linkURL {
            InboxTripJoinV108.expect(url, cardID: nil); target = url
        } else if let card = r.card {
            guard let url = card.shareURL else {
                // 振動だけに しない(1行も 出す)。warn は 押した 時の tap の あと(40ms の 間引きで 消えない ように)
                DispatchQueue.main.asyncAfter(deadline: .now() + FriendActionRunnerV165.resultGap) { Haptics.play(.warn) }
                notice(InboxTripJoinV108.unusableText); return
            }
            InboxTripJoinV108.expect(url, cardID: card.id); target = url
        }
        guard let target else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.link(target)) }
    }

    /// Trip の 招待を 消す(友だちの 申請は FriendRequestRowV170 の［断る］)
    private func dismissRow(_ r: Row) {
        Haptics.play(.tick)
        if let card = r.card {
            InviteCardStore.set(.declined, for: card.id)
            if let sid = TripFriendInviteRulesS80.serverID(cardID: card.id) { Task { await TripInviteAPI.dismissFriendInvite(id: sid) } }   // 段階80:サーバーの 行も 消す
        }
        withAnimation(.easeIn(duration: 0.26)) { mark(r, .gone) }
    }

    /// F-D-08:断るを サーバーが 受けた あと(4秒 もどせる 間の あと)。相手には 知らせない
    private func declined(_ r: Row) {
        withAnimation(.easeIn(duration: 0.26)) { mark(r, .gone) }
        onChanged()
    }

    private func mark(_ r: Row, _ s: Row.State) {
        if let i = rows.firstIndex(where: { $0.id == r.id }) { rows[i].state = s }
        if s == .done { burst = r.id; DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { burst = nil } }
    }

    private func finish(_ r: Row, text: String, kind: String, other: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.easeOut(duration: 0.3)) {
                mark(r, .gone)
                past.insert(Past(text: text, kind: kind, otherID: other, name: r.title, date: Date()), at: 0)
                savePast()
            }
        }
    }

    /// ライムの 点が 7つ はじける
    private struct Dots: View {
        @State private var go = false
        var body: some View {
            ZStack {
                ForEach(0..<7, id: \.self) { i in
                    let a = Double(i) / 7 * 2 * .pi
                    Circle().fill(LTColor.lime).frame(width: 6, height: 6)
                        .offset(x: go ? cos(a) * 34 : 0, y: go ? sin(a) * 34 : 0).opacity(go ? 0 : 1)
                }
            }.onAppear { withAnimation(.easeOut(duration: 0.6)) { go = true } }.allowsHitTesting(false)
        }
    }
}

// MARK: - F-D-02:Trip の 招待は 入れた あとで「参加しました」

/// お知らせの Trip の 行は、入る 画面(JoinFlowView)で 本当に 入れた あと(`.groupJoined`)に はじめて 履歴に「『名前』に参加しました」を のこす。
/// 入らなかった(やめた・失敗した)時は 何も のこさず、カードも 招待の まま(もう一度 お知らせから 入れる)。
/// もう 入って いた(`.groupJoinAlreadyMember`)時は カードを 参加ずみに して お知らせと ベルの 数から 消す だけ(「参加しました」は 書かない)
@MainActor
enum InboxTripJoinV108 {
    /// 招待カードに 入る ための リンクが ない 時の 1行(DESIGN_SPEC 7.5「使えないリンク」)
    static let unusableText = String(localized: "このリンクは使えません")

    private(set) static var pending: [URL: String?] = [:]      // 入る 画面へ わたした 招待(リンク → カードの id)
    private static var observers: [NSObjectProtocol] = []

    /// 入る 画面へ わたす 前に おぼえる
    static func expect(_ url: URL, cardID: String?) {
        pending[url] = .some(cardID)
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .groupJoined, object: nil, queue: .main) { note in
            let url = note.userInfo?["shareURL"] as? URL
            let name = note.userInfo?["name"] as? String ?? ""
            MainActor.assumeIsolated { _ = joined(url: url, name: name) }
        })
        observers.append(center.addObserver(forName: .groupJoinAlreadyMember, object: nil, queue: .main) { note in
            let url = note.userInfo?["shareURL"] as? URL
            MainActor.assumeIsolated { _ = alreadyMember(url: url) }
        })
    }

    /// 入れた 時(`.groupJoined`)。わたして いた 招待なら 履歴に 1行 + カードを 参加ずみに。返り値:のこしたか
    @discardableResult
    static func joined(url: URL?, name: String, defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        guard let url, let entry = pending.removeValue(forKey: url) else { return false }
        if let id = entry { InviteCardStore.set(.accepted, for: id, defaults: defaults) }
        InboxV108View.appendPast(.init(text: joinedText(name), kind: "trip", otherID: "", name: name, date: now), defaults: defaults)
        return true
    }

    /// 入る 画面で「もう 入っています」だった 時。わたして いた 招待なら カードを 参加ずみに(お知らせと ベルの 数から 消える)。
    /// 今 入った わけでは ない ので 履歴に「参加しました」は 書かない。返り値:かたづけたか
    @discardableResult
    static func alreadyMember(url: URL?, defaults: UserDefaults = .standard) -> Bool {
        guard let url, let entry = pending.removeValue(forKey: url) else { return false }
        if let id = entry { InviteCardStore.set(.accepted, for: id, defaults: defaults) }
        return true
    }

    static func joinedText(_ name: String) -> String { name.isEmpty ? String(localized: "Tripに参加しました") : String(localized: "『\(name)』に参加しました") }

    #if DEBUG
    static func resetForTesting() { pending = [:] }
    #endif
}

// MARK: - 段階82:お知らせの 大きさ ・ 顔

/// お知らせ(アクティビティ)の 大きさ。2026-12-12:BeReal 型(顔 64 ・ 行の 間を ひろく ・ 線 なし)。テストで 見る
@MainActor
enum InboxRulesS82 {
    static let topButton: CGFloat = HomeV134Rules.topBarButton
    static let avatar: CGFloat = 64
    /// S118H:BeReal の 字(名前 14 semibold ・ 本文 15 ふつう ・ 時刻 13 ・ 区切り 16 太字)
    static let nameSize: CGFloat = LTText.name.size
    static let subSize: CGFloat = LTText.body.size
    static let timeSize: CGFloat = LTText.caption.size
    /// アクティビティの 文(名前は 太く ・ のこりは ふつう)
    static let textSize: CGFloat = LTText.body.size
    static let sectionSize: CGFloat = LTText.segment.size
    static let rowHeight: CGFloat = 76
    /// 行と 行の 間(線は 引かない)
    static let rowGap: CGFloat = 8

    /// ベルの 数 = 申請 + Trip の 招待 + まだ 読んで いない 1対1(1人 = 1)
    nonisolated static func badgeCount(requests: Int, tripInvites: Int, unreadChats: Int) -> Int { max(0, requests) + max(0, tripInvites) + max(0, unreadChats) }

    /// 手元に ある 顔(人の 置き場 → 写真の キャッシュの メモリ)。ディスク ・ 通信は loadAvatar
    static func cachedAvatar(_ uid: String) -> UIImage? {
        if let a = PeopleStoreV147.shared.person(uid)?.avatar { return a }
        guard let p = rosterPerson(uid), p.avatarUrl != nil else { return nil }
        return FeedImageCache.memory(FriendFeedStore.avatarKey(p))
    }

    /// サーバーの 友だち一覧 ・ 申請 に ある その 人(アイコンの URL)
    static func rosterPerson(_ uid: String) -> RosterCache.Person? {
        guard let r = FriendFeedStore.shared.roster else { return nil }
        return r.friends.first { $0.uid == uid } ?? r.requests.first { $0.person.uid == uid }?.person
    }

    /// 顔を 読む(手元 → ディスク → サーバー)。url = 呼ぶ 側が 知って いる アイコンの URL(1対1 の 一覧)
    static func loadAvatar(uid: String, url: String?) async -> UIImage? {
        if let c = cachedAvatar(uid) { return c }
        let person = rosterPerson(uid) ?? RosterCache.Person(uid: uid, handle: "", name: "", avatarUrl: url)
        let p = url.map { RosterCache.Person(uid: uid, handle: person.handle, name: person.name, avatarUrl: $0) } ?? person
        guard let raw = p.avatarUrl, let u = URL(string: raw) else { return nil }
        return await FeedImageCache.fetch(key: FriendFeedStore.avatarKey(p), url: u)
    }
}

// MARK: - 段階90:お知らせの 頭(題 + ひらく メニュー + ×)

/// 2026-12-12(BeReal 型):題は まんなか(「アクティビティ」)・ 左に もどる ・ 右に メニュー。390pt の 画面で 0.85 より 小さく しない(テストで 幅を 見る)
@MainActor
enum InboxRulesS90 {
    static let titleSize: CGFloat = LTText.title.size      // S118H:BeReal の 見出し(17 太字)
    static let titleMinScale: CGFloat = 0.85
    /// 題の 左右の あき(左右の 丸い ボタンに 重ならない)
    static var titleInset: CGFloat { max(LTGlassExpandRules.hit, LTCircleButton.hitSize, InboxRulesS82.topButton) + 8 }
    /// 題に 使える 幅(左右の 外の あき + 左右の ボタンの 席)
    static func titleRoom(screenWidth: CGFloat) -> CGFloat {
        screenWidth - 2 * (LTSpacing.gutter - 4) - 2 * titleInset
    }
}

// MARK: - 2026-12-12:アクティビティの 顔(1人 = 丸 1つ ・ 2人 以上 = 2つ 重ねる)

/// BeReal の アクティビティと 同じ:1人 = 大きな 丸 ・ 2人 以上 = 左上と 右下に 小さな 丸を 重ねる(外の 大きさは 同じ)
struct ActivityFacesS102: View {
    let faces: [MutualFriendsV152.Face]
    var size: CGFloat = InboxRulesS82.avatar
    /// 2人の 時の 丸の 大きさ(外の 大きさに 対して)
    static let pairScale: CGFloat = 0.72
    var body: some View {
        Group {
            if faces.count >= 2 {
                let s = (size * Self.pairScale).rounded()
                ZStack(alignment: .topLeading) {
                    LTAvatar(name: faces[0].name, id: faces[0].id, image: faces[0].avatar, size: s)
                    LTAvatar(name: faces[1].name, id: faces[1].id, image: faces[1].avatar, size: s)
                        .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 3))
                        .padding(.leading, size - s).padding(.top, size - s)
                }
            } else if let f = faces.first {
                LTAvatar(name: f.name, id: f.id, image: f.avatar, size: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
