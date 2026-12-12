import SwiftUI
import SwiftData

// P12-B(v68):Friends 画面(BeReal 型の 黒い 一覧)。見本:F01〜F04。
// データ ・ 申請 ・ チャット ・ ブロック ・ 通報の しくみは 今までの まま(`FriendRequests` `DirectMessageView` `ModerationService`)。
// Friendの 数は どこにも 出さない。キャラクターは 使わない。

extension Notification.Name { static let friendsSearchFocus = Notification.Name("friendsSearchFocus") }

/// 段階51:Friends の 一覧の 決まり(友だちの 数を 出さない)。段階81:DM は 相互の 友だち だけ(行の 吹き出し ・ 長押しの メニュー)
enum FriendsV68Rules {
    /// 検索の 関係 → プロフィールの 関係(友だちで なくても ひらける)
    static func personRelation(_ k: SearchRelationV165.Kind) -> RelationV147 {
        switch k { case .friend: .friend; case .requested: .requested; case .incoming: .incoming; case .add: .none }
    }
    /// 「あや、れなが撮った」。名前は 2人まで、3人目からは「ほか」(数は 出さない ・ LOCKED 3)。だれも いない 時は nil
    static func tookLine(names: [String]) -> String? {
        let n = names.map { $0.isEmpty ? LTCopy.wordFriend : $0 }
        guard !n.isEmpty else { return nil }
        return LTCopy.s51FriendsTook(names: n.prefix(2).joined(separator: "、") + (n.count > 2 ? String(localized: "ほか") : ""))
    }

    /// 行の 右の 吹き出し ・ 長押しの［メッセージ］(DM の 入口)を 出すか:DM が 使えて、サーバーの 友だち(相互)の 人 だけ。
    /// 行を 押すと いつも プロフィール(段階57)。プロフィールにも［メッセージ］が ある
    static func showsChatButton(uid: String, friendUIDs: Set<String>, dmEnabled: Bool = DirectMessages.isEnabled) -> Bool {
        DirectMessages.canChat(with: uid, isFriend: friendUIDs.contains(uid), enabled: dmEnabled)
    }
    /// 段階57:上の 入口は 2つ(さがす ・ 自分の QR)。QR を 読むのは 自分の QR の 画面から、リンクは 共有シート
    static let entryPoints = ["search", "myQR"]

    // MARK: BeReal 型(2026-12-09):招待の カード ・ おすすめ(申請 → 知り合いかも)・ 友だち

    /// 人の 丸(おすすめ ・ 友だち の 行。BeReal の 大きな 顔)
    static let rowAvatar: CGFloat = 64      // BeReal の 行(2026-12-12:56 → 64)
    /// おすすめは はじめ 5人(のこりは［もっと見る］)
    static let recommendedFirst = 5
    static func recommendedCount(total: Int, expanded: Bool) -> Int { expanded ? total : min(total, recommendedFirst) }
    static func showsMore(total: Int, expanded: Bool) -> Bool { !expanded && total > recommendedFirst }

    /// さがした 結果の 右の ボタン(BeReal 型 ・ 2026-12-12):追加 / 来た リクエスト = 白い［＋ 追加］・ リクエスト済み = 線 ・ 友だち = 灰
    static func searchActionKind(_ rel: SearchRelationV165.Kind) -> PersonRowActionLabel.Kind {
        switch rel { case .friend: .gray; case .requested: .outline; case .add, .incoming: .white }
    }
    /// 知り合いかもの 3行目:共通の 友だちが いる 時 だけ(人の 数は 出さない ・ DESIGN_SPEC 0.4)
    static func suggestNote(_ s: FriendSuggestionS73) -> String? {
        FriendSuggestRulesS73.mutualLine(s) ?? (s.mutualCount > 0 ? LTCopy.s74FriendsMutual : nil)          // S110:名前が 来た 時は「〇〇と友だち」
    }

    /// 申請が 来て いる 人は 知り合いかもに 重ねない(申請の 行が 先)
    static func suggestions(_ items: [FriendSuggestionS73], friends: Set<String>, requesters: Set<String>) -> [FriendSuggestionS73] {
        items.filter { !friends.contains($0.uid) && !requesters.contains($0.uid) }
    }

    /// 一覧 = 呼ぶ 側の 友だち + サーバーの 友だち(API モード ・ 同じ 人は 1人)。
    /// サーバーの 一覧には「今日 撮ったか」が ない ので hasShot は false(行の 下は @ID ・ うその「まだ撮っていない」を 出さない)
    static func merged(base: [HomeFriend], roster: [RosterCache.Person], blocked: Set<String> = []) -> [HomeFriend] {
        var out = base.filter { !$0.isMe && !blocked.contains($0.id) }
        var seen = Set(out.map(\.id))
        for p in roster where !blocked.contains(p.uid) && seen.insert(p.uid).inserted {
            out.append(HomeFriend(id: p.uid, name: p.name.isEmpty ? LTCopy.wordFriend : p.name, avatarData: nil, seed: UUID(), hasShot: false,
                                  city: nil, mosaicTiny: nil, mosaicKey: p.uid, tag: nil, knockOff: false, isMe: false, groupIDs: []))
        }
        return out
    }

    /// プロフィールの［友だち］から ひらく 時の もと(手元の 人の 置き場 ・ 写真は 縮めて 1回 だけ)
    static func fromPeople(_ people: [PersonV147]) -> [HomeFriend] {
        people.map { p in
            HomeFriend(id: p.id, name: p.name, avatarData: p.avatar?.jpegData(compressionQuality: 0.8), seed: UUID(), hasShot: false,
                       city: nil, mosaicTiny: nil, mosaicKey: p.id, tag: nil, knockOff: false, isMe: false, groupIDs: [])
        }
    }
}

/// おすすめの 1行(申請 か 知り合いかも)
enum FriendsRecommendedV74: Identifiable {
    case request(FriendRequests.Request)
    case suggestion(FriendSuggestionS73)
    var id: String {
        switch self {
        case .request(let r): "r_" + r.id
        case .suggestion(let s): "s_" + s.uid
        }
    }
}

struct FriendsV68View: View {
    let myName: String
    var myAvatarData: Data?
    let friends: [HomeFriend]
    let groups: [LaterGroup]
    let onClose: () -> Void
    /// 長押しの「Tripに誘う」(nil = その 行を 出さない ・ プロフィールから ひらいた 時など)
    var onOpenInviteToGroup: (() -> Void)? = nil
    /// friends の hasShot が 本当の「今日 撮った」か(プロフィールから ひらく 時は false → 行の 下は @ID)
    var knowsShots = true
    /// DEBUG の 見本どり 用(本番は nil ・ CloudKit から とる)
    var injectedRequests: [FriendRequests.Request]? = nil
    /// DEBUG の 見本どり 用:この @ID を 入れて「検索」を 押した 所から はじめる(本番は nil)
    var debugSearchSeed: String? = nil
    /// DEBUG の 見本:相互の 友だちと して あつかう 人(本番は nil = サーバーの 友だち一覧)
    var debugMutualIDs: Set<String>? = nil
    /// DEBUG の 見本どり 用:名前 か @ID の 検索の 結果(通信 しない ・ 本番は nil)
    var debugSearchHits: [UserDirectoryService.Hit]? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @State private var appeared = false
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var incoming: [FriendRequests.Request] = []
    @State private var requestsFailed = false             // F-G-04:申請を 読めなかった(incoming は 前に 読めた 分)
    @State private var contactsLink: String?              // 連絡先から 招待(v144 F6 A)の シートに 入れる リンク
    @State private var hidden: Set<String> = []
    @State private var blockedIDs: Set<String> = []
    @State private var showsScan = false
    @State private var showsMyQR = false
    @State private var shareItems: [Any]?
    @State private var acceptedTo: Set<UUID> = []          // v165:検索から 承認した 人
    @State private var linkBusy = false          // v164:リンク(招待 + カード)を 用意している 間
    @State private var chat: HomeFriend?
    @State private var profileID: String?                  // 段階57:行を 押すと その 人の プロフィール(V147)
    @State private var confirmingBlock: HomeFriend?
    @State private var reportingFriend: HomeFriend?
    @State private var toastCenter = LTToastCenter()          // F-G-08:知らせは 1つの 部品(LTToast)
    @Query private var profiles: [UserProfile]
    @State private var search = FriendSearchV170.State()     // F-D-06:検索欄の 状態
    @State private var searchTask: Task<Void, Never>?
    @State private var sentTo: Set<UUID> = []
    @State private var busyIDs: Set<UUID> = []                  // F-D-06:送っている 間は 押せない
    @State private var showsHandle = false
    @ObservedObject private var suggest = FriendSuggestStoreS73.shared      // 知り合いかも(0人なら 何も 出さない)
    @ObservedObject private var feed = FriendFeedStore.shared                // API モードの 友だちの 一覧(サーバー)
    @State private var showsAllRecommended = false
    @State private var showsChats = false                     // 段階87:右上の 吹き出し → チャットの 一覧
    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var myRecordName: String { CloudKitManager.current?.currentUserRecordName ?? "" }
    private var roster: [RosterCache.Person] { SocialBackend.isAPI ? feed.roster?.friends ?? [] : [] }
    /// 段階81:サーバーの 友だち(相互)。DM の 入口は この 人 だけ
    private var mutualIDs: Set<String> { debugMutualIDs ?? Set(roster.map(\.uid)) }
    private var list: [HomeFriend] { FriendsV68Rules.merged(base: friends, roster: roster, blocked: blockedIDs) }
    /// 「今日撮った / まだ」を 言える 人(呼ぶ 側の 一覧で、knowsShots の 時 だけ)
    private var shotKnownIDs: Set<String> { knowsShots ? Set(friends.map(\.id)) : [] }
    private var shown: [HomeFriend] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let base = q.isEmpty ? list : list.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.id.localizedCaseInsensitiveContains(q) }
        return base.sorted { ($0.hasShot ? 0 : 1) < ($1.hasShot ? 0 : 1) }
    }
    private var requests: [FriendRequests.Request] { incoming.filter { !hidden.contains($0.id) } }
    private var empty: Bool { list.isEmpty }
    private var on: Bool { appeared || reduceMotion }

    var body: some View {
        scroller
        .task { blockedIDs = Set(((try? modelContext.fetch(FetchDescriptor<BlockedUser>())) ?? []).map(\.blockedCloudKitUserRecordName)) }
        .task { await reloadRequests() }
        .task { await suggest.refresh(force: true) }
        .task { await DirectMessageInbox.shared.refresh() }                 // 段階81:まだ 読んで いない 1対1(吹き出しの 点)
        // 段階57:開いた だけでは 鳴らさない(押した 側の 1回 だけ ・ スクロールでも 鳴らさない)
        .onAppear { guard !appeared else { return }; withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) { appeared = true } }
        .fullScreenCover(isPresented: $showsMyQR) { SelfQRChekiHost(onScan: { showsMyQR = false; LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showsScan = true } }, onClose: { showsMyQR = false; NotifAskCenter.inviteSent() }) }   // F-A-12 ・ F-A-10
        .onReceive(NotificationCenter.default.publisher(for: .friendsSearchFocus)) { _ in searching = true }
        .fullScreenCover(isPresented: $showsScan) { FriendQRScanView(myName: myName, friendCount: list.count, friendIDs: Set(list.map(\.id)), myUsername: me?.username ?? "", onSearchID: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { searching = true } }) }
        .task {
            guard let seed = debugSearchSeed, !seed.isEmpty else { return }
            query = seed; submitSearch()
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { done in shareItems = nil; if done { LTHaptics.play(.success); NotifAskCenter.inviteSent() } }.presentationDetents([.medium, .large])
        }
        .sheet(item: Binding(get: { DirectMessages.isEnabled ? chat : nil }, set: { chat = $0 })) { f in DirectMessageView(friendID: f.id, friendName: f.name, friendAvatar: V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 160)) }
        .friendProfileCoverV147(id: $profileID)
        .sheet(isPresented: $showsHandle) { HandleChangeHost { _ in showsHandle = false } }
        .sheet(isPresented: Binding(get: { contactsLink != nil }, set: { if !$0 { contactsLink = nil } })) { contactsSheet }
        .confirmationDialog(LTCopy.s51DmBlockTitle(name: confirmingBlock?.name ?? ""), isPresented: Binding(get: { confirmingBlock != nil }, set: { if !$0 { confirmingBlock = nil } }), titleVisibility: .visible) {
            Button(LTCopy.s51DmBlock, role: .destructive) { if let f = confirmingBlock { block(f) } }
            Button(LTCopy.s51DmCancel, role: .cancel) {}
        }
        .sheet(item: $reportingFriend) { f in ReportSheet(targetType: .user, targetID: f.id) }
        .sheet(isPresented: $showsChats) {
            ChatListS87View(onFindFriends: { searching = true }).presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
    }

    /// 一覧(段階78:body の 型チェックを 軽く する ため 分けた)
    private var scroller: some View {
        ScrollView { listContent.padding(.top, LTSpacing.m).padding(.bottom, 60) }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            // 段階78:引っぱって 申請 ・ 知り合いかもを 読みなおす(いつも 付ける:さがし始めで 一覧を 作りなおさない)
            .ltRefreshable(refreshAll)
            // 段階51:もどる ・ 題 ・ 検索欄は 安全な 領域の 下に VStack で 並べる(決めうちの offset を 使わない ・ SE で 上が 空かない)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .background(LTColor.bg.ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .friendActionNoticeHostV165(.aboveBars(12), center: toastCenter)       // F-G-08:Home から ひらく 全画面は 下(下に 押す 物が ない 側 ・ 安全な 領域の 上から 12)。申請 ・ 承認の 失敗も ここ
            .appleReconnectOnFriendsOpen()                      // F-A-14(段階19):つなぎなおしが 要る 人に、ひらいた 時 1回
    }

    private func refreshAll() async {
        await reloadRequests()
        await suggest.refresh(force: true)
    }

    private var listContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSearching { resultsBlock } else {
                inviteCard.rise(on, 0)
                // F-G-04:申請を 読めなかった 時は「ありません」と 言わず、前に 読めた 分の 上に［もう一度］
                if requestsFailed { LoadFailedBarV170 { Task { await reloadRequests() } }.padding(.horizontal, LTSpacing.gutter).padding(.top, 16) }
                if !recommended.isEmpty { recommendBlock.rise(on, 1) }
                if empty {
                    emptyBlock.rise(on, 2)
                } else {
                    friendsBlock.rise(on, 2)
                }
                // v144 F6 A:連絡先から 招待する(説明 → 許可 → 招待)
                Button { openContacts() } label: { ContactsRowV147() }
                    .buttonStyle(PressShrinkStyle()).disabled(linkBusy)
                    .padding(.horizontal, LTSpacing.gutter).padding(.top, 28).rise(on, 3)
            }
        }
    }

    /// 連絡先から 招待の シート(閉じたら この 画面に もどる ・ @ID は 上の 検索欄 ・ QR は 自分の QR)
    private var contactsSheet: some View {
        ContactInviteV144View(link: contactsLink ?? "", onSearchID: { contactsLink = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { searching = true } },
                              onShowQR: { contactsLink = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showsMyQR = true } }) { contactsLink = nil }
            .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
    }

    // MARK: ヘッダー(もどる ・ 題 ・ 検索欄 を 縦に 並べる)

    /// BeReal 型:左に 丸い ×・まんなかに Lattag の ロゴ(題の かわり ・ 読み上げは「Friends」)・その下に 検索欄
    private var topBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 24).foregroundStyle(LTColor.ink)
                    .accessibilityLabel("Friends").accessibilityAddTraits(.isHeader)
                HStack(spacing: 0) {
                    LTCloseButton { onClose() }.accessibilityIdentifier("friends.back")
                    Spacer(minLength: 0)
                    // 段階87:右上は チャットの 一覧(ガラスの 丸 ・ 読んで いない 会話が あれば 赤い 点)。左の × と 同じ 高さ
                    if DirectMessages.isEnabled || debugMutualIDs != nil {
                        LTGlassCapsuleIcons(items: [
                            .init(id: "chats", systemImage: "bubble.left", label: LTCopy.s87ChatTitle, dot: DirectMessageInbox.shared.unreadCount > 0) { showsChats = true },
                        ], size: LTSpacing.minTap)
                    }
                }
            }
            .padding(.horizontal, LTSpacing.gutter - 4)
            searchBar.padding(.horizontal, LTSpacing.gutter).accessibilityIdentifier("friends.search")
        }
        .padding(.top, 4).padding(.bottom, 8)
        .background(LTColor.bg.ignoresSafeArea(edges: .top))
    }

    // MARK: 今日の 一行

    /// 段階51:人数は 出さない。顔の 重ね(3つまで)+「あや、れなが撮った」(2人まで + ほか)。右は 9:00 の 1文の 短い 形
    private var todayLine: some View {
        let took = list.filter(\.hasShot)
        return HStack(spacing: 10) {
            if !took.isEmpty {
                HStack(spacing: -8) {
                    ForEach(Array(took.prefix(3)), id: \.id) { f in
                        LTAvatar(name: f.name, id: f.id, image: avatarImage(f), size: 26).overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 2))
                    }
                }
            }
            Text(FriendsV68Rules.tookLine(names: took.map(\.name)) ?? LTCopy.s57FriendsNoneToday)
                .font(LTFont.ui(13.5, weight: .heavy)).foregroundStyle(took.isEmpty ? LTColor.ink2 : LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(LTCopy.s54RuleShort).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
        }
        .padding(.horizontal, LTSpacing.l).frame(minHeight: 26)
        .accessibilityElement(children: .combine)
    }

    // MARK: さがす(上に はりつく 検索欄)

    private var searchBar: some View {
        HStack(spacing: LTSpacing.m) {
            Image(systemName: "magnifyingglass").font(LTFont.fixed(16, weight: .bold)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            TextField("", text: $query, prompt: Text(FriendSearchV170.placeholder).foregroundColor(LTColor.ink2))
                .font(LTFont.ui(16, weight: .semibold)).foregroundStyle(LTColor.ink).tint(LTColor.ink).focused($searching).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { submitSearch() }                                    // 「検索」は すぐ さがす
                .onChange(of: query) { _, v in queryChanged(v) }                // 質問28 = B:打つ 間は 0.3秒 止まったら さがす(名前 か @ID)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(LTColor.ink2).frame(width: 44, height: 44) }
                    .buttonStyle(.lt(.icon)).accessibilityLabel(LTCopy.actionClose)
            }
        }
        .padding(.leading, 18).padding(.trailing, query.isEmpty ? 18 : 4).frame(height: 52)
        .background(LTColor.surface2, in: Capsule())
        .overlay(Capsule().strokeBorder(searching ? LTColor.hairline2 : LTColor.hairline, lineWidth: 1))
        .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: searching)
    }

    // MARK: 招待の カード(BeReal の「Invite friends」・ 入口 2つの 1つ = 自分の QR)

    /// 自分の 顔 + 「Lattagに友だちを招待」+ @ID。カードを 押すと リンクを 送る(共有シート)・ 右に 自分の QR と 送る。
    /// ID が 空なら［IDを決める］。長押しで ID の コピー ・ 変える(前の 紙の カードの メニューと 同じ 中身)
    private var inviteCard: some View {
        let handle = me?.username ?? ""
        return HStack(spacing: 2) {
            Group {
                if handle.isEmpty {
                    Button { showsHandle = true } label: { inviteColumn(handle: handle) }
                        .buttonStyle(.lt(.button))
                        .accessibilityElement(children: .ignore).accessibilityLabel(LTCopy.s57FriendsSetID).accessibilityAddTraits(.isButton)
                } else {
                    Button { shareMyLink() } label: { inviteColumn(handle: handle) }
                        .buttonStyle(.lt(.button))
                        .disabled(linkBusy)
                        .contextMenu {
                            Button { copyID(handle) } label: { Label(LTCopy.s57FriendsCopyID, systemImage: "doc.on.doc") }
                            Button { showsHandle = true } label: { Label(LTCopy.s57FriendsEditID, systemImage: "pencil") }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(LTCopy.s74FriendsInvite)
                        .accessibilityValue("\(LTCopy.s57FriendsMyID) @\(handle)")
                        .accessibilityHint(LTCopy.s57FriendsSendLink)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(named: LTCopy.s57FriendsCopyID) { copyID(handle) }
                        .accessibilityAction(named: LTCopy.s57FriendsEditID) { showsHandle = true }
                }
            }
            .accessibilityIdentifier("friends.myID")
            cardIcon("qrcode", LTCopy.s57FriendsMyQRA11y) { showsMyQR = true }
                .accessibilityIdentifier("friends.qr")
            cardIcon("square.and.arrow.up", LTCopy.s57FriendsSendLink) { shareMyLink() }
                .disabled(linkBusy).opacity(linkBusy ? 0.4 : 1)
                .overlay { if linkBusy { LTSpinner() } }
                .accessibilityIdentifier("friends.share")
        }
        .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 12)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .padding(.horizontal, LTSpacing.gutter)
    }

    /// カードの 字の 列(顔 ・ 招待の 1行 ・ @ID か［IDを決める］)。押せる 所は 列 ぜんぶ(44pt 以上)
    private func inviteColumn(handle: String) -> some View {
        HStack(spacing: LTSpacing.m) {
            LTAvatar(name: myName, id: myRecordName, image: myImage, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(LTCopy.s74FriendsInvite).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7)
                if handle.isEmpty {
                    Text(LTCopy.s57FriendsSetID).font(LTFont.ui(13.5, weight: .bold)).foregroundStyle(LTColor.ink2).underline()
                } else {
                    Text("@\(handle)").font(LTFont.ui(13.5, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: LTSpacing.minTap, alignment: .leading).contentShape(Rectangle())
    }

    /// カードの 右の 字の ない 印(44pt)
    private func cardIcon(_ symbol: String, _ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: symbol).font(LTFont.fixed(18, weight: .semibold)).foregroundStyle(LTColor.ink)
                .frame(width: LTSpacing.minTap, height: LTSpacing.minTap).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.icon))
        .accessibilityLabel(label)
    }

    private var myImage: UIImage? { (me?.profileImageData ?? myAvatarData).flatMap(UIImage.init(data:)) }

    private func copyID(_ handle: String) {
        UIPasteboard.general.string = handle
        LTHaptics.play(.success)
        show(LTCopy.s54ActionCopied, .success)
    }

    // MARK: リンク(共有シート ・ 連絡先も ここから)

    /// v162:API モードは 招待リンク(`/i/<コード>`)を 作って から 共有シートを ひらく。作れなければ メッセージ。
    /// 段階57:前の「連絡先(じゅんび中)」は やめて、共有シート(メッセージ ・ LINE ・ 連絡先の 人)に まとめた
    private func shareMyLink() {
        guard !linkBusy else { return }
        linkBusy = true
        Task { @MainActor in
            defer { linkBusy = false }
            if let it = await FriendRules.shareItemAsync(myName: myName, recordName: myRecordName) { shareItems = [it] }
            else { LTHaptics.play(.warning); show(FriendRules.linkFailedMessage, .error) }
        }
    }

    /// 連絡先から 招待:先に 招待リンクを 用意して から ひらく(作れなければ 知らせて ひらかない ・ 古い リンクには 落とさない)
    private func openContacts() {
        guard !linkBusy else { return }
        LTHaptics.play(.sheet)
        guard SocialBackend.isAPI else { contactsLink = FriendRules.shareLink(recordName: myRecordName).absoluteString; return }
        linkBusy = true
        Task { @MainActor in
            defer { linkBusy = false }
            if let u = await LattagInvite.myLink(timeout: 5) { contactsLink = u.absoluteString }
            else { LTHaptics.play(.warning); show(FriendRules.linkFailedMessage, .error) }
        }
    }

    /// 段階78:0人:さがし方の 短い 案内(1行 + 字と 印の ボタン 2つ = @IDで さがす ・ QRを 読む)。
    /// リンクを 送るのは 上の 招待の カード 1つ(同じ 物を 2回 出さない)。点線の 枠と ライムの ボタンは 置かない
    private var emptyBlock: some View {
        VStack(alignment: .leading, spacing: LTSpacing.m) {
            Text(LTCopy.s78FriendsEmptyGuide).font(LTFont.ui(13.5, weight: .bold)).foregroundStyle(LTColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                guideButton("magnifyingglass", LTCopy.actionSearchByID) { searching = true }
                    .accessibilityIdentifier("friends.empty.search")
                guideButton("qrcode.viewfinder", LTCopy.s78FriendsScanQR) { showsScan = true }
                    .accessibilityIdentifier("friends.empty.scan")
            }
        }
        .padding(.horizontal, LTSpacing.gutter).padding(.top, 28)
    }

    /// 案内の ボタン(字 + 印 ・ 灰の カプセル ・ 44pt 以上)。ライムに しない
    private func guideButton(_ symbol: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(LTFont.fixed(15, weight: .bold)).accessibilityHidden(true)
                Text(title).font(LTFont.ui(15, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(LTColor.ink).padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: LTSpacing.minTap + 4)
            .background(LTColor.surface2, in: Capsule())
            .overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button, haptic: .tap))
    }

    // 検索の 結果(F-D-06:打っている 間は 注意だけ ・ さがしている 間は 回転 ・ 終わってから 結果か 理由)
    private var resultsBlock: some View {
        let hits = search.hits
        return VStack(alignment: .leading, spacing: 0) {
            Text(FriendSearchV170.searchNote).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, LTSpacing.l).padding(.top, 2)
            switch search.phase {
            case .idle, .typing:
                EmptyView()
            case .searching:
                LTSpinner().frame(maxWidth: .infinity).padding(.top, 40)
            case .found:
                // 名前 か @ID の 結果(@ID ぴったり → @ID の 前方一致 → 名前 の 順 ・ 最大 20人)。行に @ID が あるので 見出しは 置かない
                ForEach(hits) { h in
                    hitRow(h).padding(.horizontal, LTSpacing.gutter)
                        .transition(.opacity)
                }
            case .notFound:
                // S107:案内の かたまり(題 + 説明 + 灰の カプセル［リンクを送る］)
                HintStateS107(symbol: "person.fill.questionmark", sentence: FriendSearchV170.notFoundText,
                              buttonTitle: LTCopy.s57FriendsSendLink, buttonSymbol: "square.and.arrow.up", action: { shareMyLink() }, buttonID: "friends.search.sendlink")
                    .disabled(linkBusy).padding(.top, 8)
            case .mine:
                HintStateS107(symbol: "person.crop.circle.fill", title: FriendSearchV170.mineTitle).padding(.top, 8)
            case .failed:
                LTErrorRow(title: FriendSearchV170.failedTitle) { submitSearch() }.padding(.horizontal, LTSpacing.gutter).padding(.top, 24)
            case .notID:
                HintStateS107(symbol: "at", sentence: FriendSearchV170.notIDTitle).padding(.top, 8)
            }
        }.animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: hits.map(\.id))
    }

    private func hitRelation(_ h: UserDirectoryService.Hit) -> SearchRelationV165.Kind {
        let p = h.profile
        return SearchRelationV165.kind(relation: p.relation, sent: sentTo.contains(p.id), accepted: acceptedTo.contains(p.id), knownFriend: list.contains { $0.id == p.cloudKitUserRecordName })
    }
    private func hitRow(_ h: UserDirectoryService.Hit) -> some View {
        let p = h.profile
        let rel = hitRelation(h)
        let sentAlready = rel == .requested
        let isFriend = rel == .friend
        let isIncoming = rel == .incoming
        let busy = busyIDs.contains(p.id)
        // 2026-12-12(BeReal 型):追加 ・ 来た リクエストへの 追加 = 白い［＋ 追加］・ リクエスト済み = 線 ・ 友だち = 灰。ライムは 使わない(おすすめの 行と 同じ)
        let kind = FriendsV68Rules.searchActionKind(rel)
        return PersonRow(name: p.name, id: p.cloudKitUserRecordName ?? p.username, image: p.avatarData.flatMap(UIImage.init(data:)),
                         nameText: highlighted(p.name, query), sub: "@" + p.username, avatarSize: FriendsV68Rules.rowAvatar, onTap: { openHitProfile(h, rel) }) {
            Button { if isFriend { openFriend(list.first { $0.id == p.cloudKitUserRecordName }) } else if isIncoming { approve(p) } else { sendRequest(p) } } label: {
                PersonRowActionLabel(title: SearchRelationV165.label(rel), kind: kind, systemImage: kind == .white ? "plus" : nil, busy: busy)
            }
            .buttonStyle(.lt(.button, haptic: nil)).disabled(busy || sentAlready || (isFriend && list.first { $0.id == p.cloudKitUserRecordName } == nil) || (p.cloudKitUserRecordName == nil && !isFriend))
            .accessibilityLabel(busy ? String(localized: "送っています") : SearchRelationV165.label(rel))
        }
        .padding(.top, 6)
    }

    /// 2026-12-10(ユーザーの 依頼):さがした 結果は 友だちで なくても 顔 ・ 名前を 押すと その 人の プロフィール
    private func openHitProfile(_ h: UserDirectoryService.Hit, _ rel: SearchRelationV165.Kind) {
        let p = h.profile
        guard let uid = p.cloudKitUserRecordName, !uid.isEmpty else { return }
        PeopleStoreV147.shared.upsert(PersonV147(id: uid, name: p.name, handle: p.username.isEmpty ? nil : p.username,
                                                 avatar: p.avatarData.flatMap(UIImage.init(data:)), relation: FriendsV68Rules.personRelation(rel)))
        searching = false; profileID = uid
    }

    /// 一致した 部分は 白(のこりは ink2)。ライムは 押せる 物 だけ
    private func highlighted(_ text: String, _ q: String) -> Text {
        let key = q.lowercased().trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, let r = text.lowercased().range(of: key), text.lowercased().distance(from: text.lowercased().startIndex, to: r.lowerBound) == 0 else { return Text(text).foregroundColor(LTColor.ink) }
        let n = key.count
        return Text(String(text.prefix(n))).foregroundColor(LTColor.ink) + Text(String(text.dropFirst(n))).foregroundColor(LTColor.ink2)
    }

    /// 字が 変わった:前の 結果を 消し、0.3秒 止まったら さがす(短すぎる 字は「検索」を 押す まで 待つ)
    private func queryChanged(_ v: String) {
        guard search.edit(v) else { return }
        searchTask?.cancel()
        guard FriendSearchV170.autoSearches(v) else { return }
        searchTask = Task { @MainActor in
            try? await Task.sleep(for: PeopleSearchRules.debounce)
            if Task.isCancelled { return }
            submitSearch()
        }
    }

    /// さがす(0.3秒 止まった 時 ・ キーボードの「検索」・［もう一度］)。返事が 来たら 1回 だけ 読みあげる
    private func submitSearch() {
        searchTask?.cancel()
        guard let gen = search.submit(query) else { return }
        let q = search.text, blocked = blockedIDs, rn = myRecordName, handle = me?.username ?? ""
        #if DEBUG
        if let sample = debugSearchHits {
            let r = FriendSearchV170.debugOutcome(q, sample: sample, myHandle: handle)
            if search.finish(r, generation: gen), let text = FriendSearchV170.announcement(search.phase, hits: search.hits) { AccessibilityNotification.Announcement(text).post() }
            return
        }
        #endif
        searchTask = Task { @MainActor in
            let r = await UserDirectoryService.peopleOutcome(q, blocked: blocked, myRecordName: rn, myHandle: handle)
            if Task.isCancelled { return }
            if search.finish(r, generation: gen), let text = FriendSearchV170.announcement(search.phase, hits: search.hits) {
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }

    /// 段階51:検索の「友だち」を 押した 時。段階57:その 人の プロフィール(DM は プロフィールの［メッセージ］から)
    private func openFriend(_ f: HomeFriend?) {
        guard let f else { return }
        openProfile(f)
    }

    /// 段階81:1対1 を ひらく(相互の 友だち だけ)
    private func openChat(_ f: HomeFriend) {
        guard FriendsV68Rules.showsChatButton(uid: f.id, friendUIDs: mutualIDs) else { openProfile(f); return }
        searching = false
        chat = f
    }

    /// 段階57:行を 押すと 新しい プロフィール(V147)。手元の 名前 ・ 顔を 先に 入れて おく(読みこみ中も 名前が 出る)
    private func openProfile(_ f: HomeFriend) {
        PeopleStoreV147.shared.upsert(PersonV147(id: f.id, name: f.name, avatar: avatarImage(f), relation: .friend))
        searching = false
        profileID = f.id
    }

    /// v165:相手から 申請が 来ている 人を 検索で 見つけた 時の「承認する」
    private func approve(_ p: UserDirectoryService.DirectoryProfile) {
        guard let uid = p.cloudKitUserRecordName, !busyIDs.contains(p.id) else { return }
        Haptics.play(.click)
        busyIDs.insert(p.id)
        Task {
            let ok = await LattagFriends.acceptIncoming(fromUID: uid)
            // F-G-08:成功は ボタンが「友だち」に 変わる ことで 見せる(トーストは 出さない ・ 段階2 の 4か所と 同じ)。失敗は エラーの 知らせ(6秒)
            await MainActor.run { busyIDs.remove(p.id); if ok { acceptedTo.insert(p.id); Haptics.play(.success) } else { Haptics.play(.warn); show(FriendActionV165.failedText, .error) } }
        }
    }

    private func sendRequest(_ p: UserDirectoryService.DirectoryProfile) {
        guard let rn = p.cloudKitUserRecordName, !busyIDs.contains(p.id) else { return }
        Haptics.play(.click)
        busyIDs.insert(p.id)
        Task {
            let o = await FriendRequests.sendOutcome(to: rn, toName: p.name, myName: myName, myUsername: me?.username ?? "")
            // F-G-08:成功は ボタンが「申請中」(おたがいに 申請 → すぐ「友だち」)に 変わる ことで 見せる(トーストは 出さない)。失敗は エラーの 知らせ(6秒)
            await MainActor.run {
                busyIDs.remove(p.id)
                switch o {
                case .friends?: acceptedTo.insert(p.id); LTHaptics.play(.friend)
                case .requested?: sentTo.insert(p.id); Haptics.play(.success)
                case nil: Haptics.play(.warn); show(FriendActionV165.failedText, .error)
                }
            }
        }
    }

    // MARK: 申請

    /// お知らせと 同じ 小さな 見出し(段階57:セリフの 大きな 見出しを やめた)
    private func sectionLabel(_ t: String, dot: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(t).font(LTFont.ui(12, weight: .heavy)).tracking(0.8).foregroundStyle(LTColor.ink2)
            if dot { Circle().fill(LTColor.badge).frame(width: 7, height: 7).accessibilityHidden(true) }
        }
        .padding(.horizontal, LTSpacing.l)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: おすすめ(BeReal の RECOMMENDED:来た 申請が 上 → 知り合いかも ・ はじめ 5人 →［もっと見る］)

    /// 申請 → 知り合いかも の 順(同じ 人は 申請の 行 だけ)
    private var recommended: [FriendsRecommendedV74] { requests.map { .request($0) } + suggestions.map { .suggestion($0) } }
    private var recommendedShown: [FriendsRecommendedV74] {
        Array(recommended.prefix(FriendsV68Rules.recommendedCount(total: recommended.count, expanded: showsAllRecommended)))
    }

    /// ライムは 使わない(右の 動きは 白い カプセル 1つ ・ 申請が 来て いる 時は 見出しに 赤い 点)
    private var recommendBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel(LTCopy.s74FriendsRecommended, dot: !requests.isEmpty).padding(.top, 28)
            VStack(spacing: 2) {
                ForEach(recommendedShown) { item in
                    switch item {
                    case .request(let r): requestRow(r)
                    case .suggestion(let s): suggestRow(s)
                    }
                }
            }.padding(.leading, LTSpacing.gutter).padding(.trailing, LTSpacing.gutter - 10).padding(.top, 6)
            if FriendsV68Rules.showsMore(total: recommended.count, expanded: showsAllRecommended) {
                moreButton.frame(maxWidth: .infinity).padding(.top, 8)
            }
        }
        .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: recommended.map(\.id))
        // F-D-02 ・ F-G-08:失敗の 1行は この 画面の 知らせ(ltToastHost の LTToast)
    }

    /// 黒い カプセルの［もっと見る ⌄］(1回 押すと ぜんぶ)
    private var moreButton: some View {
        Button {
            withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { showsAllRecommended = true }
        } label: {
            HStack(spacing: 6) {
                Text(LTCopy.s74FriendsMore).font(LTFont.ui(15, weight: .heavy))
                Image(systemName: "chevron.down").font(LTFont.fixed(12, weight: .bold)).accessibilityHidden(true)
            }
            .foregroundStyle(LTColor.ink).padding(.horizontal, 20).frame(minHeight: 40)
            .background(LTColor.surface3, in: Capsule())
            .overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
            .frame(minHeight: LTSpacing.minTap).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.button, haptic: .tap))
        .accessibilityIdentifier("friends.more")
    }

    /// F-D-08:申請の 行は 1つの 部品(FriendRequestRowV170 の pill:白い［✓ 承認する］+ ×= 断る ・ 4秒 もどせる)。
    /// 2行目 @ID ・ 3行目「申請・2時間前」。F-D-15:共通の 友だちの 顔(数は 出さない)・ 行を 押すと プロフィール
    private func requestRow(_ r: FriendRequests.Request) -> some View {
        let name = r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName
        return FriendRequestRowV170(id: r.fromUserID, name: name, handle: r.fromUsername, sub: LTCopy.friendRequestSub(ago: PersonRowRules.ago(r.createdAt)),
                                    mutual: r.mutual.map(MutualFriendsV152.Face.from), avatarSize: FriendsV68Rules.rowAvatar,
                                    approve: { await FriendRequests.respond(to: r, accept: true, myName: myName) },
                                    onApproved: { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { _ = hidden.insert(r.id) }; Task { await reloadRequests() } },
                                    decline: { await FriendRequests.respond(to: r, accept: false, myName: myName) },
                                    onDeclined: { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { _ = hidden.insert(r.id) } },
                                    onOpenProfile: {
                                        PeopleStoreV147.shared.upsert(PersonV147(id: r.fromUserID, name: name, handle: r.fromUsername.isEmpty ? nil : r.fromUsername, relation: .incoming))
                                        searching = false; profileID = r.fromUserID
                                    }, pill: true)
            .transition(.opacity)
    }

    /// 知り合いかも(友だちの 友だち ・ 2026-12-09)。友だちに なった 人 ・ 申請が 来て いる 人は 出さない(サーバーの 一覧が 古い 間も)
    private var suggestions: [FriendSuggestionS73] {
        FriendsV68Rules.suggestions(suggest.items, friends: Set(list.map(\.id)), requesters: Set(requests.map(\.fromUserID)))
    }

    /// 1人の 行(BeReal 型):顔 64 ・ 名前 ・ @ID ・「共通の友だちがいます」(数は 出さない)・ 白い［＋ 追加］→［リクエスト済み］・ ×(もう 出さない)
    private func suggestRow(_ s: FriendSuggestionS73) -> some View {
        let sent = suggest.sent.contains(s.uid), busy = suggest.busy.contains(s.uid)
        return PersonRow(name: s.name, id: s.uid, image: suggest.images[s.uid], sub: FriendSuggestRulesS73.sub(s), note: FriendsV68Rules.suggestNote(s),
                         avatarSize: FriendsV68Rules.rowAvatar, onTap: {
            PeopleStoreV147.shared.upsert(PersonV147(id: s.uid, name: s.name, handle: s.handle.isEmpty ? nil : s.handle, avatar: suggest.images[s.uid], relation: sent ? .requested : .none))
            searching = false; profileID = s.uid
        }) {
            HStack(spacing: 0) {
                Button { requestSuggested(s) } label: {
                    PersonRowActionLabel(title: sent ? LTCopy.actionRequested : LTCopy.actionRequest, kind: sent ? .outline : .white,
                                         systemImage: sent ? nil : "plus", busy: busy)
                }
                .buttonStyle(.lt(.button, haptic: nil)).disabled(busy || sent)
                .accessibilityLabel(busy ? LTCopy.actionRequest : (sent ? LTCopy.actionRequested : LTCopy.actionRequest))
                .accessibilityIdentifier("friends.suggest.request")
                if sent {
                    Color.clear.frame(width: LTSpacing.minTap, height: 1).accessibilityHidden(true)      // × の 席(ボタンの 位置を 動かさない)
                } else {
                    PersonRowDismissButton(label: LTCopy.s73SuggestDismissA11y(name: s.name)) {
                        withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { suggest.dismiss(s) }
                    }
                    .accessibilityIdentifier("friends.suggest.dismiss")
                }
            }
        }
        .transition(.opacity)
    }

    /// 申請を 読みなおす(F-G-04:読めなかった 時は 前の 分を のこして［もう一度］)。DEBUG の 見本どりは 入れた 分
    private func reloadRequests() async {
        if let inj = injectedRequests { incoming = inj; return }
        let r = LoadStateRulesV170.merge(previous: incoming, result: await FriendRequests.incomingResult())
        incoming = r.value ?? []; requestsFailed = r.failed
    }

    private func requestSuggested(_ s: FriendSuggestionS73) {
        Haptics.play(.click)
        Task { @MainActor in
            switch await suggest.request(s, myName: myName, myUsername: me?.username ?? "") {
            case .requested: Haptics.play(.success)
            case .remove: LTHaptics.play(.friend)
            case .failed: Haptics.play(.warn); show(FriendActionV165.failedText, .error)
            }
        }
    }

    // MARK: Friends 一覧(撮った 人が 上)

    private var friendsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 段階51:「N SHOT TODAY」(撮った 人数)は 消した(友だちの 数を 出さない)
            sectionLabel(LTCopy.wordFriend).padding(.top, 28)
            if !shotKnownIDs.isEmpty { todayLine.padding(.top, 10) }
            VStack(spacing: 2) {
                ForEach(shown) { f in friendRow(f) }
            }.padding(.horizontal, LTSpacing.gutter).padding(.top, 6)
        }
    }

    /// 行の 下の 1行:今日 撮ったか(わかる 人 だけ)・ わからない 人は @ID
    private func friendSub(_ f: HomeFriend) -> String? {
        if shotKnownIDs.contains(f.id) { return f.hasShot ? LTCopy.s57FriendsTook : LTCopy.s57FriendsNotYet }
        let handle = roster.first { $0.uid == f.id }?.handle ?? PeopleStoreV147.shared.person(f.id)?.handle ?? ""
        return handle.isEmpty ? nil : "@" + handle
    }

    /// 段階57:人の 行(PersonRow)。押す = プロフィール ・ 長押し = カードの 早見(+ Trip に 誘う ・ ブロック ・ 通報)
    private func friendRow(_ f: HomeFriend) -> some View {
        PersonRow(name: f.name, id: f.id, image: avatarImage(f), sub: friendSub(f), avatarSize: FriendsV68Rules.rowAvatar,
                  onTap: { openFriend(f) }) {
            if f.hasShot { lockedWindows(f) }
            if FriendsV68Rules.showsChatButton(uid: f.id, friendUIDs: mutualIDs) {          // 段階81:相互の 友だち だけ。読んで いない 時は 点
                chatButton(f)
            }
        }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .contextMenu {
            Button { openProfile(f) } label: { Label(LTCopy.s57FriendsMenuProfile, systemImage: "person.crop.circle") }
            if FriendsV68Rules.showsChatButton(uid: f.id, friendUIDs: mutualIDs) {
                Button { openChat(f) } label: { Label(LTCopy.s81DmEntry, systemImage: "bubble.left") }
            }
            if let onOpenInviteToGroup { Button { onOpenInviteToGroup() } label: { Label(LTCopy.s57FriendsMenuTrip, systemImage: "suitcase") } }
            Divider()
            Button(role: .destructive) { confirmingBlock = f } label: { Label(LTCopy.s51DmBlock, systemImage: "nosign") }
            Button(role: .destructive) { reportingFriend = f } label: { Label(LTCopy.s51DmReport, systemImage: "flag") }
        } preview: {
            FriendCardV82Sheet(name: f.name, id: f.id, avatar: V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 320), tag: f.tag, city: f.city,
                               times: f.hasShot ? [""] : [], mosaics: [V64Images.image(key: "lw\(f.id)", data: f.mosaicTiny, maxPixel: 96)])
        }
        .accessibilityHint(LTCopy.s57FriendsRowHint)
    }

    /// 段階81:行の 右の 吹き出し(DM)。まだ 読んで いない 時は 右上に 点(数は 出さない)
    private func chatButton(_ f: HomeFriend) -> some View {
        let unread = DirectMessageInbox.shared.isUnread(f.id)
        return LTCircleButton(systemImage: "bubble.left", label: LTCopy.s81DmEntryA11y(name: f.name)) { openChat(f) }
            .overlay(alignment: .topTrailing) {
                if unread {
                    Circle().fill(LTColor.badge).frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 2))
                        .padding(6)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityValue(unread ? LTCopy.s81DmUnreadA11y : "")
            .accessibilityIdentifier("friends.chat")
    }

    /// 今日の 写真の ぼかした 小窓(30×40)を 重ねて 3枚 ・ いちばん 上に 鍵。48px の ロック用 だけ 使う(重ねは HStack の 負の 間 ・ 決めうちの offset なし)
    private func lockedWindows(_ f: HomeFriend) -> some View {
        let img = V64Images.image(key: "lw\(f.id)", data: f.mosaicTiny, maxPixel: 48)
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return HStack(spacing: -18) {
            ForEach(0..<3, id: \.self) { i in
                shape.fill(LTColor.surface3)
                    .overlay { if let img { Image(uiImage: img).resizable().scaledToFill().saturation(0.7) } }
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(LTColor.hairline2, lineWidth: 1))
                    .overlay { if i == 2 { Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(LTColor.ink) } }
                    .frame(width: 30, height: 40)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: 部品

    /// 顔:呼ぶ 側の 写真 → サーバーの 友だちの アイコン(読みおわって いる 物 だけ)
    private func avatarImage(_ f: HomeFriend) -> UIImage? {
        if let img = V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 160) { return img }
        return roster.first { $0.uid == f.id && $0.avatarUrl != nil }.flatMap { FeedImageCache.memory(FriendFeedStore.avatarKey($0)) }
    }

    // MARK: 処理(今ある ものを 呼ぶだけ)

    /// 段階57:ブロックは プロフィールと 同じ 手伝い(BlockActionS50:API モードは サーバー ・ それ以外は CloudKit)
    private func block(_ friend: HomeFriend) {
        Task { @MainActor in
            if await BlockActionS50.block(uid: friend.id, name: friend.name, modelContext: modelContext) { LTHaptics.play(.success); show(LTCopy.s50BlockDone(name: friend.name), .success) }
            else { LTHaptics.play(.warning); show(LTCopy.s50BlockFailed, .error) }
        }
    }

    /// F-G-08:知らせは 1つの 部品(成功 2.5秒 ・ エラー 6秒 ・ 読み上げ つき)
    private func show(_ text: String, _ kind: LTToastKind = .note) { toastCenter.show(text, kind: kind) }
}

// MARK: - F-D-06:検索欄の 状態(質問28 = B:名前 か @ID。打つ 間は 0.3秒 止まったら ・「検索」は すぐ)

enum FriendSearchV170 {
    enum Phase: Equatable { case idle, typing, searching, found, notFound, mine, failed, notID }

    static var placeholder: String { LTCopy.friendSearchPlaceholder }
    /// 結果の 上の 1行(名前で 見つからない 人も @ID ぴったり なら 出る)
    static var searchNote: String { LTCopy.friendSearchNote }
    static var notFoundText: String { LTCopy.friendSearchNoMatch }
    static let mineTitle = String(localized: "これはあなたのIDです")
    static let failedTitle = String(localized: "つながりませんでした")
    static let failedSub = String(localized: "電波をたしかめて、もう一度")
    /// 短すぎる(英数字 1字)
    static var notIDTitle: String { LTCopy.friendSearchTooShort }

    /// 打つ 間に ひとりでに さがすか(英数字は 2字 から ・ 日本語は 1字 から)
    static func autoSearches(_ raw: String) -> Bool { PeopleSearchRules.longEnough(raw) }

    #if DEBUG
    /// DEBUG の 見本どり:名前 か @ID に ふくむ 人(通信 しない)
    static func debugOutcome(_ q: String, sample: [UserDirectoryService.Hit], myHandle: String) -> UserDirectoryService.SearchOutcome {
        if !myHandle.isEmpty && HandleRules.normalize(q) == HandleRules.normalize(myHandle) { return .mine }
        guard PeopleSearchRules.longEnough(q) else { return .notID }
        let key = PeopleSearchRules.key(q)
        let hits = sample.filter { PeopleSearchRules.key($0.profile.name).contains(key) || $0.profile.username.hasPrefix(key) }
        return hits.isEmpty ? .notFound : .hits(hits)
    }
    #endif

    struct State {
        private(set) var phase: Phase = .idle
        private(set) var hits: [UserDirectoryService.Hit] = []
        private(set) var generation = 0
        private(set) var text = ""

        /// 字が 変わった:前の 結果を 消す(さがさない)。同じ 字なら 何も しない(false)
        @discardableResult
        mutating func edit(_ raw: String) -> Bool {
            let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard q != text else { return false }
            text = q; generation += 1; hits = []
            phase = q.isEmpty ? .idle : .typing
            return true
        }
        /// 「検索」を 押した。さがす 番号(古い 返事を 捨てる ため)。空なら nil
        mutating func submit(_ raw: String) -> Int? {
            let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else { return nil }
            text = q; generation += 1; hits = []; phase = .searching
            return generation
        }
        /// 返事。今の 番号の 返事だけ 使う(使ったら true = 1回だけ 読みあげる)
        @discardableResult
        mutating func finish(_ outcome: UserDirectoryService.SearchOutcome, generation g: Int) -> Bool {
            guard g == generation, phase == .searching else { return false }
            switch outcome {
            case .hits(let h): hits = h; phase = h.isEmpty ? .notFound : .found
            case .notFound: phase = .notFound
            case .mine: phase = .mine
            case .failed: phase = .failed
            case .notID: phase = .notID
            }
            return true
        }
    }

    /// VoiceOver で 1回 読む 文
    static func announcement(_ phase: Phase, hits: [UserDirectoryService.Hit]) -> String? {
        switch phase {
        case .found: hits.first.map { String(localized: "\($0.profile.name)、@\($0.profile.username)が見つかりました") }
        case .notFound: notFoundText
        case .mine: mineTitle
        case .failed: "\(failedTitle)。\(failedSub)"
        case .notID: notIDTitle
        case .idle, .typing, .searching: nil
        }
    }
}

/// 人を さがす 決まり(名前 ・ @ID。サーバーの namesearch.ts と 同じ 考え)
enum PeopleSearchRules {
    /// 打つ 間は この 間 止まったら さがす
    static let debounce: Duration = .milliseconds(300)
    /// さがす 用の 形:先頭の @ を 取る → NFKC → 小文字 → カタカナ を ひらがな → 空白なし
    static func key(_ raw: String) -> String {
        let s = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).drop { $0 == "@" })
        let folded = s.precomposedStringWithCompatibilityMapping.lowercased()
        let hira = folded.applyingTransform(.hiraganaToKatakana, reverse: true) ?? folded
        return hira.filter { !$0.isWhitespace }
    }
    /// 英数字 だけは 2字 から ・ 日本語などは 1字 から(サーバーの minQueryLength と 同じ)
    static func longEnough(_ raw: String) -> Bool {
        let k = key(raw)
        guard !k.isEmpty else { return false }
        return k.unicodeScalars.allSatisfy(\.isASCII) ? k.count >= 2 : true
    }
    /// サーバーの match → 行の 種類
    static func kind(match: String?) -> UserDirectoryService.Hit.Kind {
        switch match { case "exact": .exact; case "handle": .idPrefix; default: .name }
    }
}

extension View {
    /// 開く とき 下から 16pt(0.46秒 ・ 45ms ずつ)
    func rise(_ on: Bool, _ i: Int) -> some View {
        offset(y: on ? 0 : 16).opacity(on ? 1 : 0).animation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.46).delay(0.045 * Double(i)), value: on)
    }
}

/// プロフィールの 右上の［友だち］の 赤い 点(来た 申請が ある 時)。ひらいた 瞬間は 手元の 控え、そのあと サーバーに 聞きなおす
enum FriendsDotV74 {
    @MainActor static func cached() -> Bool { SocialBackend.isAPI && !(FriendFeedStore.shared.roster?.requests.isEmpty ?? true) }
}

/// 「連絡先から」の 1行(Friends の 画面)。連絡先は 招待を 送る ためだけ(v144 F6)なので、「Lattagに いる 人を さがす」とは 書かない
struct ContactsRowV147: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.badge.plus").font(LTFont.fixed(18, weight: .semibold)).foregroundStyle(.white).frame(width: 48, height: 48).background(LTColor.surface3, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("連絡先から招待").font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                Text("連絡先の人に、招待を送る").font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
            Spacer()
            Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3)
        }
        .padding(.horizontal, 14).frame(minHeight: 76).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
    }
}
