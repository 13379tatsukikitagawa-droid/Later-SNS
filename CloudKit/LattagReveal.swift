import UIKit
import Observation

// 段階 B:ひらく → のせる(DEBUG の API モードだけ。Release は 何も しない)。
// ・ひらく 写真は **サーバーが 選んだ 1枚だけ**。端末の 時計や 撮った 順では ひらかない(抜け道を 作らない)
// ・サーバーに つながらない 時は ローカルで 選ばず「電波が もどったら ひらきます」。つながったら ひらく
// ・のせる / 自分だけ / のせるのを やめる / 消す は、端末の 保存(YesterdayPostStore)が 先。サーバーへは 追加で 送り、電波が ない 時は 待ちに 入れる
// ・端末の 写真は 消さない(消すのは「消す」を 選んだ 時だけ。今までどおり)

/// サーバーが ひらいた 写真の 記録(今日の ぶん)。OwnReveal が API モードで「ひらいたか」を 決める 元
nonisolated enum LattagOpenState {
    struct Entry: Codable, Sendable { var serverID: String; var captureMs: Double?; var day: String }
    private static let key = "lattagOpened.v1"

    static func day(of date: Date) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    /// DEBUG で 時刻を 進めて いる 時は その 時刻の 日。ふだんは 渡された 時刻
    static func reference(_ now: Date) -> Date { LattagAPI.debugNow != nil ? LattagAPI.now : now }

    static var all: [Entry] {
        guard let d = UserDefaults.standard.data(forKey: key), let e = try? JSONDecoder().decode([Entry].self, from: d) else { return [] }
        return e
    }
    private static func save(_ e: [Entry]) { UserDefaults.standard.set(try? JSONEncoder().encode(Array(e.suffix(60))), forKey: key) }

    static func record(serverID: String, captureMs: Double?, at now: Date) {
        var e = all
        guard !e.contains(where: { $0.serverID == serverID }) else { return }
        e.append(Entry(serverID: serverID, captureMs: captureMs, day: day(of: reference(now))))
        save(e)
    }
    static func today(_ now: Date) -> [Entry] { let d = day(of: reference(now)); return all.filter { $0.day == d } }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// きのうの 写真 1枚の 状態。ひらいて いれば .open、まだなら あと何こま
    static func status(takenAt: Date, yesterdayCount: Int, now: Date) -> OwnReveal.Status {
        let opened = today(now)
        if opened.contains(where: { ($0.captureMs).map { abs($0 / 1000 - takenAt.timeIntervalSince1970) < 1.5 } ?? false }) { return .open }
        return .waiting(shots: max(1, yesterdayCount - opened.count))
    }
}

/// サーバーへ 送る 操作の 待ち(電波が ない 時)。撮った 時刻から 作る clientID で 持ち、送る 時に サーバーの ID を 引く
nonisolated struct PendingAction: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable { case post, privateShot = "private", unpost, delete }
    var kind: Kind
    var clientID: String?
    var serverID: String?

    var path: String {
        switch kind { case .post: return "post"; case .privateShot: return "private"; case .unpost: return "unpost"; case .delete: return "" }
    }
}

@MainActor
enum LattagReveal {
    static func log(_ s: String) { print("[LattagReveal] \(s)") }

    // MARK: ひらく

    struct Opened {
        var serverID: String
        var takenAt: Date?
        var captureMs: Double?          // 端末の 写真との 対応(あれば)
        var tags: [String]
        var place: String?
        var imageURL: URL?
    }
    enum OpenResult {
        case opened(Opened)
        case nothing                    // いま ひらける 枚数が ない
        case offline                    // 「電波が もどったら ひらきます」
        case tooEarly                   // 9:00 より 前
        case failed(String)
    }

    /// サーバーが 選んだ 1枚を ひらく(今日 撮った 枚数 − もう ひらいた 枚数 が 1以上の 時だけ)
    static func open() async -> OpenResult {
        guard SocialBackend.isAPI else { return .nothing }
        await LattagAPI.ensureMe()
        struct S: Decodable { let id: String; let takenAt: String?; let tags: [String]?; let place: String?; let url: String? }
        struct R: Decodable { let opened: S? }
        do {
            let r: R = try await LattagAPI.send("POST", "/v1/shots/open", json: [:])
            guard let s = r.opened else { return .nothing }
            let ms = LattagShotMap.clientID(forServer: s.id).flatMap { Double($0.dropFirst(3)) }
            LattagOpenState.record(serverID: s.id, captureMs: ms, at: Date())
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return .opened(Opened(serverID: s.id, takenAt: s.takenAt.flatMap { f.date(from: $0) }, captureMs: ms, tags: s.tags ?? [], place: s.place, imageURL: s.url.flatMap(URL.init(string:))))
        } catch let f as LattagAPI.Failure {
            if f.code == "too_early" { return .tooEarly }
            if f.isTransient { return .offline }
            return .failed("\(f.status) \(f.code)")
        } catch { return .failed(error.localizedDescription) }
    }

    /// 端末の 撮影枚数から 見積もった「まだ ひらける はずの 枚数」(サーバーに 聞くかの めやす。決めるのは サーバー)
    static func owedHint(now: Date, ownCaptureDates: [Date]? = nil) -> Int {
        max(0, OwnReveal.localExpectedOpenCount(now: now, ownCaptureDates: ownCaptureDates) - LattagOpenState.today(now).count)
    }

    /// つながらない 時の 1行(文字列表)。F-G-08:トーストに しない ・ 今日の フィルムの バーに のこす(LattagRevealStatus)
    static var offlineNote: String { LTCopy.revealOffline }

    // MARK: のせる ・ 自分だけ ・ のせるのを やめる ・ 消す(サーバーへ)

    private static let queueKey = "lattagActions.v1"
    private static var queued: [PendingAction] {
        get { (UserDefaults.standard.data(forKey: queueKey)).flatMap { try? JSONDecoder().decode([PendingAction].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: queueKey) }
    }
    static var pendingActionCount: Int { queued.count }
    private static var draining = false

    /// 端末の 写真(撮った 時刻)に ついて サーバーへ 送る。グループごとの 写しは 同じ 時刻なので 1回に まとめる
    static func sync(_ kind: PendingAction.Kind, captureDates: [Date]) {
        guard SocialBackend.isAPI else { return }
        var seen = Set<String>()
        for d in captureDates {
            let id = QueuedShot.clientID(for: d)
            if seen.insert(id).inserted { queued.append(PendingAction(kind: kind, clientID: id, serverID: nil)) }
        }
        drain()
    }
    /// サーバーの ID が わかって いる 時(端末に 写真が ない 確認用の 1枚など)
    static func sync(_ kind: PendingAction.Kind, serverID: String) {
        guard SocialBackend.isAPI else { return }
        queued.append(PendingAction(kind: kind, clientID: nil, serverID: serverID))
        drain()
    }

    /// 待ちを 順に 送る。電波の 問題で 止まったら あとで(アプリが 前に 出た 時・電波が もどった 時・写真の 送信の あと)
    static func drain() {
        guard SocialBackend.isAPI, !draining, !queued.isEmpty else { return }
        draining = true
        Task {
            defer { draining = false }
            var rest: [PendingAction] = []
            var stop = false
            for a in queued {
                if stop { rest.append(a); continue }
                guard let sid = a.serverID ?? a.clientID.flatMap({ LattagShotMap.serverID(forClient: $0) }) else {
                    // まだ サーバーに 送れて いない 写真(列に 残って いる)なら 待つ。列にも なければ あきらめる
                    if let c = a.clientID, LattagShotSync.isQueued(c) { rest.append(a) } else { log("対応する 写真が ないので 捨てた \(a.kind.rawValue)") }
                    continue
                }
                do {
                    if a.kind == .delete { try await LattagAPI.call("DELETE", "/v1/shots/\(sid)") }
                    else { try await LattagAPI.call("POST", "/v1/shots/\(sid)/\(a.path)", json: [:]) }
                    log("サーバーに 反映 \(a.kind.rawValue) \(sid.prefix(8))")
                } catch let f as LattagAPI.Failure {
                    if f.isTransient { rest.append(a); stop = true; log("つながらない あとで \(a.kind.rawValue)") }
                    else { log("反映できない(\(f.status) \(f.code))捨てた \(a.kind.rawValue) \(sid.prefix(8))") }      // 状態が ちがう(404)など
                } catch { rest.append(a); stop = true }
            }
            queued = rest
        }
    }
}


/// いま アプリの 上に シート / フルスクリーンの 画面が 出て いるか(DM・プロフィール・設定 など)。
/// 「あとから ひらく」は これが ない(= Today か Home の 画面)の 時だけ 出す
@MainActor
enum TopPresentation {
    static var hasPresentedModal: Bool {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return false }
        func found(_ vc: UIViewController) -> Bool { vc.presentedViewController != nil || vc.children.contains(where: found) }
        return found(root)
    }
}

/// F-G-08:9:00 の まわり(ひらく)の 失敗は トーストに せず、今日の フィルムの バーに のこす。
/// 撮った あと ひらけなかった(電波なし)間 true。あとで ひらけた ・ ひらく 物が ない と わかったら false
@MainActor @Observable
final class LattagRevealStatus {
    static let shared = LattagRevealStatus()
    #if DEBUG
    /// DEBUG `-debugRevealOffline YES`:今日の フィルムの バーに「電波がもどったらひらきます」を 出して 撮る
    var offlineWaiting = UserDefaults.standard.bool(forKey: "debugRevealOffline")
    #else
    var offlineWaiting = false
    #endif
}
