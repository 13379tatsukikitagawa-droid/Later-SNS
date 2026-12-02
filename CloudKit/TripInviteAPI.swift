import Foundation

/// Trip の 合言葉を lattag-server に 置く / 引く(2026-12-02)。
/// 今まで 公開DB(CloudKit・誰でも 読める)の `GroupInvite` に 共有リンクを 書いて いた ところの かわり。
/// 合言葉が 合った 時だけ ログイン ずみの 人に リンクを 返す(まちがい 10回/時で 止まる)。
///
/// **今は DEBUG ビルドだけ dev に つなぐ**。Release は `enabled == false` で、今までの 公開DB の ままに なる
/// (本番の lattag-server が できて から 切りかえる)。手で 切りかえる 時は UserDefaults `tripInviteServer` に URL を 入れる。
enum TripInviteAPI {
    static let devURL = "https://lattag-api-dev.aihack-tatsuki.workers.dev"
    static var baseURL: URL? {
        if let s = UserDefaults.standard.string(forKey: "tripInviteServer"), let u = URL(string: s) { return u }
        #if DEBUG
        return URL(string: devURL)
        #else
        return nil
        #endif
    }
    static var enabled: Bool { baseURL != nil }
    /// サーバーで 見つからなかった 時に、前の 公開DB の 記録も 読む(前に 配った 合言葉の ため)。公開DB の 古い 記録を 消したら false に する
    static let legacyPublicFallback = true

    enum Failure: Error, Equatable { case noToken, http(Int), decode }

    private static func call(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> Data {
        guard let base = baseURL else { throw Failure.http(0) }
        guard let token = await AppleFirebaseAuth.idToken() else { throw Failure.noToken }
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body { req.setValue("application/json", forHTTPHeaderField: "Content-Type"); req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw Failure.http(code) }
        return data
    }

    // MARK: 自分の 登録(dev だけ。本番は 友だちの 移行と いっしょに 入れる)

    private static var meDone = false
    /// dev の lattag-server は まだ ユーザーが いない ので、はじめて 呼ぶ 時に 自分を 登録する(DEBUG だけ)
    static func ensureMe() async {
        #if DEBUG
        guard !meDone, baseURL?.absoluteString == devURL else { return }
        let d = UserDefaults.standard
        var handle = (d.string(forKey: "userID") ?? "").lowercased()
        if handle.range(of: "^[a-z0-9._]{3,20}$", options: .regularExpression) == nil { handle = "dev" + String((d.string(forKey: "firebaseUID") ?? "x").lowercased().filter { $0.isLetter || $0.isNumber }.prefix(10)) }
        let name = String(((d.string(forKey: "userName") ?? "").isEmpty ? "dev" : d.string(forKey: "userName")!).prefix(20))
        for i in 0..<3 {
            do {
                _ = try await call("POST", "/v1/me", body: ["handle": i == 0 ? handle : String((handle + String(Int.random(in: 10...99))).prefix(20)), "display_name": name, "tags": [], "terms_version": "2026-12-01"])
                meDone = true; return
            } catch Failure.http(let s) where s == 409 { meDone = true; if i == 0 { return } }   // already_created か handle_taken
            catch { return }
        }
        #endif
    }

    // MARK: 持ち主

    enum PutResult: Equatable { case ok, codeTaken, notOwner, limited, failed }

    /// 合言葉を 登録(同じ Trip の 前の 合言葉は 使えなく なる)。同じ 合言葉の くりかえしは 期限の 更新
    static func put(tripID: String, code: String, shareURL: URL, groupName: String, memberCount: Int, endsAt: Date?) async -> PutResult {
        await ensureMe()
        var body: [String: Any] = ["code": code, "shareURL": shareURL.absoluteString, "groupName": String(groupName.prefix(40)), "memberCount": min(99, max(0, memberCount))]
        if let endsAt { body["endsAt"] = endsAt.timeIntervalSince1970 * 1000 }
        do { _ = try await call("PUT", "/v1/trip-invites/\(tripID)", body: body); return .ok }
        catch Failure.http(let s) {
            switch s { case 409: return .codeTaken; case 403: return .notOwner; case 429: return .limited; default: return .failed }
        } catch { return .failed }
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
        } catch Failure.http(let s) {
            if s == 404 { return .notFound }
            if s == 429 { return .rateLimited }
            return .failed
        } catch { return .failed }
    }
}
