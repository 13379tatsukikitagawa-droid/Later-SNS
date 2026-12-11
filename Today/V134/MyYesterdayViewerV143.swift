import SwiftUI
import SwiftData

// v143 Phase 3:自分の きのうの ビューア(見本 56・57・58)。Home の「あなたのきのう」から。
// ストーリーと 同じ 画面で 名前は「あなた」。
// のせた 写真:下に「FriendのHomeに出ています」+ [のせるのをやめる] [ストーリー] [🗑]
// 自分だけの 写真:下に「自分だけ。Friendには見えません」+ [のせる] [🗑]
// 消す:確認は 1回だけ(警告の 振動)。最後の 1枚を 消したら 閉じる。
// 段階56:消す は 右上の「…」へ(ひらく 画面と 同じ)。下は のせる / のせるのをやめる + ストーリー だけ。人の 丸 ・ とじる ・ 主ボタンは 部品。
// 「待った」の 1行は 写真が ある 時だけ(自分の 写真は 端末に ある ので 待たない ・ 絵が 作れない 1枚で 止まらない)。
// 中の 仕組みは 今の `YesterdayPostStore`(のせる / のせるのを やめる / 消す)を 使う。

struct MyYesterdayViewerV143: View {
    struct Item: Identifiable, Equatable {
        let id: String                 // 撮った 時刻(グループごとの 写しを まとめる キー)
        var image: UIImage?
        var captured: Date
        var tag: String?
        var place: String?
        var posted: Bool
        /// 段階40:動画なら 出どころ(端末の ファイル か CloudKit)。image は ポスター
        var video: ShotVideoSource? = nil
    }

    let user: UserProfile?
    var now: Date
    var onClose: () -> Void
    var onToast: (String) -> Void = { _ in }
    var onStory: (Item) -> Void = { _ in }
    /// DEBUG の 見本どり 用(本番は nil ・ 自分の きのうの 写真から 作る)
    var debugItems: [Item]? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var items: [Item] = []
    @State private var index = 0
    @State private var playback = StoryPlaybackV134()     // F-B-02:ストーリーと 同じ 進み(おさえて いる 間だけ 止まる・読み上げ中は 自動で 進めない)
    @State private var task: Task<Void, Never>?
    @State private var dragY: CGFloat = 0
    @State private var confirmDelete = false
    @State private var menuOpen = false                  // 段階56:右上の「…」
    @State private var loaded = false

    private var current: Item? { items.isEmpty ? nil : items[max(0, min(index, items.count - 1))] }
    /// 段階56:写真の 絵が ない(動画は 動画の 部品が 読む)。「待った」の 1行を 出さない
    private var noPhoto: Bool { current != nil && current?.video == nil && current?.image == nil }

    var body: some View {
        GeometryReader { g in
            ZStack {
                LTColor.bg.ignoresSafeArea()
                VStack(spacing: 8) {
                    ZStack {
                        LTColor.surface2.overlay { photoLayer }.clipped()
                        tapZones
                        // 段階40:動画は 1回 流す(おさえて いる 間は 止める)。右下の スピーカーだけ 押せる
                        if let v = current?.video { ShotVideoView(source: v, loops: false, paused: playback.paused, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 8)) }
                        VStack(spacing: 0) { top; Spacer(); chips }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .padding(.top, max(g.safeAreaInsets.top, 8))
                    caption
                    actions.padding(.horizontal, 14).padding(.bottom, max(g.safeAreaInsets.bottom, 10))
                }
                .ignoresSafeArea(edges: .top)
            }
            .offset(y: max(0, dragY))
            .gesture(DragGesture(minimumDistance: 16).onChanged { if $0.translation.height > 0 { dragY = $0.translation.height; playback.dragging = true } }
                .onEnded { v in if v.translation.height > 140 { close() } else { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dragY = 0 }; playback.dragging = false } })
        }
        .preferredColorScheme(.dark)
        .onAppear { reload(); start() }
        .onDisappear { task?.cancel() }
        .confirmationDialog(LTCopy.s56More, isPresented: $menuOpen, titleVisibility: .hidden) {
            Button(LTCopy.s56RevealDelete, role: .destructive) { DispatchQueue.main.async { LTHaptics.play(.warning); confirmDelete = true } }
            Button("やめる", role: .cancel) {}
        }
        .confirmationDialog("この写真を消しますか?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("消す", role: .destructive) { deleteCurrent() }
            Button("やめる", role: .cancel) {}
        } message: { Text("友だちのHomeからも消えます。もとにもどせません。") }
    }

    // MARK: データ

    private func ownCopies(at key: String) -> [LaterPhoto] {
        guard let user else { return [] }
        return YesterdayPostStore.yesterdayOwnPhotos(of: user, now: now).filter { Self.key($0.captureDate) == key }
    }

    private static func key(_ d: Date) -> String { String(Int(d.timeIntervalSince1970)) }

    private func reload() {
        #if DEBUG
        if let debugItems { if items.isEmpty { items = debugItems }; loaded = true; return }
        #endif
        guard let user else { return }
        let all = YesterdayPostStore.yesterdayOwnPhotos(of: user, now: now).filter(\.isUnlocked)
        let groups = Dictionary(grouping: all) { Self.key($0.captureDate) }
        let next: [Item] = groups.values.compactMap { copies in
            guard let first = copies.sorted(by: { $0.imageData.count > $1.imageData.count }).first else { return nil }
            return Item(id: Self.key(first.captureDate), image: UIImage(data: first.imageData), captured: first.captureDate,
                        tag: first.tags.first, place: first.locationName, posted: copies.contains(where: \.isPosted),
                        video: ShotVideoSource.laterPhoto(copies.first { $0.videoFileName != nil } ?? first))
        }.sorted { $0.captured < $1.captured }
        items = next
        index = min(index, max(0, next.count - 1))
        loaded = true
        if next.isEmpty { close() }
    }

    // MARK: 見た目

    @ViewBuilder private var photoLayer: some View {
        ZStack {
            LTColor.surface2
            if let img = current?.image { Image(uiImage: img).resizable().scaledToFill() }
        }
        .clipped().id(current?.id ?? "-").transition(.opacity)
    }

    private var top: some View {
        VStack(spacing: 10) {
            HStack(spacing: 5) {
                ForEach(0..<max(1, items.count), id: \.self) { i in
                    GeometryReader { b in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.35))
                            Capsule().fill(Color.white).frame(width: b.size.width * (i < index ? 1 : (i == index ? playback.progress : 0)))
                        }
                    }.frame(height: 3)
                }
            }.padding(.horizontal, 10).padding(.top, 8)
            HStack(spacing: 10) {
                LTAvatar(name: user?.name ?? String(localized: "あなた"), size: 38)      // 段階56:人の 丸は 1つの 部品
                VStack(alignment: .leading, spacing: 1) {
                    Text("あなた").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    if let c = current, !noPhoto {
                        Text(c.posted ? LTCopy.s54ShotAt(time: HomeV134Rules.clock(c.captured)) + LTCopy.s54Sep + HomeV134Rules.waitedLabel(captured: c.captured) : String(localized: "自分だけ・友だちには出ていない"))
                            .font(LTFont.ui(13)).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                Spacer()
                LTCircleButton(systemImage: "ellipsis", label: LTCopy.s56More, style: .glass, haptic: .sheet) { menuOpen = true }
                    .accessibilityIdentifier("myyesterday.menu")
                LTCloseButton(style: .glass) { close() }
            }.padding(.horizontal, 12)
        }
        .padding(.bottom, 24)
        .background(LinearGradient(colors: [.black.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom))
    }

    private var chips: some View {
        HStack(spacing: 8) {
            if let t = current?.tag { TagChip(text: t) }
            if let p = current?.place, !p.isEmpty {
                HStack(spacing: 6) { Image(systemName: "mappin").font(.system(size: 12, weight: .semibold)); Text(p).font(LTFont.ui(13, weight: .semibold)) }
                    .foregroundStyle(.white).padding(.horizontal, 12).frame(height: 28).background(Color.white.opacity(0.12), in: Capsule())
            }
            Spacer()
            if let c = current { DateStamp(text: HomeV134Rules.stamp(c.captured)).padding(.trailing, c.video == nil ? 0 : 44) }   // 段階40:スピーカーの 左
        }
        .padding(.horizontal, 14).padding(.bottom, 14)
    }

    /// F-B-02:ストーリーと 同じ 部品(左 40% = 前 ・ 右 60% = 次・おさえて いる 間は 止まる・読み上げでは 上下スワイプで めくる)
    private var tapZones: some View {
        StoryTapZonesV134(playback: $playback, label: String(localized: "あなた"), value: spokenValue, onBack: { back() }, onNext: { next() })
    }

    /// 読み上げの 値「2枚目。16時間20分待った」(名前「あなた」は ラベル ・ のせて いない 写真は「自分だけ」)
    private var spokenValue: String {
        guard let c = current else { return "" }
        return StoryPlaybackV134.spokenValue(index: index, captured: c.captured, opened: c.posted, note: c.posted ? nil : String(localized: "自分だけ"))
    }

    /// 段階96:状態の 1行(✓ 友だちのHomeに出ています / 🔒 自分だけ。友だちには見えません)。ひらいた 画面と 同じ 部品
    private var caption: some View {
        let posted = current?.posted == true
        return PostStatusLineS96(text: posted ? LTCopy.s54YesterdayPosted(friend: LTCopy.wordFriend) : LTCopy.s54YesterdayPrivate(friend: LTCopy.wordFriend),
                                 systemImage: posted ? "checkmark.circle.fill" : PostChoiceRulesS96.privateIcon, tint: posted ? LTColor.lime : LTColor.ink2)
            .accessibilityIdentifier("myyesterday.status")
    }

    /// 段階96:投稿した 1枚 = ふちの カプセル「投稿をやめる」+ 丸い ストーリー(同じ 高さ 62)・ 自分だけ = ライムの「投稿する」1つ。消す は 右上の「…」
    private var actions: some View {
        HStack(spacing: 10) {
            if current?.posted == true {
                PostQuietButtonS96(title: LTCopy.s96PostStop, systemImage: PostChoiceRulesS96.stopIcon, look: .capsule) { unpostCurrent() }   // 振動は unpost の 中で 1回
                    .accessibilityIdentifier("myyesterday.unpost")
                LTCircleButton(systemImage: "square.and.arrow.up", label: LTCopy.s59ShareTitle, size: PostChoiceRulesS96.height) { if let c = current { task?.cancel(); onStory(c) } }
            } else {
                PostButtonS96 { postCurrent() }                                     // 振動は post の 中で 1回(.success)
            }
        }
        .frame(minHeight: PostChoiceRulesS96.height)
    }

    // MARK: 操作(今の YesterdayPostStore を 使う)

    private func unpostCurrent() {
        guard let c = current else { return }
        YesterdayPostStore.unpost(ownCopies(at: c.id), context: context)
        LTHaptics.play(.tap)
        onToast(LTCopy.s96PostRemoved(friend: LTCopy.wordFriend))
        reload()
    }

    private func postCurrent() {
        guard let c = current, let user else { return }
        YesterdayPostStore.post(ownCopies(at: c.id), user: user, context: context)
        LTHaptics.play(.success)
        onToast(LTCopy.s96PostDone(friend: LTCopy.wordFriend))
        reload()
    }

    private func deleteCurrent() {
        guard let c = current else { return }
        YesterdayPostStore.deleteOwn(ownCopies(at: c.id), context: context)
        reload()                              // 最後の 1枚なら reload の 中で 閉じる
    }

    // MARK: 進み

    private func start() {
        task?.cancel()
        playback.turned()
        task = Task { @MainActor in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let n = Date(); let dt = n.timeIntervalSince(last); last = n
                // F-B-02:おさえて いる 間・下に 引いて いる 間・消す 確認の 間・VoiceOver / スイッチコントロールの 間は 進めない
                if playback.tick(dt, autoAdvance: StoryPlaybackV134.autoAdvancesNow, blocked: confirmDelete || menuOpen || !loaded,
                                 seconds: ShotVideoRules.storySeconds(durationMs: current?.video?.durationMs, photoSeconds: StoryPlaybackV134.seconds)) { next(); last = Date() }
            }
        }
    }

    /// F-B-02:めくったら 止まりを のこさない(playback.turned)
    private func next() {
        if index + 1 < items.count { Haptics.play(.sel); withAnimation(.easeOut(duration: 0.2)) { index += 1; playback.turned() } }
        else { close() }
    }

    private func back() {
        if playback.progress > 0.15 || index == 0 { withAnimation(.easeOut(duration: 0.15)) { playback.turned() }; if index > 0 { index -= 1 }; return }
        Haptics.play(.sel); withAnimation(.easeOut(duration: 0.2)) { index -= 1; playback.turned() }
    }

    private func close() { task?.cancel(); onClose() }
}
