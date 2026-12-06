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
    var onChanged: () -> Void = {}
    var onOpenFriends: () -> Void = {}
    var onOpenChat: (_ friendID: String, _ name: String) -> Void = { _, _ in }
    /// DEBUG の 見本どり 用(本番は nil ・ サーバーと CloudKit から とる)
    var injectedRows: [Row]? = nil
    @Environment(\.dismiss) private var dismiss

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
    @State private var loadFailed = false            // F-G-04:申請を 読めなかった(「まだ通知はありません」と 言わない)
    /// 前に 読めた 申請(読めない 時に 空に しない)。アプリが 動いて いる 間だけ
    private static var lastRequests: [FriendRequests.Request]?
    @State private var burst: String?
    @State private var profileID: String?          // v147 S5
    @State private var approving: Set<String> = []  // F-D-02:承認の 返事を 待って いる 行(その 間は × と プロフィールを ひらく を 止める)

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
            HStack {
                Button { dismiss() } label: { Text("とじる").font(Typo.ui(700, 15)).foregroundStyle(.white).frame(height: 44).padding(.horizontal, 4) }.buttonStyle(.plain)
                Spacer()
                Button { LTHaptics.play(.tap); onOpenFriends() } label: {
                    Image(systemName: "person.badge.plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(Color.white.opacity(0.08), in: Circle())
                        .overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 0.8))
                        .frame(width: 48, height: 48).contentShape(Circle())
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("友だちをさがす")
            }.padding(.horizontal, 12).overlay(Text("NOTIFICATIONS").font(LTFont.display(24)).foregroundStyle(.white).allowsHitTesting(false))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let card = InboxRulesV136.permissionCard(perm) { permissionCardView(card) }
                    if !loading, loadFailed { LoadFailedBarV170 { Task { await load() } } }
                    if loading { ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 60) }
                    else if LoadStateRulesV170.showsEmpty(isEmpty: friendRows.isEmpty && tripRows.isEmpty && !hasPast, failed: loadFailed) { empty }
                    if !friendRows.isEmpty {
                        sectionTitle(LTCopy.friendRequests)
                        ForEach(friendRows) { r in row(r).transition(.opacity.combined(with: .offset(x: -40))) }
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
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .task { perm = await NotifPermission.current(); await load() }
        .onChange(of: scenePhase) { _, p in if p == .active { Task { perm = await NotifPermission.current() } } }
        .onReceive(NotificationCenter.default.publisher(for: ConnectivityMonitor.changed)) { n in     // F-G-04:電波が もどったら 取りなおす
            if loadFailed, n.userInfo?["online"] as? Bool ?? false { Task { await load() } }
        }
    }

    private var friendRows: [Row] { rows.filter { $0.kind == .friend && $0.state != .gone } }
    private var tripRows: [Row] { rows.filter { $0.kind == .trip && $0.state != .gone } }
    private var pastShown: [Past] { past.filter { InboxRulesV136.bucket(of: $0.date, now: Date()) != nil } }
    private var hasPast: Bool { !pastShown.isEmpty }

    private func sectionTitle(_ t: String) -> some View {
        Text(t).font(Typo.ui(800, 12)).tracking(0.8).foregroundStyle(HV.gray).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
    }

    private func permissionCardView(_ c: InboxRulesV136.PermissionCard) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(c.title).font(Typo.ui(800, 16)).foregroundStyle(.white)
            Text(c.body).font(Typo.ui(500, 13)).foregroundStyle(HV.gray).fixedSize(horizontal: false, vertical: true)
            PopButton(title: c.button, kind: .lime, small: true) { permissionTapped(c.action) }.padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 22))
    }

    private func permissionTapped(_ a: InboxRulesV136.PermissionAction) {
        Haptics.play(.pop)
        switch a {
        case .turnOn:
            Task { await NotifAskCenter.shared.accept(); perm = await NotifPermission.current() }   // 「許可しない」なら .off → ボタンが「設定をひらく」に かわる
        case .openSettings:
            if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "bell").font(.system(size: 36, weight: .regular)).foregroundStyle(HV.gray)
            Text(InboxRulesV136.emptyTitle).font(Typo.ui(800, 16)).foregroundStyle(.white)
            VStack(spacing: 4) {
                ForEach(InboxRulesV136.comingLines, id: \.self) { Text($0).font(Typo.ui(500, 13)).foregroundStyle(HV.gray) }
            }.padding(.top, 6)
        }.frame(maxWidth: .infinity).padding(.top, 50)
    }

    private func openProfile(of r: Row) {
        guard let q = r.request, !approving.contains(r.id) else { return }      // 承認の 返事を 待つ 間は ひらかない(2つめの 承認を 送らない)
        PeopleStoreV147.shared.upsert(PersonV147(id: q.fromUserID, name: r.title, handle: q.fromUsername.isEmpty ? nil : q.fromUsername, relation: .incoming))
        LTHaptics.play(.tap); profileID = q.fromUserID
    }

    private func row(_ r: Row) -> some View {
        let done = r.state == .done
        return HStack(spacing: 12) {
            if r.kind == .friend {
                // v147 S4/S5:通知の アイコンも 同じ 部品(AvatarViewV147)。押すと その 人の プロフィール
                RequestAvatarV152(name: r.title, id: r.request?.fromUserID ?? r.id, image: nil, size: 48)      // v152:ライムの 輪
                    .frame(width: 54, height: 54).contentShape(Circle())
                    .onTapGesture { openProfile(of: r) }
            } else {
                RoundedRectangle(cornerRadius: 10).fill(LTColor.surface4).frame(width: 48, height: 60)
                    .overlay(alignment: .bottomTrailing) { Image(systemName: "suitcase.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(HV.ink).frame(width: 20, height: 20).background(HV.lime, in: Circle()).offset(x: 5, y: 5) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(r.title).font(Typo.ui(800, 16)).foregroundStyle(.white).lineLimit(1)
                if done { Text(r.kind == .friend ? "友だちになりました" : "参加しました").font(Typo.ui(600, 12)).foregroundStyle(HV.lime).fixedSize(horizontal: false, vertical: true) }
                else {
                    if !r.handle.isEmpty { Text("@\(r.handle)").font(Typo.ui(600, 12)).foregroundStyle(HV.gray).lineLimit(1) }
                    Text(r.sub).font(Typo.ui(500, 12)).foregroundStyle(HV.gray).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            .onTapGesture { if r.kind == .friend, !done { openProfile(of: r) } }       // v152:行の どこを 押しても プロフィール
            Spacer(minLength: 4)
            if done {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .black)).foregroundStyle(HV.ink).frame(width: 40, height: 40).background(HV.lime, in: Circle())
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                Button { dismissRow(r) } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(HV.gray).frame(width: 44, height: 44) }.buttonStyle(.plain)
                    .disabled(approving.contains(r.id)).accessibilityLabel("消す")
                if r.expired {
                    PopButton(title: "KEYで入る", kind: .lime, small: true) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.passphrase) } }
                } else if r.kind == .friend, let req = r.request {
                    // F-D-02:返事が 来て 承認できて から「友だちになりました」(失敗は そのまま + 1行)。
                    // 振動は 前の まま(押した 時 .pop = PopButton と 同じ ・ 成功は Haptics .success)。返事を 待つ 間は × と 行の タップを 止める
                    FriendActionButtonV165(title: LTCopy.actionApprove, pressHaptic: .pop, perform: { await FriendRequests.respond(to: req, accept: true, myName: myName) },
                                           onSuccess: { approved(r) }, onBusyChange: { setApproving(r.id, $0) }) { busy in PopButtonLabel(title: LTCopy.actionApprove, small: true, busy: busy) }
                        .buttonStyle(PopPressStyle()).frame(minHeight: 44)
                } else {
                    // Trip:入る 画面へ わたす だけ。「参加しました」は 入れた あと(InboxTripJoinV108)
                    LTToastReader { toast in PopButton(title: "参加", kind: .lime, small: true) { join(r, notice: { toast($0, kind: .error) }) } }
                }
            }
        }
        .padding(12).background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(HV.lime, lineWidth: (done || r.pinned) ? 1.5 : 0))
        .overlay(alignment: .trailing) { if burst == r.id { Dots().offset(x: -30) } }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: done)
    }

    private func pastRow(_ p: Past) -> some View {
        HStack(spacing: 12) {
            Image(systemName: p.kind == "friend" ? "person.fill" : "suitcase.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(HV.gray).frame(width: 36, height: 36).background(Color.white.opacity(0.08), in: Circle())
            Text(p.text).font(Typo.ui(600, 14)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
            Spacer()
            if p.kind == "friend", !p.otherID.isEmpty {
                Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onOpenChat(p.otherID, p.name) } } label: { Image(systemName: "bubble.left").font(.system(size: 15, weight: .semibold)).foregroundStyle(HV.lime).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("チャット")
            }
        }.padding(.horizontal, 12).padding(.vertical, 4)
    }

    // MARK: データ

    private func load() async {
        if let injectedRows { rows = injectedRows; loading = false; return }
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

    private func dismissRow(_ r: Row) {
        guard !approving.contains(r.id) else { return }      // 承認の 返事を 待つ 間は 消さない(承認と 削除を 両方 送らない)
        Haptics.play(.tick)
        if let req = r.request { Task { _ = await FriendRequests.respond(to: req, accept: false, myName: myName); onChanged() } }
        if let card = r.card { InviteCardStore.set(.declined, for: card.id) }
        withAnimation(.easeIn(duration: 0.26)) { mark(r, .gone) }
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
                    Circle().fill(HV.lime).frame(width: 6, height: 6)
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
