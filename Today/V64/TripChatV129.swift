import SwiftUI
import SwiftData
import UIKit

// P57 B(v129 2章):Trip の チャット(本当に 送れる)。
// 字 ・ よく使う ことば ・ ステッカー(8つ)・ ひらいた 写真 だけ。
// 段階61(4-A):見た目は ChatKit(案 A + B の 2つ)。区切りの「Day N」・ 15分 あいた 所の 時刻 ・ 既読は 自分の 最後の 下に 1行 ・
//   長押しで ステッカーの リアクション(今 ある GroupChatSticker に 保存 ・ スキーマは 変えない)・ 写真は チェキ + Trip 色の テープ。
// データは 今ある GroupChatStore / GroupChatMessage(Trip の 共有ゾーン)。入力中 ・ 自動の 返事は 作らない。

struct TripChatV129View: View {
    let group: LaterGroup
    let onClose: () -> Void
    /// はじめから この 写真への 返信に する
    var initialReply: LaterPhoto? = nil
    /// 既読の 1行の 人(自分の メッセージ より 後に 読んだ 人)。`TripReadStore` に つなぐ
    var readers: (ChatMessage) -> [String] = { TripReadStore.shared.readers(of: $0) }
    /// DEBUG:見本の メッセージ ・ リアクション を 出す
    var debugMessages: [ChatMessage]? = nil
    var debugMe: String? = nil
    var debugTray: String? = nil
    var debugReactions: [ChatSticker] = []
    var debugOffline = false
    /// DEBUG:長押しの 形を はじめから 出す(メッセージの id)
    var debugFocus: String? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var blockedUsers: [BlockedUser]

    @State private var store = GroupChatStore.shared
    @State private var draft = ""
    @FocusState private var focused: Bool
    @State private var tray: Tray?
    @State private var replyPhoto: LaterPhoto?
    @State private var focus: ChatMessage?
    @State private var reporting: ChatMessage?
    @State private var blocking: ChatMessage?
    @State private var toastCenter = LTToastCenter()     // F-G-08:知らせは 1つの 部品
    @State private var now = Date()
    @State private var localReactions: [ChatSticker]?

    private enum Tray { case photos, stickers }

    private var me: String? { debugMe ?? CloudKitManager.current?.currentUserRecordName }
    private var blocked: Set<String> { Set(blockedUsers.map(\.blockedCloudKitUserRecordName)) }
    private var tint: Color { PopColor.trip(group.tripColor >= 0 ? group.tripColor : 1) }
    private var messages: [ChatMessage] { debugMessages ?? store.visible(group.id, blocked: blocked, now: now) }
    private var items: [TripChatRules.Item] { TripChatRules.items(messages, me: me, tripStart: group.tripStart ?? group.creationDate) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ChatOfflineBar(force: debugOffline)
            if items.isEmpty { emptyList } else { list }
        }
        .background(ChatKit.background.ignoresSafeArea())
        .chatBottomBar {
            // 長押しの 間は 入力を かくす(iOS 26 の バーは 重ねた 暗い 面の 上に 出る ため)
            inputArea.opacity(focus == nil ? 1 : 0).allowsHitTesting(focus == nil)
        }
        .overlayPreferenceValue(ChatFocusAnchorKey.self) { source in
            if let focus {
                focusOverlay(focus, source: source)
            }
        }
        .animation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion), value: focus?.id)
        .overlay(alignment: .top) {
            // 置き場所:上の 見出しの すぐ 下に 重ねる(下の 入力欄に かけない)
            if let item = toastCenter.item {
                LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                    .padding(.top, LTCircleButton.hitSize + LTSpacing.l).padding(.horizontal, LTSpacing.gutter).id(item.id)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion), value: toastCenter.item?.id)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onAppear {
            if let debugTray { tray = debugTray == "stickers" ? .stickers : .photos }
            if let debugMessages { localReactions = debugReactions; focus = debugMessages.first { $0.id == debugFocus }; return }
            store.openRoom = group.id
            store.markSeen(group.id)
            readNow()
            if let initialReply { replyPhoto = initialReply; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focused = true } }
        }
        .onDisappear {
            if store.openRoom == group.id { store.openRoom = nil }
            store.markSeen(group.id)
            if debugMessages == nil { TripReadStore.shared.markRead(group: group, flush: true) }
        }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(30)); now = Date() } }
        .confirmationDialog("通報する理由", isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } }), titleVisibility: .visible) {
            ForEach(ChatReport.Reason.allCases) { reason in Button(reason.rawValue) { if let m = reporting { report(m, reason: reason) } } }
            Button(LTCopy.s51DmCancel, role: .cancel) { reporting = nil }
        }
        .alert(blocking.map { "\(name(of: $0.senderId))をブロックする?" } ?? "", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
            Button(LTCopy.s51DmBlock, role: .destructive) { if let m = blocking { block(m) } }
            Button(LTCopy.s51DmCancel, role: .cancel) { blocking = nil }
        } message: { Text("その人のメッセージと写真が、あなたに見えなくなります。相手には知らせません。") }
    }

    // MARK: 上(もどる ・ Trip の 名前 ・ メンバー)

    /// 部屋と 同じ 形「2日目 / 3日間」
    private var dayText: String {
        let cal = Calendar.current
        let start = cal.startOfDay(for: group.tripStart ?? group.creationDate)
        let n = max(1, (cal.dateComponents([.day], from: start, to: cal.startOfDay(for: now)).day ?? 0) + 1)
        let total = group.tripEnd.map { max(n, (cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0)).day ?? 0) + 1) }
        return total.map { String(localized: "\(n)日目 / \($0)日間") } ?? String(localized: "\(n)日目")
    }

    private var header: some View {
        HStack(spacing: 10) {
            LTBackButton(style: .glass) { focused = false; onClose() }
                .accessibilityIdentifier("chat.back")
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    Circle().fill(tint).frame(width: 7, height: 7).accessibilityHidden(true)
                    Text("\(group.members.count)人・\(dayText)").font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            HStack(spacing: -8) {
                ForEach(Array(group.members.prefix(4).enumerated()), id: \.offset) { _, m in
                    avatar(for: m.cloudKitUserRecordName ?? "local_\(m.id.uuidString)", size: 28)
                        .overlay(Circle().strokeBorder(ChatKit.background, lineWidth: 2))
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.leading, 8).padding(.trailing, LTSpacing.gutter).padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.header")
    }

    // MARK: 一覧

    /// 0件:点線の 枠 + 1行(下の よく使う ことばに つなぐ)
    private var emptyList: some View {
        VStack {
            Spacer(minLength: 0)
            LTEmpty(text: LTCopy.s61ChatEmpty, systemImage: "bubble.left.and.bubble.right")
                .padding(.horizontal, LTSpacing.gutter)
                .accessibilityIdentifier("chat.empty")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { focused = false }
    }

    private var list: some View {
        let readID = TripChatRules.readLineMessageID(messages, me: me)
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in row(item, readID: readID).transition(ChatKit.insertion(reduceMotion: reduceMotion)) }
                    Color.clear.frame(height: 12).id("bottom")
                }
                .padding(.horizontal, 12)
                .animation(ChatKit.motion(reduceMotion: reduceMotion), value: items.count)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .lgScrollEdgeSoft()
            .accessibilityIdentifier("chat.list")
            .onChange(of: items.count) { _, _ in withAnimation(LTMotion.list) { reader.scrollTo("bottom", anchor: .bottom) }; store.markSeen(group.id); readNow() }
            .onChange(of: focused) { _, f in if f { withAnimation(LTMotion.list) { reader.scrollTo("bottom", anchor: .bottom) } } }
            .onChange(of: tray) { _, _ in DispatchQueue.main.async { withAnimation(LTMotion.list) { reader.scrollTo("bottom", anchor: .bottom) } } }
        }
    }

    @ViewBuilder private func row(_ item: TripChatRules.Item, readID: String?) -> some View {
        switch item {
        case .day(_, let number, let date):
            ChatDayDivider(day: number, date: date)
        case .time(_, let text):
            ChatTimeLine(text: text)
        case .system(let m):
            ChatSystemLine(text: m.text, systemImage: m.text.contains("撮") ? "camera" : "paperplane")
        case .bubble(let m, let first, let last, let mine):
            VStack(spacing: 0) {
                ChatMessageRow(mine: mine, first: first, last: last, name: name(of: m.senderId),
                               avatar: avatar(for: m.senderId, size: ChatKit.avatarSize),
                               reactions: reactions(on: m), onReactions: { openFocus(m) }, lifted: focus?.id == m.id) {
                    content(m, mine: mine, first: first, last: last)
                        .chatFocusSource(focus?.id == m.id)
                        .opacity(m.status == .sending ? 0.6 : 1)
                        .chatBubbleGestures(onDoubleTap: { if m.status == .sent { toggleReaction(ChatKit.doubleTapReaction, on: m) } },
                                            onLongPress: { openFocus(m) })
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(name(of: m.senderId))。\(preview(m))")
                        .accessibilityAction(named: LTCopy.s61ChatMenuA11y) { openFocus(m) }
                        .accessibilityIdentifier("chat.bubble.\(m.id)")
                }
                if mine, m.status != .sent {
                    ChatStatusLine(failed: m.status == .failed) { store.retry(m, group: group) }
                } else if m.id == readID {
                    let who = readers(m)
                    if !who.isEmpty { ChatReadLine(readers: who.map { .init(id: $0, name: name(of: $0), image: image(of: $0)) }) }
                }
            }
        }
    }

    @ViewBuilder private func content(_ m: ChatMessage, mine: Bool, first: Bool, last: Bool) -> some View {
        switch m.kind {
        case .sticker:
            ChatStickerView(id: m.stickerId ?? "")
        case .photo:
            if let p = photo(named: m.photoRecordName) {
                // 段階67:窓は 写真の 比(Trip カメラの 9:16 を 切らない ・ 3:4 は 今の まま 4:5)
                ChatPhotoAspectReaderS67(id: p.id, data: { p.imageData }) { aspect in
                    ChatPhotoCheki(caption: p.tags.first.map { "#\($0)" } ?? ChatKit.timeText(p.captureDate), tape: tint, aspect: aspect) {   // v143:トークの 写真は かたむけない(0°)
                        ChatPhotoThumb(photo: p, maxPixel: 420)
                    }
                }
            } else {
                ChatPhotoPlaceholder(mine: mine, first: first, last: last, messageID: m.id)
            }
        case .photoReply:
            ChatBubble(mine: mine, first: first, last: last) {
                VStack(alignment: .leading, spacing: 6) {
                    if let p = photo(named: m.photoRecordName) {
                        ChatPhotoAspectReaderS67(id: p.id, data: { p.imageData }) { aspect in   // 段階67:写真の 比(幅 120 ・ 4:5 なら 今の 150)
                            ChatPhotoThumb(photo: p).frame(width: 120, height: (120 / aspect).rounded()).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    if !m.text.isEmpty { Text(m.text).fixedSize(horizontal: false, vertical: true) }
                }
            }
        default:
            ChatTextBubble(text: m.text, mine: mine, first: first, last: last)
        }
    }

    // MARK: 長押し(浮く + 上に リアクション + 下に 操作)

    /// 長押しの 操作。段階61 レビュー:Trip の チャットに「送信を取り消す」は 置かない(決定2 に 無い ・ 送信中に 取り消すと 相手に のこる)。
    /// 自分の 物は コピー だけ、相手の 物は コピー ・ 通報 ・ ブロック
    private func actions(for m: ChatMessage) -> [ChatAction] {
        var actions: [ChatAction] = []
        if m.kind == .text || m.kind == .photoReply, !m.text.isEmpty {
            actions.append(ChatAction(title: LTCopy.s54ActionCopy, systemImage: "doc.on.doc") {
                UIPasteboard.general.string = m.text
                closeFocus()
                show(LTCopy.s54ActionCopied)
            })
        }
        if m.senderId != me, m.status != .failed {
            actions.append(ChatAction(title: LTCopy.s51DmReport, systemImage: "exclamationmark.bubble", destructive: true) { closeFocus(); reporting = m })
            actions.append(ChatAction(title: LTCopy.s51DmBlock, systemImage: "hand.raised", destructive: true) { closeFocus(); blocking = m })
        }
        return actions
    }

    /// 一覧の 中の かたまりの 位置(重ねでも 同じ 角の 形に する)
    private func joins(of m: ChatMessage) -> (first: Bool, last: Bool) {
        for item in items { if case .bubble(let x, let first, let last, _) = item, x.id == m.id { return (first, last) } }
        return (true, true)
    }

    private func focusOverlay(_ m: ChatMessage, source: Anchor<CGRect>?) -> some View {
        let mine = m.senderId == me
        let (first, last) = joins(of: m)
        return ChatFocusOverlay(mine: mine, showsReactions: m.status == .sent, selected: myReaction(on: m), actions: actions(for: m), source: source,
                                onPick: { id in toggleReaction(id, on: m); closeFocus() }, onDismiss: closeFocus) {
            content(m, mine: mine, first: first, last: last)
        }
        .zIndex(20)
    }

    private func openFocus(_ m: ChatMessage) {
        // リアクションも 操作も 無い(自分の 送信中の ステッカー など)なら ひらかない
        guard m.status == .sent || !actions(for: m).isEmpty else { return }
        focused = false
        LTHaptics.play(.peek)
        focus = m
    }

    private func closeFocus() { focus = nil }

    // MARK: リアクション(今 ある GroupChatSticker:1人 1メッセージに 1つ ・ 同じ 物で はがす)

    private var allReactions: [ChatSticker] { localReactions ?? (store.stickers[group.id] ?? []) }

    private func reactions(on m: ChatMessage) -> [ChatKit.Reaction] {
        ChatKit.reactions(allReactions.filter { $0.messageID == m.id && !blocked.contains($0.senderId) }.map(\.stickerId))
    }

    private func myReaction(on m: ChatMessage) -> String? {
        allReactions.first { $0.messageID == m.id && $0.senderId == me }?.stickerId
    }

    private func toggleReaction(_ id: String, on m: ChatMessage) {
        if localReactions != nil {     // DEBUG の 見本:手元 だけで つけ はがし
            let mine = localReactions?.first { $0.messageID == m.id && $0.senderId == me }
            localReactions?.removeAll { $0.messageID == m.id && $0.senderId == me }
            if mine?.stickerId != id { localReactions?.append(ChatSticker(id: "dbg_\(m.id)", groupID: group.id, messageID: m.id, senderId: me ?? "", stickerId: id)); LTHaptics.play(.react) }
            else { LTHaptics.play(.select) }
            return
        }
        // 段階61 レビュー:はれない(nil)・ 保存に 失敗 は 知らせる(だまって 捨てない ・ 画面は 前に もどる)
        guard let change = store.toggleSticker(id, on: m, group: group, onFailure: { reactionFailed(LTCopy.s61ChatReactionFailed) }) else {
            reactionFailed(LTCopy.s61ChatReactionUnavailable)
            return
        }
        LTHaptics.play(change == .added ? .react : .select)
    }

    private func reactionFailed(_ text: String) {
        LTHaptics.play(.warning)
        show(text, kind: .error)
    }

    // MARK: 下(返信 ・ よく使う ことば ・ トレイ ・ 入力)

    private var inputArea: some View {
        VStack(spacing: 6) {
            if let replyPhoto {
                HStack(spacing: 10) {
                    ChatPhotoThumb(photo: replyPhoto, maxPixel: 120).frame(width: 36, height: 44).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text(LTCopy.s61ChatReply).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                    Spacer()
                    LTCircleButton(systemImage: "xmark", label: LTCopy.s61ChatReplyCancel, size: 32) { self.replyPhoto = nil }
                }
                .padding(.horizontal, LTSpacing.gutter)
            }
            if draft.isEmpty && tray == nil { quickRow.transition(.opacity) }     // 長押しの 間も のこす(入力ごと うすく かくす ・ 一覧の 高さを 変えない = 元の 吹き出しが 動かない)
            switch tray {
            case .photos: photoTray.transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            case .stickers: stickerTray.transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            case nil: EmptyView()
            }
            ChatInputBar(text: $draft, focused: $focused, canSend: TripChatRules.canSendText(draft),
                         plus: ChatInputButton(systemImage: "plus", label: LTCopy.s61ChatPlusA11y, on: tray == .photos) { toggleTray(.photos) },
                         sticker: ChatInputButton(systemImage: "face.smiling", label: LTCopy.s61ChatStickerA11y, on: tray == .stickers) { toggleTray(.stickers) },
                         onSend: sendDraft)
                .onChange(of: draft) { _, v in if v.count > ChatRules.maxLength { draft = String(v.prefix(ChatRules.maxLength)) } }
        }
        .padding(.top, 6)
        .animation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion), value: tray)
        .animation(LTMotion.list, value: draft.isEmpty)
    }

    private func toggleTray(_ t: Tray) { focused = false; tray = (tray == t) ? nil : t }

    /// よく使う ことば(押すと すぐ 送る)。右の 端は ふわっと 消す(切れて 見えない ように)
    private var quickRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TripChatRules.quickPhrases, id: \.self) { p in
                    Button { send(.text, text: p) } label: { LTChip(p, style: .filter(selected: false)) }
                        .buttonStyle(.lt(.button, haptic: nil))
                }
            }
            .padding(.horizontal, LTSpacing.gutter)
        }
        .mask(HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 28) })
    }

    private var stickerTray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TripChatRules.stickers) { art in
                    Button { send(.sticker, stickerId: art.id) } label: { PopSticker(shape: art.shape, color: art.color, size: 52, tilt: art.tilt).frame(width: 66, height: 66) }
                        .buttonStyle(.lt(.icon, haptic: nil)).accessibilityLabel(art.label)
                }
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 4)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .padding(.horizontal, 12)
    }

    /// ひらいた 写真 だけ(きょうの 分は あした 9:00 から)
    private var photoTray: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(TripChatRules.photoNote).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.horizontal, 14).padding(.top, 10)
            let photos = TripChatRules.sendable(group.photos.filter { $0.ckRecordName != nil }, takenAt: \.captureDate, now: now)
            if photos.isEmpty {
                LTEmptyLine(text: String(localized: "まだひらいた写真はありません")).frame(maxWidth: .infinity, minHeight: 70)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(photos.prefix(40), id: \.id) { p in
                            Button { send(.photo, photo: p) } label: {
                                ChekiFrame(caption: "", captionSize: 10, tilt: 0) { ChatPhotoThumb(photo: p, maxPixel: 200) }
                                    .frame(width: 82).environment(\.dynamicTypeSize, .medium)
                            }
                            .buttonStyle(.lt(.card, haptic: nil)).accessibilityLabel("ひらいた写真を送る")
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .frame(height: 118)
            }
        }
        .padding(.bottom, 6)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .padding(.horizontal, 12)
    }

    // MARK: 送る

    private func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard TripChatRules.canSendText(text) else { return }
        if let refusal = ChatRules.check(text) { LayerHaptics.softDouble(); show(refusal); return }
        if let replyPhoto {
            LTHaptics.play(.sent)
            store.send(kind: .photoReply, text: text, photoRecordName: replyPhoto.ckRecordName, group: group)
            self.replyPhoto = nil
        } else {
            send(.text, text: text)
        }
        draft = ""
    }

    private func send(_ kind: ChatMessage.Kind, text: String = "", stickerId: String? = nil, photo: LaterPhoto? = nil) {
        if kind == .text, let refusal = ChatRules.check(text) { LayerHaptics.softDouble(); show(refusal); return }
        if kind == .photo {
            // きょうの 写真は 送れない(一覧に 出さない + ここでも 止める)
            guard let photo, TripChatRules.canSendPhoto(takenAt: photo.captureDate, now: Date()), photo.ckRecordName != nil else { show(String(localized: "きょうの写真は、あしたの9:00から送れます")); return }
            tray = nil
        }
        if kind == .sticker { tray = nil }
        LTHaptics.play(.sent)      // 触感は 送る たびに 1回
        store.send(kind: kind, text: text, stickerId: stickerId, photoRecordName: photo?.ckRecordName, group: group)
    }

    /// ひらいて いる 間 は 「ここまで 読んだ」を 進める(1秒に 1回 まで)
    private func readNow() {
        guard debugMessages == nil else { return }
        TripReadStore.shared.markRead(group: group, at: max(Date(), messages.last?.sentAt ?? .distantPast))
    }

    // MARK: 人

    private func person(_ senderId: String) -> UserProfile? {
        group.members.first { ($0.cloudKitUserRecordName ?? "local_\($0.id.uuidString)") == senderId }
    }
    private func name(of senderId: String) -> String { senderId == me ? String(localized: "あなた") : (person(senderId)?.name ?? String(localized: "だれか")) }
    private func image(of senderId: String) -> UIImage? {
        let data = person(senderId)?.profileImageData
        return V64Images.image(key: "tcf\(senderId)\(data?.count ?? 0)", data: data, maxPixel: 96)
    }
    private func avatar(for senderId: String, size: CGFloat) -> LTAvatar {
        LTAvatar(name: person(senderId)?.name ?? "", id: senderId, image: image(of: senderId), size: size)
    }
    private func photo(named name: String?) -> LaterPhoto? { name.flatMap { n in group.photos.first { $0.ckRecordName == n } } }

    private func preview(_ m: ChatMessage) -> String {
        switch m.kind {
        case .sticker: return ChatKit.artOrHash(m.stickerId ?? "").label
        case .photo: return LTCopy.s61ChatPhoto
        case .photoReply: return LTCopy.s61ChatPhoto + LTCopy.s54Sep + m.text
        default: return m.text
        }
    }

    // MARK: 通報 ・ ブロック

    private func show(_ s: String, kind: LTToastKind = .note) { toastCenter.show(s, kind: kind) }

    private func report(_ m: ChatMessage, reason: ChatReport.Reason) {
        reporting = nil
        store.hide(m.id)
        let copy = m.kind == .sticker ? "#" + (m.stickerId ?? "") : (m.kind == .photo ? String(localized: "(写真)") : m.text)
        Task {   // 成功は 返事の あと(DESIGN_SPEC 0.4 の 1)
            do {
                try await ChatReport.submit(messageID: m.id, senderId: m.senderId, groupName: group.name, reason: reason, textCopy: copy, reporter: me)
                show(String(localized: "通報しました。24時間以内に確認します"), kind: .success)
            } catch { show(String(localized: "通報を送れませんでした。電波のよい所でもう一度"), kind: .error) }
        }
    }

    private func block(_ m: ChatMessage) {
        blocking = nil
        Haptics.play(.thud)
        let target = m.senderId, displayName = name(of: target)
        Task {
            do {
                _ = try await ModerationService.blockUser(cloudKitUserRecordName: target, displayName: displayName, modelContext: modelContext)
                show(String(localized: "\(displayName)をブロックしました"), kind: .success)
            } catch { show(String(localized: "ブロックできませんでした。もう一度"), kind: .error) }
        }
    }
}
