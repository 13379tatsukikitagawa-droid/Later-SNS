import SwiftUI
import SwiftData

/// Friendとの 1対1 チャット(F07)。段階61(4-A):吹き出しは ChatKit(Trip の チャットと 同じ 黒い 地 ・ 吹き出し)。
/// 形(BeReal の 1対1 に ならう):上は もどる ・ 相手の カプセル(顔 ・ 名前 ・ @ID → プロフィール)・「…」(通報 ・ ブロック)。
/// 会話の 頭に 相手の 大きな 顔 ・ 名前 ・ @ID ・ 7日の 1行 ・「プロフィールを見る」(数は 出さない)。
/// まだ 何も ない 時は 下に「あいさつしよう」と「やっほー」(押すと その 字を 送る ・ × で 閉じる)。
/// 入力は 暗い カプセル + 右に 大きな 丸い 送る(`ChatInputStyle.roundSend`)。送れるのは 字 だけ(写真 ・ ステッカーは 1対1 の 仕組みに ない)。
/// 入口は 閉じた まま(`DirectMessages.isEnabled = false`)。7日で きえる メッセージの きまりは そのまま。5秒ごとに 読みなおす。
/// リアクション ・ 既読は 1対1 の サーバーの API が ない ので 出さない(DM を もどす 時に いっしょに 作る)。
struct DirectMessageView: View {
    let friendID: String
    let friendName: String
    var friendAvatar: UIImage? = nil
    /// @ID(@ なし)。nil なら 人の 置き場(PeopleStoreV147)に ある 時だけ 出す
    var friendHandle: String? = nil
    /// DEBUG:見本の メッセージ(本番は nil ・ CloudKit から)・ 見本の 自分
    var injected: [DirectMessages.Message]? = nil
    var debugMe: String? = nil

    @State private var messages: [DirectMessages.Message] = []
    /// 1回目の 読みこみが 終わった(それまで あいさつを 出さない ・ ちらつかない)
    @State private var loaded = false
    @State private var draft = ""
    /// 段階51:送って いる 間は 2回 送らない
    @State private var sending = false
    @State private var reporting = false
    @State private var confirmingBlock = false
    @State private var helloDismissed = false
    @State private var profileID: String?
    @State private var toastCenter = LTToastCenter()
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var me: String? { debugMe ?? DirectMessages.me }
    /// ChatKit の 並べ方(区切り ・ 15分の 時刻 ・ かたまり)に わたす 形
    private var chat: [ChatMessage] { DirectMessageRules.chatMessages(messages) }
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
            ChatInputBar(text: $draft, focused: $focused, canSend: DirectMessages.clean(draft) != nil, sending: sending, onSend: send)
                .environment(\.chatInputStyle, .roundSend)
        }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .ltToastHost(.underBar, center: toastCenter)            // 段階51:送れなかった 時の 知らせ(共通の 部品)
        .sheet(isPresented: $reporting) { ReportSheet(targetType: .user, targetID: friendID) }
        .confirmationDialog(LTCopy.s51DmBlockTitle(name: friendName), isPresented: $confirmingBlock, titleVisibility: .visible) {
            Button(LTCopy.s51DmBlock, role: .destructive) { block() }
            Button(LTCopy.s51DmCancel, role: .cancel) {}
        }
        .friendProfileCoverV147(id: $profileID)                 // カプセル ・「プロフィールを見る」→ その 人の プロフィール(全画面)
        .onAppear { helloDismissed = DirectMessageRules.isHelloDismissed(friendID) }
        .task {
            if let injected { messages = injected; loaded = true; return }
            while !Task.isCancelled {
                messages = await DirectMessages.fetch(with: friendID)
                loaded = true
                try? await Task.sleep(for: .seconds(5))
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
                ChatTextBubble(text: m.text, mine: mine, first: first, last: last)
            }
        }
    }

    private func openProfile() {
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

    /// 段階51:送れて から 下書きを 消す。送れなかった 時は 下書きを のこし、知らせ(もう一度)を 出す(だまって 消さない)
    private func send() {
        guard !sending, let text = DirectMessages.clean(draft) else { return }
        sending = true
        Task { @MainActor in
            let m = await DirectMessages.send(text, to: friendID)
            sending = false
            draft = DirectMessages.draftAfterSend(current: draft, sent: text, delivered: m != nil)
            if let m {
                LTHaptics.play(.sent)
                messages.append(m)
            } else {
                Haptics.play(.warn)
                toastCenter.show(LTCopy.s51DmSendFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry) { send() })
            }
        }
    }

    private func block() {
        Task { @MainActor in
            do {
                _ = try await ModerationService.blockUser(cloudKitUserRecordName: friendID, displayName: friendName, modelContext: modelContext)
                Haptics.play(.warn)
                dismiss()
            } catch {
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

    static func chatMessages(_ list: [DirectMessages.Message]) -> [ChatMessage] {
        DirectMessages.ordered(list).map {
            ChatMessage(id: $0.id, groupID: roomID, senderId: $0.senderID, kind: .text, text: $0.text,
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
