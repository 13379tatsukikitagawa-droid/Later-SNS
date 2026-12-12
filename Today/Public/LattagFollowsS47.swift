import Foundation
import Observation

// 段階47(鍵垢 / 公開垢 ・ 計画 S4〜S6):公開垢の 仕組みの アプリ側。
// ・初期は 鍵(今 いる 人も 全員 鍵)。鍵垢の ふるまいは 1バイトも 変えない(サーバーが visibility を 返さない = 鍵)
// ・公開垢:9:00 以降〜7日 以内の「公開」の 1枚 だけを、ログインした 人が プロフィールと フォロー中の フィードで 見られる
// ・フォローは 承認なしの 片方向(公開垢 だけ)。友だち(相互)は 今の まま 申請 → 承認
// ・数(フォロワー数 ・ フォロー数)は どこにも 出さない(LOCKED 3)
// ・どの 返事も 古い サーバー(キーが 無い)で 今の まま 動く(DTO は すべて Optional)

/// アカウントの 公開範囲
enum AccountVisibilityS47: String, Codable, Sendable, Equatable {
    case `private`, `public`
    /// サーバーの 値 → 公開範囲。無い ・ 知らない 値は 鍵(古い サーバー = 全員 鍵)
    static func from(_ raw: String?) -> AccountVisibilityS47 { raw == "public" ? .public : .private }
}

/// 1枚の 公開範囲(公開垢の 時 だけ 意味が ある)
enum ShotAudienceS47: String, Codable, Sendable, Equatable {
    case friends, `public`
    static func from(_ raw: String?) -> ShotAudienceS47? { raw.flatMap(ShotAudienceS47.init(rawValue:)) }
}

/// 公開垢の 決まり(テストできる 部分)
enum PublicRulesS47 {
    /// 撮った 1枚の 範囲:鍵垢は いつも 友だちだけ。公開垢は チップ「友だちだけ」が オンなら 友だちだけ、オフなら 公開(初期)
    static func audience(visibility: AccountVisibilityS47, friendsOnly: Bool) -> ShotAudienceS47 {
        visibility == .public && !friendsOnly ? .public : .friends
    }
    /// 撮る 画面に「友だちだけ」の チップを 出すか(公開垢 だけ)
    static func showsFriendsOnlyChip(visibility: AccountVisibilityS47) -> Bool { visibility == .public }
    /// 相手の プロフィールの 形
    enum ProfileMode: Equatable {
        case friend               // 友だち:今の まま
        case privateStranger      // 鍵垢 + 友だち前:今の まま + 鍵の 印
        case publicStranger       // 公開垢 + 友だち前:ライムの「フォロー」+ 白の「友だち申請」+ 公開の 写真
    }
    static func profileMode(isFriend: Bool, visibility: AccountVisibilityS47) -> ProfileMode {
        if isFriend { return .friend }
        return visibility == .public ? .publicStranger : .privateStranger
    }
    /// 段階57:［フォロー］(線の 2番目)を 出すか:公開垢 + 友だち前 + 申請が 来て いない 時。
    /// ライムは いつも 友だちの 申請 / 承認(友だちに なる 方が 主 ・ フォローは 公開の 写真だけ)
    static func showsFollow(mode: ProfileMode, relation: RelationV147) -> Bool {
        mode == .publicStranger && relation != .incoming
    }
    /// カバーの URL を 読むか:友だち(今の まま)か 公開垢(サーバーが 公開の 1枚の 時 だけ 返す)。鍵垢の 友だち前は 読まない(決まり 6)
    static func readsCover(isFriend: Bool, visibility: AccountVisibilityS47) -> Bool { isFriend || visibility == .public }
    /// カバーの 写真を 出すか(公開垢は 読めた 時 だけ ・ 無ければ 今の ベール)
    static func showsCover(isMe: Bool, isFriend: Bool, isPublic: Bool, hasCover: Bool) -> Bool {
        CoverVisibilityRulesV170.showsCoverPhoto(isMe: isMe, isFriend: isFriend) || (isPublic && hasCover)
    }
    /// 段階57 の レビュー:カバーに 封を した チェキ(「友だちになると見られる」)を 置くか = 鍵垢の 友だち前 だけ。
    /// 公開垢は 公開の 写真が 見られる ので 封を しない(公開の カバーが なければ 色 + 頭文字)
    static func veilsCover(isFriend: Bool, isPublic: Bool) -> Bool { !isFriend && !isPublic }
    /// お知らせの「新しい フォロワー」の 行に 出す 長さ(7日)
    static let newFollowerWindow: TimeInterval = 7 * 86_400
    /// 新しい フォロワーの 行(新しい 順 ・ 7日 以内 ・ 友だちは のぞく ・ followedAt で 決める)。バッジには 数えない
    static func newFollowers(_ list: [LattagFollowsS47.Person], now: Date, friendIDs: Set<String>) -> [LattagFollowsS47.Person] {
        list.filter { p in
            guard !friendIDs.contains(p.uid), let d = p.followedDate else { return false }
            return now.timeIntervalSince(d) < newFollowerWindow && now.timeIntervalSince(d) >= -300
        }.sorted { ($0.followedDate ?? .distantPast) > ($1.followedDate ?? .distantPast) }
    }
}

/// lattag-server の 公開垢の 道(`privacy_contract.md`)。DEBUG の API モード だけ(Release / CloudKit では 何も しない)
enum LattagFollowsS47 {
    /// フォロワー / フォロー中 の 1人(数は 返らない)
    /// `FollowUser = UserCard + { followedAt }`(約束 3)。数は 返らない
    struct Person: Decodable, Identifiable, Equatable, Sendable {
        let uid: String
        var handle: String?
        var name: String?
        var avatarUrl: String?
        var followedAt: String?
        var id: String { uid }
        var displayName: String { (name ?? "").isEmpty ? (handle.map { "@\($0)" } ?? LTCopy.wordFriend) : name! }
        var followedDate: Date? { followedAt.flatMap { ISO8601DateFormatter.lattag.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) } }
    }
    /// `{ followers: [...], next }` / `{ following: [...], next }`
    struct Page: Decodable, Sendable {
        var followers: [Person]?
        var following: [Person]?
        var next: String?
        var all: [Person] { followers ?? following ?? [] }
    }
    /// 公開の 写真(`PublicShot` ・ プロフィールの recent.shots の 1枚)。place は いつも null(読まない)
    struct Recent: Codable, Identifiable, Equatable, Sendable {
        let id: String
        var url: String?
        var takenAt: String?
        var postedAt: String?
        var tags: [String]? = nil
        var kind: String? = nil
        var durationMs: Int? = nil
        var videoUrl: String? = nil
    }
    /// `/v1/users/:uid` の `recent`(相手が 公開垢の 時 だけ)。見る 人の 0:00〜9:00 は locked + 空
    struct RecentBlock: Codable, Equatable, Sendable {
        var locked: Bool?
        var shots: [Recent]?
    }

    static var on: Bool { SocialBackend.isAPI }

    // MARK: 自分の 公開範囲

    /// `GET /v1/me` の visibility(無い = 鍵)。読めない 時は nil
    static func myVisibility() async -> AccountVisibilityS47? {
        struct Me: Decodable { let visibility: String? }
        guard on else { return nil }
        await LattagAPI.ensureMe()
        guard let me: Me = try? await LattagAPI.get("/v1/me") else { return nil }
        return .from(me.visibility)
    }

    /// 段階50:underAge = サーバーが 18歳 以上と 確かめられない(403 "age")・ birthYearLocked = サーバーに 前に 入れた ちがう 年が ある(409)
    enum SetResult: Equatable { case done(AccountVisibilityS47), limited, underAge, birthYearLocked, failed }
    /// `PUT /v1/me/visibility {visibility, birth_year?}`。鍵に したら サーバーが フォロワーを 全員 外す。
    /// 段階50:公開に する 時は 生まれ年も いっしょに 送る(サーバーは 1回 だけ のこす ・ 古い サーバーは 知らない 項目を すてる)
    static func setVisibility(_ v: AccountVisibilityS47, birthYear: Int? = nil) async -> SetResult {
        struct R: Decodable { let visibility: String? }
        guard on else { return .failed }
        do {
            let r: R = try await LattagAPI.send("PUT", "/v1/me/visibility", json: visibilityBody(v, birthYear: birthYear))
            return .done(r.visibility.map(AccountVisibilityS47.from) ?? v)
        } catch let f as LattagAPI.Failure { return setResult(failedStatus: f.status, code: f.code) }
        catch { return .failed }
    }
    /// 送る 本文(生まれ年は 公開に する 時 だけ)
    static func visibilityBody(_ v: AccountVisibilityS47, birthYear: Int?) -> [String: Any] {
        var b: [String: Any] = ["visibility": v.rawValue]
        if v == .public, let birthYear { b["birth_year"] = birthYear }
        return b
    }
    /// ことわられた 時(429 = しばらく ・ 403 "age" = 18歳 以上と 確かめられない ・ 409 "birth_year_locked" = 前の 年と ちがう)
    static func setResult(failedStatus status: Int, code: String) -> SetResult {
        if status == 429 { return .limited }
        if status == 403 && code == "age" { return .underAge }
        if status == 409 && code == "birth_year_locked" { return .birthYearLocked }
        return .failed
    }

    // MARK: フォロー

    enum FollowResult: Equatable { case following, privateAccount, limited, notFound, failed }
    /// `POST /v1/follows {uid}`。鍵垢は 409 private_account(→ 申請へ)
    static func follow(uid: String) async -> FollowResult {
        guard on else { return .failed }
        do { _ = try await LattagAPI.call("POST", "/v1/follows", json: ["uid": uid]); return .following }
        catch let f as LattagAPI.Failure { return followResult(status: f.status, code: f.code) }
        catch { return .failed }
    }
    /// 409 private_account = 鍵垢(申請へ)・ 404 = いない / ブロック ・ 429 = 回数
    static func followResult(status: Int, code: String) -> FollowResult {
        if code == "private_account" { return .privateAccount }
        switch status { case 429: return .limited; case 404: return .notFound; default: return .failed }
    }
    /// `DELETE /v1/follows/:uid`(204 ・ 知らせない)
    static func unfollow(uid: String) async -> Bool { await delete("/v1/follows/\(uid)") }
    /// `DELETE /v1/followers/:uid`(204 ・ フォロワーを 外す ・ 知らせない)
    static func removeFollower(uid: String) async -> Bool { await delete("/v1/followers/\(uid)") }
    private static func delete(_ path: String) async -> Bool {
        guard on else { return false }
        return (try? await LattagAPI.call("DELETE", path)) != nil
    }

    /// `GET /v1/followers` ・ `GET /v1/following`(本人 だけ ・ カーソル)。読めない 時は nil
    static func followers(cursor: String? = nil) async -> Page? { await page("/v1/followers", cursor: cursor) }
    static func following(cursor: String? = nil) async -> Page? { await page("/v1/following", cursor: cursor) }
    private static func page(_ path: String, cursor: String?) async -> Page? {
        guard on else { return nil }
        return try? await LattagAPI.get(path, query: cursor.map { ["cursor": $0] } ?? [:], as: Page.self)
    }

    /// `POST /v1/shots/:id/audience {audience}`(あとから 1枚の 範囲を 変える ・ 本人 だけ)。返事の 値(読めない 時は nil)
    static func setAudience(shotID: String, _ a: ShotAudienceS47) async -> ShotAudienceS47? {
        struct R: Decodable { let audience: String? }
        guard on else { return nil }
        guard let r: R = try? await LattagAPI.send("POST", "/v1/shots/\(shotID)/audience", json: ["audience": a.rawValue]) else { return nil }
        return ShotAudienceS47.from(r.audience) ?? a
    }
}

/// 自分の 公開範囲(1か所)。サーバーの 値を 端末に 控える(起動 直後 ・ 電波なしでも 撮る 画面の チップを 決める)
@MainActor @Observable
final class MyVisibilityS47 {
    static let shared = MyVisibilityS47()
    nonisolated static let key = "lattag.visibility.v1"
    private(set) var value: AccountVisibilityS47

    init(defaults: UserDefaults = .standard) { value = .from(Self.storedRaw(defaults: defaults)) }
    /// 控えの 値(MainActor の 外から 読む:撮った 1枚を 列に 入れる 時)
    nonisolated static func storedRaw(defaults: UserDefaults = .standard) -> String? {
        #if DEBUG
        if let d = defaults.string(forKey: "debugVisibility"), !d.isEmpty { return d }    // 見本どり 用(-debugVisibility public)
        #endif
        return defaults.string(forKey: key)
    }
    var isPublic: Bool { value == .public }

    func set(_ v: AccountVisibilityS47, defaults: UserDefaults = .standard) {
        value = v
        defaults.set(v.rawValue, forKey: Self.key)
    }
    /// サーバーから 読みなおす(読めない 時は 控えの まま)
    func refresh() async {
        #if DEBUG
        if !(UserDefaults.standard.string(forKey: "debugVisibility") ?? "").isEmpty { return }      // 見本どり 用の 値を 上書きしない
        #endif
        guard let v = await LattagFollowsS47.myVisibility() else { return }
        set(v)
    }
    /// ログアウト ・ 退会:鍵に もどす
    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        shared.value = .private
    }
}

/// 撮る 画面の「友だちだけ」(公開垢 だけ)。撮った あとは 空に(公開)。2枚目 以降は「さっきと 同じ」で もどせる
nonisolated enum AudienceDraftS47 {
    static let key = "lattag.friendsOnlyDraft.v1"
    static func load(defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: key) }
    static func save(_ on: Bool, defaults: UserDefaults = .standard) { defaults.set(on, forKey: key) }
    static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
    /// 撮った 瞬間の「友だちだけ」を その 1枚に 結びつける(キャプションは この あと すぐ 空に なる ・ 列に 入るのは 焼いた あと)。新しい 20件 まで
    private static let stampKey = "lattag.friendsOnlyByShot.v1"
    static func stamp(clientID: String, friendsOnly: Bool, defaults: UserDefaults = .standard) {
        var d = (defaults.dictionary(forKey: stampKey) as? [String: Bool]) ?? [:]
        d[clientID] = friendsOnly
        if d.count > 20 { for k in d.keys.sorted().prefix(d.count - 20) { d.removeValue(forKey: k) } }      // clientID は 時刻順
        defaults.set(d, forKey: stampKey)
    }
    /// その 1枚の「友だちだけ」(結びつけて いなければ 今の 下書き)
    static func friendsOnly(clientID: String, defaults: UserDefaults = .standard) -> Bool {
        ((defaults.dictionary(forKey: stampKey) as? [String: Bool]) ?? [:])[clientID] ?? load(defaults: defaults)
    }
    /// 列に 入れる 時の 範囲。撮った 時の 範囲を はっきり 送る(鍵垢 = friends:送る までに 公開へ 切りかえても 公開に ならない ・ 安全な 方)。
    /// 古い サーバーは 知らない 項目を 捨てる(写真は 今の まま 友だちだけ)
    static func audienceForQueue(visibilityRaw: String?, friendsOnly: Bool) -> String {
        PublicRulesS47.audience(visibility: .from(visibilityRaw), friendsOnly: friendsOnly).rawValue
    }
}
