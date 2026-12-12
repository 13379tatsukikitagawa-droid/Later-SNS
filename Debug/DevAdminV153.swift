#if DEBUG
import Foundation
import Security

/// DEBUG だけ:dev の lattag-server の 管理 API(`/admin/dev/*`)を 呼ぶ。テスト用の 友だち「testbot」を 作る 道具。
/// ADMIN_TOKEN は **アプリに 埋めこまない**。LattagLab の 欄に 貼ると 端末の Keychain に だけ 保存する(画面にも ログにも 出さない)。
/// production の Worker では この API は 404(サーバー側で 無効)。Release には この ファイルは 入らない。
enum DevAdminToken {
    private static let service = "app.lattag.devadmin", account = "ADMIN_TOKEN"
    private static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account] }

    static var isSaved: Bool { load() != nil }
    static func load() -> String? {
        // Mac から シミュレーターを 起動する 時:`SIMCTL_CHILD_LATTAG_DEV_ADMIN_TOKEN=$(cat ~/lattag-admin-token.txt) xcrun simctl launch …`(Keychain には 書かない)
        if let e = ProcessInfo.processInfo.environment["LATTAG_DEV_ADMIN_TOKEN"], !e.isEmpty { return e.trimmingCharacters(in: .whitespacesAndNewlines) }
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func save(_ token: String) {
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        clear()
        guard !t.isEmpty else { return }
        var q = query
        q[kSecValueData as String] = Data(t.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly     // 端末の 外には 出ない(バックアップ・同期 なし)
        SecItemAdd(q as CFDictionary, nil)
    }
    static func clear() { SecItemDelete(query as CFDictionary) }
}

enum DevAdmin {
    enum Failure: Error { case disabled, noToken, notDev, http(Int, String) }

    private static func call(_ path: String, _ json: [String: Any]) async throws -> [String: Any] {
        guard let base = LattagAPI.baseURL else { throw Failure.disabled }
        guard LattagAPI.isDev else { throw Failure.notDev }               // dev の Worker 以外には 送らない
        guard let token = DevAdminToken.load() else { throw Failure.noToken }
        var req = URLRequest(url: base.appendingPathComponent("admin/dev/" + path))
        req.httpMethod = "POST"; req.timeoutInterval = 20
        req.setValue(token, forHTTPHeaderField: "x-admin-token")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let n = LattagAPI.debugNow { req.setValue(n, forHTTPHeaderField: "X-Debug-Now") }
        req.httpBody = try JSONSerialization.data(withJSONObject: json)
        let (d, r) = try await URLSession.shared.data(for: req)
        let s = (r as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
        guard (200..<300).contains(s) else { throw Failure.http(s, obj["error"] as? String ?? "") }
        return obj
    }

    /// testbot を 作って、自分と Friend に する
    static func makeFriendBot(myUID: String, bot: String = "testbot") async throws {
        _ = try await call("bot", ["bot": bot])
        _ = try await call("bot/befriend", ["to_uid": myUID, "bot": bot])
    }
    /// testbot から 申請を 送る(承認の 画面を 試す 用)
    static func botRequests(myUID: String) async throws { _ = try await call("bot", [:]); _ = try await call("bot/request", ["to_uid": myUID]) }
    /// testbot に 写真を 1枚。posted = きのうの 1枚を のせた 状態(すぐ Home に 出る)/ pending = まだ のせて いない(ぼかしで 出る)
    static func botShoot(posted: Bool, tag: String = "テスト", bot: String = "testbot") async throws {
        _ = try await call("bot/shoot", ["mode": posted ? "posted" : "pending", "tag": tag, "bot": bot])
    }

    static func describe(_ e: Error) -> String {
        switch e {
        case Failure.disabled: return "つなぎ先が ありません(Debug ビルドか 確認)"
        case Failure.noToken: return "ADMIN_TOKEN が 未保存です(欄に 貼って 保存)"
        case Failure.notDev: return "dev の Worker ではないので 送りません"
        case Failure.http(let s, let c): return "\(s) \(c)" + (s == 403 ? "(ADMIN_TOKEN が ちがう)" : (s == 404 ? "(その ユーザーが dev に いない / production)" : ""))
        default: return e.localizedDescription
        }
    }
}
#endif
