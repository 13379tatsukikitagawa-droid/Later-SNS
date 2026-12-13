import SwiftUI
import UIKit

// 段階91:友だちの 投稿の 写真 / 動画の 上の 部品。
//  ・右下の 縦の 列(BeReal の 形):紙ひこうき「チャットで送る」→ 吹き出し「コメント」
//  ・右上の レコード:撮った 時に えらんだ 曲(押すと 試聴 ・ もう一度で 止める ・ 流して いる 間 だけ ゆっくり 回る)
//  ・長押しで 大きく ひらく(0.35秒 ・ 指が 10pt 動いたら やめる = たての スクロールを とめない)
// 押せる 所は 44pt 以上 ・ 色は ポップの 4色 と トークン だけ ・ 動きは scale / offset / opacity / rotation だけ。

// MARK: - 長押し(スクロールを とめない)

/// 写真の 長押し。UIKit の 長押しで 指が 10pt 動いたら 失敗(ScrollView の パンが そのまま 動く)・ ほかの 認識と 同時に 動く ・ 指を 横取り しない。
/// 前の `LongPressGesture.sequenced(before: DragGesture(minimumDistance: 0))` は iOS 18 以降 ScrollView より 先に 指を とり、
/// 写真の 上から なぞっても フィードが 動かなかった(段階91 の 不具合)
/// 段階109:はなした 時(onEnded)も 知らせる(長押しの 間 だけ デコを かくして のぞき見)。ほかは 変えない
struct MediaLongPressV91: UIGestureRecognizerRepresentable {
    var minimumDuration: Double = 0.35
    var onEnded: (() -> Void)? = nil
    var onBegan: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let g = UILongPressGestureRecognizer()
        g.minimumPressDuration = minimumDuration
        g.allowableMovement = 10
        g.cancelsTouchesInView = false
        g.delaysTouchesBegan = false
        g.delegate = context.coordinator
        return g
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: onBegan()
        case .ended, .cancelled, .failed: onEnded?()
        default: break
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

// MARK: - 右下の 列

/// 右下の 列 ・ 右上の レコードの 大きさ(BeReal と 同じ くらい:絵 26pt ・ 押せる 所 52pt ・ レコード 40pt)
enum PostRailRulesV91 {
    static let icon: CGFloat = 26
    static let hit: CGFloat = 52
    static let spacing: CGFloat = 10
    static let disc: CGFloat = 40
}

struct PostRailV91: View {
    var commentCount: Int
    /// 段階109:デコる(nil = 出さない:まだの 写真 ・ 自分の 投稿)。列は 3つ まで
    var onDeco: (() -> Void)? = nil
    var onShare: () -> Void
    var onComments: () -> Void

    var body: some View {
        // BeReal と 同じ:白い ぬりの 絵 だけ(数は 出さない ・ 数は 読み上げ だけ)
        VStack(spacing: PostRailRulesV91.spacing) {
            if let onDeco {
                button(LTCopy.s109DecoAction, id: "post.rail.deco", action: onDeco) {
                    Image(systemName: "wand.and.sparkles").font(LTFont.fixed(PostRailRulesV91.icon, weight: .semibold))
                }
            }
            button(LTCopy.s91PostShare, id: "post.rail.share", action: onShare) {
                Image(systemName: "paperplane.fill").font(LTFont.fixed(PostRailRulesV91.icon, weight: .semibold))
            }
            button(commentCount > 0 ? LTCopy.s91PostCommentsA11y(count: "\(commentCount)") : LTCopy.s91PostComments, id: "post.rail.comments", action: onComments) {
                Image(systemName: "bubble.left.fill").font(LTFont.fixed(PostRailRulesV91.icon, weight: .semibold))
            }
        }
    }

    private func button<L: View>(_ label: String, id: String, action: @escaping () -> Void, @ViewBuilder content: () -> L) -> some View {
        Button(action: action) {
            content()
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
                .frame(minWidth: PostRailRulesV91.hit, minHeight: PostRailRulesV91.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.lt(.button))
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

// MARK: - 右上の レコード(曲)

/// 黒い レコード + まんなかの ラベル(ジャケットの 色)。流して いる 間 だけ ゆっくり 回る(Reduce Motion ・ 画面の 外 では 回さない)。
/// 押す = 試聴(もう一度 = 止める)・ 長押し = 曲名。曲を 流すと 動画の 音は 消音に もどる(動画の 音を 出すと 曲は 止まる)
struct VinylButtonV91: View {
    let music: MusicPick
    let key: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsTitle = false
    @State private var loading = false
    @State private var titleTask: Task<Void, Never>?
    private var playback: MusicPlayback { MusicPlayback.shared }
    private var playing: Bool { playback.isPlaying(key) }
    private var song: String { PostChipsV134.musicLine(music) }

    var body: some View {
        HStack(spacing: 6) {
            if showsTitle {
                Label(song, systemImage: "music.note").font(LTFont.ui(12, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    .padding(.horizontal, 10).frame(height: 28).background(Color.black.opacity(0.55), in: Capsule())
                    .frame(maxWidth: 200, alignment: .trailing)
                    .transition(.opacity.combined(with: .offset(x: 8)))
            }
            Button(action: toggle) { disc.frame(width: PostRailRulesV91.hit, height: PostRailRulesV91.hit).contentShape(Circle()) }
                .buttonStyle(.lt(.button))
                .accessibilityLabel(playing ? LTCopy.s91PostMusicStopA11y(song: song) : LTCopy.s91PostMusicPlayA11y(song: song))
                .accessibilityIdentifier("post.vinyl")
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in flashTitle() })
        }
        .animation(.easeOut(duration: 0.2), value: showsTitle)
        .onDisappear { if playback.isPlaying(key) { playback.fadeOut(duration: 0.3) } }     // 画面の 外へ 出たら 止める
    }

    private var disc: some View {
        PausableTimeline(minimumInterval: 1.0 / 30, paused: !playing) { ctx in       // 画面の 外 ・ 視差効果を 減らす では 止まる
            let angle = playing && !reduceMotion ? ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) * 90 : 0
            ZStack {
                Circle().fill(Color.black)
                ForEach([5.0, 9.0, 13.0], id: \.self) { inset in
                    Circle().inset(by: inset).stroke(.white.opacity(0.12), lineWidth: 0.8)
                }
                label.frame(width: 18, height: 18).clipShape(Circle())
                Circle().fill(Color.black).frame(width: 4, height: 4)
                // 光の すじ(回ると 動いて 見える)
                Capsule().fill(.white.opacity(0.18)).frame(width: 2, height: 11).offset(y: -14)
            }
            .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 1))
            .frame(width: PostRailRulesV91.disc, height: PostRailRulesV91.disc)
            .rotationEffect(.degrees(angle))
            .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
            .overlay(alignment: .bottomTrailing) {
                if loading { ProgressView().controlSize(.mini).tint(.white).offset(x: 4, y: 4) }
            }
        }
    }

    @ViewBuilder private var label: some View {
        if let s = music.artworkURL, let u = URL(string: s) {
            AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { fallbackLabel }
        } else { fallbackLabel }
    }
    private var fallbackLabel: some View { LinearGradient(colors: [PopColor.pink, PopColor.sky], startPoint: .topLeading, endPoint: .bottomTrailing) }

    private func flashTitle() {
        Haptics.play(.sel)
        titleTask?.cancel()
        showsTitle = true
        titleTask = Task { try? await Task.sleep(for: .seconds(2.2)); if !Task.isCancelled { showsTitle = false } }
    }

    private func toggle() {
        if playing { playback.stop(); return }
        guard !loading else { return }
        loading = true
        Task { @MainActor in
            defer { loading = false }
            let url = await Self.previewURL(music)
            guard let url else { Haptics.play(.warn); flashUnavailable(); return }
            ShotVideoCenter.shared.muteAll()                    // 動画の 音と 同時に 流さない
            playback.start(key: key, url: url)
            flashTitle()
        }
    }

    private func flashUnavailable() {
        titleTask?.cancel()
        showsTitle = true
        titleTask = Task { try? await Task.sleep(for: .seconds(2.2)); if !Task.isCancelled { showsTitle = false } }
    }

    /// 試聴の URL:のこって いる URL → カタログの 曲 ID(Apple Music の 許可が 要る ・ 入って いなくても 流せる)
    static func previewURL(_ m: MusicPick) async -> URL? {
        if let s = m.previewURL, let u = URL(string: s) { return u }
        guard let id = m.songID, !id.isEmpty else { return nil }
        if AppleMusicCatalog.access != .ready { _ = await AppleMusicCatalog.requestAccess() }
        return await AppleMusicCatalog.previewURL(songID: id)
    }
}

// MARK: - コメント

struct PostCommentsSheetV91: View {
    let shotID: String
    let ownerName: String
    let seed: PostSocialStoreV91.Entry
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var sending = false
    @State private var loaded = false
    @State private var failed = false
    @State private var clientID = DirectMessages.newClientID()
    @FocusState private var focused: Bool
    @State private var toastCenter = LTToastCenter()
    @Environment(\.openProfileV147) private var openProfile
    private var store: PostSocialStoreV91 { PostSocialStoreV91.shared }
    private var list: [PostCommentV91] { store.comments[shotID] ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(LTCopy.s91PostComments).font(LTFont.ui(20, weight: .bold)).foregroundStyle(LTColor.ink)
                if !list.isEmpty { Text("\(list.count)").font(LTFont.ui(17, weight: .regular)).foregroundStyle(LTColor.ink2).monospacedDigit() }
                Spacer(minLength: 8)
                LTCloseButton { dismiss() }.accessibilityIdentifier("comments.close")
            }
            .padding(.leading, LTSpacing.gutter).padding(.trailing, LTSpacing.gutter - 4).padding(.top, 16).padding(.bottom, 6)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if !loaded && !failed { LTSpinner().frame(maxWidth: .infinity).padding(.top, 40) }
                        else if failed && list.isEmpty { LTErrorRow { Task { await load() } }.padding(.top, 30) }
                        else if list.isEmpty {
                            Text(LTCopy.s91PostCommentsEmpty).font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2)
                                .frame(maxWidth: .infinity).padding(.top, 40)
                        }
                        ForEach(list) { c in row(c).id(c.id) }
                    }
                    .padding(.horizontal, LTSpacing.gutter).padding(.vertical, 10)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: list.count) { _, _ in if let last = list.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } } }
            }
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .chatBottomBar {
            ChatInputBar(text: $draft, focused: $focused, canSend: PostSocialRulesV91.clean(draft) != nil, sending: sending,
                         placeholder: LTCopy.s91PostCommentPlaceholder(name: ownerName), onSend: send)
                .environment(\.chatInputStyle, .roundSend)
        }
        .ltToastHost(.underBar, center: toastCenter)
        .environment(\.colorScheme, .dark)
        .task { await load() }
    }

    private func row(_ c: PostCommentV91) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { openAuthor(c) } label: {
                LTAvatar(name: c.authorName, id: c.authorID, image: store.faces[c.authorID], size: 36).frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(.lt(.button))
            .accessibilityLabel(LTCopy.s82InboxProfileA11y(name: c.authorName))
            .task { await store.face(c.authorID, url: c.avatarUrl) }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(c.authorName).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1)
                    Text(PersonRowRules.ago(c.createdAt)).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1)
                }
                Text(c.text).font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink)      // S116E:本文は ふつうの 太さ(Apple の コメント).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
            Spacer(minLength: 0)
        }
        .contextMenu {
            if c.canDelete || c.mine {
                Button(LTCopy.s91PostCommentDelete, systemImage: "trash", role: .destructive) { Task { _ = await store.deleteComment(shotID, c, seed: seed) } }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("comment.row")
    }

    /// 顔を 押す:シートを とじて から その 人の プロフィール(シートの 下に 重ねない)
    private func openAuthor(_ c: PostCommentV91) {
        guard !c.mine, c.authorID != "me" else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { openProfile(c.authorID) }
    }

    private func load() async {
        failed = false
        let r = await store.loadComments(shotID, seed: seed)
        loaded = true
        failed = r != .ok
        if r == .gone { dismiss() }
    }

    private func send() {
        guard !sending, let text = PostSocialRulesV91.clean(draft) else { return }
        sending = true
        let id = clientID
        Task { @MainActor in
            let r = await store.postComment(shotID, text: text, clientID: id, seed: seed)
            sending = false
            draft = DirectMessages.draftAfterSend(current: draft, sent: text, delivered: r == .ok)
            switch r {
            case .ok: clientID = DirectMessages.newClientID(); LTHaptics.play(.sent)
            case .gone: dismiss()
            case .limited: Haptics.play(.warn); toastCenter.show(LTCopy.s91PostCommentLimited, kind: .error)
            case .failed: Haptics.play(.warn); toastCenter.show(LTCopy.s91PostCommentFailed, kind: .error)
            }
        }
    }
}

// MARK: - チャットで 送る

struct PostShareSheetV91: View {
    let shotID: String
    let ownerID: String
    let ownerName: String
    var thumb: UIImage?
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var feed = FriendFeedStore.shared
    @State private var states: [String: RowState] = [:]
    @State private var avatars: [String: UIImage] = [:]

    enum RowState: Equatable { case sending, sent, notVisible, failed }

    private var rows: [ChatListRulesS87.Row] {
        var list = ChatListRulesS87.rows(friends: SocialBackend.isAPI ? feed.roster?.friends : [], chats: DirectMessageInbox.shared.conversations).filter(\.isFriend)
        #if DEBUG
        if PostSocialStoreV91.shared.sample, list.isEmpty {
            list = [("rena", "れな"), ("aya", "あや"), ("sora", "そら"), ("hina", "ひなた")].map { ChatListRulesS87.Row(id: $0.0, name: $0.1) }
        }
        #endif
        // 投稿した 人を いちばん 上に(この 写真への こっそりの 返信)
        if let i = list.firstIndex(where: { $0.id == ownerID }) { let o = list.remove(at: i); list.insert(o, at: 0) }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let thumb {
                    Image(uiImage: thumb).resizable().scaledToFill().frame(width: 42, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(LTCopy.s91PostShare).font(LTFont.ui(20, weight: .bold)).foregroundStyle(LTColor.ink)
                    Text(LTCopy.s91PostFrom(name: ownerName)).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1)
                }
                Spacer(minLength: 8)
                LTCloseButton { dismiss() }.accessibilityIdentifier("share.close")
            }
            .padding(.leading, LTSpacing.gutter).padding(.trailing, LTSpacing.gutter - 4).padding(.top, 16).padding(.bottom, 8)
            ScrollView {
                LazyVStack(spacing: 4) { ForEach(rows) { r in row(r) } }
                    .padding(.horizontal, LTSpacing.gutter).padding(.bottom, 30)
            }
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task(id: rows.map(\.id)) {
            for r in rows where avatars[r.id] == nil { if let img = await InboxRulesS82.loadAvatar(uid: r.id, url: r.avatarUrl) { avatars[r.id] = img } }
        }
    }

    private func row(_ r: ChatListRulesS87.Row) -> some View {
        let st = states[r.id]
        return HStack(spacing: 12) {
            LTAvatar(name: r.name, id: r.id, image: avatars[r.id], size: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.name).font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1)
                if st == .notVisible {
                    Text(LTCopy.s91PostShareNotVisible(name: r.name)).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                } else if r.id == ownerID {
                    Text(LTCopy.s91PostShareOwner).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2)
                }
            }
            Spacer(minLength: 8)
            Button { send(r) } label: {
                Group {
                    switch st {
                    case .sending: ProgressView().tint(LTColor.ink)
                    case .sent: Label(LTCopy.s91PostShareSent, systemImage: "checkmark").labelStyle(.titleAndIcon)
                    default: Text(LTCopy.s91PostShareSend)
                    }
                }
                .font(LTFont.ui(15, weight: .semibold)).foregroundStyle(st == .sent ? LTColor.ink2 : LTColor.ink)
                .padding(.horizontal, 16).frame(minWidth: 76, minHeight: 44)
                .background(LTColor.surface3, in: Capsule())
            }
            .buttonStyle(.lt(.button))
            .disabled(st == .sending || st == .sent || st == .notVisible)
            .accessibilityLabel(LTCopy.s91PostShareSendA11y(name: r.name))
            .accessibilityIdentifier("share.send")
        }
        .frame(minHeight: 60)
    }

    private func send(_ r: ChatListRulesS87.Row) {
        states[r.id] = .sending
        Task { @MainActor in
            if PostSocialStoreV91.shared.sample { try? await Task.sleep(for: .milliseconds(350)); states[r.id] = .sent; LTHaptics.play(.sent); return }
            switch await DirectMessages.sendPost(shotID: shotID, to: r.id) {
            case .sent: states[r.id] = .sent; LTHaptics.play(.sent)
            case .notVisible: states[r.id] = .notVisible; Haptics.play(.warn)
            case .gone, .limited, .failed: states[r.id] = nil; Haptics.play(.warn)
            }
        }
    }
}

// MARK: - DM の 中の 投稿

/// 1対1 で 送られた 投稿。見られる = 写真 + だれの 投稿か(押すと 大きく)・ 見られない = 鍵 +「見られない投稿」(写真の URL は 来ない)
struct ChatPostBubbleV91: View {
    let post: DirectMessages.PostRef
    let mine: Bool
    var onOpen: (UIImage) -> Void
    @State private var image: UIImage?

    var body: some View {
        Group {
            if post.visible {
                Button { if let image { onOpen(image) } } label: { card }
                    .buttonStyle(.lt(.button))
                    .accessibilityLabel(LTCopy.s91PostFrom(name: post.ownerName ?? LTCopy.wordFriend))
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "lock.fill").font(LTFont.fixed(20, weight: .semibold))
                    Text(LTCopy.s91PostUnavailable).font(LTFont.ui(13, weight: .medium)).multilineTextAlignment(.center)
                }
                .foregroundStyle(LTColor.ink2)
                .frame(width: 150, height: 120)
                .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("chat.post")
        .task(id: post.shotId) { await load() }
    }

    private var card: some View {
        ZStack(alignment: .bottomLeading) {
            LTColor.surface2
            if let image { Image(uiImage: image).resizable().scaledToFill() } else { LTSpinner() .frame(maxWidth: .infinity, maxHeight: .infinity) }
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            Text(LTCopy.s91PostFrom(name: post.ownerName ?? LTCopy.wordFriend)).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                .padding(10)
        }
        .overlay(alignment: .topTrailing) {
            if post.kind == "video" { Image(systemName: "play.fill").font(LTFont.fixed(12, weight: .heavy)).foregroundStyle(.white).padding(9) }
        }
        .frame(width: 168, height: 224)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(mine ? LTColor.hairline : LTColor.hairline, lineWidth: 1))
    }

    private func load() async {
        guard post.visible, image == nil, let s = post.url else { return }
        #if DEBUG
        if s.hasPrefix("sample:") { let k = String(s.dropFirst(7)); image = SampleData.photo(k) ?? SampleData.iconSample(k); return }
        #endif
        guard let u = URL(string: s) else { return }
        image = await FeedImageCache.fetch(key: "p-dmpost-\(post.shotId)", url: u)
    }
}

// MARK: - 大きく ひらく

/// 投稿の 写真 / 動画を 大きく 見る。つまんで 1〜4倍 ・ 2回 タップで 1倍 ⇄ 2.5倍 ・ 大きい 時は 動かせる ・
/// 下へ はらうと とじる(指に ついて 小さく なる)・ 何枚か ある 時は 横に はらって めくる。動画は 同じ 音の 状態で 流す
struct PostMediaViewerV91: View {
    let photos: [YesterdayV64Input.Photo]
    @State var index: Int
    var soundSourceID: String?
    var onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var basePan: CGSize = .zero
    @State private var drag: CGSize = .zero
    @State private var shown = false

    private var photo: YesterdayV64Input.Photo { photos[max(0, min(index, photos.count - 1))] }
    private var vertical: Bool { abs(drag.height) > abs(drag.width) }
    private var dismissY: CGFloat { scale <= 1 && vertical ? max(0, drag.height) : 0 }
    private var pageX: CGFloat { scale <= 1 && !vertical ? drag.width : 0 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(1 - min(0.7, dismissY / 420)).ignoresSafeArea()
            media
                .scaleEffect(scale * (1 - min(0.3, dismissY / 900)))
                .offset(x: pan.width + pageX, y: pan.height + dismissY)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(SimultaneousGesture(magnify, dragGesture))
                .onTapGesture(count: 2) { toggleZoom() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LTCopy.s91PostZoomA11y)
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("postViewer.media")
            LTCloseButton(style: .glass) { close() }
                .padding(.leading, 8).padding(.top, 4)
                .opacity(dismissY > 0 ? 0 : 1)
                .accessibilityIdentifier("postViewer.close")
            if photos.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<photos.count, id: \.self) { i in Capsule().fill(i == index ? Color.white : Color.white.opacity(0.35)).frame(width: 18, height: 3) }
                }
                .frame(maxWidth: .infinity).padding(.top, 22).allowsHitTesting(false)
            }
        }
        .opacity(reduceMotion && !shown ? 0 : 1)
        .onAppear { if reduceMotion { withAnimation(.easeOut(duration: 0.25)) { shown = true } } else { shown = true } }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .accessibilityAction(.escape) { close() }
    }

    @ViewBuilder private var media: some View {
        let p = photo
        let img = p.image ?? p.imageKey.flatMap { FeedImageCache.memory($0) }
        ZStack {
            if let img { Image(uiImage: img).resizable().scaledToFit() }
            else { LTSpinner() }
            if let v = p.video {
                ShotVideoView(source: v, showsSoundButton: true, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 24, trailing: 12), startsWithSound: soundSourceID == v.id)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
            }
            // 段階109:デコ(写真と 同じ 3:4 の 枠 ・ ここでは 押せない)
            let decos = PostDecoStoreS109.shared.list(p.id, seed: p.decos)
            if !decos.isEmpty {
                Color.clear.aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .overlay { DecoLayerS109(decos: decos, date: p.captured) }
                    .allowsHitTesting(false)
            }
        }
        .id(p.id)
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { v in scale = min(4, max(1, baseScale * v.magnification)) }
            .onEnded { _ in
                baseScale = scale
                if scale <= 1.01 { withAnimation(LTMotion.sheet) { scale = 1; baseScale = 1; pan = .zero; basePan = .zero } }
            }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if scale > 1 { pan = CGSize(width: basePan.width + v.translation.width, height: basePan.height + v.translation.height) }
                else { drag = v.translation }
            }
            .onEnded { v in
                if scale > 1 { basePan = pan; return }
                let t = v.translation, pt = v.predictedEndTranslation
                if abs(t.height) > abs(t.width), t.height > 120 || pt.height > 320 { close(); return }
                if abs(t.width) > abs(t.height), abs(t.width) > 70 || abs(pt.width) > 240 {
                    let next = index + (t.width < 0 ? 1 : -1)
                    if next >= 0, next < photos.count { LTHaptics.play(.select); index = next }
                }
                withAnimation(LTMotion.sheet) { drag = .zero }
            }
    }

    private func toggleZoom() {
        withAnimation(LTMotion.sheet) {
            if scale > 1 { scale = 1; baseScale = 1; pan = .zero; basePan = .zero } else { scale = 2.5; baseScale = 2.5 }
        }
    }

    private func close() {
        if reduceMotion { withAnimation(.easeIn(duration: 0.2)) { shown = false }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { onClose() } }
        else { onClose() }
    }
}
