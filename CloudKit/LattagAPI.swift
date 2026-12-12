import Foundation

/// lattag-server(Cloudflare Workers + D1 + R2)への つなぎ。Friend の 写真・申請・DM・Trip の 合言葉が 使う 共通の 口。
///
/// 接続先:`Info.plist` の `LattagAPIBaseURL`(ビルド設定 `LATTAG_API_BASE_URL`)。**Debug は dev の Worker・Release は 本番(`https://api.lattag.app`)**
/// (空に した ビルドだけ `enabled == false` で、今までの CloudKit / 古い Worker の ままに なる。元に もどす 時の 道。Docs/release-checklist.md)。
/// 手で つなぐ 時は UserDefaults `tripInviteServer`(前から ある 名前)に URL を 入れる。
enum LattagAPI {
    static let devURL = "https://lattag-api-dev.aihack-tatsuki.workers.dev"

    static var baseURL: URL? {
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "tripInviteServer"), let u = URL(string: s) { return u }      // 手で つなぐ(DEBUG だけ)
        #endif
        return bundledBaseURL
    }
    /// 段階65:Info.plist の 値は 動いて いる 間 かわらない ので 1回 だけ 読む
    /// (SocialBackend.isAPI は 写真 1枚ごとの OwnReveal から 呼ばれ、Home を 組み立てる たびに 何回も 読んで いた)
    private static let bundledBaseURL: URL? = {
        if let s = Bundle.main.object(forInfoDictionaryKey: "LattagAPIBaseURL") as? String, !s.isEmpty, let u = URL(string: s) { return u }
        return nil
    }()
    static var enabled: Bool { baseURL != nil }
    /// DEBUG:テスト用ユーザー(sim_user など)で 入って いる(登録は 管理側で 済む)
    static var devUIDActive: Bool {
        #if DEBUG
        return devUID != nil
        #else
        return false
        #endif
    }
    static var isDev: Bool { baseURL?.absoluteString.contains("lattag-api-dev") == true }

    // MARK: エラー(アプリの 言葉)

    enum Failure: Error, Equatable {
        case disabled, noToken, offline
        case http(Int, String)          // ステータス + サーバーの error コード
        case decode

        var status: Int { if case .http(let s, _) = self { return s }; return 0 }
        var code: String { if case .http(_, let c) = self { return c }; return "" }
        /// 電波の 問題(あとで 送りなおせば よい)
        var isTransient: Bool {
            switch self { case .offline, .noToken: return true
            case .http(let s, _): return s >= 500 || s == 0 || s == 408
            default: return false }
        }
        /// 画面に 出す 言葉(出さない ものは nil)
        var message: String? {
            if self == .noToken { return String(localized: "サインインが必要です(Appleで入っていない / Firebaseのトークンがない)") }
            switch code {
            case "lights_off": return LTCopy.s54ApiLightsOff
            case "daily_limit": return String(localized: "今日はもう3枚撮りました")
            case "too_early": return LTCopy.s54ApiTooEarly
            case "rate_limited": return String(localized: "しばらくしてから、もう一度")
            case "exif_not_allowed", "bad_type", "too_large": return String(localized: "写真を送れませんでした")
            case "not_found": return String(localized: "見つかりませんでした")
            case "forbidden": return String(localized: "このアカウントは使えません")
            default: return isTransient ? String(localized: "電波がもどったら、つづけます") : nil
            }
        }
    }

    // MARK: 時刻の 上書き(DEBUG だけ。dev の Worker だけが 受けつける)

    static let debugNowKey = "debugNow"
    /// DEBUG:ISO 文字列(例 2026-12-04T09:30:00+09:00)。空で 本物の 時刻
    static var debugNow: String? {
        #if DEBUG
        let s = UserDefaults.standard.string(forKey: debugNowKey) ?? ""
        return s.isEmpty ? nil : s
        #else
        return nil
        #endif
    }

    /// サーバーに 送る「今」。DEBUG で debugNow が あれば それ(日またぎの 判定に 使う)
    static var now: Date {
        if let s = debugNow, let d = ISO8601DateFormatter().date(from: s) { return d }
        return Date()
    }

    // MARK: 通信

    #if DEBUG
    /// DEBUG:Apple サインインなしで テスト用ユーザー(uid が sim_ か bot_)として dev に 入る。ADMIN_TOKEN は Keychain(DevAdminToken)。
    static let devUIDKey = "devUID"
    static let simulateOfflineKey = "devSimulateOffline"
    static var devUID: String? { let s = UserDefaults.standard.string(forKey: devUIDKey) ?? ""; return s.isEmpty ? nil : s }
    #endif

    /// 送る 前の 形(接続先 ・ 本人確認 ・ DEBUG の 時刻)。本文は 入れない(`call` か、裏で 送る `LattagBackgroundUpload` が ファイルから 入れる)
    static func request(_ method: String, _ path: String, query: [String: String] = [:], contentType: String? = nil, timeout: TimeInterval = 15) async throws -> URLRequest {
        guard let base = baseURL else { throw Failure.disabled }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: simulateOfflineKey) { throw Failure.offline }      // 「電波が ない」の 模擬
        #endif
        var auth: [String: String] = [:]
        #if DEBUG
        if isDev, let uid = devUID, let admin = DevAdminToken.load() { auth = ["X-Admin-Token": admin, "X-Dev-Uid": uid] }
        #endif
        if auth.isEmpty {
            guard let token = await AppleFirebaseAuth.idToken() else { throw Failure.noToken }
            auth = ["Authorization": "Bearer \(token)"]
        }
        var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.timeoutInterval = timeout
        for (k, v) in auth { req.setValue(v, forHTTPHeaderField: k) }
        if let debugNow { req.setValue(debugNow, forHTTPHeaderField: "X-Debug-Now") }
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        return req
    }

    @discardableResult
    static func call(_ method: String, _ path: String, query: [String: String] = [:], json: [String: Any]? = nil, raw: Data? = nil, contentType: String = "application/json", headers: [String: String] = [:]) async throws -> Data {
        var req = try await request(method, path, query: query, contentType: json != nil ? "application/json" : (raw != nil ? contentType : nil), timeout: raw == nil ? 15 : ((raw?.count ?? 0) > 1_000_000 ? 120 : 40))   // 段階41:動画(数MB)は 長めに
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }      // 段階79:アイコンの 元の 印(X-Avatar-Src)など
        if let json { req.httpBody = try JSONSerialization.data(withJSONObject: json) }
        else if let raw { req.httpBody = raw }
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch { throw Failure.offline }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            struct E: Decodable { let error: String? }
            throw Failure.http(status, (try? JSONDecoder().decode(E.self, from: data))?.error ?? "")
        }
        return data
    }

    static func get<T: Decodable>(_ path: String, query: [String: String] = [:], as: T.Type = T.self) async throws -> T {
        let d = try await call("GET", path, query: query)
        do { return try JSONDecoder().decode(T.self, from: d) } catch { throw Failure.decode }
    }
    static func send<T: Decodable>(_ method: String, _ path: String, json: [String: Any]? = nil, as: T.Type = T.self) async throws -> T {
        let d = try await call(method, path, json: json)
        do { return try JSONDecoder().decode(T.self, from: d) } catch { throw Failure.decode }
    }

    // MARK: 自分の 登録(dev だけ。本番は 友だちの 移行と いっしょに 入れる)

    private static var meDoneFor: String?
    /// dev の lattag-server は まだ ユーザーが いない ので、はじめて 呼ぶ 時に 自分を 登録する(DEBUG + dev だけ)
    static func ensureMe() async {
        #if !DEBUG
        await LattagAccount.ensureRegistered()      // 本番:サインインと 初回設定の あとで 名前・@ID を 登録
        #else
        let who = devUID ?? "firebase"
        guard meDoneFor != who, isDev else { return }
        let d = UserDefaults.standard
        if let uid = devUID {                                           // テスト用ユーザー(sim_user など)
            do { _ = try await call("POST", "/v1/me", json: ["handle": String(uid.prefix(20)), "display_name": "シミュレーター", "tags": [], "terms_version": "2026-12-01"]); meDoneFor = who }
            catch let f as Failure where f.status == 409 { meDoneFor = who }
            catch {}
            return
        }
        var handle = (d.string(forKey: "userID") ?? "").lowercased()
        if handle.range(of: "^[a-z0-9._]{3,20}$", options: .regularExpression) == nil { handle = "dev" + String((d.string(forKey: "firebaseUID") ?? "x").lowercased().filter { $0.isLetter || $0.isNumber }.prefix(10)) }
        let name = String(((d.string(forKey: "userName") ?? "").isEmpty ? "dev" : d.string(forKey: "userName")!).prefix(20))
        for i in 0..<3 {
            do {
                _ = try await call("POST", "/v1/me", json: ["handle": i == 0 ? handle : String((handle + String(Int.random(in: 10...99))).prefix(20)), "display_name": name, "tags": [], "terms_version": "2026-12-01"])
                meDoneFor = who; return
            } catch let f as Failure where f.status == 409 { meDoneFor = who; if f.code == "already_created" { return } }   // handle_taken なら 別の ID で もう一度
            catch { return }
        }
        #endif
    }
}

/// 友だち・写真を どこに 置くか。DEBUG の API モードでは lattag-server、それ以外は 今まで どおり
enum SocialBackend {
    case cloudkit, api
    static let overrideKey = "socialBackendApi"      // DEBUG:false で 今までの 動き(未設定は true)
    static var current: SocialBackend {
        guard LattagAPI.enabled else { return .cloudkit }
        #if DEBUG
        // 単体テストの 中は、明示的に スイッチを 入れた 時だけ api(今までの テストを 変えない ため)
        if underUnitTest { return UserDefaults.standard.bool(forKey: overrideKey) ? .api : .cloudkit }
        if UserDefaults.standard.object(forKey: overrideKey) != nil, !UserDefaults.standard.bool(forKey: overrideKey) { return .cloudkit }
        return .api
        #else
        return .api           // Release:本番の lattag-server(workers.dev)。接続先が 空の 版は 上の guard で .cloudkit
        #endif
    }
    static var isAPI: Bool { current == .api }
    #if DEBUG
    /// 段階65:単体テストの 中か(環境変数は 動いて いる 間 かわらない)。前は 呼ぶ たびに 環境変数 ぜんぶを 辞書に 作りなおして いた
    static let underUnitTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    #endif
}
