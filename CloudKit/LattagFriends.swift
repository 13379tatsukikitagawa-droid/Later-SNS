import UIKit
internal import Combine

/// Friend・申請・プロフィール・ブロック・ミュート・通報を lattag-server につなぐ(DEBUG の API モードだけ。Release は 何も しない)。
/// この モードでは 人の ID は **サーバーの uid**(CloudKit の 記録名では ない)。
/// 探す:Friends の 検索欄は 名前 か @ID(`GET /v1/users/search` ・ 0014)。名前 ・ @ID の 前方一致は「名前で 見つかる」が オンの 人 だけ、
/// @ID ぴったりは いつでも。リンク ・ QR からは 今までどおり @ID の 完全一致(`lookup`)。
enum LattagFriends {
    struct Tag: Decodable { let t: String? }
    struct User: Decodable, Identifiable {
        let uid: String; let handle: String; let name: String; let avatarUrl: String?; let tags: [Tag]?
        var relation: String?; var since: String?
        /// 段階47:相手が 公開垢なら "public"(無い = 鍵)・ フォロー中なら true(無い = false)。古い サーバーは 送らない
        var visibility: String? = nil; var following: Bool? = nil
        /// 0014:名前 か @ID で さがした 時 だけ。"exact"(@ID ぴったり)・ "handle"(@ID の 前方一致)・ "name"
        var match: String? = nil
        var id: String { uid }
        var tagNames: [String] { (tags ?? []).compactMap(\.t) }
    }
    struct Mutual: Decodable { let uid: String; let name: String; let avatarUrl: String? }
    struct Req: Decodable, Identifiable { let id: String; let createdAt: String; let user: User; let mutual: [Mutual]? }
    struct Pin: Decodable, Identifiable { let id: String; let url: String; let takenAt: String?; let tags: [String]?; let place: String? }
    struct Stats: Decodable { let shots: Int }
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

    // MARK: 名前 か @ID で さがす(0014)

    enum PeopleSearch { case users([User]), tooShort, limited, failed }
    /// 最大 20人(自分 ・ ブロック ・ 名前で 見つからない 人は サーバーが 外す)。短すぎる 入力は サーバーも 数えない(tooShort)
    static func search(_ raw: String) async -> PeopleSearch {
        struct R: Decodable { let users: [User]; let tooShort: Bool? }
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return .tooShort }
        do {
            let r = try await LattagAPI.get("/v1/users/search", query: ["q": q], as: R.self)
            return r.tooShort == true ? .tooShort : .users(r.users)
        } catch let f as LattagAPI.Failure { return f.status == 429 ? .limited : .failed }
        catch { return .failed }
    }

    /// 「名前で 見つかる」(サーバーの 値 ・ 読めなければ nil)
    static func discoverable() async -> Bool? {
        struct R: Decodable { let discoverable: Bool }
        guard on else { return nil }
        return try? await LattagAPI.get("/v1/me/discoverable", as: R.self).discoverable
    }
    /// 「名前で 見つかる」を 変える(通った = true)
    static func setDiscoverable(_ value: Bool) async -> Bool {
        struct R: Decodable { let discoverable: Bool }
        guard on else { return false }
        return (try? await LattagAPI.send("PUT", "/v1/me/discoverable", json: ["discoverable": value], as: R.self))?.discoverable == value
    }

    /// @ID らしい 入力か(英数字だけ・@つき)。リンク ・ QR の @ID の 完全一致(`lookup`)だけで 使う
    static func isIDLike(_ raw: String) -> Bool {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return !q.isEmpty && (q.hasPrefix("@") || q.unicodeScalars.allSatisfy { $0.isASCII })
    }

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
    /// 段階79:avatarSrc = 元の 写真の 印(AvatarSyncS79.src)。サーバーが おぼえて GET /v1/me で 返す(サーバーの 絵が 古いかを 見る ため)
    @discardableResult
    static func syncMe(name: String, tags: [String], avatarJPEG: Data?, avatarSrc: String? = nil) async -> Bool {
        guard on else { return false }
        await LattagAPI.ensureMe()
        let headers = avatarSrc.map { ["X-Avatar-Src": $0] } ?? [:]
        let r = await MeSyncV25.run(name: name, tags: tags, avatarJPEG: avatarJPEG, syncedFor: syncedFor,
                                    patch: { body in (try? await LattagAPI.call("PATCH", "/v1/me", json: body)) != nil },
                                    put: { jpeg in
                                        do { _ = try await LattagAPI.call("PUT", "/v1/me/avatar", raw: jpeg, contentType: "image/jpeg", headers: headers); return true }
                                        catch { AvatarSyncS79.log("アイコンを送れなかった \((error as? LattagAPI.Failure).map { "\($0.status) \($0.code)" } ?? "\(error)")"); return false }
                                    })
        syncedFor = r.syncedFor
        return r.avatarSent
    }

    /// v161:カバーと 名前の 絵文字を サーバーに そろえる。coverClientID = 端末の 写真の ID(`ls-<ms>`・サーバーの client_shot_id)。
    /// サーバーが「その 人の のせた 写真では ない」と 返す(400)・古い サーバーで 受けつけない 時は 何も しない(端末の 表示は そのまま)
    /// F-E-01:サーバーは のせた(posted)写真だけ カバーに する。ちがう 時は `{ok:true, coverRejected:true}`(ほかの 項目は 保存ずみ)
    enum CoverSync: Equatable { case saved, coverRejected, failed }
    @discardableResult
    static func syncCover(coverClientID: String?, nameEmoji: String, includesCover: Bool = true) async -> CoverSync {
        guard on else { return .failed }
        await LattagAPI.ensureMe()
        var body: [String: Any] = ["nameEmoji": nameEmoji]
        if includesCover { body["coverPhotoId"] = coverClientID ?? NSNull() }       // 段階96:写真の カバーの 時は 送らない(送ると サーバーが はずす)
        guard let d = try? await LattagAPI.call("PATCH", "/v1/me", json: body) else { return .failed }
        return coverSyncResult(d)
    }
    /// 段階96:写真(ライブラリ)から えらんだ カバーを 送る(JPEG ・ サーバーが Exif を 取る ・ 2MB まで)。のせた 写真の カバーは サーバーで はずれる
    static func uploadCover(_ jpeg: Data) async -> Bool {
        guard on else { return false }
        await LattagAPI.ensureMe()
        do { _ = try await LattagAPI.call("PUT", "/v1/me/cover", raw: jpeg, contentType: "image/jpeg"); return true } catch { return false }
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

// MARK: - おすすめの 友だち(知り合いかも ・ 2026-12-09 の 決定)

/// サーバーの 1人(`GET /v1/friends/suggestions`)。数は 画面に 出さない(人の 数を 出さない)。
/// S110:共通の 友だちの 名前(2人まで ・ 自分の 友だち だけ ・「名前で 見つかる」の 人 だけ)が 来る =「〇〇と友だち」
struct FriendSuggestionS73: Decodable, Equatable, Identifiable {
    let uid: String
    let handle: String
    let name: String
    var avatarUrl: String? = nil
    var mutualCount: Int = 0
    var mutualNames: [String] = []
    var id: String { uid }

    private enum K: String, CodingKey { case uid, handle, name, avatarUrl, mutualCount, mutualNames }
    init(uid: String, handle: String, name: String, avatarUrl: String? = nil, mutualCount: Int = 0, mutualNames: [String] = []) {
        self.uid = uid; self.handle = handle; self.name = name; self.avatarUrl = avatarUrl; self.mutualCount = mutualCount; self.mutualNames = mutualNames
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        uid = try c.decode(String.self, forKey: .uid)
        handle = (try? c.decode(String.self, forKey: .handle)) ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        avatarUrl = try? c.decodeIfPresent(String.self, forKey: .avatarUrl)
        mutualCount = (try? c.decodeIfPresent(Int.self, forKey: .mutualCount)) ?? 0
        mutualNames = ((try? c.decodeIfPresent([String].self, forKey: .mutualNames)) ?? nil) ?? []
    }
}

/// 知り合いかもの 決まり(テストできる 形)。0人の 時は どこにも 何も 出さない
enum FriendSuggestRulesS73 {
    /// Home の カードの 顔(3人まで)
    static let homeMax = 3
    /// 取りなおす 間(友だちが かわった 時 ・ 画面から 頼まれた 時は 待たない)
    static let minInterval: TimeInterval = 600

    /// 返事を 読む。形が ちがう ・ 空の uid は 落とす(読めない 時は nil = 前の 分を のこす)
    static func decode(_ data: Data) -> [FriendSuggestionS73]? {
        struct R: Decodable { let suggestions: [FriendSuggestionS73] }
        guard let r = try? JSONDecoder().decode(R.self, from: data) else { return nil }
        var seen = Set<String>()
        return r.suggestions.filter { !$0.uid.isEmpty && seen.insert($0.uid).inserted }
    }

    /// 出す 人:×で 消した 人 ・ もう 友だちの 人を 除く(サーバーの 順の まま)
    static func visible(_ items: [FriendSuggestionS73], dismissed: Set<String>, friends: Set<String>) -> [FriendSuggestionS73] {
        items.filter { !dismissed.contains($0.uid) && !friends.contains($0.uid) }
    }

    /// Home の カード:申請を 送った 人は 出さない ・ 上から 3人。空なら カードごと 出さない
    static func home(_ items: [FriendSuggestionS73], sent: Set<String>) -> [FriendSuggestionS73] {
        Array(items.filter { !sent.contains($0.uid) }.prefix(homeMax))
    }

    /// Home の カードの 1行:名前は 2人まで、3人目からは「ほか」(数は 出さない)。だれも いない 時は nil
    static func homeLine(names: [String]) -> String? {
        let n = names.map { $0.isEmpty ? LTCopy.wordFriend : $0 }
        guard !n.isEmpty else { return nil }
        let two = n.prefix(2).joined(separator: "、")
        return n.count > 2 ? LTCopy.s73SuggestMore(names: two) : two
    }

    /// S110:「〇〇と友だち」(名前は 2人まで ・ 空の 名前は 飛ばす ・ 数は 出さない)。名前が 来ない 時は nil
    static let mutualNamesMax = 2
    static func mutualLine(_ s: FriendSuggestionS73) -> String? {
        let n = Array(s.mutualNames.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(mutualNamesMax))
        switch n.count {
        case 0: return nil
        case 1: return LTCopy.s110SuggestMutualOne(a: n[0])
        default: return LTCopy.s110SuggestMutualTwo(a: n[0], b: n[1])
        }
    }

    /// 行の 下の 1行は @ID(理由「共通の友だちがいる人」は 段の 見出しに 1回 だけ ・ 行が 切れない ように)。数は 出さない
    static func sub(_ s: FriendSuggestionS73) -> String { s.handle.isEmpty ? "" : "@" + s.handle }

    /// 取りなおすか(はじめて ・ 頼まれた ・ 間が あいた)
    static func shouldRefresh(last: Date?, now: Date, force: Bool) -> Bool {
        guard let last, !force else { return true }
        return now.timeIntervalSince(last) >= minInterval
    }

    /// 送った 結果 → 行の 形。friends = もう 友だち(行を 消す)・ requested = 申請中 ・ nil = 送れなかった(知らせる)
    enum After: Equatable { case remove, requested, failed }
    static func after(_ o: FriendRequests.SendOutcome?) -> After {
        switch o { case .friends?: .remove; case .requested?: .requested; case nil: .failed }
    }

    #if DEBUG
    /// DEBUG `-debugSuggestions N`:サーバー なしで 見本の N人(スクショ 用 ・ 0 = 出さない)
    static func debugSeed(_ n: Int) -> [FriendSuggestionS73] {
        let base: [(String, String, String, Int, [String])] = [("riko", "りこ", "riko_6982", 4, ["ゆうな", "かいと"]), ("saki", "さき", "saki_6611", 2, ["ゆうな"]),
                                                            ("haruto", "はると", "haruto_11", 1, ["そうた"]), ("mio", "みお", "mio.photo", 1, []), ("sora", "そら", "sora_k", 1, ["かいと"])]
        return base.prefix(max(0, min(base.count, n))).map { .init(uid: "dbg_\($0.0)", handle: $0.2, name: $0.1, mutualCount: $0.3, mutualNames: $0.4) }
    }
    #endif
}

/// 知り合いかもの 置き場(Friends の 画面と Home で 同じ 1つ)。API モードの 時 だけ サーバーに 聞く
@MainActor
final class FriendSuggestStoreS73: ObservableObject {
    static let shared = FriendSuggestStoreS73()

    @Published private(set) var items: [FriendSuggestionS73] = []
    /// 申請を 送った 人(この 起動の 間 ・ 行は「申請中」で のこす)
    @Published private(set) var sent: Set<String> = []
    @Published private(set) var busy: Set<String> = []
    /// アイコン(uid → 絵)
    @Published private(set) var images: [String: UIImage] = [:]
    private var dismissed: Set<String> = []
    private var lastLoaded: Date?
    private var lastFriends: Set<String> = []
    private var loading = false
    #if DEBUG
    private var seeded = false
    #endif

    /// Home の カードに 出す 人(空なら 出さない)
    var homeItems: [FriendSuggestionS73] { FriendSuggestRulesS73.home(items, sent: sent) }

    init() {
        #if DEBUG
        let n = UserDefaults.standard.integer(forKey: "debugSuggestions")
        if n > 0 {
            seeded = true
            items = FriendSuggestRulesS73.debugSeed(n)
            for (i, s) in items.enumerated() where i % 2 == 0 { if let img = SampleData.photo(["f", "d", "b"][i / 2 % 3]) { images[s.uid] = img } }
        }
        #endif
    }

    /// ログアウト ・ 退会
    func reset() { items = []; sent = []; busy = []; images = [:]; dismissed = []; lastLoaded = nil; lastFriends = [] }

    /// サーバーから 取りなおす。friends = 今の 友だち(かわったら すぐ 取りなおす)。読めない 時は 前の 分を のこす
    func refresh(friends: Set<String>? = nil, force: Bool = false) async {
        #if DEBUG
        if seeded { return }
        #endif
        guard LattagFriends.on, !loading else { return }
        let changed = friends.map { $0 != lastFriends } ?? false
        if let friends { lastFriends = friends }
        guard FriendSuggestRulesS73.shouldRefresh(last: lastLoaded, now: Date(), force: force || changed) else { return }
        loading = true; defer { loading = false }
        guard let d = try? await LattagAPI.call("GET", "/v1/friends/suggestions"), let fresh = FriendSuggestRulesS73.decode(d) else { return }
        lastLoaded = Date()
        // 申請を 送った 人は サーバーの 一覧から 外れるが、この 起動の 間は「申請中」で のこす(友だちに なった 人は 消す)
        let kept = items.filter { k in sent.contains(k.uid) && !fresh.contains { $0.uid == k.uid } }
        items = FriendSuggestRulesS73.visible(fresh + kept, dismissed: dismissed, friends: lastFriends)
        await loadImages()
    }

    private func loadImages() async {
        let todo = items.filter { images[$0.uid] == nil && $0.avatarUrl != nil }
        guard !todo.isEmpty else { return }
        await withTaskGroup(of: (String, UIImage?).self) { g in
            for s in todo {
                guard let u = s.avatarUrl.flatMap(URL.init(string:)) else { continue }
                let key = FriendFeedStore.avatarKey(.init(uid: s.uid, handle: s.handle, name: s.name, avatarUrl: s.avatarUrl))
                g.addTask { (s.uid, await FeedImageCache.fetch(key: key, url: u)) }
            }
            for await (uid, img) in g { if let img { images[uid] = img } }
        }
    }

    /// ×:すぐ 消す(サーバーへは 裏で。失敗しても この 起動の 間は 出さない)
    func dismiss(_ s: FriendSuggestionS73) {
        dismissed.insert(s.uid)
        items.removeAll { $0.uid == s.uid }
        #if DEBUG
        if seeded { return }
        #endif
        Task { _ = try? await LattagAPI.call("POST", "/v1/friends/suggestions/\(s.uid)/dismiss", json: [:]) }
    }

    /// 申請する(今の 申請の 道 FriendRequests.sendOutcome を そのまま 使う)。結果は 行の 形
    @discardableResult
    func request(_ s: FriendSuggestionS73, myName: String, myUsername: String) async -> FriendSuggestRulesS73.After {
        guard !busy.contains(s.uid), !sent.contains(s.uid) else { return .requested }
        busy.insert(s.uid); defer { busy.remove(s.uid) }
        let outcome: FriendRequests.SendOutcome?
        #if DEBUG
        if seeded { try? await Task.sleep(for: .seconds(0.5)); outcome = .requested } else {
            outcome = await FriendRequests.sendOutcome(to: s.uid, toName: s.name, myName: myName, myUsername: myUsername)
        }
        #else
        outcome = await FriendRequests.sendOutcome(to: s.uid, toName: s.name, myName: myName, myUsername: myUsername)
        #endif
        let a = FriendSuggestRulesS73.after(outcome)
        switch a {
        case .remove: items.removeAll { $0.uid == s.uid }
        case .requested: sent.insert(s.uid)
        case .failed: break
        }
        return a
    }
}

// MARK: - S116:Lattag に いる 人(友だち 0人の Home ・ `GET /v1/users/discover`)

/// 決まり(テストできる 形)。人の 形は 知り合いかもと 同じ FriendSuggestionS73(共通の 友だちは 来ない)。人数は どこにも 出さない
enum DiscoverRulesS116 {
    /// 取りなおす 間(画面に 来た 時。頼まれた 時は 待たない)
    static let minInterval: TimeInterval = 300

    /// 返事を 読む(形が ちがう 時は nil = 前の 分を のこす)。空の uid ・ 同じ 人は 落とす
    static func decode(_ data: Data) -> (people: [FriendSuggestionS73], next: String?)? {
        struct R: Decodable { let users: [FriendSuggestionS73]; let next: String? }
        guard let r = try? JSONDecoder().decode(R.self, from: data) else { return nil }
        var seen = Set<String>()
        return (r.users.filter { !$0.uid.isEmpty && seen.insert($0.uid).inserted }, r.next)
    }

    /// 次の ページを 足す(もう いる 人は 足さない ・ 順は サーバーの まま)
    static func append(_ items: [FriendSuggestionS73], _ page: [FriendSuggestionS73]) -> [FriendSuggestionS73] {
        let have = Set(items.map(\.uid))
        return items + page.filter { !have.contains($0.uid) }
    }

    /// 出す 人:「表示しない」に した 人 ・ 上の 知り合いかもに いる 人(2回 出さない)を 除く
    static func visible(_ items: [FriendSuggestionS73], hidden: Set<String>, suggested: Set<String>) -> [FriendSuggestionS73] {
        items.filter { !hidden.contains($0.uid) && !suggested.contains($0.uid) }
    }

    static func shouldRefresh(last: Date?, now: Date, force: Bool) -> Bool {
        guard let last, !force else { return true }
        return now.timeIntervalSince(last) >= minInterval
    }

    #if DEBUG
    /// DEBUG `-debugDiscover N`:サーバー なしで 見本の N人(スクショ 用)。`-debugDiscover -1` = 読めなかった
    static func debugSeed(_ n: Int) -> [FriendSuggestionS73] {
        let base: [(String, String, String)] = [("mio", "みお", "mio.photo"), ("haruto", "はると", "haruto_11"), ("yuna", "ゆうな", "yuna_0412"), ("kaito", "かいと", "kaito.k"),
                                                ("sora", "そら", "sora_k"), ("riko", "りこ", "riko_6982"), ("ren", "れん", "ren.ren"), ("hina", "ひな", "hina_s"),
                                                ("saki", "さき", "saki_6611"), ("aoi", "あおい", "aoi_film"), ("nagi", "なぎ", "nagi_92"), ("toa", "とあ", "toa.toa")]
        return base.prefix(max(0, min(base.count, n))).map { .init(uid: "dbg_d_\($0.0)", handle: $0.2, name: $0.1) }
    }
    #endif
}

/// Lattag に いる 人の 置き場(0人の Home だけ)。API モードの 時 だけ サーバーに 聞く。20人ずつ、「もっと見る」で 次の ページ(無限に 読みこまない)
@MainActor
final class DiscoverStoreS116: ObservableObject {
    static let shared = DiscoverStoreS116()

    enum Phase: Equatable { case idle, loading, loaded, failed }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var items: [FriendSuggestionS73] = []
    @Published private(set) var next: String?
    @Published private(set) var loadingMore = false
    /// 申請を 送った 人(この 起動の 間 ・ 行は「リクエスト済み」で のこす)
    @Published private(set) var sent: Set<String> = []
    @Published private(set) var busy: Set<String> = []
    @Published private(set) var images: [String: UIImage] = [:]
    @Published private(set) var hidden: Set<String> = []
    private var lastLoaded: Date?
    #if DEBUG
    private var seeded = false
    #endif

    init() {
        #if DEBUG
        let d = UserDefaults.standard
        if d.object(forKey: "debugDiscover") != nil {
            seeded = true
            let n = d.integer(forKey: "debugDiscover")
            if n < 0 { phase = .failed; return }
            items = DiscoverRulesS116.debugSeed(n)
            phase = .loaded
            next = n > 8 ? "dbg" : nil
            let keys = ["a", "c", "e", "b", "d", "f"]
            for (i, s) in items.enumerated() where i % 3 != 2 { if let img = SampleData.iconSample(keys[i % keys.count]) { images[s.uid] = img } }
        }
        #endif
    }

    /// ログアウト ・ 退会
    func reset() { phase = .idle; items = []; next = nil; loadingMore = false; sent = []; busy = []; images = [:]; hidden = []; lastLoaded = nil }

    /// 1ページ目を 取りなおす(読めない 時は 前の 分を のこす)
    func refresh(force: Bool = false) async {
        #if DEBUG
        if seeded { return }
        #endif
        guard LattagFriends.on else { phase = .loaded; return }                  // サーバーに つながない 版:空の 形(招待を 出す)
        guard phase != .loading else { return }
        guard DiscoverRulesS116.shouldRefresh(last: lastLoaded, now: Date(), force: force) else { return }
        if items.isEmpty { phase = .loading }
        guard let d = try? await LattagAPI.call("GET", "/v1/users/discover"), let page = DiscoverRulesS116.decode(d) else {
            if items.isEmpty { phase = .failed } else { phase = .loaded }
            return
        }
        lastLoaded = Date()
        // 申請を 送った 人は サーバーの 一覧から 外れるが、この 起動の 間は「リクエスト済み」で のこす
        let kept = items.filter { k in sent.contains(k.uid) && !page.people.contains { $0.uid == k.uid } }
        items = page.people + kept
        next = page.next
        phase = .loaded
        await loadImages()
    }

    /// 次の 20人(「もっと見る」を 押した 時 だけ)
    func loadMore() async {
        guard let cursor = next, !loadingMore else { return }
        loadingMore = true; defer { loadingMore = false }
        #if DEBUG
        if seeded { try? await Task.sleep(for: .seconds(0.4)); items = DiscoverRulesS116.append(items, DiscoverRulesS116.debugSeed(12)); next = nil; return }
        #endif
        guard let d = try? await LattagAPI.call("GET", "/v1/users/discover", query: ["cursor": cursor]), let page = DiscoverRulesS116.decode(d) else { return }
        items = DiscoverRulesS116.append(items, page.people)
        next = page.next
        await loadImages()
    }

    private func loadImages() async {
        let todo = items.filter { images[$0.uid] == nil && $0.avatarUrl != nil }
        guard !todo.isEmpty else { return }
        await withTaskGroup(of: (String, UIImage?).self) { g in
            for s in todo {
                guard let u = s.avatarUrl.flatMap(URL.init(string:)) else { continue }
                let key = FriendFeedStore.avatarKey(.init(uid: s.uid, handle: s.handle, name: s.name, avatarUrl: s.avatarUrl))
                g.addTask { (s.uid, await FeedImageCache.fetch(key: key, url: u)) }
            }
            for await (uid, img) in g { if let img { images[uid] = img } }
        }
    }

    /// 「表示しない」:すぐ 消す(サーバーは 知り合いかもの × と 同じ 記録 ・ 相手には 知らせない)
    func hide(_ s: FriendSuggestionS73) {
        hidden.insert(s.uid)
        #if DEBUG
        if seeded { return }
        #endif
        Task { _ = try? await LattagAPI.call("POST", "/v1/friends/suggestions/\(s.uid)/dismiss", json: [:]) }
    }

    /// 申請する(知り合いかもと 同じ 道 FriendRequests.sendOutcome)。結果は 行の 形
    @discardableResult
    func request(_ s: FriendSuggestionS73, myName: String, myUsername: String) async -> FriendSuggestRulesS73.After {
        guard !busy.contains(s.uid), !sent.contains(s.uid) else { return .requested }
        busy.insert(s.uid); defer { busy.remove(s.uid) }
        let outcome: FriendRequests.SendOutcome?
        #if DEBUG
        if seeded { try? await Task.sleep(for: .seconds(0.5)); outcome = .requested } else {
            outcome = await FriendRequests.sendOutcome(to: s.uid, toName: s.name, myName: myName, myUsername: myUsername)
        }
        #else
        outcome = await FriendRequests.sendOutcome(to: s.uid, toName: s.name, myName: myName, myUsername: myUsername)
        #endif
        let a = FriendSuggestRulesS73.after(outcome)
        switch a {
        case .remove: items.removeAll { $0.uid == s.uid }
        case .requested: sent.insert(s.uid)
        case .failed: break
        }
        return a
    }
}
