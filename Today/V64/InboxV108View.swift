import SwiftUI

/// v109 §3-2:Trip の リンク(`/t/<トークン または KEY>`)を ひらいた 時の 受け渡し。ログイン前は おぼえて おく。
enum TripLinkInbox {
    static let key = "pendingTripLinkToken"
    static var pending: String? { let t = UserDefaults.standard.string(forKey: key) ?? ""; return t.isEmpty ? nil : t }
    static func set(_ token: String) { UserDefaults.standard.set(token, forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
extension Notification.Name { static let tripLinkOpened = Notification.Name("tripLinkOpened") }

/// v108 §3:お知らせ(Friend申請 + Trip の 招待)。Worker が できるまでは 今の CloudKit の 申請で 動かす(v108 つなぎ)。
struct InboxV108View: View {
    let myName: String
    /// F-F-09:申請の 通知を 押して ひらいた 時の 相手(その 行へ スクロールして ライムの ふちで 示す)
    var focusUserID: String? = nil
    var onChanged: () -> Void = {}
    var onOpenFriends: () -> Void = {}
    var onOpenChat: (_ friendID: String, _ name: String) -> Void = { _, _ in }
    /// DEBUG の 見本どり 用(本番は nil ・ サーバーと CloudKit から とる)
    var injectedRows: [Row]? = nil
    /// 段階47:DEBUG の 見本の 新しい フォロワー(本番は nil ・ サーバーから)
    var injectedFollowers: [LattagFollowsS47.Person]? = nil
    @Environment(\.dismiss) private var dismiss
    /// F-G-07:iOS の ダイアログで 断った 直後
    @State private var permDenied = false

    enum Kind { case friend, trip }
    struct Row: Identifiable, Equatable {
        let id: String
        let kind: Kind
        var title: String
        var sub: String
        var handle: String = ""
        var request: FriendRequests.Request?
        var card: FriendInviteCard?
        var linkURL: URL?
        var pinned = false
        var expired = false
        var state: State = .pending
        enum State { case pending, done, gone }
        static func == (a: Row, b: Row) -> Bool { a.id == b.id && a.state == b.state }
    }
    struct Past: Codable, Identifiable { var id = UUID().uuidString; var text: String; var kind: String; var otherID: String; var name: String; var date: Date }

    @State private var perm: NotifPermission = .on
    @Environment(\.scenePhase) private var scenePhase
    @State private var rows: [Row] = []
    @State private var past: [Past] = Self.loadPast()
    @State private var loading = true
    @State private var loadInFlight = false
    @State private var loadFailed = false            // F-G-04:申請を 読めなかった(「まだ通知はありません」と 言わない)
    /// 前に 読めた 申請(読めない 時に 空に しない)。アプリが 動いて いる 間だけ
    private static var lastRequests: [FriendRequests.Request]?
    @State private var burst: String?
    @State private var profileID: String?          // v147 S5
    @State private var approving: Set<String> = []  // F-D-02:承認の 返事を 待って いる 行(その 間は × と プロフィールを ひらく を 止める)
    @State private var newFollowers: [LattagFollowsS47.Person] = []   // 段階47:7日 以内に フォローした 人(承認 なし ・ バッジに 数えない)

    private static let pastKey = "inboxPastV108"
    private static func loadPast() -> [Past] {
        let all = (UserDefaults.standard.data(forKey: pastKey)).flatMap { try? JSONDecoder().decode([Past].self, from: $0) } ?? []
        return all.filter { Date().timeIntervalSince($0.date) < 30 * 86400 }
    }
    private func savePast() { UserDefaults.standard.set(try? JSONEncoder().encode(past), forKey: Self.pastKey) }
    /// 画面の 外から 履歴に 1行 たす(Trip に 入れた あと = InboxTripJoinV108)
    static func appendPast(_ p: Past, defaults: UserDefaults = .standard) {
        var all = storedPast(defaults: defaults)
        all.insert(p, at: 0)
        defaults.set(try? JSONEncoder().encode(all), forKey: pastKey)
    }
    static func storedPast(defaults: UserDefaults = .standard) -> [Past] {
        (defaults.data(forKey: pastKey)).flatMap { try? JSONDecoder().decode([Past].self, from: $0) } ?? []
    }

    var body: some View { content.friendActionNoticeHostV165().friendProfileCoverV147(id: $profileID) }

    private var content: some View {
        VStack(spacing: 0) {
            // F-D-08:頭は Friends シートと 同じ 形(左に 大きな 題 ・ 右に 丸い ボタン)。字と 色は LTFont ・ LTColor
            HStack(spacing: 8) {
                DisplayTitle(text: "Notifications", size: 44).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                Button { LTHaptics.play(.tap); onOpenFriends() } label: {
                    Image(systemName: "person.badge.plus").font(.system(size: 17, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("友だちをさがす")
                Button { LTHaptics.play(.tap); dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("閉じる")
            }.padding(.horizontal, 18).padding(.top, 14)
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let card = InboxRulesV136.permissionCard(perm) { permissionCardView(card) }
                    if !loading, loadFailed { LoadFailedBarV170 { Task { await load() } } }
                    if loading { LoadingSkeletonV171(rows: 3, onRetry: { Task { await load() } }).padding(.top, 8) }     // 段階20(F-G-11):形の 見本 ・ 5秒で［もう一度］
                    else if LoadStateRulesV170.showsEmpty(isEmpty: friendRows.isEmpty && tripRows.isEmpty && !hasPast && newFollowers.isEmpty, failed: loadFailed) { empty }
                    if !friendRows.isEmpty {
                        sectionTitle(LTCopy.friendRequests)
                        ForEach(friendRows) { r in row(r).id(r.id).transition(.opacity.combined(with: .offset(x: -40))) }
                    }
                    if !newFollowers.isEmpty {                                   // 段階47:フォローされました(押すと プロフィール)
                        sectionTitle(LTCopy.publicFollowers)
                        ForEach(newFollowers) { f in
                            NewFollowerRowS47(person: f) {
                                PeopleStoreV147.shared.upsert(PersonV147(id: f.uid, name: f.displayName, handle: f.handle, relation: .none))
                                profileID = f.uid
                            }
                        }
                    }
                    if !tripRows.isEmpty {
                        sectionTitle("Tripの招待")
                        ForEach(tripRows) { r in row(r).transition(.opacity.combined(with: .offset(x: -40))) }
                    }
                    ForEach(InboxRulesV136.Bucket.allCases, id: \.self) { b in
                        let items = pastShown.filter { InboxRulesV136.bucket(of: $0.date, now: Date()) == b }
                        if !items.isEmpty {
                            sectionTitle(b.title)
                            ForEach(items) { p in pastRow(p) }
                        }
                    }
                }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 40)
            }
            .onChange(of: highlightID) { _, id in        // F-F-09:通知の 相手の 行へ
                guard let id else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: .center) } }
            }
            }
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .task { perm = await NotifPermission.current(); await load() }
        .onChange(of: scenePhase) { _, p in if p == .active { Task { perm = await NotifPermission.current() } } }
        .onReceive(NotificationCenter.default.publisher(for: ConnectivityMonitor.changed)) { n in     // F-G-04:電波が もどったら 取りなおす
            if loadFailed, n.userInfo?["online"] as? Bool ?? false { Task { await load() } }
        }
    }

    /// F-F-09:通知から 来た 相手の 申請の 行
    private var highlightID: String? {
        guard let focusUserID, !focusUserID.isEmpty else { return nil }
        return friendRows.first { $0.request?.fromUserID == focusUserID }?.id
    }

    private var friendRows: [Row] { rows.filter { $0.kind == .friend && $0.state != .gone } }
    private var tripRows: [Row] { rows.filter { $0.kind == .trip && $0.state != .gone } }
    private var pastShown: [Past] { past.filter { InboxRulesV136.bucket(of: $0.date, now: Date()) != nil } }
    private var hasPast: Bool { !pastShown.isEmpty }

    private func sectionTitle(_ t: String) -> some View {
        Text(t).font(LTFont.ui(12, weight: .heavy)).tracking(0.8).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
    }

    private func permissionCardView(_ c: InboxRulesV136.PermissionCard) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(c.title).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
            Text(c.body).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
            PopButton(title: c.button, kind: .lime, small: true) { permissionTapped(c.action) }.padding(.top, 8)
            if permDenied, c.action == .openSettings {
                Text(LTCopy.notifDeniedHint).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 22))
    }

    private func permissionTapped(_ a: InboxRulesV136.PermissionAction) {
        Haptics.play(.pop)
        switch a {
        case .turnOn:
            Task {                                                                              // 「許可しない」なら .off → ボタンが「設定をひらく」に かわる
                let r = await NotifAskCenter.shared.accept()
                perm = await NotifPermission.current()
                if r == .denied { permDenied = true; AccessibilityNotification.Announcement(LTCopy.notifDeniedHint).post() }   // F-G-07:直す 道を 1行
            }
        case .openSettings:
            if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "bell").font(.system(size: 36, weight: .regular)).foregroundStyle(LTColor.ink2)
            Text(InboxRulesV136.emptyTitle).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
            VStack(spacing: 4) {
                ForEach(InboxRulesV136.comingLines, id: \.self) { Text($0).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2) }
            }.padding(.top, 6)
        }.frame(maxWidth: .infinity).padding(.top, 50)
    }

    private func openProfile(of r: Row) {
        guard let q = r.request, !approving.contains(r.id) else { return }      // 承認の 返事を 待つ 間は ひらかない(2つめの 承認を 送らない)
        PeopleStoreV147.shared.upsert(PersonV147(id: q.fromUserID, name: r.title, handle: q.fromUsername.isEmpty ? nil : q.fromUsername, relation: .incoming))
        LTHaptics.play(.tap); profileID = q.fromUserID
    }

    @ViewBuilder private func row(_ r: Row) -> some View {
        let done = r.state == .done
        Group {
            if r.kind == .friend, let req = r.request {
                // F-D-08:申請の 行は 1つの 部品(Friends シートと 同じ 並び ・［断る］は 4秒 もどせる)。F-D-15:共通の 友だちの 顔
                FriendRequestRowV170(id: req.fromUserID, name: r.title, handle: r.handle, sub: r.sub,
                                     mutual: req.mutual.map(MutualFriendsV152.Face.from), avatarSize: 48, done: done,
                                     approve: { await FriendRequests.respond(to: req, accept: true, myName: myName) },
                                     onApproved: { approved(r) },
                                     decline: { await FriendRequests.respond(to: req, accept: false, myName: myName) },
                                     onDeclined: { declined(r) },
                                     onOpenProfile: { openProfile(of: r) },
                                     onBusyChange: { setApproving(r.id, $0) })
            } else {
                tripRow(r, done: done)
            }
        }
        .padding(12).background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(LTColor.lime, lineWidth: (done || r.pinned || r.id == highlightID) ? 1.5 : 0))
        .overlay(alignment: .trailing) { if burst == r.id { Dots().offset(x: -30) } }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: done)
    }

    /// Trip の 招待の 行(字と 色は LTFont ・ LTColor)
    private func tripRow(_ r: Row, done: Bool) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10).fill(LTColor.surface4).frame(width: 48, height: 60)
                .overlay(alignment: .bottomTrailing) { Image(systemName: "suitcase.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(LTColor.limeInk).frame(width: 20, height: 20).background(LTColor.lime, in: Circle()).offset(x: 5, y: 5) }
            VStack(alignment: .leading, spacing: 2) {
                Text(r.title).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                if done { Text("参加しました").font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.lime).fixedSize(horizontal: false, vertical: true) }
                else { Text(r.sub).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 4)
            if done {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .black)).foregroundStyle(LTColor.limeInk).frame(width: 40, height: 40).background(LTColor.lime, in: Circle())
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                Button { dismissRow(r) } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(LTColor.ink2).frame(width: 44, height: 44) }.buttonStyle(.plain)
                    .accessibilityLabel("消す")
                if r.expired {
                    PopButton(title: "KEYで入る", kind: .lime, small: true) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.passphrase) } }
                } else {
                    // Trip:入る 画面へ わたす だけ。「参加しました」は 入れた あと(InboxTripJoinV108)
                    LTToastReader { toast in PopButton(title: "参加", kind: .lime, small: true) { join(r, notice: { toast($0, kind: .error) }) } }
                }
            }
        }
    }

    private func pastRow(_ p: Past) -> some View {
        HStack(spacing: 12) {
            Image(systemName: p.kind == "friend" ? "person.fill" : "suitcase.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(LTColor.ink2).frame(width: 36, height: 36).background(Color.white.opacity(0.08), in: Circle())
            Text(p.text).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink).lineLimit(2)
            Spacer()
            if p.kind == "friend", !p.otherID.isEmpty, DirectMessages.isEnabled {      // 段階51:DM が 閉じて いる 間は 吹き出しを 出さない
                Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onOpenChat(p.otherID, p.name) } } label: { Image(systemName: "bubble.left").font(.system(size: 15, weight: .semibold)).foregroundStyle(LTColor.lime).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("チャット")
            }
        }.padding(.horizontal, 12).padding(.vertical, 4)
    }

    // MARK: データ

    private func load() async {
        // 段階20:読みこみ中の［もう一度］や 電波の もどりで 2重に 走らせない(Trip の リンクを 2回 読まない)
        guard !loadInFlight else { return }
        loadInFlight = true
        defer { loadInFlight = false }
        if let injectedRows { rows = injectedRows; newFollowers = injectedFollowers ?? []; loading = false; return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugInboxFailed") { rows = []; loadFailed = true; loading = false; return }   // 見本どり 用
        #endif
        // F-G-04:読めなかった 時は 前に 読めた 分を のこして［もう一度］
        let r = LoadStateRulesV170.merge(previous: Self.lastRequests, result: await FriendRequests.incomingResult())
        if !r.failed { Self.lastRequests = r.value }
        loadFailed = r.failed
        let reqs = r.value ?? []
        let invites = await FriendCloud.inbox().filter { $0.status == .pending }
        var linkRow: Row?
        if let token = TripLinkInbox.pending {
            // F-F-19:/t/<KEY> の KEY で 探す。前の 版の later-social の トークンは 読むだけで KEY と Trip の 名前に する
            let w = await TripLinkV143.key(forToken: token)
            if let url = try? await GroupInviteService.resolve(passphrase: w.key, timeout: 10) {
                let name = (w.groupName ?? "").isEmpty ? "Tripに招待されました" : "『\(w.groupName!)』に招待"
                let from = (w.fromName ?? "").isEmpty ? "" : "\(w.fromName!)から・"
                linkRow = Row(id: "l-" + token, kind: .trip, title: name, sub: from + "参加のまえにたしかめてください", linkURL: url, pinned: true)
            } else {
                linkRow = Row(id: "l-" + token, kind: .trip, title: "リンクの期限が切れました", sub: "もう一度送ってもらってください", pinned: true, expired: true)
            }
            TripLinkInbox.clear()
        }
        var out: [Row] = reqs.map(Self.row(request:))
        out += invites.map(Self.row(card:))
        if let linkRow { out.insert(linkRow, at: 0) }
        rows = out; loading = false
        await loadNewFollowers()
    }

    /// 段階47:公開垢 だけ。7日 以内の フォロワー(友だちは のぞく)。読めない 時は 前の まま
    private func loadNewFollowers() async {
        guard SocialBackend.isAPI, MyVisibilityS47.shared.isPublic, let page = await LattagFollowsS47.followers() else { if !MyVisibilityS47.shared.isPublic { newFollowers = [] }; return }
        let friends = Set(FriendFeedStore.shared.roster?.friends.map(\.uid) ?? [])
        newFollowers = PublicRulesS47.newFollowers(page.all, now: Date(), friendIDs: friends)
    }

    static func row(request r: FriendRequests.Request) -> Row {
        Row(id: "f-" + r.id, kind: .friend, title: r.fromName.isEmpty ? LTCopy.wordFriend : r.fromName, sub: LTCopy.friendRequestSub(ago: Self.ago(r.createdAt)), handle: r.fromUsername, request: r)
    }

    static func row(card c: FriendInviteCard) -> Row {
        Row(id: "t-" + c.id, kind: .trip, title: "『\(c.groupName)』に招待", sub: "\(c.fromName)から・\(c.memberCount)人", card: c)
    }

    private static func ago(_ d: Date) -> String {
        let s = Int(Date().timeIntervalSince(d))
        if s < 3600 { return "\(max(1, s / 60))分" }
        if s < 86400 { return "\(s / 3600)h" }
        return "\(s / 86400)日"
    }

    /// F-D-02:承認の 返事を 待つ 間(FriendActionButtonV165 の onBusyChange)
    private func setApproving(_ id: String, _ on: Bool) {
        if on { approving.insert(id) } else { approving.remove(id) }
    }

    /// 承認の 返事が 来た 時に「友だちになりました」に して よい 行か。待つ 間に 消えた(.gone)行・もう 終わった 行は よみがえらせない
    static func approvalLands(on state: Row.State?) -> Bool { state == .pending }

    /// F-D-02:サーバーが 承認を 受けた あと だけ(振動は FriendActionButtonV165 が 鳴らす)
    private func approved(_ r: Row) {
        guard Self.approvalLands(on: rows.first(where: { $0.id == r.id })?.state) else { return }
        mark(r, .done)
        finish(r, text: "\(r.title)と友だちになりました", kind: "friend", other: r.request?.fromUserID ?? "")
        onChanged()
    }

    /// F-D-02:Trip の 招待は 入る 画面(JoinFlowView)へ わたす だけ。ここでは 成功の 振動も「参加しました」も 出さない。
    /// 入れたら(.groupJoined)InboxTripJoinV108 が 履歴に「『名前』に参加しました」を のこし、カードを 参加ずみに する。入らなければ 行は のこる
    private func join(_ r: Row, notice: (String) -> Void) {
        var target: URL?
        if let url = r.linkURL {
            InboxTripJoinV108.expect(url, cardID: nil); target = url
        } else if let card = r.card {
            guard let url = card.shareURL else {
                // 振動だけに しない(1行も 出す)。warn は PopButton の pop の あと(40ms の 間引きで 消えない ように)
                DispatchQueue.main.asyncAfter(deadline: .now() + FriendActionRunnerV165.resultGap) { Haptics.play(.warn) }
                notice(InboxTripJoinV108.unusableText); return
            }
            InboxTripJoinV108.expect(url, cardID: card.id); target = url
        }
        guard let target else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.link(target)) }
    }

    /// Trip の 招待を 消す(友だちの 申請は FriendRequestRowV170 の［断る］)
    private func dismissRow(_ r: Row) {
        Haptics.play(.tick)
        if let card = r.card { InviteCardStore.set(.declined, for: card.id) }
        withAnimation(.easeIn(duration: 0.26)) { mark(r, .gone) }
    }

    /// F-D-08:断るを サーバーが 受けた あと(4秒 もどせる 間の あと)。相手には 知らせない
    private func declined(_ r: Row) {
        withAnimation(.easeIn(duration: 0.26)) { mark(r, .gone) }
        onChanged()
    }

    private func mark(_ r: Row, _ s: Row.State) {
        if let i = rows.firstIndex(where: { $0.id == r.id }) { rows[i].state = s }
        if s == .done { burst = r.id; DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { burst = nil } }
    }

    private func finish(_ r: Row, text: String, kind: String, other: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.easeOut(duration: 0.3)) {
                mark(r, .gone)
                past.insert(Past(text: text, kind: kind, otherID: other, name: r.title, date: Date()), at: 0)
                savePast()
            }
        }
    }

    /// ライムの 点が 7つ はじける
    private struct Dots: View {
        @State private var go = false
        var body: some View {
            ZStack {
                ForEach(0..<7, id: \.self) { i in
                    let a = Double(i) / 7 * 2 * .pi
                    Circle().fill(LTColor.lime).frame(width: 6, height: 6)
                        .offset(x: go ? cos(a) * 34 : 0, y: go ? sin(a) * 34 : 0).opacity(go ? 0 : 1)
                }
            }.onAppear { withAnimation(.easeOut(duration: 0.6)) { go = true } }.allowsHitTesting(false)
        }
    }
}

// MARK: - F-D-02:Trip の 招待は 入れた あとで「参加しました」

/// お知らせの Trip の 行は、入る 画面(JoinFlowView)で 本当に 入れた あと(`.groupJoined`)に はじめて 履歴に「『名前』に参加しました」を のこす。
/// 入らなかった(やめた・失敗した)時は 何も のこさず、カードも 招待の まま(もう一度 お知らせから 入れる)。
/// もう 入って いた(`.groupJoinAlreadyMember`)時は カードを 参加ずみに して お知らせと ベルの 数から 消す だけ(「参加しました」は 書かない)
@MainActor
enum InboxTripJoinV108 {
    /// 招待カードに 入る ための リンクが ない 時の 1行(DESIGN_SPEC 7.5「使えないリンク」)
    static let unusableText = "このリンクは使えません"

    private(set) static var pending: [URL: String?] = [:]      // 入る 画面へ わたした 招待(リンク → カードの id)
    private static var observers: [NSObjectProtocol] = []

    /// 入る 画面へ わたす 前に おぼえる
    static func expect(_ url: URL, cardID: String?) {
        pending[url] = .some(cardID)
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .groupJoined, object: nil, queue: .main) { note in
            let url = note.userInfo?["shareURL"] as? URL
            let name = note.userInfo?["name"] as? String ?? ""
            MainActor.assumeIsolated { _ = joined(url: url, name: name) }
        })
        observers.append(center.addObserver(forName: .groupJoinAlreadyMember, object: nil, queue: .main) { note in
            let url = note.userInfo?["shareURL"] as? URL
            MainActor.assumeIsolated { _ = alreadyMember(url: url) }
        })
    }

    /// 入れた 時(`.groupJoined`)。わたして いた 招待なら 履歴に 1行 + カードを 参加ずみに。返り値:のこしたか
    @discardableResult
    static func joined(url: URL?, name: String, defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        guard let url, let entry = pending.removeValue(forKey: url) else { return false }
        if let id = entry { InviteCardStore.set(.accepted, for: id, defaults: defaults) }
        InboxV108View.appendPast(.init(text: joinedText(name), kind: "trip", otherID: "", name: name, date: now), defaults: defaults)
        return true
    }

    /// 入る 画面で「もう 入っています」だった 時。わたして いた 招待なら カードを 参加ずみに(お知らせと ベルの 数から 消える)。
    /// 今 入った わけでは ない ので 履歴に「参加しました」は 書かない。返り値:かたづけたか
    @discardableResult
    static func alreadyMember(url: URL?, defaults: UserDefaults = .standard) -> Bool {
        guard let url, let entry = pending.removeValue(forKey: url) else { return false }
        if let id = entry { InviteCardStore.set(.accepted, for: id, defaults: defaults) }
        return true
    }

    static func joinedText(_ name: String) -> String { name.isEmpty ? "Tripに参加しました" : "『\(name)』に参加しました" }

    #if DEBUG
    static func resetForTesting() { pending = [:] }
    #endif
}
