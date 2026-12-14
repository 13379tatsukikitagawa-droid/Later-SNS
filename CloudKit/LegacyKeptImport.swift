import UIKit

// S104:「1年のこす 1枚」は なくした。自分の 写真は 端末 + 自分の iCloud(ME の ゾーン)に ずっと のこる。
// 前の 版で のこした 1枚(MEPickStore の 写し)は そのまま ずっと 見られる(消すのは 本人が「消す」を 押した 時 だけ)。
// ここは 前の 版の 写しを なくさない ための 引っこし だけ:
// ・起動時:サーバー(GET /v1/me の kept)に まだ ある 1枚で、この 端末に 写しが ない 日だけ 取って 置く(入れなおした 人)。
//   サーバーから 消えても 端末の 写しは 消さない(前の 版は ここで 消して いた)
// ・本人が 消した 時:サーバーの 写しも 手ばなす(DELETE /v1/shots/:id/keep → 7日を すぎて いれば サーバーの 片づけで 消える)
// 新しく「のこす」(POST …/keep)は 送らない。サーバーの 道は 前の 版の アプリの ために のこして ある
enum LegacyKeptImport {
    /// GET /v1/me の kept の 1件
    struct Kept: Decodable, Equatable { var id: String; var url: String?; var takenAt: String; var tags: [String]? }

    // MARK: 日 → サーバーの shot ID(前の 版と 同じ キー ・ 引っこしの 間 だけ 使う)

    private static let serverKey = "me.picks.server.v1"
    static var serverIDs: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: serverKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: serverKey) }
    }
    /// 本人が 消した 1枚(起動時に 戻さない)
    private static let droppedKey = "me.picks.dropped.v1"
    private static var dropped: Set<String> {
        get { Set((UserDefaults.standard.array(forKey: droppedKey) as? [String]) ?? []) }
        set { UserDefaults.standard.set(Array(newValue.suffix(400)), forKey: droppedKey) }
    }

    /// 戻す 日(端末に 写しが ない 日 だけ)。端末が 知って いる ID は その 日の まま、知らない ID は takenAt の 日。
    /// 1日 1枚(新しい 方)。外す 日は 作らない(サーバーから 消えても 端末の 写しは のこす)
    static func plan(kept: [Kept], serverIDs: [String: String], hasImage: (String) -> Bool, dropped: Set<String>, calendar: Calendar = .current) -> [String: Kept] {
        var out: [String: Kept] = [:]
        let dayOfID = Dictionary(serverIDs.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })
        for k in kept where !dropped.contains(k.id) {
            if let day = dayOfID[k.id] {
                if !hasImage(day) { out[day] = k }
                continue
            }
            guard let d = date(k.takenAt) else { continue }
            let day = ExposureDayStore.dayKey(for: d, calendar: calendar)
            if serverIDs[day] != nil || hasImage(day) { continue }
            if let old = out[day], (date(old.takenAt) ?? .distantPast) > d { continue }
            out[day] = k
        }
        return out
    }

    /// 1回の 起動で 戻す 枚数(のこりは 次の 起動で)
    static let restorePerLaunch = 30
    private static var ranThisLaunch = false

    /// 起動時(オープニングの あと)に 1回。重い 処理(取る ・ 縮める)は main の 外
    static func restoreOnLaunch() async {
        guard SocialBackend.isAPI, !ranThisLaunch else { return }
        ranThisLaunch = true
        try? await Task.sleep(for: .seconds(4))
        guard let me: MeKept = try? await LattagAPI.get("/v1/me") else { ranThisLaunch = false; return }
        let p = plan(kept: me.kept ?? [], serverIDs: serverIDs, hasImage: { MEPickStore.hasImage(day: $0) }, dropped: dropped)
        for (day, k) in p.sorted(by: { $0.key > $1.key }).prefix(restorePerLaunch) {
            guard let s = k.url, let u = URL(string: s), let jpeg = await fetchSmallJPEG(u) else { continue }
            MEPickStore.setPrepared(day: day, shotID: k.id, jpeg: jpeg, tags: k.tags ?? [])
            var ids = serverIDs; ids[day] = k.id; serverIDs = ids
        }
    }

    /// 本人が その 日の 写しを 消した:起動時に 戻さない + サーバーの 写しも 手ばなす(とどかなくても 端末では 消える)
    static func release(day: String) {
        var ids = serverIDs
        guard let sid = ids.removeValue(forKey: day) else { return }
        serverIDs = ids
        dropped.insert(sid)
        guard SocialBackend.isAPI else { return }
        Task { _ = try? await LattagAPI.call("DELETE", "/v1/shots/\(sid)/keep") }
    }

    /// 取って 720px に 縮めた JPEG(main の 外で)
    nonisolated private static func fetchSmallJPEG(_ url: URL) async -> Data? {
        await Task.detached(priority: .utility) { () -> Data? in
            guard let (data, resp) = try? await URLSession.shared.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return MEPickStore.smallJPEG(data)
        }.value
    }

    private struct MeKept: Decodable { var kept: [Kept]? }

    static func date(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }
}
