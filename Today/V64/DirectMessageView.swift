import SwiftUI
import SwiftData

/// Friendとの 1対1 チャット(F07)。段階61(4-A):見た目は ChatKit(Trip の チャットと 同じ 黒い 地 ・ 吹き出し ・ 入力)。
/// 入口は 閉じた まま(`DirectMessages.isEnabled = false`)。7日で きえる メッセージの きまりは そのまま。5秒ごとに 読みなおす。
/// リアクション ・ 既読は 1対1 の サーバーの API が ない ので 出さない(DM を もどす 時に いっしょに 作る)。
struct DirectMessageView: View {
    let friendID: String
    let friendName: String
    var friendAvatar: UIImage? = nil
    /// DEBUG:見本の メッセージ(本番は nil ・ CloudKit から)・ 見本の 自分
    var injected: [DirectMessages.Message]? = nil
    var debugMe: String? = nil

    @State private var messages: [DirectMessages.Message] = []
    @State private var draft = ""
    /// 段階51:送って いる 間は 2回 送らない
    @State private var sending = false
    @State private var reporting = false
    @State private var confirmingBlock = false
    @State private var toastCenter = LTToastCenter()
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var me: String? { debugMe ?? DirectMessages.me }
    /// ChatKit の 並べ方(区切り ・ 15分の 時刻 ・ かたまり)に わたす 形
    private var chat: [ChatMessage] { DirectMessageRules.chatMessages(messages) }
    private var items: [TripChatRules.Item] { TripChatRules.items(chat, me: me, tripStart: nil) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ChatOfflineBar()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // F-Z-05:文字列表から。SE で 入らない 時は 短い 行(「…」に しない)
                        ViewThatFits(in: .horizontal) {
                            Text(LTCopy.friendDmStarted).lineLimit(1).fixedSize()
                            Text(LTCopy.friendDmStartedShort).lineLimit(1).fixedSize()
                            Text(LTCopy.friendDmStarted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        ForEach(items) { item in row(item).transition(ChatKit.insertion(reduceMotion: reduceMotion)) }
                        Color.clear.frame(height: 12).id("bottom")
                    }
                    .padding(.horizontal, 12)
                    .animation(ChatKit.motion(reduceMotion: reduceMotion), value: items.count)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .lgScrollEdgeSoft()
                .onChange(of: messages.count) { _, _ in withAnimation(LTMotion.list) { proxy.scrollTo("bottom", anchor: .bottom) } }
            }
        }
        .background(ChatKit.background.ignoresSafeArea())
        .chatBottomBar {
            // 段階51:押せる 所は 44pt(見た目の 丸は 34)・送って いる 間は 回る(ChatInputBar の 送る ボタン)
            ChatInputBar(text: $draft, focused: $focused, canSend: DirectMessages.clean(draft) != nil, sending: sending, onSend: send)
        }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .ltToastHost(.underBar, center: toastCenter)            // 段階51:送れなかった 時の 知らせ(共通の 部品)
        .sheet(isPresented: $reporting) { ReportSheet(targetType: .user, targetID: friendID) }
        .confirmationDialog(LTCopy.s51DmBlockTitle(name: friendName), isPresented: $confirmingBlock, titleVisibility: .visible) {
            Button(LTCopy.s51DmBlock, role: .destructive) { block() }
            Button(LTCopy.s51DmCancel, role: .cancel) {}
        }
        .task {
            if let injected { messages = injected; return }
            while !Task.isCancelled { messages = await DirectMessages.fetch(with: friendID); try? await Task.sleep(for: .seconds(5)) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            LTBackButton(style: .glass) { dismiss() }
                .accessibilityIdentifier("chat.back")
            LTAvatar(name: friendName, id: friendID, image: friendAvatar, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(friendName).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(LTCopy.s61DmSub).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
            }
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
            Image(systemName: "ellipsis").font(LTFont.fixed(LTCircleButton.iconSize(LTCircleButton.defaultSize), weight: .bold)).foregroundStyle(LTColor.ink)
                .frame(width: LTCircleButton.defaultSize, height: LTCircleButton.defaultSize)
                .ltGlass(in: Circle(), interactive: true)
                .frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).contentShape(Circle())
        }
        .accessibilityLabel(LTCopy.s51DmMenuA11y)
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

    static func chatMessages(_ list: [DirectMessages.Message]) -> [ChatMessage] {
        DirectMessages.ordered(list).map {
            ChatMessage(id: $0.id, groupID: roomID, senderId: $0.senderID, kind: .text, text: $0.text,
                        sentAt: $0.createdAt, expiresAt: $0.createdAt.addingTimeInterval(DirectMessages.lifetime))
        }
    }
}
