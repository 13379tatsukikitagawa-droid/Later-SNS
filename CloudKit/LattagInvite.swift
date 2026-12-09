import Foundation
import os

/// 招待リンク(https://<サーバー>/i/<コード>):Friend に なって もらう リンクを 作る / 開く / 受ける。
/// API の 版(Debug = dev の Worker・Release = 本番の api.lattag.app。`LattagAPI.enabled`)で 使う。
/// 段階79:direct(LINE ・ QR)も story(ストーリー)も 受けると 申請(招待した 本人が 承認で 友だち。相手が もう 申請して いれば すぐ 友だち)。
enum LattagInvite {
    static func isValid(code: String) -> Bool { code.count == 12 && code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }

    struct Preview: Decodable { let name: String; let handle: String; let avatarUrl: String?; let kind: String? }
    /// kind = リンクの 種類(読めない / 知らない 種類は nil。nil の 時は「すぐ友だち」と 書かない)
    enum PreviewResult: Equatable { case found(name: String, handle: String, kind: Kind?), notFound, failed }
    enum AcceptResult: Equatable { case friends, requested, notFound, rateLimited, failed }
    /// v165b:リンクの 種類。direct = LINE などで 送る・QR / story = ストーリーに 貼る(段階79:どちらも 申請制)
    enum Kind: String { case direct, story }

    // MARK: 自分の 招待リンク(v162:共有・QR・ストーリー・コピーは ぜんぶ ここから 読む。古い /u/<handle>(firebaseapp.com)は 作らない)

    /// 10分 おぼえる(サーバーは 使える リンクが あれば 同じ リンクを 返す。期限は 7日)。ログアウト・退会で 消す
    private final class LinkCache: @unchecked Sendable {
        let lock = NSLock()
        var url: URL?; var at = Date.distantPast
        var inflight: Task<URL?, Never>?
    }
    private static let cache = LinkCache()
    static let cacheSeconds: TimeInterval = 600

    /// いま おぼえている リンク(なければ nil。画面の 同期の 部分で 使う)
    static var cachedLink: URL? {
        cache.lock.lock(); defer { cache.lock.unlock() }
        return (cache.url != nil && Date().timeIntervalSince(cache.at) < cacheSeconds) ? cache.url : nil
    }
    private static func forget(_ c: LinkCache) {
        c.lock.lock(); defer { c.lock.unlock() }
        c.url = nil; c.at = .distantPast
    }
    private static func rememberStory(_ u: URL) {
        storyCache.lock.lock(); defer { storyCache.lock.unlock() }
        storyCache.url = u; storyCache.at = Date()
    }
    private static func remember(_ u: URL?) {
        cache.lock.lock(); defer { cache.lock.unlock() }
        if let u { cache.url = u; cache.at = Date() }
    }
    /// ログアウト・退会:前の 人の リンクを 次の 人に 出さない
    static func clearCache() {
        for c in [cache, storyCache] {
            c.lock.lock()
            c.url = nil; c.at = .distantPast; c.inflight?.cancel(); c.inflight = nil
            c.lock.unlock()
        }
    }

    // MARK: ストーリー用の リンク(申請制)。LINE などの リンク・QR(direct)とは べつの リンク
    private static let storyCache = LinkCache()
    /// ストーリーに 貼る リンク(申請制)。いま おぼえている もの か、`timeout` 秒 まで 待って 作る。できなければ nil
    static func storyLink(timeout seconds: TimeInterval) async -> URL? {
        if let u = cachedStoryLink { return u }
        return await withTaskGroup(of: URL?.self) { g in
            g.addTask { await fetchStoryLink() }
            g.addTask { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); return nil }
            let first = await g.next() ?? nil
            g.cancelAll()
            return first
        }
    }
    static var cachedStoryLink: URL? {
        storyCache.lock.lock(); defer { storyCache.lock.unlock() }
        return (storyCache.url != nil && Date().timeIntervalSince(storyCache.at) < cacheSeconds) ? storyCache.url : nil
    }
    private static func fetchStoryLink() async -> URL? {
        guard SocialBackend.isAPI else { return nil }
        if let u = cachedStoryLink { return u }
        storyCache.lock.lock()
        if let t = storyCache.inflight { storyCache.lock.unlock(); return await t.value }
        let t = Task<URL?, Never> {
            await LattagAPI.ensureMe()
            // F-D-03:kind を 知らない 古い サーバーは direct を 返す → story と 名のらない 返事は「ストーリーの リンクは ない」(SNS に direct を 流さない)
            guard let r: KindedReply = try? await LattagAPI.send("POST", "/v1/invites", json: ["kind": "story"]), r.kind == Kind.story.rawValue else { return nil }
            return URL(string: r.url)
        }
        storyCache.inflight = t
        storyCache.lock.unlock()
        let u = await t.value
        storyCache.lock.lock(); storyCache.inflight = nil
        if let u { storyCache.url = u; storyCache.at = Date() }
        storyCache.lock.unlock()
        return u
    }
    /// POST /v1/invites の 返事(kind は 0006 より 前の サーバーでは ない)
    struct KindedReply: Decodable { let url: String; let kind: String? }

    /// F-D-03(決まり5):共有シートに わたす 2つの リンク。story が 作れない・direct と 同じ 時は nil(呼ぶ 側は ひらかずに「作れませんでした」)
    static func splitLinks(timeout seconds: TimeInterval) async -> (direct: URL, story: URL)? {
        async let d = myLink(timeout: seconds)
        async let s = storyLink(timeout: seconds)
        guard let direct = await d, let story = await s else { return nil }
        return validSplit(direct: direct, story: story)
    }
    static func validSplit(direct: URL, story: URL) -> (direct: URL, story: URL)? { direct == story ? nil : (direct, story) }

    /// 起動・Home を ひらいた 時に 先に 作って おく(共有を 押した 時に 待たせない)
    static func prefetch() { guard SocialBackend.isAPI else { return }; Task { _ = await myLink() } }

    /// 自分の 招待リンク(使える リンクが あれば それ。なければ 新しく)。同時に 何回 呼んでも サーバーへは 1回
    static func myLink() async -> URL? {
        guard SocialBackend.isAPI else { return nil }
        if let u = cachedLink { return u }
        cache.lock.lock()
        if let t = cache.inflight { cache.lock.unlock(); return await t.value }
        let t = Task<URL?, Never> {
            await LattagAPI.ensureMe()
            struct R: Decodable { let url: String }
            guard let r: R = try? await LattagAPI.send("POST", "/v1/invites", json: [:]) else { return nil }
            return URL(string: r.url)
        }
        cache.inflight = t
        cache.lock.unlock()
        let u = await t.value
        cache.lock.lock(); cache.inflight = nil; cache.lock.unlock()
        remember(u)
        return u
    }

    /// `seconds` まで 待って、できなければ nil(共有シートを ひらく 前に 使う。できなければ「作れませんでした」を 出す)
    static func myLink(timeout seconds: TimeInterval) async -> URL? {
        if let u = cachedLink { return u }
        return await withTaskGroup(of: URL?.self) { g in
            g.addTask { await myLink() }
            g.addTask { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); return nil }
            let first = await g.next() ?? nil
            g.cancelAll()
            return first
        }
    }

    /// 作りなおす(前の リンクは ぜんぶ 使えなく なる)。F-G-03:すぐ友だちの リンク(direct)と ストーリーの リンク(story)の 両方。
    /// 新しい direct の リンクを 返す(作れなければ nil・前の リンクの 控えは 消す)。いまの 友だちは そのまま
    /// story を 先、direct を 最後に 作りなおす(kind を 知らない 古い サーバーでは 2回目が 1回目を 止めるので、最後の direct が いつも 生きて いる リンク)。
    /// 両方 とおった 時だけ 成功。古い リンクの 控えは かならず 消し、`lattagInviteRegenerated` を 知らせる(画面が 前の リンクを 使わない ように)
    static func regenerate() async -> URL? {
        guard SocialBackend.isAPI else { return nil }
        await LattagAPI.ensureMe()
        for c in [cache, storyCache] { forget(c) }
        let s: KindedReply? = try? await LattagAPI.send("POST", "/v1/invites", json: ["regenerate": true, "kind": "story"])
        let r: KindedReply? = try? await LattagAPI.send("POST", "/v1/invites", json: ["regenerate": true, "kind": "direct"])
        await MainActor.run { NotificationCenter.default.post(name: .lattagInviteRegenerated, object: nil) }
        guard s != nil, let r, let u = URL(string: r.url) else { return nil }
        remember(u)
        // story と 名のる 別の リンクの 時だけ 控える(古い サーバーでは 控えない → 次の 共有で 作れず、SNS には 出さない)
        if let s, s.kind == Kind.story.rawValue, let su = URL(string: s.url), su != u {
            rememberStory(su)
        }
        return u
    }

    /// 段階79:プレビューで 来た アイコンの URL(コードごと ・ 10分で 切れる 署名つき)。カードが 顔を 出す ために 読む
    private static let avatarURLs = OSAllocatedUnfairLock(initialState: [String: URL]())
    static func previewAvatarURL(code: String) -> URL? { avatarURLs.withLock { $0[code] } }

    static func preview(code: String) async -> PreviewResult {
        guard isValid(code: code) else { return .notFound }
        do {
            let p: Preview = try await LattagAPI.get("/v1/invites/\(code)")
            avatarURLs.withLock { $0[code] = p.avatarUrl.flatMap(URL.init(string:)) }
            return .found(name: p.name, handle: p.handle, kind: kind(p.kind))
        } catch let f as LattagAPI.Failure { return f.status == 404 ? .notFound : .failed }
        catch { return .failed }
    }

    /// リンクの 種類(サーバーの 1つの 返事から 読む)。ない ・ 知らない 種類は nil(LOCKED 5:わからない 時に 即 友だちの 文を 出さない)
    static func kind(_ raw: String?) -> Kind? { raw.flatMap(Kind.init(rawValue:)) }

    /// リンクを 受けた 返事の status → 結果(direct = friends ・ story = requested ・ 知らない 値は 失敗。LOCKED 5:わからない 時に 友だちと 言わない)
    static func acceptResult(status: String) -> AcceptResult { status == "friends" ? .friends : (status == "requested" ? .requested : .failed) }

    static func accept(code: String) async -> AcceptResult {
        guard isValid(code: code) else { return .notFound }
        await LattagAPI.ensureMe()
        struct R: Decodable { let status: String }
        do { let r: R = try await LattagAPI.send("POST", "/v1/invites/\(code)/accept", json: [:]); return acceptResult(status: r.status) }
        catch let f as LattagAPI.Failure { return f.status == 404 ? .notFound : (f.status == 429 ? .rateLimited : .failed) }
        catch { return .failed }
    }
}

/// ログイン前に ひらいた 招待コードを 控えて おく(初回設定の 友だちの 段で 出す・受けなければ 設定の あとで シート)
enum LattagInvitePending {
    private static let key = "pendingInviteCode"
    /// 「招待されて、来ましたか?」の 貼りつけシートを 出したか(LaterApp の @AppStorage と 同じ 名前)
    static let pastePromptKey = "invitePastePromptShown"
    static var code: String? { UserDefaults.standard.string(forKey: key) }
    /// 段階8(F-A-05):招待コードが ある 人には 貼りつけシートを 出さない(コードで もう 来て いる)。初回設定の 画面にも 知らせる
    static func set(_ c: String) {
        UserDefaults.standard.set(c, forKey: key)
        UserDefaults.standard.set(true, forKey: pastePromptKey)
        NotificationCenter.default.post(name: .lattagInvitePending, object: c)
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// 段階79:サインイン ・ はじめての 設定の 前に ひらいた `/u/<ID>` の リンク(LINE から など)を 控える。
/// 前は CloudKit の 名簿で さがして いて、サーバーの 友だち(API の 版)では 設定の あとに カードが 出ず リンクが なくなって いた。
/// 設定が すんだら LaterApp が その 人の カード(FriendLinkSheetV108:申請 / 承認)を 出す
enum FriendLinkPendingS79 {
    static let key = "pendingFriendLinkHandle"
    static func handle(defaults: UserDefaults = .standard) -> String? {
        let h = defaults.string(forKey: key) ?? ""
        return h.isEmpty ? nil : h
    }
    static func set(_ handle: String, defaults: UserDefaults = .standard) {
        let h = HandleRules.normalize(handle)
        guard HandleRules.validate(h) == nil else { return }
        defaults.set(h, forKey: key)
        defaults.set(true, forKey: LattagInvitePending.pastePromptKey)          // リンクで もう 来て いる(貼りつけの お願いは 出さない)
    }
    /// 出す 時に 1回 だけ 取りだす(2回 出さない)
    static func take(defaults: UserDefaults = .standard) -> String? {
        guard let h = handle(defaults: defaults) else { return nil }
        defaults.removeObject(forKey: key)
        return h
    }
    static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}

extension Notification.Name {
    /// アプリ内の QR 読み取りで 招待リンク(`/i/<コード>`)を 読んだ(object = コード)。LaterApp が 受けて 招待カードを 出す
    static let lattagInviteScanned = Notification.Name("lattagInviteScanned")
}

extension Notification.Name {
    /// 段階8(F-A-05):招待コード(`/i/<コード>`)を 控えた(object = コード)。初回設定の 友だちの 段が 招待した 人を 出す
    static let lattagInvitePending = Notification.Name("lattagInvitePending")
    /// F-G-03:招待リンクを 作りなおした(前の リンクを 持って いる 画面は すてる)
    static let lattagInviteRegenerated = Notification.Name("lattagInviteRegenerated")
}
