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

    private var content: some View {
        VStack(spacing: 0) {
            // F-D-08:頭は Friends と 同じ 形(左に 大きな 題 ・ 右に 丸い ボタン)。段階57:丸は 共通の 部品(LTCircleButton ・ LTCloseButton)
            // 段階90:右上は ガラスの 丸 1つ(LTGlassExpandMenu)+ ×。押すと 下へ［友だちをさがす ・ チャット ・ メモリーズ］が ひらく。題は 同じ 列に もどす
            HStack(spacing: 6) {
                DisplayTitle(text: "Notifications", size: InboxRulesS90.titleSize).lineLimit(1).minimumScaleFactor(InboxRulesS90.titleMinScale)
                Spacer(minLength: 8)
                LTGlassExpandMenu(items: [
                    .init(id: "find", systemImage: "person.badge.plus", label: LTCopy.s87ChatEmptyFind) { onOpenFriends() },
                    .init(id: "chats", systemImage: "bubble.left", label: LTCopy.s87ChatTitle, dot: DirectMessageInbox.shared.unreadCount > 0 || injectedChats?.isEmpty == false) { showChats = true },
                    .init(id: "memories", systemImage: "calendar", label: LTCopy.s87MemoriesOpen) { showMemories = true },
                ], expanded: $menuOpen)
                LTCloseButton(size: InboxRulesS82.topButton) { dismiss() }
                    .accessibilityIdentifier("inbox.close")
            }
            .padding(.leading, LTSpacing.gutter).padding(.trailing, LTSpacing.gutter - 4).padding(.top, 8)
            .zIndex(2)                                             // 段階90:ひらいた 帯は 下の 一覧の 上に 重なる
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if !loading, loadFailed { LoadFailedBarV170 { Task { await load() } } }
                    if loading { LoadingSkeletonV171(rows: 3, onRetry: { Task { await load() } }).padding(.top, 8) }     // 段階20(F-G-11):形の 見本 ・ 5秒で［もう一度］
                    else if LoadStateRulesV170.showsEmpty(isEmpty: friendRows.isEmpty && tripRows.isEmpty && !hasPast && newFollowers.isEmpty && chats.isEmpty, failed: loadFailed) { empty }
                    if !loading, !chats.isEmpty {                            // 段階82:まだ 読んで いない 1対1(1人 1行 ・ 押すと その チャット)
                        sectionTitle(LTCopy.s82InboxMessages)
                        ForEach(chats, id: \.uid) { c in chatRow(c) }
                    }
                    if !friendRows.isEmpty {
                        sectionTitle(LTCopy.friendRequests)
                        ForEach(friendRows) { r in row(r, primary: r.id == limeFriendRowID).id(r.id).transition(.opacity) }
                    }
                    // 段階57:通知の 許可は 申請の 下に 細い 帯 1本(申請より 上に 大きく 出さない)
                    if let card = InboxRulesV136.permissionCard(perm) { permissionBand(card).padding(.top, 10) }
                    if !newFollowers.isEmpty {                                   // 段階47:フォローされました(押すと プロフィール)
                        sectionTitle(LTCopy.publicFollowers)
                        ForEach(newFollowers) { f in
                            NewFollowerRowS47(person: f) {
                                PeopleStoreV147.shared.upsert(PersonV147(id: f.uid, name: f.displayName, handle: f.handle, relation: .none))
                                profileID = f.uid
                            }
                        }
                    }
                    if !tripRows.isEmpty {
                        sectionTitle(LTCopy.s57InboxTrips)
                        ForEach(tripRows) { r in row(r, primary: r.id == limeTripRowID).transition(.opacity) }
                    }
                    ForEach(InboxRulesV136.Bucket.allCases, id: \.self) { b in
                        let items = pastShown.filter { InboxRulesV136.bucket(of: $0.date, now: Date()) == b }
                        if !items.isEmpty {
                            sectionTitle(b.title)
                            ForEach(items) { p in pastRow(p) }
                        }
                    }
                }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 40)
                .environment(\.personRowMetrics, .inbox)                    // 段階82:お知らせの 字は 大きく
            }
            // 段階78:引っぱって 申請 ・ Trip の 招待を 読みなおす(Home の 数の 丸も そろえる)
            .ltRefreshable({ await load(); onChanged() })
            .onChange(of: highlightID) { _, id in        // F-F-09:通知の 相手の 行へ
                guard let id else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: .center) } }
            }
            }
            // 段階90:メニューが ひらいて いる 間は 一覧に うすい 幕(不透明度 だけ ・ ぼかさない)。押すと とじる
            .overlay { menuScrim }
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .task { perm = await NotifPermission.current(); await load() }
        #if DEBUG
        .task {   // 段階90:`-debugInboxMenuOpen auto` = 1.5秒 あとに ひらく(動きの 見本どり 用)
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
    private var tripRows: [Row] { rows.filter { $0.kind == .trip && $0.state != .gone } }
    /// 段階57 の レビュー(きまり③ ライムは 1かたまりに 1つ):申請 ・ Trip の 招待 それぞれ、まだ 済んで いない いちばん 上の 行 だけ ライム
    private var limeFriendRowID: String? { PersonRowRules.limeID(friendRows.filter { $0.state != .done }.map(\.id)) }
    private var limeTripRowID: String? { PersonRowRules.limeID(tripRows.filter { $0.state != .done }.map(\.id)) }
    private var pastShown: [Past] { (injectedPast ?? past).filter { InboxRulesV136.bucket(of: $0.date, now: Date()) != nil } }
    /// 段階82:まだ 読んで いない 1対1(相手 ごと ・ 新しい 順)
    private var chats: [DirectMessageInbox.Conversation] { injectedChats ?? DirectMessageInbox.shared.unreadConversations }
    private var hasPast: Bool { !pastShown.isEmpty }

    private func sectionTitle(_ t: String) -> some View {
        Text(t).font(LTFont.ui(InboxRulesS82.sectionSize, weight: .heavy)).tracking(0.6).foregroundStyle(LTColor.ink2)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: 段階82:顔 ・ メッセージの 行

    private func avatar(_ uid: String) -> UIImage? { avatars[uid] ?? InboxRulesS82.cachedAvatar(uid) }

    /// 左の 顔(押すと その 人の プロフィール ・ 押せる 所 = 顔の 大きさ 54 ≥ 44)
    private func avatarButton(uid: String, name: String) -> some View {
        Button { openProfile(uid: uid, name: name) } label: {
            LTAvatar(name: name, id: uid, image: avatar(uid), size: InboxRulesS82.avatar)
                .frame(minWidth: LTSpacing.minTap, minHeight: LTSpacing.minTap).contentShape(Circle())
        }
        .buttonStyle(.lt(.button))
        .accessibilityLabel(LTCopy.s82InboxProfileA11y(name: name))
        .accessibilityIdentifier("inbox.avatar")
    }

    private func openProfile(uid: String, name: String) {
        guard !uid.isEmpty else { return }
        if PeopleStoreV147.shared.person(uid) == nil {                   // 名前 ・ 顔を 先に 入れて おく(読みこみ中も 名前が 出る)
            PeopleStoreV147.shared.upsert(PersonV147(id: uid, name: name, avatar: avatar(uid), relation: FriendFeedStore.shared.roster?.friends.contains { $0.uid == uid } == true ? .friend : .none))
        }
        profileID = uid
    }

    /// まだ 読んで いない 1対1 の 行:顔(→ プロフィール)・ 名前 ・ 最後の 1行 ・ 時刻。行を 押すと その 人との チャット
    private func chatRow(_ c: DirectMessageInbox.Conversation) -> some View {
        let name = (c.name ?? "").isEmpty ? DirectMessages.name(of: c.uid) : c.name!
        return HStack(spacing: LTSpacing.m) {
            avatarButton(uid: c.uid, name: name)
            Button {
                LTHaptics.play(.tap)
                dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onOpenChat(c.uid, name) }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(LTFont.ui(InboxRulesS82.nameSize, weight: .heavy)).foregroundStyle(LTColor.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text(c.previewText).font(LTFont.ui(InboxRulesS82.subSize, weight: .bold)).foregroundStyle(LTColor.ink2)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let at = DirectMessages.date(c.lastAt) {
                        Text(PersonRowRules.ago(at)).font(LTFont.ui(InboxRulesS82.timeSize, weight: .bold)).foregroundStyle(LTColor.ink2)
                            .lineLimit(1).fixedSize()
                    }
                    Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: InboxRulesS82.rowHeight).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.button, haptic: nil))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([LTCopy.s82InboxChatA11y(name: name), c.previewText].filter { !$0.isEmpty }.joined(separator: LTCopy.s54Sep))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("inbox.chat")
        }
        .frame(minHeight: InboxRulesS82.rowHeight)
    }

    /// 段階57:許可の 細い 帯(ベル + 1行 + 字の ボタン)。断った 直後は 直す 道の 1行
    private func permissionBand(_ c: InboxRulesV136.PermissionCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: LTSpacing.m) {
                Image(systemName: InboxRulesV136.bandSymbol(c)).font(LTFont.fixed(15, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .accessibilityHidden(true)
                Text(InboxRulesV136.bandText(c)).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button { permissionTapped(c.action) } label: {
                    Text(c.button).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).fixedSize()
                        .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.button, haptic: nil))
            }
            if permDenied, c.action == .openSettings {
                Text(LTCopy.notifDeniedHint).font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
        }
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 2)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

    /// 段階57:空は 共通の 部品(点線の 枠 + 1行)。ここに 来る 物を 1行で
    private var empty: some View {
        LTEmpty(text: InboxRulesV136.emptyTitle, systemImage: "bell") {
            Text(InboxRulesV136.comingLines.joined(separator: LTCopy.s54Sep)).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
        }
        .padding(.top, 24)
    }

    private func openProfile(of r: Row) {
        guard let q = r.request, !approving.contains(r.id) else { return }      // 承認の 返事を 待つ 間は ひらかない(2つめの 承認を 送らない)
        PeopleStoreV147.shared.upsert(PersonV147(id: q.fromUserID, name: r.title, handle: q.fromUsername.isEmpty ? nil : q.fromUsername, relation: .incoming))
        LTHaptics.play(.tap); profileID = q.fromUserID
    }

    @ViewBuilder private func row(_ r: Row, primary: Bool) -> some View {
        let done = r.state == .done
        Group {
            if r.kind == .friend, let req = r.request {
                // F-D-08:申請の 行は 1つの 部品(Friends シートと 同じ 並び ・［断る］は 4秒 もどせる)。F-D-15:共通の 友だちの 顔
                FriendRequestRowV170(id: req.fromUserID, name: r.title, handle: r.handle, sub: r.sub, avatar: avatar(req.fromUserID),      // 段階82:本物の 顔
                                     mutual: req.mutual.map(MutualFriendsV152.Face.from), avatarSize: InboxRulesS82.avatar, done: done,
                                     approve: { await FriendRequests.respond(to: req, accept: true, myName: myName) },
                                     onApproved: { approved(r) },
                                     decline: { await FriendRequests.respond(to: req, accept: false, myName: myName) },
                                     onDeclined: { declined(r) },
                                     onOpenProfile: { openProfile(of: r) },
                                     onBusyChange: { setApproving(r.id, $0) }, primary: primary)
            } else {
                tripRow(r, done: done, primary: primary)
            }
        }
        // 段階57:行は 地を ぬらない(Friends と 同じ 人の 行)。通知から 来た ・ リンクの 行 ・ 済んだ 行 だけ うすい 面(ライムの ふちは やめた)
        .padding(.horizontal, (done || r.pinned || r.id == highlightID) ? 10 : 0).padding(.vertical, 2)
        .background { if done || r.pinned || r.id == highlightID { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(LTColor.surface2).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1)) } }
        .overlay(alignment: .trailing) { if burst == r.id { Dots().padding(.trailing, 30) } }
        .animation(LTMotion.card, value: done)
    }

    /// Trip の 招待の 行(字と 色は LTFont ・ LTColor)。段階57:絵は Trip の 名前から 決まる 色(人の 丸と 同じ 決め方)+ 鞄 ・ ライムは［参加］1つ
    private func tripRow(_ r: Row, done: Bool, primary: Bool) -> some View {
        let kind = PersonRowRules.actionKind(isFirst: primary)
        return HStack(spacing: LTSpacing.m) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LTAvatarRules.color(for: r.card?.groupName ?? r.title))
                .frame(width: InboxRulesS82.avatar, height: InboxRulesS82.avatar)
                .overlay { Image(systemName: "suitcase.fill").font(LTFont.fixed(20, weight: .bold)).foregroundStyle(LTColor.ink) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(r.title).font(LTFont.ui(InboxRulesS82.nameSize, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
                Text(done ? LTCopy.s57InboxJoined : r.sub).font(LTFont.ui(InboxRulesS82.subSize, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if done {
                Image(systemName: "checkmark").font(LTFont.fixed(15, weight: .black)).foregroundStyle(LTColor.ink).frame(width: 40, height: 40).background(LTColor.surface3, in: Circle())
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                Button { dismissRow(r) } label: { Image(systemName: "xmark").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink2).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.lt(.icon, haptic: nil))
                    .accessibilityLabel("消す")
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
            }
        }
        .frame(minHeight: InboxRulesS82.rowHeight)
    }

    /// 前の 知らせの 文は、出す 時に いまの 言語で 作りなおす(のこした 文は 作った 時の 言語の まま)
    static func pastText(_ p: Past) -> String {
        guard !p.name.isEmpty else { return p.text }
        switch p.kind {
        case "friend": return String(localized: "\(p.name)と友だちになりました")
        case "trip": return InboxTripJoinV108.joinedText(p.name)
        default: return p.text
        }
    }

    /// 段階82:履歴の 行。友だちの 行は 本物の 顔(押すと プロフィール)・ 字は 大きく(16 + 経った 時間 15)
    private func pastRow(_ p: Past) -> some View {
        HStack(spacing: LTSpacing.m) {
            if p.kind == "friend", !p.otherID.isEmpty {
                avatarButton(uid: p.otherID, name: p.name)
            } else {
                Image(systemName: p.kind == "friend" ? "person.fill" : "suitcase.fill").font(LTFont.fixed(20, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .frame(width: InboxRulesS82.avatar, height: InboxRulesS82.avatar).background(LTColor.surface3, in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.pastText(p)).font(LTFont.ui(InboxRulesS82.pastSize, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                Text(PersonRowRules.ago(p.date)).font(LTFont.ui(InboxRulesS82.subSize, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if p.kind == "friend", DirectMessages.canChat(with: p.otherID) {      // 段階81:今も 相互の 友だち の 人 だけ 吹き出し(1対1)
                Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onOpenChat(p.otherID, p.name) } } label: { Image(systemName: "bubble.left").font(LTFont.fixed(17, weight: .semibold)).foregroundStyle(LTColor.ink).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(LTCopy.s81DmEntryA11y(name: p.name))
            }
        }
        .frame(minHeight: InboxRulesS82.rowHeight)
        .accessibilityIdentifier("inbox.past")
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
                linkRow = Row(id: "l-" + token, kind: .trip, title: name, sub: from + String(localized: "参加のまえにたしかめてください"), linkURL: url, pinned: true)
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
        let urls = Dictionary(chats.compactMap { c in c.avatarUrl.map { (c.uid, $0) } }, uniquingKeysWith: { a, _ in a })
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
        finish(r, text: String(localized: "\(r.title)と友だちになりました"), kind: "friend", other: r.request?.fromUserID ?? "")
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

/// お知らせの 大きさ(字を 大きく ・ 顔 54 ・ 上の 丸は Home の バーと 同じ)。テストで 見る
@MainActor
enum InboxRulesS82 {
    static let topButton: CGFloat = HomeV134Rules.topBarButton
    static let avatar: CGFloat = 54
    static let nameSize: CGFloat = 17
    static let subSize: CGFloat = 15
    static let timeSize: CGFloat = 14
    static let pastSize: CGFloat = 16
    static let sectionSize: CGFloat = 15
    static let rowHeight: CGFloat = 72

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

/// 題は メニュー ・ × と 同じ 列。390pt の 画面で 0.85 より 小さく しない(テストで 幅を 見る)
@MainActor
enum InboxRulesS90 {
    static let titleSize: CGFloat = 40
    static let titleMinScale: CGFloat = 0.85
    /// 題に 使える 幅(左の あき + 右の あき + 間 + メニューの 丸 + ×)
    static func titleRoom(screenWidth: CGFloat) -> CGFloat {
        screenWidth - LTSpacing.gutter - (LTSpacing.gutter - 4) - 8 - 6 * 2 - LTGlassExpandRules.hit - max(LTCircleButton.hitSize, InboxRulesS82.topButton)
    }
}
