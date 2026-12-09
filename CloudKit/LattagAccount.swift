import UIKit
import SwiftData

/// 本番(Release)でも 使う「サーバーの アカウント」:登録・端末(通知)・ログアウト・退会。
/// 人が サインインして 初回設定を 終えたら、名前・@ID・利用規約の 版を サーバー(lattag-server)に 登録する。
/// @ID が すでに 使われて いたら 少し 待って 再試行 → だめなら「@ID を かえて ください」(`handleConflict`)。
@MainActor
enum LattagAccount {
    /// 同意した 利用規約の 版(サーバーの `terms_version`)
    static let termsVersion = "2026-12-01"
    private static let regKey = "lattagRegistered.v1"
    private static let conflictKey = "lattagHandleConflict"

    static var handleConflict: Bool {
        get { UserDefaults.standard.bool(forKey: conflictKey) }
        set { UserDefaults.standard.set(newValue, forKey: conflictKey); if newValue { NotificationCenter.default.post(name: .lattagHandleConflict, object: nil) } }
    }

    // MARK: 登録の 控え(どの サーバーに どの uid で 登録ずみか)

    private static var tag: String? {
        guard let host = LattagAPI.baseURL?.host, let uid = UserDefaults.standard.string(forKey: "firebaseUID"), !uid.isEmpty else { return nil }
        return "\(host)|\(uid)"
    }
    static var isRegistered: Bool { tag != nil && UserDefaults.standard.string(forKey: regKey) == tag }
    private static func markRegistered() { UserDefaults.standard.set(tag, forKey: regKey) }

    // MARK: 登録

    enum RegisterResult: Equatable { case ok, handleTaken, failed }

    static func body(handle: String, name: String, tags: [String]) -> [String: Any] {
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        return ["handle": handle, "display_name": n.isEmpty ? "Lattag" : n,
                "tags": Array(tags.prefix(3)).map { ["t": String($0.prefix(10))] }, "terms_version": termsVersion]
    }

    static func register(handle: String, name: String, tags: [String]) async -> RegisterResult {
        do {
            _ = try await LattagAPI.call("POST", "/v1/me", json: body(handle: handle, name: name, tags: tags))
            markRegistered(); return .ok
        } catch let f as LattagAPI.Failure {
            if f.code == "already_created" { markRegistered(); return .ok }
            if f.code == "handle_taken" { return .handleTaken }
            return .failed
        } catch { return .failed }
    }

    /// 初回設定の とちゅうの PATCH /v1/me。`setup: true` = HandleService.claim(initialSetup:)と 同じく、@ID を 決めなおしても
    /// サーバーの 14日の 数に 入れない(登録から 24時間 以内 ・ まだ 変えて いない 人 だけ サーバーが 認める。古い サーバーは この 項目を 見ずに 捨てる)
    static func setupPatchBody(handle: String, name: String, tags: [String]) -> [String: Any] {
        var b = body(handle: handle, name: name, tags: tags)
        b.removeValue(forKey: "terms_version")
        b["setup"] = true
        return b
    }

    /// 段階8(F-A-02):初回設定の とちゅう(ID と タグを 決めて 友だちの 段に 来た 時)に 名前・@ID・タグを 登録する。
    /// 友だちの 段で 招待リンク(direct / story)を 作る・招待を 受ける 前提。登録ずみなら 名前と タグだけ そろえる(@ID が かわって いれば かえる)。
    /// @ID が かぶっても ここでは「@ID を かえて ください」を 出さない(設定の あとの ensureRegistered が 出す)
    @discardableResult
    static func registerDuringSetup(handle: String, name: String, tags: [String]) async -> RegisterResult {
        guard LattagAPI.enabled, tag != nil, HandleRules.validate(handle) == nil else { return .failed }
        if isRegistered {
            do { _ = try await LattagAPI.call("PATCH", "/v1/me", json: setupPatchBody(handle: handle, name: name, tags: tags)); return .ok }
            catch let f as LattagAPI.Failure { return f.code == "handle_taken" ? .handleTaken : .failed }
            catch { return .failed }
        }
        guard await AppleFirebaseAuth.idToken() != nil else { return .failed }
        let r = await register(handle: handle, name: name, tags: tags)
        if r == .ok { await registerDevice() }
        return r
    }

    private static var registering: Task<Void, Never>?

    /// サインインずみ・初回設定ずみで、まだ 登録して いなければ 登録する(何回 呼んでも 1回ずつ)。API の 呼び出しの 前に 呼ばれる
    static func ensureRegistered() async {
        if isRegistered { return }
        if let t = registering { await t.value; return }
        let t = Task { @MainActor in await doRegister() }
        registering = t
        await t.value
        registering = nil
    }

    private static func doRegister() async {
        let d = UserDefaults.standard
        guard d.bool(forKey: "isSetupCompleted"), tag != nil, await AppleFirebaseAuth.idToken() != nil else { return }
        let ctx = LaterApp.sharedModelContainer.mainContext
        guard let me = UserProfile.current(from: (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? []) else { return }
        let handle = HandleRules.normalize(me.username)
        guard HandleRules.validate(handle) == nil else { handleConflict = true; return }       // @ID が 正しく ない(ほぼ ない)→ かえて もらう
        for (i, wait) in [0.0, 1.0, 3.0].enumerated() {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            switch await register(handle: handle, name: me.name, tags: me.selfTags) {
            case .ok: handleConflict = false; await registerDevice(); return
            case .failed: return                                    // 電波など。あとで もう一度(次の 呼び出し)
            case .handleTaken: if i == 2 { handleConflict = true }   // 3回 とも だめ →「@ID を かえて ください」
            }
        }
    }

    // MARK: @ID を かえる

    enum ChangeResult: Equatable { case ok, taken, tooSoon, failed }

    /// サーバーで 使えるか(登録の まえの 確認。ほかの 人が 使って いれば false)
    static func serverHandleAvailable(_ handle: String) async -> Bool? {
        struct R: Decodable { let available: Bool }
        guard LattagAPI.enabled, let r = try? await LattagAPI.get("/v1/handles/\(handle)/available", as: R.self) else { return nil }
        return r.available
    }

    /// 登録ずみなら 変更(PATCH)・まだなら 登録(POST)。サーバーで かぶったら .taken
    static func changeHandle(_ new: String, name: String, tags: [String]) async -> ChangeResult {
        if !isRegistered {
            switch await register(handle: new, name: name, tags: tags) {
            case .ok: handleConflict = false; await registerDevice(); return .ok
            case .handleTaken: return .taken
            case .failed: return .failed
            }
        }
        do { _ = try await LattagAPI.call("PATCH", "/v1/me", json: ["handle": new]); handleConflict = false; return .ok }
        catch let f as LattagAPI.Failure {
            if f.code == "handle_taken" { return .taken }
            if f.code == "too_soon" { return .tooSoon }
            return .failed
        } catch { return .failed }
    }

    // MARK: 端末(通知)

    /// この 端末の 通知の トークンが 開発用(sandbox)か 本番用か。**ビルド設定では なく、実際に 署名に 入った aps-environment で 決める**
    /// (Xcode から 実機に 入れた Release は プロビジョニングが 開発用 → トークンも sandbox)
    static var deviceEnv: String { APNsEnvironment.current }
    private static var tokenHex: String? { UserDefaults.standard.string(forKey: "apnsTokenHex") }

    /// この 端末の 通知の トークンを サーバーに 登録(何回 よんでも 同じ)
    static func registerDevice() async {
        guard SocialBackend.isAPI, let hex = tokenHex, hex.count >= 16 else { return }
        await ensureRegistered()
        guard isRegistered || LattagAPI.devUIDActive else { return }
        _ = try? await LattagAPI.call("POST", "/v1/devices", json: ["token": hex, "env": deviceEnv])
        APNsLog.say("サーバーに 端末を 登録(env = \(deviceEnv))")
        await SocialClient.reconcilePrefs()                 // F-G-02:種類ごとの オフを サーバーに(まだ 無ければ 端末の 値を 上げる)
    }

    static func unregisterDevice() async {
        guard SocialBackend.isAPI, let hex = tokenHex, hex.count >= 16 else { return }
        _ = try? await LattagAPI.call("DELETE", "/v1/devices", json: ["token": hex])
    }

    // MARK: ログアウト・退会

    /// ログアウト:この 端末への 通知を 止め、ほかの 人の データ(Friend・写真・ひらいた 記録)を 端末から 消す。サーバーの アカウントは そのまま
    static func signOutCleanup() {
        guard SocialBackend.isAPI else { return }
        Task { await unregisterDevice() }                 // 先に(トークンが ある うちに)
        UserDefaults.standard.removeObject(forKey: regKey)
        handleConflict = false
        wipeLocalCaches()
    }

    static func wipeLocalCaches() {
        RosterCache.clear(); FeedImageCache.clear(); LattagOpenState.clear(); LattagInvitePending.clear(); FriendLinkPendingS79.clear(); LattagInvite.clearCache(); FriendAnnounceStoreV165.clear()
        try? FileManager.default.removeItem(at: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed/feed.json"))
        UserDefaults.standard.removeObject(forKey: "bumpFriends.api.v1"); UserDefaults.standard.removeObject(forKey: "bumpFriendNames.api.v1")
        FriendFeedStore.shared.reset()
    }

    /// 退会:サーバーの アカウントを 消す(写真・Friend・DM・招待。R2 の 写真も)。消せなかった 時は false(端末の データは まだ 消さない)。
    /// 段階50:このあと Firebase の ユーザーを 消す(もう もどせない)ので、端末の「登録ずみ」の 印は 信じず、Firebase の uid が あれば かならず DELETE を 送る。
    /// 「もう ない」と 見るのは サーバーが 403 / 404 を 返した 時 だけ(401 = 本人確認の 失敗 ・ 電波 は false で 止める)
    static func deleteServerAccount() async -> Bool {
        guard SocialBackend.isAPI else { return true }
        guard let who = tag ?? (LattagAPI.devUIDActive ? "dev|\(UserDefaults.standard.string(forKey: "devUID") ?? "")" : nil) else { return true }   // Firebase に 入った ことが ない = サーバーに アカウントが ない
        if UserDefaults.standard.string(forKey: deletedKey) == who { return true }            // この uid は もう 消した(Firebase の ユーザーを 消した あとの やりなおし)
        do { _ = try await LattagAPI.call("DELETE", "/v1/me") } catch {
            guard serverAccountGone(error) else { return false }
        }
        UserDefaults.standard.set(who, forKey: deletedKey)
        UserDefaults.standard.removeObject(forKey: regKey)
        wipeLocalCaches()
        return true
    }
    private static let deletedKey = "lattagServerDeleted.v1"

    /// DELETE /v1/me が ことわった わけが「アカウントが もう ない」か(サーバーの 入口は 無い ・ 退会ずみ ・ BAN を 403 で 返す)
    static func serverAccountGone(_ error: Error) -> Bool {
        guard let f = error as? LattagAPI.Failure else { return false }
        return f.status == 403 || f.status == 404
    }
}

extension Notification.Name {
    /// @ID が サーバーで かぶった(「@ID を かえて ください」を 出す)
    static let lattagHandleConflict = Notification.Name("lattagHandleConflict")
}


/// アプリに 入って いる aps-environment(`development` / `production`)。
/// ・開発用 / Ad Hoc の ビルドは `embedded.mobileprovision` を 持つ → その 中の aps-environment を 読む
/// ・TestFlight / App Store の ビルドは embedded.mobileprovision が ない → production
/// ・シミュレーターは トークンが 取れない(development あつかい)
nonisolated enum APNsEnvironment {
    /// プロビジョニングの 文字列から aps-environment の 値を 取る(なければ nil)。テストできる 純粋な 関数
    static func parse(_ text: String) -> String? {
        guard let key = text.range(of: "<key>aps-environment</key>") else { return nil }
        let rest = text[key.upperBound...]
        guard let open = rest.range(of: "<string>"), let close = rest.range(of: "</string>", range: open.upperBound..<rest.endIndex) else { return nil }
        let v = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return v == "production" || v == "development" ? v : nil
    }

    static var current: String {
        #if targetEnvironment(simulator)
        return "development"
        #else
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .isoLatin1) else { return "production" }   // App Store / TestFlight
        return parse(text) ?? "production"
        #endif
    }
}
