import UIKit
import ImageIO
import UniformTypeIdentifiers
import Network
import Observation

// 撮った 1枚を lattag-server に 送る(Friend に 見せる ための 土台。写真は 撮った 本人にも ひらくまで 見せない)。
// ・**DEBUG の API モードだけ**(`SocialBackend.isAPI`)。Release は 何も しない
// ・DailyExposureStore.save の 保存が 終わった 直後に `enqueue`。写真は 端末の 保存(SwiftData)が 先で、送るのは 追加
// ・電波が ない / サーバーに 届かない 時は「アップロード待ちの 列」(Application Support)に 置く
//   → アプリが 前に 出た 時・電波が もどった 時に 送りなおす。送れたら 列の ファイルだけ 消す(端末の 写真は 消さない)
// ・F-G-01:列に のこって いる 間は 今日の フィルムの バーに「N枚、送る準備中」と いつ 送るか(電波が ない 時だけ「電波がもどったら送ります」)。
//   送れない(日を またいだ ・ 撮れる 時間の 外 など)時は、理由の 1行を 今日の フィルムの バーと シートに 見るまで のこす
//   (トーストに しない ・ 黙って 捨てない)。429 ・ 401 は あとで もう一度。
//   アプリが 裏に 行ったら `LattagBackgroundUpload`(バックグラウンドの URLSession)が 続きを 送る。
//   その ため 列の ファイルは「はじめての ロック解除の あと」まで 読める 守り(NSFileProtectionCompleteUntilFirstUserAuthentication)
// ・送る 画像は メタデータ(Exif・GPS)なしの JPEG(長い辺 2048px 以下・品質 0.82)と 24×32 の ぼかし JPEG。サーバーも Exif つきは 断る
// ・段階41:動画は 焼いた RETRO-8 の mp4(720×960 ・ 約3.5Mbps ・ 6MB まで ・ 位置の メタデータ なし)も 送る(作る → full → blur → video)。
//   元の 映像(raw-)は 送らない。サーバーが 古くて 動画を 受けとれない(404)時は 動画だけ あきらめ、ポスターの 写真 として 動く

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

    /// 段階37:列の 1件に 送る 画像(full ・ blur)を 置く。ぼかしを 先に、本体を 後に(本体が ある = 画像が そろった)。
    /// 動画の ポスター(焼いた 1コマ目)を あとから 置く 時に 使う。作れなければ false
    static func writeImages(from data: Data, to dir: URL, options: Data.WritingOptions) -> Bool {
        guard let full = fullJPEG(from: data), let blur = blurJPEG(from: data) else { return false }
        do {
            try blur.write(to: dir.appendingPathComponent("blur.jpg"), options: options)
            try full.write(to: dir.appendingPathComponent("full.jpg"), options: options)
            return true
        } catch { return false }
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

/// 段階41:動画(焼いた RETRO-8 の mp4)を 送る 前に 見る。サーバーの `mp4.ts`(isMp4 ・ hasMp4Location)と 同じ 見方
nonisolated enum ShotVideoPrep {
    /// サーバーの 上限(`VIDEO_MAX_BYTES`)。720×960 ・ 約3.5Mbps ・ 10秒 で 約4.5MB
    static let maxBytes = 6_000_000
    static let fileName = "video.mp4"

    /// さいしょの 箱が ftyp
    static func isMp4(_ d: Data) -> Bool {
        guard d.count >= 12 else { return false }
        let s = d.startIndex
        return d[s + 4] == 0x66 && d[s + 5] == 0x74 && d[s + 6] == 0x79 && d[s + 7] == 0x70     // "ftyp"
    }

    private static let needles: [[UInt8]] = [[0xa9, 0x78, 0x79, 0x7a], Array("loci".utf8), Array("location.ISO6709".utf8), Array("exif:GPS".utf8)]

    /// 位置の メタデータ(©xyz ・ loci ・ ISO6709 ・ XMP の GPS)が ある か、箱の 並びが こわれて いて 見きれない なら true。mdat の 中は 見ない
    static func hasLocation(_ d: Data) -> Bool {
        d.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Bool in
            let b = raw.bindMemory(to: UInt8.self)
            let n = b.count
            func u32(_ i: Int) -> UInt64 { UInt64(b[i]) << 24 | UInt64(b[i + 1]) << 16 | UInt64(b[i + 2]) << 8 | UInt64(b[i + 3]) }
            func contains(_ from: Int, _ to: Int, _ needle: [UInt8]) -> Bool {
                guard to - from >= needle.count else { return false }
                var i = from
                while i + needle.count <= to {
                    var k = 0
                    while k < needle.count, b[i + k] == needle[k] { k += 1 }
                    if k == needle.count { return true }
                    i += 1
                }
                return false
            }
            var i = 0
            while i + 8 <= n {
                var size = u32(i)
                var header = 8
                if size == 1 {
                    guard i + 16 <= n else { return true }
                    size = u32(i + 8) << 32 | u32(i + 12); header = 16
                } else if size == 0 { size = UInt64(n - i) }
                guard size >= UInt64(header), UInt64(i) + size <= UInt64(n) else { return true }
                let end = i + Int(size)
                let type = String(bytes: [b[i + 4], b[i + 5], b[i + 6], b[i + 7]], encoding: .isoLatin1) ?? ""
                if type != "mdat", type != "free", type != "skip", needles.contains(where: { contains(i + header, end, $0) }) { return true }
                i = end
            }
            return i != n
        }
    }

    /// 送って よい mp4 か(大きさ ・ 形 ・ 位置なし)
    static func canSend(_ d: Data) -> Bool { d.count <= maxBytes && isMp4(d) && !hasLocation(d) }

    /// 列の 1件に 動画を 置く(送れる 物 だけ)。ポスター(full.jpg)より 先に 置く(full が ある = 動画も そろった)。
    /// 書きかけを 見せない ため 別名で 書いて から 名前を かえる。置けなければ false(その 1件は ポスターの 写真 として 送る)
    static func stage(video: URL, to dir: URL, options: Data.WritingOptions) -> Bool {
        guard let d = try? Data(contentsOf: video, options: .alwaysMapped), canSend(d) else { return false }
        let part = dir.appendingPathComponent(fileName + ".part"), dest = dir.appendingPathComponent(fileName)
        do {
            try d.write(to: part, options: options)
            if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
            try FileManager.default.moveItem(at: part, to: dest)
            return true
        } catch { try? FileManager.default.removeItem(at: part); return false }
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
    /// 段階41:"video" なら 動画(ない = 写真 ・ 前の 版の 列も 写真 として 読める)
    var kind: String? = nil
    var durationMs: Int? = nil
    /// 動画を 送り終えた(または 送らないと 決めた:古い サーバー ・ 6MB こえ ・ 書き出せなかった)
    var videoDone: Bool? = nil
    /// 段階47:撮った 時の 公開範囲("friends" | "public")。前の 版の 列(nil)は 送らない(サーバーが 持ち主の 公開範囲から 決める)
    var audience: String? = nil
    /// 段階98:ひとこと(1行 ・ 140字。前の 版の 列は nil = 送らない)
    var caption: String? = nil
    /// S118L:「お題で撮る」の お題の 日(YYYY-MM-DD ・ 前の 版の 列は nil = 送らない)
    var promptKey: String? = nil
    struct Song: Codable, Sendable { var id: String; var title: String; var artist: String }

    var isVideo: Bool { kind == "video" }
    /// まだ 動画の 歩みが のこって いる
    var videoPending: Bool { isVideo && videoDone != true }

    /// POST /v1/shots の 本文(タグは 3つまで・10文字まで、場所は 20文字まで)
    var createBody: [String: Any] {
        var b: [String: Any] = ["client_shot_id": clientID, "tags": Array(tags.map { String($0.prefix(10)) }.filter { !$0.isEmpty }.prefix(3))]
        if let p = place?.trimmingCharacters(in: .whitespaces), !p.isEmpty { b["place_label"] = String(p.prefix(20)) }
        if let s = song { b["song"] = ["id": String(s.id.prefix(64)), "title": String(s.title.prefix(100)), "artist": String(s.artist.prefix(100))] }
        if isVideo {                                                     // 古い サーバーは 知らない 項目を 無視(写真の まま)
            b["kind"] = "video"
            if let d = durationMs { b["durationMs"] = max(0, min(d, 120_000)) }
        }
        if let a = audience, ShotAudienceS47(rawValue: a) != nil { b["audience"] = a }     // 段階47(古い サーバーは 無視 ・ 友だちだけの まま)
        if let c = CaptionRulesS98.clean(caption) { b["caption"] = c }                        // 段階98(古い サーバーは 無視)
        if let k = promptKey, k.count == 10 { b["promptKey"] = k }                             // S118L(古い サーバーは 無視 ・ 撮った 日と ちがえば サーバーが すてる)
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

/// 段階34:POST /v1/shots の 返事(前の 送り方 ・ 裏の 送り方で 同じ 型。StageE2EFeedContractTests が サーバーの 本物の 返事で 読む)
nonisolated struct ShotCreateReplyDTO: Decodable, Sendable { let shot_id: String }

/// F-G-01:列の 1枚を 送る 時の きまり(テストできる 部分)
enum ShotUploadRules {
    /// 1枚を 送る 歩み(作る → 本体 → ぼかし → 動画。動画は 段階41 ・ 動画の 1件 だけ)
    enum Step: String, Equatable { case create, full, blur, video }
    /// 送れなかった 理由(知らせる 1行)
    enum DropReason: String, Codable, Equatable { case stale, lightsOff, dailyLimit, rejected }
    enum Outcome: Equatable { case retryLater, drop(DropReason) }

    /// 次に 送る 歩み(ぜんぶ 送れて いれば nil)
    static func nextStep(serverID: String?, fullDone: Bool, blurDone: Bool, videoPending: Bool = false) -> Step? {
        if serverID == nil { return .create }
        if !fullDone { return .full }
        if !blurDone { return .blur }
        if videoPending { return .video }
        return nil
    }
    static func nextStep(_ m: QueuedShot) -> Step? { nextStep(serverID: m.serverID, fullDone: m.fullDone, blurDone: m.blurDone, videoPending: m.videoPending) }

    /// 段階41:動画の 歩みが 失敗した 時。あとで もう一度(電波 ・ 429 ・ 401 ・ 5xx)か、動画 だけ あきらめる
    /// (古い サーバーの 404 ・ 大きすぎ ・ 位置 など。1枚は ポスターの 写真 として のこる ・「送れませんでした」に しない)
    enum VideoOutcome: Equatable { case retryLater, skipVideo }
    static func videoOutcome(for f: LattagAPI.Failure) -> VideoOutcome { outcome(for: f) == .retryLater ? .retryLater : .skipVideo }

    /// 失敗した 時:電波 ・ サーバーの 一時的な 失敗 ・ 429(回数の 上限)・ 401(トークンの 期限)・ 返事が 読めない は あとで もう一度。
    /// ほかは 理由つきで あきらめる
    static func outcome(for f: LattagAPI.Failure) -> Outcome {
        if f.isTransient || f.status == 429 || f.status == 401 || f == .decode { return .retryLater }
        switch f.code {
        case "lights_off": return .drop(.lightsOff)
        case "daily_limit": return .drop(.dailyLimit)
        default: return .drop(.rejected)
        }
    }

    /// サーバーの lights_off でも、撮った 日(日本時間)が もう 前の 日なら「日を またいだ」と 言う
    static func reason(_ r: DropReason, stale: Bool) -> DropReason { r == .lightsOff && stale ? .stale : r }

    /// 作る(POST /v1/shots)を 送る 直前に 見る:撮った 日(日本時間)を すぎた 1枚は 作らない
    /// (作ると 次の 日の 1枚に なり、次の 日の 3枚を 1つ 使って しまう)。裏での もう一度(401 ・ 429 の あと)も ここを 通る。
    /// もう サーバーに ある 1枚の 画像(full ・ blur)は 日を 見ない
    static func tooLateToCreate(_ step: Step, captureMs: Double, now: Date) -> Bool {
        step == .create && QueuedShot.isStale(captureMs: captureMs, now: now)
    }

    /// 列に のこって いる わけ(バーの 下の 行が かわる)
    enum WaitCause: Equatable { case offline, later }
    /// 止まった 時の わけ:端末に 電波が ない 時だけ offline(429 ・ 5xx ・ 時間切れ ・ サーバーに 届かない は later)
    static func waitCause(online: Bool) -> WaitCause { online ? .later : .offline }

    /// 今日の フィルムの バー:上の 行(何枚)。小さく なった バーは これ だけ
    static func pendingTitle(_ n: Int) -> String? { n > 0 ? String(localized: "\(n)枚、送る準備中") : nil }
    /// 今日の フィルムの バー:下の 行(いつ 送るか)。「電波がもどったら」は 電波が ない 時 だけ(ほかは 本当で ない)
    static func pendingSub(_ cause: WaitCause) -> String { cause == .offline ? String(localized: "電波がもどったら送ります") : String(localized: "少ししたら、もう一度送ります") }
    /// シート ・ VoiceOver は 1行に つなげる
    static func pendingLine(_ n: Int, cause: WaitCause) -> String? { pendingTitle(n).map { String(localized: "\($0)・\(pendingSub(cause))") } }

    /// 送れなかった 時の 短い 形(せまい バー ・ 理由が 入らない 時)
    static func dropTitle(_ reasons: [DropReason]) -> String? { reasons.isEmpty ? nil : String(localized: "\(reasons.count)枚、送れませんでした") }

    /// 送れなかった 時の 1行(何枚 ・ なぜ。理由が ちがう 時は 数だけ)
    static func dropLine(_ reasons: [DropReason]) -> String? {
        guard let first = reasons.first, let title = dropTitle(reasons) else { return nil }
        guard reasons.allSatisfy({ $0 == first }) else { return title }
        switch first {
        case .stale: return String(localized: "\(title)・日をまたいだため")
        case .lightsOff: return String(localized: "\(title)・撮れる時間の外だったため")
        case .dailyLimit: return String(localized: "\(title)・今日の3枚をこえたため")
        case .rejected: return title
        }
    }

    /// 段階37:動画の 1件は、焼いた ポスターが できるまで 画像が ない(作る だけ 先に 送る)。
    /// meta.json は あるのに full.jpg が まだ ない 1件 = ポスター待ち(「送る準備中」に 数えない ・ 送る 失敗でも ない)
    static func awaitingPoster(hasMeta: Bool, hasFull: Bool) -> Bool { hasMeta && !hasFull }
    /// ポスターが 2日 たっても 来ない(書き出しが できなかった)1件は 列から 静かに 外す(もう ひらく 時間を すぎて いる)
    static func posterGaveUp(captureMs: Double, now: Date) -> Bool { now.timeIntervalSince1970 * 1000 - captureMs > 2 * 86_400_000 }

    /// 列の 1件の meta.json の ようす
    enum MetaState: Equatable { case ok, missing, locked, broken }
    /// 列の 1件を どう するか(drain が 送る 前に 見る)
    enum EntryAction: Equatable { case send, skip, cleanUp, drop }
    /// 裏の 送信が 先に 終えて 列から 消した 1件は とばす ・ もう 送れて いる 1件は のこった ファイルを 消す だけ
    /// (送れた 1枚を「送れませんでした」と 言わない ・ 2回 数えない)。ロック中で 読めない だけ なら あとで。
    /// 「送れませんでした」に するのは、列に あるのに meta.json が ない ・ こわれて いる 時 だけ
    static func entryAction(dirExists: Bool, alreadySent: Bool, meta: MetaState) -> EntryAction {
        guard dirExists else { return .skip }
        if alreadySent { return .cleanUp }
        switch meta {
        case .ok: return .send
        case .locked: return .skip
        case .missing, .broken: return .drop
        }
    }

    /// 裏で 送る 時に もう一度 ためす 回数と 間(429 ・ 401 ・ 5xx)
    static let maxBackgroundAttempts = 6
    static func backgroundRetryDelay(attempt: Int) -> TimeInterval { min(3600, 60 * pow(2, Double(max(0, attempt - 1)))) }
    /// 裏の 仕事 1つが 待てる 長さ(作る 仕事が 撮った 日を こえて 何日も 電波を 待たない ように 1時間)
    static let backgroundResourceTimeout: TimeInterval = 3600
}

/// F-G-01:列の 様子(今日の フィルムの バーが 見る)と、送れなかった 1枚の 知らせ
@MainActor @Observable
final class LattagUploadStatus {
    static let shared = LattagUploadStatus()
    /// 送ろうと して 送れず、列に のこって いる 枚数(ふつうに 送って いる 数秒は 0 の まま ・「準備中」を ちらつかせない)
    private(set) var waiting = 0
    /// のこって いる わけ(電波が ない 時 だけ「電波がもどったら送ります」)
    private(set) var cause: ShotUploadRules.WaitCause = .later
    /// 送れなかった 1枚の 理由(まだ 見て いない もの)。今日の フィルムの バーと シートに 1行で 出し、見たら 消す。
    /// トーストに しない(Home の 上の 物に かぶる ・ 見ないうちに 消える)。アプリを 閉じても のこる
    private(set) var unseenDrops: [ShotUploadRules.DropReason] = []
    /// DEBUG の `-debugPendingUploads N` で 決めた 時は 本物の 列で 上書きしない
    @ObservationIgnored private var forced = false
    /// VoiceOver で 読む 分(1回の 送りで 送れなかった 分を まとめて 1回)
    @ObservationIgnored private var announceBatch: [ShotUploadRules.DropReason] = []
    @ObservationIgnored private var holds = 0
    @ObservationIgnored private var announceTask: Task<Void, Never>?
    /// 知らせを のこす 先(テストでは 別の 入れ物)
    private let defaults: UserDefaults

    private static let notesKey = "lattag.upload.dropNotes"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        unseenDrops = (defaults.stringArray(forKey: Self.notesKey) ?? []).map { ShotUploadRules.DropReason(rawValue: $0) ?? .rejected }
        #if DEBUG
        guard defaults === UserDefaults.standard else { return }
        // `-debugPendingUploads 1`(+ `-debugPendingCause later`):バーと シートの「送る準備中」を 見る
        let n = defaults.integer(forKey: "debugPendingUploads")
        if n > 0 { waiting = n; forced = true; cause = defaults.string(forKey: "debugPendingCause") == "later" ? .later : .offline }
        // `-debugUploadDrop stale,stale`(lightsOff ・ dailyLimit ・ rejected):バーと シートの「送れませんでした」を 見る(のこさない)
        let seeded = (defaults.string(forKey: "debugUploadDrop") ?? "").split(separator: ",").compactMap { ShotUploadRules.DropReason(rawValue: String($0)) }
        if !seeded.isEmpty { unseenDrops = seeded }
        #endif
    }

    /// 今日の フィルムの バー ・ シートの 1行(まだ 見て いない 送れなかった 写真。なければ nil)
    var dropLine: String? { ShotUploadRules.dropLine(unseenDrops) }
    /// せまい バーの 短い 形
    var dropTitle: String? { ShotUploadRules.dropTitle(unseenDrops) }

    /// 送り終えた あと(列に のこった 数 = 送れなかった 数 と、その わけ)
    func update(pending: Int, cause: ShotUploadRules.WaitCause = .later) {
        guard !forced else { return }
        if self.cause != cause { self.cause = cause }
        if waiting != pending { waiting = pending }
    }

    /// 1枚 送れた / あきらめた:へらす だけ(のこりを 送って いる 間に「準備中」を 出さない)
    func lower(to pending: Int) {
        guard !forced, pending < waiting else { return }
        waiting = pending
    }

    /// 送れなかった 1枚:理由を 見るまで のこす(バー ・ シート)。VoiceOver は まとめて 1回(送って いる 間は 終わるまで ためる)
    func noteDrop(_ r: ShotUploadRules.DropReason) {
        unseenDrops.append(r)
        defaults.set(unseenDrops.map(\.rawValue), forKey: Self.notesKey)
        announceBatch.append(r)
        if holds == 0 { scheduleAnnouncement() }
    }

    /// 見た(今日の フィルムの シートで 1行を 見せた)。消して、見せた 分を かえす(シートは 閉じるまで それを 出す)
    @discardableResult
    func markDropsSeen() -> [ShotUploadRules.DropReason] {
        let seen = unseenDrops
        guard !seen.isEmpty else { return [] }
        unseenDrops = []
        defaults.removeObject(forKey: Self.notesKey)
        return seen
    }

    /// 1回の 送り(drain)の 間は 読み上げを ためる → 終わったら まとめて 1回
    func holdAnnouncements() {
        holds += 1
        announceTask?.cancel(); announceTask = nil
    }
    func releaseAnnouncements() {
        holds = max(0, holds - 1)
        if holds == 0, !announceBatch.isEmpty { scheduleAnnouncement() }
    }

    /// 読み上げる 1行(ためた 分を まとめて。取り出したら 空)
    func takeAnnouncement() -> String? {
        defer { announceBatch = [] }
        return ShotUploadRules.dropLine(announceBatch)
    }

    private func scheduleAnnouncement() {
        announceTask?.cancel()
        announceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.8))          // つづけて 来た 分も まとめる
            guard !Task.isCancelled, let self, let line = self.takeAnnouncement() else { return }
            guard UIApplication.shared.applicationState == .active else { return }      // 裏では 読まない(バーに のこる)
            UIAccessibility.post(notification: .announcement, argument: line)
        }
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
    private static var rekick = false
    private static var started = false
    /// F-C-04:いま 電波が あるか(まだ 見はじめて いない 時は あると みなす)。見張りは ConnectivityMonitor 1つ(F-G-04)
    static var isOnline: Bool { !started || ConnectivityMonitor.shared.isOnline }
    private static var wasOnline = true

    static func log(_ s: String) { print("[LattagSync] \(s)") }

    /// 列の ファイルの 守り。裏で 送る(ロック中も 読む)ため、はじめての ロック解除の あとまで 読める 形
    static let fileProtection: Data.WritingOptions = .completeFileProtectionUntilFirstUserAuthentication

    private static var queueDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LattagUploadQueue", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    /// 列に 残って いる 件数(DEBUG 画面用 ・ 今日の フィルムの バー)
    /// 段階37:動画の ポスター待ち(数秒の 書き出し)は 数えない(「準備中」を ちらつかせない)
    static var pendingCount: Int {
        let fm = FileManager.default
        return ((try? fm.contentsOfDirectory(atPath: queueDir.path)) ?? []).filter { name in
            guard !name.hasPrefix(".") else { return false }
            let d = queueDir.appendingPathComponent(name)
            return !ShotUploadRules.awaitingPoster(hasMeta: fm.fileExists(atPath: d.appendingPathComponent("meta.json").path),
                                                   hasFull: fm.fileExists(atPath: d.appendingPathComponent("full.jpg").path))
        }.count
    }

    /// この 撮影が まだ 列に 残って いるか(のせる などの 操作を 待たせる か 判定する)
    static func isQueued(_ clientID: String) -> Bool { FileManager.default.fileExists(atPath: queueDir.appendingPathComponent(clientID).path) }

    // MARK: 列の 1枚(裏で 送る `LattagBackgroundUpload` も 使う)

    static func dir(for clientID: String) -> URL { queueDir.appendingPathComponent(clientID, isDirectory: true) }

    /// 列の 撮影 ID(古い 順)
    static func queuedClientIDs() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(at: queueDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.hasDirectoryPath }.map(\.lastPathComponent).sorted()
    }

    static func readMeta(_ clientID: String) -> QueuedShot? {
        guard let raw = try? Data(contentsOf: dir(for: clientID).appendingPathComponent("meta.json")) else { return nil }
        return try? JSONDecoder().decode(QueuedShot.self, from: raw)
    }

    static func writeMeta(_ meta: QueuedShot) {
        try? JSONEncoder().encode(meta).write(to: dir(for: meta.clientID).appendingPathComponent("meta.json"), options: [.atomic, fileProtection])
    }

    /// ぜんぶ 送れた:ID の 対応を のこして 列の ファイルだけ 消す
    static func finish(_ meta: QueuedShot) {
        guard let sid = meta.serverID else { return }
        LattagShotMap.record(client: meta.clientID, server: sid)
        try? FileManager.default.removeItem(at: dir(for: meta.clientID))
        log("送れた\(meta.clientID) → \(sid.prefix(8))")
        LattagUploadStatus.shared.lower(to: pendingCount)
    }

    /// F-G-01:送れない 1枚。列から 消して、理由を 1行で 知らせる(端末の 写真は 消さない)。
    /// 裏の 送信が 先に 終えて いた(列に ない ・ もう 送れて いる)時は 知らせない(送れた 1枚を「送れませんでした」と 言わない ・ 2回 数えない)
    static func drop(_ clientID: String, _ reason: ShotUploadRules.DropReason) {
        let d = dir(for: clientID)
        guard FileManager.default.fileExists(atPath: d.path), LattagShotMap.serverID(forClient: clientID) == nil else {
            log("もう列にないので知らせない(\(reason.rawValue))\(clientID)")
            return
        }
        try? FileManager.default.removeItem(at: d)
        log("送れない(\(reason.rawValue))\(clientID)")
        LattagUploadStatus.shared.noteDrop(reason)
        LattagUploadStatus.shared.lower(to: pendingCount)
    }

    /// 前の 版で 書いた 列の ファイル(ロック中は 読めない 守り)を、裏で 送れる 守りに そろえる(ロック解除中に 呼ぶ)
    static func relaxProtection(_ clientID: String) {
        let d = dir(for: clientID)
        for name in ["meta.json", "full.jpg", "blur.jpg", ShotVideoPrep.fileName] {
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: d.appendingPathComponent(name).path)
        }
    }

    /// アプリの 起動時に 1回。前に 出た 時・電波が もどった 時に 列を 送りなおす。裏に 行く 時は のこりを 裏の セッションに わたす
    static func start() {
        guard SocialBackend.isAPI, !started else { return }
        started = true
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in kick("前に出た") }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in await LattagBackgroundUpload.shared.handOffInBackground() }
        }
        wasOnline = ConnectivityMonitor.shared.isOnline
        NotificationCenter.default.addObserver(forName: ConnectivityMonitor.changed, object: nil, queue: .main) { n in
            let online = n.userInfo?["online"] as? Bool ?? true
            Task { @MainActor in
                if online, !wasOnline { kick("電波がもどった") }
                wasOnline = online
            }
        }
        // 裏で 起こされた 起動(裏の セッションの 知らせ など):同じ 名前の セッションを 作りなおして 知らせを 受けとる だけ
        if UIApplication.shared.applicationState == .background { LattagBackgroundUpload.shared.wake() }
        else { kick("起動") }
    }

    /// 撮った 直後に 呼ぶ。写真の 本体は ここで 小さく して 列に 置く(重い 処理は メインの 外)。
    /// 段階37:動画(`posterLater`)は 画像を 置かずに 作る だけ 先に 送る(サーバーの「今日 撮った 枚数」に すぐ 入る)。
    /// 焼いた ポスター(RETRO-8 の 1コマ目)と mp4 が できたら `attachPoster` で full ・ blur ・ video を 置く(段階41)
    static func enqueue(imageData: Data, captureDate: Date, tags: [String], place: String?, music: MusicPick?, posterLater: Bool = false, videoDurationMs: Int? = nil) {
        guard SocialBackend.isAPI else { return }
        let id = QueuedShot.clientID(for: captureDate)
        latestClientID = id
        let song = music.map { QueuedShot.Song(id: $0.songID ?? $0.link ?? $0.title, title: $0.title, artist: $0.artist) }
        var item = QueuedShot(clientID: id, captureMs: captureDate.timeIntervalSince1970 * 1000, tags: tags, place: place, song: song)
        if posterLater { item.kind = "video"; item.durationMs = videoDurationMs }
        // 段階47:撮った 時の 公開範囲(鍵垢 = friends ・ 公開垢 = チップ「友だちだけ」で 決める)
        item.audience = AudienceDraftS47.audienceForQueue(visibilityRaw: MyVisibilityS47.storedRaw(), friendsOnly: AudienceDraftS47.friendsOnly(clientID: id))
        item.caption = CaptionDraftS98.caption(clientID: id)                // 段階98:撮った 瞬間の ひとこと
        item.promptKey = PromptDraftS118.promptKey(clientID: id)            // S118L:お題で 撮った
        let dir = queueDir.appendingPathComponent(id, isDirectory: true)
        // 別の 場所で 3つ そろえてから 列に 移す(書いて いる 途中の 1枚を「こわれた」と 見て 消さない ため)
        let staging = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LattagUploadStaging", isDirectory: true).appendingPathComponent(id, isDirectory: true)
        if posterLater {
            // meta.json だけ(小さい ので メインで すぐ。ポスターが 先に 来ても 置き場が ある)
            let fm = FileManager.default
            do {
                try? fm.removeItem(at: staging)
                try fm.createDirectory(at: staging, withIntermediateDirectories: true)
                try JSONEncoder().encode(item).write(to: staging.appendingPathComponent("meta.json"), options: [.atomic, fileProtection])
                if fm.fileExists(atPath: dir.path) { try fm.removeItem(at: dir) }
                try fm.moveItem(at: staging, to: dir)
            } catch {
                try? fm.removeItem(at: staging)
                log("列に書けなかった(動画)\(id): \(error.localizedDescription)"); LattagUploadStatus.shared.noteDrop(.rejected); return
            }
            log("列に入れた(動画・ポスター待ち)\(id)")
            kick("撮った直後")
            return
        }
        Task.detached(priority: .utility) {
            // F-G-01:列に 入れられない 時も 黙らない(バーと シートに「送れませんでした」。端末の 写真は のこって いる)
            guard let full = ShotImagePrep.fullJPEG(from: imageData), let blur = ShotImagePrep.blurJPEG(from: imageData) else {
                await MainActor.run { log("画像を送る形にできなかった\(id)"); LattagUploadStatus.shared.noteDrop(.rejected) }; return
            }
            let fm = FileManager.default
            do {
                try? fm.removeItem(at: staging)
                try fm.createDirectory(at: staging, withIntermediateDirectories: true)
                let opt: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]      // 裏で 送る ため(LattagShotSync.fileProtection)
                try full.write(to: staging.appendingPathComponent("full.jpg"), options: opt)
                try blur.write(to: staging.appendingPathComponent("blur.jpg"), options: opt)
                try JSONEncoder().encode(item).write(to: staging.appendingPathComponent("meta.json"), options: opt)
                if fm.fileExists(atPath: dir.path) { try fm.removeItem(at: dir) }
                try fm.moveItem(at: staging, to: dir)
            } catch {
                try? fm.removeItem(at: staging)                   // 書きかけ(写真の データ)を のこさない
                await MainActor.run { log("列に書けなかった\(id): \(error.localizedDescription)"); LattagUploadStatus.shared.noteDrop(.rejected) }; return
            }
            await MainActor.run { log("列に入れた\(id) full=\(full.count)B blur=\(blur.count)B"); kick("撮った直後") }
        }
    }

    /// 段階37:動画の 焼いた ポスター(RETRO-8 の 1コマ目 ・ JPEG)が できた。列で 待って いる 1件に full ・ blur を 置いて 送る。
    /// 段階41:焼いた mp4(`video`)も 置く(ポスターより 先)。送れない mp4(6MB こえ ・ 位置 入り)は 置かない = ポスターの 写真 だけ。
    /// 列に ない(日を またいで 外れた ・ もう 画像が ある)時は 何も しない。EXIF は `ShotImagePrep` が 取る
    static func attachPoster(captureDate: Date, poster: Data, video: URL? = nil) {
        guard SocialBackend.isAPI else { return }
        let id = QueuedShot.clientID(for: captureDate)
        let d = dir(for: id)
        let fm = FileManager.default
        guard fm.fileExists(atPath: d.appendingPathComponent("meta.json").path),
              !fm.fileExists(atPath: d.appendingPathComponent("full.jpg").path) else { return }
        Task.detached(priority: .utility) {
            let opt: Data.WritingOptions = [.completeFileProtectionUntilFirstUserAuthentication]
            let staged = video.map { ShotVideoPrep.stage(video: $0, to: d, options: opt) } ?? false
            let ok = ShotImagePrep.writeImages(from: poster, to: d, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            await MainActor.run {
                if video != nil, !staged { log("動画は送らない(大きさ・形・位置)ポスターだけ\(id)") }
                if ok { log("ポスターを置いた\(id)"); kick("ポスター") } else { log("ポスターを送る形にできなかった\(id)") }
            }
        }
    }

    /// 列を 先頭から 送る。電波の 問題で 止まったら そこで やめて、あとで もう一度
    static func kick(_ why: String) {
        guard SocialBackend.isAPI else { return }
        // 裏に いる 時(撮って すぐ ホームに もどった など)は、裏の セッションに わたす(前の 送り方は 止められて しまう)
        if UIApplication.shared.applicationState == .background { Task { await LattagBackgroundUpload.shared.handOffInBackground() }; return }
        if running { rekick = true; return }                    // 送って いる 間に 撮った 1枚も、終わったら 続けて 送る
        running = true
        Task {
            // 前に いる 時は、裏の セッションに わたして いた 仕事を 取り消して、ここで 続きから 送る(どこまで 送ったかは meta.json)
            if UIApplication.shared.applicationState != .background { await LattagBackgroundUpload.shared.cancelAll() }
            let stoppedBy = await drain(why)
            running = false
            let again = rekick && stoppedBy == nil
            rekick = false
            // 続けて もう1回 送る 時は 数えない(撮った ばかりの 1枚で「送る準備中」を ちらつかせない)
            if again { kick("続き") }
            else { LattagUploadStatus.shared.update(pending: pendingCount, cause: stoppedBy ?? .later) }
        }
    }

    /// 送る。あとで もう一度(電波 ・ 429 ・ 401)で 止まった 時は その わけ(電波が ない 時だけ .offline)・ 最後まで 見たら nil
    @discardableResult
    private static func drain(_ why: String) async -> ShotUploadRules.WaitCause? {
        let fm = FileManager.default
        let dirs = ((try? fm.contentsOfDirectory(at: queueDir, includingPropertiesForKeys: nil)) ?? []).filter { $0.hasDirectoryPath }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        defer { LattagReveal.drain() }            // 送れた 写真に ついての「のせる」などを 続けて 送る
        guard !dirs.isEmpty else { return nil }
        log("列を送る(\(why))\(dirs.count)件")
        LattagUploadStatus.shared.holdAnnouncements()            // 送れなかった 分は 終わってから まとめて 1回 読む
        defer { LattagUploadStatus.shared.releaseAnnouncements() }
        await LattagAPI.ensureMe()
        for dir in dirs {
            // F-G-01:待って いる 間に 裏の 送信が 終えた(列から 消えた ・ もう 送れて いる)1件を「送れませんでした」に しない
            let id = dir.lastPathComponent
            let metaURL = dir.appendingPathComponent("meta.json")
            let raw = try? Data(contentsOf: metaURL)
            let decoded = raw.flatMap { try? JSONDecoder().decode(QueuedShot.self, from: $0) }
            let state: ShotUploadRules.MetaState = decoded != nil ? .ok : (raw != nil ? .broken : (fm.fileExists(atPath: metaURL.path) ? .locked : .missing))
            switch ShotUploadRules.entryAction(dirExists: fm.fileExists(atPath: dir.path), alreadySent: LattagShotMap.serverID(forClient: id) != nil, meta: state) {
            case .skip: continue                                         // 列に ない ・ ロック中で 読めない(あとで)
            case .cleanUp: try? fm.removeItem(at: dir); continue         // 送れた あとの のこり
            case .drop: drop(id, .rejected); continue                    // 列に あるのに 中身が ない ・ こわれた
            case .send: break
            }
            guard var meta = decoded else { continue }
            // F-G-01:サーバーに まだ ない 1枚で、撮った 日(日本時間)を すぎた 時だけ あきらめる(理由を 知らせる)。
            // もう 作れて いる 1枚は 画像の 続きを 送る(画像は 時刻を 見ない)
            if meta.serverID == nil, ShotUploadRules.tooLateToCreate(.create, captureMs: meta.captureMs, now: LattagAPI.now) { drop(meta.clientID, .stale); continue }
            do {
                if meta.serverID == nil {
                    let r: ShotCreateReplyDTO = try await LattagAPI.send("POST", "/v1/shots", json: meta.createBody)
                    meta.serverID = r.shot_id
                    writeMeta(meta)
                    NotificationCenter.default.post(name: .lattagShotOnServer, object: nil)     // サーバーの 今日の 枚数に 数えられた → ひらけるように なったかも
                }
                guard let sid = meta.serverID else { continue }
                // 段階37:動画の ポスター待ち。作る だけで 今日の 枚数には 入った。画像は ポスターが できたら(attachPoster)
                if ShotUploadRules.awaitingPoster(hasMeta: true, hasFull: fm.fileExists(atPath: dir.appendingPathComponent("full.jpg").path)) {
                    if ShotUploadRules.posterGaveUp(captureMs: meta.captureMs, now: LattagAPI.now) {
                        LattagShotMap.record(client: meta.clientID, server: sid)
                        try? fm.removeItem(at: dir); log("ポスターが来ないまま2日すぎたので列から外した\(meta.clientID)")
                    } else { log("ポスター待ち\(meta.clientID)") }
                    continue
                }
                if !meta.fullDone, let d = try? Data(contentsOf: dir.appendingPathComponent("full.jpg")) {
                    try await LattagAPI.call("PUT", "/v1/shots/\(sid)/full", raw: d, contentType: "image/jpeg"); meta.fullDone = true
                    writeMeta(meta)
                }
                if !meta.blurDone, let d = try? Data(contentsOf: dir.appendingPathComponent("blur.jpg")) {
                    try await LattagAPI.call("PUT", "/v1/shots/\(sid)/blur", raw: d, contentType: "image/jpeg"); meta.blurDone = true
                }
                guard meta.fullDone, meta.blurDone else { log("画像がまだ読めない(ロック中?)\(meta.clientID)"); continue }
                // 段階41:動画(焼いた mp4)。無い ・ 送れない 時は 動画 だけ あきらめて ポスターの 写真 として 終える
                if meta.videoPending {
                    let vf = dir.appendingPathComponent(ShotVideoPrep.fileName)
                    if let d = try? Data(contentsOf: vf, options: .alwaysMapped) {
                        do { try await LattagAPI.call("PUT", "/v1/shots/\(sid)/video", raw: d, contentType: "video/mp4") }
                        catch let f as LattagAPI.Failure where ShotUploadRules.videoOutcome(for: f) == .skipVideo {
                            log("動画は送れない(\(f.status) \(f.code))ポスターだけ\(meta.clientID)")
                        }
                    } else if fm.fileExists(atPath: vf.path) { log("動画がまだ読めない(ロック中?)\(meta.clientID)"); continue }
                    else { log("動画がないのでポスターだけ\(meta.clientID)") }
                    meta.videoDone = true
                    writeMeta(meta)
                }
                finish(meta)                                                    // 消すのは 列の ファイルだけ
            } catch let f as LattagAPI.Failure {
                switch ShotUploadRules.outcome(for: f) {
                case .retryLater:
                    log("今は送れない(\(f.status) \(f.code))あとでもう一度\(meta.clientID)")
                    if f.status == 429 { DispatchQueue.main.asyncAfter(deadline: .now() + 60) { kick("429のあと") } }
                    return ShotUploadRules.waitCause(online: ConnectivityMonitor.shared.isOnline)
                case .drop(let r):
                    // 0:00 を またいで 返事が 来た 時も 正しい 理由に(送る 前の 時刻で 決めない)
                    drop(meta.clientID, ShotUploadRules.reason(r, stale: QueuedShot.isStale(captureMs: meta.captureMs, now: LattagAPI.now)))
                }
            } catch { log("予期しない失敗\(error.localizedDescription)"); return .later }
        }
        return nil
    }
}

extension Notification.Name {
    /// 撮った 写真が サーバーに 作られた(あとから ひらく 判定の きっかけ)
    static let lattagShotOnServer = Notification.Name("lattagShotOnServer")
    /// DEBUG:サーバーが 選んだ 1枚の ひらく 画面を すぐ 出す(userInfo["force"] = true で 端末の 枚数の めやすを 無視)
    static let lattagRevealCheck = Notification.Name("lattagRevealCheck")
}
