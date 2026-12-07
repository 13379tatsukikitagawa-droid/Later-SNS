import SwiftUI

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
    @State private var scrollY: CGFloat = 0
    @State private var tripPos = ScrollPosition()
    @State private var feedPos = ScrollPosition()
    @State private var showFilm = false
    @State private var showFriends = false
    @State private var friendsSeg = 0
    @State private var showMorning = false
    @State private var story: Int?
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
    /// 1回 出せなかった。覆いが かわる ・ 前面に もどる まで 出しなおさない(くりかえし 出さない)
    @State private var morningBlocked = false
    /// 前の 判定で 見た 夜か(夜 → 朝 の 9:00 の 振動を 1回 だけ 鳴らす)
    @State private var morningCheckedNight: Bool?
    @ObservedObject private var net = OfflineStateV170.shared      // F-G-04:電波なしの 帯
    @ObservedObject private var feedStore = FriendFeedStore.shared  // F-G-04:読みこみの 失敗 ・ 最後に 読めた 時刻

    private var compact: Bool { scrollY > 80 }
    /// 読めなかった(電波なしは 上の 帯で 知らせるので ここでは 出さない)
    private var feedFailed: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugFeedFailed") { return true }      // 見本どり 用(-debugFeedFailed YES)
        #endif
        return LoadStateRulesV170.showsFeedFailure(isAPI: SocialBackend.isAPI, failed: feedStore.failed, offline: net.offline)
    }
    /// v144 F2:Home の 上に シートや 全画面が 出て いる 間は #の 奥への 動きを 止める
    private var sheetOpen: Bool { showFilm || showFriends || showMorning || story != nil || reporting != nil || blocking != nil }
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
        // F-G-04:電波が ない 間は いちばん 上に「オフライン・〇:〇〇時点」。上の バーと 中身は その 下に ずれる(重ねない)
        .safeAreaInset(edge: .top, spacing: 0) { if net.offline { OfflineBandV170(asOf: feedStore.lastUpdated).transition(.opacity) } }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: net.offline)
        .preferredColorScheme(.dark)
        .onAppear {
            tab = startTab
            veilNight = night
            #if DEBUG
            switch UserDefaults.standard.string(forKey: "debugSheet") { case "film": showFilm = true; case "friends": showFriends = true; case "inbox": actions.openRequests(); case "invitecard": actions.openInviteCard(); case "story": if !input.posts.isEmpty { story = 0 }; case "storyp": if !input.posts.isEmpty { story = input.posts.firstIndex { !$0.published || $0.photos.isEmpty } ?? 0 }; default: break }
            #endif
            if let y = input.debugScrollY { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if tab == 0 { feedPos.scrollTo(y: y) } else { tripPos.scrollTo(y: y) } } }
        }
        // F-B-15:GOOD MORNING の 判定は Home が 出た 時と、前面に もどった 時(scenePhase)。日が かわった 時 ・ きのうの 写真が 来た 時も
        // 開いた まま 9:00 を むかえた 時(夜 → 朝)・ シートが 閉じた 時も もう一度 見る
        .task(id: "\(activeCount)|\(HomeV134Rules.dayKey(input.now))|\(night)|\(yesterdayWaiting > 0)|\(sheetOpen)|\(covered)|\(morningBlocked)") { await checkGoodMorning() }
        .onChange(of: scenePhase) { _, p in if p == .active { morningBlocked = false; activeCount &+= 1 } }
        .onChange(of: covered) { _, _ in morningBlocked = false }
        .onChange(of: tab) { _, _ in scrollY = 0 }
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
        .onReceive(NotificationCenter.default.publisher(for: .openFriendsSheetV147)) { _ in friendsSeg = 1; showFriends = true }      // 自分の Profile の [Friends]
        .onReceive(NotificationCenter.default.publisher(for: .openStoryV147)) { n in                                             // プロフィールの 輪
            if let id = n.object as? String, let i = input.posts.firstIndex(where: { $0.friendID == id }) { story = i }
        }
        .fullScreenCover(isPresented: Binding(get: { story != nil && !input.posts.isEmpty }, set: { if !$0 { story = nil } })) {
            StoryV134View(people: input.posts, startIndex: story ?? 0, onClose: { story = nil }, onReply: { id, name in actions.openChat(id, name) }, onProfile: { id in if id.isEmpty { actions.openProfile() } else { openProfile(id) } })
        }
        .fullScreenCover(isPresented: $showMorning) {
            // 友だちの 段は 質問14 の 答えまで 出さない(DEBUG の 代用も しない:DEBUG と Release で 中身を 同じに)
            GoodMorningV134(times: yesterdayTimes, videoMs: input.myYesterdayVideoMs, waiting: yesterdayWaiting, now: input.now, onShown: { morningAppeared = true; GoodMorningStore.markShown(now: input.now) }, onShoot: { showMorning = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { actions.shoot() } }, onLater: { showMorning = false })
        }
        .sheet(isPresented: $showFilm) {
            TodaysFilmSheetV134(status: status, onShoot: { shoot() })
                .sheetFitsContent(allowsLarge: false, background: LTColor.sheet).presentationCornerRadius(LTRadius.sheet)   // F-Z-19
        }
        .sheet(item: $reporting) { p in ReportSheet(post: p) }          // 段階50:写真(shot)ごと(どの 写真かは シートで えらぶ ・ まだの 人は 人を)
        .confirmationDialog("\(blocking?.name ?? "")をブロックしますか?", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), titleVisibility: .visible) {
            Button("ブロック", role: .destructive) { if let p = blocking { block(p) }; blocking = nil }
            Button("やめる", role: .cancel) { blocking = nil }
        } message: { Text("おたがいに、投稿が見えなくなります。設定からもとにもどせます。") }
        .sheet(isPresented: $showFriends) {
            FriendsSheetV134(input: input, actions: actions, startSeg: friendsSeg) { showFriends = false; friendsSeg = 0 }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
    }

    /// 段階7(F-B-06):夜は ぼかした 絵 + 消灯。朝に なると 下に ふつうの 絵を 入れ、上の ぼかしを 不透明度 だけで 消す
    /// F-B-09:ぼかした 中身は 読まない。消灯の 層は 友だち 0人の Friends では［友だちをよぶ］も 押せる
    @ViewBuilder private func nightVeiled<C: View>(invite: Bool = false, bottom: CGFloat = 12, @ViewBuilder _ content: () -> C) -> some View {
        ZStack {
            if !showNight { content().transition(.identity) }
            if showNight { content().blur(radius: 26).brightness(-0.5).allowsHitTesting(false).accessibilityHidden(true).transition(.opacity) }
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

    /// F-B-16:今日の フィルムの バー。1枚 以上 撮った 日は 現像中、0枚の 日は シート。
    /// 現像中へ 行く 時、バーに 出て いた 送れなかった 写真の 1行は「見た」(バーの 字と 読み上げで 伝えた)
    private func openFilm() {
        LTHaptics.play(.tap)
        switch HomeV134Rules.filmBarRoute(shotCount: input.shotsUsed) {
        case .develop: _ = LattagUploadStatus.shared.markDropsSeen(); actions.openDevelop()
        case .sheet: showFilm = true
        }
    }

    /// v172 C2:Friend 0人の Home = 封筒 + 封蝋(ユーザーの 決定 2026-12-07 で v169 / v159 を 置きかえ)。
    /// 撮った 枚数 ・ きのうの 封 ・ お知らせで 封筒と TO の 欄が かわる(人数 ・ 名前は 出さない)
    private var zeroState: ZeroFriendsStateV172.State {
        ZeroFriendsStateV172.resolve(shots: input.shotsUsed, yesterdayWaiting: yesterdayWaiting, inboxCount: input.inboxCount)
    }

    private func zeroFriendsContent(safeTop: CGFloat) -> some View {
        ZeroFriendsHomeV172(state: zeroState, myName: input.avatarName, todayPhoto: input.todayPhoto, now: input.now, safeTop: safeTop,
                            onShoot: { shoot() }, onInvite: { actions.openInviteCard() }, onInbox: { actions.openRequests() })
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
                        feed(width: g.size.width, safeTop: g.safeAreaInsets.top, safeBottom: g.safeAreaInsets.bottom, screenHeight: g.size.height)
                            .opacity(tab == 0 ? 1 : 0).allowsHitTesting(tab == 0)
                        TripHubView(items: input.trips, now: input.now, onOpen: { actions.openTrip($0) }, onNew: { actions.newTrip() }, onJoinKey: { actions.joinKey() }, onQR: { actions.openTripQR($0) },
                                    position: $tripPos, topInset: g.safeAreaInsets.top + 62, title: "Trip", onScroll: { v in if tab == 1 { scrollY = v } })
                            .ignoresSafeArea(edges: .top)
                            .modifier(BarEdgeFadeV136(inset: HomeV134Rules.bottomBarInset(safeBottom: g.safeAreaInsets.bottom)))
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
        GeometryReader { g in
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
                                        position: $tripPos, topInset: g.safeAreaInsets.top + 62, title: "Trip", onScroll: { v in if tab == 1 { scrollY = v } })
                                .ignoresSafeArea(edges: .top)
                        }
                    } label: { Label("Trip", systemImage: tab == 1 ? "ticket.fill" : "ticket") }
                    .badge(input.tripBadge)
                    // v144 F1-3:# の 画像が タブバーで 空に なる(SVG アセットは 出ない)ので SF シンボルに する。色は ライム(tint)
                    Tab(status.lensLocked ? "9:00から" : "撮る", systemImage: "number", value: 2, role: .search) {
                        Color.clear
                    }
                }
                .tint(LTColor.lime)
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
                // v172 C2:夜も 招待は 閉じた 封筒 1つ(ぼかしの 外で 押せる ・ 押すと よぶ シート)
                VStack(spacing: 12) {
                    Text(LTCopy.nightInviteLine).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    ZeroEnvelopeV172(state: .init(left: .sealed, inbox: false), myName: input.avatarName, todayPhoto: nil, now: input.now, k: 0.7,
                                     onShoot: {}, onInvite: { actions.openInviteCard() }, onInbox: {})
                }
                .padding(.bottom, bottom + 8)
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
        ZStack {
            LinearGradient(colors: [.black.opacity(0.92), .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: safeTop + 84).frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea().allowsHitTesting(false)
            HStack {
                Button { LTHaptics.play(.tap); actions.openRequests() } label: {
                    Image(systemName: "bell").font(LTFont.fixed(17, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(Color.white.opacity(0.08), in: Circle())
                        .overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 0.8))
                        .overlay(alignment: .topTrailing) {
                            if input.inboxCount > 0 { countBadge(input.inboxCount).offset(x: 6, y: -6) }
                        }
                        .frame(width: 48, height: 48).contentShape(Circle())
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel(input.inboxCount > 0 ? "通知。\(input.inboxCount)件" : "通知").accessibilityIdentifier("topBar.bell")
                Spacer()
                Button { LTHaptics.play(.tap); actions.openProfile() } label: {
                    avatar.frame(width: 40, height: 40).clipShape(Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1.5))
                        .frame(width: 48, height: 48).contentShape(Circle())
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("プロフィール").accessibilityIdentifier("topBar.profile")
            }
            .padding(.horizontal, 12)
            .overlay {
                Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 25).foregroundStyle(.white).allowsHitTesting(false)
                    .accessibilityLabel(Brand.name).accessibilityAddTraits(.isHeader).accessibilityIdentifier("topBar.title")   // 段階48:題が 見えるかを UI テストが 見る
            }
            .frame(maxHeight: .infinity, alignment: .top).padding(.top, 4)
        }
    }

    @ViewBuilder private var avatar: some View {
        if let a = input.avatar { Image(uiImage: a).resizable().scaledToFill() }
        else { Circle().fill(HomeV134Parts.color(input.avatarName)).overlay(Text(String(input.avatarName.prefix(1))).font(LTFont.fixed(16, weight: .heavy)).foregroundStyle(LTColor.limeInk)) }
    }

    private func countBadge(_ n: Int) -> some View {
        // 小さな 丸の 数(大きく しない)
        Text(n > 9 ? "9+" : "\(n)").font(LTFont.fixed(11, weight: .heavy)).foregroundStyle(.white)
            .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19).background(LTColor.badge, in: Capsule())
            .overlay(Capsule().strokeBorder(.black, lineWidth: 2))
    }

    // MARK: Friends

    private func feed(width: CGFloat, safeTop: CGFloat, safeBottom: CGFloat, screenHeight: CGFloat, modern: Bool = false) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {                    // v144 F2:見えて いる 投稿だけ 作る
                if noFriends {
                    // v172:Friend 0人は「ふたりの枠」。「あなたのきのう」カードも 出さない
                    zeroFriendsContent(safeTop: safeTop)
                    Color.clear.frame(height: modern ? 120 : BarEdgeFadeV136.trailingSpace)
                } else {
                // F-G-04:電波は あるのに 読めなかった(5xx ・ 401 ・ 時間切れ)時は、前の 分の 上に「読みこめませんでした」［もう一度］
                if feedFailed {
                    LoadFailedBarV170 { Task { await FriendFeedStore.shared.refresh("もう一度") } }
                        .padding(.horizontal, 14).padding(.top, safeTop + 62)
                }
                YesterdayCardV134(input: input, onShoot: { shoot() }, onOpen: { LTHaptics.play(.tap); actions.openMyYesterday() })
                    .padding(.horizontal, 14).padding(.top, feedFailed ? 12 : safeTop + 66)
                circles.padding(.top, 20)
                if !published.isEmpty {
                    feedHeader.padding(.horizontal, 20).padding(.top, 26)
                    ForEach(published) { p in
                        PostV134(post: p, onReply: { actions.openChat(p.friendID, p.name) },
                                 onMute: { mute(p) }, onReport: { reporting = p }, onBlock: { blocking = p }).padding(.top, 14)
                    }
                }
                if !pending.isEmpty { pendingSection.padding(.top, 34) }
                // 段階47:友だちの 下に フォロー中の 公開垢の 写真(返信 ・ #で返す なし ・ 長押し / … で 報告 ・ ブロック ・ フォローをやめる)
                if !followedVisible.isEmpty {
                    FollowedSectionHeadS47().padding(.horizontal, 20).padding(.top, 34)
                    ForEach(followedVisible) { p in
                        PostV134(post: p, onReply: {}, onReport: { reporting = p }, onBlock: { blocking = p }, onUnfollow: { unfollow(p) }).padding(.top, 14)
                    }
                }
                if !muted.isEmpty { mutedRow.padding(.top, 24) }
                endMark.padding(.top, 40)
                Color.clear.frame(height: modern ? 30 : BarEdgeFadeV136.trailingSpace)
                }
            }
        }
        .scrollPosition($feedPos)
        .modifier(BottomHardEdgeV147())
        .modifier(BarEdgeFadeV136(inset: modern ? 0 : HomeV134Rules.bottomBarInset(safeBottom: safeBottom), enabled: !modern))
        .scrollDisabled(night)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, v in if tab == 0 { scrollY = v } }
        .ignoresSafeArea(edges: .top)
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

    private var circles: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(visiblePosts) { p in
                    Button {
                        LTHaptics.play(.select)
                        if let i = input.posts.firstIndex(where: { $0.id == p.id }) { story = i }
                    } label: { circle(p) }.buttonStyle(HVPress(scale: 0.94))
                }
                Button { LTHaptics.play(.tap); showFriends = true } label: {
                    VStack(spacing: 7) {
                        Image(systemName: "plus").font(LTFont.fixed(20, weight: .bold)).foregroundStyle(LTColor.ink2)
                            .frame(width: 64, height: 64).background(Color.white.opacity(0.06), in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3])))
                        Text("さがす").font(LTFont.ui(12)).foregroundStyle(LTColor.ink2)
                    }
                }.buttonStyle(HVPress(scale: 0.94)).accessibilityLabel("\(LTCopy.wordFriend)をさがす")   // 7.2:友だちに「追加」は 使わない
            }.padding(.horizontal, 18)
        }
    }

    private func circle(_ p: YesterdayV64Input.Post) -> some View {
        let on = p.published && !p.photos.isEmpty
        return VStack(spacing: 7) {
            ZStack {
                Group {
                    if let a = p.avatar { Image(uiImage: a).resizable().scaledToFill() }
                    else { Circle().fill(HomeV134Parts.color(p.name)).overlay(Text(String(p.name.prefix(1))).font(LTFont.fixed(24, weight: .heavy)).foregroundStyle(.white)) }
                }
                .frame(width: 56, height: 56).clipShape(Circle()).opacity(on ? 1 : 0.5)
                Circle().strokeBorder(LTColor.lime, lineWidth: on ? 2.2 : 0).frame(width: 64, height: 64)
                if !on { Circle().strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3])).frame(width: 64, height: 64) }
            }.frame(width: 64, height: 64)
            Text(p.name).font(LTFont.ui(12)).foregroundStyle(on ? LTColor.ink : LTColor.ink2).lineLimit(1).frame(width: 66)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(on ? "\(p.name)の投稿" : "\(p.name)。まだひらいていない")
    }

    private var feedHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("きのう").font(LTFont.ui(28, weight: .heavy)).foregroundStyle(.white)
            if let d = firstDate { Text(HomeV134Rules.dayLabel(d)).font(LTFont.display(20)).foregroundStyle(LTColor.ink2) }
            Spacer()
            Text(HomeV134Rules.feedCaption(postedNames: published.map(\.name))).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func mute(_ p: YesterdayV64Input.Post) {
        LTHaptics.play(.tap)
        MutedFriendsStore.mute(p.friendID); muted = MutedFriendsStore.ids
        actions.toast("\(p.name)をミュートしました")
    }

    /// ミュート中の 人が いる 時だけ、一番 下に「もどす」を 出す
    private var mutedRow: some View {
        HStack {
            Text("ミュート中の人").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
            Spacer()
            Button { LTHaptics.play(.tap); MutedFriendsStore.unmuteAll(); muted = [] } label: {
                Text("もどす").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(height: 44)
                    .background(Color.white.opacity(0.1), in: Capsule())
            }.buttonStyle(PressShrinkStyle())
        }.padding(.horizontal, 20)
    }

    private func block(_ p: YesterdayV64Input.Post) {
        guard !p.friendID.isEmpty else { return }
        Task {
            // 段階47:lattag-server の 人(友だち ・ フォロー中)は サーバーで ブロック(フォローも 両方向 消える)
            if LattagFriends.on {
                guard await LattagFriends.block(uid: p.friendID) else { LTHaptics.play(.warning); actions.toast(FriendActionV165.failedText); return }
                await FriendFeedStore.shared.refresh("ブロック")
                LTHaptics.play(.success); actions.toast("\(p.name)をブロックしました"); return
            }
            _ = try? await ModerationService.blockUser(cloudKitUserRecordName: p.friendID, displayName: p.name, modelContext: modelContext)
            LTHaptics.play(.success)
            actions.toast("\(p.name)をブロックしました")
        }
    }

    private var firstDate: Date? { published.first?.photos.first?.captured ?? input.mine.first?.captured }

    private var pendingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text("まだひらいていない").font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white); Spacer() }.padding(.horizontal, 20)
            ForEach(pending) { p in
                PendingPostV143(post: p, onMute: { mute(p) }, onReport: { reporting = p }, onBlock: { blocking = p }).padding(.top, 10)
            }
        }
    }

    private var endMark: some View {
        VStack(spacing: 8) {
            LTAppMark(size: 34)
            Text(HomeV134Rules.endTitle).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white).padding(.top, 10)
            Text(HomeV134Rules.endSub).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
        }.frame(maxWidth: .infinity)
    }

    // MARK: 下

    private func shoot() {
        if status.lensLocked { NotYetV171.touch(); actions.toast(status.night ? "9:00から撮れます" : "今日は、ここまで"); return }
        LTHaptics.play(.tap); actions.shoot()
    }

    private func bottomBar(safeBottom: CGFloat) -> some View {
        let anim: Animation? = reduceMotion ? nil : LTMotion.spring
        return VStack(spacing: 10) {
            Spacer(minLength: 0)
            if !compact { accessory(compact: false) }
            HStack(spacing: 10) {
                if compact {
                    Button { LTHaptics.play(.select); withAnimation(anim) { tab = tab == 0 ? 1 : 0 } } label: {
                        Image(systemName: tab == 0 ? "person.2" : "ticket").font(LTFont.fixed(21, weight: .semibold)).foregroundStyle(.white).frame(width: 56, height: 56)
                    }.lgGlass(radius: 28, interactive: true).accessibilityLabel(tab == 0 ? "Friends" : "Trip")
                    accessory(compact: true)
                } else {
                    tabs
                    Spacer(minLength: 0)
                }
                // v144 F1-3:iOS 26 より 前は 自前の ガラスの 丸ボタン(62pt・# ライム 27pt)。読み上げ名は「撮る」
                Button { shoot() } label: {
                    ZStack {
                        Image("HashGlyph").renderingMode(.template).resizable().scaledToFit().frame(width: 27).foregroundStyle(status.lensLocked ? LTColor.ink3 : LTColor.lime)
                        if status.lensLocked { Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(.white).offset(x: 16, y: 16) }
                    }.frame(width: 62, height: 62)
                }
                .lgGlass(radius: 31, interactive: true)
                .buttonStyle(HVPress(scale: 0.94)).accessibilityLabel(status.lensLocked ? "9:00から撮れます" : "撮る")
            }
        }
        .padding(.horizontal, 16).padding(.bottom, max(safeBottom, 10) + 2)
        .background(alignment: .bottom) { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.97), location: 0.66), .init(color: .black.opacity(0), location: 1)], startPoint: .bottom, endPoint: .top).frame(height: 236).ignoresSafeArea().allowsHitTesting(false) }
        .animation(anim, value: compact)
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            tabButton("Friends", icon: "person.2", index: 0, badge: 0)
            tabButton("Trip", icon: "ticket", index: 1, badge: input.tripBadge)
        }
        .padding(4).lgGlass(radius: 32)
    }

    private func tabButton(_ title: String, icon: String, index: Int, badge: Int) -> some View {
        Button { if tab != index { LTHaptics.play(.select); tab = index } else { withAnimation(.easeOut(duration: 0.3)) { if index == 0 { feedPos.scrollTo(edge: .top) } else { tripPos.scrollTo(edge: .top) } } } } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(LTFont.fixed(20, weight: .semibold))
                Text(title).font(LTFont.ui(11.5, weight: .heavy))
            }
            .foregroundStyle(tab == index ? .white : Color.white.opacity(0.62)).frame(width: 92, height: 56)
            .background(tab == index ? Color.white.opacity(0.1) : .clear, in: Capsule())
            .overlay(alignment: .topTrailing) { if badge > 0 { countBadge(badge).offset(x: -16, y: 2) } }
        }.buttonStyle(HVPress(scale: 0.96)).accessibilityLabel(title).accessibilityAddTraits(tab == index ? [.isSelected] : [])
    }

    private func accessory(compact: Bool) -> some View {
        let s = status
        let up = LattagUploadStatus.shared                                                  // F-G-01(FilmAccessoryV143 と 同じ)
        let rv = LattagRevealStatus.shared                                                  // F-C-04 ・ F-G-08:撮った あと ひらけなかった 1枚は トーストに せず バーに のこす
        let pending = ShotUploadRules.pendingTitle(up.waiting) ?? rv.title
        return Button { openFilm() } label: {
            HStack(spacing: compact ? 8 : 12) {
                filmFrames(small: compact)
                if compact {
                    Text(HomeV134Rules.filmBarTitle(fallback: pending ?? up.dropTitle ?? s.shortLabel, filmDone: FilmLanding.shared.filmDoneShowing, shots: input.shotsUsed)).font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    FilmCountdownV170(target: s.target, font: LTFont.display(24), style: .white, unitFont: LTFont.ui(11, weight: .heavy))
                } else {
                    VStack(spacing: 2) {
                        Text(HomeV134Rules.filmBarTitle(fallback: pending ?? s.title, filmDone: FilmLanding.shared.filmDoneShowing, shots: input.shotsUsed)).font(LTFont.ui(15.5, weight: .heavy)).foregroundStyle(.white)
                        if pending == nil, let line = up.dropLine { FilmDropLineV134(line: line, short: up.dropTitle ?? line) }
                        else { FilmSubLineV134(line: HomeV134Rules.filmSubLine(s, pending: up.waiting > 0, cause: up.cause, revealSub: rv.title == nil ? nil : rv.sub)) }
                    }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                    FilmCountdownV170(target: s.target, font: LTFont.display(28), style: .white, minimumScale: 1, unitFont: LTFont.ui(12.5, weight: .heavy))
                }
            }
            .padding(.horizontal, compact ? 12 : 14).frame(minHeight: compact ? 56 : 64).frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain).lgGlass(radius: compact ? 28 : 32, interactive: true)
        .accessibilityLabel(HomeV134Rules.filmAccessibilityLabel(s, waiting: up.waiting, cause: up.cause, dropLine: up.dropLine, revealLine: rv.line))
        .modifier(FilmBarA11yV170(status: s, shots: input.shotsUsed, now: input.now, route: HomeV134Rules.filmBarRoute(shotCount: input.shotsUsed)))
    }

    private func filmFrames(small: Bool) -> some View {
        HStack(spacing: small ? 4 : 5) {
            ForEach(0..<3, id: \.self) { i in
                let used = i < min(3, input.shotsUsed)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(used ? AnyShapeStyle(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                    .frame(width: small ? 15 : 20, height: small ? 21 : 28)
                    // 撮ったチェキが とんで 入る 先(`ShotFlightOverlay`)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { FilmLanding.shared.slotFrames[i] = $0 }
            }
        }.accessibilityHidden(true)
    }
}

enum HomeV134Parts {
    private static let palette = ["F27AA8", "6E9BFF", "9B7CFF", "C8A56A", "7FC8A9", "FFB26B", "5AC8FF"]
    static func color(_ name: String) -> Color {
        let n = name.unicodeScalars.reduce(0) { ($0 &+ Int($1.value)) & 0xFFFF }
        return Color(hex: palette[n % palette.count])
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
        TimelineView(.everyMinute) { ctx in
            content
                .accessibilityValue(HomeV134Rules.filmAccessibilityValue(status, shots: shots, now: now.addingTimeInterval(max(0, ctx.date.timeIntervalSince(anchor)))))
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
        let pending = ShotUploadRules.pendingTitle(up.waiting) ?? rv.title
        Button(action: onTap) {
            HStack(spacing: compact ? 8 : 12) {
                frames
                if compact {
                    Text(HomeV134Rules.filmBarTitle(fallback: pending ?? up.dropTitle ?? status.shortLabel, filmDone: FilmLanding.shared.filmDoneShowing, shots: input.shotsUsed)).font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    FilmCountdownV170(target: status.target, font: LTFont.display(22), style: .white, unitFont: LTFont.ui(11, weight: .heavy))
                } else {
                    VStack(spacing: 2) {
                        Text(HomeV134Rules.filmBarTitle(fallback: pending ?? status.title, filmDone: FilmLanding.shared.filmDoneShowing, shots: input.shotsUsed)).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
                        if pending == nil, let line = up.dropLine { FilmDropLineV134(line: line, short: up.dropTitle ?? line) }
                        else { FilmSubLineV134(line: HomeV134Rules.filmSubLine(status, pending: up.waiting > 0, cause: up.cause, revealSub: rv.title == nil ? nil : rv.sub)) }
                    }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                    FilmCountdownV170(target: status.target, font: LTFont.display(26), style: .white, minimumScale: 1, unitFont: LTFont.ui(12, weight: .heavy))
                }
            }
            .padding(.horizontal, 14).frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(HomeV134Rules.filmAccessibilityLabel(status, waiting: up.waiting, cause: up.cause, dropLine: up.dropLine, revealLine: rv.line))
        .modifier(FilmBarA11yV170(status: status, shots: input.shotsUsed, now: input.now, route: HomeV134Rules.filmBarRoute(shotCount: input.shotsUsed)))
    }

    private var frames: some View {
        HStack(spacing: compact ? 4 : 5) {
            ForEach(0..<3, id: \.self) { i in
                let used = i < min(3, input.shotsUsed)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(used ? AnyShapeStyle(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                    .frame(width: compact ? 14 : 18, height: compact ? 20 : 26)
                    // 撮った チェキが とんで 入る 先(`ShotFlightOverlay`)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { FilmLanding.shared.slotFrames[i] = $0 }
            }
        }.accessibilityHidden(true)
    }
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
        Text(text).font(LTFont.ui(12)).foregroundStyle(LTColor.ink2).lineLimit(1)     // 中身の 字は 12pt 以上(F-Z-03)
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
            Image(systemName: "exclamationmark.circle").font(LTFont.fixed(11, weight: .semibold))
            Text(text).font(LTFont.ui(11.5))
        }
        .foregroundStyle(LTColor.ink2).lineLimit(1)
    }
}
