import Foundation

// v165:友だちに なった ことが「見える」ように する。
//  ・Friend が ふえた 時(招待リンク・申請の 承認)に、アプリの 中で「〇〇と友だちになりました」を 1回だけ 出す(通知を 見逃しても 分かる)
//  ・@ID 検索の 結果の ボタン(友だち / 申請中 / 承認する / + 追加)と、見つからない 時の 文
//  ・自動で ついた ID(later_xxxxxxxx)の 判定

/// 友だちが ふえた ことの 判定と 文(画面に 依存しない)
enum FriendAnnounceRulesV165 {
    /// いまの Friend の うち、まだ 知らせて いない 人の 名前。`seen == nil`(はじめて)は ぜんぶ 知らせずに 控えるだけ
    static func newNames(current: [(uid: String, name: String)], seen: Set<String>?) -> [String] {
        guard let seen else { return [] }
        return current.filter { !seen.contains($0.uid) }.map { $0.name.isEmpty ? LTCopy.wordFriend : $0.name }
    }
    /// 「〇〇と友だちになりました」(何人か いっしょなら「A、Bと…」。3人目からは「ほか」・数は 出さない F-B-01)
    static func message(names: [String]) -> String? {
        guard !names.isEmpty else { return nil }
        let shown = names.prefix(2).joined(separator: "、") + (names.count > 2 ? String(localized: "ほか") : "")     // F-B-01:数は 出さない
        return LTCopy.friendBecame(name: shown)       // 文は 表から(F-Z-05)
    }
}

/// 知らせずみの 人と、まだ 見せて いない 知らせ(端末ごと・ログアウトで 消す)
enum FriendAnnounceStoreV165 {
    static let seenKey = "friendAnnounce.seen.v165"
    static let pendingKey = "friendAnnounce.pending.v165"
    static let newKey = "friendAnnounce.newUIDs.v165"          // 新しく 友だちに なった 人(Friends 一覧を ひらいたら 消える)

    static func seen(_ d: UserDefaults = .standard) -> Set<String>? { (d.stringArray(forKey: seenKey)).map(Set.init) }

    /// Friend の 一覧を 受けとって、あたらしい 人を「見せる 知らせ」に ためる。`announce == false` は 控えるだけ(自分で 承認した・招待を 受けた 直後)
    @discardableResult
    static func update(friends: [(uid: String, name: String)], announce: Bool = true, defaults d: UserDefaults = .standard) -> [String] {
        let prev = seen(d)
        let fresh = announce ? FriendAnnounceRulesV165.newNames(current: friends, seen: prev) : []
        if let prev { let n = friends.map(\.uid).filter { !prev.contains($0) }; if !n.isEmpty { d.set(Array(Set(d.stringArray(forKey: newKey) ?? []).union(n)).sorted(), forKey: newKey) } }
        d.set(Array((prev ?? []).union(friends.map(\.uid))).sorted(), forKey: seenKey)
        if !fresh.isEmpty { d.set((d.stringArray(forKey: pendingKey) ?? []) + fresh, forKey: pendingKey) }
        return fresh
    }
    /// 見せる 知らせを 取りだす(1回 だけ。取ったら 消える)
    static func takePendingMessage(defaults d: UserDefaults = .standard) -> String? {
        let names = d.stringArray(forKey: pendingKey) ?? []
        d.removeObject(forKey: pendingKey)
        return FriendAnnounceRulesV165.message(names: names)
    }
    static func clear(defaults d: UserDefaults = .standard) { d.removeObject(forKey: seenKey); d.removeObject(forKey: pendingKey); d.removeObject(forKey: newKey) }
    /// 「NEW」を 付ける 人
    static func newUIDs(_ d: UserDefaults = .standard) -> Set<String> { Set(d.stringArray(forKey: newKey) ?? []) }
    /// Friends 一覧を ひらいた(NEW を 消す)
    static func clearNew(_ d: UserDefaults = .standard) { d.removeObject(forKey: newKey) }
}

extension Notification.Name {
    /// Friend が ふえた(知らせる ものが ある)。Home が 受けて トーストを 出す
    static let lattagFriendAnnounce = Notification.Name("lattagFriendAnnounce")
}

/// @ID 検索の 結果の 見せ方
enum SearchRelationV165 {
    enum Kind: Equatable { case friend, requested, incoming, add }
    /// relation は サーバーの 値(me / friend / requested / incoming / none)
    static func kind(relation: String?, sent: Bool, accepted: Bool, knownFriend: Bool) -> Kind {
        if accepted || knownFriend || relation == "friend" { return .friend }
        if relation == "incoming" { return .incoming }
        if sent || relation == "requested" { return .requested }
        return .add
    }
    static func label(_ k: Kind) -> String {
        switch k { case .friend: LTCopy.wordFriend; case .requested: LTCopy.actionRequested; case .incoming: LTCopy.actionApprove; case .add: LTCopy.actionRequest }
    }
    static var notFound: String { LTCopy.friendSearchNotFound }
}

/// 自動で ついた ID(`later_` + 英数字 8文字)
enum AutoHandleV165 {
    static func isAuto(_ handle: String) -> Bool {
        let h = handle.lowercased()
        guard h.hasPrefix("later_"), h.count == 14 else { return false }
        return h.dropFirst(6).allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}

extension LattagFriends {
    /// 相手からの 申請(自分あて)を 承認する。申請の id は 一覧から さがす。承認したら Friend 一覧も 取りなおす(知らせは 出さない = 自分で 押した ので)
    static func acceptIncoming(fromUID uid: String) async -> Bool {
        guard let reqs = await incoming(), let r = reqs.first(where: { $0.user.uid == uid }) else { return false }
        guard await accept(requestID: r.id) else { return false }
        await FriendFeedStore.shared.refreshRoster(announce: false)
        await FriendFeedStore.shared.refresh("承認")
        return true
    }
}

#if DEBUG
import SwiftUI
import SwiftData

/// DEBUG「友だちに なった ことが 見える」確認用(起動引数 `-debugRoute friendnotice165 -devUID sim_…`)。dev サーバーの 本物の 部品を つかう。
///  `-debugV165Mode search -debugV165Seed <ID>`:@ID 検索(本物の 検索欄 = FriendsV68View)
///  `-debugV165Mode namesearch -debugV165Seed たつ`:名前 か @ID の 検索(見本の 4人 ・ 通信 しない。`zzz` で 見つからない)
///  `-debugV165Mode invite -debugV165Code <コード>`:招待リンクを ひらいた 側の カード(本物の InviteLinkSheetV153)
///  `-debugV165Mode announce`:Friend 一覧を 取りなおして「〇〇と友だちになりました」を 出す(`-debugV165Reset YES` で 控えを 消す)
struct FriendNoticeDebugV165: View {
    /// 名前 か @ID の 検索の 見本(申請 ・ 承認 ・ 申請中 ・ 友だち)
    static let nameSamples: [UserDirectoryService.Hit] = [("北川たつき", "tatsuki_k", "none", UserDirectoryService.Hit.Kind.name), ("タツヤ", "tatsuya.m", "incoming", .name), ("たつみ", "tatsumi_22", "requested", .name), ("Tatsuo", "tatsuo", "none", .name)].map { n, h, r, k in
        var p = UserDirectoryService.DirectoryProfile(id: LattagFriends.uuid(for: "sim_" + h), name: n, username: h, bio: "", avatarData: nil, cloudKitUserRecordName: "sim_" + h)
        p.relation = r
        return .init(profile: p, kind: k)
    }
    @State private var toast: String?
    @State private var roster: [String] = []
    private var mode: String { UserDefaults.standard.string(forKey: "debugV165Mode") ?? "announce" }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            switch mode {
            case "search":
                // F-D-22:本物の 検索欄(Friends の 上)に @ID を 入れて「検索」を 押した 所
                FriendsV68View(myName: "じぶん", friends: [], groups: [], onClose: {}, injectedRequests: [], debugSearchSeed: UserDefaults.standard.string(forKey: "debugV165Seed") ?? "")
                    .modelContainer(for: [UserProfile.self, LaterGroup.self], inMemory: true)
            case "namesearch":
                FriendsV68View(myName: "じぶん", friends: [], groups: [], onClose: {}, injectedRequests: [], debugSearchSeed: UserDefaults.standard.string(forKey: "debugV165Seed") ?? "たつ", debugSearchHits: Self.nameSamples)
                    .modelContainer(for: [UserProfile.self, LaterGroup.self], inMemory: true)
            case "invite":
                InviteLinkSheetV153(code: UserDefaults.standard.string(forKey: "debugV165Code") ?? "")
            default:
                VStack(alignment: .leading, spacing: 10) {
                    Text("Friends(いまの一覧)").font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(.gray)
                    ForEach(roster, id: \.self) { Text($0).font(.system(size: 20, weight: .heavy)).foregroundStyle(.white) }
                    if roster.isEmpty { Text("(まだいない)").foregroundStyle(.gray) }
                    Spacer()
                }.padding(24).padding(.top, 120).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let toast {
                Text(toast).font(.system(size: 15, weight: .heavy)).foregroundStyle(.black).padding(.horizontal, 18).frame(height: 44).background(Color(red: 0.78, green: 0.95, blue: 0.35), in: Capsule()).padding(.top, 70).transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: .lattagFriendAnnounce)) { _ in announce() }
        .task {
            if UserDefaults.standard.bool(forKey: "debugV165Reset") { FriendAnnounceStoreV165.clear() }
            if mode == "announce" {
                await FriendFeedStore.shared.refreshRoster()
                roster = (FriendFeedStore.shared.roster?.friends ?? []).map { "\($0.name)  @\($0.handle)" }
                announce()
            }
        }
    }
    private func announce() {
        if let m = FriendAnnounceStoreV165.takePendingMessage() { withAnimation { toast = m } }
    }
}
#endif
