import SwiftData
import SwiftUI

// v134 Phase 5:ストーリー(Friendの 丸から 全画面)。見本 screens/25 ・ 26。
// 全画面の 写真 ・ 上に バー(1枚 4.8秒)・ 名前と「16:42に撮った ・ 16時間20分待った」・ ×。左タップで 前 ・ 右タップで 次。最後まで 行ったら 次の 人。
// まだ ひらいていない 人:写真は 見せず(色の 板を 強く ぼかして)、タグだけ。「◯◯は、まだひらいていません」。
// 返信は 1対1の チャットを ひらく(#で返す は しない)。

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
    /// 段階50:メニュー ・ 通報 ・ ブロックの 確認が 出て いる 間は 進めない
    private var safetyOpen: Bool { menuOpen || reporting != nil || blockConfirm }

    private var current: YesterdayV64Input.Post { people[max(0, min(person, people.count - 1))] }
    private var pending: Bool { !current.published || current.photos.isEmpty }
    private var shown: YesterdayV64Input.Photo? { pending ? nil : current.photos[min(photo, current.photos.count - 1)] }
    private var count: Int { pending ? 1 : current.photos.count }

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
                        Color(hex6: 0x151517).overlay { photoLayer }.clipped()
                        tapZones
                        // 段階40:動画は 1回 流す(おさえて いる 間は 止める)。絵は 押せない ので めくる タップは 下へ 通る。右下の スピーカーだけ 押せる
                        if let p = shown, p.opened, let v = p.video {
                            ShotVideoView(source: v, loops: false, paused: playback.paused || safetyOpen, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 8))
                        }
                        VStack(spacing: 0) { top; Spacer(); bottomOverPhoto }.allowsHitTesting(true)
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
        ZStack {
            Color(hex6: 0x151517)
            if pending {
                LinearGradient(colors: [Color(hex6: 0x6E6660), Color(hex6: 0x2A2624)], startPoint: .top, endPoint: .bottom).blur(radius: 40)
                VStack(spacing: 12) {
                    Image(systemName: "lock.fill").font(.system(size: 28, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    Text("\(current.name)は、まだひらいていません").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                }
            } else if let p = shown {
                FeedPhotoReaderV25(photo: p) { shownImage in       // 段階25:友だちの 写真は 出て いる 間 だけ にぎる
                    if let img = shownImage {
                        Image(uiImage: img).resizable().scaledToFill().blur(radius: p.opened ? 0 : 28).saturation(p.opened ? 1 : 0.6)
                        if !p.opened { Image(systemName: "lock.fill").font(.system(size: 26, weight: .semibold)).foregroundStyle(.white.opacity(0.85)) }
                    }
                }
            }
        }
        .clipped()
        .id("\(person)-\(photo)")
        .transition(.opacity)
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
                Group { if let a = current.avatar { Image(uiImage: a).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(current.name, id: current.friendID)).overlay(Text(String(current.name.prefix(1))).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)) } }
                    .frame(width: 38, height: 38).clipShape(Circle())
                    .onTapGesture { openProfile() }
                VStack(alignment: .leading, spacing: 1) {
                    Text(current.name).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).onTapGesture { openProfile() }
                    if let p = shown, let c = p.captured, p.opened {
                        Text("\(HomeV134Rules.clock(c))に撮った · \(HomeV134Rules.waitedLabel(captured: c))").font(LTFont.ui(13)).foregroundStyle(.white.opacity(0.7))
                    }
                }
                Spacer()
                if !current.friendID.isEmpty {                       // 段階50:自分の ストーリーには 出さない
                    Button { LTHaptics.play(.sheet); menuOpen = true } label: {
                        Image(systemName: "ellipsis").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink).frame(width: 44, height: 44).background(LTColor.bg.opacity(0.35), in: Circle())
                    }
                    .accessibilityLabel(LTCopy.s50MenuA11y(name: current.name))
                    .accessibilityIdentifier("story.menu")
                }
                Button { close() } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.black.opacity(0.35), in: Circle())
                }.accessibilityLabel("とじる")
            }.padding(.horizontal, 12)
        }
        .padding(.bottom, 24)
        .background(LinearGradient(colors: [.black.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom))
    }

    private var bottomOverPhoto: some View {
        HStack(spacing: 8) {
            if let t = shown?.tag { TagChip(text: t) }
            Spacer()
            if let p = shown, p.opened, let c = p.captured { DateStamp(text: HomeV134Rules.stamp(c)).padding(.trailing, p.video == nil ? 0 : 44) }   // 段階40:スピーカーの 左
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
                }.buttonStyle(HVPress(scale: 0.98)).accessibilityLabel("\(current.name)に返信")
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
                if playback.tick(dt, autoAdvance: StoryPlaybackV134.autoAdvancesNow, blocked: safetyOpen, seconds: secs) { next(); last = Date() }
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
