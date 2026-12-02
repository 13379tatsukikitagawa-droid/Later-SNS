import Foundation

/// 招待リンク(https://<サーバー>/i/<コード>):Friend に なって もらう リンクを 作る / 開く / 受ける。
/// DEBUG の API モードだけ(Release は `LattagAPI.enabled == false` なので 何も 受けない・作らない)。
/// 受けると その場で Friend(招待した 本人に 通知)。外す 時は ふつうの Friend 解除。
enum LattagInvite {
    static func isValid(code: String) -> Bool { code.count == 12 && code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }

    struct Preview: Decodable { let name: String; let handle: String; let avatarUrl: String? }
    enum PreviewResult: Equatable { case found(name: String, handle: String), notFound, failed }
    enum AcceptResult: Equatable { case friends, notFound, rateLimited, failed }

    /// 自分の 招待リンク(使える リンクが あれば それ。なければ 新しく)
    static func myLink() async -> URL? {
        guard SocialBackend.isAPI else { return nil }
        await LattagAPI.ensureMe()
        struct R: Decodable { let url: String }
        guard let r: R = try? await LattagAPI.send("POST", "/v1/invites", json: [:]) else { return nil }
        return URL(string: r.url)
    }

    /// 作りなおす(前の リンクは ぜんぶ 使えなく なる)
    static func regenerate() async -> URL? {
        guard SocialBackend.isAPI else { return nil }
        struct R: Decodable { let url: String }
        guard let r: R = try? await LattagAPI.send("POST", "/v1/invites", json: ["regenerate": true]) else { return nil }
        return URL(string: r.url)
    }

    static func preview(code: String) async -> PreviewResult {
        guard isValid(code: code) else { return .notFound }
        do {
            let p: Preview = try await LattagAPI.get("/v1/invites/\(code)")
            return .found(name: p.name, handle: p.handle)
        } catch let f as LattagAPI.Failure { return f.status == 404 ? .notFound : .failed }
        catch { return .failed }
    }

    static func accept(code: String) async -> AcceptResult {
        guard isValid(code: code) else { return .notFound }
        await LattagAPI.ensureMe()
        struct R: Decodable { let status: String }
        do { let r: R = try await LattagAPI.send("POST", "/v1/invites/\(code)/accept", json: [:]); return r.status == "friends" ? .friends : .failed }
        catch let f as LattagAPI.Failure { return f.status == 404 ? .notFound : (f.status == 429 ? .rateLimited : .failed) }
        catch { return .failed }
    }
}

/// ログイン前に ひらいた 招待コードを 控えて おく(ログイン・初回設定の あとで 出す)
enum LattagInvitePending {
    private static let key = "pendingInviteCode"
    static var code: String? { UserDefaults.standard.string(forKey: key) }
    static func set(_ c: String) { UserDefaults.standard.set(c, forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
