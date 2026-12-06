import UIKit
import SwiftData

// F-E-06:「1年のこす」は サーバー(POST・DELETE /v1/shots/:id/keep)で 行う。
// ・のこす:サーバーに 届いてから 端末(MEPickStore)に 写しを 置いて「1年のこしました」。
//   サーバーに ない 1枚(動画 ・ 送れなかった 1枚 ・ サーバーが もう 持って いない 1枚)は この iPhone だけに のこし、そう 伝える。
//   電波の 問題で 届かない 時は 何も 変えず「のこせませんでした」
// ・取り消す:サーバーに 届いてから 端末の 写しを 消す
// ・起動時:GET /v1/me の kept から 戻す(入れなおし・新しい iPhone でも 1年ぶんが 戻る)。
//   前の 版で 端末だけに のこした 1枚は、サーバーに まだ ある 間に 1回だけ サーバーへ のこす
// DEBUG で サーバーを 使わない モード(SocialBackend.cloudkit)では 端末だけ。
enum LattagKeep {
    /// GET /v1/me の kept の 1件
    struct Kept: Decodable, Equatable { var id: String; var url: String?; var takenAt: String; var tags: [String]? }

    /// のこした 結果
    enum Result: Equatable { case server, deviceOnly, failed }

    // MARK: 日 → サーバーの shot ID(のこした 1枚)

    private static let serverKey = "me.picks.server.v1"
    static var serverIDs: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: serverKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: serverKey) }
    }
    /// 取り消した / 消した 1枚(サーバーへの 反映が まだでも、起動時に 戻さない)
    private static let droppedKey = "me.picks.dropped.v1"
    private static var dropped: Set<String> {
        get { Set((UserDefaults.standard.array(forKey: droppedKey) as? [String]) ?? []) }
        set { UserDefaults.standard.set(Array(newValue.suffix(400)), forKey: droppedKey) }
    }

    // MARK: のこす ・ 取り消す

    /// どこに のこすか(サーバーの ID が ない 1枚 ・ 動画は 端末だけ)
    enum Route: Equatable { case server(String), deviceOnly }
    static func route(isAPI: Bool, serverID: String?, isVideo: Bool) -> Route {
        guard isAPI, !isVideo, let serverID else { return .deviceOnly }
        return .server(serverID)
    }
    /// サーバーの 返事から:電波の 問題は 失敗(あとで もう一度)、サーバーが その 1枚を もう 持って いない 時は 端末だけ
    static func outcome(for failure: LattagAPI.Failure) -> Result { failure.isTransient ? .failed : .deviceOnly }

    /// その日の 1枚を のこす。.server / .deviceOnly の 時だけ 端末へ 書いて よい(届く 前に 書かない)
    static func keep(day: String, captureDate: Date, isVideo: Bool = false) async -> Result {
        switch route(isAPI: SocialBackend.isAPI, serverID: LattagShotMap.serverID(forClient: QueuedShot.clientID(for: captureDate)), isVideo: isVideo) {
        case .deviceOnly:
            await releaseServerKeep(day: day)
            return .deviceOnly
        case .server(let sid):
            do {
                _ = try await LattagAPI.call("POST", "/v1/shots/\(sid)/keep", json: [:])
                var ids = serverIDs; ids[day] = sid; serverIDs = ids
                dropped.remove(sid)
                return .server
            } catch let f as LattagAPI.Failure {
                let r = outcome(for: f)
                if r == .deviceOnly { await releaseServerKeep(day: day) }
                return r
            } catch { return .failed }
        }
    }

    /// 端末だけに のこす 時:その日に サーバーで のこして いた 前の 1枚は 外す(入れなおした 時に 前の 1枚が 戻らない ように)
    private static func releaseServerKeep(day: String) async {
        guard SocialBackend.isAPI, let old = serverIDs[day] else { return }
        _ = try? await LattagAPI.call("DELETE", "/v1/shots/\(old)/keep")
        forget(day: day)
    }

    /// のこした 1枚を 取り消す(7日を すぎた 日の「この写真を消す」)。サーバーに 届いたら true
    static func unkeep(day: String) async -> Bool {
        guard SocialBackend.isAPI, let sid = serverIDs[day] else { return true }     // サーバーに のこして いない(端末だけ)
        do {
            _ = try await LattagAPI.call("DELETE", "/v1/shots/\(sid)/keep")
            forget(day: day)
            return true
        } catch { return false }
    }

    /// 写真ごと 消した 時(サーバーへは LattagReveal の 列が 送る)。起動時に 戻さない
    static func forget(day: String) {
        var ids = serverIDs
        if let sid = ids.removeValue(forKey: day) { dropped.insert(sid) }
        serverIDs = ids
    }

    // MARK: 起動時に 戻す

    /// 戻す 日と、端末から 外す 日(ほかの 端末で 取り消した 分)
    struct RestorePlan: Equatable { var restore: [String: Kept] = [:]; var drop: [String] = [] }

    /// 端末が 知って いる ID(serverIDs の 値)は その 日の まま(takenAt から 日を 計算しなおさない)。
    /// 知らない ID だけ takenAt(端末の タイムゾーン)で 日を きめる
    static func plan(kept: [Kept], serverIDs: [String: String], hasImage: (String) -> Bool, dropped: Set<String>, calendar: Calendar = .current) -> RestorePlan {
        var p = RestorePlan()
        let dayOfID = Dictionary(serverIDs.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })
        let live = Set(kept.map(\.id)).subtracting(dropped)
        for k in kept where !dropped.contains(k.id) {
            if let day = dayOfID[k.id] {
                if !hasImage(day) { p.restore[day] = k }                     // 端末の 写しだけ ない
                continue
            }
            guard let d = date(k.takenAt) else { continue }
            let day = ExposureDayStore.dayKey(for: d, calendar: calendar)
            if serverIDs[day] != nil { continue }                            // その 日は 別の 1枚を 知って いる(端末が 正)
            if let old = p.restore[day], (date(old.takenAt) ?? .distantPast) > d { continue }   // 1日 1枚(新しい 方)
            p.restore[day] = k
        }
        p.drop = serverIDs.filter { !live.contains($0.value) }.map(\.key).sorted()
        return p
    }

    /// 1回の 起動で 戻す 枚数(のこりは 次の 起動で)
    static let restorePerLaunch = 30
    private static var restoredThisLaunch = false
    private static let migratedKey = "me.picks.migratedToServer.v1"

    /// 起動時(前に 出た 時)に 1回。はじめの 動き(オープニング)が 終わって から 動かす。重い 処理(取る ・ 縮める)は main の 外
    static func restoreOnLaunch() async {
        guard SocialBackend.isAPI, !restoredThisLaunch else { return }
        restoredThisLaunch = true
        try? await Task.sleep(for: .seconds(4))
        await migrateDeviceOnlyPicks()
        guard let me: MeKept = try? await LattagAPI.get("/v1/me") else { restoredThisLaunch = false; return }
        let p = plan(kept: me.kept ?? [], serverIDs: serverIDs, hasImage: { MEPickStore.hasImage(day: $0) }, dropped: dropped)
        for day in p.drop {
            MEPickStore.remove(day: day)
            var ids = serverIDs; ids[day] = nil; serverIDs = ids
        }
        for (day, k) in p.restore.sorted(by: { $0.key > $1.key }).prefix(restorePerLaunch) {
            guard let s = k.url, let u = URL(string: s), let jpeg = await fetchSmallJPEG(u) else { continue }
            MEPickStore.setPrepared(day: day, shotID: k.id, jpeg: jpeg, tags: k.tags ?? [])
            var ids = serverIDs; ids[day] = k.id; serverIDs = ids
        }
    }

    /// 取って 720px に 縮めた JPEG(main の 外で)
    nonisolated private static func fetchSmallJPEG(_ url: URL) async -> Data? {
        await Task.detached(priority: .utility) { () -> Data? in
            guard let (data, resp) = try? await URLSession.shared.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return MEPickStore.smallJPEG(data)
        }.value
    }

    /// 前の 版で 端末だけに のこした 1枚を、サーバーに まだ ある(7日 以内)間に 1回だけ サーバーへ のこす
    private static func migrateDeviceOnlyPicks() async {
        guard !UserDefaults.standard.bool(forKey: migratedKey) else { return }
        let known = Set(serverIDs.keys)
        let ctx = LaterApp.sharedModelContainer.mainContext
        var allDone = true
        for (day, pid) in MEPickStore.picks where !known.contains(day) {
            guard let uuid = UUID(uuidString: pid),
                  let photo = try? ctx.fetch(FetchDescriptor<LaterPhoto>(predicate: #Predicate { $0.id == uuid })).first,
                  LattagShotMap.serverID(forClient: QueuedShot.clientID(for: photo.captureDate)) != nil else { continue }   // サーバーに もう ない
            if await keep(day: day, captureDate: photo.captureDate) == .failed { allDone = false }
        }
        if allDone { UserDefaults.standard.set(true, forKey: migratedKey) }
    }

    private struct MeKept: Decodable { var kept: [Kept]? }

    static func date(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }
}
