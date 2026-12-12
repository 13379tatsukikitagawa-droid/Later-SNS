import Foundation

/// Trip の 合言葉を lattag-server に 置く / 引く(2026-12-02)。
/// 今まで 公開DB(CloudKit・誰でも 読める)の `GroupInvite` に 共有リンクを 書いて いた ところの かわり。
/// 合言葉が 合った 時だけ ログイン ずみの 人に リンクを 返す(まちがい 10回/時で 止まる)。
///
/// **今は DEBUG ビルドだけ dev に つなぐ**。Release は `enabled == false` で、今までの 公開DB の ままに なる
/// (本番の lattag-server が できて から 切りかえる)。手で 切りかえる 時は UserDefaults `tripInviteServer` に URL を 入れる。
enum TripInviteAPI {
    static var baseURL: URL? { LattagAPI.baseURL }
    static var enabled: Bool { LattagAPI.enabled }
    /// サーバーで 見つからなかった 時に、前の 公開DB の 記録も 読む(前に 配った 合言葉の ため)。公開DB の 古い 記録を 消したら false に する
    static let legacyPublicFallback = true

    typealias Failure = LattagAPI.Failure

    private static func call(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> Data {
        try await LattagAPI.call(method, path, json: body)
    }
    static func ensureMe() async { await LattagAPI.ensureMe() }

    // MARK: 持ち主

    enum PutResult: Equatable { case ok, codeTaken, notOwner, limited, failed }

    /// 合言葉を 登録(同じ Trip の 前の 合言葉は 使えなく なる)。同じ 合言葉の くりかえしは 期限の 更新
    static func put(tripID: String, code: String, shareURL: URL, groupName: String, memberCount: Int, endsAt: Date?) async -> PutResult {
        await ensureMe()
        var body: [String: Any] = ["code": code, "shareURL": shareURL.absoluteString, "groupName": String(groupName.prefix(40)), "memberCount": min(99, max(0, memberCount))]
        if let endsAt { body["endsAt"] = endsAt.timeIntervalSince1970 * 1000 }
        do { _ = try await call("PUT", "/v1/trip-invites/\(tripID)", body: body); return .ok }
        catch let f as Failure { return TripKeyRegenRules.putResult(status: f.status) }
        catch { return .failed }
    }

    /// KEY を 作りなおす(POST /rotate)。前の KEY と /t/<前の KEY> は すぐ 止まる。同じ KEY は サーバーが 409 で ことわる。
    /// rotate を まだ 持たない Worker(404 not_found)では PUT に もどす(PUT も 同じ Trip の 前の KEY を 消す)
    static func rotate(tripID: String, code: String, shareURL: URL, groupName: String, memberCount: Int, endsAt: Date?) async -> PutResult {
        await ensureMe()
        var body: [String: Any] = ["code": code, "shareURL": shareURL.absoluteString, "groupName": String(groupName.prefix(40)), "memberCount": min(99, max(0, memberCount))]
        if let endsAt { body["endsAt"] = endsAt.timeIntervalSince1970 * 1000 }
        do { _ = try await call("POST", "/v1/trip-invites/\(tripID)/rotate", body: body); return .ok }
        catch let f as Failure {
            if f.status == 404 { return await put(tripID: tripID, code: code, shareURL: shareURL, groupName: groupName, memberCount: memberCount, endsAt: endsAt) }
            return TripKeyRegenRules.putResult(status: f.status)
        } catch { return .failed }
    }

    // MARK: 段階80:友だち へ の 招待(Trip を つくる 時に えらんだ 人 ・ お知らせの Trip の 行)

    /// えらんだ 友だち(サーバーの uid)へ 送る。KEY を 登録 した あとに よぶ。返り値:受けつけた uid(失敗は nil)
    static func sendToFriends(tripID: String, uids: [String]) async -> [String]? {
        let to = TripFriendInviteRulesS80.payload(uids)
        guard !to.isEmpty else { return [] }
        await ensureMe()
        struct R: Decodable { let sent: [String] }
        guard let d = try? await call("POST", "/v1/trip-invites/\(tripID)/friends", body: ["to": to]),
              let r = try? JSONDecoder().decode(R.self, from: d) else { return nil }
        return r.sent
    }

    struct InboxItem: Decodable, Equatable {
        let id: String
        let tripId: String
        let fromUid: String
        let fromName: String
        let groupName: String
        let memberCount: Int
        let shareURL: String
        let createdAt: String
    }

    /// 自分あての 招待(読めない 時は nil)
    static func friendInbox() async -> [InboxItem]? {
        guard enabled else { return nil }
        await ensureMe()
        struct R: Decodable { let invites: [InboxItem] }
        guard let d = try? await call("GET", "/v1/trip-invites/inbox"), let r = try? JSONDecoder().decode(R.self, from: d) else { return nil }
        return r.invites
    }

    /// お知らせの 行を 消した(受け取った 本人 だけ ・ 相手には 知らせない)
    static func dismissFriendInvite(id: String) async {
        _ = try? await call("DELETE", "/v1/trip-invites/inbox/\(id)")
    }

    static func revoke(tripID: String) async {
        _ = try? await call("DELETE", "/v1/trip-invites/\(tripID)")
    }

    // MARK: 引く

    enum Lookup: Equatable { case found(URL), notFound, rateLimited, failed }

    static func resolve(code: String) async -> Lookup {
        await ensureMe()
        do {
            let d = try await call("POST", "/v1/trip-invites/resolve", body: ["code": code])
            struct R: Decodable { let shareURL: String }
            if let r = try? JSONDecoder().decode(R.self, from: d), let u = URL(string: r.shareURL) { return .found(u) }
            return .failed
        } catch let f as Failure {
            if f.status == 404 { return .notFound }
            if f.status == 429 { return .rateLimited }
            return .failed
        } catch { return .failed }
    }
}
