import UIKit

/// Friend・申請・プロフィール・ブロック・ミュート・通報を lattag-server につなぐ(DEBUG の API モードだけ。Release は 何も しない)。
/// この モードでは 人の ID は **サーバーの uid**(CloudKit の 記録名では ない)。
/// 探せるのは @ID の 完全一致だけ(名簿を 抜かれない 設計)。名前での 検索は しない。
enum LattagFriends {
    struct Tag: Decodable { let t: String? }
    struct User: Decodable, Identifiable {
        let uid: String; let handle: String; let name: String; let avatarUrl: String?; let tags: [Tag]?
        var relation: String?; var since: String?
        /// 段階47:相手が 公開垢なら "public"(無い = 鍵)・ フォロー中なら true(無い = false)。古い サーバーは 送らない
        var visibility: String? = nil; var following: Bool? = nil
        var id: String { uid }
        var tagNames: [String] { (tags ?? []).compactMap(\.t) }
    }
    struct Mutual: Decodable { let uid: String; let name: String; let avatarUrl: String? }
    struct Req: Decodable, Identifiable { let id: String; let createdAt: String; let user: User; let mutual: [Mutual]? }
    struct Pin: Decodable, Identifiable { let id: String; let url: String; let takenAt: String?; let tags: [String]?; let place: String? }
    struct Stats: Decodable { let shots: Int; let kept: Int }
    /// v161:coverUrl・nameEmoji・avatarDate・stats(Friend だけ)は 古い サーバーでは 来ない(なくても 動く)
    struct Profile: Decodable { let uid: String; let handle: String; let name: String; let avatarUrl: String?; let tags: [Tag]?; let relation: String; let since: String?; let mutual: [Mutual]?; let pins: [Pin]?
        var nameEmoji: String? = nil; var coverUrl: String? = nil; var avatarDate: String? = nil; var stats: Stats? = nil
        /// 段階47:公開垢 だけ visibility / recent(公開の 写真)・ フォロー中 だけ following。古い サーバー ・ 鍵垢は 来ない
        var visibility: String? = nil; var following: Bool? = nil; var recent: LattagFollowsS47.RecentBlock? = nil }

    static var on: Bool { SocialBackend.isAPI }

    // MARK: 一覧・申請

    static func friends() async -> [User]? {
        struct R: Decodable { let friends: [User] }
        guard on else { return nil }
        await LattagAPI.ensureMe()
        return try? await LattagAPI.get("/v1/friends", as: R.self).friends
    }
    static func incoming() async -> [Req]? {
        struct R: Decodable { let requests: [Req] }
        guard on else { return nil }
        return try? await LattagAPI.get("/v1/friend-requests", query: ["box": "in"], as: R.self).requests
    }

    enum SendResult: Equatable { case requested, friends, limited, notFound, failed }
    static func send(toUID: String) async -> SendResult {
        struct R: Decodable { let status: String }
        do {
            let r: R = try await LattagAPI.send("POST", "/v1/friend-requests", json: ["to_uid": toUID])
            return sendResult(status: r.status)
        } catch let f as LattagAPI.Failure {
            if f.code == "already_friends" { return .friends }
            return f.status == 429 ? .limited : (f.status == 404 ? .notFound : .failed)
        } catch { return .failed }
    }
    /// 申請の 返事の status → 結果("friends" = おたがいに 申請して いて すぐ 友だち ・ それ以外 = 申請中)
    static func sendResult(status: String) -> SendResult { status == "friends" ? .friends : .requested }
    static func outgoing() async -> [Req]? {
        struct R: Decodable { let requests: [Req] }
        guard on else { return nil }
        return try? await LattagAPI.get("/v1/friend-requests", query: ["box": "out"], as: R.self).requests
    }
    /// F-E-10:自分が 出した 申請を 取り消す。相手の uid で 消す(`DELETE /v1/friend-requests/to/:uid` ・ 一覧の 100件の 上限に かからない)。
    /// 404(待って いる 申請が ない ・ この 道を 知らない 古い サーバー)の 時は、一覧から さがして 消し、それでも 無ければ
    /// 今の 関係が「なにも ない」(none)の 時だけ 取り消せた 事に する(相手から 申請が 来て いる ・ 友だち などは false)
    static func cancelRequest(toUID: String) async -> Bool {
        do { _ = try await LattagAPI.call("DELETE", cancelPath(toUID: toUID)); return true }
        catch let f as LattagAPI.Failure where f.status == 404 {}
        catch { return false }
        if let list = await outgoing(), let r = list.first(where: { $0.user.uid == toUID }) {
            return (try? await LattagAPI.call("DELETE", "/v1/friend-requests/\(r.id)")) != nil
        }
        guard let p = await profile(uid: toUID) else { return false }
        return cancelSettled(relation: p.relation)
    }
    /// 相手の uid で 取り消す 道(エスケープは LattagAPI.request の appendingPathComponent が する ・ ほかの /v1/friends/<uid> と 同じ)
    static func cancelPath(toUID: String) -> String { "/v1/friend-requests/to/\(toUID)" }
    /// 待って いる 申請が 見つからない 時:関係が none の 時だけ「取り消せた」(requested ・ incoming ・ friend ・ me は ちがう)
    static func cancelSettled(relation: String) -> Bool { relation == "none" }
    static func accept(requestID: String) async -> Bool { (try? await LattagAPI.call("POST", "/v1/friend-requests/\(requestID)/accept", json: [:])) != nil }
    static func decline(requestID: String) async -> Bool { (try? await LattagAPI.call("POST", "/v1/friend-requests/\(requestID)/decline", json: [:])) != nil }
    static func unfriend(uid: String) async -> Bool { (try? await LattagAPI.call("DELETE", "/v1/friends/\(uid)")) != nil }

    // MARK: 探す(@ID の 完全一致だけ)

    enum Lookup { case found(User), notFound, limited, failed }
    static func lookup(handle raw: String) async -> Lookup {
        let h = HandleRules.normalize(raw)
        guard HandleRules.validate(h) == nil else { return .notFound }
        do { return .found(try await LattagAPI.get("/v1/users/by-handle/\(h)", as: User.self)) }
        catch let f as LattagAPI.Failure { return f.status == 404 ? .notFound : (f.status == 429 ? .limited : .failed) }
        catch { return .failed }
    }

    /// @ID らしい 入力か(英数字だけ・@つき)。名前(日本語など)は ID では ない → 「@ID で さがして ください」
    static func isIDLike(_ raw: String) -> Bool {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return !q.isEmpty && (q.hasPrefix("@") || q.unicodeScalars.allSatisfy { $0.isASCII })
    }
    static let nameSearchNote = "@ID で さがして ください"

    // MARK: プロフィール・ピン

    static func profile(uid: String) async -> Profile? { try? await LattagAPI.get("/v1/users/\(uid)", as: Profile.self) }

    // MARK: ブロック・ミュート・通報

    static func block(uid: String) async -> Bool { (try? await LattagAPI.call("POST", "/v1/blocks", json: ["uid": uid])) != nil }
    static func mute(uid: String) async -> Bool { (try? await LattagAPI.call("POST", "/v1/mutes", json: ["uid": uid])) != nil }
    static func unmute(uid: String) async -> Bool { (try? await LattagAPI.call("DELETE", "/v1/mutes/\(uid)")) != nil }
    /// 段階50:ブロックした 人(`GET /v1/blocks` ・ 新しい 順 ・ 200人まで)。読めなければ nil
    static func blocked() async -> [User]? {
        struct R: Decodable { let blocked: [User] }
        guard on else { return nil }
        return try? await LattagAPI.get("/v1/blocks", as: R.self).blocked
    }
    /// 段階50:ブロックを 解除(`DELETE /v1/blocks/:uid` ・ 204)。友だちには もどらない(サーバーが ブロックの 時に 切って いる)
    static func unblock(uid: String) async -> Bool { (try? await LattagAPI.call("DELETE", "/v1/blocks/\(uid)")) != nil }
    // 通報は ReportRulesS50.send(写真 ・ 人 ・ メッセージ ごと ・ 理由は サーバーと 同じ 7つ)

    // MARK: 自分(名前・タグ・アバターを サーバーに そろえる。ふつうの 起動で 1回)

    private static var syncedFor: String?
    /// F-Z-09:アイコンは 変えた 時だけ わたす(avatarJPEG = nil は 送らない)。戻り値 = アイコンを 送れた
    /// 段階25:名前 ・ タグの 印(syncedFor)は PATCH が 通った 時 だけ。アイコンの 印は 入れない(AvatarSyncMarkV12 が PUT の 成功の あとで 入れる)。
    /// PUT が 失敗したら 次も わたされて 送りなおす
    @discardableResult
    static func syncMe(name: String, tags: [String], avatarJPEG: Data?) async -> Bool {
        guard on else { return false }
        await LattagAPI.ensureMe()
        let r = await MeSyncV25.run(name: name, tags: tags, avatarJPEG: avatarJPEG, syncedFor: syncedFor,
                                    patch: { body in (try? await LattagAPI.call("PATCH", "/v1/me", json: body)) != nil },
                                    put: { jpeg in (try? await LattagAPI.call("PUT", "/v1/me/avatar", raw: jpeg, contentType: "image/jpeg")) != nil })
        syncedFor = r.syncedFor
        return r.avatarSent
    }

    /// v161:カバーと 名前の 絵文字を サーバーに そろえる。coverClientID = 端末の 写真の ID(`ls-<ms>`・サーバーの client_shot_id)。
    /// サーバーが「その 人の のせた 写真では ない」と 返す(400)・古い サーバーで 受けつけない 時は 何も しない(端末の 表示は そのまま)
    /// F-E-01:サーバーは のせた(posted)写真だけ カバーに する。ちがう 時は `{ok:true, coverRejected:true}`(ほかの 項目は 保存ずみ)
    enum CoverSync: Equatable { case saved, coverRejected, failed }
    @discardableResult
    static func syncCover(coverClientID: String?, nameEmoji: String) async -> CoverSync {
        guard on else { return .failed }
        await LattagAPI.ensureMe()
        var body: [String: Any] = ["nameEmoji": nameEmoji]
        body["coverPhotoId"] = coverClientID ?? NSNull()
        guard let d = try? await LattagAPI.call("PATCH", "/v1/me", json: body) else { return .failed }
        return coverSyncResult(d)
    }
    static func coverSyncResult(_ d: Data) -> CoverSync {
        struct R: Decodable { let coverRejected: Bool? }
        return (try? JSONDecoder().decode(R.self, from: d))?.coverRejected == true ? .coverRejected : .saved
    }

    // MARK: 人の ID(CloudKit の ID を つかう 古い 画面向け:uid から 決まった UUID)

    static func uuid(for uid: String) -> UUID {
        var h = [UInt8](repeating: 0, count: 16)
        for (i, b) in uid.utf8.enumerated() { h[i % 16] = h[i % 16] &* 31 &+ b &+ UInt8(i & 0xff) }
        return UUID(uuid: (h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8], h[9], h[10], h[11], h[12], h[13], h[14], h[15]))
    }
}

/// サーバーの Friend の 控え(オフラインで 前の 分を 出す)
nonisolated enum RosterCache {
    private static var url: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("roster.json")
    }
    struct Person: Codable, Equatable { var uid: String; var handle: String; var name: String; var avatarUrl: String? }
    struct Disk: Codable, Equatable { var friends: [Person]; var requests: [Req] }
    struct Req: Codable, Equatable { var id: String; var createdAt: String; var person: Person; var mutual: [Person] }
    static func load() -> Disk? { (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Disk.self, from: $0) } }
    static func save(_ d: Disk) { try? JSONEncoder().encode(d).write(to: url, options: .atomic) }
    static func clear() { try? FileManager.default.removeItem(at: url) }
}

extension RosterCache {
    /// サーバーの Friend の 一覧と 来た 申請 → 控え。申請を 読めなかった(nil)時は 前の 控えの 申請を のこす(F-G-04)
    @MainActor static func disk(friends: [LattagFriends.User], requests: [LattagFriends.Req]?, previous: Disk?) -> Disk {
        func person(_ u: LattagFriends.User) -> Person { .init(uid: u.uid, handle: u.handle, name: u.name, avatarUrl: u.avatarUrl) }
        return Disk(friends: friends.map(person), requests: requests.map { list in list.map { r in
            Req(id: r.id, createdAt: r.createdAt, person: person(r.user), mutual: (r.mutual ?? []).map { .init(uid: $0.uid, handle: "", name: $0.name, avatarUrl: $0.avatarUrl) }) } } ?? previous?.requests ?? [])
    }
}

extension Notification.Name {
    /// Friend・申請が かわった(サーバーの 一覧を 取りなおした / 通知が 来た)。Home・Today が 自分の 一覧を 取りなおす
    static let lattagFriendsChanged = Notification.Name("lattagFriendsChanged")
}

/// 段階25:自分の 名前 ・ タグ ・ アイコンを サーバーに そろえる 手順(送る 所は 外から わたす ・ テストで 失敗を まねる)
/// ・名前 ・ タグ:前に 通った 物と 同じ なら PATCH しない。印は PATCH が 通った あと だけ
/// ・アイコン:わたされた 時 だけ PUT(わたすか どうかは AvatarSyncMarkV12。印は PUT が 通った あとで 呼ぶ 側が 入れる)
enum MeSyncV25 {
    struct Result: Equatable { var syncedFor: String?; var avatarSent: Bool }
    static let avatarMaxBytes = 200_000

    static func profileKey(name: String, tags: [String]) -> String { "\(name)|\(tags.joined(separator: ","))" }

    static func run(name: String, tags: [String], avatarJPEG: Data?, syncedFor: String?,
                    patch: ([String: Any]) async -> Bool, put: (Data) async -> Bool) async -> Result {
        let key = profileKey(name: name, tags: tags)
        var mark = syncedFor
        if mark != key {
            var body: [String: Any] = [:]
            let n = String(name.prefix(20)); if !n.isEmpty { body["display_name"] = n }
            body["tags"] = Array(tags.prefix(3)).map { ["t": String($0.prefix(10))] }
            if await patch(body) { mark = key }
        }
        guard let avatarJPEG, avatarJPEG.count < avatarMaxBytes else { return .init(syncedFor: mark, avatarSent: false) }
        return .init(syncedFor: mark, avatarSent: await put(avatarJPEG))
    }
}
