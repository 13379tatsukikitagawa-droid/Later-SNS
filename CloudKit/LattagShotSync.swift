import UIKit
import ImageIO
import UniformTypeIdentifiers
import Network

// 撮った 1枚を lattag-server に 送る(Friend に 見せる ための 土台。写真は 撮った 本人にも ひらくまで 見せない)。
// ・**DEBUG の API モードだけ**(`SocialBackend.isAPI`)。Release は 何も しない
// ・DailyExposureStore.save の 保存が 終わった 直後に `enqueue`。写真は 端末の 保存(SwiftData)が 先で、送るのは 追加
// ・電波が ない / サーバーに 届かない 時は「アップロード待ちの 列」(Application Support・NSFileProtectionComplete・画面には 出さない)に 置く
//   → アプリが 前に 出た 時・電波が もどった 時に 送りなおす。送れたら 列の ファイルだけ 消す(端末の 写真は 消さない)
// ・送る 画像は メタデータ(Exif・GPS)なしの JPEG(長い辺 2048px 以下・品質 0.82)と 24×32 の ぼかし JPEG。サーバーも Exif つきは 断る

nonisolated enum ShotImagePrep {
    static let maxLongEdge = 2048
    static let fullQuality = 0.82
    static let blurSize = (w: 24, h: 32)

    /// 向きを 直して、長い辺を 2048px 以下に して、メタデータなしで JPEG に 書く。作れなければ nil
    static func fullJPEG(from data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,           // 向きを ピクセルに 反映(あとで 向きの タグは 書かない)
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(maxLongEdge, max(w, h)),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return jpeg(cg, quality: fullQuality)
    }

    /// 24×32 の ぼかし(3:4 を いっぱいに)。Friend の「まだ」表示で さらに ぼかす ので、小さくて よい
    static func blurJPEG(from data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 96]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let (bw, bh) = blurSize
        guard let ctx = CGContext(data: nil, width: bw, height: bh, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        // 3:4 に 中央で 切って いっぱいに 描く
        let sw = CGFloat(cg.width), sh = CGFloat(cg.height)
        let scale = max(CGFloat(bw) / sw, CGFloat(bh) / sh)
        let dw = sw * scale, dh = sh * scale
        ctx.draw(cg, in: CGRect(x: (CGFloat(bw) - dw) / 2, y: (CGFloat(bh) - dh) / 2, width: dw, height: dh))
        guard let small = ctx.makeImage() else { return nil }
        return jpeg(small, quality: 0.5)
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)   // properties を 渡さない = Exif・GPS なし
        guard CGImageDestinationFinalize(dest) else { return nil }
        return stripMetadata(out as Data)         // ImageIO は properties を 渡さなくても 小さな Exif(寸法など)を 足す ことが ある → 取りのぞく
    }

    /// JPEG の APP1(Exif・XMP)と APP13(IPTC)を 取りのぞく。画像の 中身(DQT・SOF・SOS …)・JFIF・ICC プロファイルは そのまま
    static func stripMetadata(_ jpeg: Data) -> Data {
        let a = [UInt8](jpeg)
        guard a.count > 4, a[0] == 0xff, a[1] == 0xd8 else { return jpeg }
        var out = [UInt8](a[0..<2])
        var i = 2
        while i + 4 <= a.count {
            guard a[i] == 0xff else { break }
            let m = a[i + 1]
            if m == 0xff { i += 1; continue }
            if m == 0xda || m == 0xd9 { break }                    // SOS から あとは 画像データ
            let len = Int(a[i + 2]) << 8 | Int(a[i + 3])
            guard len >= 2, i + 2 + len <= a.count else { return jpeg }
            if m != 0xe1 && m != 0xed { out.append(contentsOf: a[i..<(i + 2 + len)]) }
            i += 2 + len
        }
        out.append(contentsOf: a[i...])
        return Data(out)
    }

    /// JPEG の 中の Exif(APP1 "Exif")の 有無。サーバーの `hasExif` と 同じ 見方(テスト用)
    static func hasExif(_ b: Data) -> Bool {
        let a = [UInt8](b)
        var i = 2
        while i + 4 < a.count {
            if a[i] != 0xff { return false }
            let m = a[i + 1]
            if m == 0xda || m == 0xd9 { return false }
            if m == 0xff { i += 1; continue }
            let len = Int(a[i + 2]) << 8 | Int(a[i + 3])
            if m == 0xe1, a[i + 4] == 0x45, a[i + 5] == 0x78, a[i + 6] == 0x69, a[i + 7] == 0x66 { return true }
            i += 2 + len
        }
        return false
    }
}

/// 列の 1件(サーバーに 作った 撮影の ID と、どこまで 送ったか)
nonisolated struct QueuedShot: Codable, Sendable {
    var clientID: String
    var captureMs: Double
    var tags: [String]
    var place: String?
    var song: Song?
    var serverID: String?
    var fullDone = false
    var blurDone = false
    var attempts = 0
    struct Song: Codable, Sendable { var id: String; var title: String; var artist: String }

    /// POST /v1/shots の 本文(タグは 3つまで・10文字まで、場所は 20文字まで)
    var createBody: [String: Any] {
        var b: [String: Any] = ["client_shot_id": clientID, "tags": Array(tags.map { String($0.prefix(10)) }.filter { !$0.isEmpty }.prefix(3))]
        if let p = place?.trimmingCharacters(in: .whitespaces), !p.isEmpty { b["place_label"] = String(p.prefix(20)) }
        if let s = song { b["song"] = ["id": String(s.id.prefix(64)), "title": String(s.title.prefix(100)), "artist": String(s.artist.prefix(100))] }
        return b
    }

    static func clientID(for captureDate: Date) -> String { "ls-\(Int(captureDate.timeIntervalSince1970 * 1000))" }

    /// 撮った 日(日本時間)と 今の 日が ちがう 写真は 送らない(サーバーの 時計で 別の 日に なって しまう ため)
    static func isStale(captureMs: Double, now: Date) -> Bool {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return !cal.isDate(Date(timeIntervalSince1970: captureMs / 1000), inSameDayAs: now)
    }
}

/// 送れた 写真の ID の 対応(あとで「ひらく」「のせる」で 使う)。端末の 写真 ←→ サーバーの shot
nonisolated enum LattagShotMap {
    private static let key = "lattagShotMap.v1"
    static func serverID(forClient id: String) -> String? { (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?[id] }
    static func clientID(forServer id: String) -> String? { (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?.first { $0.value == id }?.key }
    static func record(client: String, server: String) {
        var d = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
        d[client] = server
        if d.count > 200 { for k in d.keys.sorted().prefix(d.count - 200) { d.removeValue(forKey: k) } }     // clientID は 時刻順 なので 古い方から 消す
        UserDefaults.standard.set(d, forKey: key)
    }
}

@MainActor
enum LattagShotSync {
    /// いちばん 新しく 列に 入れた 撮影の ID(撮った 直後に サーバーを 待つ 時に 使う)
    private(set) static var latestClientID: String?
    /// サーバーに 撮影が 作られた(= サーバーの「今日 撮った 枚数」に 数えられた)か
    static func isOnServer(_ clientID: String) -> Bool {
        if LattagShotMap.serverID(forClient: clientID) != nil { return true }
        guard let raw = try? Data(contentsOf: queueDir.appendingPathComponent(clientID).appendingPathComponent("meta.json")),
              let m = try? JSONDecoder().decode(QueuedShot.self, from: raw) else { return false }
        return m.serverID != nil
    }

    private static var running = false
    private static var started = false
    private static let monitor = NWPathMonitor()
    private static var wasOnline = true

    static func log(_ s: String) { print("[LattagSync] \(s)") }

    private static var queueDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LattagUploadQueue", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    /// 列に 残って いる 件数(DEBUG 画面用)
    static var pendingCount: Int { (try? FileManager.default.contentsOfDirectory(atPath: queueDir.path))?.filter { !$0.hasPrefix(".") }.count ?? 0 }

    /// この 撮影が まだ 列に 残って いるか(のせる などの 操作を 待たせる か 判定する)
    static func isQueued(_ clientID: String) -> Bool { FileManager.default.fileExists(atPath: queueDir.appendingPathComponent(clientID).path) }

    /// アプリの 起動時に 1回。前に 出た 時・電波が もどった 時に 列を 送りなおす
    static func start() {
        guard SocialBackend.isAPI, !started else { return }
        started = true
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in Task { @MainActor in kick("前に 出た") } }
        monitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            Task { @MainActor in
                if online, !wasOnline { kick("電波が もどった") }
                wasOnline = online
            }
        }
        monitor.start(queue: DispatchQueue(label: "lattag.shotsync.path"))
        kick("起動")
    }

    /// 撮った 直後に 呼ぶ。写真の 本体は ここで 小さく して 列に 置く(重い 処理は メインの 外)
    static func enqueue(imageData: Data, captureDate: Date, tags: [String], place: String?, music: MusicPick?) {
        guard SocialBackend.isAPI else { return }
        let id = QueuedShot.clientID(for: captureDate)
        latestClientID = id
        let song = music.map { QueuedShot.Song(id: $0.songID ?? $0.link ?? $0.title, title: $0.title, artist: $0.artist) }
        let item = QueuedShot(clientID: id, captureMs: captureDate.timeIntervalSince1970 * 1000, tags: tags, place: place, song: song)
        let dir = queueDir.appendingPathComponent(id, isDirectory: true)
        Task.detached(priority: .utility) {
            guard let full = ShotImagePrep.fullJPEG(from: imageData), let blur = ShotImagePrep.blurJPEG(from: imageData) else {
                await MainActor.run { log("画像を 送る 形に できなかった \(id)") }; return
            }
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let opt: Data.WritingOptions = [.atomic, .completeFileProtection]
                try full.write(to: dir.appendingPathComponent("full.jpg"), options: opt)
                try blur.write(to: dir.appendingPathComponent("blur.jpg"), options: opt)
                try JSONEncoder().encode(item).write(to: dir.appendingPathComponent("meta.json"), options: opt)
            } catch {
                await MainActor.run { log("列に 書けなかった \(id): \(error.localizedDescription)") }; return
            }
            await MainActor.run { log("列に 入れた \(id) full=\(full.count)B blur=\(blur.count)B"); kick("撮った 直後") }
        }
    }

    /// 列を 先頭から 送る。電波の 問題で 止まったら そこで やめて、あとで もう一度
    static func kick(_ why: String) {
        guard SocialBackend.isAPI, !running else { return }
        running = true
        Task {
            defer { running = false }
            await drain(why)
        }
    }

    private static func drain(_ why: String) async {
        let fm = FileManager.default
        let dirs = ((try? fm.contentsOfDirectory(at: queueDir, includingPropertiesForKeys: nil)) ?? []).filter { $0.hasDirectoryPath }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        defer { LattagReveal.drain() }            // 送れた 写真に ついての「のせる」などを 続けて 送る
        guard !dirs.isEmpty else { return }
        log("列を 送る(\(why))\(dirs.count)件")
        await LattagAPI.ensureMe()
        for dir in dirs {
            let metaURL = dir.appendingPathComponent("meta.json")
            guard let raw = try? Data(contentsOf: metaURL), var meta = try? JSONDecoder().decode(QueuedShot.self, from: raw) else {
                // 読めない(ロック中で ファイルが 開けない 時も ここ)→ 壊れた とは 決めつけず、ファイルが あるのに 読めない 時は あとで
                if !fm.fileExists(atPath: metaURL.path) { try? fm.removeItem(at: dir) }
                continue
            }
            if QueuedShot.isStale(captureMs: meta.captureMs, now: LattagAPI.now) {
                log("日を またいだ ので 送らない \(meta.clientID)"); try? fm.removeItem(at: dir); continue
            }
            do {
                if meta.serverID == nil {
                    struct R: Decodable { let shot_id: String }
                    let r: R = try await LattagAPI.send("POST", "/v1/shots", json: meta.createBody)
                    meta.serverID = r.shot_id
                    try? JSONEncoder().encode(meta).write(to: metaURL, options: [.atomic, .completeFileProtection])
                    NotificationCenter.default.post(name: .lattagShotOnServer, object: nil)     // サーバーの 今日の 枚数に 数えられた → ひらけるように なったかも
                }
                guard let sid = meta.serverID else { continue }
                if !meta.fullDone, let d = try? Data(contentsOf: dir.appendingPathComponent("full.jpg")) {
                    try await LattagAPI.call("PUT", "/v1/shots/\(sid)/full", raw: d, contentType: "image/jpeg"); meta.fullDone = true
                    try? JSONEncoder().encode(meta).write(to: metaURL, options: [.atomic, .completeFileProtection])
                }
                if !meta.blurDone, let d = try? Data(contentsOf: dir.appendingPathComponent("blur.jpg")) {
                    try await LattagAPI.call("PUT", "/v1/shots/\(sid)/blur", raw: d, contentType: "image/jpeg"); meta.blurDone = true
                }
                guard meta.fullDone, meta.blurDone else { log("画像が まだ 読めない(ロック中?)\(meta.clientID)"); continue }
                LattagShotMap.record(client: meta.clientID, server: sid)
                try? fm.removeItem(at: dir)                                    // 消すのは 列の ファイルだけ
                log("送れた \(meta.clientID) → \(sid.prefix(8))")
            } catch let f as LattagAPI.Failure {
                if f.isTransient { log("つながらない(\(f.status) \(f.code))あとで もう一度 \(meta.clientID)"); return }
                log("送れない(\(f.status) \(f.code))この 1枚は あきらめる \(meta.clientID)"); try? fm.removeItem(at: dir)
            } catch { log("予期しない 失敗 \(error.localizedDescription)"); return }
        }
    }
}

extension Notification.Name {
    /// 撮った 写真が サーバーに 作られた(あとから ひらく 判定の きっかけ)
    static let lattagShotOnServer = Notification.Name("lattagShotOnServer")
    /// DEBUG:サーバーが 選んだ 1枚の ひらく 画面を すぐ 出す(userInfo["force"] = true で 端末の 枚数の めやすを 無視)
    static let lattagRevealCheck = Notification.Name("lattagRevealCheck")
}
