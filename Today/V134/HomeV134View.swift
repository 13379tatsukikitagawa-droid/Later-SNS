import SwiftUI
import SwiftData

// v134 Phase 2:Home(Friends | Trip)。見本 screens/20〜23, 28。
// 上:Friend追加 ・ ロゴ ・ アバター。まんなか:あなたのきのう → Friendの丸 → きのう(投稿)→ まだひらいていない → 最後の 一文。
// 下:ガラスの タブ(Friends | Trip)+ #レンズ + 今日の フィルム。スクロールで タブが 小さく なり、フィルムが タブと # の 間に 入る。
// データは `YesterdayV64Input`(Host が 作る)。中の 仕組みは 変えない。

struct HomeV134View: View {
    var input: YesterdayV64Input
    var actions = YesterdayV64Actions()
    var startTab = 0

    @Environment(\.openProfileV147) private var openProfile      // v147 S5:その 人の プロフィールへ
    @State private var tab = 0
    /// 段階65:下に スクロールして バーが 小さい 形か。前は スクロールの 1コマごとに 位置(scrollY)を 書いて 画面 全体を 組みなおして いた。
    /// 80pt を こえた / もどった 時 だけ かわる
    @State private var compact = false
    @State private var tripPos = ScrollPosition()
    @State private var feedPos = ScrollPosition()
    @State private var showFilm = false
    @State private var showMorning = false
    /// S118M:9:00 の First Take(その日 はじめて ひらいた 時 いちばん 先に ・ 見た 1枚は もう 出さない)
    @State private var showFirstTake = false
    @State private var firstTakeFrames: [FirstTakeFrameS118] = []
    @State private var story: Int?
    /// 段階92:みんなの 投稿(上に 引っぱる 一覧)。引っぱった 長さは 印 だけが 読む(本体を 1コマごとに 組みなおさない)
    @State private var showGrid = false
    @State private var pull = FeedPullS92()
    // v143:投稿の「…」
    @Environment(\.modelContext) private var modelContext
    @State private var muted: Set<String> = MutedFriendsStore.ids
    @State private var reporting: YesterdayV64Input.Post?
    @State private var blocking: YesterdayV64Input.Post?
    @State private var unfollowed: Set<String> = []      // 段階47:フォローを やめた 人(取りなおすまで 出さない)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// F-B-15:アプリが 前面に もどった 回数(GOOD MORNING の 判定を もう一度 する)
    @State private var activeCount = 0
    /// F-B-15:GOOD MORNING が 本当に 出たか(出せなかった 時は 印を つけず、あとで もう一度)
    @State private var morningAppeared = false
    @State private var morningForced = false
    /// 撮影画面 ・ Host の シートと 全画面が Home の 上に ある(GOOD MORNING を 出さない)
    @Environment(\.homeCoveredV169) private var covered
    /// 段階67:Home 全体が 見えて いるか(MainNavigationView が わたす)。iOS 18〜25 の 見えない タブの 層に 重ねて わたす
    @Environment(\.ltOnScreen) private var layerOnScreen
    /// 1回 出せなかった。覆いが かわる ・ 前面に もどる まで 出しなおさない(くりかえし 出さない)
    @State private var morningBlocked = false
    /// 前の 判定で 見た 夜か(夜 → 朝 の 9:00 の 振動を 1回 だけ 鳴らす)
    @State private var morningCheckedNight: Bool?
    @ObservedObject private var net = OfflineStateV170.shared      // F-G-04:電波なしの 帯
    @ObservedObject private var feedStore = FriendFeedStore.shared  // F-G-04:読みこみの 失敗 ・ 最後に 読めた 時刻
    @ObservedObject private var suggest = FriendSuggestStoreS73.shared  // 知り合いかも(0人なら 出さない)
    @Query private var profiles: [UserProfile]                          // S110:知り合いかもに［＋ 追加］する 時の 自分の @ID

    /// 読めなかった(電波なしは 上の 帯で 知らせるので ここでは 出さない)
    private var feedFailed: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugFeedFailed") { return true }      // 見本どり 用(-debugFeedFailed YES)
        #endif
        return LoadStateRulesV170.showsFeedFailure(isAPI: SocialBackend.isAPI, failed: feedStore.failed, offline: net.offline)
    }
    /// v144 F2:Home の 上に シートや 全画面が 出て いる 間は #の 奥への 動きを 止める
    private var sheetOpen: Bool { showFilm || showMorning || showFirstTake || showGrid || story != nil || reporting != nil || blocking != nil }
    private var status: HomeV134Rules.FilmStatus { HomeV134Rules.filmStatus(shots: input.shotsUsed, now: input.now, yesterdayWaiting: yesterdayWaiting) }
    private var night: Bool { HomeV134Rules.isNight(input.now) }
    /// 自分の きのうの 写真(撮った 時刻)。`mine` が 空なら Host が 読んだ 時刻(段階7)
    private var yesterdayTimes: [Date] { input.mine.isEmpty ? input.myYesterdayTimes : input.mine.compactMap(\.captured) }
    /// きのうの 写真で まだ ひらいて いない 枚数(1枚 撮ると 1枚 ひらく)
    private var yesterdayWaiting: Int {
        input.mine.isEmpty ? HomeV134Rules.morningWaiting(yesterday: input.myYesterdayTimes.count, shotsToday: input.shotsUsed) : input.mine.filter { !$0.opened }.count
    }
    /// 段階7(F-B-06):消灯の 絵を 出して いるか。9:00 に なったら 0.8秒で 不透明度 だけ 下げる(ぼかしの 半径は 動かさない)
    @State private var veilNight: Bool?
    private var showNight: Bool { veilNight ?? night }

    var body: some View {
        rootContent
        // F-G-04 ・ 段階55:電波が ない 間は 上の バーの すぐ 下に「オフライン・〇:〇〇時点」(header の 中)。
        // バーと 中身は 動かさない(v133「移っても バーは 動かさない」)
        .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: net.offline)
        .preferredColorScheme(.dark)
        .onAppear {
            tab = startTab
            veilNight = night
            #if DEBUG
            switch UserDefaults.standard.string(forKey: "debugSheet") { case "film": showFilm = true; case "inbox": actions.openRequests(); case "invitecard": actions.openInviteCard(); case "grid": showGrid = true; case "story": if !storyPeople.isEmpty { story = 0 }; case "storyp": if !storyPeople.isEmpty { story = storyPeople.firstIndex { $0.teaser == nil && (!$0.published || $0.photos.isEmpty) } ?? 0 }
            case "storyt": story = storyPeople.firstIndex { $0.teaserOnly && !$0.friendID.isEmpty }      // 段階95:友だちの 予告
            default: break }
            if debugPull > 0 { pull.debugPinned = debugPull; pull.update(debugPull, enabled: true) }
            #endif
            if let y = input.debugScrollY { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if tab == 0 { feedPos.scrollTo(y: y) } else { tripPos.scrollTo(y: y) } } }
        }
        // F-B-15:GOOD MORNING の 判定は Home が 出た 時と、前面に もどった 時(scenePhase)。日が かわった 時 ・ きのうの 写真が 来た 時も
        // 開いた まま 9:00 を むかえた 時(夜 → 朝)・ シートが 閉じた 時も もう一度 見る
        .task(id: "\(activeCount)|\(HomeV134Rules.dayKey(input.now))|\(night)|\(yesterdayWaiting > 0)|\(sheetOpen)|\(covered)|\(morningBlocked)") { await checkGoodMorning() }
        .onChange(of: scenePhase) { _, p in if p == .active { morningBlocked = false; activeCount &+= 1 } }
        // S118M:きのうの First Take(自分 → 友だち)を GOOD MORNING より 先に。見て いない 1枚が ふえた 時 ・ 前面に もどった 時も
        .task(id: "ft|\(activeCount)|\(night)|\(covered)|\(firstTakeCandidates.map(\.id).joined(separator: ","))") { await checkFirstTakeMorning() }
        .onChange(of: covered) { _, _ in morningBlocked = false }
        .onChange(of: tab) { _, _ in if compact { compact = false } }
        // 段階44:Trip を ぬけた / おわった 直後は Home の 最初の ページ(Friends)へ
        .onReceive(NotificationCenter.default.publisher(for: .homeFirstPageRequested)) { note in
            let target = (note.object as? Int) ?? TripExitRules.homeTab
            if tab != target { withAnimation(.easeOut(duration: 0.18)) { tab = target } }
        }
        // 段階7(F-B-06):開いた まま 9:00 を むかえた ・ 裏から もどった 時も 1回だけ
        .onChange(of: night) { was, isNight in
            guard was && !isNight else { veilNight = isNight; return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .easeOut(duration: 0.8)) { veilNight = false }
            // 9:00 の 振動は ここでは 鳴らさない。checkGoodMorning が「出さない」と 決めた 時 だけ 鳴らす(出す 時は GOOD MORNING が 1回 鳴らす)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openStoryV147)) { n in                                             // プロフィールの 輪
            if let id = n.object as? String, let i = storyPeople.firstIndex(where: { $0.friendID == id }) { story = i }
        }
        .modifier(WidgetFriendHookS116(people: storyPeople) { story = $0 })                                         // S116B2:友だちの ウィジェット
        .fullScreenCover(isPresented: Binding(get: { story != nil && !storyPeople.isEmpty }, set: { if !$0 { story = nil } })) {
            StoryV134View(people: storyPeople, startIndex: story ?? 0, onClose: { story = nil }, onReply: { id, name in actions.openChat(id, name) }, onProfile: { id in if id.isEmpty { actions.openProfile() } else { openProfile(id) } })
        }
        .fullScreenCover(isPresented: $showMorning) {
            // 友だちの 段は 質問14 の 答えまで 出さない(DEBUG の 代用も しない:DEBUG と Release で 中身を 同じに)
            GoodMorningV134(times: yesterdayTimes, videoMs: input.myYesterdayVideoMs, waiting: yesterdayWaiting, now: input.now, onShown: { morningAppeared = true; GoodMorningStore.markShown(now: input.now) }, onShoot: { showMorning = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { actions.shoot() } }, onLater: { showMorning = false })
        }
        .fullScreenCover(isPresented: $showFirstTake) {
            FirstTakeMorningS118View(frames: firstTakeFrames, now: input.now, onClose: { showFirstTake = false })
        }
        .fullScreenCover(isPresented: $showGrid) {
            FeedGridS92View(posts: visiblePosts, onOpen: { p in openFromGrid(p) }, onLocked: { p in NotYetV171.touch(condition: LTCopy.s86LockedToast(name: p.name)) },
                            onRefresh: feedRefresh, onClose: { showGrid = false })
        }
        .sheet(isPresented: $showFilm) {
            TodaysFilmSheetV134(status: status, onShoot: { shoot() })
                .ltSheet()      // F-Z-19 ・ 段階55:シートの 形は 1つ(中身の 高さ ・ 地 ・ 角丸 34 ・ つまみ)
        }
        .sheet(item: $reporting) { p in ReportSheet(post: p) }          // 段階50:写真(shot)ごと(どの 写真かは シートで えらぶ ・ まだの 人は 人を)
        .confirmationDialog("\(blocking?.name ?? "")をブロックしますか?", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), titleVisibility: .visible) {
            Button("ブロック", role: .destructive) { if let p = blocking { block(p) }; blocking = nil }
            Button("やめる", role: .cancel) { blocking = nil }
        } message: { Text("お互いに、投稿が見えなくなります。設定から元に戻せます。") }
    }

    /// 段階7(F-B-06):夜は ぼかした 絵 + 消灯。朝に なると 下に ふつうの 絵を 入れ、上の ぼかしを 不透明度 だけで 消す
    /// F-B-09:ぼかした 中身は 読まない。消灯の 層は 友だち 0人の Friends では［友だちをよぶ］も 押せる
    /// 段階78:友だち 0人の Friends は ぼかした 0人の 画面(見出し ・ 封筒が にじんだ 層)を 重ねず、ただの 地に する(夜の 画面を 静かに)
    @ViewBuilder private func nightVeiled<C: View>(invite: Bool = false, bottom: CGFloat = 12, @ViewBuilder _ content: () -> C) -> some View {
        ZStack {
            if !showNight { content().transition(.identity) }
            if showNight {
                if invite && noFriends { LTColor.bg.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true).transition(.opacity) }
                else { content().blur(radius: 26).brightness(-0.5).allowsHitTesting(false).accessibilityHidden(true).transition(.opacity) }
            }
            if showNight { nightLayer(invite: invite, bottom: bottom).transition(.opacity) }
        }
    }

    /// F-B-15:GOOD MORNING を 出すか(1日1回)。時刻と 中身は 同じ input から(前面に もどった 直後の 古い 中身では 決めない:
    /// 夜 → 朝 ・ 日付が かわると task が もう一度 走る)。ほかの シートや 全画面が 出て いる 間は 出さない(閉じたら もう一度)。
    /// 「出した」印は GOOD MORNING が 本当に 出た 時(onShown)だけ。Host の 全画面などで 出せなかった 時は もどして、次の 機会に
    @MainActor private func checkGoodMorning() async {
        let forced = UserDefaults.standard.bool(forKey: "debugGM") && !morningForced      // 見本どり 用(-debugGM YES):1回だけ
        let wants = HomeV134Rules.shouldShowGoodMorning(now: input.now, lastShownDay: GoodMorningStore.lastShownDay, hasYesterday: yesterdayWaiting > 0) || forced
        // 開いた まま 9:00 を むかえた:GOOD MORNING を 出さない 時 だけ ここで 1回 鳴らす
        let flipped = HomeV134Rules.morningFlipped(lastCheckedNight: morningCheckedNight, night: night)
        morningCheckedNight = night
        if HomeV134Rules.ringsNineAMOnCheck(flipped: flipped, willShowGoodMorning: wants) { LTHaptics.play(.nineAM) }
        guard wants, HomeV134Rules.canPresentGoodMorning(sheetOpen: sheetOpen, covered: covered, blocked: morningBlocked) else { return }
        try? await Task.sleep(for: .seconds(0.4))
        guard !Task.isCancelled, HomeV134Rules.canPresentGoodMorning(sheetOpen: sheetOpen, covered: covered, blocked: morningBlocked) else { return }
        morningForced = true
        morningAppeared = false
        showMorning = true
        // 出せなかった(Host の 全画面の 上など)時は もどす。この task は showMorning で id が かわって 止まるので、別の Task で 見る
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if showMorning && !morningAppeared { morningBlocked = true; showMorning = false }
        }
    }

    /// S118M:9:00 の First Take の 候補(自分の きのうの いちばん 早い 1枚 + 友だちの のせた First Take)
    private var firstTakeCandidates: [FirstTakeFrameS118] {
        FirstTakeMorningRulesS118.frames(mine: input.mine, posts: published)
    }

    /// S118M:まだ 見て いない First Take が あれば 出す(ほかの シート ・ 覆いが ある 間は 出さない ・ GOOD MORNING は 閉じた あと)
    @MainActor private func checkFirstTakeMorning() async {
        let fresh = FirstTakeMorningRulesS118.unseen(firstTakeCandidates, seen: FirstTakeSeenStoreS118.seen(now: input.now), night: night)
        guard !fresh.isEmpty, !showFirstTake, !sheetOpen, !covered else { return }
        firstTakeFrames = fresh
        showFirstTake = true
    }

    /// F-B-16:今日の フィルムの バー。1枚 以上 撮った 日は 現像中、0枚の 日は シート。
    /// 現像中へ 行く 時、バーに 出て いた 送れなかった 写真の 1行は「見た」(バーの 字と 読み上げで 伝えた)
    private func openFilm() {
        LTHaptics.play(.tap)
        switch HomeV134Rules.filmBarRoute(shotCount: input.shotsUsed) {
        case .develop: _ = LattagUploadStatus.shared.markDropsSeen(); actions.openDevelop()
        case .sheet: showFilm = true
        }
    }

    /// S116(ユーザーの 決定 2026-12-13):Friend 0人の Home = 「Lattagにいる人」(封筒は 消した)。
    /// さがす 欄 ・ 招待 ・ 届いた リクエスト ・ 知り合いかも ・ Lattagにいる人(行に［＋ 追加］)
    private var zeroFriendsContent: some View {
        ZeroFriendsHomeS116(inboxCount: input.inboxCount,
                            onSearch: { actions.searchByID() }, onScanQR: { actions.scanQR() },
                            onInvite: { actions.openInviteCard() }, onInbox: { actions.openRequests() }, onOpenFriends: { actions.openFriends() },
                            onRequestSuggested: { p in request(p) { await suggest.request(p, myName: $0, myUsername: $1) } },
                            onRequestPerson: { p in request(p) { await DiscoverStoreS116.shared.request(p, myName: $0, myUsername: $1) } })
    }

    /// S110 ・ S116:［＋ 追加］= 友だちリクエスト(Friends の 画面と 同じ 道 ・ 同じ 振動)
    private func request(_ s: FriendSuggestionS73, _ send: @escaping @MainActor (String, String) async -> FriendSuggestRulesS73.After) {
        Haptics.play(.click)
        Task { @MainActor in
            switch await send(input.avatarName, UserProfile.current(from: profiles)?.username ?? "") {
            case .requested: Haptics.play(.success)
            case .remove: LTHaptics.play(.friend)
            case .failed: Haptics.play(.warn); actions.toastError(FriendActionV165.failedText)
            }
        }
    }

    @ViewBuilder private var rootContent: some View {
        if #available(iOS 26.0, *) { modernRoot } else { legacyRoot }
    }

    /// iOS 18〜25:これまでの 自作の ガラスの バー
    private var legacyRoot: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                LTColor.bg.ignoresSafeArea()
                MorningGlowV147(level: showNight ? 0 : 0.8)
                nightVeiled(invite: tab == 0, bottom: HomeV134Rules.bottomBarInset(safeBottom: g.safeAreaInsets.bottom)) {
                    ZStack {
                        // 段階67:見えない 方の 層(opacity 0 で のこす)の くり返しの 動きを 止める(ltOnScreen ・ Trip 0件の 流れる チップ)
                        feed(width: g.size.width, safeTop: g.safeAreaInsets.top, safeBottom: g.safeAreaInsets.bottom, screenHeight: g.size.height)
                            .environment(\.ltOnScreen, layerOnScreen && tab == 0)
                            .opacity(tab == 0 ? 1 : 0).allowsHitTesting(tab == 0)
                        TripHubView(items: input.trips, now: input.now, onOpen: { actions.openTrip($0) }, onNew: { actions.newTrip() }, onJoinKey: { actions.joinKey() }, onQR: { actions.openTripQR($0) },
                                    position: $tripPos, topInset: g.safeAreaInsets.top + 62, onScroll: { v in if tab == 1 { setCompact(scrollY: v) } }, visible: tab == 1, onRefresh: refreshTrips, friendPosts: input.posts)
                            .ignoresSafeArea(edges: .top)
                            .modifier(BarEdgeFadeV136(inset: HomeV134Rules.bottomBarInset(safeBottom: g.safeAreaInsets.bottom)))
                            .environment(\.ltOnScreen, layerOnScreen && tab == 1)
                            .opacity(tab == 1 ? 1 : 0).allowsHitTesting(tab == 1)
                    }
                    .animation(.easeOut(duration: 0.18), value: tab)
                }
                header(safeTop: g.safeAreaInsets.top, width: g.size.width)
                bottomBar(safeBottom: g.safeAreaInsets.bottom)
            }
        }
    }

    /// iOS 26〜:標準の TabView(Friends | Trip は 1つの ガラスの カプセル、# は 離れた ガラスの 丸 = Tab(role: .search))。
    /// 「今日の フィルム」は tabViewBottomAccessory。下に スクロールすると タブが 小さくなり、アクセサリーが 横に 入る。
    @available(iOS 26.0, *)
    private var modernRoot: some View {
        HomeTabLookV55.applyOnce()          // 段階55:タブの 数の 丸の 色(タブが 作られる 前に 1回)
        return GeometryReader { g in
            ZStack(alignment: .top) {
                LTColor.bg.ignoresSafeArea()
                MorningGlowV147(level: showNight ? 0 : 0.8)
                TabView(selection: Binding(get: { tab }, set: { selectTab($0) })) {
                    Tab(value: 0) {
                        tabLayer(invite: true) { feed(width: g.size.width, safeTop: g.safeAreaInsets.top, safeBottom: 0, screenHeight: g.size.height, modern: true) }
                    } label: { Label("Friends", systemImage: tab == 0 ? "person.2.fill" : "person.2") }
                    Tab(value: 1) {
                        tabLayer {
                            TripHubView(items: input.trips, now: input.now, onOpen: { actions.openTrip($0) }, onNew: { actions.newTrip() }, onJoinKey: { actions.joinKey() }, onQR: { actions.openTripQR($0) },
                                        position: $tripPos, topInset: g.safeAreaInsets.top + 62, onScroll: { v in if tab == 1 { setCompact(scrollY: v) } }, visible: tab == 1, onRefresh: refreshTrips, friendPosts: input.posts)
                                .ignoresSafeArea(edges: .top)
                        }
                    } label: { Label("Trip", systemImage: tab == 1 ? "ticket.fill" : "ticket") }
                    .badge(input.tripBadge)          // 数の 丸の 色は HomeTabLookV55(ベルと 同じ LTColor.badge)
                    // v144 F1-3:# の 画像が タブバーで 空に なる(SVG アセットは 出ない)ので SF シンボルに する。
                    // 段階55:選んだ タブは 白(tint)・ # だけ ライム(押せる 主役 1つ)。撮れない 間は 灰
                    Tab(value: 2, role: .search) {
                        Color.clear
                    } label: {
                        Label { Text(status.lensLocked ? "9:00から" : "撮る") } icon: { Image(uiImage: HomeTabLookV55.hash(locked: status.lensLocked)) }
                    }
                }
                .tint(HomeTabLookV55.selectedTint)
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory { FilmAccessoryV143(status: status, input: input) { openFilm() } }
                header(safeTop: g.safeAreaInsets.top, width: g.size.width)
            }
        }
    }

    /// 1つの タブの 中身。夜(0:00〜9:00)は ぼかして 暗くし、上に「9:00まで」の 画面を 重ねる(タブの バーは 隠さない)
    @available(iOS 26.0, *)
    private func tabLayer<C: View>(invite: Bool = false, @ViewBuilder _ content: () -> C) -> some View {
        nightVeiled(invite: invite, bottom: 12, content)
    }

    /// 消灯中(0:00〜9:00)の 上の 層:カウントダウン。友だち 0人の Friends では その 下に［友だちをよぶ］を
    /// ぼかしの 外に 出して 押せる ように する(F-B-09 ・ v172)。縦に ならべて 重ならない
    /// 招待が ある 時は 上の バー(ベル ・ ロゴ ・ プロフィール 約 56pt)の 下から ならべ、入らない 高さでは フィルムの 列を はぶく(ViewThatFits)
    private func nightLayer(invite: Bool, bottom: CGFloat) -> some View {
        let showsInvite = invite && noFriends
        return VStack(spacing: 0) {
            ViewThatFits(in: .vertical) {
                LightsOutV134(times: input.shotTimes, videoMs: input.shotVideoMs, target: status.target, now: input.now)
                LightsOutV134(times: input.shotTimes, videoMs: input.shotVideoMs, target: status.target, now: input.now, compact: true)
            }
            if showsInvite {
                // S116:夜も 招待は ぼかしの 外で 押せる 白い ボタン 1つ(封筒は 消した ・ 押すと よぶ シート)
                Button { actions.openInviteCard() } label: {
                    Label(LTCopy.s74FriendsInvite, systemImage: "paperplane.fill")
                        .ltText(.button).foregroundStyle(LTColor.bg)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 22).frame(minHeight: 50)
                        .background(LTColor.ink, in: Capsule())
                }
                .buttonStyle(.lt(.button))
                .accessibilityIdentifier("home.zero.nightInvite")
                .padding(.bottom, bottom + 22)
            }
        }
        .padding(.top, showsInvite ? 56 : 0)
    }

    private var noFriends: Bool { HomeV134Rules.hasNoFriends(friendCount: max(input.friendCount, input.friendList.count, input.posts.count)) }

    /// タブ・# の 選びかた。# は タブに ならず、撮影を はじめる(いまの タブは そのまま)
    private func selectTab(_ v: Int) {
        if v == 2 { shoot(); return }
        guard v != tab else { return }
        LTHaptics.play(.select)
        tab = v
    }

    // MARK: 上

    private func header(safeTop: CGFloat, width: CGFloat) -> some View {
        ZStack(alignment: .top) {
            // 段階55:黒の グラデ(明るい 写真でも ロゴ ・ ベルが 沈まない)。iOS 26 の Friends は システムの 上の ふちを 消して この グラデ 1つに(TopBarEdgeV55)
            // ベル ・ ロゴ ・ アイコンの 列の 下まで ほぼ 黒(スクロールした 見出しが バーの 字と 重なって 読めない ように)、その 下で ふっと 消える
            LinearGradient(stops: HomeV134Rules.headerScrim(safeTop: safeTop).map { .init(color: .black.opacity($0.opacity), location: $0.location) }, startPoint: .top, endPoint: .bottom)
                .frame(height: safeTop + HomeV134Rules.headerScrimHeight).frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: LTSpacing.s) {
                HStack {
                    // 段階55:上の バーの 丸は ガラスの 丸(LTCircleButton ・ 見た目 40 ・ 押せる 所 48)。数の 丸は 1色(LTColor.badge)
                    LTCircleButton(systemImage: "bell.fill", label: input.inboxCount > 0 ? String(localized: "通知。\(input.inboxCount)件") : String(localized: "通知"), style: .glass, size: HomeV134Rules.topBarButton) { actions.openRequests() }   // 段階76:ぬりの ベル ・ 少し 大きく
                        .frame(width: HomeV134Rules.topBarHit, height: HomeV134Rules.topBarHit)
                        .accessibilityIdentifier("topBar.bell")
                        .overlay(alignment: .topTrailing) { if input.inboxCount > 0 { countBadge(input.inboxCount).allowsHitTesting(false).accessibilityHidden(true) } }
                    Spacer()
                    Button { actions.openProfile() } label: {
                        LTAvatar(name: input.avatarName, image: input.avatar, size: HomeV134Rules.topBarButton)   // 段階76:ベルと 同じ 大きさ
                            .overlay(Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1.5))
                            .frame(width: HomeV134Rules.topBarHit, height: HomeV134Rules.topBarHit).contentShape(Circle())
                    }.buttonStyle(.lt(.icon)).accessibilityLabel("プロフィール").accessibilityIdentifier("topBar.profile")
                }
                .padding(.horizontal, LTSpacing.gutter - (HomeV134Rules.topBarHit - HomeV134Rules.topBarButton) / 2)       // 丸の 見た目の 端が 画面の 端から 16
                .overlay {
                    // 段階55:電波が ない 間は ロゴの 場所に「オフライン・〇:〇〇時点」(入れかえ)。バーも 中身も 動かさず、何も かくさない
                    if net.offline {
                        OfflineBandV170(asOf: feedStore.lastUpdated).allowsHitTesting(false)
                            .padding(.horizontal, HomeV134Rules.topBarHit + LTSpacing.s)
                            .transition(.opacity)
                    } else {
                        Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 25).foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.35), radius: 6)       // 明るい 写真の 上でも 沈まない(影は 1回 描く だけ)
                            .allowsHitTesting(false)
                            .accessibilityLabel(Brand.name).accessibilityAddTraits(.isHeader).accessibilityIdentifier("topBar.title")   // 段階48:題が 見えるかを UI テストが 見る
                            .transition(.opacity)
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    private func countBadge(_ n: Int) -> some View {
        // 小さな 丸の 数(大きく しない)。ベル ・ タブで 同じ 色(LTColor.badge)
        // 段階76:見本(赤い 丸に 白い 数字)に あわせて 少し 大きく ・ ベルの 右上に 半分 かかる
        Text(n > 9 ? "9+" : "\(n)").font(LTFont.fixed(13, weight: .heavy)).foregroundStyle(.white).monospacedDigit()
            .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22).background(LTColor.badge, in: Capsule())
            .overlay(Capsule().strokeBorder(.black, lineWidth: 2))
            .offset(x: 4, y: -2)
    }

    // MARK: Friends

    private func feed(width: CGFloat, safeTop: CGFloat, safeBottom: CGFloat, screenHeight: CGFloat, modern: Bool = false) -> some View {
        // 段階55:iOS 26 の Friends は 上の バーを safeAreaBar で 登録して、システムの やわらかい ふち(下と 同じ 考え)。
        // 中身の 上の 余白は その ぶん 引く(0人 Home は さわらない:バーを 置かない)
        let top = HomeV134Rules.feedTopPadding(safeTop: safeTop)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {                    // v144 F2:見えて いる 投稿だけ 作る
                if noFriends {
                    // S116:Friend 0人は「Lattagにいる人」。「あなたのきのう」カードも 出さない。下は バーの 下へ ふつうに 流れる
                    zeroFriendsContent
                    Color.clear.frame(height: modern ? 24 : BarEdgeFadeV136.trailingSpace)
                } else {
                // F-G-04:電波は あるのに 読めなかった(5xx ・ 401 ・ 時間切れ)時は、前の 分の 上に「読みこめませんでした」［もう一度］
                if feedFailed {
                    LTErrorRow { Task { await FriendFeedStore.shared.refresh("もう一度") } }
                        .padding(.horizontal, LTSpacing.gutter)
                }
                // 段階78:上の バーの ぶんは 中身の 余白では なく スクロールの 上の 余白(contentMargins)。引っぱった 時の ぐるぐるが バーの 下に 出る
                // S118P:左右の 余白は カードの 中(まだの 1枚は BeReal の ように 写真が 画面の 端まで)
                YesterdayCardV134(input: input, onShoot: { shoot() }, onOpen: { LTHaptics.play(.tap); actions.openMyYesterday() })
                    .padding(.top, feedFailed ? LTSpacing.m : 0)
                circles.padding(.top, LTSpacing.l)
                // S118L:きのうの Sync ・ お題(ある 時 だけ ・ 友だちの のせた 写真 だけ)
                PromptSyncSectionsS118(posts: published, mine: input.mine, now: input.now,
                                       onOpen: { id in if let i = storyPeople.firstIndex(where: { $0.id == id }) { story = i } },
                                       onOpenMine: { actions.openMyYesterday() })
                if !published.isEmpty {
                    feedHeader.padding(.horizontal, LTSpacing.gutter).padding(.top, 28)
                    ForEach(published) { p in
                        PostV134(post: p, onReply: { actions.openChat(p.friendID, p.name) },
                                 onMute: { mute(p) }, onReport: { reporting = p }, onBlock: { blocking = p }).padding(.top, 14)
                    }
                }
                // 段階86:まだの 人は 写真だけ かくした カード(時刻 ・ タグ ・ 場所 ・ 曲は 見える)
                if !pending.isEmpty { pendingSection.padding(.top, 28) }
                // 段階47:友だちの 下に フォロー中の 公開垢の 写真(返信 ・ #で返す なし ・ 長押し / … で 報告 ・ ブロック ・ フォローをやめる)
                if !followedVisible.isEmpty {
                    FollowedSectionHeadS47().padding(.horizontal, LTSpacing.gutter).padding(.top, 34)
                    ForEach(followedVisible) { p in
                        PostV134(post: p, onReply: {}, onReport: { reporting = p }, onBlock: { blocking = p }, onUnfollow: { unfollow(p) }).padding(.top, 14)
                    }
                }
                if !muted.isEmpty { mutedRow.padding(.top, 24) }
                suggestCard.padding(.top, 34)
                endMark.padding(.top, 40)
                Color.clear.frame(height: modern ? 30 : BarEdgeFadeV136.trailingSpace)
                }
            }
        }
        .scrollPosition($feedPos)
        .contentMargins(.top, top + debugPull, for: .scrollContent)                     // S116:0人の Home も 同じ 上の 余白(上の バーの 下から)
        .modifier(BottomHardEdgeV147())
        .modifier(BarEdgeFadeV136(inset: modern ? 0 : HomeV134Rules.bottomBarInset(safeBottom: safeBottom), enabled: !modern))
        .modifier(TopBarEdgeV55(enabled: modern))
        .scrollDisabled(night)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, v in if tab == 0 { setCompact(scrollY: v) } }
        // 段階92:いちばん 上で 80pt 引っぱって はなす = みんなの 投稿(段階78 の 引っぱって 読みなおすは かさなる ので やめ、ひらく 時に 読みなおす)
        .onScrollGeometryChange(for: CGFloat.self) { FeedGridRulesS92.pull(offsetY: $0.contentOffset.y + $0.contentInsets.top) } action: { _, d in pull.update(d, enabled: gridEnabled) }
        .onScrollPhaseChange { old, new in if old == .interacting, new != .interacting, pull.release() { openGrid() } }
        .overlay(alignment: .top) { if gridEnabled { FeedPullHintS92(pull: pull).padding(.top, top) } }
        .ignoresSafeArea(edges: .top)
    }

    /// 段階78:Friends を 引っぱって 読みなおす(夜 ・ 友だち 0人は 付けない:読む 物が ない)
    private var feedRefresh: (() async -> Void)? {
        guard !night && !noFriends else { return nil }
        return { await FriendFeedStore.shared.refresh("もう一度") }
    }

    /// 段階92:みんなの 投稿を 出せるか(夜 ・ 友だち 0人は 出さない)
    private var gridEnabled: Bool { FeedGridRulesS92.enabled(night: night, noFriends: noFriends) }
    /// 段階92:一覧を ひらく(ひらく 時に 読みなおす ・ 一覧の 中でも 引っぱって 読みなおせる)
    private func openGrid() {
        guard gridEnabled, !showGrid else { return }
        LTHaptics.play(.sheet)
        showGrid = true
        if let r = feedRefresh { Task { await r() } }
    }
    /// 段階92:一覧の 1枚 → 一覧を とじて その 人の 投稿を 全画面で(ストーリー)
    private func openFromGrid(_ p: YesterdayV64Input.Post) {
        showGrid = false
        guard let i = input.posts.firstIndex(where: { $0.id == p.id }) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { story = i }
    }
    /// 見本どり 用:`-debugPullHint 70` で 引っぱった 形(中身を その ぶん 下げて 印を 出す)
    private var debugPull: CGFloat {
        #if DEBUG
        return CGFloat(UserDefaults.standard.double(forKey: "debugPullHint"))
        #else
        return 0
        #endif
    }

    /// 段階78:Trip の 一覧を 引っぱって 読みなおす(CloudKit の 差分 だけ)
    private func refreshTrips() async { await CloudKitManager.current?.handleRemoteNotification() }

    /// 知り合いかも:顔 3つ + 1行(0人なら 何も 出さない)。押すと Friends の 画面
    @ViewBuilder private var suggestCard: some View {
        let people = suggest.homeItems
        if !people.isEmpty {
            FriendSuggestCardS73(people: people, images: suggest.images) { actions.openFriends() }
                .padding(.horizontal, LTSpacing.gutter)
        }
    }

    /// 段階65:位置が 80pt を こえた / もどった 時 だけ 書く(同じ 値は 書かない)
    private func setCompact(scrollY: CGFloat) {
        let c = HomeScrollCompactRulesS65.compact(scrollY: scrollY)
        if c != compact { compact = c }
    }

    /// ミュートした 人を 除いた 投稿(のせた 人 → まだの 人の 順)
    private var visiblePosts: [YesterdayV64Input.Post] {
        HomeV134Rules.orderedCircles(input.posts.filter { !muted.contains($0.friendID) }) { $0.published && !$0.photos.isEmpty }
    }
    private var published: [YesterdayV64Input.Post] { visiblePosts.filter { $0.published && !$0.photos.isEmpty } }
    /// 段階47:フォロー中の 投稿(写真の ある 人 だけ ・ ミュートした 人 ・ フォローを やめた 直後の 人は 出さない)
    private var followedVisible: [YesterdayV64Input.Post] { input.followed.filter { !$0.photos.isEmpty && !muted.contains($0.friendID) && !unfollowed.contains($0.friendID) } }

    /// 段階47:フォローを やめる(相手に 知らせない)。返事の あとで 消し、フィードを 取りなおす
    private func unfollow(_ p: YesterdayV64Input.Post) {
        Task {
            if await LattagFollowsS47.unfollow(uid: p.friendID) {
                Haptics.play(.soft); unfollowed.insert(p.friendID)
                PeopleStoreV147.shared.setFollowing(p.friendID, false)
                await FriendFeedStore.shared.refresh("フォローをやめた")
            } else { Haptics.play(.warn); actions.toast(FriendActionV165.failedText) }
        }
    }
    private var pending: [YesterdayV64Input.Post] { visiblePosts.filter { !$0.published || $0.photos.isEmpty } }
    /// 段階95:ストーリーの 丸の 並び(自分の 予告 → のせた 人 → 予告 だけの 人 → まだの 人)。ミュートした 人の 予告は 出さない
    private var storyPeople: [YesterdayV64Input.Post] {
        TeaserRulesV175.storyPeople(posts: visiblePosts, teasers: input.teasers.filter { !muted.contains($0.ownerID) },
                                    mine: TeaserPostStoreV175.shared.story(now: input.now, name: LTCopy.s95StoryMe, avatar: input.avatar), now: input.now)
    }

    private var circles: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                let people = storyPeople
                ForEach(Array(people.enumerated()), id: \.element.id) { i, p in
                    Button { story = i } label: { circle(p) }.buttonStyle(.lt(.icon, haptic: .select))
                        .accessibilityIdentifier(p.teaser?.isMine == true ? "story.circle.me" : "story.circle")
                }
                Button { actions.openFriends() } label: {      // 段階78:Friends の 画面は 1つ(はじめての 説明の 門も 通る)
                    VStack(spacing: 7) {
                        Image(systemName: "plus").font(LTFont.fixed(20, weight: .bold)).foregroundStyle(LTColor.ink2)
                            .frame(width: 64, height: 64).background(Color.white.opacity(0.06), in: Circle())
                            .overlay(Circle().strokeBorder(LTEmptyRules.dash, style: LTEmptyRules.dashStyle))
                        Text("探す").ltText(.caption).foregroundStyle(LTColor.ink2)
                    }
                }.buttonStyle(.lt(.icon)).accessibilityLabel("\(LTCopy.wordFriend)を探す")   // 7.2:友だちに「追加」は 使わない
            }.padding(.horizontal, LTSpacing.gutter)
        }
    }

    /// 段階55:人の 丸は LTAvatar(色の 決め方は 1つ)。のせた 人は 白い 輪(見て いない 印 ・ ライムは「撮る」1つ)、まだの 人は 点線
    private func circle(_ p: YesterdayV64Input.Post) -> some View {
        let on = (p.published && !p.photos.isEmpty) || p.teaser != nil      // 段階95:予告も 白い 輪
        return VStack(spacing: 7) {
            LTAvatar(name: p.name, id: p.friendID, image: p.avatar, size: 56)
                .opacity(on ? 1 : 0.5)
                .frame(width: 64, height: 64)
                .overlay {
                    if on { Circle().strokeBorder(LTColor.ink, lineWidth: 2) }
                    else { Circle().strokeBorder(LTEmptyRules.dash, style: LTEmptyRules.dashStyle) }
                }
            Text(p.name).ltText(.caption).foregroundStyle(on ? LTColor.ink : LTColor.ink2).lineLimit(1).frame(width: 66)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(p.teaserOnly ? LTCopy.s95StoryTeaserA11y(name: p.name) : (on ? String(localized: "\(p.name)の投稿") : LTCopy.s55PendingA11y(name: p.name)))
    }

    /// S117G:写真 アプリの 日の 見出しと 同じ 段(題 28 bold → 日付 + 投稿した 人 15 regular の 1行)。
    /// Barlow の 日付 ・ 題の 横の 小さな 字を やめ、2段に まとめる(入らない 時は 日付 だけ)
    private var feedHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("昨日").ltText(.heading(28)).foregroundStyle(LTColor.ink)
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    feedSubLine(caption: true)
                    feedSubLine(caption: false)
                }
            }
            Spacer(minLength: 8)
            // 段階92:みんなの 投稿の 入口(引っぱる の ほかに 見つけられる ように)
            Button { openGrid() } label: {
                Image(systemName: "square.grid.3x3").font(LTFont.fixed(16, weight: .semibold)).foregroundStyle(LTColor.ink).frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(.lt(.icon, haptic: nil))
            .accessibilityLabel(LTCopy.s92GridOpenA11y).accessibilityIdentifier("feed.grid.open")
        }
    }

    /// 見出しの 下の 1行:「12月13日(日) · れな、あやなどが投稿した」
    private func feedSubLine(caption: Bool) -> some View {
        let names = caption ? HomeV134Rules.feedCaption(postedNames: published.map(\.name)) : ""
        let parts = [firstDate.map(HomeV134Rules.feedDay) ?? "", names].filter { !$0.isEmpty }
        return Text(verbatim: parts.joined(separator: " · ")).ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(1)
    }

    private func mute(_ p: YesterdayV64Input.Post) {
        LTHaptics.play(.tap)                  // メニューの 中の 行(Menu の Button)は 押した 形を 持たない ので ここで 1回
        MutedFriendsStore.mute(p.friendID); muted = MutedFriendsStore.ids
        actions.toast(String(localized: "\(p.name)をミュートしました"))
    }

    /// ミュート中の 人が いる 時だけ、一番 下に「もどす」を 出す
    private var mutedRow: some View {
        HStack {
            Text("ミュート中の人").ltText(.caption).foregroundStyle(LTColor.ink2)
            Spacer()
            Button { MutedFriendsStore.unmuteAll(); muted = [] } label: {
                Text("戻す").ltText(.button).foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Color.white.opacity(0.1), in: Capsule())
            }.buttonStyle(.lt(.button))
        }.padding(.horizontal, LTSpacing.gutter)
    }

    private func block(_ p: YesterdayV64Input.Post) {
        guard !p.friendID.isEmpty else { return }
        Task {
            // 段階47:lattag-server の 人(友だち ・ フォロー中)は サーバーで ブロック(フォローも 両方向 消える)
            if LattagFriends.on {
                guard await LattagFriends.block(uid: p.friendID) else { LTHaptics.play(.warning); actions.toast(FriendActionV165.failedText); return }
                await FriendFeedStore.shared.refresh("ブロック")
                LTHaptics.play(.success); actions.toast(String(localized: "\(p.name)をブロックしました")); return
            }
            _ = try? await ModerationService.blockUser(cloudKitUserRecordName: p.friendID, displayName: p.name, modelContext: modelContext)
            LTHaptics.play(.success)
            actions.toast(String(localized: "\(p.name)をブロックしました"))
        }
    }

    private var firstDate: Date? { published.first?.photos.first?.captured ?? input.mine.first?.captured }

    /// 段階86(段階55 の 顔の 1列を 上書き):まだ ひらいて いない 人は のせた 投稿と 同じ 形の カード。
    /// 写真だけ ぼかし + 鍵、時刻 ・ タグ ・ 場所 ・ 曲は 見せる。ミュート ・ 報告 ・ ブロックは 「…」と 読み上げの 操作
    private var pendingSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(LTCopy.s55PendingTitle).ltText(.title).foregroundStyle(LTColor.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, LTSpacing.gutter)
            ForEach(pending) { p in
                LockedPostV86(post: p, onLockedTap: { lockedTap(p) }, onMute: { mute(p) }, onReport: { reporting = p }, onBlock: { blocking = p })
                    .padding(.top, 14)
            }
        }
    }

    /// まだの 写真を 押した:叱らない(knock 1回)+ ひらく 条件の 1行
    private func lockedTap(_ p: YesterdayV64Input.Post) {
        let line = LTCopy.s86LockedToast(name: p.name)
        NotYetV171.touch(condition: line)
        actions.toast(line)
    }

    private var endMark: some View {
        VStack(spacing: 8) {
            LTAppMark(size: 34)
            Text(HomeV134Rules.endTitle).ltText(.title).foregroundStyle(.white).padding(.top, 10)
            Text(HomeV134Rules.endSub).ltText(.caption).foregroundStyle(LTColor.ink2)
        }.frame(maxWidth: .infinity)
    }

    // MARK: 下

    private func shoot() {
        if status.lensLocked { NotYetV171.touch(); actions.toast(status.night ? String(localized: "9:00から撮れます") : String(localized: "今日は、ここまで")); return }
        LTHaptics.play(.tap); actions.shoot()
    }

    private func bottomBar(safeBottom: CGFloat) -> some View {
        let anim: Animation? = reduceMotion ? nil : LTMotion.card
        return VStack(spacing: 10) {
            Spacer(minLength: 0)
            if !compact { accessory(compact: false) }
            HStack(spacing: 10) {
                if compact {
                    Button { withAnimation(anim) { tab = tab == 0 ? 1 : 0 } } label: {
                        Image(systemName: tab == 0 ? "person.2" : "ticket").font(LTFont.fixed(21, weight: .semibold)).foregroundStyle(LTColor.ink).frame(width: 56, height: 56)
                            .ltGlass(in: Circle(), interactive: true)
                    }.buttonStyle(.lt(.icon, haptic: .select)).accessibilityLabel(tab == 0 ? "Friends" : "Trip")
                    accessory(compact: true)
                } else {
                    tabs
                    Spacer(minLength: 0)
                }
                // v144 F1-3:iOS 26 より 前は 自前の ガラスの 丸ボタン(62pt・# ライム 27pt)。読み上げ名は「撮る」
                Button { shoot() } label: {
                    Image("HashGlyph").renderingMode(.template).resizable().scaledToFit().frame(width: 27).foregroundStyle(status.lensLocked ? LTColor.ink3 : LTColor.lime)
                        .frame(width: 62, height: 62)
                        .overlay(alignment: .bottomTrailing) {
                            if status.lensLocked { Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(LTColor.ink).padding(14) }
                        }
                        .ltGlass(in: Circle(), interactive: true)
                }
                .buttonStyle(.lt(.icon, haptic: nil)).accessibilityLabel(status.lensLocked ? "9:00から撮れます" : "撮る")     // 振動は shoot() の 中で 1回
            }
        }
        .padding(.horizontal, LTSpacing.gutter).padding(.bottom, max(safeBottom, 10) + 2)
        .background(alignment: .bottom) { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.97), location: 0.66), .init(color: .black.opacity(0), location: 1)], startPoint: .bottom, endPoint: .top).frame(height: 236).ignoresSafeArea().allowsHitTesting(false) }
        .animation(anim, value: compact)
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            tabButton("Friends", icon: "person.2", index: 0, badge: 0)
            tabButton("Trip", icon: "ticket", index: 1, badge: input.tripBadge)
        }
        .padding(4).ltGlass(in: Capsule())
    }

    private func tabButton(_ title: String, icon: String, index: Int, badge: Int) -> some View {
        Button { if tab != index { tab = index } else { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { if index == 0 { feedPos.scrollTo(edge: .top) } else { tripPos.scrollTo(edge: .top) } } } } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(LTFont.fixed(20, weight: .semibold))
                Text(title).ltText(.tabLabel)
            }
            .foregroundStyle(tab == index ? LTColor.ink : LTColor.ink2).frame(width: 92, height: 56)
            .background(tab == index ? Color.white.opacity(0.1) : .clear, in: Capsule())
            .overlay(alignment: .topTrailing) { if badge > 0 { countBadge(badge).padding(.top, 2).padding(.trailing, 16).accessibilityHidden(true) } }
        }.buttonStyle(.lt(.button, haptic: .select)).accessibilityLabel(badge > 0 ? String(localized: "\(title)。\(badge)件") : title).accessibilityAddTraits(tab == index ? [.isSelected] : [])
    }

    private func accessory(compact: Bool) -> some View {
        let s = status
        let up = LattagUploadStatus.shared                                                  // F-G-01(FilmAccessoryV143 と 同じ)
        let rv = LattagRevealStatus.shared                                                  // F-C-04 ・ F-G-08:撮った あと ひらけなかった 1枚は トーストに せず バーに のこす
        return Button { openFilm() } label: {
            FilmBarBodyV55(status: s, shots: input.shotsUsed, compact: compact)
                .padding(.horizontal, compact ? 12 : 14).frame(minHeight: compact ? 56 : 64).frame(maxWidth: .infinity)
                .ltGlass(in: Capsule(), interactive: true)
        }
        .buttonStyle(.lt(.button, haptic: nil))          // 振動は openFilm() の 中で 1回
        .accessibilityLabel(HomeV134Rules.filmAccessibilityLabel(s, waiting: up.waiting, cause: up.cause, dropLine: up.dropLine, revealLine: rv.line))
        .modifier(FilmBarA11yV170(status: s, shots: input.shotsUsed, now: input.now, route: HomeV134Rules.filmBarRoute(shotCount: input.shotsUsed)))
    }
}

enum HomeV134Parts {
    /// 段階55:頭文字の 丸の 色は LTAvatar と 同じ 決まり(LTAvatarRules)。Home の 丸と 押して ひらく 画面で 同じ 人が 同じ 色に なる。
    /// id(uid)が わかる 所は id を わたす(LTAvatar と 同じ キー)。名前 だけの 所は 名前
    static func color(_ name: String, id: String = "") -> Color {
        LTAvatarRules.color(for: LTAvatarRules.key(name: name, id: id))
    }
}


/// v136:スクロールの 中身が 下のバーの 上で ふわっと きえる。iOS 26 以降は システムの `scrollEdgeEffectStyle(.soft)`(自作の マスクではない)。
/// それより 前の OS は これまでどおり 黒い グラデーション(バーの 背景)。
struct BarEdgeFadeV136: ViewModifier {
    var inset: CGFloat
    /// false の 時は 何も しない(iOS 26 の 標準の タブでは システムが 下の ふちを 処理する)
    var enabled = true
    static var usesSystemEdgeEffect: Bool { if #available(iOS 26.0, *) { return true } else { return false } }
    /// 最後の 要素の 下の 余白(バーの 余白を とる OS では 少しで よい)
    /// バーの うしろの 黒の 濃さ。明るい カードの 上でも タブの 字が 読める ように 少し 残す(システムの ぼかしが ある OS は 弱め)
    static var shadeOpacity: Double { usesSystemEdgeEffect ? 0.6 : 0.85 }
    static var trailingSpace: CGFloat { usesSystemEdgeEffect ? 30 : 170 }

    func body(content: Content) -> some View {
        if !enabled { content }
        else if #available(iOS 26.0, *) {
            content
                // 完全に 透明(Color.clear)だと 効果が 出ない。ほぼ 透明の 板を バーとして 登録する
                .safeAreaBar(edge: .bottom, spacing: 0) { Rectangle().fill(Color.black.opacity(0.01)).frame(height: inset).allowsHitTesting(false) }
                .scrollEdgeEffectStyle(.hard, for: .bottom)
        } else {
            content
        }
    }
}


/// F-B-11:今日の フィルムの バーの 読み上げの 値(「あと7時間5分。3枚中1枚」)を 1分ごとに 作りなおし、押すと 何が ひらくかを Hint で 言う
struct FilmBarA11yV170: ViewModifier {
    var status: HomeV134Rules.FilmStatus
    var shots: Int
    /// Home の 時計(input.now。DEBUG の 時計も ふくむ)
    var now: Date
    /// 押すと ひらく 先(0枚 = シート ・ 1枚 以上 = 現像中)
    var route: HomeV134Rules.FilmBarRoute
    /// now を 受けとった 時刻(そこから 進んだ 分だけ 時計を 進める)
    private let anchor = Date()
    func body(content: Content) -> some View {
        LTEveryMinute { minute in                                // 段階68:TimelineView を 使わない(iOS 27.3 の 起動 フリーズ)
            content
                .accessibilityValue(HomeV134Rules.filmAccessibilityValue(status, shots: shots, now: now.addingTimeInterval(max(0, minute.timeIntervalSince(anchor)))))
                .accessibilityHint(HomeV134Rules.filmBarHint(route, night: status.night))
                .accessibilityIdentifier("home.filmBar")
        }
    }
}

/// v143:「今日の フィルム」(tabViewBottomAccessory の 中身)。小さく なった 時(.inline)は 短い 文言だけ
@available(iOS 26.0, *)
struct FilmAccessoryV143: View {
    var status: HomeV134Rules.FilmStatus
    var input: YesterdayV64Input
    var onTap: () -> Void
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var compact: Bool { placement == .inline }

    var body: some View {
        // F-G-01:送れずに 列に のこって いる 写真が ある 間は「N枚、送る準備中」+ いつ 送るか。
        // 送れなかった 写真が あれば(見るまで)下の 行を「N枚、送れませんでした・〇〇ため」に
        let up = LattagUploadStatus.shared
        let rv = LattagRevealStatus.shared                                                  // F-C-04 ・ F-G-08:撮った あと ひらけなかった 1枚は トーストに せず バーに のこす
        Button(action: onTap) {
            FilmBarBodyV55(status: status, shots: input.shotsUsed, compact: compact)
                .padding(.horizontal, 14).frame(maxWidth: .infinity)
        }
        .buttonStyle(.ltPlain)
        .accessibilityLabel(HomeV134Rules.filmAccessibilityLabel(status, waiting: up.waiting, cause: up.cause, dropLine: up.dropLine, revealLine: rv.line))
        .modifier(FilmBarA11yV170(status: status, shots: input.shotsUsed, now: input.now, route: HomeV134Rules.filmBarRoute(shotCount: input.shotsUsed)))
    }
}

/// 段階55:今日の フィルムの 帯の 中身(iOS 26 の アクセサリー ・ それ より 前の 自前の バーで 同じ 1つ)。
/// 左 = コマ 3つ ・ まんなか = 題 + 1行 ・ 右 = 「何までか」の 小さな 札 + 残り時間。
/// 夜(0:00〜9:00)は まんなかに 大きな 残り時間が ある ので 数字を 出さず、コマも 空(前の 日の 窓の 写真を「今日」と 見せない)
struct FilmBarBodyV55: View {
    var status: HomeV134Rules.FilmStatus
    var shots: Int
    var compact: Bool

    var body: some View {
        let up = LattagUploadStatus.shared
        let rv = LattagRevealStatus.shared
        let pending = ShotUploadRules.pendingTitle(up.waiting) ?? rv.title
        HStack(spacing: compact ? 10 : 12) {
            // 夜は コマを 出さない(まんなかの 消灯の 画面に 現像中の チェキが ある。0枚と 2枚を 同時に 見せない)
            if HomeV134Rules.filmBarShowsFrames(status) { frames }
            if compact {
                Text(HomeV134Rules.filmBarTitle(fallback: pending ?? up.dropTitle ?? status.shortLabel, filmDone: FilmLanding.shared.filmDoneShowing, shots: shots))
                    .ltText(.caption).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                if HomeV134Rules.filmBarShowsNumber(status) {
                    FilmCountdownV170(target: status.target, font: FilmBarTypeS117.numberCompact, style: LTColor.ink, unitFont: FilmBarTypeS117.unit)
                }
            } else if pending == nil, up.dropLine == nil, !status.night {
                // 段階68(ユーザーの 決定 2026-12-08「文字を 減らして シンプルに」):コマ + 1行 + 残り時間 だけ。枚数は コマで 見せる
                // S117G:ミュージックの ミニプレーヤーと 同じ 段(題 15 semibold ・ 数字は SF の 17 semibold ・ 単位は 小さく)
                Text(HomeV134Rules.filmBarTitle(fallback: HomeV134Rules.filmBarSimpleLine(shots: shots), filmDone: FilmLanding.shared.filmDoneShowing, shots: shots))
                    .ltText(.name).foregroundStyle(LTColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                FilmCountdownV170(target: status.target, font: FilmBarTypeS117.number, style: LTColor.ink, minimumScale: 1, unitFont: FilmBarTypeS117.unit)
                    .fixedSize()
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(HomeV134Rules.filmBarTitle(fallback: pending ?? status.title, filmDone: FilmLanding.shared.filmDoneShowing, shots: shots)).ltText(.name).foregroundStyle(LTColor.ink)
                    if pending == nil, let line = up.dropLine { FilmDropLineV134(line: line, short: up.dropTitle ?? line) }
                    else if HomeV134Rules.filmBarShowsSubLine(status, pending: pending != nil) { FilmSubLineV134(line: HomeV134Rules.filmBarSubLine(status, pending: up.waiting > 0, cause: up.cause, revealSub: rv.title == nil ? nil : rv.sub)) }
                }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                if HomeV134Rules.filmBarShowsNumber(status) {
                    // 数字の すぐ 上に「何までの 時間か」(0枚 = 24:00まで ・ 撮った あと = 9:00まで)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(status.shortLabel).ltText(.caption).foregroundStyle(LTColor.ink2).lineLimit(1)
                        FilmCountdownV170(target: status.target, font: FilmBarTypeS117.number, style: LTColor.ink, minimumScale: 1, unitFont: FilmBarTypeS117.unit)
                    }
                    .fixedSize()
                }
            }
        }
    }

    /// 撮った 枚数の コマ 3つ。S117G:ミルクの グラデ(紙の 質感)を やめ、平らな 白 / 細い 線 だけ(ページの 点と 同じ 静かさ)
    private var frames: some View {
        HStack(spacing: compact ? 3 : 4) {
            ForEach(0..<3, id: \.self) { i in
                let used = HomeV134Rules.filmBarFrameUsed(i, shots: shots, status: status)
                RoundedRectangle(cornerRadius: compact ? 2.5 : 3.5, style: .continuous)
                    .fill(used ? LTColor.ink : Color.clear)
                    .overlay(RoundedRectangle(cornerRadius: compact ? 2.5 : 3.5, style: .continuous).strokeBorder(Color.white.opacity(used ? 0 : 0.35), lineWidth: 1.25))
                    .frame(width: compact ? 10 : 13, height: compact ? 14 : 18)
                    // 撮った チェキが とんで 入る 先(`ShotFlightOverlay`)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { FilmLanding.shared.slotFrames[i] = $0 }
            }
        }.accessibilityHidden(true)
    }
}

/// S117G:今日の フィルムの 帯の 数字の 字(SF Pro ・ 大きく しない ・ 数字の 幅は そろえる)。Barlow の 26pt は やめた
enum FilmBarTypeS117 {
    static let number = LTFont.fixed(17, weight: .bold)
    static let numberCompact = LTFont.fixed(15, weight: .bold)
    static let unit = LTFont.fixed(13, weight: .medium)
}

/// 今日の フィルムの バーの 下の 行。入らない 時は 短い 形(「…」で 切らない ・ 長い 形は シートと 読み上げに のこす)
struct FilmSubLineV134: View {
    let line: (full: String, short: String)

    var body: some View {
        ViewThatFits(in: .horizontal) {
            label(line.full)
            label(line.short)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).ltText(.caption).foregroundStyle(LTColor.ink2).lineLimit(1)     // 中身の 字は 12pt 以上(F-Z-03)
    }
}

/// F-G-01:今日の フィルムの バーの 下の 行(送れなかった 写真)。理由まで 入らない 幅では「N枚、送れませんでした」だけ(理由は シートに)。
/// 見た(シートを ひらいた)ら 消える。色は 下の 行と 同じ ink2 ・ 絵は シートの 行と 同じ 形の SF Symbol
struct FilmDropLineV134: View {
    let line: String
    let short: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            label(line)
            label(short)
        }
    }

    private func label(_ text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "exclamationmark.circle").font(LTFont.fixed(12, weight: .semibold))
            Text(text).ltText(.caption)
        }
        .foregroundStyle(LTColor.ink2).lineLimit(1)
    }
}


// MARK: - 段階55:Home の 見た目の 決まり(テストは ここ)

extension HomeV134Rules {
    /// 上の バーの 高さ(ベル ・ ロゴ ・ アイコンの 列 48 + 上下の 余白)
    static let topBarRow: CGFloat = 56

    /// フィードの いちばん 上の 余白(バーの 下から 10)
    static func feedTopPadding(safeTop: CGFloat) -> CGFloat {
        max(0, safeTop + topBarRow + 10)
    }

    /// 上の バーの うしろの 黒の グラデ。高さは safeTop + headerScrimHeight。
    /// 段階55 の レビュー:iOS 26 の やわらかい ふち + 0.7 の 黒 では、スクロールした 見出し(Following など)が バーの 字の 真下に 読める ほど 透けた。
    /// (ほぼ 透明の 板を safeAreaBar に 登録した 時の システムの ふちは、上の グラデの さらに 上に 中身を 描いて いた ので やめた:TopBarEdgeV55)。
    /// バーの 列の 下(safeTop + topBarRow)まで 黒に して、その 下の headerScrimFade で 0 へ
    static func headerScrim(safeTop: CGFloat) -> [(opacity: Double, location: CGFloat)] {
        let h = max(1, safeTop + headerScrimHeight)
        let barEnd = min(0.95, max(0.05, (safeTop + topBarRow) / h))
        return [(1, 0), (1, barEnd), (0, 1)]
    }
    /// S117G:36 → 14。止まって いる 中身(フィードの 一番 上 ・ Trip の 月の 題)に グラデが かからない ように、
    /// 中身の 上の 余白(バーの 下から 6〜10)の あたりで 0 に なる(スクロールした 字だけ バーの 下で 消える)
    static let headerScrimFade: CGFloat = 14
    static var headerScrimHeight: CGFloat { topBarRow + headerScrimFade }

    /// 帯に 残り時間を 出すか(夜は まんなかに 大きく 出る ので 帯では 出さない ・ 同じ 数を 2回 出さない)
    static func filmBarShowsNumber(_ s: FilmStatus) -> Bool { !s.night }

    /// 段階68:帯の 1行(昼)。撮った あと = いつ ひらくか ・ 0枚 = いつまで 撮れるか。右の 数字は その 時刻までの 残り
    static func filmBarSimpleLine(shots: Int) -> String { shots > 0 ? String(localized: "9:00に開く") : String(localized: "24:00まで撮れる") }

    /// 帯に コマを 出すか。夜(0:00〜9:00)は 出さない:まんなかの 消灯の 画面が 現像中の チェキ(撮った 枚数)を 出す ので、
    /// 帯に 空の コマを 並べると 同じ 画面で 0枚と 2枚が 食いちがう。帯は「9:00から撮れる」だけ
    static func filmBarShowsFrames(_ s: FilmStatus) -> Bool { !s.night }

    /// 段階78:帯の 下の 行を 出すか。夜は 題 だけ(「9:00から撮れる」は まんなかの 残り時間と 同じ ことを 言う)。
    /// 送れて いない ・ ひらけなかった 写真が ある 時は 夜も 出す(その 1行で 理由を 伝える)
    static func filmBarShowsSubLine(_ s: FilmStatus, pending: Bool) -> Bool { !s.night || pending }

    /// 帯の コマ i が 埋まって いるか(夜は コマ ごと 出さない)
    static func filmBarFrameUsed(_ i: Int, shots: Int, status: FilmStatus) -> Bool {
        !status.night && i < min(3, max(0, shots))
    }

    /// 帯の 下の 行。0枚の 日は 数字の 上に「24:00まで」が ある ので「あと3枚撮れる」だけ(同じ 字を 2回 出さない)
    /// きのうの 写真が 待って いる 日の 短い 形も「撮るとひらく」だけ(「24:00まで」は 数字の 上に ある)
    static func filmBarSubLine(_ s: FilmStatus, pending: Bool, cause: ShotUploadRules.WaitCause, revealSub: String?) -> (full: String, short: String) {
        if !pending, revealSub == nil, s.sub == LTCopy.filmSubZero { return (LTCopy.s55FilmBarZero, LTCopy.s55FilmBarZero) }
        if !pending, revealSub == nil, s.subShort == LTCopy.filmSubWaiting { return (s.sub, LTCopy.s54RuleShort) }
        return filmSubLine(s, pending: pending, cause: cause, revealSub: revealSub)
    }

    /// あなたのきのうの カードの 1行が 1行に 入らない 時の 短い 形(「1枚 / ひらく」で 折れない)
    static func yesterdayLineShort(_ line: String) -> String {
        line == String(localized: "1枚撮ると、昨日の1枚が開く") ? LTCopy.s55CardShootShort : line
    }
}

/// 段階55:iOS 26 の フィードの 上の ふち。システムの ふち(safeAreaBar + scrollEdgeEffect)は スクロールした 見出しを
/// 上の グラデの 上に 透かして 描いた(ベル ・ ロゴの 真下で 読めた)ので、上は システムの ふちを 消し、Home の 黒の グラデ 1つで 消す。
/// enabled が false の 時(0人 Home ・ iOS 26 より 前)は なにも しない
struct TopBarEdgeV55: ViewModifier {
    var enabled: Bool
    func body(content: Content) -> some View {
        if enabled, #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

/// 段階55:iOS 26 の 標準の タブの 見た目。選んだ タブ = 白(tint)・ # = ライム(押せる 主役 1つ)・ 数の 丸 = ベルと 同じ LTColor.badge
@MainActor
enum HomeTabLookV55 {
    static let selectedTint = LTColor.ink
    private static var applied = false

    /// タブの 数の 丸の 色(タブが 作られる 前に 1回)。iOS 26 の タブは 項目の 見た目(UITabBarAppearance)で 色を 決める
    static func applyOnce() {
        guard !applied else { return }
        applied = true
        let badge = UIColor(LTColor.badge)
        let look = UITabBarAppearance()
        look.configureWithDefaultBackground()
        for item in [look.stackedLayoutAppearance, look.inlineLayoutAppearance, look.compactInlineLayoutAppearance] {
            item.normal.badgeBackgroundColor = badge
            item.selected.badgeBackgroundColor = badge
        }
        UITabBar.appearance().standardAppearance = look
        UITabBar.appearance().scrollEdgeAppearance = look
        UITabBarItem.appearance().badgeColor = badge
    }

    /// # の 絵(tint に 染まらない ように 色つきの 絵 ・ 撮れない 間は 灰)
    static func hash(locked: Bool) -> UIImage {
        let config = UIImage.SymbolConfiguration(weight: .semibold)
        let base = UIImage(systemName: "number", withConfiguration: config) ?? UIImage()
        return base.withTintColor(UIColor(locked ? LTColor.ink3 : LTColor.lime), renderingMode: .alwaysOriginal)
    }
}

/// 段階65:Home の 下の バーが 小さく なる 位置(80pt より 下へ スクロール した 時)
enum HomeScrollCompactRulesS65 {
    static let threshold: CGFloat = 80
    static func compact(scrollY: CGFloat) -> Bool { scrollY > threshold }
}

// MARK: - Home の 覆い(GOOD MORNING を 出さない 判定 ・ 動画を 止める 判定に 使う)

/// Home の Host の シート ・ 全画面が 出て いる(Host が 入れる)
private struct HomeCoveredKeyV169: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var homeCoveredV169: Bool { get { self[HomeCoveredKeyV169.self] } set { self[HomeCoveredKeyV169.self] = newValue } }
}

// MARK: - S116B2:友だちの ウィジェット → その 人の きのうの 1枚

/// 友だちの ウィジェット(`lattag://yesterday?f=<uid>`)を 押した → Home の その 人の ストーリー(のせた 1枚)。
/// 見られる 1枚が 無い(予告 だけ ・ まだ のせて いない ・ Home に いない 人 ・ 読みこみが 間に あわない)時は 何も しない = 今 まで どおり Home の きのう
enum WidgetFriendRouteS116 {
    /// 起動 直後は 投稿が まだ 来て いない。この 秒数 だけ 読みこみを 待ち、過ぎたら あとから 来ても ひらかない
    static let wait: TimeInterval = 6

    enum Step: Equatable { case open(Int), wait, giveUp }

    /// ストーリーの 並びの 中の その 人の 位置(のせた 写真が ある 人 だけ)
    static func storyIndex(friend: String?, people: [YesterdayV64Input.Post]) -> Int? {
        guard let friend, !friend.isEmpty else { return nil }
        return people.firstIndex { $0.friendID == friend && $0.published && !$0.photos.isEmpty && !$0.teaserOnly }
    }

    static func step(friend: String, people: [YesterdayV64Input.Post], now: Date, until: Date) -> Step {
        guard now < until else { return .giveUp }
        if let i = storyIndex(friend: friend, people: people) { return .open(i) }
        return .wait
    }
}

/// Host(HomeV64Host.openWidgetRoute)から 来た 友だちを、ストーリーの 並びが そろったら 1回 だけ ひらく
private struct WidgetFriendHookS116: ViewModifier {
    let people: [YesterdayV64Input.Post]
    let open: (Int) -> Void
    @State private var pending: String?
    @State private var until = Date.distantPast

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .openWidgetFriendS116)) { n in
                guard let id = n.object as? String, !id.isEmpty else { return }
                pending = id; until = Date().addingTimeInterval(WidgetFriendRouteS116.wait)
                tryOpen()
            }
            .onChange(of: people.map { "\($0.id)|\($0.published)|\($0.photos.count)|\($0.teaserOnly)" }) { _, _ in tryOpen() }   // 同じ 人の 写真が あとから 来た 時も
    }

    private func tryOpen() {
        guard let id = pending else { return }
        switch WidgetFriendRouteS116.step(friend: id, people: people, now: Date(), until: until) {
        case .open(let i): pending = nil; open(i)
        case .wait: break
        case .giveUp: pending = nil
        }
    }
}

extension Notification.Name {
    /// S116B2:友だちの ウィジェットを 押した(object = 友だちの uid)
    static let openWidgetFriendS116 = Notification.Name("lattag.openWidgetFriendS116")
}
