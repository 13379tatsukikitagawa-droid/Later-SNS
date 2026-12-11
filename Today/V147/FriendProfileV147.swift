import SwiftUI
import SwiftData
import UIKit

// v147 S6:Friend の プロフィール。頭は 大きな チェキ(ProfileHeroCardV147)+ @ID ・ タグ ・ 関係の 行。数(フォロー・Friend・ピン)は 出さない。
// 3つの 形:Friend(ピンの 舞台)/ Friend でない(ピンは 鍵・[申請])/ 申請が 来ている([承認]→ その 場で ピンが 現像)。
// 見本:design/v147/reference/FriendProfileView.swift 。今の データに ない 物(@ID・タグ・いっしょの Trip・Friend に なった 日)は 出さない。

struct FriendProfileActionsV147 {
    /// F-D-02:サーバーが 受けたら 結果(nil = 送れなかった。表示を 変えるのは 返事の あと だけ)。
    /// おたがいに 申請 して いた 時は .friends(「申請中」に しない)
    var request: (String) async -> FriendRequests.SendOutcome? = { _ in nil }
    /// F-E-10:出した 申請を 取り消す(確認の あと)。サーバーが 受けたら true
    var cancelRequest: (String) async -> Bool = { _ in false }
    /// F-D-02:サーバーが 受けたら true
    var accept: (String) async -> Bool = { _ in false }
    var unfriend: (String) -> Void = { _ in }
    var report: (String) -> Void = { _ in }
    var block: (String) -> Void = { _ in }
    /// F-D-08:申請を 断る(4秒 もどせる 間の あとに 呼ぶ。相手には 知らせない)。サーバーが 受けたら true
    var decline: (String) async -> Bool = { _ in false }
    var openStory: (String) -> Void = { _ in }
    /// 段階47:公開垢を フォロー / やめる(返事の あと だけ 表示を 変える)
    var follow: (String) async -> LattagFollowsS47.FollowResult = { _ in .failed }
    var unfollow: (String) async -> Bool = { _ in false }
}

extension FriendProfileActionsV147 {
    /// 申請を 送った あとの 関係(おたがいに 申請 → すぐ 友だち)
    static func relation(after o: FriendRequests.SendOutcome) -> RelationV147 { o == .friends ? .friend : .requested }
}

struct FriendProfileV147View: View {
    let personID: String
    var hasNewStory = false                 // きのう のせた → 黄緑の 輪
    var hasPendingStory = false             // まだ → 点線
    var actions = FriendProfileActionsV147()
    /// DEBUG の 確認用:この 位置まで スクロールして 見せる
    var debugScrollY: CGFloat? = nil
    /// F-E-03:プロフィールを 読む(入れられたら true)。DEBUG では 読みこみ中 / 失敗を 見せる ために 入れかえる
    var loader: (String) async -> Bool = { await ProfileLoaderV153.load($0) }
    /// この 秒数 たっても 出せなければ「読みこめませんでした」(nil = 待ちつづける。DEBUG の 読みこみ中の 見本だけ)
    var deadline: TimeInterval? = ProfileLoaderV153.timeout
    var onClose: () -> Void

    @State private var scrollPos = ScrollPosition()
    @State private var store = PeopleStoreV147.shared
    @Namespace private var ns
    @State private var center = 0
    @State private var viewerIndex: Int?
    @State private var scrolled = false
    @State private var scrollY: CGFloat = 0           // v161:カバーの ずれ(上に 引くと マイナス)
    @State private var showMenu = false
    @State private var stageID = UUID()
    @State private var newAvatar = false
    @State private var showReport = false
    @State private var loadFailed = false               // F-E-03:読めなかった / 5秒 こえた
    @State private var attempt = 0                       // 「もう一度」で +1
    @State private var requestOutcome: FriendRequests.SendOutcome?   // 申請の 返事(友だちに なった か 申請中 か)
    @State private var accepting = false                 // F-D-02:承認の 返事を 待つ 間(「断る」を 止める)
    @State private var declineUndo = DeclineUndoV170()   // F-D-08:断るは 4秒 もどせる(そのあとで 送る)
    @State private var shownID = ""                      // 今 出して いる 人(おそく 届いた 断るの 返事で べつの 人の プロフィールを 閉じない)
    @State private var cancelFlow = RequestCancelFlowV21()   // F-E-10:申請中を 押したら 確認 → 返事を 待って から 表示を 変える
    @ObservedObject private var feed = FriendFeedStore.shared        // 段階92:今日の 写真
    @State private var chatting = false
    @State private var nudgeRequest = 0
    @State private var appeared = false                      // 段階100:下の 中身の 出る 動き(1回 だけ)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion                      // 段階93:「友だちになると見られる」を 押した 回数(［申請する］が はねる)                      // 段階81:［メッセージ］→ 1対1(相互の 友だち だけ)

    private var loadKey: String { "\(personID)#\(attempt)" }

    var body: some View {
        content
            .onChange(of: personID, initial: true) { _, id in shownID = id }
            .friendActionNoticeHostV165()                                           // F-D-02:申請・承認が 送れなかった 時の 1行
            .task(id: loadKey) {                                                    // サーバーの Friend:プロフィールを 読んで 入れる(API モードだけ)
                let ok = await loader(personID)
                if !ok, !Task.isCancelled, store.person(personID) == nil { loadFailed = true }
            }
            .task(id: loadKey) {                                                    // F-E-03:5秒 たっても 出せなければ「読みこめませんでした」
                guard let deadline else { return }
                try? await Task.sleep(for: .seconds(deadline))
                if !Task.isCancelled, store.person(personID) == nil { loadFailed = true }
            }
    }

    @ViewBuilder private var content: some View {
        if let p = store.person(personID) {
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        head(p)
                        // 段階100:友だちの 時の「友だち」の 札は 出さない(［メッセージ］が ある = 友だち。2重に しない)
                        if showsRelationLine(p) { relationLine(p).padding(.top, 20) }
                        // F-D-15:友だち前も 共通の 友だちの 顔(数は 出さない)。段階66:上の 札と 同じ 左に そろえる(まんなかに しない)
                        if !p.isFriend, !p.mutual.isEmpty {
                            MutualFriendsV152(faces: p.mutual).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 10)
                        }
                        if !p.isFriend { requestButton(p).padding(.top, 20).modifier(NudgeS93(trigger: nudgeRequest)) }
                        if DirectMessages.canChat(with: p.id, isFriend: p.isFriend) { messageButton(p).padding(.top, 20) }     // 段階81:友だち だけ
                        // 段階100:下の 中身は 自分の プロフィールと 同じ 見出しの リズム ・ 最初の 1回 だけ 下から ふわっと
                        VStack(spacing: 0) {
                        // 段階92:今日の 写真(BeReal の「今日のBeReal」)。友だち だけ ・ まだの 1枚は ぼかし + 鍵
                        // 段階93:友だち前は サーバーの ぼかし(32px)+ 鍵の 札。札を 押すと 上の［申請する］が はねる
                        if p.isFriend || mode(p) == .privateStranger { SectionHeadV148(title: "Today") }
                        if !p.isFriend, mode(p) == .privateStranger {
                            StrangerTodayCardS93(personID: p.id, name: p.name, onSealed: { nudgeRequest += 1 })
                                .padding(.horizontal, LTSpacing.l)
                        }
                        if p.isFriend {
                            FriendTodayCardS92(name: p.name, state: FriendTodayRulesS92.state(friendID: p.id, posts: todayPosts(p)), onOpen: { actions.openStory(p.id) })
                                .padding(.horizontal, LTSpacing.l)
                        }
                        if mode(p) == .publicStranger { PublicShotsSectionS47(person: p) }        // 段階47:公開の 写真(9:00 まえは 鍵の マス)
                        SectionHeadV148(title: "Pinned", note: String(localized: "友だちだけ"))
                        pinsArea(p)
                        }
                        .opacity(appeared ? 1 : 0).offset(y: appeared || reduceMotion ? 0 : ProfileEntranceRulesS100.rise)
                    }
                    .padding(.bottom, 84)
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .top)                                                  // v161:カバーは 時計の 裏まで
                .scrollPosition($scrollPos)
                .onAppear { if let y = debugScrollY { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { scrollPos.scrollTo(y: y) } } }
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, v in
                    scrollY = v
                    let past = CoverRulesV161.isPast(scrollY: v)                    // カバーの 下はしの 150pt 手前を すぎたら 上に @ID と 黒い 帯
                    if past != scrolled { withAnimation(.easeOut(duration: 0.25)) { scrolled = past } }
                }
                topBar(p)
                if let i = viewerIndex, p.isFriend, !p.pins.isEmpty {
                    PinViewerV147(owner: p.id, pins: p.pins, index: Binding(get: { i }, set: { viewerIndex = $0 }), namespace: ns) { close(at: viewerIndex ?? 0) }.zIndex(10)
                }
            }
            .background(LTColor.bg.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showReport) { ReportSheet(targetType: .user, targetID: personID, name: p.name) }      // 段階50:人を 通報(理由は 7つ)
            .sheet(isPresented: Binding(get: { chatting && DirectMessages.canChat(with: p.id, isFriend: p.isFriend) }, set: { chatting = $0 })) { DirectMessageView(friendID: p.id, friendName: p.name, friendAvatar: p.avatar, friendHandle: p.handle, fromProfile: true) }
            .sheet(isPresented: $showMenu) {
                FriendMenuSheetV147(person: p, onUnfriend: { actions.unfriend(p.id); store.setRelation(p.id, .none); onClose() }, onReport: { showReport = true },
                                    onBlock: { actions.block(p.id); store.setRelation(p.id, .none); onClose() },
                                    onMute: { let was = MutedFriendsStore.ids.contains(p.id); if was { MutedFriendsStore.unmute(p.id) } else { MutedFriendsStore.mute(p.id) }; if LattagFriends.on { Task { _ = was ? await LattagFriends.unmute(uid: p.id) : await LattagFriends.mute(uid: p.id) } }; LTHaptics.play(.tap) },
                                    onUnfollow: p.isFollowing ? { Task { if await actions.unfollow(p.id) { Haptics.play(.soft); store.setFollowing(p.id, false) } else { Haptics.play(.warn) } } } : nil)
                    .sheetFitsContent(allowsLarge: false, background: LTColor.sheet)   // F-Z-19
            }
            .onAppear {
                withAnimation(LTMotion.motion(ProfileEntranceRulesS100.animation, reduceMotion: reduceMotion)) { appeared = true }
                let v = p.avatarVersion.map { "\($0.timeIntervalSince1970)" } ?? "v0"
                newAvatar = p.avatar != nil && SeenPinsV147.shared.isNewAvatar(owner: p.id, version: v)
                if newAvatar { SeenPinsV147.shared.markAvatarSeen(owner: p.id, version: v) }
            }
        } else {
            loadingView                           // F-E-03:読みこみ中 / 読めなかった(どちらも 上に「もどる」)
        }
    }

    /// F-E-03:手元に ない 人を ひらいた 時。カバーの 場所と 名前 ・ @ID の 骨組み(.redacted)+ 上の「もどる」。
    /// 読めない / 5秒 こえた 時は 骨組みを 消して「もどる」「読みこめませんでした」「もう一度」だけ
    private var loadingView: some View {
        ZStack {
            if loadFailed {
                loadFailedBlock.transition(.opacity)
            } else {
                loadingSkeleton.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .topLeading) {
            CoverGlassButtonV161(symbol: "chevron.down", label: String(localized: "とじる")) { Haptics.play(.tick); onClose() }
                .padding(.horizontal, 16).padding(.top, 2)
        }
        .animation(.easeOut(duration: 0.25), value: loadFailed)
        .background(LTColor.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    /// 読みこみ中:カバーの 場所 + 名前 ・ @ID の 骨組み
    private var loadingSkeleton: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinearGradient(colors: [LTColor.surface2, LTColor.bg], startPoint: .top, endPoint: .bottom)
                .frame(height: CoverRulesV161.coverHeight - CoverRulesV161.blockOverlap)
                .ignoresSafeArea(edges: .top)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("なまえ なまえ").font(LTFont.ui(44, weight: .heavy)).lineLimit(1).minimumScaleFactor(24.0 / 44.0)
                Text("@lattag_user").font(LTFont.stamp(12.5)).lineLimit(1)
            }
            .foregroundStyle(.white)
            .redacted(reason: .placeholder)
            .padding(.horizontal, 20).padding(.top, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("読みこみ中")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 読めなかった:骨組みは 出さない(上の「もどる」は のこる)。段階66:アプリの ほかの 所と 同じ 部品(LTErrorRow:「読みこめませんでした」［もう一度］)
    private var loadFailedBlock: some View {
        LTErrorRow { loadFailed = false; attempt += 1 }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// v161:自分と 同じ 頭(カバー + 文字ブロック + A 文字の輪)。ななめの チェキ・テープ・シールは 置きかえた(段階57:前の ProfileIdentityV152 は 消した)。
    /// カバーは「その 人が えらんだ カバー → なければ アイコンの 写真 → なければ 色」。記録は Friend の 時だけ
    private func head(_ p: PersonV147) -> some View {
        let h = p.handle ?? ""
        let showsCover = PublicRulesS47.showsCover(isMe: false, isFriend: p.isFriend, isPublic: p.isPublic, hasCover: p.cover != nil)   // 段階47:公開垢は 公開の カバー だけ
        // F-E-01(決まり6):鍵垢の 友だち前は カバーの 写真を 出さず 封を した チェキ。アイコンは 今の まま(決めてほしいこと 2)。
        // 段階57 の レビュー:公開垢は 公開の 写真が 見える ので「友だちになると見られる」とは 言わない(公開の カバーが なければ 色 + 頭文字)
        let model = ProfileCoverModelV161(name: p.name, nameEmoji: p.nameEmoji, handle: h, isMe: false, since: p.since, avatarDate: p.avatarDate,
                                          avatar: p.avatar, cover: showsCover ? (p.cover ?? p.avatar) : nil,
                                          coverVeiled: PublicRulesS47.veilsCover(isFriend: p.isFriend, isPublic: p.isPublic),
                                          tags: p.isFriend ? p.tags : [],            // v165b:友だち前は タグも 出さない
                                          stats: CoverRulesV161.friendStats(isFriend: p.isFriend, shots: p.shots, kept: p.kept, trips: nil),
                                          ring: p.isFriend ? (hasNewStory ? .new : hasPendingStory ? .pending : .none) : .none,
                                          avatarEnabled: p.isFriend && (hasNewStory || hasPendingStory), avatarKey: p.id)
        return ProfileCoverHeadV161(model: model, scrollY: scrollY, developToken: 0,
                                    onAvatar: { if p.isFriend && (hasNewStory || hasPendingStory) { actions.openStory(p.id) } })
    }

    /// 段階100:札を 出すのは 申請が 来た 時 と 鍵垢の 友だち前 だけ
    private func showsRelationLine(_ p: PersonV147) -> Bool {
        p.relation == .incoming || (!p.isFriend && p.relation != .incoming && mode(p) == .privateStranger)
    }

    @ViewBuilder private func relationLine(_ p: PersonV147) -> some View {
        HStack(spacing: 8) {
            switch p.relation {
            case .friend:
                Label(LTCopy.wordFriend, systemImage: "person.2").font(LTFont.ui(12, weight: .heavy)).padding(.horizontal, 9).frame(height: 24)
                    .background(LTColor.surface2, in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.08)))
            case .incoming: Text(LTCopy.friendRequestReceived)
            default:
                // 段階47:鍵垢の 友だち前は 鍵の 印 + 1行(公開垢は 下の「フォロー」と 公開の 写真)
                if mode(p) == .privateStranger { Label(LTCopy.publicPrivateAccount, systemImage: "lock").labelStyle(.titleAndIcon).lineLimit(2) }
            }
        }
        .font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)   // F-E-08:札は 名前と 同じ 左に そろえる
    }

    /// 段階92:今日の 写真の 元(FriendFeedStore の 投稿。DEBUG は `-debugTodayCard` の 見本)
    private func todayPosts(_ p: PersonV147) -> [YesterdayV64Input.Post] {
        #if DEBUG
        if let d = FriendTodayRulesS92.debugPost(id: p.id, name: p.name) { return d }
        #endif
        return feed.posts
    }

    private func mode(_ p: PersonV147) -> PublicRulesS47.ProfileMode { PublicRulesS47.profileMode(isFriend: p.isFriend, visibility: p.visibility ?? .private) }

    /// 段階57:主ボタンは いつも 友だちの 申請 / 承認(ライム 1つ)。公開垢の 友だち前は その 下に 線の［フォロー］と、
    /// それぞれで 何が 見られるかの 1行(友だち = 毎日の 写真を 見せあう ・ フォロー = 公開の 写真だけ)
    @ViewBuilder private func requestButton(_ p: PersonV147) -> some View {
        let incoming = p.relation == .incoming, sent = p.relation == .requested
        let followMode = PublicRulesS47.showsFollow(mode: mode(p), relation: p.relation)
        VStack(spacing: 10) {
            if incoming, declineUndo.isDeclining(p.id) {
                // F-D-08:断った あとの 4秒(もどせる)。すぎたら 送って 閉じる
                Text(LTCopy.friendRequestDeclineNote).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                Button { if declineUndo.undo(p.id) { LTHaptics.play(.tap) } } label: { Text(LTCopy.actionUndo).profileCTA(.outline) }
                    .buttonStyle(.lt(.button, haptic: nil)).disabled(!declineUndo.canUndo(p.id))
            } else if sent {
                // F-E-10:押しただけでは 取り消さない。「申請を取り消しますか」の 確認 → サーバーの 返事を 待って から「申請する」に もどす(soft を 1回)
                LTToastReader { toast in
                    Button { LTHaptics.play(.tap); cancelFlow.tap(p.id) } label: {
                        Text(LTCopy.actionRequested).opacity(cancelFlow.busy ? 0 : 1)
                            .overlay { if cancelFlow.busy { LTSpinner() } }
                            .profileCTA(.outline)
                    }
                    .buttonStyle(.lt(.button, haptic: nil)).disabled(cancelFlow.busy).accessibilityValue(LTCopy.actionRequested)
                    .confirmationDialog(LTCopy.friendRequestCancelTitle, isPresented: Binding(get: { cancelFlow.confirming == p.id }, set: { if !$0 { cancelFlow.dismiss() } }),
                                        titleVisibility: .visible) {
                        Button(LTCopy.friendRequestCancelButton, role: .destructive) {
                            Task {
                                guard let ok = await cancelFlow.confirm(p.id, send: actions.cancelRequest) else { return }
                                if ok { Haptics.play(.soft); store.setRelation(p.id, .none) }
                                else { Haptics.play(.warn); toast(FriendActionV165.failedText, kind: .error) }
                            }
                        }
                        Button("やめる", role: .cancel) { cancelFlow.dismiss() }
                    }
                }
            } else if incoming {
                // F-D-08:お知らせ・Friends シートと 同じ 並び(左に［断る］・右に ライムの［承認する］)
                HStack(spacing: 10) {
                    LTToastReader { toast in Button {
                        guard !accepting else { return }                                    // 承認の 返事を 待つ 間は 断らない(承認と 断るを 両方 送らない)
                        LTHaptics.play(.tap)
                        UIAccessibility.post(notification: .announcement, argument: LTCopy.friendRequestDeclineUndoA11y(name: p.name))
                        Task {
                            guard let ok = await declineUndo.decline(p.id, send: { await actions.decline(p.id) }) else { return }
                            if ok { store.setRelation(p.id, .none); if FriendProfileRulesV170.closesAfterDecline(declined: p.id, shown: shownID) { onClose() } }
                            else { Haptics.play(.warn); toast(FriendActionV165.failedText, kind: .error) }
                        }
                    } label: { Text(LTCopy.actionDecline).profileCTA(.outline) }
                    .buttonStyle(.lt(.button, haptic: nil)).disabled(accepting)
                    .accessibilityLabel(LTCopy.friendRequestDeclineA11y(name: p.name)).accessibilityHint(LTCopy.friendRequestDeclineNote) }
                    .frame(maxWidth: 120)
                    // F-D-02:返事が 来て 承認できて から テープが 白 → ライム、ピンが 1枚ずつ(失敗は そのまま + 1行)。成功は .friend(1回)
                    FriendActionButtonV165(title: LTCopy.actionApprove, perform: { await actions.accept(p.id) },
                                           onSuccess: { store.setRelation(p.id, .friend); stageID = UUID() },
                                           successHaptic: { LTHaptics.play(.friend) }, onBusyChange: { accepting = $0 }) { busy in Text(LTCopy.actionApprove).opacity(busy ? 0 : 1).profileCTA(.lime) }
                        .buttonStyle(.lt(.button, haptic: nil))
                }
            } else {
                let title = followMode ? LTCopy.publicRequestFriend : LTCopy.actionRequest
                FriendActionButtonV165(title: title, perform: { let o = await actions.request(p.id); requestOutcome = o; return o != nil },
                                       onSuccess: {
                                           let o = requestOutcome ?? .requested
                                           store.setRelation(p.id, FriendProfileActionsV147.relation(after: o))
                                           if o == .friends { stageID = UUID() }                           // 承認と 同じ:友だちの 表示へ
                                       },
                                       successHaptic: { if requestOutcome == .friends { LTHaptics.play(.friend) } else { LTHaptics.play(.success) } }) { busy in
                    Text(title).opacity(busy ? 0 : 1).profileCTA(.lime)
                }
                .buttonStyle(.lt(.button, haptic: nil))
            }
            if followMode {
                Text(LTCopy.s57PublicRequestNote).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: LTSpacing.m) {                                                // 段階47 → 57:フォローは 線の 2番目(ライムは 申請 1つ)
                    FollowButtonS47(person: p, follow: actions.follow, unfollow: actions.unfollow, outlined: true).frame(width: 132)
                    Text(LTCopy.s57PublicFollowNote).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.top, 6)
            }
        }
        .padding(.horizontal, LTSpacing.l)
    }

    /// 段階81:友だちの［メッセージ］(1対1)。段階92:BeReal の 形 = 横いっぱいの 白い カプセル + 紙ひこうき(ライムは 使わない)
    private func messageButton(_ p: PersonV147) -> some View {
        Button { LTHaptics.play(.sheet); chatting = true } label: {
            ProfileMessageLabelS92(unread: DirectMessageInbox.shared.isUnread(p.id)).profileCTA(.white)
        }
        .buttonStyle(.lt(.button, haptic: nil))
        .accessibilityLabel(LTCopy.s81DmEntryA11y(name: p.name))
        .accessibilityValue(DirectMessageInbox.shared.isUnread(p.id) ? LTCopy.s81DmUnreadA11y : "")
        .accessibilityIdentifier("profile.message")
        .padding(.horizontal, LTSpacing.l)
        .task(id: p.id) { await DirectMessageInbox.shared.refresh() }
    }

    @ViewBuilder private func pinsArea(_ p: PersonV147) -> some View {
        if !p.isFriend {
            GhostPrintsV147(lock: true, text: "", a11y: LTCopy.s57ProfileSealed)      // 段階57:1行は 上の 封を した チェキに 1回 だけ
        } else {
            PinRowV147(owner: p.id, pins: p.pins, editable: false, liftedPinID: viewerIndex.map { p.pins[$0].id }, namespace: ns) { i in
                withAnimation(.spring(duration: 0.5, bounce: 0.1)) { viewerIndex = i }
            }
        }
    }

    private func close(at i: Int) {
        center = i
        withAnimation(.spring(duration: 0.47, bounce: 0.08)) { viewerIndex = nil }
    }

    /// 写真の 上は ガラスの 丸いボタン(44pt)。カバーを すぎたら(下はしの 150pt 手前)上に @ID と 今までどおりの 黒い 帯
    private func topBar(_ p: PersonV147) -> some View {
        HStack {
            // 段階100:自分の プロフィールと 同じ 大きさ(52pt ・ アイコン 20)・ 同じ 位置
            if scrolled {
                Button { LTHaptics.play(.tap); onClose() } label: { Image(systemName: "chevron.down").font(LTFont.fixed(ProfileTopBarRulesV179.icon, weight: .semibold)).frame(width: ProfileTopBarRulesV179.button, height: ProfileTopBarRulesV179.button) }
                    .background(LTColor.surface3, in: Circle()).accessibilityLabel("とじる")
            } else { CoverGlassButtonV161(symbol: "chevron.down", label: String(localized: "とじる"), size: ProfileTopBarRulesV179.button, iconSize: ProfileTopBarRulesV179.icon) { LTHaptics.play(.tap); onClose() } }     // 段階92:全画面で 下から 出る ので ↓(BeReal と 同じ)
            Spacer()
            if scrolled {
                if let h = p.handle, !h.isEmpty { Text("@\(h)").font(LTFont.ui(15, weight: .heavy)) } else { Text(p.name).font(LTFont.ui(15, weight: .heavy)) }
            }
            Spacer()
            if scrolled {
                Button { LTHaptics.play(.sheet); showMenu = true } label: { Image(systemName: "ellipsis").font(LTFont.fixed(ProfileTopBarRulesV179.icon, weight: .semibold)).frame(width: ProfileTopBarRulesV179.button, height: ProfileTopBarRulesV179.button) }
                    .background(LTColor.surface3, in: Circle()).accessibilityLabel("そのほか")
            } else { CoverGlassButtonV161(symbol: "ellipsis", label: String(localized: "そのほか"), size: ProfileTopBarRulesV179.button, iconSize: ProfileTopBarRulesV179.icon) { LTHaptics.play(.sheet); showMenu = true } }
        }
        .foregroundStyle(LTColor.ink)
        .padding(.horizontal, 12).padding(.top, 6)
        .background(alignment: .top) {
            VStack(spacing: 0) {
                Color.black.frame(height: 104)
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 22)
            }.ignoresSafeArea().opacity(scrolled ? 1 : 0).allowsHitTesting(false)
        }
    }
}

// MARK: - 小さな 部品

struct GhostPrintsV147: View {
    var lock: Bool
    var text: String
    /// 字を 出さない 時の 読み上げ
    var a11y: String = ""
    var body: some View {
        VStack(spacing: 14) {
            // 段階57:3枚の 重ねは HStack の 負の 間で(決めうちの offset なし)。まんなかが 前
            HStack(alignment: .bottom, spacing: -20) {
                RoundedRectangle(cornerRadius: 6).fill(LTColor.surface1).frame(width: 72, height: 96)
                RoundedRectangle(cornerRadius: 6).fill(LTColor.surface2).frame(width: 96, height: 128)
                    .overlay { if lock { Image(systemName: "lock").font(LTFont.fixed(20)).foregroundStyle(LTColor.ink2) } }
                    .background(RoundedRectangle(cornerRadius: 9).fill(LTColor.bg).padding(-4))
                    .zIndex(1)
                RoundedRectangle(cornerRadius: 6).fill(LTColor.surface1).frame(width: 72, height: 96)
            }
            .frame(height: 132, alignment: .bottom)
            if !text.isEmpty { Text(text).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center) }
        }
        .padding(.top, 6).padding(.horizontal, 24).accessibilityElement(children: .combine)
        .accessibilityLabel(text.isEmpty ? a11y : text)
    }
}

/// 段階100:プロフィールの タグは フィードと 同じ 白い 字(箱 ・ 色 なし ・ FeedTagV97)
struct ProfileTagChipV147: View {
    let text: String
    var body: some View { FeedTagV97(text: text) }
}

/// 右上の「…」:Friend を やめる(相手には 知らされない)/ 報告する / ブロック
struct FriendMenuSheetV147: View {
    let person: PersonV147
    var onUnfriend: () -> Void
    var onReport: () -> Void
    var onBlock: () -> Void
    var onMute: (() -> Void)? = nil
    /// 段階47:フォロー中の 公開垢だけ「フォローをやめる」(相手には 知らされない)
    var onUnfollow: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var ask: Ask?
    enum Ask: Identifiable { case unfriend, block; var id: Self { self } }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                AvatarViewV147(person, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    if let h = person.handle { Text("@\(h)").font(LTFont.ui(12)).foregroundStyle(LTColor.ink2) }
                }
                Spacer()
            }
            VStack(spacing: 0) {
                if person.isFriend { row("person.badge.minus", String(localized: "友だちをやめる"), String(localized: "相手には知らされません"), red: false) { ask = .unfriend } }
                if let onUnfollow { row("person.badge.minus", LTCopy.publicUnfollowButton, LTCopy.publicUnfollowNote, red: false) { dismiss(); onUnfollow() } }
                if person.isFriend, let onMute { row(MutedFriendsStore.ids.contains(person.id) ? "speaker.wave.2" : "speaker.slash", MutedFriendsStore.ids.contains(person.id) ? String(localized: "ミュートをやめる") : String(localized: "ミュート"), String(localized: "Homeに写真が出なくなります。相手には知らされません"), red: false) { dismiss(); onMute() } }
                row("flag", String(localized: "報告する"), String(localized: "Lattagのチームが確認します"), red: true) { dismiss(); onReport() }
                row("nosign", String(localized: "ブロック"), String(localized: "友だちから外れて、おたがいの写真が見えなくなります"), red: true) { ask = .block }
            }
            .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 18))
            Button("やめる") { LTPressRules.fire(haptic: .tap) { dismiss() } }.font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52)
                .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 18))
        }
        .padding(16)
        .alert(item: $ask) { a in
            switch a {
            case .unfriend:
                Alert(title: Text("\(person.name)と友だちをやめますか？"), message: Text("おたがいの写真とピンが見えなくなります。相手には知らされません。"),
                      primaryButton: .destructive(Text("やめる")) { dismiss(); onUnfriend() }, secondaryButton: .cancel(Text("もどる")))
            case .block:
                Alert(title: Text("\(person.name)をブロックしますか？"), message: Text("友だちから外れて、おたがいの写真が見えなくなります。あとから設定で解除できます。"),
                      primaryButton: .destructive(Text("ブロック")) { dismiss(); onBlock() }, secondaryButton: .cancel(Text("やめる")))
            }
        }
    }

    private func row(_ icon: String, _ title: String, _ sub: String, red: Bool, _ act: @escaping () -> Void) -> some View {
        Button { LTPressRules.fire(haptic: .tap) { act() } } label: {   // 段階83:act が 鳴らさなければ tick
            HStack(spacing: 14) {
                Image(systemName: icon).font(LTFont.fixed(19)).frame(width: 24).foregroundStyle(red ? LTColor.danger : LTColor.ink2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(red ? LTColor.danger : LTColor.ink)
                    Text(sub).font(LTFont.ui(12)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.leading)
                }
                Spacer()
            }.padding(.horizontal, 16).frame(minHeight: 56)
        }
    }
}

// MARK: - どの 画面からでも プロフィールを 開ける ように、アプリの 根もとで 作り方を 渡す

/// アプリの 根もと(LaterApp)に 付ける。Trip の 中・シート・通知など Home の 外からも 同じ 作りで 開く
struct FriendProfileEnvV147: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]

    func body(content: Content) -> some View {
        content.environment(\.profileBuilderV147, { id, close in
            let myName = UserProfile.current(from: profiles)?.name ?? ""
            var a = FriendProfileActionsV147()
            a.request = { pid in   // F-D-02:返事を 返す(結果を すてない)
                guard let p = PeopleStoreV147.shared.person(pid) else { return nil }
                return await FriendRequests.sendOutcome(to: pid, toName: p.name, myName: myName)
            }
            a.accept = { pid in
                guard let r = await FriendRequests.incoming().first(where: { $0.fromUserID == pid || $0.id == pid }) else { return false }
                return await FriendRequests.respond(to: r, accept: true, myName: myName)
            }
            a.decline = { pid in
                guard let r = await FriendRequests.incoming().first(where: { $0.fromUserID == pid || $0.id == pid }) else { return false }
                return await FriendRequests.respond(to: r, accept: false, myName: myName)
            }
            a.cancelRequest = { pid in await FriendRequests.cancel(to: pid) }                   // F-E-10
            a.unfriend = { pid in Task { _ = await FriendCloud.disconnect(from: pid) } }
            a.block = { pid in Task {                                                             // 段階50:失敗は Home に 1行(プロフィールは もう 閉じて いる)
                let name = PeopleStoreV147.shared.person(pid)?.name ?? ""
                if await BlockActionS50.block(uid: pid, name: name, modelContext: modelContext) { LTHaptics.play(.success); LTToastAction.home(LTCopy.s50BlockDone(name: name), kind: .success) }
                else { LTHaptics.play(.warning); LTToastAction.home(LTCopy.s50BlockFailed, kind: .error) } } }
            a.follow = { pid in                                                                  // 段階47:公開垢を フォロー(フィードに 出す ため 取りなおす)
                let r = await LattagFollowsS47.follow(uid: pid)
                if r == .following { Task { await FriendFeedStore.shared.refresh("フォロー") } }
                return r
            }
            a.unfollow = { pid in
                let ok = await LattagFollowsS47.unfollow(uid: pid)
                if ok { Task { await FriendFeedStore.shared.refresh("フォローをやめた") } }
                return ok
            }
            a.openStory = { pid in close(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .openStoryV147, object: pid) } }
            return AnyView(FriendProfileV147View(personID: id, actions: a, onClose: close))
        })
    }
}

/// F-E-10:申請中の ボタン。押す = 確認を 出す だけ(取り消さない)。確認で「取り消す」→ 返事を 待つ(その 間は 押せない)→ true の 時だけ 表示を 変える
@MainActor @Observable
final class RequestCancelFlowV21 {
    /// 確認を 出して いる 人(nil = 出して いない)
    private(set) var confirming: String?
    /// 返事を 待って いる 間
    private(set) var busy = false

    func tap(_ id: String) { guard !busy, !id.isEmpty else { return }; confirming = id }
    func dismiss() { confirming = nil }
    /// 確認の「取り消す」。返事(true / false)。待って いる 間に もう一度 呼ばれたら nil(2回 送らない)
    func confirm(_ id: String, send: (String) async -> Bool) async -> Bool? {
        guard !busy, !id.isEmpty else { return nil }
        confirming = nil; busy = true
        let ok = await send(id)
        busy = false
        return ok
    }
}

/// F-D-08:断るの 返事が 4秒 あとに 届いた 時、まだ その 人の プロフィールを 出して いる 時 だけ 閉じる
enum FriendProfileRulesV170 {
    static func closesAfterDecline(declined: String, shown: String) -> Bool { !declined.isEmpty && declined == shown }
}
