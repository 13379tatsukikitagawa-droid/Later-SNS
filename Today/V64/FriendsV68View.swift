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
        return LTCopy.s51FriendsTook(names: n.prefix(2).joined(separator: "、") + (n.count > 2 ? "ほか" : ""))
    }

    /// 友だちを 押した 時に ひらく 所:DM が 閉じて いる 間は カード(チャットは ひらかない)
    enum FriendTap: Equatable { case chat, card }
    static func friendTap(dmEnabled: Bool = DirectMessages.isEnabled) -> FriendTap { dmEnabled ? .chat : .card }
    /// 行の 右の 吹き出し(DM の 入口)を 出すか
    static func showsChatButton(dmEnabled: Bool = DirectMessages.isEnabled) -> Bool { dmEnabled }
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
    @State private var actionFriend: HomeFriend?
    @State private var cardFriend: HomeFriend?
    @State private var confirmingBlock: HomeFriend?
    @State private var reportingFriend: HomeFriend?
    @State private var toastCenter = LTToastCenter()          // F-G-08:知らせは 1つの 部品(LTToast)
    @State private var scrollY: CGFloat = 0
    @Query private var profiles: [UserProfile]
    @State private var search = FriendSearchV170.State()     // F-D-06:検索欄の 状態
    @State private var searchTask: Task<Void, Never>?
    @State private var sentTo: Set<UUID> = []
    @State private var busyIDs: Set<UUID> = []                  // F-D-06:送っている 間は 押せない
    @State private var showsHandle = false
    @State private var copiedID = false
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
        ZStack(alignment: .top) {
            backdrop
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 14)
                    if isSearching { resultsBlock } else {
                        idCard.rise(on, 0)
                        pathsRow.rise(on, 1)
                        if !requests.isEmpty { requestsBlock.rise(on, 2) }
                        if !empty { todayLine.padding(.top, 26).rise(on, 3); friendsBlock.rise(on, 4) }
                        footer
                    }
                    Color.clear.frame(height: 60)
                }
            }
            .scrollIndicators(.hidden)
            .scrollHaptics()
            .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, v in scrollY = v }
            // 段階51:もどる ・ 題 ・ 検索欄は 安全な 領域の 下に VStack で 並べる(決めうちの offset を 使わない ・ SE で 上が 空かない)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
        }
        .background(Color(hex: "0B0B0C"))
        .environment(\.colorScheme, .dark)
        .ltToastHost(.aboveBars(12), center: toastCenter)       // F-G-08:Home から ひらく 全画面は 下(下に 押す 物が ない 側 ・ 安全な 領域の 上から 12)
        .task { blockedIDs = Set(((try? modelContext.fetch(FetchDescriptor<BlockedUser>())) ?? []).map(\.blockedCloudKitUserRecordName)) }
        .task { if let inj = injectedRequests { incoming = inj } else { incoming = await FriendRequests.incoming() } }
        .onAppear {
            guard !appeared else { return }
            Haptics.play(.sel)
            withAnimation(.easeOut(duration: 0.4)) { appeared = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.play(.tick) }
        }
        .fullScreenCover(isPresented: $showsMyQR) { SelfQRChekiHost(onScan: { showsMyQR = false; LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showsScan = true } }, onClose: { showsMyQR = false; NotifAskCenter.inviteSent() }) }   // F-A-12 ・ F-A-10
        .onReceive(NotificationCenter.default.publisher(for: .friendsSearchFocus)) { _ in searching = true }
        .fullScreenCover(isPresented: $showsScan) { FriendQRScanView(myName: myName, friendCount: list.count, friendIDs: Set(list.map(\.id)), myUsername: me?.username ?? "", onSearchID: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { searching = true } }) }
        .task {
            guard let seed = debugSearchSeed, !seed.isEmpty else { return }
            query = seed; submitSearch()
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { done in shareItems = nil; if done { Haptics.play(.success); NotifAskCenter.inviteSent() } }.presentationDetents([.medium, .large])
        }
        .sheet(item: Binding(get: { DirectMessages.isEnabled ? chat : nil }, set: { chat = $0 })) { f in DirectMessageView(friendID: f.id, friendName: f.name, friendAvatar: V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 160)) }
        .overlay {
            FriendCardOverlay(isPresented: Binding(get: { cardFriend != nil }, set: { if !$0 { cardFriend = nil } })) {
                if let f = cardFriend {
                    FriendCardV82Sheet(name: f.name, avatar: V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 320), tag: f.tag, city: f.city,
                                       times: f.hasShot ? [""] : [], mosaics: [V64Images.image(key: "lw\(f.id)", data: f.mosaicTiny, maxPixel: 96)],
                                       onChat: { guard DirectMessages.isEnabled else { return }; cardFriend = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { chat = f } },
                                       onTrip: { cardFriend = nil; onOpenInviteToGroup() },
                                       onMore: { cardFriend = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { actionFriend = f } },
                                       onClose: { cardFriend = nil })
                }
            }
        }
        .confirmationDialog("", isPresented: Binding(get: { actionFriend != nil }, set: { if !$0 { actionFriend = nil } }), titleVisibility: .hidden) {
            if let f = actionFriend {
                Button("ふたりの グループを つくる") { onOpenInviteToGroup() }
                Button("ブロックする", role: .destructive) { confirmingBlock = f }
                Button("通報する", role: .destructive) { reportingFriend = f }
                Button("やめる", role: .cancel) {}
            }
        }
        .confirmationDialog("\(confirmingBlock?.name ?? "") を ブロックしますか?", isPresented: Binding(get: { confirmingBlock != nil }, set: { if !$0 { confirmingBlock = nil } }), titleVisibility: .visible) {
            Button("ブロックする", role: .destructive) { if let f = confirmingBlock { block(f) } }
            Button("やめる", role: .cancel) {}
        }
        .sheet(item: $reportingFriend) { f in ReportSheet(targetType: .user, targetID: f.id) }
    }

    // MARK: うしろ(Friendの 写真を ぼかして 上 400pt に)

    private var backdrop: some View {
        ZStack(alignment: .top) {
            Color(hex: "0B0B0C")
            GeometryReader { g in
                Circle().fill(RadialGradient(colors: [HV.lime.opacity(0.11), .clear], center: .center, startRadius: 0, endRadius: g.size.width * 0.45))
                    .frame(width: g.size.width * 0.9, height: g.size.width * 0.9).scaleEffect(x: 1, y: 0.42).position(x: g.size.width * 0.85, y: 80)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).ignoresSafeArea().allowsHitTesting(false)
    }

    // MARK: ヘッダー(もどる ・ 題 ・ QR ・ 検索欄 を 縦に 並べる)

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button { Haptics.play(.tick); onClose() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44)
                        .background(.white.opacity(0.14), in: Circle()).overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("もどる").accessibilityIdentifier("friends.back")
                Text("Friends").font(Typo.title(40)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).frame(height: 44)
                Spacer(minLength: 8)
                Button { Haptics.play(.sel); showsMyQR = true } label: {
                    Image(systemName: "qrcode").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44)
                        .background(.white.opacity(0.14), in: Circle()).overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("QR").accessibilityIdentifier("friends.qr")
            }
            .padding(.horizontal, 18)
            searchBar.padding(.horizontal, 16).accessibilityIdentifier("friends.search")
        }
        .padding(.top, 15)
        .background(alignment: .top) {
            Rectangle().fill(.ultraThinMaterial).overlay(Color.black.opacity(0.5))
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                .padding(.bottom, -16).ignoresSafeArea(edges: .top)
                .opacity(scrollY > 16 ? 1 : 0).animation(.easeOut(duration: 0.3), value: scrollY > 16)
                .allowsHitTesting(false)
        }
    }

    // MARK: 今日の 一行

    /// 段階51:人数は 出さない。顔の 重ね(3つまで)+「あや、れなが撮った」(2人まで + ほか)
    private var todayLine: some View {
        HStack(spacing: 0) {
            let took = list.filter(\.hasShot)
            HStack(spacing: -8) {
                ForEach(Array(took.prefix(3)), id: \.id) { f in avatar(f, 26).overlay(Circle().strokeBorder(Color(hex: "0A0A0B"), lineWidth: 2)) }
            }
            .padding(.leading, 20).padding(.trailing, took.isEmpty ? 0 : 10)
            if let line = FriendsV68Rules.tookLine(names: took.map(\.name)) {
                Text(line).font(Typo.ui(600, 13.5)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                Text("きょうは まだ だれも 撮って いない").font(Typo.ui(600, 13.5)).foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 8)
            Text("9:00 OPEN").font(Typo.label(9.5)).tracking(1.1).foregroundStyle(.white.opacity(0.55)).padding(.trailing, 20)
        }.frame(height: 26)
    }

    // MARK: さがす(上に はりつく 検索欄)

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .bold)).foregroundStyle(HV.lime)
            TextField("", text: $query, prompt: Text(FriendSearchV170.placeholder).foregroundColor(LTColor.ink2))
                .font(Typo.ui(600, 16)).foregroundStyle(.white).tint(HV.lime).focused($searching).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { submitSearch() }                                    // F-D-23:さがすのは「検索」を 押した 時だけ
                .onChange(of: query) { _, v in if search.edit(v) { searchTask?.cancel() } }
            if !query.isEmpty { Button { Haptics.play(.tick); query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.45)).frame(width: 44, height: 44) }.buttonStyle(.plain) }
        }
        .padding(.leading, 18).padding(.trailing, query.isEmpty ? 18 : 4).frame(height: 54)
        .background(Color(hex: "1C1C1F").opacity(0.92), in: Capsule()).background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(searching ? HV.lime.opacity(0.65) : .white.opacity(0.08), lineWidth: 1.5))
        .shadow(color: searching ? HV.lime.opacity(0.08) : .clear, radius: 12)
        .animation(.easeOut(duration: 0.2), value: searching)
    }

    // 自分の ID カード
    private var idCard: some View {
        let handle = me?.username ?? ""
        let ink = Color(hex: "0B0C0D")
        return HStack(spacing: 12) {
            avatarMe.frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("あなたの ID").font(Typo.label(9)).tracking(1.5).foregroundStyle(ink.opacity(0.5))
                Text("@\(handle)").font(Typo.label(16.5)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(myName).font(ChekiFont.hand(16)).foregroundStyle(ink.opacity(0.75)).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { UIPasteboard.general.string = handle; Haptics.play(.success); copiedID = true; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copiedID = false } } label: { Image(systemName: copiedID ? "checkmark" : "doc.on.doc").font(.system(size: 14, weight: .semibold)).foregroundStyle(ink).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("ID を コピー")
            Button { Haptics.play(.tick); showsHandle = true } label: { Image(systemName: "pencil").font(.system(size: 14, weight: .semibold)).foregroundStyle(ink).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("ID を かえる")
            Button { Haptics.play(.click); showsMyQR = true } label: {
                HStack(spacing: 5) { Image(systemName: "qrcode").font(.system(size: 13, weight: .bold)); Text("QR").font(Typo.ui(800, 13)) }.foregroundStyle(HV.lime).padding(.horizontal, 12).frame(height: 44).background(ink, in: Capsule())
            }.buttonStyle(HVPress(scale: 0.95))
        }
        .padding(.horizontal, 14).padding(.vertical, 12).background(Color(hex: "F4F1EA"), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 16).padding(.top, 4)
        .sheet(isPresented: $showsHandle) { HandleChangeHost { _ in showsHandle = false } }
    }

    private var avatarMe: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: "61D278"), Color(hex: "EE5E9C")], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let d = me?.profileImageData ?? myAvatarData, let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill() } else { Text(String(myName.prefix(1))).font(Typo.ui(900, 20)).foregroundStyle(.white) }
        }.clipShape(Circle()).overlay(Circle().strokeBorder(.white, lineWidth: 2.5).padding(-1)).overlay(Circle().strokeBorder(HV.lime, lineWidth: 1.5).padding(-3))
    }

    // 3つの 道:QR を 読む ・ リンク ・ 連絡先
    /// v162:API モードは 招待リンク(`/i/<コード>`)を 作って から 共有シートを ひらく。作れなければ メッセージ
    private func shareMyLink() {
        guard !linkBusy else { return }
        linkBusy = true
        Task { @MainActor in
            defer { linkBusy = false }
            if let it = await FriendRules.shareItemAsync(myName: myName, recordName: myRecordName) { shareItems = [it] }
            else { Haptics.play(.warn); show(FriendRules.linkFailedMessage, .error) }
        }
    }

    private var pathsRow: some View {
        HStack(spacing: 8) {
            path("viewfinder", "QR を 読む", lime: true) { Haptics.play(.click); showsScan = true }
            path("link", "リンク", lime: false, busy: linkBusy) { Haptics.play(.tick); shareMyLink() }
            path("person.crop.circle", "連絡先", lime: false) { Haptics.play(.tick); show("連絡先は、ゆるした時だけ使います(じゅんび中)") }
        }.padding(.horizontal, 16).padding(.top, 10)
    }

    private func path(_ icon: String, _ title: String, lime: Bool, busy: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 22, weight: .semibold))
                Text(title).font(Typo.ui(800, 13)).lineLimit(1).minimumScaleFactor(0.7)
            }.foregroundStyle(lime ? HV.ink : .white).frame(maxWidth: .infinity).frame(height: 86)
                .background(lime ? HV.lime : Color(hex: "151517"), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shareBusyV164(busy)
        }.buttonStyle(HVPress(scale: 0.96))
    }

    // 検索の 結果(F-D-06:打っている 間は 注意だけ ・ さがしている 間は 回転 ・ 終わってから 結果か 理由)
    private var resultsBlock: some View {
        let hits = search.hits
        return VStack(alignment: .leading, spacing: 0) {
            Text(FriendSearchV170.exactNote).font(Typo.ui(600, 13)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 22).padding(.top, 2)
            switch search.phase {
            case .idle, .typing:
                EmptyView()
            case .searching:
                ProgressView().tint(HV.lime).frame(maxWidth: .infinity).padding(.top, 40).accessibilityLabel("さがしています")
            case .found:
                ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
                    hitRow(h, big: h.kind == .exact).padding(.horizontal, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    if h.kind == .exact && i + 1 < hits.count && hits[i + 1].kind != .exact {
                        Text("@\(HandleRules.normalize(query)) で はじまる ID").font(Typo.label(12)).tracking(1.5).foregroundStyle(LTColor.ink2).padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
                    }
                }
            case .notFound:
                searchMessage(FriendSearchV170.notFoundTitle, FriendSearchV170.notFoundSub, button: "リンクを送る", busy: linkBusy) { Haptics.play(.tick); shareMyLink() }
            case .mine:
                searchMessage(FriendSearchV170.mineTitle, nil, button: nil, busy: false) {}
            case .failed:
                searchMessage(FriendSearchV170.failedTitle, FriendSearchV170.failedSub, button: "もう一度", busy: false) { Haptics.play(.tick); submitSearch() }
            case .notID:
                searchMessage(FriendSearchV170.notIDTitle, nil, button: nil, busy: false) {}
            }
        }.animation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.26), value: hits.map(\.id))
    }

    /// 終わった 時の 1かたまり:何が 起きたか + 次に できる こと(ライムの ボタン 1つ)
    private func searchMessage(_ title: String, _ sub: String?, button: String?, busy: Bool, _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Text(title).font(Typo.title(30)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            if let sub { Text(sub).font(Typo.ui(600, 13)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center) }
            if let button {
                Button(action: action) { Text(button).font(Typo.ui(800, 14)).foregroundStyle(HV.ink).padding(.horizontal, 20).frame(height: 44).background(HV.lime, in: Capsule()).shareBusyV164(busy) }
                    .buttonStyle(.plain).disabled(busy)
            }
        }.frame(maxWidth: .infinity).padding(.top, 40).padding(.horizontal, 24)
    }

    private func hitRow(_ h: UserDirectoryService.Hit, big: Bool) -> some View {
        let p = h.profile
        let rel = SearchRelationV165.kind(relation: p.relation, sent: sentTo.contains(p.id), accepted: acceptedTo.contains(p.id), knownFriend: list.contains { $0.id == p.cloudKitUserRecordName })
        let sentAlready = rel == .requested
        let isFriend = rel == .friend
        let isIncoming = rel == .incoming
        let busy = busyIDs.contains(p.id)
        let size: CGFloat = big ? 64 : 48
        return HStack(spacing: 14) {
            ZStack {
                Circle().fill(Color(hex: "7FB0FF"))
                if let d = p.avatarData, let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill() } else { Text(String(p.name.prefix(1))).font(Typo.ui(800, size * 0.4)).foregroundStyle(HV.ink) }
            }.frame(width: size, height: size).clipShape(Circle()).overlay { if big { Circle().strokeBorder(HV.lime, lineWidth: 2.5).padding(-4) } }
            VStack(alignment: .leading, spacing: 3) {
                highlighted(p.name, query).font(Typo.ui(700, big ? 19 : 16)).lineLimit(1)
                highlighted("@" + p.username, "@" + HandleRules.normalize(query)).font(Typo.label(12.5)).lineLimit(1)
            }
            Spacer(minLength: 6)
            Button { if isFriend { openFriend(list.first { $0.id == p.cloudKitUserRecordName }) } else if isIncoming { approve(p) } else { sendRequest(p) } } label: {
                Text(SearchRelationV165.label(rel)).font(Typo.ui(800, 14)).foregroundStyle(isFriend || sentAlready ? .white.opacity(sentAlready ? 0.5 : 1) : HV.ink)
                    .opacity(busy ? 0 : 1)
                    .padding(.horizontal, 14).frame(minWidth: 72, minHeight: 44).background(isFriend ? Color.white.opacity(0.12) : (sentAlready ? Color.white.opacity(0.08) : HV.lime), in: Capsule())
                    .overlay { if busy { ProgressView().tint(HV.ink) } }
            }.buttonStyle(HVPress(scale: 0.95)).disabled(busy || sentAlready || (isFriend && list.first { $0.id == p.cloudKitUserRecordName } == nil) || (p.cloudKitUserRecordName == nil && !isFriend))
                .accessibilityLabel(busy ? "送っています" : SearchRelationV165.label(rel))
        }
        .padding(.horizontal, big ? 14 : 4).padding(.vertical, big ? 14 : 8)
        .background { if big { RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: "151517")).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(HV.lime.opacity(0.45), lineWidth: 1)) } }
        .padding(.top, big ? 6 : 0)
    }

    /// 一致した 部分は ライムの 字
    private func highlighted(_ text: String, _ q: String) -> Text {
        let key = q.lowercased().trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, let r = text.lowercased().range(of: key), text.lowercased().distance(from: text.lowercased().startIndex, to: r.lowerBound) == 0 else { return Text(text).foregroundColor(.white.opacity(text.hasPrefix("@") ? 0.55 : 1)) }
        let n = key.count
        return Text(String(text.prefix(n))).foregroundColor(HV.lime) + Text(String(text.dropFirst(n))).foregroundColor(.white.opacity(text.hasPrefix("@") ? 0.55 : 1))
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

    /// 段階51:検索の「友だち」を 押した 時。DM が 閉じて いる 間は カード(チャットは ひらかない)
    private func openFriend(_ f: HomeFriend?) {
        guard let f else { return }
        switch FriendsV68Rules.friendTap() {
        case .chat: chat = f
        case .card: Haptics.play(.sel); searching = false; cardFriend = f
        }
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

    // MARK: Requests

    private var requestsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Requests").font(Typo.title(28)).foregroundStyle(.white)
                Circle().fill(Color(hex: "FF3B30")).frame(width: 9, height: 9).offset(y: 3)
            }.frame(height: 28).padding(.leading, 20).padding(.top, 30)
            VStack(spacing: 0) {
                ForEach(Array(requests.enumerated()), id: \.element.id) { i, r in
                    requestRow(r)
                    if i < requests.count - 1 { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 74) }
                }
            }.padding(.horizontal, 16).padding(.top, 8)
        }
        // F-D-02 ・ F-G-08:失敗の 1行は この 画面の 知らせ(ltToastHost の LTToast)
    }

    /// F-D-08:申請の 行は 1つの 部品(FriendRequestRowV170:右はしに［承認する］・その 左に［断る］= 4秒 もどせる)。
    /// F-D-15:共通の 友だちの 顔。行を 押しても 何も ひらかない(この 画面の 今の まま)
    private func requestRow(_ r: FriendRequests.Request) -> some View {
        let name = r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName
        let secs = max(0, Int(Date().timeIntervalSince(r.createdAt)))
        let ago = secs >= 86400 ? "\(secs / 86400)d" : (secs >= 3600 ? "\(secs / 3600)h" : "\(max(1, secs / 60))m")
        return FriendRequestRowV170(id: r.fromUserID, name: name, handle: r.fromUsername, sub: ago,
                                    mutual: r.mutual.map(MutualFriendsV152.Face.from), avatarSize: 52,
                                    approve: { await FriendRequests.respond(to: r, accept: true, myName: myName) },
                                    onApproved: { withAnimation(.easeOut(duration: 0.3)) { _ = hidden.insert(r.id) }; Task { incoming = await FriendRequests.incoming() } },
                                    decline: { await FriendRequests.respond(to: r, accept: false, myName: myName) },
                                    onDeclined: { withAnimation(.easeOut(duration: 0.24)) { _ = hidden.insert(r.id) } })
            .padding(.horizontal, 7).padding(.vertical, 10).frame(minHeight: 76)
            .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    // MARK: Friends 一覧(撮った 人が 上)

    private var friendsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Friends").font(Typo.title(28)).foregroundStyle(.white)
                Spacer()
                // 段階51:「N SHOT TODAY」(撮った 人数)は 消した(友だちの 数を 出さない)
            }.frame(height: 28).padding(.horizontal, 20).padding(.top, requests.isEmpty ? 30 : 27)
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, f in
                    friendRow(f).hapticSection(f.id)
                    if i < shown.count - 1 { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 74) }
                }
            }.padding(.horizontal, 16).padding(.top, 8)
        }
    }

    private func friendRow(_ f: HomeFriend) -> some View {
        HStack(spacing: 0) {
            Button { Haptics.play(.sel); cardFriend = f } label: {
                HStack(spacing: 18) {
                    ZStack {
                        if f.hasShot {
                            ForEach(0..<3, id: \.self) { i in
                                Circle().trim(from: 0.02, to: 0.30).stroke(HV.lime, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(Double(i) * 120 - 90)).frame(width: 56, height: 56)
                            }
                        }
                        avatar(f, 46)
                    }.frame(width: 56, height: 56).padding(.leading, 5)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(f.name).font(Typo.ui(700, 17)).foregroundStyle(.white).lineLimit(1)
                        Text(f.hasShot ? "今日 撮った" : "まだ 撮って いない").font(Typo.ui(600, 12.5)).foregroundStyle(f.hasShot ? HV.lime : .white.opacity(0.55))
                    }
                    Spacer(minLength: 4)
                }
            }.buttonStyle(.plain)
            if f.hasShot { lockedWindows(f) }
            if FriendsV68Rules.showsChatButton() {          // 段階51:DM が 閉じて いる 間は 吹き出しを 出さない
                Button { Haptics.play(.sel); chat = f } label: {
                    Image(systemName: "bubble.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).background(.white.opacity(0.10), in: Circle())
                }.buttonStyle(HVPress(scale: 0.92)).padding(.leading, 8).accessibilityLabel("チャット")
            }
        }
        .padding(.trailing, 6).frame(height: 76)
    }

    /// 今日の 写真の ぼかした 小窓(30×40)。いちばん 上に 鍵。48px の ロック用 だけ 使う
    private func lockedWindows(_ f: HomeFriend) -> some View {
        let img = V64Images.image(key: "lw\(f.id)", data: f.mosaicTiny, maxPixel: 48)
        return ZStack(alignment: .leading) {
            ForEach(0..<3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(hex: "222222"))
                    .overlay { if let img { Image(uiImage: img).resizable().scaledToFill().saturation(0.7) } }
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
                    .frame(width: 30, height: 40).offset(x: CGFloat(i) * 18)
                    .overlay { if i == 2 { Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.white).offset(x: 36) } }
            }
        }.frame(width: 66, height: 40, alignment: .leading)
    }

    private var footer: some View {
        Group {
            if empty {
                Text("さいしょの\(LTCopy.wordFriend)を招待しよう。\nつながると、あしたの朝9:00にきのうを見せあえます。").font(Typo.ui(600, 13.5)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.top, 30)
            }
            // F-D-08:「友だちの数は、どこにも出ません。」は 消した
            Text("名前で見つかるのは「名前で見つかる」がオンの人だけ")
                .font(Typo.ui(600, 12)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.top, 28)
        }
    }

    // MARK: 部品

    private func avatar(_ f: HomeFriend, _ size: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(hex: ["61DD7A", "7FB0FF", "EE5E9C", "C8F25A", "B28CFF", "5AC8FF", "FFD25A"][abs(f.seed.hashValue) % 7]))
            if let img = V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 160) { Image(uiImage: img).resizable().scaledToFill() }
            else { Text(String(f.name.prefix(1))).font(Typo.ui(800, size * 0.4)).foregroundStyle(HV.ink) }
        }.frame(width: size, height: size).clipShape(Circle())
    }

    private func initialCircle(_ name: String, _ size: CGFloat, seed: String) -> some View {
        ZStack {
            Circle().fill(Color(hex: ["61DD7A", "7FB0FF", "EE5E9C", "C8F25A", "B28CFF", "5AC8FF", "FFD25A"][abs(seed.hashValue) % 7]))
            Text(String(name.prefix(1))).font(Typo.ui(800, size * 0.4)).foregroundStyle(HV.ink)
        }.frame(width: size, height: size)
    }

    // MARK: 処理(今ある ものを 呼ぶだけ)

    private func block(_ friend: HomeFriend) {
        Task {
            do { _ = try await ModerationService.blockUser(cloudKitUserRecordName: friend.id, displayName: friend.name, modelContext: modelContext); Haptics.play(.warn); show("\(friend.name)をブロックしました", .success) }
            catch { show("ブロックできませんでした", .error) }
        }
    }

    /// F-G-08:知らせは 1つの 部品(成功 2.5秒 ・ エラー 6秒 ・ 読み上げ つき)
    private func show(_ text: String, _ kind: LTToastKind = .note) { toastCenter.show(text, kind: kind) }
}

// MARK: - 自分の QR(大)。プロフィールの チェキを 裏返す 画面が できる まで、これで 見せる

private struct MyQRSheet: View {
    let name: String
    let link: String
    var body: some View {
        VStack(spacing: 18) {
            Text(name).font(Typo.ui(900, 22)).foregroundStyle(.white)
            MiniQR(text: link, box: 260)
            Text("会った\(LTCopy.wordFriend)に読んでもらう").font(Typo.ui(600, 13)).foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "0A0A0B"))
        .presentationDetents([.medium])
    }
}

// MARK: - 自分の QR(小)と 読み取りの 枠

private struct MiniQR: View {
    let text: String
    let box: CGFloat
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: box > 60 ? 18 : 12, style: .continuous).fill(Color(hex: "F4F1EA"))
            if let ui = QRImage.make(text) {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: box - (box > 60 ? 10 : 8), height: box - (box > 60 ? 10 : 8))
            }
        }
        .frame(width: box, height: box)
    }
}

/// 読み取りの 枠(4すみの かぎ + 上下に 動く 線 ・ 1.8秒)。見えない / Reduce Motion では 止める
private struct ScanFrame: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        PausableTimeline(minimumInterval: 1.0 / 30, paused: reduceMotion || scenePhase != .active, stopsForReduceMotion: true) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
            let k = reduceMotion ? 0.5 : (t < 0.5 ? t * 2 : (1 - t) * 2)
            ZStack {
                Corners().stroke(HV.lime, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).frame(width: size * 0.75, height: size * 0.75)
                Capsule().fill(HV.lime).frame(width: size * 0.8, height: 2)
                    .offset(y: (k - 0.5) * size * 0.7)
            }
            .frame(width: size, height: size)
        }
    }
    private struct Corners: Shape {
        func path(in r: CGRect) -> Path {
            let l = r.width * 0.28, c = r.width * 0.09
            var p = Path()
            for (sx, sy) in [(CGFloat(0), CGFloat(0)), (1, 0), (0, 1), (1, 1)] {
                let x = r.minX + sx * r.width, y = r.minY + sy * r.height
                let dx: CGFloat = sx == 0 ? 1 : -1, dy: CGFloat = sy == 0 ? 1 : -1
                p.move(to: CGPoint(x: x + dx * l, y: y))
                p.addLine(to: CGPoint(x: x + dx * c, y: y))
                p.addQuadCurve(to: CGPoint(x: x, y: y + dy * c), control: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x, y: y + dy * l))
            }
            return p
        }
    }
}

// MARK: - F-D-06 / F-D-23:検索欄の 状態(さがすのは キーボードの「検索」を 押した 時だけ)

enum FriendSearchV170 {
    enum Phase: Equatable { case idle, typing, searching, found, notFound, mine, failed, notID }

    static let placeholder = "@IDでさがす"
    static let exactNote = "IDをぜんぶ入れた人だけ出ます"
    static let notFoundTitle = "このIDの人はいません"
    static let notFoundSub = "招待リンクを送りましょう"
    static let mineTitle = "これはあなたのIDです"
    static let failedTitle = "つながりませんでした"
    static let failedSub = "電波をたしかめて、もう一度"
    static let notIDTitle = "@IDでさがしてください"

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
        case .found: hits.first.map { "\($0.profile.name)、@\($0.profile.username)が見つかりました" }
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
