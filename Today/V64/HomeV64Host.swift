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
    /// 段階68:次の 9:00 ・ 0:00 を こえた 合図(TimelineView(.explicit) の かわり)
    @State private var flipTick = 0
    @State private var showInbox = false
    @State private var inboxFocusUID: String?          // F-F-09:申請の 通知を 押して ひらいた 時の 相手
    @State private var tripInviteCount = 0
    @State private var showDevelop = false
    @State private var chatWith: (id: String, name: String)?
    @State private var incoming: [FriendRequests.Request] = []
    @State private var requestsFailed = false            // F-G-04:申請を 読めなかった(incoming は 前に 読めた 分)
    // v95-9:4つの ボタンは それぞれ 別の 画面
    @State private var showShare = false
    @State private var showInviteCard = false
    @State private var shareBusy = false             // v164:カードを 上げている 間
    @State private var serverInviteURL: URL?        // 招待リンク(lattag-server・DEBUG の API モードだけ)
    @State private var preparedShare: LattagShareItem?   // F-D-03:行き先で direct / story を 分ける 共有の 中身(openShare で 作る)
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
    /// 段階67:友だちの ふだんの 1枚(Worker の /v1/feed)。変わったら Home の 入力を 作りなおす
    @ObservedObject private var feed = FriendFeedStore.shared
    /// v108 §5-2:LINE などへ 送る 文(Friend)。ID が 無い 時は 今までの リンク
    private var myShare: [Any] {
        let me = UserProfile.current(from: profiles)
        let h = HandleRules.normalize(me?.username ?? "")
        if SocialBackend.isAPI, let item = preparedShare { return [item] }   // F-D-03:行き先で 分ける(direct だけの 物は 作らない)
        guard !SocialBackend.isAPI else { return [LattagShareItem(text: String(localized: "\(Brand.name) で Friendに なろう\n\(myLink.absoluteString)"), title: String(localized: "Lattag で友だちに追加"), url: myLink)] }   // v162:招待リンクが ない 時も 古い firebaseapp.com には 落とさない
        guard !h.isEmpty, let text = ShareTextV108.friend(name: me?.name ?? "", handle: h) else { return [LattagShareItem(text: myLink.absoluteString, title: String(localized: "Lattag で友だちに追加"), url: myLink)] }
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
    private func openInviteFromReveal(_ note: Notification) { openShare { showInviteCard = true } }   // 段階22(F-Z-20):ストーリー用の リンクも そろえて から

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
        // 段階68:Home 全体を TimelineView で つつまない(iOS 27.3 の 実機で 最初の 1コマが 出ずに 落ちた)。9:00 ・ 0:00 は 下の task が flipTick を 進める
        let _ = wakeTick
        let _ = flipTick
        HomeV134View(input: makeYesterdayInput(now: HomeClockV170.now()), actions: makeHomeActions(), startTab: widgetStartTab)
            .environment(\.homeCoveredV169, homeCovered)                    // F-B-13:シート・全画面の 下では 0人 Home の 舞台と 光を 止める
        .task(id: wakeTick) {
            // 次の 9:00 か 0:00 まで ねて、こえたら 読みなおす(アプリに もどった 時は wakeTick で 数えなおす)
            while !Task.isCancelled, let next = HomeClockV170.nextFlip() {
                try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow + 0.2)))
                if Task.isCancelled { return }
                flipTick &+= 1
            }
        }
        .onChange(of: scenePhase) { _, p in if p == .active { wakeTick += 1 } }
        // F-B-07:ひらいた 画面(友だち 0人)の「見せたい人を招待する」→ 招待の シート(写真は 出さない)
        .onReceive(NotificationCenter.default.publisher(for: .openInviteCardV171), perform: openInviteFromReveal)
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
        .task {
            guard SocialBackend.isAPI else { return }
            serverInviteURL = await LattagInvite.myLink()
            FriendRules.warmInviteShare(myName: UserProfile.current(from: profiles)?.name ?? "")     // F-F-10:カードも 先に 上げて おく(押したら すぐ 共有シート)
        }
        .onReceive(NotificationCenter.default.publisher(for: .lattagInviteRegenerated)) { _ in serverInviteURL = nil; preparedShare = nil }   // F-G-03:止めた リンクを 持たない       // 先読み(キャッシュに のる。共有を 押した 時に 待たせない)
        .onReceive(NotificationCenter.default.publisher(for: .lattagFriendsChanged)) { _ in Task { await refreshRequests(); syncPeople() } }
        .onReceive(NotificationCenter.default.publisher(for: ConnectivityMonitor.changed)) { n in       // F-G-04:電波が もどったら 自動で 取りなおす
            guard n.userInfo?["online"] as? Bool ?? false else { return }
            Task { await refreshRequests(); await CloudKitManager.current?.handleRemoteNotification() }
        }
        .onAppear {
            openWidgetRoute(); if TripLinkInbox.pending != nil { showInbox = true }
            openPushRoute()                                                                  // F-F-09:通知を 押して 起動した 時
            #if DEBUG
            if UserDefaults.standard.string(forKey: "debugSheet") == "invitecard" { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { showInviteCard = true } }   // 見本どり 用(リンクの 用意を とばす)
            if let id = UserDefaults.standard.string(forKey: "debugProfileID"), !id.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { profileID = id } }   // シミュレーター確認用:起動引数 -debugProfileID <uid>
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: .tripLinkOpened)) { _ in showInbox = true }
        .modifier(FriendPushHooksV170(onPush: openPushRoute, onSearch: openSearch, onActive: refreshOnActive))                 // F-F-09 ・ F-G-05
        .onChange(of: widgetRoute.pending) { _, _ in openWidgetRoute() }
        .fullScreenCover(isPresented: $showInbox, onDismiss: { inboxFocusUID = nil }) {
            InboxV108View(myName: src.avatarName, focusUserID: inboxFocusUID, onChanged: { Task { await refreshRequests() } }, onOpenFriends: openFriendsFromInbox,
                          onOpenChat: { id, name in openChat(id, name) })     // 段階81:相互の 友だち だけ(ほかは プロフィール)
        }
        .sheet(isPresented: Binding(get: { chatWith != nil && DirectMessages.isEnabled }, set: { if !$0 { chatWith = nil } })) { if let c = chatWith { DirectMessageView(friendID: c.id, friendName: c.name) } }
        .sheet(isPresented: $showInviteCard) {
            let me = UserProfile.current(from: profiles)
            InviteCardSheetV136(name: me?.name ?? src.avatarName, handle: HandleRules.normalize(me?.username ?? ""), link: myLink, text: myShareText,
                                storyText: SocialBackend.isAPI ? preparedShare?.storyText : myShareText, shareItem: SocialBackend.isAPI ? preparedShare : nil,
                                tags: me?.selfTags ?? [], photo: V64Images.image(key: "invite.me", data: me?.profileImageData, maxPixel: 1080),   // 段階67:描くたびに ひらかない(縮めて 1回)
                                onShowQR: { showInviteCard = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showSelfQR = true } })   // v172:QR は 自分の QR の 全画面
                .ltToastHost()                                                                                  // F-D-18:送った あとの 知らせは シートの 上に
                .ltSheet(extra: SheetFitsContent.floatingBottomInset)        // v172:中身の 高さの リスト(段階59:形は 1つ ・ つまみは システム)。段階78:浮いた シートに ホームバーの ぶんを 足さない(「あとで」の 下の 空き)
        }
        .onReceive(NotificationCenter.default.publisher(for: LastShotCaption.didShoot)) { _ in WidgetOfferRulesS59.noteShot() }
        .onChange(of: homeCovered) { _, covered in offerWidgetIfNeeded(covered: covered) }
        .fullScreenCover(isPresented: $showMine) {
            MyYesterdayViewerV143(user: UserProfile.current(from: profiles), now: Date(), onClose: { showMine = false }, onToast: { src.layerActions.toast($0) },
                                  onStory: { item in showMine = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { storyCard = item } },
                                  onShoot: { showMine = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { makeActions().shoot() } })      // S106:まだの 1枚から 撮る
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
        .sheet(isPresented: $showShare) { ShareSheet(activityItems: myShare, onCompletion: shareFinished).presentationDetents([.medium, .large]) }   // F-A-12:送れたら「来たら知らせる」を 1回
        .overlay(alignment: .bottom) {
            if shareBusy {          // v164:招待の シートの 外から 押した 時の 小さな 読みこみ中
                ProgressView().controlSize(.small).tint(.white).padding(12).background(.black.opacity(0.6), in: Circle()).padding(.bottom, 96).transition(.opacity)
            }
        }
        .fullScreenCover(isPresented: $showSelfQR) { SelfQRChekiHost(onScan: openScanFromSelfQR, onClose: closeSelfQR) }
        .fullScreenCover(isPresented: $showScan) {
            FriendQRScanView(myName: src.avatarName, friendCount: src.layerData.friends.filter { !$0.isMe }.count, friendIDs: Set(src.layerData.friends.map(\.id)), myUsername: UserProfile.current(from: profiles)?.username ?? "", onSearchID: { openSearch() })
        }
        .fullScreenCover(isPresented: $showDevelop) {
            DevelopingHostV145(shots: src.todayShots, onClose: { showDevelop = false }, onShoot: { showDevelop = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { makeActions().shoot() } })      // v145:気配だけの 現像中
        }
    }

    /// F-A-12:共有で 送れたら「来たら知らせる」を 1回(お願いの 順番待ちへ)
    /// F-B-13:Home の 上に Host(と TodayView)の シート・全画面が 出て いる
    private var homeCovered: Bool {
        src.isCovered || showInbox || chatWith != nil || showInviteCard
            || showMine || qrTripID != nil || showContacts || storyCard != nil || showShare || showSelfQR || showScan || showDevelop || profileID != nil
    }

    /// 段階59:撮って Home に もどった(上に 何も ない)時に 1回 だけ。
    /// 段階59 レビュー:出すのは 起動の お願いと 同じ 順番待ち 1つ(LaunchPromptHostV170)。ほかの シートが ある 間は 待ち、
    /// 見た 印は 本当に 出た 時に だけ 書く。1回の 起動で お願いは 1つ まで なので、ほかの お願いが 先なら 次の 起動で 出す
    private func offerWidgetIfNeeded(covered: Bool) {
        guard WidgetOfferRulesS59.shouldOffer(covered: covered) else { return }
        LaunchPromptQueueV170.shared.request(.widget)
    }

    private func shareFinished(_ done: Bool) {
        showShare = false
        if done { NotifAskCenter.inviteSent() }
        if let t = InviteSentRulesV21.toast(completed: done) { src.layerActions.toast(t) }     // F-D-18:送れた 時 だけ 1回
    }
    /// お知らせ → Friends の 画面(段階78:ほかの 入口と 同じ 1つ ・ はじめての 説明の 門も 通る)。
    /// お知らせを 閉じきって から ひらく。F-A-10:すきまで 起動の お願いに 取られない よう 待たせる
    private func openFriendsFromInbox() {
        showInbox = false
        LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { src.layerActions.openFriends() }
    }
    /// 自分の QR → 読む。F-A-10:すきまで 起動の お願いに 取られない よう 待たせる
    private func openScanFromSelfQR() {
        showSelfQR = false
        LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showScan = true }
    }
    /// F-A-12:自分の QR を 閉じた 時に 1回
    private func closeSelfQR() {
        showSelfQR = false
        NotifAskCenter.inviteSent()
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

    /// F-F-09 ・ F-D-11:通知を 押した 行き先(申請 → お知らせの その 行 ・ 友だちに なった → その 人の プロフィール)
    /// 前の シート / 全画面を 閉じ、閉じきってから 出す。出せる まで 行き先は のこす(押した 通知を なくさない)
    private func openPushRoute() { openPushRoute(attempt: 0) }
    private func openPushRoute(attempt: Int) {
        guard FriendPushInboxV170.pending != nil else { return }
        if attempt == 0 {                                       // Home が 出して いる 物は 先に 閉じる
            showInbox = false; profileID = nil
            if FriendPushRulesS81.closesChat(open: chatWith?.id, route: FriendPushInboxV170.pending) { chatWith = nil }   // 同じ 人との 1対1 は 閉じない
        }
        if FriendPushRulesS81.isAlreadyOpen(route: FriendPushInboxV170.pending, openWith: chatWith?.id ?? DirectMessages.openWith) { _ = FriendPushInboxV170.take(); return }   // もう ひらいて いる
        switch FriendPushTimingV170.next(presented: FriendPushTimingV170.somethingPresented, attempt: attempt) {
        case .wait: DispatchQueue.main.asyncAfter(deadline: .now() + FriendPushTimingV170.step) { openPushRoute(attempt: attempt + 1) }
        case .keep: return                                      // のこして、次に 前に 出た 時に もう一度
        case .show:
            guard let route = FriendPushInboxV170.take() else { return }
            switch route {
            case .inbox(let uid): inboxFocusUID = uid; showInbox = true
            case .profile(let uid): profileID = uid             // 手元に まだ ない 人も プロフィールが 読む(F-E-03)
            case .chat(let uid):                                // 段階81:DM の 通知 → その 人との 1対1(サーバーは 友だち からしか 送らない ・ 友だちで なければ 画面が 閉じる)
                guard DirectMessages.isEnabled else { profileID = uid; return }
                chatWith = (uid, DirectMessages.name(of: uid))
            }
        }
    }
    /// F-F-09:通知で 起こさなく なった ので、前に 出た 時に 取りなおす(API の 時だけ ・ 30秒に 1回 まで)
    private func refreshOnActive() async {
        guard SocialBackend.isAPI else { return }
        await FriendFeedStore.shared.refresh("前に出た")
        await refreshRequests()
        await DirectMessageInbox.shared.refresh()                 // 段階81:まだ 読んで いない 1対1
        showFriendAnnounce()
    }

    /// 段階81:1対1 を ひらく(相互の 友だち だけ。そうで ない 人は プロフィール)
    private func openChat(_ id: String, _ name: String) {
        guard DirectMessages.canChat(with: id) else {
            guard !id.isEmpty else { return }
            showInbox = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { profileID = id }
            return
        }
        chatWith = (id, name)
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
            guard let p = PeopleStoreV147.shared.person(pid) else { return nil }
            return await FriendRequests.sendOutcome(to: pid, toName: p.name, myName: src.avatarName)
        }
        a.accept = { pid in await approveRequest(pid) }
        a.decline = { pid in await declineRequest(pid) }
        a.cancelRequest = { pid in await FriendRequests.cancel(to: pid) }                       // F-E-10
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

    /// F-D-08:来て いる 申請を 断る(4秒 もどせる 間の あと)。サーバーが 受けたら true。相手には 知らせない
    private func declineRequest(_ id: String) async -> Bool {
        guard let r = incomingRequest(id) else { return false }
        let ok = await FriendRequests.respond(to: r, accept: false, myName: src.avatarName)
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
        let df = Self.hhmm                                  // 段階65:組み立ての たびに DateFormatter を 作らない
        y.shotsUsed = min(FilmRoll.shotsPerDay, src.shotsToday)
        y.now = now
        y.avatar = src.avatarImage
        y.inboxCount = InboxRulesS82.badgeCount(requests: incoming.count, tripInvites: tripInviteCount, unreadChats: DirectMessageInbox.shared.unreadCount)   // 段階82:読んで いない 1対1 も 数える
        y.cells = L.yesterday.map { c in
            .init(id: c.id, photo: image(c.imageData, "yd\(c.id)", max: 480) ?? image(c.mosaicTiny, "ym\(c.id)", max: 160), name: c.authorName, time: c.imageData == nil ? nil : df.string(from: c.captureDate), tag: c.tag)
        }
        y.friendCount = L.friends.filter { !$0.isMe }.count
        y.shotFriends = L.friends.filter { !$0.isMe && $0.hasShot }.count
        y.avatarName = src.avatarName
        y.trips = TripHubRules.items(from: src.groups, now: now)
        if let first = L.yesterday.first { y.dateLabel = Self.dateLabel(first.captureDate, now: now) }
        // v76:Friend 1人 = 1つの 投稿(大きな 1枚 + 小さな 2枚)。自分の 3枚は「あなたの きのう」
        func photo(_ c: HomeYesterdayCard) -> YesterdayV64Input.Photo {
            var p: YesterdayV64Input.Photo = .init(id: c.id, image: image(c.imageData, "yd\(c.id)", max: 640) ?? image(c.mosaicTiny, "ym\(c.id)", max: 160), time: c.imageData == nil ? "" : df.string(from: c.captureDate), tag: c.tag, music: c.musicTitle.map { MusicPick(title: $0, artist: c.musicArtist ?? "", artworkURL: c.musicArtworkURL, link: c.musicLink, service: .apple) }, captured: c.captureDate, opened: c.imageData != nil, video: c.imageData != nil ? c.video : nil)
            // F-B-10:まだの 写真の ぼかしは 受けとった 時に 1回(小さい 絵 ・ 写真ごとに キャッシュ)。カードは 読む だけ
            if !p.opened, let src = p.image { p.lockedPlate = PostV134.lockedImage(id: c.id, src) }
            return p
        }
        // あなたの きのう:自分の 写真は L.yesterday には 入らない(HomeLayerBuilder が 先に 外す)。本当の 出どころ = 自分の LaterPhoto
        let ywin = DailyWindow.yesterday(for: now)
        let myPhotos = (UserProfile.current(from: profiles)?.photos ?? []).filter { $0.captureDate >= ywin.open && $0.captureDate < ywin.close }
        let myByKey = Dictionary(myPhotos.map { ($0.dedupeKey, $0) }, uniquingKeysWith: { a, _ in a })
        // S106:1枚ずつ OwnReveal(今日 撮った 枚数だけ ・ API は サーバーが えらんだ 1枚)。古い 順の 番号で ひらく わけでは ない
        let myShots = HomeV134Rules.myYesterdayShots(myPhotos.map { (key: $0.dedupeKey, captured: $0.captureDate) }, window: ywin) { _, d in OwnReveal.isOpen(takenAt: d, now: now) }
        y.mine = myShots.map { s in
            let p = myByKey[s.key]
            // ひらく 前は 小さな 絵 だけ(1回 だけ ぼかした 板)。ひらいた 後は 写真
            let img = s.opened ? image(p?.imageData, "my\(s.key)", max: 640) : (image(p?.mosaicTiny, "mym\(s.key)", max: 160) ?? image(p?.imageData, "myl\(s.key)", max: 120))
            var photo = YesterdayV64Input.Photo(id: s.key, image: img, time: s.opened ? df.string(from: s.captured) : "", tag: p?.tags.first, music: nil, captured: s.captured, opened: s.opened,
                                                video: s.opened ? p.flatMap { ShotVideoSource.laterPhoto($0) } : nil)      // 段階40
            if !s.opened, let img { photo.lockedPlate = LockedVeilV97.plate(key: "mine-\(s.key)", img) }
            photo.promptKey = PromptDraftS118.promptKey(captured: s.captured)       // S118L:お題で 撮った
            return photo
        }
        // 投稿は 作者の ID で まとめる(同じ 名前の 友だち 2人を 1つに しない)。L.yesterday は 自分の 写真を ふくまない
        var order: [String] = []
        var byAuthor: [String: [HomeYesterdayCard]] = [:]
        for c in L.yesterday { let k = c.authorKey.isEmpty ? "name:" + c.authorName : c.authorKey; if byAuthor[k] == nil { order.append(k) }; byAuthor[k, default: []].append(c) }
        let others = L.friends.filter { !$0.isMe }
        y.posts = order.map { key in
            let cs = (byAuthor[key] ?? []).sorted { $0.captureDate > $1.captureDate }
            let f = others.first { $0.id == key }
            let name = f?.name ?? cs.first?.authorName ?? ""
            let last = cs.first?.captureDate
            return .init(id: key, name: name, avatar: f.flatMap { image($0.avatarData, "av\($0.id)", max: 96) ?? image($0.mosaicTiny, "mt\($0.id)", max: 96) },
                         place: f?.city ?? "", when: last.map { String(localized: "きのう \(df.string(from: $0))") } ?? String(localized: "きのう"), photos: cs.prefix(3).map(photo), caption: nil, reactors: [], published: true, friendID: f?.id ?? "")
        } + others.filter { f in !order.contains(f.id) }.map { f in
            YesterdayV64Input.Post(id: f.id, name: f.name, avatar: image(f.avatarData, "av\(f.id)", max: 96) ?? image(f.mosaicTiny, "mt\(f.id)", max: 96), photos: [], caption: nil, published: false, friendID: f.id)
        }
        // 通知:来て いる Friend申請 + きのうが ひらいた 合図(リアクション ・ コメントの 通知は データが できたら 足す)
        y.notices = incoming.prefix(5).map { r in
            let secs = max(0, Int(now.timeIntervalSince(r.createdAt)))
            let ago = secs >= 86400 ? String(localized: "\(secs / 86400)日") : (secs >= 3600 ? String(localized: "\(secs / 3600)時間") : String(localized: "\(max(1, secs / 60))分"))
            return .init(id: r.id, name: r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName, avatar: nil, text: LTCopy.friendRequestReceived, time: ago, isNew: true, approveID: r.id)
        }
        if !L.yesterday.isEmpty { y.notices.append(.init(id: "opened", kind: .lattag, name: "Lattag", avatar: nil, text: String(localized: "きのうの \(y.mine.count)枚が ひらきました"), time: "9:00")) }
        y.requestCount = incoming.count
        // v134
        y.shotTimes = src.todayShots.map(\.takenAt)
        y.shotVideoMs = src.todayShots.map(\.durationMs)
        y.myYesterdayVideoMs = myShots.map { ShotVideoRules.ms(seconds: myByKey[$0.key]?.durationSeconds) }
        y.myYesterdayTimes = myShots.map(\.captured)
        y.tripBadge = tripInviteCount
        y.requestItems = incoming.map { r in .init(id: r.id, name: r.fromName.isEmpty ? "Friend" : r.fromName, sub: r.fromUsername.isEmpty ? "" : "@\(r.fromUsername)") }
        y.requestsFailed = requestsFailed
        y.friendList = others.map { f in .init(id: f.id, name: f.name, avatar: image(f.avatarData, "av\(f.id)", max: 96) ?? image(f.mosaicTiny, "mt\(f.id)", max: 96)) }
        // 段階67:友だちの ふだんの 1枚の 本当の 出どころ = Worker(/v1/feed)。API モードでは 投稿 ・ 撮った 人数 ・ 友だちの 一覧を サーバーの 内容に する
        // (v134 で Home を HomeV134View に した 時に つなぎ わすれて いた。CloudKit の モードでは 何も しない)
        y = feed.merged(into: y)
        #if DEBUG
        // 見本どり 用(-debugZeroState shot1 / shot3 / yesterday / inbox):0人 Home の ②〜⑥ を 出す
        switch UserDefaults.standard.string(forKey: "debugZeroState") {
        case "shot1": y.shotsUsed = 1
        case "shot3": y.shotsUsed = 3
        case "yesterday": y.myYesterdayTimes = [now.addingTimeInterval(-20 * 3600)]
        case "inbox": y.inboxCount = max(1, y.inboxCount)
        default: break
        }
        #endif
        return y
    }

    /// v134:Home に そのまま 出す 画面の 行き先(きのうの 画面は もう 別に ひらかない)
    private var widgetStartTab: Int { 0 }

    private func makeHomeActions() -> YesterdayV64Actions {
        var a = YesterdayV64Actions()
        let groups = Dictionary(src.layerData.yesterday.map { ($0.id, $0.groupID) }, uniquingKeysWith: { f, _ in f })
        a.openPhoto = { id in if let g = groups[id] { src.layerActions.openYesterdayPhoto(g, id) } }
        a.addFriends = src.layerActions.openFriends; a.openFriends = src.layerActions.openFriends; a.openRequests = { showInbox = true }
        a.openInviteCard = { openShare { showInviteCard = true } }      // 段階22(F-Z-20):direct と story の 2つの リンクが そろった 時だけ(決まり5)
        a.shoot = { makeActions().shoot() }
        a.openProfile = src.onOpenProfile
        a.scanQR = { showScan = true }
        a.openMyYesterday = { showMine = true }
        a.openDevelop = { showDevelop = true }                                                       // F-B-16:バーから 現像中
        a.openTripQR = { qrTripID = $0 }
        a.openContacts = { withInviteLink { showContacts = true } }
        a.inviteLink = { myLink.absoluteString }
        a.showQR = { showSelfQR = true }
        a.shareLink = { openShare { showShare = true } }
        a.searchByID = { openSearch() }
        a.toast = src.layerActions.toast
        a.toastError = src.layerActions.toastError
        a.openChat = { id, name in openChat(id, name) }
        a.openTrip = { id in src.onOpenChat(id) }
        a.newTrip = { src.onCreateGroup() }
        a.joinKey = { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.scan) }   // v143:QRで参加
        a.approve = { id in await approveRequest(id) }
        a.reloadRequests = { Task { await refreshRequests() } }
        a.declineRequest = { id in await declineRequest(id) }
        return a
    }

    private func image(_ data: Data?, _ key: String = "x", max: CGFloat = 640) -> UIImage? { V64Images.image(key: key, data: data, maxPixel: max) }

    /// 段階65:「16:42」の 形(1つ だけ 作る)
    private static let hhmm: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()

    private func makeActions() -> HomeV64Actions {
        var a = HomeV64Actions()
        a.shoot = {
            // 撮る:のこりが なければ ひらかない(触覚 + 「今日は、ここまで」)。あれば 撮影の 入口(これまでの 通知 / ウィジェットと 同じ)
            if FilmCounter.shared.remaining == 0 { NotYetV171.touch(); src.layerActions.toast(String(localized: "今日は、ここまで")) }     // F-Z-15:撮りきった 日は 叱らない(knock)
            else { CaptureRequestStore.shared.pendingRequestID = UUID() }
        }
        a.openFriends = src.layerActions.openFriends
        a.addFriends = src.layerActions.openFriends
        a.openRequests = { showInbox = true }; a.openInbox = { showInbox = true }
        a.openChat = { id, name in openChat(id, name) }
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
            case .yesterday(let friend):   // v134:Home が そのまま きのう。S116B2:友だちの ウィジェット(f)は その 人の のせた 1枚(無ければ きのう の まま)
                if let friend, !friend.isEmpty { NotificationCenter.default.post(name: .openWidgetFriendS116, object: friend) }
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

    /// v119:小さな 日付は 11/20。段階67:呼ぶ たびに DateFormatter を 作らない(1つを 使い回す)
    private static let monthDay: DateFormatter = { let f = DateFormatter(); f.dateFormat = "M/d"; return f }()
    private static func dateLabel(_ d: Date, now: Date) -> String { monthDay.string(from: d) }
}

/// F-F-09 ・ F-G-05:友だちの 通知を 押した 時 ・ 使えない 招待リンクの［@IDでさがす］を Home で 受ける(body の 型チェックを 軽く する ため 分けた)
private struct FriendPushHooksV170: ViewModifier {
    let onPush: () -> Void
    let onSearch: () -> Void
    let onActive: () async -> Void
    @State private var lastActiveRefresh = Date.distantPast
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .friendPushOpenedV170)) { _ in onPush() }
            .onReceive(NotificationCenter.default.publisher(for: .openFriendSearchV170)) { _ in onSearch() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                onPush()                                                            // のこって いる 行き先を もう一度
                let now = Date()
                guard FriendPushTimingV170.refreshDue(last: lastActiveRefresh, now: now) else { return }
                lastActiveRefresh = now
                Task { await onActive() }
            }
    }
}
