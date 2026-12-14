import SwiftData
import SwiftUI

// v134 Phase 5:ストーリー(Friendの 丸から 全画面)。見本 screens/25 ・ 26。
// 全画面の 写真 ・ 上に バー(1枚 4.8秒)・ 名前と「16:42に撮った ・ 16時間20分待った」・ ×。左タップで 前 ・ 右タップで 次。最後まで 行ったら 次の 人。
// まだ ひらいていない 人(S118P):BeReal と 同じ ぼかし(24×32 を 1回 だけ)+ 目の 印 +「◯◯が撮ると開く」。ひとこと ・ タグ ・ 曲は 写真の 下。
// 返信は 1対1の チャットを ひらく(#で返す は しない)。
// 段階56:写真が 来るまで 進まない(まんなかに 小さな ぐるぐる → 5秒で「読みこめませんでした ・ もう一度」)。「待った」の 札は 写真が 出てから。
// 鍵つきの 写真は カードと 同じ 1回 だけ 作った 小さな ぼかしの 絵(lockedPlate)を 使う(表示の たびに .blur を かけない)。

struct StoryV134View: View {
    var people: [YesterdayV64Input.Post]
    var startIndex = 0
    var onClose: () -> Void
    var onReply: (_ friendID: String, _ name: String) -> Void
    /// v147 S5:上の アイコン・名前を 押すと その 人の プロフィール(ストーリーの タイマーは 止める)
    var onProfile: (_ friendID: String) -> Void = { _ in }

    @State private var person = 0
    @State private var photo = 0
    @State private var playback = StoryPlaybackV134()     // F-B-02:進み・おさえて いる 間だけ 止まる・読み上げ中は 自動で 進めない
    @State private var nameInValue = false                 // F-B-02:別の 人へ めくった 直後(読み上げの 値の 頭に 名前を 入れる)
    @State private var task: Task<Void, Never>?
    @State private var dragY: CGFloat = 0
    /// 段階66:左右の スワイプで 前 / 次の 人へ(Instagram と 同じ)。指に ついて いく 横の ずれ ・ 最初に 動いた 向き ・ めくる 向き
    @State private var pageX: CGFloat = 0
    @State private var dragAxis: StorySwipeRulesS66.Axis?
    /// 向きを 決めた 指の 置き場所(とちゅうで 止まった 指の 向きを 次の 指に のこさない)
    @State private var dragStart: CGPoint?
    @State private var turnForward = true
    // 段階50(審査 1.2):右上の「…」= 通報(この 写真 / まだの 人は その 人)・ ブロック。出て いる 間は 止める
    @State private var menuOpen = false
    @State private var reporting: ReportSubjectS50?
    @State private var blockConfirm = false
    @State private var stoppingTeaser = false              // 段階96:予告を やめる 送信中
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @Environment(\.ltToast) private var toast                // 閉じた あとの 1行(Home)
    @State private var storyToast = LTToastCenter()          // 開いて いる 間の 1行(失敗)
    /// 段階56:写真の 絵を 待つ 形(絵が 出た キー ・ 時間切れの キー ・ もう一度の 回数)
    @State private var load = StoryLoadStateS56()
    /// 段階50:メニュー ・ 通報 ・ ブロックの 確認が 出て いる 間は 進めない
    private var safetyOpen: Bool { menuOpen || reporting != nil || blockConfirm }

    private var current: YesterdayV64Input.Post { people[max(0, min(person, people.count - 1))] }
    private var pending: Bool { !current.published || current.photos.isEmpty }
    /// 段階95:予告の 前の 枚数(予告 だけの 丸は 0 ・ まだの 人は 鍵の 1枚)
    private var basePages: Int { current.teaserOnly ? 0 : (pending ? 1 : current.photos.count) }
    /// 段階95:いま 予告の 1枚(その 人の 最後)を 見て いる
    private var onTeaser: Bool { current.teaser != nil && photo >= basePages }
    private var shown: YesterdayV64Input.Photo? { (pending || onTeaser) ? nil : current.photos[min(photo, current.photos.count - 1)] }
    private var count: Int { basePages + (current.teaser == nil ? 0 : 1) }
    /// 段階56:いま 出す 写真の キー(人 ・ 何枚目 ・ もう一度)
    private var photoKey: String { load.key(person: person, photo: photo) }
    /// 段階56:読みこむ 物が ある 写真(絵 か キーが ある ・ 動画では ない)。何も ない 写真は 待たない(待っても 来ない)
    private var loadable: Bool { StoryLoadRulesS56.loadable(shown) }
    /// 段階56:写真の 絵を 待って いる(動画は 動画の 部品が 読みこむ ので 待たない)
    private var waitingPhoto: Bool { load.waiting(loadable: loadable, key: photoKey) }

    /// 自分の ストーリーなら 自分の Profile(friendID が 空)。ほかの 人は その 人の プロフィール
    private func openProfile() {
        LTHaptics.play(.tap); task?.cancel()
        let id = current.friendID
        onClose()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onProfile(id) }
    }

    var body: some View {
        if people.isEmpty { Color.black.ignoresSafeArea().onAppear { onClose() } } else { content }
    }

    private var content: some View {
        GeometryReader { g in
            ZStack {
                LTColor.bg.ignoresSafeArea()
                VStack(spacing: 10) {
                    // 段階66:人ごとの 1枚(id = 人)。めくると となりへ すべる(視差効果を減らす では うすく 切りかえる)
                    ZStack {
                        storyCard
                            .id(person)
                            .transition(personTransition)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(x: pageX)
                    .padding(.top, max(g.safeAreaInsets.top, 8))
                    // 段階96:下の 列が ない 時は あけない(板が 下の 安全な 所まで のびる)
                    // S118P:ひとこと ・ タグ ・ 曲は 写真の 上では なく 写真の 下(BeReal)
                    captionBlock
                    if hasBottomRow { replyRow.padding(.horizontal, 14) }
                    Color.clear.frame(height: max(g.safeAreaInsets.bottom, 10) - 10).accessibilityHidden(true)
                }
                .ignoresSafeArea(edges: .top)
            }
            .offset(y: max(0, dragY))
            .gesture(swipe(width: g.size.width))
        }
        .preferredColorScheme(.dark)
        .onAppear { person = min(startIndex, max(0, people.count - 1)); start() }
        .onDisappear { task?.cancel() }
        .confirmationDialog(current.name, isPresented: $menuOpen, titleVisibility: .hidden) {
            Button((pending || onTeaser) ? LTCopy.s50MenuReportUser(name: current.name) : LTCopy.s50MenuReportPhoto) { let subject = ReportSubjectS50(post: current, index: photo); DispatchQueue.main.async { reporting = subject } }
            Button(LTCopy.s50MenuBlock, role: .destructive) { DispatchQueue.main.async { blockConfirm = true } }
            Button("やめる", role: .cancel) {}
        }
        .confirmationDialog(LTCopy.s50BlockConfirmTitle(name: current.name), isPresented: $blockConfirm, titleVisibility: .visible) {
            Button(LTCopy.s50MenuBlock, role: .destructive) { block(current) }
            Button("やめる", role: .cancel) {}
        } message: { Text(LTCopy.s50BlockConfirmBody) }
        .sheet(item: $reporting) { ReportSheet(subject: $0) }
        .ltToastHost(.aboveBars(96), center: storyToast)
    }

    /// 1人ぶんの 写真の 板(写真 ・ めくる 面 ・ 上の バー ・ 下の 札)
    private var storyCard: some View {
        ZStack {
            LTColor.surface2.overlay { photoLayer }.clipped()
            tapZones
            // 段階40:動画は 1回 流す(おさえて いる 間は 止める)。絵は 押せない ので めくる タップは 下へ 通る。右下の スピーカーだけ 押せる
            if let p = shown, p.opened, let v = p.video {
                ShotVideoView(source: v, loops: false, paused: playback.paused || safetyOpen, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 8))
            }
            VStack(spacing: 0) {
                top
                Spacer(minLength: 0)
                if load.showsError(loadable: loadable, key: photoKey) { failedRow; Spacer(minLength: 0) }     // 段階56:めくる 面より 上(押せる)
            }.allowsHitTesting(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    /// 段階66:次の 人 = 右から 入って 左へ 出る ・ 前の 人 = その 逆。視差効果を減らす では うすく 切りかえる。
    /// 出て いく 板は すぐ 読み上げ ・ タップから はずす(めくる 間に 同じ 板が 2つ 見えない)
    private var personTransition: AnyTransition {
        let leaving = AnyTransition.modifier(active: StoryPageLeavingS66(leaving: true), identity: StoryPageLeavingS66(leaving: false))
        if reduceMotion { return .asymmetric(insertion: .opacity, removal: AnyTransition.opacity.combined(with: leaving)) }
        return turnForward ? .asymmetric(insertion: .move(edge: .trailing), removal: AnyTransition.move(edge: .leading).combined(with: leaving))
                           : .asymmetric(insertion: .move(edge: .leading), removal: AnyTransition.move(edge: .trailing).combined(with: leaving))
    }

    /// 段階66:最初に 動いた 向きで 分ける。縦(下)= 引いて とじる ・ 横 = 前 / 次の 人(指に ついて いく。行き先が ない 向きは 重く)
    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { v in
                if dragAxis == nil || dragStart != v.startLocation { dragStart = v.startLocation; dragAxis = StorySwipeRulesS66.axis(v.translation) }
                switch dragAxis {
                case .horizontal:
                    playback.dragging = true
                    let forward = v.translation.width < 0
                    if turnForward != forward { turnForward = forward }      // はなす 前に 出て いく 向きを 決めて おく
                    pageX = reduceMotion ? 0 : StorySwipeRulesS66.follow(v.translation.width, hasPrev: person > 0, hasNext: person + 1 < people.count)
                case .vertical:
                    if v.translation.height > 0 { dragY = v.translation.height; playback.dragging = true }
                case nil: break
                }
            }
            .onEnded { v in
                let axis = dragAxis
                dragAxis = nil; dragStart = nil
                if axis == .horizontal {
                    switch StorySwipeRulesS66.outcome(dx: v.translation.width, predicted: v.predictedEndTranslation.width, width: width,
                                                      hasPrev: person > 0, hasNext: person + 1 < people.count) {
                    case .next: turnPerson(by: 1)
                    case .back: turnPerson(by: -1)
                    case .close: close()
                    case .stay:
                        withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) { pageX = 0 }
                        playback.dragging = false
                    }
                    return
                }
                if v.translation.height > 140 { close() } else { withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) { dragY = 0 }; playback.dragging = false }
            }
    }

    /// 段階50:ブロックしたら ストーリーを 閉じて Home に 1行(失敗も 1行)
    private func block(_ p: YesterdayV64Input.Post) {
        Task { @MainActor in
            if await BlockActionS50.block(uid: p.friendID, name: p.name, modelContext: modelContext) {
                LTHaptics.play(.success); close(); toast(LTCopy.s50BlockDone(name: p.name), kind: .success)
            } else {
                LTHaptics.play(.warning); storyToast.show(LTCopy.s50BlockFailed, kind: .error)
            }
        }
    }

    // MARK: 写真

    @ViewBuilder private var photoLayer: some View {
        let key = photoKey
        ZStack {
            LTColor.surface2
            if onTeaser, let t = current.teaser {
                // 段階95:予告(本物の 写真は 使わない ・ ぼかし ・ ひらくのは 9:00 ・ のこり時間)
                TeaserStoryCardV175(teaser: t)          // 段階96:枠いっぱい(下に 黒い 帯を のこさない)
            } else if pending {
                // S118P:BeReal と 同じ ぼかし(サーバーの 24×32 を 1回 だけ)+ 目の 印 + 太字 + 1行。ぼかしが 無い 人は その 人の 色
                LockedPhotoS118(plate: current.locked.first.flatMap { p in p.image.map { LockedPostV86.plate(id: p.id, $0) } },
                                tint: LTAvatarRules.color(for: LTAvatarRules.key(name: current.name, id: current.friendID)),
                                content: .init(title: LTCopy.s86LockedBadge(name: current.name), message: LTCopy.s97LockedSub))
            } else if let p = shown {
                FeedPhotoReaderV25(photo: p) { shownImage in       // 段階25:友だちの 写真は 出て いる 間 だけ にぎる
                    if let img = shownImage {
                        Group {
                            if p.opened { Image(uiImage: img).resizable().scaledToFill() }
                            // 段階56:まだの 写真は 受けとった 時に 作った 絵(lockedPlate)。無ければ カードと 同じ 作り方で 1回 だけ(キャッシュ)
                            else { LockedPhotoS118(plate: p.lockedPlate ?? PostV134.lockedImage(id: p.id, img)) }      // S118P:BeReal の ぼかし + 目の 印
                        }
                        .onAppear { load.appeared(key) }
                    } else if StoryLoadRulesS56.loadable(p) {
                        // 段階56:読みこみ中(ぐるぐる)→ 5秒で「読みこめませんでした ・ もう一度」(押せる 列は めくる 面の 上:failedRow)。
                        // 時間切れの あとは 自動で 進む(止まった ままに しない)
                        LTSpinner()
                            .opacity(load.failed(key) ? 0 : 1)
                            .task(id: key) {
                                load.started(key)                       // もどって きた 1枚は また 5秒 待つ
                                try? await Task.sleep(for: .seconds(LoadingRulesV171.timeout))
                                guard !Task.isCancelled else { return }
                                load.timedOut(key)
                            }
                    } else if !p.opened {
                        // 段階56:絵も キーも ない まだの 写真(鍵の 板が 作れない)= 目の 印 だけ。待たずに 進む
                        LockedPhotoS118(plate: nil)
                    }
                }
            }
        }
        .clipped()
        .id(key)
        .transition(.opacity)
    }

    /// 段階56:5秒 たっても 写真が 来ない 時(もう一度 = 友だちの 写真を 取りなおして 読みなおす ・ 1枚の 時間も はじめから ・ めくる タップでも 次へ 行ける)
    private var failedRow: some View {
        LTErrorRow { retryPhoto() }.padding(.horizontal, 24)
            .accessibilityElement(children: .contain).accessibilityIdentifier("story.loadFailed")     // UI テスト(Home の 下の 列と 分ける)
    }

    private func retryPhoto() {
        let needsDownload = StoryLoadRulesS56.needsDownload(shown)
        load.retried()
        playback.turned()
        if needsDownload { Task { await FriendFeedStore.shared.refresh("ストーリーでもう一度") } }      // 取れたら imageReady が かわり、読む 部品が 読みなおす
    }

    private var top: some View {
        VStack(spacing: 10) {
            HStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { i in
                    GeometryReader { b in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.35))
                            Capsule().fill(Color.white).frame(width: b.size.width * (i < photo ? 1 : (i == photo ? playback.progress : 0)))
                        }
                    }.frame(height: 3)
                }
            }.padding(.horizontal, 10).padding(.top, 8)
            HStack(spacing: 10) {
                LTAvatar(name: current.name, id: current.friendID, image: current.avatar, size: 38)      // 段階56:人の 丸は 1つの 部品
                    .onTapGesture { openProfile() }
                VStack(alignment: .leading, spacing: 1) {
                    Text(current.name).ltText(.name).foregroundStyle(.white).onTapGesture { openProfile() }
                    // 段階56:「待った」は 写真が 出てから(黒い 板の 上に 出さない)。区切りは「・」
                    if onTeaser, let t = current.teaser {      // 段階95:予告は 撮った 時刻 ・ 場所
                        Text(DevelopingView.shotLine(time: LTCopy.clock(t.takenAt), place: t.place))
                            .ltText(.caption).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1).minimumScaleFactor(0.85)
                    } else if let p = shown, let c = p.captured, p.opened, !waitingPhoto {
                        Text(LTCopy.s54ShotAt(time: HomeV134Rules.clock(c)) + LTCopy.s54Sep + HomeV134Rules.waitedLabel(captured: c))
                            .ltText(.caption).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1).minimumScaleFactor(0.85)
                            .transition(.opacity)
                    }
                }
                Spacer()
                if !current.friendID.isEmpty {                       // 段階50:自分の ストーリーには 出さない
                    LTCircleButton(systemImage: "ellipsis", label: LTCopy.s50MenuA11y(name: current.name), style: .glass, haptic: .sheet) { menuOpen = true }
                        .accessibilityIdentifier("story.menu")
                }
                LTCloseButton(style: .glass) { close() }
            }.padding(.horizontal, 12)
        }
        .padding(.bottom, 24)
        .background(LinearGradient(colors: [.black.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom))
    }

    /// S118P:写真の 下の ひとこと + 灰色の タグ ・ 曲(BeReal の 順)。何も 無ければ 何も 出さない
    @ViewBuilder private var captionBlock: some View {
        let p: YesterdayV64Input.Photo? = onTeaser ? nil : (pending ? current.locked.first : shown)
        let caption = p.flatMap { FeedCaptionV97.text($0, post: current) }?.trimmingCharacters(in: .whitespacesAndNewlines)
        let tags = p.map { $0.tags.isEmpty ? ($0.tag.map { [$0] } ?? []) : $0.tags } ?? []
        if (caption?.isEmpty == false) || PostChipsV134.line(tags: tags, music: p?.music) != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let caption, !caption.isEmpty { Text(caption).ltText(.body).foregroundStyle(.white).lineLimit(2) }
                PostChipsV134(tags: tags, music: p?.music)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
        }
    }

    /// 左 40% = 前 ・ 右 60% = 次(おさえている 間は 止まる)。F-B-02:読み上げでは 上下スワイプで めくる
    private var tapZones: some View {
        StoryTapZonesV134(playback: $playback, label: current.name, value: spokenValue, onBack: { back() }, onNext: { next() })
    }

    /// 読み上げの 値「2枚目。16時間20分待った」(名前は ラベル。別の 人へ めくった 直後 だけ 頭に 名前 ・ まだの 人は 画面と 同じ 文)
    private var spokenValue: String {
        let name = nameInValue ? current.name : nil
        if onTeaser { return LTCopy.s95StoryTeaserA11y(name: name ?? current.name) }      // 段階95
        if pending { return StoryPlaybackV134.pendingValue(name: name) }
        return StoryPlaybackV134.spokenValue(name: name, index: photo, captured: shown?.captured, opened: shown?.opened ?? false)
    }

    /// 段階96:自分の 予告 =「予告をやめる」・ 友だち =「返信」(相互の 友だち だけ)・ どちらでも ない 時は 下の 列を 出さない
    private var ownTeaser: Bool { onTeaser && current.friendID.isEmpty }
    private var hasBottomRow: Bool { ownTeaser || DirectMessages.canChat(with: current.friendID, isFriend: !current.followed) }

    private var replyRow: some View {
        Group {
            if ownTeaser {
                PostQuietButtonS96(title: LTCopy.s96TeaserStop, systemImage: "xmark", look: .capsule) { stopTeaser() }
                    .disabled(stoppingTeaser).opacity(stoppingTeaser ? 0.6 : 1)
                    .accessibilityIdentifier("story.teaserStop")
            } else if DirectMessages.canChat(with: current.friendID, isFriend: !current.followed) {        // 段階81:返信は DM(相互の 友だち だけ ・ フォロー中の 公開の 写真には 出さない ・ 出さない 時は 同じ 高さを あける)
                Button { LTHaptics.play(.tap); task?.cancel(); let p = current; onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onReply(p.friendID, p.name) } } label: {
                    HStack { Text("\(current.name)に返信").ltText(.body).foregroundStyle(LTColor.ink2); Spacer() }
                        .padding(.horizontal, 20).frame(height: 52).overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1.2))
                }.buttonStyle(.lt(.button, haptic: nil)).accessibilityLabel("\(current.name)に返信")
            }
        }
    }

    /// 段階96:自分の 予告を やめる(サーバーの DELETE /v1/teasers)。できたら とじて Home に 1行 ・ だめなら ストーリーの 上に 1行
    private func stopTeaser() {
        guard !stoppingTeaser else { return }
        LTHaptics.tap(); task?.cancel(); stoppingTeaser = true
        Task { @MainActor in
            defer { stoppingTeaser = false }
            if await TeaserPostStoreV175.shared.remove() {
                LTHaptics.play(.success); close(); toast(LTCopy.s96TeaserStopped, kind: .success)
            } else {
                LTHaptics.play(.warning); storyToast.show(LTCopy.s95TeaserFailed, kind: .error); start()
            }
        }
    }

    // MARK: 進み

    private func start() {
        task?.cancel()
        playback.turned()
        task = Task { @MainActor in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let now = Date(); let dt = now.timeIntervalSince(last); last = now
                // F-B-02:おさえて いる 間・下に 引いて いる 間・VoiceOver / スイッチコントロールの 間は 進めない
                // 段階40:動画は 終わるまで(上限 10秒)。写真は 4.8秒
                let secs = ShotVideoRules.storySeconds(durationMs: shown?.opened == true ? shown?.video?.durationMs : nil, photoSeconds: StoryPlaybackV134.seconds)
                // 段階56:写真の 絵が 出るまで 進めない(電波が 弱くても 見ないまま 次へ 行かない)。5秒で 時間切れ → また 進む
                let waits = load.blocksAdvance(loadable: loadable, key: photoKey)
                if playback.tick(dt, autoAdvance: StoryPlaybackV134.autoAdvancesNow, blocked: safetyOpen || waits, seconds: secs) { next(); last = Date() }
            }
        }
    }

    /// F-B-02:めくったら 止まりを のこさない(playback.turned)
    private func next() {
        if photo + 1 < count { go(photo: photo + 1) }
        else if person + 1 < people.count { turnPerson(by: 1) }
        else { close() }
    }

    private func back() {
        if playback.progress > 0.15 || (photo == 0 && person == 0) { withAnimation(.easeOut(duration: 0.15)) { playback.turned() }; if photo > 0 { go(photo: photo - 1) }; return }
        if photo > 0 { go(photo: photo - 1) }
        else if person > 0 { turnPerson(by: -1) }
    }

    /// 段階66:前 / 次の 人へ(タップ ・ 自動 ・ スワイプ で 同じ)。出て いく 向きが 前回と ちがう 時は 1コマ あとで めくる
    /// (消える 板は 前の 描画の transition を 使う ため)
    private func turnPerson(by d: Int) {
        let target = person + d
        guard people.indices.contains(target) else { return }
        let forward = d > 0
        let apply = {
            Haptics.play(.sel)
            withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) { person = target; photo = 0; playback.turned(); pageX = 0 }
            nameInValue = true
        }
        if turnForward == forward { apply() } else { turnForward = forward; DispatchQueue.main.async { apply() } }
    }

    private func go(photo p: Int) { Haptics.play(.sel); withAnimation(.easeOut(duration: 0.2)) { photo = p; playback.turned() }; nameInValue = false }

    private func close() { task?.cancel(); onClose() }
}

/// 段階66:めくって 出て いく 人の 板(読み上げ ・ タップから はずす)
private struct StoryPageLeavingS66: ViewModifier {
    let leaving: Bool
    func body(content: Content) -> some View {
        content.accessibilityHidden(leaving).allowsHitTesting(!leaving)
    }
}

/// 段階66:ストーリーの 横スワイプの 決まり(テストで 見る)。Instagram と 同じ:左へ = 次の 人 ・ 右へ = 前の 人 ・ 最後の 人で 左へ = とじる
enum StorySwipeRulesS66 {
    enum Axis: Equatable { case horizontal, vertical }
    enum Outcome: Equatable { case next, back, close, stay }

    /// 幅の この 割合より 動かしたら めくる
    static let commitFraction: CGFloat = 0.22
    /// はじいた 勢い(はなした あと 進む 先)が 幅の この 割合を こえたら めくる
    static let flickFraction: CGFloat = 0.5
    /// 行き先が ない 向きは 指の 0.3 倍だけ ついて いく(ゴムの ように もどる)
    static let edgeResistance: CGFloat = 0.3

    /// 最初に 動いた 向き(横が 縦より 大きい = 横)。とちゅうで 変えない
    static func axis(_ t: CGSize) -> Axis { abs(t.width) > abs(t.height) ? .horizontal : .vertical }

    /// 指に ついて いく 横の ずれ
    static func follow(_ dx: CGFloat, hasPrev: Bool, hasNext: Bool) -> CGFloat {
        if dx > 0, !hasPrev { return dx * edgeResistance }
        if dx < 0, !hasNext { return dx * edgeResistance }
        return dx
    }

    /// はなした 時。遠く まで 動かした か 同じ 向きに はじいた 時 だけ めくる(最後に 反対へ もどした 時は とどまる)
    static func outcome(dx: CGFloat, predicted: CGFloat, width: CGFloat, hasPrev: Bool, hasNext: Bool) -> Outcome {
        guard width > 0, dx != 0 else { return .stay }
        let sign: CGFloat = dx < 0 ? -1 : 1
        if predicted * sign < 0 { return .stay }
        guard abs(dx) > width * commitFraction || predicted * sign > width * flickFraction else { return .stay }
        if sign < 0 { return hasNext ? .next : .close }
        return hasPrev ? .back : .stay
    }
}

/// 段階56:ストーリーの 写真を 待つ 決まり(テストで 見る)
enum StoryLoadRulesS56 {
    /// 読みこむ 物が ある:写真が ある(まだの 人では ない)・ 動画では ない ・ 絵 か キーを 持つ。
    /// 絵も キーも ない 写真(例:Home の まだの 写真で モザイクも 無い)は FeedPhotoReaderV25 が ずっと nil を 返す ので 待たない
    static func loadable(_ p: YesterdayV64Input.Photo?) -> Bool {
        guard let p, p.video == nil else { return false }
        return p.image != nil || p.imageKey != nil
    }
    /// もう一度で サーバーから 取りなおす 写真(絵を 持たず キー だけ)
    static func needsDownload(_ p: YesterdayV64Input.Photo?) -> Bool {
        guard let p, p.video == nil else { return false }
        return p.image == nil && p.imageKey != nil
    }
}

/// 段階56:ストーリーの 1枚の 絵を 待つ 形。キー =「人-何枚目-もう一度の 回数」(めくる か もう一度で かわる)。
/// 絵が 出たら 進む ・ 5秒で 時間切れ → エラーの 列を 出して また 自動で 進む ・ もう一度 = 新しい キーで また 待つ
struct StoryLoadStateS56: Equatable {
    private(set) var readyKey: String?
    private(set) var failedKey: String?
    private(set) var retry = 0

    func key(person: Int, photo: Int) -> String { "\(person)-\(photo)-\(retry)" }
    /// この キーの 絵を 待って いる
    func waiting(loadable: Bool, key: String) -> Bool { loadable && readyKey != key }
    /// この キーは 時間切れ(絵は まだ)
    func failed(_ key: String) -> Bool { failedKey == key && readyKey != key }
    /// 自動で 進めない = 待って いて まだ 時間切れ 前
    func blocksAdvance(loadable: Bool, key: String) -> Bool { waiting(loadable: loadable, key: key) && !failed(key) }
    /// 「読みこめませんでした ・ もう一度」を 出す
    func showsError(loadable: Bool, key: String) -> Bool { waiting(loadable: loadable, key: key) && failed(key) }

    /// 待ちはじめ(前に 時間切れ だった 同じ 1枚へ もどった 時も、また 5秒 待つ)
    mutating func started(_ key: String) { if failedKey == key { failedKey = nil } }
    mutating func appeared(_ key: String) { readyKey = key }
    mutating func timedOut(_ key: String) { if readyKey != key { failedKey = key } }
    mutating func retried() { retry += 1 }
}
