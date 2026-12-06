import SwiftUI
import SwiftData

/// 実際の アプリの 状態(TodayView が 決めて 渡す 値)を、V64 の 画面(HomeV64View)が 読む 形に うつす。
/// Friendの 今日の 写真は 「ひらく 前は 小さな モザイク(mosaicTiny)だけ」。元の 写真は 使わない(PROMPT_v64 §3)。
struct HomeV64Host: View {
    let src: HomeViewSwitch
    @State private var sessionStart = Date()
    @Environment(\.scenePhase) private var scenePhase
    /// 段階7(F-B-06):画面に もどった 時に「今」を 読みなおす 合図
    @State private var wakeTick = 0
    @State private var showYesterday = false
    @State private var showProfileOverYesterday = false
    @State private var showRequests = false
    @State private var showInbox = false
    @State private var tripInviteCount = 0
    @State private var showDevelop = false
    @State private var chatWith: (id: String, name: String)?
    @State private var incoming: [FriendRequests.Request] = []
    @State private var requestsFailed = false            // F-G-04:申請を 読めなかった(incoming は 前に 読めた 分)
    // v95-9:4つの ボタンは それぞれ 別の 画面
    @State private var showShare = false
    @State private var showFriendsSheet = false
    @State private var showInviteCard = false
    @State private var shareBusy = false             // v164:カードを 上げている 間
    @State private var serverInviteURL: URL?        // 招待リンク(lattag-server・DEBUG の API モードだけ)
    @State private var preparedShare: LattagShareItem?   // F-D-03:行き先で direct / story を 分ける 共有の 中身(openShare で 作る)
    @State private var showIconPicker = false          // v148 S6:招待カードの「写真を変える」(= プロフィールの 写真を 変える)
    @State private var showInvite = false
    @State private var showSelfQR = false
    @State private var showScan = false
    // v143:自分の きのうの ビューア ・ ストーリー(シェアカード)
    @State private var showMine = false
    @State private var qrTripID: UUID?
    @State private var showContacts = false
    /// v147 S5:その 人の プロフィール(Home の 投稿・ストーリー・Friends シート・通知から)
    @State private var profileID: String?
    @Query private var allGroups: [LaterGroup]
    @State private var storyCard: MyYesterdayViewerV143.Item?
    @Environment(\.modelContext) private var modelContext
    /// v96:ウィジェットから 来た 行き先
    @State private var widgetRoute = WidgetRouteStore.shared
    @Query private var profiles: [UserProfile]
    @Query private var blockedUsers: [BlockedUser]
    /// v108 §5-2:LINE などへ 送る 文(Friend)。ID が 無い 時は 今までの リンク
    private var myShare: [Any] {
        let me = UserProfile.current(from: profiles)
        let h = HandleRules.normalize(me?.username ?? "")
        if SocialBackend.isAPI, let item = preparedShare { return [item] }   // F-D-03:行き先で 分ける(direct だけの 物は 作らない)
        guard !SocialBackend.isAPI else { return [LattagShareItem(text: "\(Brand.name) で Friendに なろう\n\(myLink.absoluteString)", title: "Lattag の Friend申請", url: myLink)] }   // v162:招待リンクが ない 時も 古い firebaseapp.com には 落とさない
        guard !h.isEmpty, let text = ShareTextV108.friend(name: me?.name ?? "", handle: h) else { return [LattagShareItem(text: myLink.absoluteString, title: "Lattag の Friend申請", url: myLink)] }
        return [LattagShareItem.friend(text: text, name: me?.name ?? "")]
    }
    private var myShareText: String {
        let me = UserProfile.current(from: profiles)
        let h = HandleRules.normalize(me?.username ?? "")
        if let u = inviteURL, SocialBackend.isAPI { return ShareTextV108.friend(name: me?.name ?? "", link: u) }
        if SocialBackend.isAPI { return myLink.absoluteString }
        return ShareTextV108.friend(name: me?.name ?? "", handle: h) ?? myLink.absoluteString
    }
    /// v162:招待リンク(`/i/<コード>`)。いま おぼえて いる もの(なければ 先に 読んだ もの)
    private var inviteURL: URL? { LattagInvite.cachedLink ?? serverInviteURL }
    /// 共有・コピー・QR・連絡先・ストーリーを ひらく 前に 招待リンクを 用意する。できなければ「リンクを 作れませんでした」を 出して ひらかない(古い リンクには 落とさない)
    private func withInviteLink(_ then: @escaping () -> Void) {
        guard SocialBackend.isAPI else { then(); return }
        Task { @MainActor in
            // F-G-03:毎回 LattagInvite から 読む(おぼえて いれば すぐ)。作りなおした あとに 前の(止めた)リンクへ 落ちない
            if let u = await LattagInvite.myLink(timeout: 5) { serverInviteURL = u; then() }
            else { LTHaptics.play(.warning); src.layerActions.toastError(FriendRules.linkFailedMessage) }
        }
    }
    /// v164:共有シートを ひらく 前に 招待リンクを 用意して、カードを 描いて 上げる(3秒まで・失敗しても つづける)
    private func openShare(_ then: @escaping () -> Void) {
        guard !shareBusy else { return }
        guard SocialBackend.isAPI else { then(); return }
        shareBusy = true
        Task { @MainActor in
            // F-D-03:direct と story の 両方(ちがう リンク)が そろった 時だけ ひらく。作れなければ ひらかない(direct を SNS に 流さない)
            let item = await FriendRules.inviteShareItem(myName: UserProfile.current(from: profiles)?.name ?? "")
            shareBusy = false
            guard let item else { preparedShare = nil; LTHaptics.play(.warning); src.layerActions.toast(FriendRules.linkFailedMessage); return }
            preparedShare = item
            if let u = item.url { serverInviteURL = u }
            then()
        }
    }
    /// v165:Friend が ふえた 時の「〇〇と友だちになりました」(1回 だけ。画面が ひらいて いる 時に 出す)
    private func showFriendAnnounce() {
        guard UIApplication.shared.applicationState == .active, let m = FriendAnnounceStoreV165.takePendingMessage() else { return }
        LTHaptics.play(.posted)
        src.layerActions.toast(m)
    }
    private var myLink: URL {
        if let u = inviteURL, SocialBackend.isAPI { return u }
        if SocialBackend.isAPI { return URL(string: "https://\(AppLinks.inviteHost ?? "lattag.app")/")! }     // 招待リンクが まだ ない 間の 表示だけ(トップページ)。共有は withInviteLink で 止める
        let me = UserProfile.current(from: profiles)
        return FriendRules.shareLink(recordName: CloudKitManager.current?.currentUserRecordName ?? me?.cloudKitUserRecordName ?? me?.username ?? "")
    }

    var body: some View {
        // 段階7(F-B-06):30秒ごとに 読まない。読みなおすのは 次の 9:00 と 0:00 ・ 画面に もどった 時だけ(残り時間は 部品が 自分で 動く)
        let _ = wakeTick
        TimelineView(.explicit(HomeClockV170.homeSchedule())) { ctx in
            HomeV134View(input: makeYesterdayInput(now: max(HomeClockV170.now(), ctx.date.addingTimeInterval(HomeClockV170.offset))), actions: makeHomeActions(), startTab: widgetStartTab)
        }
        .onChange(of: scenePhase) { _, p in if p == .active { wakeTick += 1 } }
        .onReceive(NotificationCenter.default.publisher(for: .openDevelopingV148)) { _ in if src.shotsToday > 0 { showDevelop = true } }
        .environment(\.openProfileV147, { id in openFriendProfile(id) })
        .environment(\.profileBuilderV147, { id, close in friendProfileView(id, close: close) })
        .friendProfileCoverV147(id: $profileID)
        .accessibilityElement(children: .contain)
        .task { await refreshRequests(); syncPeople() }
        .task { if SocialBackend.isAPI { await FriendFeedStore.shared.refresh("Home を ひらいた") } }   // F-G-04:読めたか(失敗の しるし)を 今に そろえる
        .onReceive(NotificationCenter.default.publisher(for: .lattagFriendAnnounce)) { _ in showFriendAnnounce() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in showFriendAnnounce() }
        .onAppear { showFriendAnnounce() }
        .task { if SocialBackend.isAPI { serverInviteURL = await LattagInvite.myLink() } }
        .onReceive(NotificationCenter.default.publisher(for: .lattagInviteRegenerated)) { _ in serverInviteURL = nil; preparedShare = nil }   // F-G-03:止めた リンクを 持たない       // 先読み(キャッシュに のる。共有を 押した 時に 待たせない)
        .onReceive(NotificationCenter.default.publisher(for: .lattagFriendsChanged)) { _ in Task { await refreshRequests(); syncPeople() } }
        .onReceive(NotificationCenter.default.publisher(for: ConnectivityMonitor.changed)) { n in       // F-G-04:電波が もどったら 自動で 取りなおす
            guard n.userInfo?["online"] as? Bool ?? false else { return }
            Task { await refreshRequests(); await CloudKitManager.current?.handleRemoteNotification() }
        }
        .onAppear {
            openWidgetRoute(); if TripLinkInbox.pending != nil { showInbox = true }
            #if DEBUG
            if let id = UserDefaults.standard.string(forKey: "debugProfileID"), !id.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { profileID = id } }   // シミュレーター確認用:起動引数 -debugProfileID <uid>
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: .tripLinkOpened)) { _ in showInbox = true }
        .onChange(of: widgetRoute.pending) { _, _ in openWidgetRoute() }
        .fullScreenCover(isPresented: $showInbox) {
            InboxV108View(myName: src.avatarName, onChanged: { Task { await refreshRequests() } }, onOpenFriends: { showInbox = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showFriendsSheet = true } },
                          onOpenChat: { id, name in chatWith = (id, name) })
        }
        .sheet(isPresented: $showRequests) { FriendRequestsView(myName: src.avatarName) { Task { await refreshRequests() } } }
        .sheet(isPresented: Binding(get: { chatWith != nil }, set: { if !$0 { chatWith = nil } })) { if let c = chatWith { DirectMessageView(friendID: c.id, friendName: c.name) } }
        .fullScreenCover(isPresented: $showInvite) {
            InviteV134View(name: UserProfile.current(from: profiles)?.name ?? src.avatarName,
                           photos: src.layerData.yesterday.prefix(4).map { c in V64Images.image(key: "inv\(c.id)", data: c.imageData ?? c.mosaicTiny, maxPixel: 200) },
                           onSend: { openShare { showInvite = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showShare = true } } },
                           onCopy: { withInviteLink { UIPasteboard.general.string = myShareText } },
                           onQR: { showInvite = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showSelfQR = true } },
                           onClose: { showInvite = false }, busy: shareBusy)
        }
        .sheet(isPresented: $showInviteCard) {
            let me = UserProfile.current(from: profiles)
            InviteCardSheetV136(name: me?.name ?? src.avatarName, handle: HandleRules.normalize(me?.username ?? ""), link: myLink, text: myShareText,
                                tags: me?.selfTags ?? [], photo: me?.profileImageData.flatMap { UIImage(data: $0) },
                                onChangePhoto: { showIconPicker = true })
                .sheet(isPresented: $showIconPicker) { iconPicker }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
        .sheet(isPresented: $showFriendsSheet) {
            FriendsSheetV134(input: makeYesterdayInput(now: Date()), actions: makeHomeActions()) { showFriendsSheet = false }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
        .fullScreenCover(isPresented: $showMine) {
            MyYesterdayViewerV143(user: UserProfile.current(from: profiles), now: Date(), onClose: { showMine = false }, onToast: { src.layerActions.toast($0) },
                                  onStory: { item in showMine = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { storyCard = item } })
        }
        .fullScreenCover(isPresented: Binding(get: { qrTripID != nil }, set: { if !$0 { qrTripID = nil } })) {
            if let id = qrTripID, let group = allGroups.first(where: { $0.id == id }) {
                TripQRChekiHostV147(group: group, me: UserProfile.current(from: profiles)) { qrTripID = nil }
            }
        }
        .sheet(isPresented: $showContacts) {
            ContactInviteV144View(link: myLink.absoluteString, onSearchID: { openSearch() }, onShowQR: { showSelfQR = true }) { showContacts = false }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
        .fullScreenCover(item: $storyCard) { item in
            ShareCardScreenV134(image: item.image, captured: item.captured, tag: item.tag) { storyCard = nil }
        }
        .sheet(isPresented: $showShare) { ShareSheet(activityItems: myShare) { _ in showShare = false }.presentationDetents([.medium, .large]) }
        .overlay(alignment: .bottom) {
            if shareBusy && !showInvite {          // v164:招待の シートの 外から 押した 時の 小さな 読みこみ中
                ProgressView().controlSize(.small).tint(.white).padding(12).background(.black.opacity(0.6), in: Circle()).padding(.bottom, 96).transition(.opacity)
            }
        }
        .fullScreenCover(isPresented: $showSelfQR) { SelfQRChekiHost(onScan: { showSelfQR = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showScan = true } }, onClose: { showSelfQR = false }) }
        .fullScreenCover(isPresented: $showScan) {
            FriendQRScanView(myName: src.avatarName, friendCount: src.layerData.friends.filter { !$0.isMe }.count, friendIDs: Set(src.layerData.friends.map(\.id)), myUsername: UserProfile.current(from: profiles)?.username ?? "", onSearchID: { openSearch() })
        }
        .fullScreenCover(isPresented: $showDevelop) {
            DevelopingHostV145(shots: src.todayShots, onClose: { showDevelop = false }, onShoot: { showDevelop = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { makeActions().shoot() } })      // v145:気配だけの 現像中
        }
        .fullScreenCover(isPresented: $showYesterday) {
            YesterdayV64View(input: makeYesterdayInput(now: Date()), actions: makeYesterdayActions())
                .fullScreenCover(isPresented: $showProfileOverYesterday) {
                    ProfileV82Host(onBack: { showProfileOverYesterday = false }, onShoot: { showProfileOverYesterday = false; showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { CaptureRequestStore.shared.pendingRequestID = UUID() } })
                }
        }
    }

    /// プロフィールの 写真を 変える(ProfileV82Host と 同じ 保存)
    @ViewBuilder private var iconPicker: some View {
        let me = UserProfile.current(from: profiles)
        let cur = me?.profileImageData.flatMap { UIImage(data: $0) }
        let recent = IconPickerV81Sheet.recent(from: me?.photos ?? [])          // F-E-02:ひらいた 写真だけ(まだの 分は 鍵)
        IconPickerV81Sheet(name: me?.name ?? "", current: cur, recent: recent, onSave: { data in
            guard let user = me else { return }
            user.profileImageData = data; user.profileUpdatedAt = Date(); try? modelContext.save()
            if let cloud = CloudKitManager.current { for g in user.groups { cloud.markForUpload(userProfile: user, in: g) } }
            Task { await UserDirectoryService.publish(user) }
        }, onClose: { showIconPicker = false }).presentationDetents([.large]).presentationBackground(Color(hex: "141516"))
    }

    // MARK: v147 プロフィール

    /// 今の データ(Friend・投稿・リクエスト)を PeopleStore に 入れる。名前と 写真が わかる 人だけ
    private func syncPeople() {
        let input = makeYesterdayInput(now: Date())
        let store = PeopleStoreV147.shared
        for f in input.friendList { store.upsert(PersonV147(id: f.id, name: f.name, avatar: f.avatar, relation: .friend)) }
        for p in input.posts where !p.friendID.isEmpty { store.upsert(PersonV147(id: p.friendID, name: p.name, avatar: p.avatar, relation: .friend)) }
        for r in input.requestItems { store.upsert(PersonV147(id: r.id, name: r.name, relation: .incoming)) }
    }

    private func openFriendProfile(_ id: String) {
        guard !id.isEmpty else { src.onOpenProfile(); return }                        // 自分は 自分の Profile
        syncPeople()
        guard PeopleStoreV147.shared.person(id) != nil else { return }
        profileID = id
    }

    private func friendProfileView(_ id: String, close: @escaping () -> Void) -> AnyView {
        syncPeople()
        let input = makeYesterdayInput(now: Date())
        let post = input.posts.first { $0.friendID == id }
        var a = FriendProfileActionsV147()
        a.openStory = { pid in close(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .openStoryV147, object: pid) } }
        a.request = { pid in   // F-D-02:返事を 返す(結果を すてない)
            guard let p = PeopleStoreV147.shared.person(pid) else { return false }
            return await FriendRequests.send(to: pid, toName: p.name, myName: src.avatarName)
        }
        a.accept = { pid in await approveRequest(pid) }
        a.decline = { pid in makeActions().dismissRequest(pid) }
        a.unfriend = { pid in Task { _ = await FriendCloud.disconnect(from: pid) } }
        a.block = { pid in Task { if let p = PeopleStoreV147.shared.person(pid) { _ = try? await ModerationService.blockUser(cloudKitUserRecordName: pid, displayName: p.name, modelContext: modelContext) } } }
        return AnyView(FriendProfileV147View(personID: id, hasNewStory: post?.published == true, hasPendingStory: post != nil && post?.published == false, actions: a, onClose: close))
    }

    /// 来て いる 申請を さがす。id は 申請の id でも 相手の uid でも よい(お知らせ・プロフィールからは uid で 来る。FriendProfileEnvV147 と 同じ きまり)
    private func incomingRequest(_ id: String) -> FriendRequests.Request? {
        incoming.first { $0.id == id || $0.fromUserID == id }
    }

    /// F-D-02:来て いる 申請を 承認する。サーバーが 受けたら true(結果を すてない)。一覧の 取りなおしは 返事の あと 裏で
    private func approveRequest(_ id: String) async -> Bool {
        guard let r = incomingRequest(id) else { return false }
        let ok = await FriendRequests.respond(to: r, accept: true, myName: src.avatarName)
        Task { await refreshRequests() }
        return ok
    }

    /// 申請を とりにいく(承認された 返事が あれば こちら側の つながりも つくる)
    private func refreshRequests() async {
        await FriendRequests.syncAccepted(myName: src.avatarName)
        // F-G-04:読めなかった 時は 前の 分を のこして「読みこめませんでした」(空として 扱わない)
        let r = LoadStateRulesV170.merge(previous: incoming, result: await FriendRequests.incomingResult())
        incoming = r.value ?? []; requestsFailed = r.failed
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugRequestsFailed") { requestsFailed = true }   // 見本どり 用
        #endif
        if !incoming.isEmpty { NotifAskCenter.post(.friend) }   // v111 §8-1:はじめて 申請を 受けた 時
        tripInviteCount = await FriendCloud.inbox().filter { $0.status == .pending }.count
    }

    // MARK: Lattag yesterday(P06)

    private func makeYesterdayInput(now: Date) -> YesterdayV64Input {
        var y = YesterdayV64Input()
        let L = src.layerData
        let df = DateFormatter(); df.dateFormat = "HH:mm"
        y.shotsUsed = min(FilmRoll.shotsPerDay, src.shotsToday)
        y.now = now
        y.avatar = src.avatarImage
        y.inboxCount = incoming.count + tripInviteCount
        y.cells = L.yesterday.map { c in
            .init(id: c.id, photo: image(c.imageData, "yd\(c.id)", max: 480) ?? image(c.mosaicTiny, "ym\(c.id)", max: 160), name: c.authorName, time: c.imageData == nil ? nil : df.string(from: c.captureDate), tag: c.tag)
        }
        y.todayPhoto = UserProfile.current(from: profiles).flatMap { u in u.photos.filter { Calendar.current.isDateInToday($0.captureDate) }.max(by: { $0.captureDate < $1.captureDate }) }.flatMap { image($0.imageData, "tp\($0.id)", max: 240) }
        y.friendCount = L.friends.filter { !$0.isMe }.count
        y.shotFriends = L.friends.filter { !$0.isMe && $0.hasShot }.count
        y.avatarName = src.avatarName
        y.trips = TripHubRules.items(from: src.groups, now: now)
        if let first = L.yesterday.first { y.dateLabel = Self.dateLabel(first.captureDate, now: now) }
        // v76:Friend 1人 = 1つの 投稿(大きな 1枚 + 小さな 2枚)。自分の 3枚は「あなたの きのう」
        func photo(_ c: HomeYesterdayCard) -> YesterdayV64Input.Photo { .init(id: c.id, image: image(c.imageData, "yd\(c.id)", max: 640) ?? image(c.mosaicTiny, "ym\(c.id)", max: 160), time: c.imageData == nil ? "" : df.string(from: c.captureDate), tag: c.tag, music: c.musicTitle.map { MusicPick(title: $0, artist: c.musicArtist ?? "", artworkURL: c.musicArtworkURL, link: c.musicLink, service: .apple) }, captured: c.captureDate, opened: c.imageData != nil) }
        let mine = L.yesterday.filter { $0.authorName == src.avatarName }
        y.mine = mine.sorted { $0.captureDate < $1.captureDate }.map(photo)
        var order: [String] = []
        var byAuthor: [String: [HomeYesterdayCard]] = [:]
        for c in L.yesterday where c.authorName != src.avatarName { if byAuthor[c.authorName] == nil { order.append(c.authorName) }; byAuthor[c.authorName, default: []].append(c) }
        let others = L.friends.filter { !$0.isMe }
        y.posts = order.map { name in
            let cs = (byAuthor[name] ?? []).sorted { $0.captureDate > $1.captureDate }
            let f = others.first { $0.name == name }
            let last = cs.first?.captureDate
            return .init(id: name, name: name, avatar: f.flatMap { image($0.avatarData, "av\($0.id)", max: 96) ?? image($0.mosaicTiny, "mt\($0.id)", max: 96) },
                         place: f?.city ?? "", when: last.map { "きのう \(df.string(from: $0))" } ?? "きのう", photos: cs.prefix(3).map(photo), caption: nil, reactors: [], published: true, friendID: f?.id ?? "")
        } + others.filter { f in !order.contains(f.name) }.map { f in
            YesterdayV64Input.Post(id: f.id, name: f.name, avatar: image(f.avatarData, "av\(f.id)", max: 96) ?? image(f.mosaicTiny, "mt\(f.id)", max: 96), photos: [], caption: nil, published: false, friendID: f.id)
        }
        // 通知:来て いる Friend申請 + きのうが ひらいた 合図(リアクション ・ コメントの 通知は データが できたら 足す)
        y.notices = incoming.prefix(5).map { r in
            let secs = max(0, Int(now.timeIntervalSince(r.createdAt)))
            let ago = secs >= 86400 ? "\(secs / 86400)日" : (secs >= 3600 ? "\(secs / 3600)時間" : "\(max(1, secs / 60))分")
            return .init(id: r.id, name: r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName, avatar: nil, text: LTCopy.friendRequestReceived, time: ago, isNew: true, approveID: r.id)
        }
        if !L.yesterday.isEmpty { y.notices.append(.init(id: "opened", kind: .lattag, name: "Lattag", avatar: nil, text: "きのうの \(mine.count)枚が ひらきました", time: "9:00")) }
        y.requestCount = incoming.count
        // v134
        y.shotTimes = src.todayShots.map(\.takenAt)
        let ywin = DailyWindow.yesterday(for: now)
        let myYesterday = (UserProfile.current(from: profiles)?.photos ?? []).filter { $0.captureDate >= ywin.open && $0.captureDate < ywin.close }
        y.myYesterdayTimes = Dictionary(myYesterday.map { ($0.dedupeKey, $0.captureDate) }, uniquingKeysWith: { a, _ in a }).values.sorted()
        y.tripBadge = tripInviteCount
        y.requestItems = incoming.map { r in .init(id: r.id, name: r.fromName.isEmpty ? "Friend" : r.fromName, sub: r.fromUsername.isEmpty ? "" : "@\(r.fromUsername)") }
        y.requestsFailed = requestsFailed
        y.friendList = others.map { f in .init(id: f.id, name: f.name, avatar: image(f.avatarData, "av\(f.id)", max: 96) ?? image(f.mosaicTiny, "mt\(f.id)", max: 96)) }
        return y
    }

    /// v134:Home に そのまま 出す 画面の 行き先(きのうの 画面は もう 別に ひらかない)
    private var widgetStartTab: Int { 0 }

    private func makeHomeActions() -> YesterdayV64Actions {
        var a = YesterdayV64Actions()
        let groups = Dictionary(src.layerData.yesterday.map { ($0.id, $0.groupID) }, uniquingKeysWith: { f, _ in f })
        a.openPhoto = { id in if let g = groups[id] { src.layerActions.openYesterdayPhoto(g, id) } }
        a.addFriends = src.layerActions.openFriends; a.openFriends = src.layerActions.openFriends; a.openRequests = { showInbox = true }
        a.openInviteCard = { withInviteLink { showInviteCard = true } }
        a.shoot = { makeActions().shoot() }
        a.openProfile = src.onOpenProfile
        a.scanQR = { showScan = true }
        a.openMyYesterday = { showMine = true }
        a.openTripQR = { qrTripID = $0 }
        a.openContacts = { withInviteLink { showContacts = true } }
        a.inviteLink = { myLink.absoluteString }
        a.showQR = { showSelfQR = true }
        a.shareLink = { openShare { showShare = true } }
        a.searchByID = { openSearch() }
        a.toast = src.layerActions.toast
        a.toastError = src.layerActions.toastError
        a.openChat = { id, name in guard DirectMessages.isEnabled else { return }; chatWith = (id, name) }
        a.openTrip = { id in src.onOpenChat(id) }
        a.newTrip = { src.onCreateGroup() }
        a.joinKey = { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.scan) }   // v143:QRで参加
        a.approve = { id in await approveRequest(id) }
        a.reloadRequests = { Task { await refreshRequests() } }
        a.dismissRequest = { id in Task { if let r = incomingRequest(id) { _ = await FriendRequests.respond(to: r, accept: false, myName: src.avatarName); await refreshRequests() } } }
        return a
    }

    private func makeYesterdayActions() -> YesterdayV64Actions {
        var a = YesterdayV64Actions()
        let groups = Dictionary(src.layerData.yesterday.map { ($0.id, $0.groupID) }, uniquingKeysWith: { f, _ in f })
        a.close = { showYesterday = false }
        a.openPhoto = { id in if let g = groups[id] { showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { src.layerActions.openYesterdayPhoto(g, id) } } }
        let friends = { showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { src.layerActions.openFriends() } }
        a.addFriends = friends; a.openRequests = friends; a.openFriends = friends; a.scanQR = friends
        a.shoot = { showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { CaptureRequestStore.shared.pendingRequestID = UUID() } }
        a.openProfile = { showProfileOverYesterday = true }
        a.openChat = { id, name in guard DirectMessages.isEnabled else { return }; showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { chatWith = (id, name) } }
        a.openTrip = { id in showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { src.onOpenChat(id) } }
        a.newTrip = { showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { src.onCreateGroup() } }
        a.joinKey = { showYesterday = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.passphrase) } }
        a.approve = { id in await approveRequest(id) }
        return a
    }

    private func image(_ data: Data?, _ key: String = "x", max: CGFloat = 640) -> UIImage? { V64Images.image(key: key, data: data, maxPixel: max) }

    private func makeInput(now: Date) -> HomeV64Input {
        var input = HomeV64Input()
        input.shotsUsed = min(FilmRoll.shotsPerDay, src.shotsToday)
        input.limit = FilmRoll.shotsPerDay
        input.now = now
        input.avatar = src.avatarImage
        input.avatarName = src.avatarName
        input.avatarBadge = src.showsAvatarBadge
        input.inboxCount = incoming.count + tripInviteCount
        let L = src.layerData
        let others = L.friends.filter { !$0.isMe }
        input.friendCount = others.count
        input.requestCount = incoming.count
        input.requestFaces = incoming.prefix(3).map { r in HomeV64Face(id: r.id, initial: String((r.fromName.isEmpty ? "ね" : r.fromName).prefix(1)), color: Self.color(for: UUID(uuidString: r.fromUserID.padding(toLength: 36, withPad: "0", startingAt: 0)) ?? UUID())) }
        input.requests = incoming.map { r in
            let secs = max(0, Int(now.timeIntervalSince(r.createdAt)))
            let ago = secs >= 86400 ? "\(secs / 86400)d" : (secs >= 3600 ? "\(secs / 3600)h" : "\(max(1, secs / 60))m")
            return HomeV64Request(id: r.id, name: r.fromName.isEmpty ? "Friend" : r.fromName, handle: r.fromUsername.isEmpty ? "" : "@\(r.fromUsername)", ago: ago, color: Self.color(for: UUID(uuidString: r.fromUserID.padding(toLength: 36, withPad: "0", startingAt: 0)) ?? UUID()))
        }
        input.friends = others.prefix(7).map { f in
            HomeV64Friend(id: f.id, name: f.name, color: Self.color(for: f.seed), image: image(f.avatarData, "av\(f.id)", max: 160) ?? image(f.mosaicTiny, "mt\(f.id)", max: 160), avatar: image(f.avatarData, "av\(f.id)", max: 160), shots: f.hasShot ? 3 : 0)
        }
        input.friendsCardPhoto = others.lazy.compactMap { image($0.avatarData, "avc\($0.id)", max: 240) }.first
        input.faces = others.filter(\.hasShot).prefix(3).map { f in
            HomeV64Face(id: f.id, initial: String(f.name.prefix(1)), color: Self.color(for: f.seed), image: image(f.avatarData, "av\(f.id)", max: 96) ?? image(f.mosaicTiny, "mt\(f.id)", max: 96))
        }
        // うしろに ぼかして 敷く 写真:Friendが 今日 撮った モザイク → 自分の きのう → なし
        let mosaics = others.filter(\.hasShot).compactMap { image($0.mosaicTiny, "mt\($0.id)", max: 160) }
        let myYesterday = L.yesterday.compactMap { image($0.imageData, "yd\($0.id)", max: 640) }
        input.backdrop = mosaics.isEmpty ? Array(myYesterday.prefix(3)) : Array(mosaics.prefix(3))
        // Trip(今ある グループの うち いちばん 新しい 1つ)
        if let g = src.groups.filter({ !$0.isPersonalSpace }).sorted(by: { $0.creationDate > $1.creationDate }).first {
            let cal = Calendar.current
            let mem = g.members.map { m in HomeV64Face(id: m.id.uuidString, initial: String(m.name.prefix(1)), color: Self.color(for: m.id), image: m.profileImageData.flatMap { UIImage(data: $0) }) }
            var frames = [Int?](repeating: nil, count: 23)
            let todays = g.photos.filter { cal.isDate($0.captureDate, inSameDayAs: now) }
            for (i, p) in todays.prefix(23).enumerated() { frames[i] = g.members.firstIndex { $0.id == p.owner?.id } ?? 0 }
            let n = (cal.dateComponents([.day], from: cal.startOfDay(for: g.creationDate), to: cal.startOfDay(for: now)).day ?? 0) + 1
            let sd = DateFormatter(); sd.dateFormat = "MM.dd"
            input.trip = HomeV64TripInfo(id: g.id, name: g.name, members: mem, frames: frames, cover: g.iconImageData.flatMap { UIImage(data: $0) }, sub: "\(sd.string(from: g.creationDate)) ・ \(mem.count)人", dayText: "DAY \(n)")
        }
        input.tripItems = TripHubRules.items(from: src.groups, now: now)
        input.isFirstDay = L.yesterday.isEmpty
        input.yesterdayPhoto = myYesterday.first
        let df = DateFormatter(); df.dateFormat = "HH:mm"
        input.yesterdayThumbs = L.yesterday.prefix(3).map { c in
            HomeV64Thumb(id: c.id, image: image(c.imageData, "yd\(c.id)", max: 480) ?? image(c.mosaicTiny, "ym\(c.id)", max: 160), time: df.string(from: c.captureDate), tag: c.tag)
        }
        // 下の 区画
        var low = HomeV64LowerData()
        low.trips = src.groups.filter { !$0.isPersonalSpace }.sorted { $0.creationDate > $1.creationDate }.map { g in
            let n = (Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: g.creationDate), to: Calendar.current.startOfDay(for: now)).day ?? 0) + 1
            return (id: g.id as UUID?, name: g.name, sub: "DAY \(n) ・ \(g.members.count)人", cover: g.iconImageData.flatMap { UIImage(data: $0) }, day: "DAY \(n)",
                        // v129:未読 = 自分の lastReadAt より 後の 相手の メッセージ(部屋の 下の バーと 同じ 数)
                        unread: TripReadStore.shared.unread(g.id, me: CloudKitManager.current?.currentUserRecordName, messages: GroupChatStore.shared.visible(g.id, blocked: Set(blockedUsers.map(\.blockedCloudKitUserRecordName)))))
        }
        low.today = .init(thumbs: [], times: src.todayShots.map { df.string(from: $0.takenAt) }, dates: src.todayShots.map(\.takenAt))
        if let first = L.yesterday.first {
            low.hero = .init(photo: image(first.imageData) ?? image(first.mosaicTiny), tag: first.tag.map { "#\($0)" } ?? "#朝", tagColor: Color(hex: "9ED8FF"), dateLabel: Self.dateLabel(first.captureDate, now: now), moments: L.yesterday.count, people: Set(L.yesterday.map(\.authorName)).count, daysLeft: 6)
            low.tiles = L.yesterday.map { c in
                .init(photo: image(c.imageData, "yd\(c.id)", max: 480) ?? image(c.mosaicTiny, "ym\(c.id)", max: 160), name: c.authorName, time: c.imageData == nil ? nil : df.string(from: c.captureDate), own: false, kept: false)
            }
        }
        low.albums = L.film.prefix(7).enumerated().map { i, d in
            let left = HVL.albumLeft(daysLeft: max(0, 7 - d.ago), date: d.date)
            return .init(label: Self.dayLabel(d.date), left: left.text, tiles: [Self.filmImage(d)], more: 0, hot: left.hot)
        }
        input.lower = low
        return input
    }

    private func makeActions() -> HomeV64Actions {
        var a = HomeV64Actions()
        a.shoot = {
            // 撮る:のこりが なければ ひらかない(触覚 + 「今日は、ここまで」)。あれば 撮影の 入口(これまでの 通知 / ウィジェットと 同じ)
            if FilmCounter.shared.remaining == 0 { Haptics.play(.warn); src.layerActions.toast("今日は、ここまで") }
            else { CaptureRequestStore.shared.pendingRequestID = UUID() }
        }
        a.openYesterday = { showYesterday = true }
        a.openFriends = src.layerActions.openFriends
        a.addFriends = src.layerActions.openFriends
        a.openRequests = { showInbox = true }; a.openInbox = { showInbox = true }
        a.openChat = { id, name in guard DirectMessages.isEnabled else { return }; chatWith = (id, name) }
        a.approve = { id in
            guard let r = incoming.first(where: { $0.id == id }) else { return }
            Task { _ = await FriendRequests.respond(to: r, accept: true, myName: src.avatarName); await refreshRequests() }
        }
        a.shareLink = { openShare { showShare = true } }
        a.showQR = { showSelfQR = true }
        a.scanQR = { showScan = true }
        a.searchByID = { openSearch() }
        a.openProfile = src.onOpenProfile
        a.openDevelop = { showDevelop = true }
        a.openTrip = src.onCreateGroup
        a.openTripHome = { id in src.onOpenChat(id) }
        a.joinKey = { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.scan) }   // v143:QRで参加
        return a
    }

    /// v96:ウィジェットの 行き先を ひらく(lattag://develop ・ friends ・ yesterday ・ trip/<id>)
    private func openWidgetRoute() {
        guard let route = widgetRoute.take() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            switch route {
            case .shoot: makeActions().shoot()
            case .develop: if src.shotsToday > 0 { showDevelop = true } else { makeActions().shoot() }
            case .friends: src.layerActions.openFriends()
            case .yesterday: break   // v134:Home が そのまま きのう
            case .trip(let id): if let uuid = UUID(uuidString: id) { src.onOpenChat(uuid) }
            }
        }
    }

    /// Friends を ひらいて、検索欄に フォーカス
    private func openSearch() {
        src.layerActions.openFriends()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { NotificationCenter.default.post(name: .friendsSearchFocus, object: nil) }
    }

    // MARK: 小物

    private static func color(for seed: UUID) -> Color {
        let palette = ["61DD7A", "7FB0FF", "EE5E9C", "C8F25A", "B28CFF", "5AC8FF", "FFD25A"]
        let i = abs(seed.hashValue) % palette.count
        return Color(hex: palette[i])
    }

    private static func dateLabel(_ d: Date, now: Date) -> String {
        // v119:小さな 日付は 11/20
        let f = DateFormatter(); f.dateFormat = "M/d"
        return f.string(from: d)
    }

    private static func dayLabel(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MMM d"
        return f.string(from: d)
    }

    private static func filmImage(_ d: HomeFilmDay) -> UIImage? {
        if case .photo(let data) = d.kind { return data.flatMap(UIImage.init(data:)) }
        return nil
    }
}
