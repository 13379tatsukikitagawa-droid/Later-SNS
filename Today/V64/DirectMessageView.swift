import SwiftUI
import SwiftData

/// Friendとの 1対1 チャット(F07)。段階61(4-A):吹き出しは ChatKit(Trip の チャットと 同じ 黒い 地 ・ 吹き出し)。
/// 形(BeReal の 1対1 に ならう):上は もどる ・ 相手の カプセル(顔 ・ 名前 ・ @ID → プロフィール)・「…」(通報 ・ ブロック)。
/// 会話の 頭に 相手の 大きな 顔 ・ 名前 ・ @ID ・ 7日の 1行 ・「プロフィールを見る」(数は 出さない)。
/// まだ 何も ない 時は 下に「あいさつしよう」と「やっほー」(押すと その 字を 送る ・ × で 閉じる)。
/// 入力は 暗い カプセル + 右に 大きな 丸い 送る(`ChatInputStyle.roundSend`)。段階82:左に 写真の 丸(写真 1枚 ・ 字 なしでも 送れる)。
/// 段階81:lattag-server の `/v1/dm`(相互の 友だち だけ ・ 7日で 消える)。5秒ごとに 新しい 分だけ 読む(`after`)。
/// 送れなかった 時は 下書きを のこし、同じ 印(client_msg_id)で 送り直す(2通に ならない)。
/// 友だちで なくなった ・ ブロック(サーバーが 404)→ 知らせて 閉じる。既読 ・ 入力中 ・ リアクションは 作らない(v103)。
struct DirectMessageView: View {
    let friendID: String
    let friendName: String
    var friendAvatar: UIImage? = nil
    /// @ID(@ なし)。nil なら 人の 置き場(PeopleStoreV147)に ある 時だけ 出す
    var friendHandle: String? = nil
    /// DEBUG:見本の メッセージ(本番は nil ・ サーバーから)・ 見本の 自分
    var injected: [DirectMessages.Message]? = nil
    var debugMe: String? = nil
    /// プロフィールから ひらいた(相手の カプセル ・「プロフィールを見る」は 閉じて プロフィールへ もどる ・ 重ねない)
    var fromProfile = false

    @State private var messages: [DirectMessages.Message] = []
    /// 1回目の 読みこみが 終わった(それまで あいさつを 出さない ・ ちらつかない)
    @State private var loaded = false
    @State private var draft = ""
    /// 段階51:送って いる 間は 2回 送らない
    @State private var sending = false
    /// 段階81:送れなかった 1通の 文と 印(同じ 文を 送り直す 時は 同じ 印 = サーバーが 2通に しない)
    @State private var pending: (text: String, clientID: String)?
    @State private var reporting = false
    @State private var confirmingBlock = false
    @State private var helloDismissed = false
    @State private var profileID: String?
    @State private var toastCenter = LTToastCenter()
    /// 段階82:送って いる 間 ・ 送れなかった 写真(手元の 1通の id → 送る 物)
    @State private var uploads: [String: PhotoUpload] = [:]
    /// 段階82:読んだ 写真(メッセージの id → 絵)
    @State private var photos: [String: UIImage] = [:]
    /// 段階82:全画面で 見て いる 写真
    @State private var viewing: ViewedPhoto?
    /// 段階91:取り消して いる 1通(ちぢんで 消える 間)
    @State private var unsending: Set<String> = []
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var me: String? { debugMe ?? DirectMessages.selfID }
    /// ChatKit の 並べ方(区切り ・ 15分の 時刻 ・ かたまり)に わたす 形
    private var chat: [ChatMessage] { DirectMessageRules.chatMessages(messages, friendName: friendName) }
    private var items: [TripChatRules.Item] { TripChatRules.items(chat, me: me, tripStart: nil) }
    private var person: PersonV147? { PeopleStoreV147.shared.person(friendID) }
    private var avatar: UIImage? { friendAvatar ?? person?.avatar }
    private var handle: String? { DirectMessageRules.handleText(friendHandle ?? person?.handle) }
    private var showsHello: Bool { DirectMessageRules.showsHello(messages: messages.count, loaded: loaded, dismissed: helloDismissed, draft: draft) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ChatOfflineBar()
            thread
        }
        .background(ChatKit.background.ignoresSafeArea())
        .chatBottomBar {
            // 段階51:押せる 所は 44pt 以上 ・送って いる 間は 回る。1対1 は 右に 大きな 丸い 送る(字が ない 間は 暗い 丸)
            ChatInputBar(text: $draft, focused: $focused, canSend: DirectMessages.clean(draft) != nil, sending: sending, photo: pickPhoto, onSend: send)
                .environment(\.chatInputStyle, .roundSend)
        }
        .fullScreenCover(item: $viewing) { v in ChatImageViewer(image: v.image) { viewing = nil } }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .ltToastHost(.underBar, center: toastCenter)            // 段階51:送れなかった 時の 知らせ(共通の 部品)
        .sheet(isPresented: $reporting) { ReportSheet(targetType: .user, targetID: friendID) }
        .confirmationDialog(LTCopy.s51DmBlockTitle(name: friendName), isPresented: $confirmingBlock, titleVisibility: .visible) {
            Button(LTCopy.s51DmBlock, role: .destructive) { block() }
            Button(LTCopy.s51DmCancel, role: .cancel) {}
        }
        .friendProfileCoverV147(id: $profileID)                 // カプセル ・「プロフィールを見る」→ その 人の プロフィール(全画面)
        .onAppear { helloDismissed = DirectMessageRules.isHelloDismissed(friendID); if injected == nil { DirectMessages.openWith = friendID } }
        #if DEBUG
        .task {                                                 // 段階82:UI テスト:入力に 入ったら 日本語入力の 変換中の 字を 作る(`-debugIMEMark おわこん`)
            guard let mark = UserDefaults.standard.string(forKey: "debugIMEMark"), !mark.isEmpty else { return }
            for _ in 0..<120 where ChatIME.activeField() == nil { try? await Task.sleep(for: .milliseconds(250)) }
            try? await Task.sleep(for: .milliseconds(500))
            ChatIME.debugMark(mark)
        }
        #endif
        .onDisappear { if DirectMessages.openWith == friendID { DirectMessages.openWith = nil } }
        .task {
            if let injected { messages = injected; loaded = true; debugPhotos(); return }
            while !Task.isCancelled {
                await reload()
                try? await Task.sleep(for: .seconds(DirectMessageRules.pollSeconds))
            }
        }
    }

    // MARK: 上の バー(もどる ・ 相手の カプセル ・「…」)

    private var header: some View {
        HStack(spacing: 8) {
            LTBackButton(style: .solid, size: DirectMessageRules.barHeight) { dismiss() }
                .accessibilityIdentifier("chat.back")
            Button(action: openProfile) {
                HStack(spacing: 8) {
                    LTAvatar(name: friendName, id: friendID, image: avatar, size: DirectMessageRules.barHeight - 10)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(friendName).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text(handle ?? LTCopy.s61DmSub).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .padding(.leading, 5).padding(.trailing, 16)
                .frame(minHeight: DirectMessageRules.barHeight)
                .background(Color.white.opacity(0.1), in: Capsule())          // 丸い ボタン(.solid)と 同じ 面
                .overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.lt(.button))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([friendName, handle].compactMap { $0 }.joined(separator: LTCopy.s54Sep))
            .accessibilityHint(LTCopy.s57FriendsMenuProfile)
            .accessibilityAddTraits([.isHeader, .isButton])
            .accessibilityIdentifier("dm.profileCapsule")
            .layoutPriority(1)
            Spacer(minLength: 8)
            moreMenu
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.header")
    }

    /// 段階51:右上の「…」= 通報 ・ ブロック(DM を もどす 日の ため。今は 入口を 閉じて いる)
    private var moreMenu: some View {
        Menu {
            Button(LTCopy.s51DmReport, systemImage: "exclamationmark.bubble") { LTHaptics.play(.tap); reporting = true }
            Button(LTCopy.s51DmBlock, systemImage: "hand.raised", role: .destructive) { LTHaptics.play(.tap); confirmingBlock = true }
        } label: {
            let size = DirectMessageRules.barHeight
            Image(systemName: "ellipsis").font(LTFont.fixed(LTCircleButton.iconSize(size), weight: .bold)).foregroundStyle(LTColor.ink)
                .frame(width: size, height: size)
                .background(Color.white.opacity(0.1), in: Circle())
                .overlay(Circle().strokeBorder(LTColor.hairline, lineWidth: 1))
                .frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).contentShape(Circle())
        }
        .accessibilityLabel(LTCopy.s51DmMenuA11y)
        .accessibilityIdentifier("chat.menu")
    }

    // MARK: 会話(頭に 相手 ・ 0件は 下に あいさつ)

    private var thread: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        hero(compact: items.isEmpty && focused)
                            .padding(.top, items.isEmpty ? (focused ? 12 : 44) : 20)
                            .padding(.bottom, items.isEmpty ? 0 : 12)
                        if items.isEmpty {
                            Spacer(minLength: 24)
                            if showsHello { hello.transition(ChatKit.insertion(reduceMotion: reduceMotion)) }
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(items) { item in row(item).transition(ChatKit.insertion(reduceMotion: reduceMotion)) }
                            }
                        }
                        Color.clear.frame(height: 12).id("bottom")
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: geo.size.height, alignment: .top)
                    .animation(ChatKit.motion(reduceMotion: reduceMotion), value: items.count)
                    .animation(ChatKit.motion(reduceMotion: reduceMotion), value: showsHello)
                    .animation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion), value: focused)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .lgScrollEdgeSoft()
                .accessibilityIdentifier("chat.list")
                .onChange(of: messages.count) { _, _ in withAnimation(LTMotion.list) { proxy.scrollTo("bottom", anchor: .bottom) } }
            }
        }
    }

    /// 会話の 頭:大きな 顔 ・ 名前 ・ @ID ・ 7日の 1行 ・「プロフィールを見る」。
    /// 0件で 字を 打って いる 間は 顔 ・ 名前 ・ @ID だけ(キーボードの 上に あいさつを のこす)
    private func hero(compact: Bool) -> some View {
        VStack(spacing: 0) {
            LTAvatar(name: friendName, id: friendID, image: avatar, size: DirectMessageRules.heroAvatar)
                .accessibilityHidden(true)
            Text(friendName).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
            if let handle {
                Text(handle).font(LTFont.ui(15, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
                    .padding(.top, 2)
            }
            if !compact {
                // F-Z-05:文字列表から。SE で 入らない 時は 短い 行(「…」に しない)。友だちの 数は 出さない
                ViewThatFits(in: .horizontal) {
                    Text(LTCopy.friendDmStarted).lineLimit(1).fixedSize()
                    Text(LTCopy.friendDmStartedShort).lineLimit(1).fixedSize()
                    Text(LTCopy.friendDmStarted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                .padding(.top, 10)
                .transition(.opacity)
                Button(action: openProfile) {
                    Text(LTCopy.s57FriendsMenuProfile).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .padding(.horizontal, 22)
                        .frame(minHeight: LTSpacing.minTap)
                        .background(LTColor.surface3, in: Capsule())
                        .overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.lt(.button))
                .accessibilityIdentifier("dm.viewProfile")
                .padding(.top, 18)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dm.hero")
    }

    /// 0件の 時の あいさつ:題 + ×(閉じる ・ 次から 出さない)+「やっほー」(押すと その 字を 送る)
    private var hello: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(LTCopy.dmHelloTitle(name: friendName)).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Button(action: dismissHello) {
                    Image(systemName: "xmark").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                        .frame(width: LTSpacing.minTap, height: LTSpacing.minTap).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.icon))
                .accessibilityLabel(LTCopy.actionClose)
                .accessibilityIdentifier("dm.hello.close")
            }
            Button(action: sendHello) {
                HStack(spacing: 8) {
                    PopSticker(shape: .heart, color: PopColor.pink, size: 22, tilt: -8)     // かざりは これ 1つ(顔 なし)
                    Text(LTCopy.dmHelloChip).font(LTFont.ui(17, weight: .heavy))
                }
                .foregroundStyle(ChatKit.mineInk)
                .padding(.leading, 14).padding(.trailing, 18)
                .frame(minHeight: 48)
                .background(ChatKit.mineFace, in: ChatKit.shape(mine: true, first: true, last: true))
                .contentShape(Rectangle())
            }
            .buttonStyle(.lt(.button, haptic: nil))     // 触感は 送れた 時に 1回(.sent)
            .disabled(sending)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LTCopy.dmHelloSendA11y(message: LTCopy.dmHelloChip))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("dm.hello.send")
        }
        .padding(.leading, 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dm.hello")
    }

    @ViewBuilder private func row(_ item: TripChatRules.Item) -> some View {
        switch item {
        case .day(_, let number, let date): ChatDayDivider(day: number, date: date)
        case .time(_, let text): ChatTimeLine(text: text)
        case .system(let m): ChatSystemLine(text: m.text)
        case .bubble(let m, let first, let last, let mine):
            // 相手は 1人 なので 顔と 名前は 出さない(上の バーに ある)
            ChatMessageRow(mine: mine, first: first, last: last, showsFace: false) {
                bubble(m, mine: mine, first: first, last: last)
                    // 段階91:長押し =［送信を取り消す］(自分の 1通)・［コピー］(字)。取り消すと ちぢんで 消え、「取り消しました」の 行に なる
                    .scaleEffect(unsending.contains(m.id) && !reduceMotion ? 0.6 : 1)
                    .opacity(unsending.contains(m.id) ? 0 : 1)
                    .contextMenu {
                        if m.kind == .text, !m.text.isEmpty {
                            Button(LTCopy.s91DmCopy, systemImage: "doc.on.doc") { UIPasteboard.general.string = m.text }
                        }
                        if mine, !DirectMessages.isLocal(m.id) {
                            Button(LTCopy.s91DmUnsend, systemImage: "arrow.uturn.backward", role: .destructive) { unsend(m.id) }
                        }
                    }
            }
        }
    }

    @ViewBuilder private func bubble(_ m: ChatMessage, mine: Bool, first: Bool, last: Bool) -> some View {
        if m.kind == .photo, let dm = messages.first(where: { $0.id == m.id }), let post = dm.post {
            ChatPostBubbleV91(post: post, mine: mine) { img in focused = false; viewing = ViewedPhoto(id: m.id, image: img) }     // 段階91:送られた 投稿
        } else if m.kind == .photo, let dm = messages.first(where: { $0.id == m.id }) {
            photoBubble(dm, mine: mine, first: first, last: last)
        } else {
            ChatTextBubble(text: m.text, mine: mine, first: first, last: last)
        }
    }

    /// 段階91:送信取り消し。ちぢんで 消える(soft)→ サーバー → 「取り消しました」の 行。取り消せなければ もどす
    private func unsend(_ id: String) {
        Haptics.play(.soft)
        withAnimation(.easeIn(duration: 0.22)) { _ = unsending.insert(id) }
        Task { @MainActor in
            let ok = injected != nil ? true : await DirectMessages.unsend(id)
            try? await Task.sleep(for: .milliseconds(220))
            if ok, let m = messages.first(where: { $0.id == id }) {
                messages = DirectMessages.merge(messages, [m.unsentCopy()])
            } else if !ok {
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s91DmUnsendFailed, kind: .error)
            }
            withAnimation(.easeOut(duration: 0.2)) { _ = unsending.remove(id) }
        }
    }

    /// 段階82:写真の 吹き出し(送って いる 間は 輪 ・ 送れなければ もう一度 ・ 押すと 全画面)
    private func photoBubble(_ m: DirectMessages.Message, mine: Bool, first: Bool, last: Bool) -> some View {
        let up = uploads[m.id]
        let state: ChatImageState = up.map { $0.failed ? .failed : .uploading($0.progress) } ?? .shown
        let img = photos[m.id] ?? FeedImageCache.memory(DirectMessageImagePrep.cacheKey(m.id))
        return ChatImageBubble(image: img, w: m.photo?.w ?? 0, h: m.photo?.h ?? 0, mine: mine, first: first, last: last, state: state,
                               onOpen: { if let img { focused = false; viewing = ViewedPhoto(id: m.id, image: img) } },
                               onRetry: { upload(m.id) })
            .task(id: m.id) {
                guard photos[m.id] == nil, !DirectMessages.isLocal(m.id), let got = await DirectMessages.loadImage(m) else { return }
                photos[m.id] = got
            }
    }

    /// 新しい 分だけ 読む(はじめは 7日分)。7日 すぎた 物は 落とす ・ 読んだ 印を つける ・ 友だちで なくなったら 閉じる
    private func reload() async {
        switch await DirectMessages.fetch(with: friendID, after: DirectMessages.cursor(messages)) {
        case .messages(let new):
            let merged = DirectMessages.merge(messages, new)
            if merged != messages { messages = merged }
            loaded = true
            DirectMessageInbox.shared.markRead(friendID, stamp: DirectMessages.cursor(messages))
        case .gone: close(gone: true)
        case .failed: messages = DirectMessages.merge(messages, [])      // 電波が ない 間も 7日 すぎた 物は 消す
        }
    }

    /// 友だちで なくなった(相手が やめた ・ ブロック):知らせて 閉じる(会話は サーバーで もう 消えて いる)
    private func close(gone: Bool) {
        guard gone else { dismiss(); return }
        DirectMessageInbox.shared.forget(friendID)
        Haptics.play(.warn)
        LTToastAction.home(LTCopy.s81DmGone, kind: .error)
        dismiss()
    }

    private func openProfile() {
        if fromProfile { focused = false; dismiss(); return }        // プロフィールから 来た 時は もどる(重ねない)
        // 手元の 名前 ・ 顔を 先に 入れて おく(読みこみ中も 名前が 出る ・ Friends の 行と 同じ)
        if person == nil { PeopleStoreV147.shared.upsert(PersonV147(id: friendID, name: friendName, avatar: friendAvatar, relation: .friend)) }
        focused = false
        profileID = friendID
    }

    private func dismissHello() {
        helloDismissed = true
        DirectMessageRules.setHelloDismissed(friendID)
    }

    /// 「やっほー」:下書きに 入れて ふつうに 送る(送れなければ 下書きに のこり、知らせ + もう一度)
    private func sendHello() {
        guard !sending, DirectMessages.clean(draft) == nil else { return }
        draft = LTCopy.dmHelloChip
        send()
    }

    /// 段階51:送れて から 下書きを 消す。送れなかった 時は 下書きを のこし、知らせ(もう一度)を 出す(だまって 消さない)。
    /// 段階81:もう一度 は 同じ 印で 送る(前の 1通が じつは 届いて いても 2通に ならない)
    private func send() {
        guard !sending, let text = DirectMessages.clean(draft) else { return }
        let clientID = DirectMessageRules.clientID(for: text, pending: pending)
        pending = (text, clientID)
        sending = true
        Task { @MainActor in
            let result: DirectMessages.Sent = injected != nil ? debugSent(text) : await DirectMessages.send(text, to: friendID, clientID: clientID)   // 見本は 送らない
            sending = false
            let m: DirectMessages.Message? = if case .sent(let m) = result { m } else { nil }
            draft = DirectMessages.draftAfterSend(current: draft, sent: text, delivered: m != nil)
            switch result {
            case .sent(let m):
                pending = nil
                LTHaptics.play(.sent)
                messages = DirectMessages.merge(messages, [m])
                DirectMessageInbox.shared.markRead(friendID, stamp: m.stamp)
            case .gone:
                close(gone: true)
            case .limited:
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s81DmLimited, kind: .error)
            case .rejected, .failed:
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s51DmSendFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry) { send() })
            }
        }
    }

    // MARK: 段階82:写真

    struct PhotoUpload {
        let clientID: String
        let prepared: DirectMessageImagePrep.Prepared
        var progress: Double = 0
        var failed = false
    }
    struct ViewedPhoto: Identifiable { let id: String; let image: UIImage }

    /// えらんだ 写真 → 縮めて Exif を 取る → 手元に 1通 出して 送る
    private func pickPhoto(_ data: Data) {
        Task { @MainActor in
            guard let p = await Task.detached(priority: .userInitiated, operation: { DirectMessageImagePrep.prepare(data) }).value else {
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s82ChatPhotoRejected, kind: .error)
                return
            }
            let clientID = DirectMessages.newClientID()
            let local = DirectMessages.Message(id: DirectMessages.localID(clientID), senderID: me ?? DirectMessages.selfID, text: "", createdAt: Date(),
                                               photo: .init(url: nil, w: p.w, h: p.h))
            photos[local.id] = await Task.detached(priority: .userInitiated, operation: { FeedImageCache.decode(p.jpeg, maxPixel: 1440) }).value
            uploads[local.id] = PhotoUpload(clientID: clientID, prepared: p)
            messages = DirectMessages.merge(messages, [local])
            upload(local.id)
        }
    }

    /// 写真を 送る(もう一度 も ここ ・ 同じ 印 = 2枚に ならない)
    private func upload(_ localID: String) {
        guard var u = uploads[localID] else { return }
        u.failed = false; u.progress = 0
        uploads[localID] = u
        let job = u
        Task { @MainActor in
            let result: DirectMessages.Sent = injected != nil ? debugSentPhoto(job) : await DirectMessages.sendImage(job.prepared, to: friendID, clientID: job.clientID) { p in
                uploads[localID]?.progress = p
            }
            switch result {
            case .sent(let m):
                uploads[localID] = nil
                if let img = photos.removeValue(forKey: localID) { photos[m.id] = img }
                messages = DirectMessages.merge(messages.filter { $0.id != localID }, [m])
                DirectMessageInbox.shared.markRead(friendID, stamp: m.stamp)
                LTHaptics.play(.sent)
            case .gone:
                close(gone: true)
            case .rejected:                                     // この 写真は 送れない(もう一度 しても 同じ)→ 手元の 1通を 消す
                uploads[localID] = nil; photos[localID] = nil
                messages.removeAll { $0.id == localID }
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s82ChatPhotoRejected, kind: .error)
            case .limited:
                uploads[localID]?.failed = true
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s81DmLimited, kind: .error)
            case .failed:
                uploads[localID]?.failed = true
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s82ChatPhotoFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry) { upload(localID) })
            }
        }
    }

    // MARK: 見本(DEBUG だけ 中身が ある)

    /// 見本の 送る 結果。`-debugChatSendOK YES` = 送れた(UI テスト)・ それ 以外は 送れない(下書きに のこる)
    /// 見本の 時刻:見本の 最後の 1通より あと(時計を 止めた UI テストでも 下に ならぶ)
    private var debugNow: Date { max(Date(), (messages.map(\.createdAt).max() ?? .distantPast).addingTimeInterval(60)) }
    private func debugSent(_ text: String) -> DirectMessages.Sent {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugChatSendOK") {
            return .sent(.init(id: "dbg-" + UUID().uuidString, senderID: DirectMessages.selfID, text: text, createdAt: debugNow))
        }
        #endif
        return .failed
    }
    private func debugSentPhoto(_ u: PhotoUpload) -> DirectMessages.Sent {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugChatSendOK") {
            return .sent(.init(id: "dbg-" + u.clientID, senderID: DirectMessages.selfID, text: "", createdAt: debugNow, photo: .init(url: nil, w: u.prepared.w, h: u.prepared.h)))
        }
        #endif
        return .failed
    }
    /// 見本の 写真(`-debugChatPhotos YES`):送った 1枚 ・ 送って いる 1枚 ・ 送れなかった 1枚 ・ 届いた 1枚
    private func debugPhotos() {
        #if DEBUG
        guard ["debugChatPhotos", "debugChatPost", "debugChatUnsent"].contains(where: { UserDefaults.standard.bool(forKey: $0) }) else { return }
        let now = debugNow.addingTimeInterval(600)
        func add(_ id: String, _ key: String, mine: Bool, ago: Double, upload: PhotoUpload? = nil) {
            guard let img = SampleData.iconSample(key), let data = img.jpegData(compressionQuality: 0.7) else { return }
            let w = Int(img.size.width * img.scale), h = Int(img.size.height * img.scale)
            messages = DirectMessages.merge(messages, [.init(id: id, senderID: mine ? DirectMessages.selfID : friendID, text: "", createdAt: now.addingTimeInterval(-ago), photo: .init(url: nil, w: w, h: h))])
            photos[id] = img
            if var u = upload { u = PhotoUpload(clientID: u.clientID, prepared: .init(jpeg: data, w: w, h: h), progress: u.progress, failed: u.failed); uploads[id] = u }
        }
        if UserDefaults.standard.bool(forKey: "debugChatUnsent") {   // 段階91:取り消した 1通(相手 ・ 自分)
            messages = DirectMessages.merge(messages, [
                .init(id: "dbg-uns-1", senderID: friendID, text: "", createdAt: now.addingTimeInterval(-500), unsent: true),
                .init(id: "dbg-uns-2", senderID: DirectMessages.selfID, text: "まちがえて送った", createdAt: now.addingTimeInterval(-420)),
                .init(id: "dbg-uns-3", senderID: DirectMessages.selfID, text: "", createdAt: now.addingTimeInterval(-400), unsent: true),
            ])
            return
        }
        if UserDefaults.standard.bool(forKey: "debugChatPost") {     // 段階91:送られた 投稿(見られる 1通 ・ 見られない 1通)
            messages = DirectMessages.merge(messages, [
                .init(id: "dbg-post-1", senderID: friendID, text: "", createdAt: now.addingTimeInterval(-500), post: .init(shotId: "r1", ownerUid: "rena", ownerName: "れな", url: "sample:a", kind: "photo")),
                .init(id: "dbg-post-2", senderID: DirectMessages.selfID, text: "", createdAt: now.addingTimeInterval(-400), post: .init(shotId: "x1", unavailable: true)),
            ])
            return
        }
        add("dbg-photo-1", "e", mine: false, ago: 300)
        add("dbg-photo-2", "a", mine: true, ago: 120)
        add(DirectMessages.localID("dbg-up-1"), "b", mine: true, ago: 60, upload: .init(clientID: "dbg-up-1", prepared: .init(jpeg: Data(), w: 0, h: 0), progress: 0.55))
        add(DirectMessages.localID("dbg-up-2"), "c", mine: true, ago: 30, upload: .init(clientID: "dbg-up-2", prepared: .init(jpeg: Data(), w: 0, h: 0), failed: true))
        #endif
    }

    /// 段階81:ブロックは 1か所(BlockActionS50:API モードは サーバー)。サーバーが 2人の DM を 消す ので 閉じる
    private func block() {
        Task { @MainActor in
            if await BlockActionS50.block(uid: friendID, name: friendName, modelContext: modelContext) {
                DirectMessageInbox.shared.forget(friendID)
                Haptics.play(.warn)
                dismiss()
            } else {
                toastCenter.show(LTCopy.s51DmBlockFailed, kind: .error)
            }
        }
    }
}

/// 1対1 の 発言を ChatKit の 並べ方に わたす(画面を 持たない ・ テストする)
enum DirectMessageRules {
    /// 部屋の 印(1対1 は グループで ない ので 決まった 値)
    static let roomID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    /// 上の バーの 高さ(もどる ・ 相手の カプセル ・「…」が そろう)
    static let barHeight: CGFloat = 44
    /// 会話の 頭の 顔
    static let heroAvatar: CGFloat = 104
    /// 新しい 分を 読む 間(秒)。押し通知が 来ない 時も 遅れは これ まで
    static let pollSeconds: Double = 5

    /// 段階81:送る 1通の 印。送れなかった 文と 同じ 文を 送り直す 時は 前の 印(2通に ならない)・ 文を 変えたら 新しい 印
    static func clientID(for text: String, pending: (text: String, clientID: String)?, make: () -> String = DirectMessages.newClientID) -> String {
        if let pending, pending.text == text { return pending.clientID }
        return make()
    }

    static func chatMessages(_ list: [DirectMessages.Message], friendName: String = "") -> [ChatMessage] {
        DirectMessages.ordered(list).map {
            // 段階91:取り消した 1通は 灰色の 行(自分 =「送信を取り消しました」・ 相手 =「◯◯が送信を取り消しました」)
            $0.unsent ? ChatMessage(id: $0.id, groupID: roomID, senderId: $0.senderID, kind: .system,
                                    text: $0.senderID == DirectMessages.selfID ? LTCopy.s91DmUnsentMe : LTCopy.s91DmUnsentThem(name: friendName.isEmpty ? LTCopy.wordFriend : friendName),
                                    sentAt: $0.createdAt, expiresAt: $0.createdAt.addingTimeInterval(DirectMessages.lifetime)) :
            ChatMessage(id: $0.id, groupID: roomID, senderId: $0.senderID, kind: $0.photo == nil && $0.post == nil ? .text : .photo, text: $0.text,
                        sentAt: $0.createdAt, expiresAt: $0.createdAt.addingTimeInterval(DirectMessages.lifetime))
        }
    }

    /// @ID の 出し方(空 = 出さない ・ @ は 1つ)
    static func handleText(_ raw: String?) -> String? {
        guard let h = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !h.isEmpty else { return nil }
        let bare = h.hasPrefix("@") ? String(h.dropFirst()) : h
        return bare.isEmpty ? nil : "@" + bare
    }

    /// あいさつを 出すか:読みこみ後 ・ まだ 0件 ・ 閉じて いない ・ 字を 打って いない
    static func showsHello(messages: Int, loaded: Bool, dismissed: Bool, draft: String) -> Bool {
        loaded && messages == 0 && !dismissed && DirectMessages.clean(draft) == nil
    }

    /// あいさつの × は 相手ごとに おぼえる(次に ひらいても 出さない)
    static func helloKey(_ friendID: String) -> String { "dm.hello.dismissed." + friendID }
    static func isHelloDismissed(_ friendID: String, defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: helloKey(friendID)) }
    static func setHelloDismissed(_ friendID: String, defaults: UserDefaults = .standard) { defaults.set(true, forKey: helloKey(friendID)) }
}
