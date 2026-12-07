import UIKit

// F-G-01:アプリが 裏に 行った あとも、列(`LattagShotSync`)の 写真を 送り続ける(バックグラウンドの URLSession)。
// ・前に いる 間は `LattagShotSync.kick` が 送る。裏に 行く 時に、のこりの 1枚ずつ「次の 歩み」(作る → 本体 → ぼかし → 動画)を わたす
// ・段階41:動画の 歩みが 送れない(古い サーバーの 404 など)時は 動画 だけ あきらめて 1枚を 終える(ポスターの 写真 として 動く)
// ・1つ 終わる たびに システムが アプリを 裏で 起こすので、次の 歩みを わたす。前に もどったら 取り消して、前の 送り方で 続ける
// ・サーバーは 同じ client_shot_id の 作成 ・ 画像の 上書きを 同じ 1枚と して 扱う ので、前と 裏で 2回 送っても 1枚
// ・429 ・ 401 ・ 5xx は 間を あけて もう一度(上限 `ShotUploadRules.maxBackgroundAttempts`。こえたら 列に のこして 次に 前に 出た 時)
// ・作る 歩みは 撮った 日(日本時間)の うち だけ(わたす たびに `ShotUploadRules.tooLateToCreate` を 見る ・ 1つの 仕事は 1時間で 切る)
// ・送れない(日を またいだ ・ 撮れる 時間の 外 など)時だけ 列から 消して、理由を のこす(今日の フィルムの バーと シートが 1行で 出す)
// ・DEBUG の テスト用ユーザー(管理の 合言葉で 入る)の 時は 裏に わたさない(合言葉を 裏の 仕事として 端末に のこさない)
@MainActor
final class LattagBackgroundUpload: NSObject, URLSessionDataDelegate {
    static let shared = LattagBackgroundUpload()
    static let identifier = "\(Bundle.main.bundleIdentifier ?? "lattag").shot-upload"

    private var bodies: [Int: Data] = [:]                 // 返事の 本文(task ごと)
    private var working = 0                                // 終わった 知らせを 処理して いる 数
    private var eventsFinished = false
    private var systemCompletion: (() -> Void)?           // 裏で 起こされた 時に、ぜんぶ 処理したら システムへ 返す
    private var handingOff = false
    private var handOffAgain = false

    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        c.isDiscretionary = false                          // 撮った 1枚は すぐ 送る(Wi-Fi ・ 充電を 待たない)
        c.sessionSendsLaunchEvents = true                  // 終わったら アプリを 裏で 起こす(次の 歩みを わたす)
        c.timeoutIntervalForResource = ShotUploadRules.backgroundResourceTimeout     // 何日も 電波を 待たない(作る 仕事が 次の 日に 届かない)
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()

    /// 裏で 起こされた 起動:同じ 名前の セッションを 作りなおして、終わった 知らせを 受けとる
    func wake() { _ = session }

    /// AppDelegate(handleEventsForBackgroundURLSession)から。知らせを ぜんぶ 処理したら システムに 返す
    func attach(systemCompletion: @escaping () -> Void) {
        self.systemCompletion = systemCompletion
        _ = session
        returnToSystemIfDone()
    }

    /// 裏に 行く 時:少し 時間を もらって、列の のこりを 裏の セッションに わたす
    func handOffInBackground() async {
        guard SocialBackend.isAPI else { return }
        let time = BackgroundTaskBox.begin(name: "lattag.shot-upload")
        await handOff()
        time.end()
    }

    /// 列の のこりを 1枚ずつ、次の 歩みだけ わたす(もう わたして ある 1枚は そのまま)
    func handOff() async {
        guard !LattagAPI.devUIDActive else { return }                                  // DEBUG の テスト用ユーザーは 前に 出た 時に 送る
        if handingOff { handOffAgain = true; return }
        handingOff = true
        defer { handingOff = false }
        repeat {
            handOffAgain = false
            let busy = await busyClientIDs()
            for id in LattagShotSync.queuedClientIDs() where !busy.contains(id) {
                LattagShotSync.relaxProtection(id)
                guard var meta = LattagShotSync.readMeta(id) else { continue }          // ロック中で 読めない → 次に 前に 出た 時
                guard let step = ShotUploadRules.nextStep(meta) else { LattagShotSync.finish(meta); continue }
                if meta.attempts != 0 { meta.attempts = 0; LattagShotSync.writeMeta(meta) }
                await schedule(step, meta: meta, after: 0)
            }
        } while handOffAgain
    }

    /// 前に もどった:裏に わたした 仕事を 取り消す(前の 送り方が meta.json の 続きから 送る)
    func cancelAll() async {
        let tasks = await session.allTasks
        for t in tasks { t.cancel() }
        if !tasks.isEmpty { LattagShotSync.log("裏の 仕事を 取り消した \(tasks.count)件") }
    }

    // MARK: わたす

    /// taskDescription「撮影ID|歩み」
    static func describe(_ clientID: String, _ step: ShotUploadRules.Step) -> String { "\(clientID)|\(step.rawValue)" }
    static func parse(_ s: String?) -> (clientID: String, step: ShotUploadRules.Step)? {
        guard let s, let bar = s.lastIndex(of: "|"), let step = ShotUploadRules.Step(rawValue: String(s[s.index(after: bar)...])) else { return nil }
        let id = String(s[..<bar])
        return id.isEmpty ? nil : (id, step)
    }

    private func busyClientIDs() async -> Set<String> {
        let tasks = await session.allTasks
        return Set(tasks.filter { $0.state == .running || $0.state == .suspended }.compactMap { Self.parse($0.taskDescription)?.clientID })
    }

    /// 1つの 歩みを わたす。本文は ファイルから(バックグラウンドの セッションは ファイルからの 送信 だけ)
    private func schedule(_ step: ShotUploadRules.Step, meta: QueuedShot, after delay: TimeInterval) async {
        guard !LattagAPI.devUIDActive else { return }                                  // 管理の 合言葉を 裏の 仕事に のこさない
        // F-G-01:撮った 日(日本時間)を すぎた 1枚は 作らない(裏での もう一度 ・ どの 道も ここを 通る)。理由を のこす
        if ShotUploadRules.tooLateToCreate(step, captureMs: meta.captureMs, now: LattagAPI.now) { LattagShotSync.drop(meta.clientID, .stale); return }
        let dir = LattagShotSync.dir(for: meta.clientID)
        let file: URL
        let method: String
        let path: String
        let type: String
        switch step {
        case .create:
            file = dir.appendingPathComponent("create.json")
            do { try JSONSerialization.data(withJSONObject: meta.createBody).write(to: file, options: [.atomic, LattagShotSync.fileProtection]) }
            catch { return }                                                      // 列から 消えた あと など
            method = "POST"; path = "/v1/shots"; type = "application/json"
        case .full, .blur:
            guard let sid = meta.serverID else { return }
            file = dir.appendingPathComponent("\(step.rawValue).jpg")
            method = "PUT"; path = "/v1/shots/\(sid)/\(step.rawValue)"; type = "image/jpeg"
        case .video:
            guard let sid = meta.serverID else { return }
            file = dir.appendingPathComponent(ShotVideoPrep.fileName)
            // 動画が 置かれて いない(6MB こえ ・ 書き出せなかった)= ポスターの 写真 だけで 終える
            guard FileManager.default.fileExists(atPath: file.path) else { skipVideo(meta, why: "動画がない"); return }
            method = "PUT"; path = "/v1/shots/\(sid)/video"; type = "video/mp4"
        }
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let req: URLRequest
        do { req = try await LattagAPI.request(method, path, contentType: type, timeout: step == .video ? 120 : 60) }
        catch { LattagShotSync.log("裏に わたせない(\(error))次に 前に 出た 時に 送る \(meta.clientID)"); return }
        let task = session.uploadTask(with: req, fromFile: file)
        task.taskDescription = Self.describe(meta.clientID, step)
        if delay > 0 { task.earliestBeginDate = Date().addingTimeInterval(delay) }
        task.resume()
        LattagShotSync.log("裏に わたした \(meta.clientID) \(step.rawValue)\(delay > 0 ? "(\(Int(delay))秒 あと)" : "")")
    }

    // MARK: 終わった 知らせ

    private func completed(taskID: Int, description: String?, status: Int?, failed: Bool, cancelled: Bool) async {
        let body = bodies.removeValue(forKey: taskID) ?? Data()
        guard let parsed = Self.parse(description) else { return }
        let clientID = parsed.clientID, step = parsed.step
        if step == .create { try? FileManager.default.removeItem(at: LattagShotSync.dir(for: clientID).appendingPathComponent("create.json")) }
        if cancelled { return }                                                   // 前に もどって 取り消した(前の 送り方が 続ける)
        guard var meta = LattagShotSync.readMeta(clientID) else { return }        // もう 列に ない(送り終えた)
        guard !failed, let status else { await retry(step, meta: meta); return }  // 電波など(裏の セッションは ふつう 電波を 待つ ので まれ)
        if (200..<300).contains(status) {
            switch step {
            case .create:
                guard let r = try? JSONDecoder().decode(ShotCreateReplyDTO.self, from: body) else { await retry(step, meta: meta); return }
                meta.serverID = r.shot_id
                NotificationCenter.default.post(name: .lattagShotOnServer, object: nil)     // サーバーの 今日の 枚数に 数えられた
            case .full: meta.fullDone = true
            case .blur: meta.blurDone = true
            case .video: meta.videoDone = true
            }
            meta.attempts = 0
            LattagShotSync.writeMeta(meta)
            guard let next = ShotUploadRules.nextStep(meta) else { LattagShotSync.finish(meta); return }
            if UIApplication.shared.applicationState == .background { await schedule(next, meta: meta, after: 0) }
            else { LattagShotSync.kick("裏の 続き") }
            return
        }
        struct E: Decodable { let error: String? }
        let f = LattagAPI.Failure.http(status, (try? JSONDecoder().decode(E.self, from: body))?.error ?? "")
        switch ShotUploadRules.outcome(for: f) {
        case .retryLater: await retry(step, meta: meta)
        case .drop(let r):
            // 段階41:動画だけ 送れない(古い サーバー ・ 大きすぎ など)→ 1枚は ポスターの 写真 として 送れて いる ので 終える
            if step == .video { skipVideo(meta, why: "\(status) \(f.code)"); return }
            LattagShotSync.drop(clientID, ShotUploadRules.reason(r, stale: QueuedShot.isStale(captureMs: meta.captureMs, now: LattagAPI.now)))
        }
    }

    /// 動画 だけ あきらめて 1枚を 終える(full ・ blur は 送れて いる)
    private func skipVideo(_ meta: QueuedShot, why: String) {
        var meta = meta
        meta.videoDone = true
        LattagShotSync.writeMeta(meta)
        LattagShotSync.log("動画は送らない(\(why))ポスターだけ \(meta.clientID)")
        LattagShotSync.finish(meta)
    }

    /// 間を あけて もう一度(回数に 上限。こえたら 列に のこして、次に 前に 出た 時に 送る)。前に いる 時は 前の 送り方に まかせる
    private func retry(_ step: ShotUploadRules.Step, meta: QueuedShot) async {
        var meta = meta
        meta.attempts += 1
        LattagShotSync.writeMeta(meta)
        guard UIApplication.shared.applicationState == .background else { LattagShotSync.kick("裏の 失敗の あと"); return }
        guard meta.attempts < ShotUploadRules.maxBackgroundAttempts else { LattagShotSync.log("裏では ここまで。次に 前に 出た 時に 送る \(meta.clientID)"); return }
        await schedule(step, meta: meta, after: ShotUploadRules.backgroundRetryDelay(attempt: meta.attempts))
    }

    private func returnToSystemIfDone() {
        guard eventsFinished, working == 0, let done = systemCompletion else { return }
        systemCompletion = nil
        eventsFinished = false
        done()
    }

    // MARK: URLSessionDataDelegate(delegateQueue は main)

    nonisolated func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let id = dataTask.taskIdentifier
        MainActor.assumeIsolated { bodies[id, default: Data()].append(data) }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let id = task.taskIdentifier
        let description = task.taskDescription
        let status = (task.response as? HTTPURLResponse)?.statusCode
        let ns = error as NSError?
        let cancelled = ns?.domain == NSURLErrorDomain && ns?.code == NSURLErrorCancelled
        let failed = error != nil
        MainActor.assumeIsolated {
            working += 1
            Task {
                await completed(taskID: id, description: description, status: status, failed: failed, cancelled: cancelled)
                working -= 1
                returnToSystemIfDone()
            }
        }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            eventsFinished = true
            returnToSystemIfDone()
        }
    }
}
