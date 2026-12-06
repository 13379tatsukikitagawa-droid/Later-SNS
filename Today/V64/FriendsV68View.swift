import SwiftUI
import SwiftData

// P12-B(v68):Friends 画面(BeReal 型の 黒い 一覧)。見本:F01〜F04。
// データ ・ 申請 ・ チャット ・ ブロック ・ 通報の しくみは 今までの まま(`FriendRequests` `DirectMessageView` `ModerationService`)。
// Friendの 数は どこにも 出さない。キャラクターは 使わない。

extension Notification.Name { static let friendsSearchFocus = Notification.Name("friendsSearchFocus") }

struct FriendsV68View: View {
    let myName: String
    var myAvatarData: Data?
    let friends: [HomeFriend]
    let groups: [LaterGroup]
    let onClose: () -> Void
    var onOpenInviteToGroup: () -> Void = {}
    /// DEBUG の 見本どり 用(本番は nil ・ CloudKit から とる)
    var injectedRequests: [FriendRequests.Request]? = nil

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
    @State private var showsID = false
    @State private var idSeed = ""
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
    @State private var hits: [UserDirectoryService.Hit] = []
    @State private var searchingNow = false
    @State private var searchTask: Task<Void, Never>?
    @State private var sentTo: Set<UUID> = []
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
    private var tookCount: Int { list.filter(\.hasShot).count }
    private var empty: Bool { list.isEmpty }
    private var on: Bool { appeared || reduceMotion }

    var body: some View {
        ZStack(alignment: .top) {
            backdrop
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 62 + 44 + 10 + 54 + 14)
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
            header
            searchBar.padding(.horizontal, 16).offset(y: 62 + 44 + 10)
        }
        .background(Color(hex: "0B0B0C"))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .ltToastHost(.aboveBars(40), center: toastCenter)       // F-G-08:Home から ひらく 全画面は 下(下に 押す 物が ない 側)
        .task { blockedIDs = Set(((try? modelContext.fetch(FetchDescriptor<BlockedUser>())) ?? []).map(\.blockedCloudKitUserRecordName)) }
        .task { if let inj = injectedRequests { incoming = inj } else { incoming = await FriendRequests.incoming() } }
        .onAppear {
            guard !appeared else { return }
            Haptics.play(.sel)
            withAnimation(.easeOut(duration: 0.4)) { appeared = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.play(.tick) }
        }
        .fullScreenCover(isPresented: $showsMyQR) { SelfQRChekiHost(onScan: { showsMyQR = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showsScan = true } }, onClose: { showsMyQR = false }) }
        .onReceive(NotificationCenter.default.publisher(for: .friendsSearchFocus)) { _ in searching = true }
        .fullScreenCover(isPresented: $showsScan) { FriendQRScanView(myName: myName, friendCount: list.count, friendIDs: Set(list.map(\.id)), myUsername: me?.username ?? "", onSearchID: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { searching = true } }) }
        .sheet(isPresented: $showsID) {
            FriendIDSearchSheet(myName: myName, seed: idSeed, onQR: { showsMyQR = true }, onLink: { shareMyLink() }, onScan: { showsScan = true })
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { done in shareItems = nil; if done { Haptics.play(.success) } }.presentationDetents([.medium, .large])
        }
        .sheet(item: $chat) { f in DirectMessageView(friendID: f.id, friendName: f.name, friendAvatar: V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 160)) }
        .overlay {
            FriendCardOverlay(isPresented: Binding(get: { cardFriend != nil }, set: { if !$0 { cardFriend = nil } })) {
                if let f = cardFriend {
                    FriendCardV82Sheet(name: f.name, avatar: V64Images.image(key: "fa\(f.id)", data: f.avatarData ?? f.mosaicTiny, maxPixel: 320), tag: f.tag, city: f.city,
                                       times: f.hasShot ? [""] : [], mosaics: [V64Images.image(key: "lw\(f.id)", data: f.mosaicTiny, maxPixel: 96)],
                                       onChat: { cardFriend = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { chat = f } },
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

    // MARK: ヘッダー

    private var header: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.ultraThinMaterial).overlay(Color.black.opacity(0.5)).frame(height: 150)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                .opacity(scrollY > 16 ? 1 : 0).animation(.easeOut(duration: 0.3), value: scrollY > 16)
            Button { Haptics.play(.tick); onClose() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44)
                    .background(.white.opacity(0.14), in: Circle()).overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
            }.buttonStyle(HVPress(scale: 0.92)).offset(x: 18, y: 62).accessibilityLabel("もどる")
            Text("Friends").font(Typo.title(40)).foregroundStyle(.white).frame(height: 40, alignment: .leading).fixedSize().offset(x: 74, y: 66)
            Button { Haptics.play(.sel); showsMyQR = true } label: {
                Image(systemName: "qrcode").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44)
                    .background(.white.opacity(0.14), in: Circle()).overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
            }.buttonStyle(HVPress(scale: 0.92)).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 18).offset(y: 62).accessibilityLabel("QR")
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: 今日の 一行

    private var todayLine: some View {
        HStack(spacing: 0) {
            let took = list.filter(\.hasShot).prefix(3)
            HStack(spacing: -8) {
                ForEach(Array(took), id: \.id) { f in avatar(f, 26).overlay(Circle().strokeBorder(Color(hex: "0A0A0B"), lineWidth: 2)) }
            }
            .padding(.leading, 20).padding(.trailing, took.isEmpty ? 0 : 10)
            if tookCount > 0 {
                (Text("きょう ") + Text("\(tookCount)人").foregroundColor(HV.lime).fontWeight(.heavy) + Text("が 撮った")).font(Typo.ui(600, 13.5)).foregroundStyle(.white)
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
            TextField("", text: $query, prompt: Text("名前 か @ID で さがす").foregroundColor(LTColor.ink2))
                .font(Typo.ui(600, 16)).foregroundStyle(.white).tint(HV.lime).focused($searching).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onChange(of: query) { _, v in runSearch(v) }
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

    // 検索の 結果
    private var resultsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            if searchingNow && hits.isEmpty { ProgressView().tint(HV.lime).frame(maxWidth: .infinity).padding(.top, 40) }
            else if hits.isEmpty {
                VStack(spacing: 10) {
                    Text(LattagFriends.on ? (LattagFriends.isIDLike(query) ? SearchRelationV165.notFound : LattagFriends.nameSearchNote) : "見つかりません").font(Typo.title(30)).foregroundStyle(.white)
                    Text(LattagFriends.on ? "ID が ぴったり 合った ときだけ 見つかります。\nQR か リンクでも つながれます。" : "名前 か @ID を たしかめて ください。\n名前で 見つかるのは「名前で 見つかる」が オンの 人 だけです。").font(Typo.ui(600, 13)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
                    Button { Haptics.play(.tick); shareMyLink() } label: { Text("リンクを 送る").font(Typo.ui(800, 14)).foregroundStyle(HV.ink).padding(.horizontal, 20).frame(height: 44).background(HV.lime, in: Capsule()) }.buttonStyle(.plain)
                }.frame(maxWidth: .infinity).padding(.top, 50).padding(.horizontal, 24)
            } else {
                ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
                    hitRow(h, big: h.kind == .exact).padding(.horizontal, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    if h.kind == .exact && i + 1 < hits.count && hits[i + 1].kind != .exact {
                        Text("@\(HandleRules.normalize(query)) で はじまる ID").font(Typo.label(12)).tracking(1.5).foregroundStyle(LTColor.ink2).padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
                    }
                }
            }
        }.animation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.26), value: hits.map(\.id))
    }

    private func hitRow(_ h: UserDirectoryService.Hit, big: Bool) -> some View {
        let p = h.profile
        let rel = SearchRelationV165.kind(relation: p.relation, sent: sentTo.contains(p.id), accepted: acceptedTo.contains(p.id), knownFriend: list.contains { $0.id == p.cloudKitUserRecordName })
        let sentAlready = rel == .requested
        let isFriend = rel == .friend
        let isIncoming = rel == .incoming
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
            Button { if isFriend { chat = list.first { $0.id == p.cloudKitUserRecordName } } else if isIncoming { approve(p) } else { sendRequest(p) } } label: {
                Text(SearchRelationV165.label(rel)).font(Typo.ui(800, 14)).foregroundStyle(isFriend || sentAlready ? .white.opacity(sentAlready ? 0.5 : 1) : HV.ink)
                    .padding(.horizontal, 14).frame(minWidth: 72, minHeight: 44).background(isFriend ? Color.white.opacity(0.12) : (sentAlready ? Color.white.opacity(0.08) : HV.lime), in: Capsule())
            }.buttonStyle(HVPress(scale: 0.95)).disabled(sentAlready || (isFriend && list.first { $0.id == p.cloudKitUserRecordName } == nil) || (p.cloudKitUserRecordName == nil && !isFriend))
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

    private func runSearch(_ v: String) {
        searchTask?.cancel()
        let q = v.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { hits = []; searchingNow = false; return }
        searchingNow = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
            let r = await UserDirectoryService.searchUsers(q, blocked: blockedIDs, myRecordName: myRecordName)
            if Task.isCancelled { return }
            await MainActor.run { hits = r; searchingNow = false }
        }
    }

    /// v165:相手から 申請が 来ている 人を 検索で 見つけた 時の「承認する」
    private func approve(_ p: UserDirectoryService.DirectoryProfile) {
        guard let uid = p.cloudKitUserRecordName else { return }
        Haptics.play(.click)
        Task {
            let ok = await LattagFriends.acceptIncoming(fromUID: uid)
            // F-G-08:成功は ボタンが「友だち」に 変わる ことで 見せる(トーストは 出さない ・ 段階2 の 4か所と 同じ)。失敗は エラーの 知らせ(6秒)
            await MainActor.run { if ok { acceptedTo.insert(p.id); Haptics.play(.success) } else { Haptics.play(.warn); show(FriendActionV165.failedText, .error) } }
        }
    }

    private func sendRequest(_ p: UserDirectoryService.DirectoryProfile) {
        guard let rn = p.cloudKitUserRecordName else { return }
        Haptics.play(.click)
        Task {
            let ok = await FriendRequests.send(to: rn, toName: p.name, myName: myName, myUsername: me?.username ?? "")
            // F-G-08:成功は ボタンが「申請中」に 変わる ことで 見せる(トーストは 出さない)。失敗は エラーの 知らせ(6秒)
            await MainActor.run { if ok { sentTo.insert(p.id); Haptics.play(.success) } else { Haptics.play(.warn); show(FriendActionV165.failedText, .error) } }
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

    private func requestRow(_ r: FriendRequests.Request) -> some View {
        let name = r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName
        let secs = max(0, Int(Date().timeIntervalSince(r.createdAt)))
        let ago = secs >= 86400 ? "\(secs / 86400)d" : (secs >= 3600 ? "\(secs / 3600)h" : "\(max(1, secs / 60))m")
        return HStack(spacing: 14) {
            initialCircle(name, 52, seed: r.fromUserID)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(Typo.ui(700, 17)).foregroundStyle(.white).lineLimit(1)
                Text(r.fromUsername.isEmpty ? ago : "@\(r.fromUsername) ・ \(ago)").font(Typo.ui(600, 12.5)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            Spacer(minLength: 6)
            // F-D-02:返事が 来て 承認できて から 行を 消す(失敗は そのまま + 1行)。振動は 前の まま(押した 時 .click ・ 成功は Haptics .success)
            FriendActionButtonV165(title: LTCopy.actionApprove, spinner: HV.ink, pressHaptic: .click, perform: { await FriendRequests.respond(to: r, accept: true, myName: myName) },
                                   onSuccess: { withAnimation(.easeOut(duration: 0.3)) { _ = hidden.insert(r.id) }; Task { incoming = await FriendRequests.incoming() } }) { busy in
                Text(LTCopy.actionApprove).font(Typo.ui(800, 14)).foregroundStyle(HV.ink).lineLimit(1).fixedSize().opacity(busy ? 0 : 1).padding(.horizontal, 12).frame(minWidth: 64, minHeight: 44).background(HV.lime, in: Capsule())
            }.buttonStyle(HVPress(scale: 0.95))
            Button { Haptics.play(.soft); withAnimation(.easeOut(duration: 0.24)) { hidden.insert(r.id) } } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.85)).frame(width: 40, height: 40).background(.white.opacity(0.10), in: Circle())
            }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("あとで")
        }
        .padding(.horizontal, 7).frame(height: 76)
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    // MARK: Friends 一覧(撮った 人が 上)

    private var friendsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Friends").font(Typo.title(28)).foregroundStyle(.white)
                Spacer()
                if tookCount > 0 {
                    HStack(spacing: 5) { Circle().fill(LattagPalette.lime).frame(width: 5, height: 5); Text("\(tookCount) SHOT TODAY").font(Typo.label(9.5)).tracking(1.1).foregroundStyle(LattagPalette.lime) }
                }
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
            Button { Haptics.play(.sel); chat = f } label: {
                Image(systemName: "bubble.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).background(.white.opacity(0.10), in: Circle())
            }.buttonStyle(HVPress(scale: 0.92)).padding(.leading, 8).accessibilityLabel("チャット")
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
            Text("\(LTCopy.friendCountHidden)名前で見つかるのは「名前で見つかる」がオンの人だけ").font(Typo.ui(600, 12)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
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
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || scenePhase != .active)) { ctx in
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

// MARK: - ID で さがす(今ある `UserDirectoryService` + `FriendRequests.send`)

struct FriendIDSearchSheet: View {
    let myName: String
    var seed: String
    var username: String = ""
    var onQR: () -> Void = {}
    var onLink: () -> Void = {}
    var onScan: () -> Void = {}
    @State private var toastCenter = LTToastCenter()          // F-G-08:この シートの 知らせ(いちばん 上に 入れて 中身を ずらす)
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [UserDirectoryService.DirectoryProfile] = []
    @State private var searching = false
    @State private var sent: Set<UUID> = []
    @State private var accepted: Set<UUID> = []          // v165:検索から 承認した 人
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Add friends").font(Typo.ui(900, 28)).tracking(-1).foregroundStyle(Color(hex: "0B0C0D"))
                Spacer()
                if !username.isEmpty { Text("@\(username)").font(Typo.label(12)).foregroundStyle(Color(hex: "0B0C0D").opacity(0.5)) }
            }.padding(.top, 26)
            HStack(spacing: 8) {
                Text("@").font(Typo.ui(900, 17)).foregroundStyle(Color(hex: "24A03C"))
                TextField("", text: $text, prompt: Text("ID を そのまま 入力").foregroundColor(Color(hex: "0B0C0D").opacity(0.4))).font(Typo.label(16)).foregroundStyle(Color(hex: "0B0C0D"))
                    .textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused).submitLabel(.search).onSubmit { run() }
                Button { run() } label: { Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .bold)).foregroundStyle(.white).frame(width: 42, height: 42).background(Color(hex: "0B0C0D"), in: Circle()) }.buttonStyle(.plain)
            }.padding(.leading, 16).padding(.trailing, 5).frame(height: 52).background(Color(hex: "F0EEE8"), in: Capsule()).overlay(Capsule().strokeBorder(Color(hex: "0B0C0D"), lineWidth: 2))
            Text("知らない人には 見つからない ように、ID が ぴったり 合った ときだけ 出ます").font(Typo.ui(500, 13)).foregroundStyle(Color(hex: "0B0C0D").opacity(0.45)).lineSpacing(3)
            HStack(spacing: 8) {
                addTile("qrcode", "QR", green: true) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onQR() } }
                addTile("link", "Link", green: false) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onLink() } }
                addTile("viewfinder", "Scan", green: false) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onScan() } }
            }
            if searching { ProgressView().tint(.white).frame(maxWidth: .infinity) }
            ForEach(results) { p in
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Color(hex: "7FB0FF"))
                        if let d = p.avatarData, let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill() } else { Text(String(p.name.prefix(1))).font(Typo.ui(800, 18)).foregroundStyle(HV.ink) }
                    }.frame(width: 46, height: 46).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) { Text(p.name).font(Typo.ui(700, 16)).foregroundStyle(Color(hex: "0B0C0D")); Text("@\(p.username)").font(Typo.ui(600, 12.5)).foregroundStyle(Color(hex: "0B0C0D").opacity(0.55)) }
                    Spacer()
                    let rel = SearchRelationV165.kind(relation: p.relation, sent: sent.contains(p.id), accepted: accepted.contains(p.id), knownFriend: false)
                    Button { if rel == .incoming { approve(p) } else { send(p) } } label: {
                        Text(SearchRelationV165.label(rel)).font(Typo.ui(800, 14)).foregroundStyle(HV.ink).frame(minWidth: 64, minHeight: 38).padding(.horizontal, 6).background(rel == .add || rel == .incoming ? HV.lime : Color.white.opacity(0.4), in: Capsule())
                    }.disabled(rel == .friend || rel == .requested || p.cloudKitUserRecordName == nil)
                }
            }
            if !searching && results.isEmpty && !text.isEmpty { Text(LattagFriends.on && !LattagFriends.isIDLike(text) ? "\(LattagFriends.nameSearchNote)(英小文字・数字・_ .)" : LattagFriends.on ? SearchRelationV165.notFound : "見つかりませんでした。ID を たしかめて ください。").font(Typo.ui(600, 13)).foregroundStyle(Color(hex: "0B0C0D").opacity(0.6)) }
            Spacer()
            Text("申請して、承認されたら つながる ・ 数は 出ません").font(Typo.ui(500, 13)).foregroundStyle(Color(hex: "0B0C0D").opacity(0.45)).frame(maxWidth: .infinity).padding(.bottom, 14)
        }
        .padding(.horizontal, 22).background(Color.white.ignoresSafeArea()).environment(\.colorScheme, .light)
        .ltToastHost(.underBar, center: toastCenter)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        .onAppear { text = seed.hasPrefix("@") ? String(seed.dropFirst()) : seed; focused = true; if !text.isEmpty { run() } }
    }

    private func addTile(_ icon: String, _ title: String, green: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tick); action() } label: {
            VStack(spacing: 8) { Image(systemName: icon).font(.system(size: 22, weight: .semibold)); Text(title).font(Typo.title(20)) }
                .foregroundStyle(green ? .white : Color(hex: "0B0C0D")).frame(maxWidth: .infinity).frame(height: 74)
                .background(green ? Color(hex: "24A03C") : Color(hex: "F0EEE8"), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }.buttonStyle(HVPress(scale: 0.96))
    }

    private func run() {
        let q = text.trimmingCharacters(in: .whitespaces); guard !q.isEmpty else { return }
        searching = true
        Task { results = await UserDirectoryService.search(usernamePrefix: q); searching = false }
    }

    private func approve(_ p: UserDirectoryService.DirectoryProfile) {
        guard let uid = p.cloudKitUserRecordName else { return }
        Haptics.play(.click)
        Task {
            let ok = await LattagFriends.acceptIncoming(fromUID: uid)
            // F-G-08:成功は ボタンが「友だち」に 変わる ことで 見せる。失敗は エラーの 知らせ(6秒 ・ 読み上げ)
            if ok { accepted.insert(p.id); Haptics.play(.success) } else { Haptics.play(.warn); toastCenter.show(FriendActionV165.failedText, kind: .error) }
        }
    }

    private func send(_ p: UserDirectoryService.DirectoryProfile) {
        guard let rn = p.cloudKitUserRecordName else { return }
        Haptics.play(.click)
        Task {
            let ok = await FriendRequests.send(to: rn, toName: p.name, myName: myName)
            // F-G-08:成功は ボタンが「申請中」に 変わる ことで 見せる。失敗は エラーの 知らせ(6秒 ・ 読み上げ)
            if ok { sent.insert(p.id); Haptics.play(.success) } else { Haptics.play(.warn); toastCenter.show(FriendActionV165.failedText, kind: .error) }
        }
    }
}

extension View {
    /// 開く とき 下から 16pt(0.46秒 ・ 45ms ずつ)
    func rise(_ on: Bool, _ i: Int) -> some View {
        offset(y: on ? 0 : 16).opacity(on ? 1 : 0).animation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.46).delay(0.045 * Double(i)), value: on)
    }
}
