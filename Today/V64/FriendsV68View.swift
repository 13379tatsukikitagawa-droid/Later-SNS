import SwiftUI
import SwiftData

// P12-B(v68):Friends 画面(BeReal 型の 黒い 一覧)。見本:F01〜F04。
// データ ・ 申請 ・ チャット ・ ブロック ・ 通報の しくみは 今までの まま(`FriendRequests` `DirectMessageView` `ModerationService`)。
// Friendの 数は どこにも 出さない。キャラクターは 使わない。

extension Notification.Name { static let friendsSearchFocus = Notification.Name("friendsSearchFocus") }

/// 段階51:Friends の 一覧の 決まり(友だちの 数を 出さない ・ DM の 入口を 閉じる)
enum FriendsV68Rules {
    /// 「あや、れなが撮った」。名前は 2人まで、3人目からは「ほか」(数は 出さない ・ LOCKED 3)。だれも いない 時は nil
    static func tookLine(names: [String]) -> String? {
        let n = names.map { $0.isEmpty ? LTCopy.wordFriend : $0 }
        guard !n.isEmpty else { return nil }
        return LTCopy.s51FriendsTook(names: n.prefix(2).joined(separator: "、") + (n.count > 2 ? String(localized: "ほか") : ""))
    }

    /// 友だちを 押した 時に ひらく 所:DM が 閉じて いる 間は プロフィール(段階57:カードは 長押しの 早見)
    enum FriendTap: Equatable { case chat, profile }
    static func friendTap(dmEnabled: Bool = DirectMessages.isEnabled) -> FriendTap { dmEnabled ? .chat : .profile }
    /// 行の 右の 吹き出し(DM の 入口)を 出すか
    static func showsChatButton(dmEnabled: Bool = DirectMessages.isEnabled) -> Bool { dmEnabled }
    /// 段階57:上の 入口は 2つ(さがす ・ 自分の QR)。QR を 読むのは 自分の QR の 画面から、リンクは 共有シート
    static let entryPoints = ["search", "myQR"]
}

struct FriendsV68View: View {
    let myName: String
    var myAvatarData: Data?
    let friends: [HomeFriend]
    let groups: [LaterGroup]
    let onClose: () -> Void
    var onOpenInviteToGroup: () -> Void = {}
    /// DEBUG の 見本どり 用(本番は nil ・ CloudKit から とる)
    var injectedRequests: [FriendRequests.Request]? = nil
    /// DEBUG の 見本どり 用:この @ID を 入れて「検索」を 押した 所から はじめる(本番は nil)
    var debugSearchSeed: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @State private var appeared = false
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var incoming: [FriendRequests.Request] = []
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
    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var myRecordName: String { CloudKitManager.current?.currentUserRecordName ?? "" }
    private var list: [HomeFriend] { friends.filter { !$0.isMe } }
    private var shown: [HomeFriend] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let base = q.isEmpty ? list : list.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.id.localizedCaseInsensitiveContains(q) }
        return base.sorted { ($0.hasShot ? 0 : 1) < ($1.hasShot ? 0 : 1) }
    }
    private var requests: [FriendRequests.Request] { incoming.filter { !hidden.contains($0.id) } }
    private var empty: Bool { list.isEmpty }
    private var on: Bool { appeared || reduceMotion }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if isSearching { resultsBlock } else {
                    idCard.rise(on, 0)
                    if !requests.isEmpty { requestsBlock.rise(on, 1) }
                    if !suggestions.isEmpty { suggestBlock.rise(on, 1) }
                    if empty {
                        emptyBlock.rise(on, 2)
                    } else {
                        todayLine.padding(.top, 26).rise(on, 2)
                        friendsBlock.rise(on, 3)
                        sendLinkButton.padding(.horizontal, LTSpacing.gutter).padding(.top, 28).rise(on, 4)
                    }
                }
            }
            .padding(.top, LTSpacing.m).padding(.bottom, 60)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        // 段階51:もどる ・ 題 ・ 検索欄は 安全な 領域の 下に VStack で 並べる(決めうちの offset を 使わない ・ SE で 上が 空かない)
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .background(LTColor.bg.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .ltToastHost(.aboveBars(12), center: toastCenter)       // F-G-08:Home から ひらく 全画面は 下(下に 押す 物が ない 側 ・ 安全な 領域の 上から 12)
        .task { blockedIDs = Set(((try? modelContext.fetch(FetchDescriptor<BlockedUser>())) ?? []).map(\.blockedCloudKitUserRecordName)) }
        .task { if let inj = injectedRequests { incoming = inj } else { incoming = await FriendRequests.incoming() } }
        .task { await suggest.refresh(force: true) }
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
        .confirmationDialog(LTCopy.s51DmBlockTitle(name: confirmingBlock?.name ?? ""), isPresented: Binding(get: { confirmingBlock != nil }, set: { if !$0 { confirmingBlock = nil } }), titleVisibility: .visible) {
            Button(LTCopy.s51DmBlock, role: .destructive) { if let f = confirmingBlock { block(f) } }
            Button(LTCopy.s51DmCancel, role: .cancel) {}
        }
        .sheet(item: $reportingFriend) { f in ReportSheet(targetType: .user, targetID: f.id) }
    }

    // MARK: ヘッダー(もどる ・ 題 ・ 検索欄 を 縦に 並べる)

    /// 段階57:題は お知らせと 同じ DisplayTitle(同じ 領域で そろえる)。右上の QR は やめた(自分の QR は IDカード 1つ)
    private var topBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: LTSpacing.m) {
                LTBackButton { onClose() }.accessibilityIdentifier("friends.back")
                DisplayTitle(text: "Friends", size: 40).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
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
                .onSubmit { submitSearch() }                                    // F-D-23:さがすのは「検索」を 押した 時だけ
                .onChange(of: query) { _, v in if search.edit(v) { searchTask?.cancel() } }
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

    // MARK: 自分の ID カード(入口 2つの 1つ = 自分の QR)

    /// 段階57:紙の カード。@ID は 押すと「コピー ・ 変える」のメニュー(えんぴつと コピーの 丸を やめた)・ ID が 空なら［IDを決める］・ 右に 自分の QR
    private var idCard: some View {
        let handle = me?.username ?? ""
        return HStack(spacing: LTSpacing.m) {
            LTAvatar(name: myName, id: myRecordName, image: myImage, size: 48)
            // 段階57 の レビュー:押せる 所は 44pt 以上。@ID の 1行 だけで なく「あなたのID ・ @ID ・ 名前」の 列 ぜんぶを 押せる ように した(見た目は 同じ)
            if handle.isEmpty {
                Button { showsHandle = true } label: { idColumn(handle: handle) }
                    .buttonStyle(.lt(.button))
                    .accessibilityElement(children: .ignore).accessibilityLabel(LTCopy.s57FriendsSetID).accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("friends.myID")
            } else {
                Menu {
                    Button { copyID(handle) } label: { Label(LTCopy.s57FriendsCopyID, systemImage: "doc.on.doc") }
                    Button { showsHandle = true } label: { Label(LTCopy.s57FriendsEditID, systemImage: "pencil") }
                } label: { idColumn(handle: handle) }
                .accessibilityLabel("@\(handle)").accessibilityHint(LTCopy.s57FriendsCopyID)
                .accessibilityIdentifier("friends.myID")
            }
            Spacer(minLength: 4)
            Button { showsMyQR = true } label: {
                Label("QR", systemImage: "qrcode").font(LTFont.ui(14, weight: .heavy)).labelStyle(.titleAndIcon)
                    .lineLimit(1).fixedSize()
                    .foregroundStyle(LTColor.ink).padding(.horizontal, 14).frame(minHeight: 44)
                    .background(LTColor.paperInk, in: Capsule())
            }
            .buttonStyle(.lt(.button))
            .accessibilityLabel(LTCopy.s57FriendsMyQRA11y).accessibilityIdentifier("friends.qr")
        }
        .padding(.horizontal, 14).padding(.vertical, LTSpacing.m)
        .background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .padding(.horizontal, LTSpacing.gutter)
    }

    /// 自分の ID カードの 字の 列(あなたのID ・ @ID か［IDを決める］・ 名前)。押せる 所は 列 ぜんぶ(44pt 以上)
    private func idColumn(handle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LTCopy.s57FriendsMyID).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel)
            if handle.isEmpty {
                Text(LTCopy.s57FriendsSetID).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.paperInk).underline()
            } else {
                HStack(spacing: 4) {
                    Text("@\(handle)").font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
                    Image(systemName: "chevron.down").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(LTColor.paperInk2).accessibilityHidden(true)
                }
            }
            Text(myName).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.paperInk2).lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: LTSpacing.minTap, alignment: .leading).contentShape(Rectangle())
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

    /// 友だちが いる 時の 下の［リンクを送る］(2番目の 形 ・ ライムは 申請の［承認する］に ゆずる)
    private var sendLinkButton: some View {
        PrimaryButton(title: LTCopy.s57FriendsSendLink, systemImage: "square.and.arrow.up", kind: .gray) { shareMyLink() }
            .disabled(linkBusy).opacity(linkBusy ? 0.6 : 1)
            .overlay { if linkBusy { LTSpinner() } }
    }

    /// 0人:点線の 枠 + 1行 + ライムの［リンクを送る］1つ(段階57)
    private var emptyBlock: some View {
        LTEmpty(text: LTCopy.s57FriendsEmpty, systemImage: "person.2") {
            PrimaryButton(title: LTCopy.s57FriendsSendLink, systemImage: "square.and.arrow.up") { shareMyLink() }
                .disabled(linkBusy).opacity(linkBusy ? 0.6 : 1)
                .overlay { if linkBusy { LTSpinner() } }
        }
        .padding(.horizontal, LTSpacing.gutter).padding(.top, 26)
    }

    // 検索の 結果(F-D-06:打っている 間は 注意だけ ・ さがしている 間は 回転 ・ 終わってから 結果か 理由)
    private var resultsBlock: some View {
        let hits = search.hits
        return VStack(alignment: .leading, spacing: 0) {
            Text(FriendSearchV170.exactNote).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, LTSpacing.l).padding(.top, 2)
            switch search.phase {
            case .idle, .typing:
                EmptyView()
            case .searching:
                LTSpinner().frame(maxWidth: .infinity).padding(.top, 40)
            case .found:
                ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
                    hitRow(h).padding(.horizontal, LTSpacing.gutter)
                        .transition(.opacity)
                    if h.kind == .exact && i + 1 < hits.count && hits[i + 1].kind != .exact {
                        sectionLabel(LTCopy.s57FriendsPrefix(id: HandleRules.normalize(query))).padding(.top, 16)
                    }
                }
            case .notFound:
                LTEmpty(text: LTCopy.friendSearchNotFound) {
                    PrimaryButton(title: LTCopy.s57FriendsSendLink, systemImage: "square.and.arrow.up") { shareMyLink() }.disabled(linkBusy)
                }
                .padding(.horizontal, LTSpacing.gutter).padding(.top, 24)
            case .mine:
                LTEmpty(text: FriendSearchV170.mineTitle).padding(.horizontal, LTSpacing.gutter).padding(.top, 24)
            case .failed:
                LTErrorRow(title: FriendSearchV170.failedTitle) { submitSearch() }.padding(.horizontal, LTSpacing.gutter).padding(.top, 24)
            case .notID:
                LTEmpty(text: FriendSearchV170.notIDTitle).padding(.horizontal, LTSpacing.gutter).padding(.top, 24)
            }
        }.animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: hits.map(\.id))
    }

    private func hitRelation(_ h: UserDirectoryService.Hit) -> SearchRelationV165.Kind {
        let p = h.profile
        return SearchRelationV165.kind(relation: p.relation, sent: sentTo.contains(p.id), accepted: acceptedTo.contains(p.id), knownFriend: list.contains { $0.id == p.cloudKitUserRecordName })
    }
    /// 段階57 の レビュー(きまり③):結果が 何人 いても、ライムは 申請 / 承認 できる いちばん 上の 人 だけ
    private var limeHitID: UUID? {
        PersonRowRules.limeID(search.hits.filter { let r = hitRelation($0); return r != .friend && r != .requested }.map(\.profile.id))
    }

    private func hitRow(_ h: UserDirectoryService.Hit) -> some View {
        let p = h.profile
        let rel = hitRelation(h)
        let sentAlready = rel == .requested
        let isFriend = rel == .friend
        let isIncoming = rel == .incoming
        let busy = busyIDs.contains(p.id)
        let kind: PersonRowActionLabel.Kind = isFriend ? .gray : (sentAlready ? .outline : PersonRowRules.actionKind(isFirst: p.id == limeHitID))
        return PersonRow(name: p.name, id: p.cloudKitUserRecordName ?? p.username, image: p.avatarData.flatMap(UIImage.init(data:)),
                         nameText: highlighted(p.name, query), sub: "@" + p.username) {
            Button { if isFriend { openFriend(list.first { $0.id == p.cloudKitUserRecordName }) } else if isIncoming { approve(p) } else { sendRequest(p) } } label: {
                PersonRowActionLabel(title: SearchRelationV165.label(rel), kind: kind, busy: busy)
            }
            .buttonStyle(.lt(.button, haptic: nil)).disabled(busy || sentAlready || (isFriend && list.first { $0.id == p.cloudKitUserRecordName } == nil) || (p.cloudKitUserRecordName == nil && !isFriend))
            .accessibilityLabel(busy ? String(localized: "送っています") : SearchRelationV165.label(rel))
        }
        .padding(.top, h.kind == .exact ? 6 : 0)
    }

    /// 一致した 部分は 白(のこりは ink2)。ライムは 押せる 物 だけ
    private func highlighted(_ text: String, _ q: String) -> Text {
        let key = q.lowercased().trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, let r = text.lowercased().range(of: key), text.lowercased().distance(from: text.lowercased().startIndex, to: r.lowerBound) == 0 else { return Text(text).foregroundColor(LTColor.ink) }
        let n = key.count
        return Text(String(text.prefix(n))).foregroundColor(LTColor.ink) + Text(String(text.dropFirst(n))).foregroundColor(LTColor.ink2)
    }

    /// F-D-23:キーボードの「検索」(と［もう一度］)で だけ さがす。返事が 来たら 1回 だけ 読みあげる
    private func submitSearch() {
        searchTask?.cancel()
        guard let gen = search.submit(query) else { return }
        let q = search.text, blocked = blockedIDs, rn = myRecordName, handle = me?.username ?? ""
        searchTask = Task { @MainActor in
            let r = await UserDirectoryService.searchOutcome(q, blocked: blocked, myRecordName: rn, myHandle: handle)
            if Task.isCancelled { return }
            if search.finish(r, generation: gen), let text = FriendSearchV170.announcement(search.phase, hits: search.hits) {
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }

    /// 段階51:検索の「友だち」を 押した 時。段階57:DM が 閉じて いる 間は その 人の プロフィール(チャットは ひらかない)
    private func openFriend(_ f: HomeFriend?) {
        guard let f else { return }
        switch FriendsV68Rules.friendTap() {
        case .chat: chat = f
        case .profile: openProfile(f)
        }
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

    private var requestsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel(LTCopy.friendRequests, dot: true).padding(.top, 28)
            VStack(spacing: 0) {
                ForEach(Array(requests.enumerated()), id: \.element.id) { i, r in
                    requestRow(r, primary: i == 0)            // 段階57 の レビュー:ライムは かたまりの 上の 行 1つ
                    if i < requests.count - 1 { divider }
                }
            }.padding(.horizontal, LTSpacing.gutter).padding(.top, 4)
        }
        // F-D-02 ・ F-G-08:失敗の 1行は この 画面の 知らせ(ltToastHost の LTToast)
    }

    private var divider: some View {
        Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, PersonRowRules.avatarSize + LTSpacing.m)
    }

    /// F-D-08:申請の 行は 1つの 部品(FriendRequestRowV170:右はしに［承認する］・その 左に［断る］= 4秒 もどせる)。
    /// F-D-15:共通の 友だちの 顔。段階57:経った 時間は「2時間前」・ 行を 押すと プロフィール
    private func requestRow(_ r: FriendRequests.Request, primary: Bool) -> some View {
        let name = r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName
        return FriendRequestRowV170(id: r.fromUserID, name: name, handle: r.fromUsername, sub: PersonRowRules.ago(r.createdAt),
                                    mutual: r.mutual.map(MutualFriendsV152.Face.from),
                                    approve: { await FriendRequests.respond(to: r, accept: true, myName: myName) },
                                    onApproved: { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { _ = hidden.insert(r.id) }; Task { incoming = await FriendRequests.incoming() } },
                                    decline: { await FriendRequests.respond(to: r, accept: false, myName: myName) },
                                    onDeclined: { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { _ = hidden.insert(r.id) } },
                                    onOpenProfile: {
                                        PeopleStoreV147.shared.upsert(PersonV147(id: r.fromUserID, name: name, handle: r.fromUsername.isEmpty ? nil : r.fromUsername, relation: .incoming))
                                        searching = false; profileID = r.fromUserID
                                    }, primary: primary)
            .padding(.vertical, 4)
            .transition(.opacity)
    }

    // MARK: 知り合いかも(友だちの 友だち ・ 2026-12-09)

    /// 友だちに なった 人は 出さない(サーバーの 一覧が 古い 間も)
    private var suggestions: [FriendSuggestionS73] {
        let known = Set(list.map(\.id))
        return suggest.items.filter { !known.contains($0.uid) }
    }

    /// 申請が 来て いる 時は ライムを 申請の［承認する］に ゆずる(1画面の ライムを ふやさない)。それ 以外は まだ 送って いない いちばん 上の 人
    private var limeSuggestID: String? {
        requests.isEmpty ? PersonRowRules.limeID(suggestions.filter { !suggest.sent.contains($0.uid) }.map(\.uid)) : nil
    }

    private var suggestBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel(LTCopy.s73SuggestHeader).padding(.top, 28)
            VStack(spacing: 0) {
                ForEach(Array(suggestions.enumerated()), id: \.element.id) { i, s in
                    suggestRow(s)
                    if i < suggestions.count - 1 { divider }
                }
            }.padding(.horizontal, LTSpacing.gutter).padding(.top, 4)
        }
        .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: suggestions.map(\.uid))
        .accessibilityIdentifier("friends.suggest")
    }

    /// 1人の 行:顔 ・ 名前 ・ @ID(理由は 見出しに 1回 ・ 数は 出さない)・［申請する］→［申請中］・ ×(もう 出さない)
    private func suggestRow(_ s: FriendSuggestionS73) -> some View {
        let sent = suggest.sent.contains(s.uid), busy = suggest.busy.contains(s.uid)
        let kind: PersonRowActionLabel.Kind = sent ? .outline : (s.uid == limeSuggestID ? .lime : .gray)
        return PersonRow(name: s.name, id: s.uid, image: suggest.images[s.uid], sub: FriendSuggestRulesS73.sub(s), onTap: {
            PeopleStoreV147.shared.upsert(PersonV147(id: s.uid, name: s.name, handle: s.handle.isEmpty ? nil : s.handle, avatar: suggest.images[s.uid], relation: sent ? .requested : .none))
            searching = false; profileID = s.uid
        }) {
            Button { requestSuggested(s) } label: {
                PersonRowActionLabel(title: sent ? LTCopy.actionRequested : LTCopy.actionRequest, kind: kind, busy: busy)
            }
            .buttonStyle(.lt(.button, haptic: nil)).disabled(busy || sent)
            .accessibilityLabel(busy ? LTCopy.actionRequest : (sent ? LTCopy.actionRequested : LTCopy.actionRequest))
            .accessibilityIdentifier("friends.suggest.request")
            if !sent {
                LTCircleButton(systemImage: "xmark", label: LTCopy.s73SuggestDismissA11y(name: s.name), size: 30, haptic: .tap) {
                    withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { suggest.dismiss(s) }
                }
                .accessibilityIdentifier("friends.suggest.dismiss")
            }
        }
        .transition(.opacity)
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
            sectionLabel(LTCopy.wordFriend).padding(.top, 22)
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, f in
                    friendRow(f)
                    if i < shown.count - 1 { divider }
                }
            }.padding(.horizontal, LTSpacing.gutter).padding(.top, 4)
        }
    }

    /// 段階57:人の 行(PersonRow)。押す = プロフィール ・ 長押し = カードの 早見(+ Trip に 誘う ・ ブロック ・ 通報)
    private func friendRow(_ f: HomeFriend) -> some View {
        PersonRow(name: f.name, id: f.id, image: avatarImage(f), sub: f.hasShot ? LTCopy.s57FriendsTook : LTCopy.s57FriendsNotYet,
                  onTap: { openFriend(f) }) {
            if f.hasShot { lockedWindows(f) }
            if FriendsV68Rules.showsChatButton() {          // 段階51:DM が 閉じて いる 間は 吹き出しを 出さない
                LTCircleButton(systemImage: "bubble.left", label: String(localized: "チャット")) { chat = f }
            }
        }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .contextMenu {
            Button { openProfile(f) } label: { Label(LTCopy.s57FriendsMenuProfile, systemImage: "person.crop.circle") }
            Button { onOpenInviteToGroup() } label: { Label(LTCopy.s57FriendsMenuTrip, systemImage: "suitcase") }
            Divider()
            Button(role: .destructive) { confirmingBlock = f } label: { Label(LTCopy.s51DmBlock, systemImage: "nosign") }
            Button(role: .destructive) { reportingFriend = f } label: { Label(LTCopy.s51DmReport, systemImage: "flag") }
        } preview: {
            FriendCardV82Sheet(name: f.name, id: f.id, avatar: V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 320), tag: f.tag, city: f.city,
                               times: f.hasShot ? [""] : [], mosaics: [V64Images.image(key: "lw\(f.id)", data: f.mosaicTiny, maxPixel: 96)])
        }
        .accessibilityHint(LTCopy.s57FriendsRowHint)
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

    private func avatarImage(_ f: HomeFriend) -> UIImage? { V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 160) }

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

// MARK: - F-D-06 / F-D-23:検索欄の 状態(さがすのは キーボードの「検索」を 押した 時だけ)

enum FriendSearchV170 {
    enum Phase: Equatable { case idle, typing, searching, found, notFound, mine, failed, notID }

    static let placeholder = String(localized: "@IDでさがす")
    static let exactNote = String(localized: "IDをぜんぶ入れた人だけ出ます")
    static let notFoundTitle = String(localized: "このIDの人はいません")
    static let notFoundSub = String(localized: "招待リンクを送りましょう")
    static let mineTitle = String(localized: "これはあなたのIDです")
    static let failedTitle = String(localized: "つながりませんでした")
    static let failedSub = String(localized: "電波をたしかめて、もう一度")
    static let notIDTitle = String(localized: "@IDでさがしてください")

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
        case .notFound: "\(notFoundTitle)。\(notFoundSub)"
        case .mine: mineTitle
        case .failed: "\(failedTitle)。\(failedSub)"
        case .notID: notIDTitle
        case .idle, .typing, .searching: nil
        }
    }
}

extension View {
    /// 開く とき 下から 16pt(0.46秒 ・ 45ms ずつ)
    func rise(_ on: Bool, _ i: Int) -> some View {
        offset(y: on ? 0 : 16).opacity(on ? 1 : 0).animation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.46).delay(0.045 * Double(i)), value: on)
    }
}
