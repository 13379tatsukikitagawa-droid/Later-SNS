import SwiftData
import SwiftUI
import UIKit

// MARK: - グループの 部屋(v23)
//
// LINE の かわりでは なく「きのうの 写真の まわりで 話す 場所」。
// 上から:ヘッダー(もどる・名前 +「あと N人で そろう」・メニュー)→ メンバーの 列 + 今週の 点 → きのうの カード → メッセージ → 入力。
// いいね・既読・人数の 数字は 出さない。スタンプ = ハッシュタグ。メッセージは 7日で 消える。

// MARK: そろった(グループ全員が 今日 1枚)

enum GroupTogether {
    struct Member: Identifiable, Equatable {
        let id: String
        let name: String
        let seed: UUID
        let avatarData: Data?
        let isMe: Bool
        let shotToday: Bool
    }

    /// メンバー(同じ人は 1人)。今日 撮ったか は 共有ゾーンの 写真(撮った人・時刻は 投稿前でも 届く)で 見る
    static func members(of group: LaterGroup, me: String?, myShots: Int, now: Date, calendar: Calendar = .current) -> [Member] {
        let window = DailyWindow.latest(for: now, calendar: calendar)
        let shooters = Set(group.photos.filter { $0.captureDate >= window.open && $0.captureDate < window.close }.compactMap(\.authorCloudKitUserRecordName))
        var seen = Set<String>()
        var list: [Member] = []
        for profile in group.members {
            let key = profile.cloudKitUserRecordName ?? "local_\(profile.id.uuidString)"
            guard seen.insert(key).inserted else { continue }
            let isMe = key == me
            list.append(Member(id: key, name: profile.name, seed: profile.id, avatarData: profile.profileImageData,
                               isMe: isMe, shotToday: isMe ? (myShots > 0 || shooters.contains(key)) : shooters.contains(key)))
        }
        // 自分を 先に
        return list.sorted { $0.isMe && !$1.isMe }
    }

    /// まだ 撮っていない 人の 数
    static func remaining(_ members: [Member]) -> Int { members.filter { !$0.shotToday }.count }

    /// 「あと 2人で そろう」/「そろった」/ 1人の ときは なし
    static func status(_ members: [Member]) -> String? {
        guard members.count >= 2 else { return nil }
        let left = remaining(members)
        return left == 0 ? String(localized: "そろった") : String(localized: "あと\(left)人でそろう")
    }

    struct Dot: Identifiable, Equatable {
        let id: Int
        let together: Bool
        let isToday: Bool
        let isFuture: Bool
    }

    /// 今週(月〜日)の 7つ。そろった日だけ 塗る。途切れても 何も 失わない(数は 出さない)
    static func week(of group: LaterGroup, memberIDs: [String], now: Date, calendar base: Calendar = .current) -> [Dot] {
        var calendar = base
        calendar.firstWeekday = 2
        let todayKey = ExposureDayStore.dayKey(for: DailyWindow.latest(for: now, calendar: calendar).open, calendar: calendar)
        let start = calendar.dateInterval(of: .weekOfYear, for: DailyWindow.latest(for: now, calendar: calendar).open)?.start ?? now
        let byDay = Dictionary(grouping: group.photos) { ExposureDayStore.dayKey(for: $0.captureDate, calendar: calendar) }
        let need = Set(memberIDs)
        return (0..<7).map { i in
            let date = calendar.date(byAdding: .day, value: i, to: start) ?? start
            let key = ExposureDayStore.dayKey(for: date, calendar: calendar)
            let shooters = Set((byDay[key] ?? []).compactMap(\.authorCloudKitUserRecordName))
            let together = need.count >= 2 && need.isSubset(of: shooters)
            return Dot(id: i, together: together, isToday: key == todayKey, isFuture: key > todayKey)
        }
    }
}

// MARK: - 画面

/// F-F-13:Trip の QR(今の 券 = InviteQROverlay)を 出す 時の リンク
struct PassBox: Identifiable { let id = UUID(); let url: URL }

/// 個人の 部屋(Trip で ない 部屋)。段階61(4-A):地は いつも 黒 ・ 吹き出し ・ 区切り ・ 入力 ・ リアクションは ChatKit(Trip の チャットと 同じ 部品)。
/// 上:もどる ・ 名前 +「あと N人で そろう」・ メニュー → メンバーの 列 + 今週の 点 → きのうの カード → メッセージ → 入力。
struct GroupChatRoomView: View {
    let group: LaterGroup
    /// ホームの Friend(今は 使わない)
    var friends: [HomeFriend] = []
    let onClose: () -> Void
    /// メニュー:メンバー・ぬける など(今までの グループの 画面)
    let onOpenGroupSheet: () -> Void
    var onToast: (String) -> Void = { _ in }
    /// v28:はじめから この 写真への 返信に する
    var initialReply: LaterPhoto? = nil
    /// DEBUG:見本の メッセージ ・ リアクション(本番は nil)
    var debugMessages: [ChatMessage]? = nil
    var debugMe: String? = nil
    var debugReactions: [ChatSticker] = []
    @State private var showsInviteFriends = false
    /// v98:Trip の KEY と パス(だれも いない 時の BOARDING)
    @State private var tripKey = ""
    @State private var tripPass: URL?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var blockedUsers: [BlockedUser]
    @Query private var profiles: [UserProfile]

    @State private var store = GroupChatStore.shared
    @State private var draft = ""
    @FocusState private var inputFocused: Bool
    @State private var showsStickers = false
    @State private var focus: ChatMessage?
    @State private var reporting: ChatMessage?
    @State private var blocking: ChatMessage?
    @State private var openPhoto: LaterPhoto?
    @State private var replyPhoto: LaterPhoto?
    @State private var toastCenter = LTToastCenter()
    @State private var shareItems: [Any]?
    @State private var now = Date()
    @State private var localReactions: [ChatSticker]?

    private var me: String? { debugMe ?? CloudKitManager.current?.currentUserRecordName }
    private var blocked: Set<String> { Set(blockedUsers.map(\.blockedCloudKitUserRecordName)) }
    private var members: [GroupTogether.Member] {
        GroupTogether.members(of: group, me: me, myShots: FilmCounter.shared.used, now: now)
    }
    private var messages: [ChatMessage] { debugMessages ?? store.visible(group.id, blocked: blocked, now: now) }
    private var items: [TripChatRules.Item] { TripChatRules.items(messages, me: me, tripStart: nil) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if members.count <= 1 {
                emptyRoom
            } else {
                ChatOfflineBar()
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            membersRow.padding(.top, 6)
                            yesterdayCard.padding(.top, 14)
                            if items.isEmpty {
                                HintStateS107(symbol: "bubble.left.and.bubble.right.fill", sentence: LTCopy.s61ChatEmpty).padding(.top, 24)      // S107
                                    .accessibilityIdentifier("chat.empty")
                            }
                            messageList.padding(.top, 6)
                            Color.clear.frame(height: 12).id("bottom")
                        }
                        .padding(.horizontal, 12)
                        .animation(ChatKit.motion(reduceMotion: reduceMotion), value: items.count)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .defaultScrollAnchor(.bottom)
                    .lgScrollEdgeSoft()
                    .accessibilityIdentifier("chat.list")
                    .onAppear { DispatchQueue.main.async { reader.scrollTo("bottom", anchor: .bottom) } }
                    .onChange(of: inputFocused) { _, focused in
                        if focused { withAnimation(LTMotion.list) { reader.scrollTo("bottom", anchor: .bottom) } }
                    }
                    .onChange(of: items.count) { _, _ in
                        withAnimation(LTMotion.list) { reader.scrollTo("bottom", anchor: .bottom) }
                        store.markSeen(group.id)
                    }
                }
                .chatBottomBar { inputBar.opacity(focus == nil ? 1 : 0).allowsHitTesting(focus == nil) }   // 長押しの 間は かくす
            }
        }
        .background(ChatKit.background.ignoresSafeArea())
        .overlayPreferenceValue(ChatFocusAnchorKey.self) { source in if let focus { focusOverlay(focus, source: source) } }
        .animation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion), value: focus?.id)
        .ltToastHost(.underBar, center: toastCenter)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onAppear {
            if debugMessages != nil { localReactions = debugReactions; return }
            store.openRoom = group.id
            store.markSeen(group.id)
            if let initialReply {
                replyPhoto = initialReply
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { inputFocused = true }
            }
        }
        .onDisappear {
            if store.openRoom == group.id { store.openRoom = nil }
            store.markSeen(group.id)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                now = Date()
            }
        }
        .sheet(item: $openPhoto) { photo in photoViewer(photo) }
        .sheet(isPresented: $showsStickers) { stickerBox.ltSheet() }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { _ in shareItems = nil }
        }
        .fullScreenCover(item: Binding(get: { tripPass.map { PassBox(url: $0) } }, set: { if $0 == nil { tripPass = nil } })) { box in
            // F-F-13:前の TripPassView は 消した。今の Trip の QR の カード(GroupSheet の「QR」と 同じ)
            TripQRChekiHostV147(group: group, me: nil) { tripPass = nil }   // 段階58:古い 券は 消した。QR は 1つ(box.url は 同じ 招待)
                .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $showsInviteFriends) {
            // v98:古い「Friend ・ 呼ぶ」画面は 消した。どこから 来ても v94 の さがす 画面
            FriendsV68View(myName: UserProfile.current(from: profiles)?.name ?? "", friends: friends, groups: [group], onClose: { showsInviteFriends = false })
                .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .friendsSearchFocus, object: nil) } }
        }
        .confirmationDialog("通報する理由", isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } }), titleVisibility: .visible) {
            ForEach(ChatReport.Reason.allCases) { reason in
                Button(reason.title) { if let message = reporting { report(message, reason: reason) } }
            }
            Button(LTCopy.s51DmCancel, role: .cancel) { reporting = nil }
        }
        .alert(blockTitle, isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
            Button(LTCopy.s51DmBlock, role: .destructive) { if let message = blocking { block(message) } }
            Button(LTCopy.s51DmCancel, role: .cancel) { blocking = nil }
        } message: {
            Text("その人のメッセージと写真が、あなたに見えなくなります。相手には知らせません。")
        }
    }

    private var blockTitle: String {
        guard let blocking else { return "" }
        return String(localized: "\(name(of: blocking.senderId))をブロックする?")
    }

    // MARK: ヘッダー

    private var header: some View {
        HStack(spacing: 10) {
            LTBackButton(style: .glass) { inputFocused = false; onClose() }
                .accessibilityIdentifier("chat.back")
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if let status = GroupTogether.status(members) {
                    Text(status).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).contentTransition(.opacity)
                }
            }
            Spacer(minLength: 8)
            Menu {
                Button("メンバー・グループの画面", systemImage: "person.2") { onOpenGroupSheet() }
                Button(store.isMuted(group.id) ? "通知をオンにする" : "通知をオフにする", systemImage: store.isMuted(group.id) ? "bell" : "bell.slash") {
                    store.setMuted(group.id, !store.isMuted(group.id))
                    show(store.isMuted(group.id) ? String(localized: "この部屋の通知をオフにしました") : String(localized: "この部屋の通知をオンにしました"))
                }
                Button("リンクでよぶ", systemImage: "link") { shareLink() }
                Button("友だちから招待", systemImage: "person.badge.plus") { showsInviteFriends = true }
                Button("ぬける", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { onOpenGroupSheet() }
            } label: {
                Image(systemName: "ellipsis").font(LTFont.fixed(LTCircleButton.iconSize(LTCircleButton.defaultSize), weight: .bold)).foregroundStyle(LTColor.ink)
                    .frame(width: LTCircleButton.defaultSize, height: LTCircleButton.defaultSize)
                    .ltGlass(in: Circle(), interactive: true)
                    .frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).contentShape(Circle())
            }
            .accessibilityLabel(LTCopy.s61ChatMenuA11y)
            .accessibilityIdentifier("chat.menu")
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.header")
    }

    // MARK: メンバーの 列 + 今週の 点

    private var membersRow: some View {
        HStack(alignment: .center, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(members) { member in memberIcon(member) }
                }
                .padding(.vertical, 2)
            }
            weekDots
        }
    }

    private func memberIcon(_ member: GroupTogether.Member) -> some View {
        Button { tapMember(member) } label: {
            LTAvatar(name: member.name, id: member.id, image: member.avatarData.flatMap { V64Images.image(key: "gm\(member.id)\($0.count)", data: $0, maxPixel: 120) },
                     size: 38, ring: member.shotToday ? .new : .pending)
                .frame(width: LTSpacing.minTap + 4, height: LTSpacing.minTap + 4).contentShape(Circle())
        }
        .buttonStyle(.lt(.icon, haptic: nil))
        .accessibilityLabel("\(member.name)。\(member.shotToday ? String(localized: "今日撮った") : String(localized: "まだ"))")
        .accessibilityHint(member.isMe ? (member.shotToday ? "撮った写真を見ます" : "撮影へ") : "")
    }

    /// v47:自分(撮った)→ 現像 / 自分(まだ)→ 撮影 / ほかの人(撮った)→ 知らせる / ほかの人(まだ)→ 何もしない
    private func tapMember(_ member: GroupTogether.Member) {
        if member.isMe {
            LTHaptics.play(.tap)
            if member.shotToday {
                DevelopRequestStore.shared.request()
            } else {
                CaptureRequestStore.shared.pendingRequestID = UUID()
            }
            return
        }
        if member.shotToday {
            LTHaptics.play(.tap)
            show(String(localized: "\(member.name)・今日撮った・9:00にひらく"))
            return
        }
    }

    private var weekDots: some View {
        let dots = GroupTogether.week(of: group, memberIDs: members.map(\.id), now: now)
        return HStack(spacing: 5) {
            ForEach(dots) { dot in
                Circle()
                    .fill(dot.together ? LTColor.ink : Color.clear)
                    .overlay(Circle().strokeBorder(dot.together ? Color.clear : LTColor.hairline2, lineWidth: 1.2).opacity(dot.isFuture ? 0.5 : 1))
                    .frame(width: dot.isToday ? 11 : 7, height: dot.isToday ? 11 : 7)
                    .overlay { if dot.isToday { Circle().strokeBorder(LTColor.ink, lineWidth: 1.5).frame(width: 15, height: 15) } }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今週そろった日:\(dots.filter(\.together).count)日")
    }

    // MARK: きのうの カード

    private var yesterdayPhotos: [LaterPhoto] {
        let window = DailyWindow.yesterday(for: now)
        var seen = Set<String>()
        return group.photos
            .filter { $0.captureDate >= window.open && $0.captureDate < window.close }
            .filter { ($0.isPosted || $0.authorCloudKitUserRecordName == me) && !$0.imageData.isEmpty }
            .filter { !blocked.contains($0.authorCloudKitUserRecordName ?? "") }
            .sorted { $0.captureDate < $1.captureDate }
            .filter { seen.insert($0.dedupeKey).inserted }
    }

    private var yesterdayCard: some View {
        let photos = yesterdayPhotos
        let locked = FilmCounter.shared.used == 0
        return VStack(alignment: .leading, spacing: 10) {
            Text("きのうのみんな").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
            if photos.isEmpty {
                LTEmptyLine(text: String(localized: "きのうの写真はありません")).frame(maxWidth: .infinity, minHeight: 60)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(photos, id: \.id) { photo in
                            Button {
                                guard !locked else {
                                    LTHaptics.play(.notYet)
                                    show(LTCopy.s54RuleShort)
                                    return
                                }
                                LTHaptics.play(.tap)
                                openPhoto = photo
                            } label: {
                                ChekiFrame(caption: "", captionSize: 10, tilt: 0) { ChatPhotoThumb(photo: photo) }
                                    .frame(width: 70).environment(\.dynamicTypeSize, .medium)
                            }
                            .buttonStyle(.lt(.card, haptic: nil))
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 2)
                }
                .blur(radius: locked ? 10 : 0)
                .overlay {
                    if locked {
                        Label(LTCopy.s54RuleShort, systemImage: "lock.fill")
                            .font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink)
                            .padding(.horizontal, 14).frame(minHeight: 34)
                            .background(LTColor.surface3, in: Capsule())
                    }
                }
            }
        }
        .padding(14)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
    }

    private func photoViewer(_ photo: LaterPhoto) -> some View {
        VStack(spacing: 18) {
            // 段階67:3:4 の 写真は 今の まま ・ 9:16 の 写真は 写真の 比(上下を 切らない)
            ChatPhotoAspectReaderS67(id: photo.id, data: { photo.imageData }, normal: 3.0 / 4.0) { aspect in
                ChatPhotoThumb(photo: photo, maxPixel: 1200)
                    .aspectRatio(aspect, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .padding(.horizontal, 24)
            Text("\(name(of: photo.authorCloudKitUserRecordName ?? ""))・\(TodayFilmRules.timeText(photo.captureDate))")
                .font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
            PrimaryButton(title: LTCopy.s61ChatReplyButton, kind: .white) {
                replyPhoto = photo
                openPhoto = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { inputFocused = true }
            }
            .padding(.horizontal, 24)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ChatKit.background.ignoresSafeArea())
        .presentationDetents([.large])
    }

    // MARK: メッセージ(ChatKit)

    private var messageList: some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { item in row(item).transition(ChatKit.insertion(reduceMotion: reduceMotion)) }
        }
    }

    /// 既読の 行は 出さない(v23 の 部屋の きまり ・ 個人の 部屋に 既読の データは ない)
    @ViewBuilder private func row(_ item: TripChatRules.Item) -> some View {
        switch item {
        case .day(_, let number, let date):
            ChatDayDivider(day: number, date: date)
        case .time(_, let text):
            ChatTimeLine(text: text)
        case .system(let m):
            ChatSystemLine(text: m.text)
        case .bubble(let m, let first, let last, let mine):
            VStack(spacing: 0) {
                ChatMessageRow(mine: mine, first: first, last: last, name: name(of: m.senderId), avatar: avatar(for: m.senderId),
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
                }
            }
        }
    }

    @ViewBuilder private func content(_ m: ChatMessage, mine: Bool, first: Bool, last: Bool) -> some View {
        switch m.kind {
        case .sticker:
            ChatStickerView(id: m.stickerId ?? "")
        case .photo where photo(named: m.photoRecordName) == nil:
            // 段階61 レビュー:写真が 無い 時に 空の 吹き出しを 出さない(読みこみ中 → 見られません)
            ChatPhotoPlaceholder(mine: mine, first: first, last: last, messageID: m.id)
        case .photoReply, .photo:
            ChatBubble(mine: mine, first: first, last: last) {
                VStack(alignment: .leading, spacing: 6) {
                    if let p = photo(named: m.photoRecordName) {
                        ChatPhotoAspectReaderS67(id: p.id, data: { p.imageData }) { aspect in   // 段階67:写真の 比(4:5 なら 今の 150)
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

    /// 長押しの 操作(自分 = コピー ・ 取り消す、相手 = コピー ・ 通報 ・ ブロック)
    private func actions(for m: ChatMessage) -> [ChatAction] {
        var actions: [ChatAction] = []
        if !m.text.isEmpty {
            actions.append(ChatAction(title: LTCopy.s54ActionCopy, systemImage: "doc.on.doc") {
                UIPasteboard.general.string = m.text
                closeFocus()
                show(LTCopy.s54ActionCopied)
            })
        }
        if m.senderId == me {
            // 段階61 レビュー:送信中は 出さない(保存と 消しが 入れちがい、相手に のこる)。消しに 失敗したら もどして 知らせる
            if debugMessages == nil ? store.canUnsend(m) : ChatRules.canUnsend(m.status) {
                actions.append(ChatAction(title: LTCopy.s61ChatUnsend, systemImage: "arrow.uturn.backward", destructive: true) {
                    closeFocus()
                    guard debugMessages == nil else { return }
                    Task {
                        if !(await store.unsend(m, group: group)) {
                            LTHaptics.play(.warning)
                            show(LTCopy.s61ChatUnsendFailed, kind: .error)
                        }
                    }
                })
            }
        } else if m.status != .failed {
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
        guard m.status == .sent || !actions(for: m).isEmpty else { return }
        inputFocused = false
        LTHaptics.play(.peek)
        focus = m
    }

    private func closeFocus() { focus = nil }

    // MARK: リアクション(GroupChatSticker:1人 1メッセージに 1つ)

    private var allReactions: [ChatSticker] { localReactions ?? (store.stickers[group.id] ?? []) }

    private func reactions(on m: ChatMessage) -> [ChatKit.Reaction] {
        ChatKit.reactions(allReactions.filter { $0.messageID == m.id && !blocked.contains($0.senderId) }.map(\.stickerId))
    }

    private func myReaction(on m: ChatMessage) -> String? {
        allReactions.first { $0.messageID == m.id && $0.senderId == me }?.stickerId
    }

    private func toggleReaction(_ id: String, on m: ChatMessage) {
        if localReactions != nil {     // DEBUG の 見本:手元 だけ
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

    // MARK: 入力

    private var inputBar: some View {
        VStack(spacing: 6) {
            if let replyPhoto {
                HStack(spacing: 10) {
                    ChatPhotoThumb(photo: replyPhoto).frame(width: 30, height: 38).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text(LTCopy.s61ChatReply).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                    Spacer()
                    LTCircleButton(systemImage: "xmark", label: LTCopy.s61ChatReplyCancel, size: 32) { self.replyPhoto = nil }
                }
                .padding(.horizontal, LTSpacing.gutter)
            }
            ChatInputBar(text: $draft, focused: $inputFocused,
                         canSend: !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || replyPhoto != nil,
                         sticker: ChatInputButton(systemImage: "face.smiling", label: LTCopy.s61ChatStickerA11y, on: showsStickers) { inputFocused = false; showsStickers = true },
                         onSend: sendDraft)
                .onChange(of: draft) { _, value in
                    if value.count > ChatRules.maxLength { draft = String(value.prefix(ChatRules.maxLength)) }
                }
        }
        .padding(.top, 6)
    }

    /// ステッカー(Trip の チャットと 同じ 8つ)
    private var stickerBox: some View {
        VStack(alignment: .leading, spacing: 0) {
            LTSheetHeader(title: LTCopy.s61ChatStickerA11y, onClose: { showsStickers = false })
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
                ForEach(ChatKit.stickers) { art in
                    Button {
                        LTHaptics.play(.sent)
                        showsStickers = false
                        store.send(kind: .sticker, stickerId: art.id, group: group)
                    } label: {
                        PopSticker(shape: art.shape, color: art.color, size: 48, tilt: art.tilt).frame(maxWidth: .infinity, minHeight: 72)
                    }
                    .buttonStyle(.lt(.icon, haptic: nil))
                    .accessibilityLabel(art.label)
                }
            }
            .padding(LTSpacing.l)
        }
    }

    private func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || replyPhoto != nil else { return }
        if let refusal = ChatRules.check(text) {
            LayerHaptics.softDouble()
            show(refusal)
            return
        }
        LTHaptics.play(.sent)
        if let replyPhoto {
            store.send(kind: .photoReply, text: text, photoRecordName: replyPhoto.ckRecordName, group: group)
        } else {
            store.send(kind: .text, text: text, group: group)
        }
        draft = ""
        replyPhoto = nil
    }

    // MARK: 通報・ブロック

    private func report(_ message: ChatMessage, reason: ChatReport.Reason) {
        reporting = nil
        store.hide(message.id)
        let copy = message.kind == .sticker ? "#" + (message.stickerId ?? "") : message.text
        Task {   // 成功は 返事の あと(DESIGN_SPEC 0.4 の 1)
            do {
                try await ChatReport.submit(messageID: message.id, senderId: message.senderId, groupName: group.name, reason: reason, textCopy: copy, reporter: me)
                show(String(localized: "通報しました。24時間以内に確認します"), kind: .success)
            } catch { show(String(localized: "通報を送れませんでした。電波のよい所でもう一度"), kind: .error) }
        }
    }

    private func block(_ message: ChatMessage) {
        blocking = nil
        Haptics.play(.thud)
        let target = message.senderId
        let displayName = name(of: target)
        Task {
            do {
                _ = try await ModerationService.blockUser(cloudKitUserRecordName: target, displayName: displayName, modelContext: modelContext)
                show(String(localized: "\(displayName)をブロックしました"), kind: .success)
            } catch { show(String(localized: "ブロックできませんでした。もう一度"), kind: .error) }
        }
    }

    // MARK: 1人の とき

    private var emptyRoom: some View {
        let df = DateFormatter(); df.dateFormat = "MM/dd"
        return TripBoardingView(
            name: group.name,
            date: df.string(from: group.creationDate),
            key: tripKey.isEmpty ? "meadow95" : tripKey,
            cover: V64Images.image(key: "tg\(group.id)", data: group.iconImageData, maxPixel: 360),
            me: UserProfile.current(from: profiles)?.name ?? "",
            people: group.members.map { TripSeatPerson(id: $0.id.uuidString, name: $0.name, image: V64Images.image(key: "tm\($0.id)", data: $0.profileImageData, maxPixel: 120)) },
            onSend: shareLink,
            onQR: openPass
        )
        .task(id: group.id) {
            if let k = try? await GroupInviteService.passphrase(for: group, context: modelContext) { tripKey = k }
        }
    }

    /// QR を 見せる:パス(→ T16)
    private func openPass() {
        Haptics.play(.click)
        Task {
            let link = (try? await GroupInviteService.link(for: group, context: modelContext)).flatMap { InviteConfig.shareURL(from: $0) ?? $0 }
            guard let link else { show(FriendRules.linkFailedMessage); return }
            tripPass = link
        }
    }

    /// 今までと 同じ 招待文で 共有シート
    private func shareLink() {
        Haptics.play(.click)
        Task {
            guard let link = await TripCreator.makeLink(for: group, context: modelContext) else {
                show(String(localized: "リンクをつくれませんでした"))
                return
            }
            let shareURL = InviteConfig.shareURL(from: link) ?? link
            let join = GroupJoinLink.buildURL(shareURL: shareURL) ?? shareURL
            // v108 §5-2:LINE で 押せる https の 文(KEY)。KEY が とれない 時だけ 今までの 文
            if let key = try? await GroupInviteService.passphrase(for: group, context: modelContext) {
                shareItems = [LattagShareItem.trip(text: ShareTextV108.trip(host: ShareTextV108.me.name, name: group.name, dates: nil, members: nil, key: key), groupName: group.name)]
            } else {
                shareItems = [LattagShareItem.trip(text: InviteConfig.shareMessage(groupName: group.name, url: join), groupName: group.name)]
            }
        }
    }

    // MARK: 小さな 道具

    private func show(_ text: String, kind: LTToastKind = .note) {
        toastCenter.show(text, kind: kind)
        onToast(text)
    }

    private func profile(_ id: String) -> UserProfile? {
        group.members.first { ($0.cloudKitUserRecordName ?? "local_\($0.id.uuidString)") == id }
    }

    private func name(of id: String) -> String {
        if id == me { return String(localized: "あなた") }
        return profile(id)?.name ?? String(localized: "だれか")
    }

    private func avatar(for id: String) -> LTAvatar {
        let p = profile(id)
        let data = p?.profileImageData
        return LTAvatar(name: p?.name ?? "", id: id, image: V64Images.image(key: "gcf\(id)\(data?.count ?? 0)", data: data, maxPixel: 96), size: ChatKit.avatarSize)
    }

    private func photo(named name: String?) -> LaterPhoto? {
        guard let name else { return nil }
        return group.photos.first { $0.ckRecordName == name }
    }

    private func preview(_ m: ChatMessage) -> String {
        switch m.kind {
        case .sticker: return ChatKit.artOrHash(m.stickerId ?? "").label
        case .photo: return LTCopy.s61ChatPhoto
        case .photoReply: return LTCopy.s61ChatPhoto + LTCopy.s54Sep + m.text
        default: return m.text
        }
    }
}

// MARK: - 部品

/// 写真の 小さな 画像
struct ChatPhotoThumb: View {
    let photo: LaterPhoto
    var maxPixel = 420

    @State private var image: UIImage?

    var body: some View {
        LTColor.surface3
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipped()
            .task(id: photo.id) {
                let key = "chat-\(photo.id.uuidString)-\(maxPixel)"
                if let hit = MEImageLoader.cached(key) { image = hit; return }
                let data = photo.imageData
                image = await MEImageLoader.load(key: key, data: data)
            }
    }
}

// MARK: - 通報(公開 DB の Report。作成のみ・読み取り不可。本文の 写しも 保存)

enum ChatReport {
    enum Reason: String, CaseIterable, Identifiable {
        case harassment = "いやがらせ"
        case sexual = "性的な内容"
        case personal = "個人情報"
        case other = "そのほか"
        var id: String { rawValue }
        /// 画面の 字(rawValue は 運営へ 送る 値なので 日本語の まま)
        var title: String {
            switch self {
            case .harassment: String(localized: "いやがらせ")
            case .sexual: String(localized: "性的な内容")
            case .personal: String(localized: "個人情報")
            case .other: String(localized: "そのほか")
            }
        }
    }

    static func submit(messageID: String, senderId: String, groupName: String, reason: Reason, textCopy: String, reporter: String?) async throws {
        // メッセージは 7日で 消えるので、本文の 写しを detail に 入れる
        let detail = "送った人:\(senderId)\nグループ:\(groupName)\n本文:\(textCopy)"
        try await ModerationService.submitReport(targetType: .chatMessage, targetID: messageID, reasonText: reason.rawValue, detail: detail,
                                                 reporterCloudKitUserRecordName: reporter)
    }
}
