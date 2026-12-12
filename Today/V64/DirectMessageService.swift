import Foundation
import CloudKit

/// 友だちと 1対1 の チャット(DM)。段階81:lattag-server(Cloudflare Worker + D1)の `/v1/dm` だけを 使う。
/// 本人確認は Firebase の ID トークン(uid)・ 読めるのは 送った 人と 受けた 人 だけ ・ 送り主は サーバーが ログインから 決める ・
/// 友だち(相互)どうし だけ ・ 7日で サーバーから 消える ・ 友だちを やめる / ブロックで 2人の DM は 消える(v103)。
/// CloudKit の 公開DB には もう 書かない(誰でも 読める ため)。前に 書いた 分の 片づけ(`pruneOwnExpired`)だけ のこす。
enum DirectMessages {
    static let recordType = "DirectMessage"

    /// DM を 使えるか:lattag-server に つながる 版(API モード)だけ。CloudKit だけの 版では 入口を 出さない
    static var isEnabled: Bool { SocialBackend.isAPI }

    /// 自分の 発言の 送り主(サーバーは from: "me" / "them" で 返す。自分の uid は 端末に 持たない)
    static let selfID = "me"

    /// 消えるまでの 日数(画面の「7日で きえます」・ サーバーの DM_TTL_MS と 同じ)
    static let lifetime: TimeInterval = 7 * 86_400

    /// 期限を すぎた ものか(純粋な 決まり)
    static func isExpired(createdAt: Date, now: Date = Date()) -> Bool { now.timeIntervalSince(createdAt) > lifetime }

    struct Message: Identifiable, Equatable {
        let id: String
        let senderID: String
        let text: String
        let createdAt: Date
        /// サーバーの 時刻の 字(次に 読む 時の `after`)。見本は 空
        var stamp: String = ""
        /// 段階82:写真の 1通(text は 空)。nil = 字 だけ
        var photo: Photo? = nil
        /// 段階91:チャットで 送った 投稿(text は 空)。見られない 投稿は unavailable
        var post: PostRef? = nil
        /// 段階91:送信取り消し(中身は 消えて「取り消しました」の 行)
        var unsent = false

        /// 取り消しの 形(時刻 ・ 送った 人は のこす)
        func unsentCopy() -> Message { Message(id: id, senderID: senderID, text: "", createdAt: createdAt, stamp: stamp, unsent: true) }
    }

    /// 2人で 同じ 部屋の ID(順番に よらない ・ サーバーの convId と 同じ 形)
    static func conversationID(_ a: String, _ b: String) -> String { [a, b].sorted().joined(separator: "__") }

    /// 古い 順に ならべる(同時刻は id で 安定させる)
    static func ordered(_ m: [Message]) -> [Message] { m.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) } }

    /// 送れる 文字か(空白だけ ・ 長すぎは だめ。サーバーも 500字 まで)
    static func clean(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t.count > 500 ? nil : t
    }

    /// 段階51:送った あとの 下書き。**送れて から 消す**(失敗は そのまま のこす = だまって 消さない)。
    /// 送って いる 間に 書き足した 時は、書き足した 分を 消さない(送った 文と 同じ 時 だけ 空に する)
    static func draftAfterSend(current: String, sent: String, delivered: Bool) -> String {
        guard delivered else { return current }
        return clean(current) == sent ? "" : current
    }

    // MARK: 入口の 決まり(相互の 友だち だけ)

    /// 1対1 を ひらけるか:DM が 使える ・ 相手が いる ・ おたがいに 友だち(相互)の 時 だけ
    static func canChat(with uid: String, isFriend: Bool, enabled: Bool = isEnabled) -> Bool {
        enabled && !uid.isEmpty && uid != selfID && isFriend
    }

    /// 手元で わかる 相互の 友だちか(サーバーの 友だち一覧 か、読んだ プロフィール)。最後は サーバーが 決める(友だち でなければ 404)
    @MainActor static func isMutualFriend(_ uid: String) -> Bool {
        if FriendFeedStore.shared.roster?.friends.contains(where: { $0.uid == uid }) == true { return true }
        return PeopleStoreV147.shared.person(uid)?.isFriend == true
    }

    @MainActor static func canChat(with uid: String) -> Bool { canChat(with: uid, isFriend: isMutualFriend(uid)) }

    /// 名前(友だち一覧 → 人の 置き場 → 「友だち」)
    @MainActor static func name(of uid: String) -> String {
        if let n = FriendFeedStore.shared.roster?.friends.first(where: { $0.uid == uid })?.name, !n.isEmpty { return n }
        if let n = PeopleStoreV147.shared.person(uid)?.name, !n.isEmpty { return n }
        return LTCopy.wordFriend
    }

    /// いま ひらいて いる 1対1 の 相手(その 人の 通知は 画面の 上に 出さない)
    @MainActor static var openWith: String?

    // MARK: サーバーの 形

    struct Wire: Decodable, Equatable { let id: String; let from: String; let body: String; let createdAt: String; var image: WireImage? = nil; var post: PostRef? = nil; var unsent: Bool? = nil }

    static func message(_ w: Wire, other: String) -> Message {
        Message(id: w.id, senderID: w.from == "me" ? selfID : other, text: w.body, createdAt: date(w.createdAt) ?? .distantPast, stamp: w.createdAt, photo: w.unsent == true ? nil : photo(w.image), post: w.unsent == true ? nil : w.post, unsent: w.unsent == true)
    }

    /// サーバーの 時刻(`toISOString()` = 小数 3けた + Z)
    static func date(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    /// 前の 分に 新しい 分を 足す(同じ id は 1つ ・ 7日 すぎた 物は 落とす ・ 古い 順)
    static func merge(_ old: [Message], _ new: [Message], now: Date = Date()) -> [Message] {
        var byID: [String: Message] = [:]
        for m in old { byID[m.id] = m }
        for m in new {
            // 段階91:取り消しの 印(時刻の 無い 印は 前に 読んだ 1通 だけに あてる)
            if m.unsent, let prev = byID[m.id] { byID[m.id] = prev.unsentCopy(); continue }
            if m.unsent, m.createdAt == .distantPast { continue }
            byID[m.id] = m
        }
        return ordered(byID.values.filter { !isExpired(createdAt: $0.createdAt, now: now) })
    }

    /// 次に 読む 時の `after`(いちばん 新しい サーバーの 時刻)
    static func cursor(_ list: [Message]) -> String { list.map(\.stamp).filter { !$0.isEmpty }.max() ?? "" }

    /// 送る 1通の 印(8〜64字)。送れなかった 時は 同じ 印で 送り直す(サーバーが 2通に しない)
    static func newClientID() -> String { "dm-" + UUID().uuidString.lowercased() }

    // MARK: 読む ・ 送る

    enum Load: Equatable { case messages([Message]), gone, failed }
    /// rejected = 段階82:この 写真は 送れない(形 ・ 大きさ)。もう一度 しても 同じ
    enum Sent: Equatable { case sent(Message), gone, limited, rejected, failed }

    /// 読む 結果の 分け方(404 = 友だち でない ・ ブロック ・ 退会 → 会話は ない)
    static func load(error: Error) -> Load { (error as? LattagAPI.Failure)?.status == 404 ? .gone : .failed }
    static func sent(error: Error) -> Sent {
        switch (error as? LattagAPI.Failure)?.status {
        case 404: return .gone
        case 429: return .limited
        default: return .failed
        }
    }

    /// 1ページ 50通(サーバーの 上限)。`after` より 新しい 物を 古い 順に。7日分を 読みきるまで(最大 20ページ)
    static let pageSize = 50
    static func path(_ other: String) -> String { "/v1/dm/\(other)" }

    @MainActor static func fetch(with other: String, after: String = "") async -> Load {
        guard isEnabled, !other.isEmpty else { return .failed }
        struct Unsent: Decodable { let id: String; let from: String }
        struct R: Decodable { let messages: [Wire]; var unsent: [Unsent]? = nil }
        var out: [Message] = [], cursor = after
        for _ in 0..<20 {
            do {
                let r = try await LattagAPI.get(path(other), query: ["after": cursor, "limit": "\(pageSize)"], as: R.self)
                out += r.messages.map { message($0, other: other) }
                // 段階91:前に 読んだ 分の 取り消し(after より 前でも 来る)
                out += (r.unsent ?? []).map { Message(id: $0.id, senderID: $0.from == "me" ? selfID : other, text: "", createdAt: .distantPast, unsent: true) }
                guard r.messages.count >= pageSize, let last = r.messages.last?.createdAt, last > cursor else { break }
                cursor = last
            } catch { return out.isEmpty ? load(error: error) : .messages(out) }
        }
        return .messages(out)
    }

    @MainActor static func send(_ text: String, to other: String, clientID: String) async -> Sent {
        guard isEnabled, !other.isEmpty, let t = clean(text) else { return .failed }
        struct R: Decodable { let id: String?; let createdAt: String? }
        do {
            let r = try await LattagAPI.send("POST", path(other), json: ["client_msg_id": clientID, "body": t], as: R.self)
            guard let id = r.id, let at = r.createdAt else { return .failed }
            return .sent(Message(id: id, senderID: selfID, text: t, createdAt: date(at) ?? Date(), stamp: at))
        } catch { return sent(error: error) }
    }

    /// 段階91:送信取り消し(自分の 1通 だけ ・ 時間の 制限なし)。もう 取り消して あった(404)も 取り消せた あつかい
    @MainActor static func unsend(_ id: String) async -> Bool {
        guard isEnabled, !id.isEmpty, !isLocal(id) else { return false }
        do { _ = try await LattagAPI.call("DELETE", "/v1/dm/messages/\(id)"); return true }
        catch { return (error as? LattagAPI.Failure)?.status == 404 }
    }

    /// 起動時:前の 版が CloudKit の 公開DB に 書いた **自分の** 7日より 古い DM を 消す(作った 本人しか 消せない)。
    /// 新しい DM は 公開DB に 書かない。ログインや CloudKit の 準備が まだなら 少し 待つ。
    @MainActor static func pruneOwnExpired(now: Date = Date()) async {
        for _ in 0..<5 where legacyDatabase == nil || legacyMe == nil { try? await Task.sleep(for: .seconds(2)) }
        guard let database = legacyDatabase, let me = legacyMe else { return }
        let cutoff = now.addingTimeInterval(-lifetime)
        let q = CKQuery(recordType: recordType, predicate: NSPredicate(format: "senderID == %@ AND createdAt < %@", me, cutoff as NSDate))
        guard let (results, _) = try? await database.records(matching: q, resultsLimit: 200) else { return }
        let ids = results.compactMap { id, result -> CKRecord.ID? in
            guard let r = try? result.get(), r["senderID"] as? String == me, isExpired(createdAt: r["createdAt"] as? Date ?? .distantFuture, now: now) else { return nil }
            return id
        }
        guard !ids.isEmpty else { return }
        do { _ = try await database.modifyRecords(saving: [], deleting: ids); print("[DirectMessages] pruned \(ids.count)") }
        catch { print("[DirectMessages] prune failed: \(error)") }
    }
    @MainActor private static var legacyDatabase: CKDatabase? { CloudKitManager.current?.container.publicCloudDatabase }
    @MainActor private static var legacyMe: String? { CloudKitManager.current?.currentUserRecordName }
}

/// 段階81:まだ 読んで いない 1対1(`GET /v1/dm` の 最後の 時刻 と、端末で おぼえた 読んだ 時刻 を くらべる)。
/// サーバーに 既読は 作らない(v103:既読 ・ 入力中は 作らない)。相手に 読んだ ことは 伝わらない。
@MainActor @Observable
final class DirectMessageInbox {
    static let shared = DirectMessageInbox()

    /// 相手の uid → 最後の 発言の 時刻(サーバーの 字)
    private(set) var lastAt: [String: String] = [:]
    /// 読んだ 時刻(相手の uid → サーバーの 字)。端末に のこす
    private(set) var readAt: [String: String]
    private let defaults: UserDefaults
    static let readKey = "dm.readAt.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        readAt = defaults.dictionary(forKey: Self.readKey) as? [String: String] ?? [:]
    }

    /// 1人との 会話の 最後(GET /v1/dm)。段階82:名前 ・ 最後の 1行 ・ 最後が 相手か ・ 写真か ・ 顔(お知らせの「メッセージ」の 行)
    struct Conversation: Decodable, Equatable {
        let uid: String
        let lastAt: String
        var name: String? = nil
        var handle: String? = nil
        var preview: String? = nil
        /// "me" | "them"(古い サーバーは nil = 相手 と みなす)
        var from: String? = nil
        var image: Bool? = nil
        /// 段階91:最後が チャットで 送った 投稿 ・ 取り消した 1通
        var post: Bool? = nil
        var unsent: Bool? = nil
        var avatarUrl: String? = nil

        /// 最後の 1行(写真 だけ =「写真」)
        var previewText: String {
            if image == true, (preview ?? "").isEmpty { return LTCopy.s82ChatPhoto }
            if post == true, (preview ?? "").isEmpty { return LTCopy.s91PostChatPreview }
            if unsent == true { return from == "me" ? LTCopy.s91DmUnsentMe : LTCopy.s91DmUnsentThem(name: name ?? LTCopy.wordFriend) }
            return preview ?? ""
        }
    }

    /// 段階82:さいごに 読んだ 会話の 一覧(新しい 順)
    private(set) var conversations: [Conversation] = []

    func refresh() async {
        guard DirectMessages.isEnabled else { return }
        struct R: Decodable { let conversations: [Conversation] }
        guard let r = try? await LattagAPI.get("/v1/dm", as: R.self) else { return }
        apply(r.conversations)
    }

    func apply(_ list: [Conversation]) {
        lastAt = Dictionary(list.map { ($0.uid, $0.lastAt) }, uniquingKeysWith: max)
        lastFromMe = Set(list.filter { $0.from == "me" }.map(\.uid))
        conversations = list.sorted { $0.lastAt > $1.lastAt }
    }

    /// 最後の 発言が 自分(ほかの 端末で 送った 時も 未読に しない)
    private var lastFromMe: Set<String> = []

    func isUnread(_ uid: String) -> Bool { !lastFromMe.contains(uid) && DirectMessageUnread.isUnread(lastAt: lastAt[uid], readAt: readAt[uid]) }

    /// 段階82:まだ 読んで いない 会話(お知らせの「メッセージ」の 行 ・ 新しい 順)
    var unreadConversations: [Conversation] { conversations.filter { isUnread($0.uid) } }
    /// 段階82:ベルの 数に 足す(読んで いない 会話の 数 ・ 1人 = 1)
    var unreadCount: Int { unreadConversations.count }

    /// この 時刻 まで 読んだ(画面に 出した ・ 自分が 送った)。前より 古い 時刻では もどさない
    func markRead(_ uid: String, stamp: String) {
        guard !uid.isEmpty, !stamp.isEmpty, stamp > (readAt[uid] ?? "") else { return }
        readAt[uid] = stamp
        defaults.set(readAt, forKey: Self.readKey)
    }

    /// ブロック ・ 友だちを やめた:その 人の 印を 消す
    func forget(_ uid: String) {
        lastAt[uid] = nil
        conversations.removeAll { $0.uid == uid }
        readAt[uid] = nil
        defaults.set(readAt, forKey: Self.readKey)
    }
}

enum DirectMessageUnread {
    /// 最後の 発言が 読んだ 時刻より 新しい(同じ 形の ISO 文字列 なので 字で くらべる)
    static func isUnread(lastAt: String?, readAt: String?) -> Bool {
        guard let lastAt, !lastAt.isEmpty else { return false }
        return lastAt > (readAt ?? "")
    }
}
