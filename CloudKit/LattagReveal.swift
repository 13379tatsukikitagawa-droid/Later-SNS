import UIKit
import Observation

// 段階 B:ひらく → のせる(DEBUG の API モードだけ。Release は 何も しない)。
// ・ひらく 写真は **サーバーが 選んだ 1枚だけ**。端末の 時計や 撮った 順では ひらかない(抜け道を 作らない)
// ・サーバーに つながらない 時は ローカルで 選ばず「電波がもどったらひらきます」。つながったら ひらく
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
    /// S106:今日 サーバーが ひらいた 1枚の 撮った 時刻(ひらいた 順)。端末の 写真と 結べない 1枚は 入れない(数に しない)
    static func openedCaptures(_ now: Date) -> [Date] { today(now).compactMap { $0.captureMs.map { Date(timeIntervalSince1970: $0 / 1000) } } }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// きのうの 写真 1枚の 状態。ひらいて いれば .open、まだなら あと何こま
    static func status(takenAt: Date, yesterdayCount: Int, now: Date) -> OwnReveal.Status {
        let opened = today(now)
        if opened.contains(where: { ($0.captureMs).map { abs($0 / 1000 - takenAt.timeIntervalSince1970) < 1.5 } ?? false }) { return .open }
        return .waiting(shots: max(1, yesterdayCount - opened.count))
    }
}

/// 段階34:POST /v1/shots/open の 返事(ひらく 1枚が ない 時は opened = null)
nonisolated struct RevealOpenDTO: Decodable, Sendable {
    struct Shot: Decodable, Sendable { let id: String; let takenAt: String?; let tags: [String]?; let place: String?; let url: String?
        /// 段階40:動画(古い サーバーは 送らない → 写真)
        var kind: String? = nil; var durationMs: Int? = nil; var videoUrl: String? = nil }
    let opened: Shot?
}
/// 段階34:GET /v1/shots/mine?day= の 返事(必要な 所だけ。sealed の 間は url = null)
nonisolated struct ShotsMineDTO: Decodable, Sendable {
    struct Shot: Decodable, Sendable { let id: String; let url: String?
        /// 段階40:動画(video_contract ・ 古い サーバーは 送らない)
        var kind: String? = nil; var durationMs: Int? = nil; var videoUrl: String? = nil }
    let shots: [Shot]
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
        /// 段階40:動画なら サーバーの 署名つき URL(無ければ 写真)
        var video: ShotVideoSource? = nil
    }
    enum OpenResult {
        case opened(Opened)
        case nothing                    // いま ひらける 枚数が ない
        case offline                    // 「電波がもどったらひらきます」
        case tooEarly                   // 9:00 より 前
        case failed(String)
    }

    /// サーバーが 選んだ 1枚を ひらく(今日 撮った 枚数 − もう ひらいた 枚数 が 1以上の 時だけ)
    static func open() async -> OpenResult {
        guard SocialBackend.isAPI else { return .nothing }
        await LattagAPI.ensureMe()
        do {
            let r: RevealOpenDTO = try await LattagAPI.send("POST", "/v1/shots/open", json: [:])
            guard let s = r.opened else { return .nothing }
            let ms = LattagShotMap.clientID(forServer: s.id).flatMap { Double($0.dropFirst(3)) }
            LattagOpenState.record(serverID: s.id, captureMs: ms, at: Date())
            return .opened(opened(from: s, captureMs: ms))
        } catch let f as LattagAPI.Failure {
            if f.code == "too_early" { return .tooEarly }
            if f.isTransient { return .offline }
            return .failed("\(f.status) \(f.code)")
        } catch { return .failed(error.localizedDescription) }
    }

    /// 段階34:サーバーの 1枚 → ひらいた 1枚(日付の 読み方が サーバーと ずれたら StageE2EFeedContractTests が 落ちる)
    static func opened(from s: RevealOpenDTO.Shot, captureMs: Double?) -> Opened {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return Opened(serverID: s.id, takenAt: s.takenAt.flatMap { f.date(from: $0) }, captureMs: captureMs, tags: s.tags ?? [], place: s.place, imageURL: s.url.flatMap(URL.init(string:)),
                      video: ShotVideoSource.server(shotID: s.id, kind: s.kind, durationMs: s.durationMs, videoUrl: s.videoUrl))
    }

    /// 端末の 撮影枚数から 見積もった「まだ ひらける はずの 枚数」(サーバーに 聞くかの めやす。決めるのは サーバー)
    static func owedHint(now: Date, ownCaptureDates: [Date]? = nil) -> Int {
        max(0, OwnReveal.localExpectedOpenCount(now: now, ownCaptureDates: ownCaptureDates) - LattagOpenState.today(now).count)
    }

    /// つながらない 時の 1行(文字列表)。F-G-08:トーストに しない ・ 今日の フィルムの バーに のこす(LattagRevealStatus)
    static var offlineNote: String { LTCopy.revealOffline }

    /// F-C-04:撮った 直後に サーバーを 待つ 長さ(電波が ない 時は 待たない)
    static let serverWait: TimeInterval = RevealPrepRules.serverWait
    /// F-C-04:ひらく 画像を とりに 行く 長さの 上限(これを こえたら あとで ひらく)
    static let imageTimeout: TimeInterval = RevealPrepRules.imageTimeout

    /// F-C-04:ひらく 画像を とる(5秒で 打ち切る。既定の 60秒は 待たない)
    private static let imageSession: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = imageTimeout
        c.timeoutIntervalForResource = imageTimeout
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()
    /// F-C-04:ひらいた 1枚の 画像の URL を とりなおす(GET /v1/shots/mine?day= の その日の 自分の 1枚)
    static func freshImageURL(serverID: String, takenAt: Date?) async -> URL? {
        guard SocialBackend.isAPI else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Tokyo"); f.dateFormat = "yyyy-MM-dd"
        let day = f.string(from: takenAt ?? Date().addingTimeInterval(-86_400))     // ひらくのは きのう 撮った 1枚
        guard let r: ShotsMineDTO = try? await LattagAPI.get("/v1/shots/mine", query: ["day": day]) else { return nil }
        return r.shots.first { $0.id == serverID }?.url.flatMap(URL.init(string:))
    }

    static func fetchImage(_ url: URL) async -> UIImage? {
        guard let (d, r) = try? await imageSession.data(from: url), (r as? HTTPURLResponse)?.statusCode ?? 200 < 400 else { return nil }
        return UIImage(data: d)
    }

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
                    if let c = a.clientID, LattagShotSync.isQueued(c) { rest.append(a) } else { log("対応する写真がないので捨てた\(a.kind.rawValue)") }
                    continue
                }
                do {
                    if a.kind == .delete { try await LattagAPI.call("DELETE", "/v1/shots/\(sid)") }
                    else { try await LattagAPI.call("POST", "/v1/shots/\(sid)/\(a.path)", json: [:]) }
                    log("サーバーに反映\(a.kind.rawValue) \(sid.prefix(8))")
                } catch let f as LattagAPI.Failure {
                    if f.isTransient { rest.append(a); stop = true; log("つながらないあとで\(a.kind.rawValue)") }
                    else { log("反映できない(\(f.status) \(f.code))捨てた\(a.kind.rawValue) \(sid.prefix(8))") }      // 状態が ちがう(404)など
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


// MARK: - F-C-04:ひらく 準備中(撮った あと ひらけなかった 1枚)

/// 撮った 直後に ひらけなかった(電波なし ・ 失敗 ・ 画像が とれない)時の 文
nonisolated enum RevealPrepRules {
    /// 表の reveal.offline と 同じ 文(この enum は nonisolated なので LTCopy を 直接 読めない。Stage14 と 3b の テストが 同じかを 見る)
    static let offlineNote = String(localized: "電波がもどったらひらきます")
    static let serverWait: TimeInterval = 8
    static let imageTimeout: TimeInterval = 5

    /// 今日の フィルムの バー:上の 行
    static func title(_ n: Int) -> String? { n > 0 ? String(localized: "\(n)枚、ひらく準備中") : nil }
    /// 今日の フィルムの バー:下の 行(「電波がもどったら」は 電波が ない 時だけ)
    static func sub(offline: Bool) -> String { offline ? offlineNote : String(localized: "少ししたら、もう一度ひらきます") }
    /// VoiceOver は 1行に つなげる
    static func line(_ n: Int, offline: Bool) -> String? { title(n).map { String(localized: "\($0)・\(sub(offline: offline))") } }

    /// 撮った 直後の 待ち方:端末の 保存の 結果を 見てから 決める(まだ わからない 間は「準備中」に しない)。
    /// 保存 できた + 電波が ない → すぐ あとで ひらく。届いた → ひらく。まだ → 待つ(8秒まで)
    enum WaitStep: Equatable { case offlineNow, saveFailed, saveUnknown, open, wait, timedOut }
    static func waitStep(online: Bool, saveOK: Bool?, onServer: Bool, elapsed: TimeInterval) -> WaitStep {
        if saveOK == false { return .saveFailed }
        guard saveOK == true else { return elapsed >= serverWait ? .saveUnknown : .wait }
        if !online { return .offlineNow }
        if onServer { return .open }
        return elapsed >= serverWait ? .timedOut : .wait
    }

    /// 「N枚、ひらく準備中」の N:まだ ひらける はずの 枚数(端末の めやす)+ ひらいたが 画像が まだの 1枚。少なくとも 1
    static func preparingCount(owedHint: Int, hasOwedImage: Bool) -> Int { max(1, owedHint + (hasOwedImage ? 1 : 0)) }

    // ひらいたが 画像が とれない 1枚の とりなおし(署名つきの URL は 10分で 切れるので、毎回 URL を とりなおす)
    /// 電波が ある 時の とりなおしの 上限。こえたら あきらめる(写真は サーバーでは ひらいて いて、きのうの 画面に 出る)
    static let owedMaxTries = 6
    /// とりなおしの 間かく(5 → 10 → 20 → 30秒 …)
    static func owedRetryDelay(afterTries n: Int) -> TimeInterval { min(30, 5 * pow(2, Double(max(0, n - 1)))) }
    /// あきらめるか:上限 ・ 日を またいだ(ひらける のは その日の 24:00 まで)
    static func dropsOwed(tries: Int, openedAt: Date, now: Date, calendar: Calendar = .current) -> Bool {
        tries >= owedMaxTries || !calendar.isDate(openedAt, inSameDayAs: now)
    }

    /// 撮った 1枚の 分で サーバーが「失敗」を 返した 時の くり返しの 上限(こえたら バーを 消して、つぎの 起動に まかせる)
    static let failedMaxTries = 3
    static func failedRetryDelay(afterTries n: Int) -> TimeInterval { 30 * Double(max(1, n)) }
}

/// 今日の フィルムの バーが 見る「ひらく 準備中」(アプリの 中だけ。ひらけたら / ひらく 物が なければ 消す)
@MainActor @Observable
final class LattagRevealStatus {
    static let shared = LattagRevealStatus()
    private(set) var preparing = 0
    private(set) var offline = false

    init() {
        #if DEBUG
        // `-debugRevealPreparing offline`(または later):今日の フィルムの バーの「1枚、ひらく準備中」を 見る
        if let v = UserDefaults.standard.string(forKey: "debugRevealPreparing") { preparing = 1; offline = v != "later"; forced = true }
        // `-debugRevealOffline YES`(段階3b の 見本どり):電波なしの「1枚、ひらく準備中」
        else if UserDefaults.standard.bool(forKey: "debugRevealOffline") { preparing = 1; offline = true; forced = true }
        #endif
    }
    /// DEBUG の 起動引数で 決めた 時は 本物の 様子で 上書きしない
    @ObservationIgnored private var forced = false

    /// count:まだ ひらけて いない 本当の 枚数(RevealPrepRules.preparingCount)
    func mark(count: Int, offline: Bool) { guard !forced else { return }; preparing = max(1, count); self.offline = offline }
    func clear() { guard !forced else { return }; preparing = 0; offline = false }

    var title: String? { RevealPrepRules.title(preparing) }
    var sub: String { RevealPrepRules.sub(offline: offline) }
    var line: String? { RevealPrepRules.line(preparing, offline: offline) }
}
