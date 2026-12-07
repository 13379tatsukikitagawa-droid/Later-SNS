import SwiftData
import SwiftUI

// v134 Phase 5:ストーリー(Friendの 丸から 全画面)。見本 screens/25 ・ 26。
// 全画面の 写真 ・ 上に バー(1枚 4.8秒)・ 名前と「16:42に撮った ・ 16時間20分待った」・ ×。左タップで 前 ・ 右タップで 次。最後まで 行ったら 次の 人。
// まだ ひらいていない 人:写真は 見せず(色の 板を 強く ぼかして)、タグだけ。「◯◯は、まだひらいていません」。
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
    // 段階50(審査 1.2):右上の「…」= 通報(この 写真 / まだの 人は その 人)・ ブロック。出て いる 間は 止める
    @State private var menuOpen = false
    @State private var reporting: ReportSubjectS50?
    @State private var blockConfirm = false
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
    private var shown: YesterdayV64Input.Photo? { pending ? nil : current.photos[min(photo, current.photos.count - 1)] }
    private var count: Int { pending ? 1 : current.photos.count }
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
                            bottomOverPhoto
                        }.allowsHitTesting(true)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .padding(.top, max(g.safeAreaInsets.top, 8))
                    replyRow.padding(.horizontal, 14).padding(.bottom, max(g.safeAreaInsets.bottom, 10))
                }
                .ignoresSafeArea(edges: .top)
            }
            .offset(y: max(0, dragY))
            .gesture(DragGesture(minimumDistance: 16).onChanged { if $0.translation.height > 0 { dragY = $0.translation.height; playback.dragging = true } }
                .onEnded { v in if v.translation.height > 140 { close() } else { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dragY = 0 }; playback.dragging = false } })
        }
        .preferredColorScheme(.dark)
        .onAppear { person = min(startIndex, max(0, people.count - 1)); start() }
        .onDisappear { task?.cancel() }
        .confirmationDialog(current.name, isPresented: $menuOpen, titleVisibility: .hidden) {
            Button(pending ? LTCopy.s50MenuReportUser(name: current.name) : LTCopy.s50MenuReportPhoto) { let subject = ReportSubjectS50(post: current, index: photo); DispatchQueue.main.async { reporting = subject } }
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
            if pending {
                // 段階56:色の 板(グラデは もともと なめらか ・ 毎回 .blur を かけない)
                LinearGradient(colors: [Color(hex6: 0x6E6660), Color(hex6: 0x2A2624)], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 12) {
                    Image(systemName: "lock.fill").font(LTFont.fixed(26, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    Text("\(current.name)は、まだひらいていません").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                }
            } else if let p = shown {
                FeedPhotoReaderV25(photo: p) { shownImage in       // 段階25:友だちの 写真は 出て いる 間 だけ にぎる
                    if let img = shownImage {
                        Group {
                            if p.opened { Image(uiImage: img).resizable().scaledToFill() }
                            // 段階56:まだの 写真は 受けとった 時に 作った 絵(lockedPlate)。無ければ カードと 同じ 作り方で 1回 だけ(キャッシュ)
                            else { Image(uiImage: p.lockedPlate ?? PostV134.lockedImage(id: p.id, img)).resizable().scaledToFill() }
                        }
                        .onAppear { load.appeared(key) }
                        if !p.opened { Image(systemName: "lock.fill").font(LTFont.fixed(22, weight: .semibold)).foregroundStyle(.white.opacity(0.85)) }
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
                        // 段階56:絵も キーも ない まだの 写真(鍵の 板が 作れない)= 鍵 だけ。待たずに 進む
                        Image(systemName: "lock.fill").font(LTFont.fixed(22, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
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
                    Text(current.name).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).onTapGesture { openProfile() }
                    // 段階56:「待った」は 写真が 出てから(黒い 板の 上に 出さない)。区切りは「・」
                    if let p = shown, let c = p.captured, p.opened, !waitingPhoto {
                        Text(LTCopy.s54ShotAt(time: HomeV134Rules.clock(c)) + LTCopy.s54Sep + HomeV134Rules.waitedLabel(captured: c))
                            .font(LTFont.ui(13)).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1).minimumScaleFactor(0.85)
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

    private var bottomOverPhoto: some View {
        HStack(spacing: 8) {
            if let t = shown?.tag { TagChip(text: t) }
            Spacer()
            if let p = shown, p.opened, !waitingPhoto, let c = p.captured { DateStamp(text: HomeV134Rules.stamp(c)).padding(.trailing, p.video == nil ? 0 : 44) }   // 段階40:スピーカーの 左
        }
        .padding(.horizontal, 14).padding(.bottom, 14)
    }

    /// 左 40% = 前 ・ 右 60% = 次(おさえている 間は 止まる)。F-B-02:読み上げでは 上下スワイプで めくる
    private var tapZones: some View {
        StoryTapZonesV134(playback: $playback, label: current.name, value: spokenValue, onBack: { back() }, onNext: { next() })
    }

    /// 読み上げの 値「2枚目。16時間20分待った」(名前は ラベル。別の 人へ めくった 直後 だけ 頭に 名前 ・ まだの 人は 画面と 同じ 文)
    private var spokenValue: String {
        let name = nameInValue ? current.name : nil
        if pending { return StoryPlaybackV134.pendingValue(name: name) }
        return StoryPlaybackV134.spokenValue(name: name, index: photo, captured: shown?.captured, opened: shown?.opened ?? false)
    }

    private var replyRow: some View {
        Group {
            if !current.friendID.isEmpty, DirectMessages.isEnabled {        // 段階51:返信は DM。DM が 閉じて いる 間は 出さない(同じ 高さを あける)
                Button { LTHaptics.play(.tap); task?.cancel(); let p = current; onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onReply(p.friendID, p.name) } } label: {
                    HStack { Text("\(current.name)に返信").font(LTFont.ui(16)).foregroundStyle(LTColor.ink2); Spacer() }
                        .padding(.horizontal, 20).frame(height: 52).overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1.2))
                }.buttonStyle(.lt(.button, haptic: nil)).accessibilityLabel("\(current.name)に返信")
            } else { Color.clear.frame(height: 52) }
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
        else if person + 1 < people.count { Haptics.play(.sel); withAnimation(.easeOut(duration: 0.2)) { person += 1; photo = 0; playback.turned() }; nameInValue = true }
        else { close() }
    }

    private func back() {
        if playback.progress > 0.15 || (photo == 0 && person == 0) { withAnimation(.easeOut(duration: 0.15)) { playback.turned() }; if photo > 0 { go(photo: photo - 1) }; return }
        if photo > 0 { go(photo: photo - 1) }
        else if person > 0 { withAnimation(.easeOut(duration: 0.2)) { person -= 1; photo = 0; playback.turned() }; nameInValue = true }
    }

    private func go(photo p: Int) { Haptics.play(.sel); withAnimation(.easeOut(duration: 0.2)) { photo = p; playback.turned() }; nameInValue = false }

    private func close() { task?.cancel(); onClose() }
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
