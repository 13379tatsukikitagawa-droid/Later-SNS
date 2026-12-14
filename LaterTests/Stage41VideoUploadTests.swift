import Foundation
import Testing
@testable import Later_再度

/// 段階41:友だちにも 動画を 動画で 届ける(アップロード)。
/// 列の 順(create → full → blur → video)・ 途中から 再開 ・ 古い サーバー(404)は ポスターだけ ・ 送る mp4 の 見分け ・
/// サーバーの 本物の 返事(`lattag-server/test/e2e-video.test.ts` が 書き出す `e2e_video_*.json`)を アプリの 型で 読む
@MainActor
struct Stage41VideoUploadTests {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private func source(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
    private func serverFixture(_ name: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent("lattag-server/test/fixtures/\(name)")) }
    private func e2e(_ name: String) throws -> Data {
        let file = "e2e_\(name)"
        let b = Bundle(for: BundleToken.self)
        if let u = b.url(forResource: file, withExtension: "json") ?? b.url(forResource: file, withExtension: "json", subdirectory: "Fixtures/e2e") { return try Data(contentsOf: u) }
        return try Data(contentsOf: root.appendingPathComponent("LaterTests/Fixtures/e2e/\(file).json"))
    }
    private final class BundleToken {}

    private func videoShot() -> QueuedShot {
        var q = QueuedShot(clientID: "ls-1796000000000", captureMs: 1_796_000_000_000, tags: ["夜"], place: "目黒区", song: nil)
        q.kind = "video"; q.durationMs = 7_000
        return q
    }

    // MARK: 列

    @Test("動画の 列の 順:create → full → blur → video → おわり ・ 写真は video なし")
    func stepOrder() {
        var q = videoShot()
        var seen: [ShotUploadRules.Step] = []
        while let s = ShotUploadRules.nextStep(q) {
            seen.append(s)
            switch s {
            case .create: q.serverID = "srv-1"
            case .full: q.fullDone = true
            case .blur: q.blurDone = true
            case .video: q.videoDone = true
            }
        }
        #expect(seen == [.create, .full, .blur, .video])
        var p = QueuedShot(clientID: "ls-1", captureMs: 0, tags: [], place: nil, song: nil)
        p.serverID = "s"; p.fullDone = true; p.blurDone = true
        #expect(ShotUploadRules.nextStep(p) == nil)
        #expect(!p.videoPending)
    }

    @Test("途中で 落ちても meta.json から 続き(video だけ のこる)・ 前の 版の meta.json は 写真 として 読める")
    func resume() throws {
        var q = videoShot()
        q.serverID = "srv-1"; q.fullDone = true; q.blurDone = true
        let back = try JSONDecoder().decode(QueuedShot.self, from: JSONEncoder().encode(q))
        #expect(back.isVideo && back.durationMs == 7_000)
        #expect(ShotUploadRules.nextStep(back) == .video)
        // 段階37 までの meta.json(kind ・ videoDone の 項目が ない)
        let old = #"{"clientID":"ls-1","captureMs":1,"tags":[],"serverID":"s","fullDone":true,"blurDone":false,"attempts":0}"#
        let o = try JSONDecoder().decode(QueuedShot.self, from: Data(old.utf8))
        #expect(!o.isVideo && !o.videoPending)
        #expect(ShotUploadRules.nextStep(o) == .blur)
        // 裏の 仕事の 名前(撮影ID|歩み)も video を 読める
        let parsed = LattagBackgroundUpload.parse(LattagBackgroundUpload.describe("ls-1|x", .video))
        #expect(parsed?.clientID == "ls-1|x" && parsed?.step == .video)
    }

    @Test("create の 本文:動画は kind ・ durationMs ・ 写真は 今までどおり")
    func createBody() {
        let v = videoShot().createBody
        #expect(v["kind"] as? String == "video")
        #expect(v["durationMs"] as? Int == 7_000)
        let p = QueuedShot(clientID: "ls-1", captureMs: 0, tags: [], place: nil, song: nil).createBody
        #expect(p["kind"] == nil && p["durationMs"] == nil)
    }

    @Test("古い サーバー(404)・ 大きすぎ ・ 位置 は 動画 だけ あきらめる ・ 電波 ・ 429 ・ 401 ・ 5xx は あとで")
    func oldServer() {
        #expect(ShotUploadRules.videoOutcome(for: .http(404, "not_found")) == .skipVideo)
        #expect(ShotUploadRules.videoOutcome(for: .http(413, "too_large")) == .skipVideo)
        #expect(ShotUploadRules.videoOutcome(for: .http(400, "location_not_allowed")) == .skipVideo)
        for f: LattagAPI.Failure in [.offline, .http(429, "rate_limited"), .http(401, ""), .http(503, ""), .decode] {
            #expect(ShotUploadRules.videoOutcome(for: f) == .retryLater)
        }
        // 写真の 歩みは 今までどおり(404 は「送れませんでした」)
        #expect(ShotUploadRules.outcome(for: .http(404, "not_found")) == .drop(.rejected))
    }

    @Test("あきらめた 動画は もう 送らない(1枚は ポスターの 写真 として おわる)")
    func skippedVideoFinishes() {
        var q = videoShot()
        q.serverID = "s"; q.fullDone = true; q.blurDone = true; q.videoDone = true
        #expect(ShotUploadRules.nextStep(q) == nil)
    }

    // MARK: 送る mp4

    @Test("送る mp4 の 見分け(サーバーの mp4.ts と 同じ):本物の mp4 は 通す ・ 位置 入りは 断る")
    func mp4Checks() throws {
        let clean = try serverFixture("e2e_video.mp4"), loc = try serverFixture("e2e_video_location.mp4")
        #expect(ShotVideoPrep.isMp4(clean) && ShotVideoPrep.isMp4(loc))
        #expect(!ShotVideoPrep.hasLocation(clean))
        #expect(ShotVideoPrep.hasLocation(loc))
        #expect(ShotVideoPrep.canSend(clean) && !ShotVideoPrep.canSend(loc))
        #expect(!ShotVideoPrep.isMp4(Data([0xff, 0xd8, 0xff, 0xd9])))
        var big = clean; big.append(Data(count: ShotVideoPrep.maxBytes))
        #expect(!ShotVideoPrep.canSend(big))
        #expect(ShotVideoPrep.hasLocation(clean + Data([0, 0, 0])), "半端な バイトが のこる = 見きれない")
    }

    @Test("列に 動画を 置く:送れる 物 だけ ・ 書きかけ(.part)を のこさない")
    func stageVideo() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stage41-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("baked.mp4"), locSrc = dir.appendingPathComponent("loc.mp4")
        try serverFixture("e2e_video.mp4").write(to: src)
        try serverFixture("e2e_video_location.mp4").write(to: locSrc)
        let out = dir.appendingPathComponent("q", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        #expect(!ShotVideoPrep.stage(video: locSrc, to: out, options: []))
        #expect(!FileManager.default.fileExists(atPath: out.appendingPathComponent("video.mp4").path))
        #expect(ShotVideoPrep.stage(video: src, to: out, options: []))
        #expect(try Data(contentsOf: out.appendingPathComponent("video.mp4")) == Data(contentsOf: src))
        #expect(!FileManager.default.fileExists(atPath: out.appendingPathComponent("video.mp4.part").path))
        #expect(!ShotVideoPrep.stage(video: dir.appendingPathComponent("none.mp4"), to: out, options: []))
    }

    @Test("焼いた mp4 を 書き出しの あと(ポスターと 同じ 所)で 列に わたす ・ 元の 映像(raw-)は 送らない ・ 秒数を create に")
    func wiring() throws {
        let r = try source("Camera/Services/RetroExporter.swift")
        #expect(r.contains("LattagShotSync.attachPoster(captureDate: job.captureDate, poster: poster, video: LaterVideoStore.url(fileName: fileName))"))
        #expect(!r.contains("video: LaterVideoStore.url(fileName: job.rawName)"))
        let d = try source("Camera/Services/DailyExposure.swift")
        #expect(d.contains("videoDurationMs: video.map"))
        let s = try source("CloudKit/LattagShotSync.swift")
        // 動画は ポスター(full.jpg)より 先に 置く(full が ある = そろった)
        let attach = try #require(s.range(of: "static func attachPoster("))
        let tail = s[attach.upperBound...]
        let stage = try #require(tail.range(of: "ShotVideoPrep.stage("))
        let images = try #require(tail.range(of: "ShotImagePrep.writeImages("))
        #expect(stage.lowerBound < images.lowerBound)
        #expect(s.contains("\"/v1/shots/\\(sid)/video\""))
        let bg = try source("CloudKit/LattagBackgroundUpload.swift")
        #expect(bg.contains("path = \"/v1/shots/\\(sid)/video\"; type = \"video/mp4\""))
    }

    // MARK: サーバーの 本物の 返事(e2e_video_*.json)

    /// 返事の 動画の 項目(`video_contract.md` の 形)
    private struct VideoFields: Decodable { let id: String; let kind: String; let durationMs: Int?; let videoUrl: String? }
    private struct FeedVideo: Decodable { let posted: [VideoFields]?; let pending: [VideoFields]? }
    private struct OpenVideo: Decodable { let opened: VideoFields? }
    private struct MineVideo: Decodable { let shots: [VideoFields] }
    private let shot = "00000000-0000-4000-8000-000000000001"

    @Test("e2e:create の 返事 ・ sealed の 間は 持ち主にも 動画の URL なし")
    func e2eCreateAndSealed() throws {
        #expect(try JSONDecoder().decode(ShotCreateReplyDTO.self, from: e2e("video_shot_create")).shot_id == shot)
        let mine = try JSONDecoder().decode(ShotsMineDTO.self, from: e2e("video_shots_mine_sealed"))
        #expect(mine.shots.first?.url == nil)
        let v = try #require(try JSONDecoder().decode(MineVideo.self, from: e2e("video_shots_mine_sealed")).shots.first)
        #expect(v.kind == "video" && v.durationMs == 7_000 && v.videoUrl == nil)
    }

    @Test("e2e:9:00 すぎ ぼかしの 間は videoUrl が null(kind ・ 秒数 だけ)")
    func e2ePending() throws {
        let f = try JSONDecoder().decode(FeedDTO.self, from: e2e("video_feed_pending"))
        #expect(f.pending?.first?.id == shot)
        #expect(FeedBuilder.posts(from: f) { _ in nil }.first?.photos.isEmpty == true)
        let v = try #require(try JSONDecoder().decode(FeedVideo.self, from: e2e("video_feed_pending")).pending?.first)
        #expect(v.kind == "video" && v.durationMs == 7_000 && v.videoUrl == nil)
    }

    @Test("e2e:ひらいた 持ち主 ・ のせた あとの 友だちに videoUrl(署名つき ・ ポスターの url も ある)")
    func e2eOpenedAndPosted() throws {
        let open = try JSONDecoder().decode(RevealOpenDTO.self, from: e2e("video_shots_open"))
        #expect(open.opened?.id == shot && open.opened?.url != nil)
        let ov = try #require(try JSONDecoder().decode(OpenVideo.self, from: e2e("video_shots_open")).opened)
        #expect(ov.kind == "video" && ov.durationMs == 7_000)
        #expect(ov.videoUrl.flatMap(URL.init(string:))?.path.hasPrefix("/m/") == true)

        let f = try JSONDecoder().decode(FeedDTO.self, from: e2e("video_feed_posted"))
        let p = try #require(f.posted?.first)
        #expect(p.id == shot && p.url != nil)
        let list = FeedBuilder.posts(from: f) { _ in nil }
        #expect(list.count == 1 && list.first?.published == true)
        let pv = try #require(try JSONDecoder().decode(FeedVideo.self, from: e2e("video_feed_posted")).posted?.first)
        #expect(pv.kind == "video" && pv.durationMs == 7_000)
        let url = try #require(pv.videoUrl.flatMap(URL.init(string:)))
        #expect(url.query?.contains("e=") == true && url.query?.contains("s=") == true)
        #expect(pv.videoUrl != p.url)
    }

    @Test("e2e:cron の あとは 何も ない")
    func e2eAfterCron() throws {
        let f = try JSONDecoder().decode(FeedDTO.self, from: e2e("video_feed_after_cron"))
        #expect(f.posted?.isEmpty == true && f.pending?.isEmpty == true)
    }
}
