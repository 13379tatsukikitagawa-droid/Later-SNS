import Foundation
import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Later_再度

/// 段階37(応急):API モードで 動画の 1件が 翌朝 ひらかない。
/// 動画も サーバーに 作る(今日 撮った 枚数に 入る)→ 焼いた ポスター(RETRO-8 の 1コマ目)を full ・ blur に 送る(ひらく 1枚の 候補に 入る)。mp4 は まだ 送らない
@MainActor
struct Stage37VideoShotTests {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private func source(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }

    /// 焼いた ポスターの 代わり(GPS ・ Exif 入りの JPEG)
    private func posterWithMetadata() -> Data {
        let size = CGSize(width: 1080, height: 1440)
        let img = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { c in
            UIColor.darkGray.setFill(); c.fill(CGRect(origin: .zero, size: size))
        }
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
        let props: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 35.6, kCGImagePropertyGPSLongitude: 139.7],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "secret"],
        ]
        CGImageDestinationAddImage(dest, img.cgImage!, props as CFDictionary)
        CGImageDestinationFinalize(dest)
        return out as Data
    }

    @Test("動画も 列に 入れる(作る だけ 先に)・ 写真の 時は 今までどおり 画像と いっしょ")
    func videoIsEnqueued() throws {
        let s = try source("Camera/Services/DailyExposure.swift")
        #expect(!s.contains("if video == nil { LattagShotSync.enqueue"))
        #expect(s.contains("posterLater: video != nil"))
    }

    @Test("焼いた ポスターが できた 時に 列の 1件へ 画像を 置く(書き出しの 結果を わたす)")
    func bakedPosterIsAttached() throws {
        let s = try source("Camera/Services/RetroExporter.swift")
        let apply = try #require(s.range(of: "private static func apply(job: Job, fileName: String, poster: Data)"))
        let tail = s[apply.upperBound...]
        let attach = try #require(tail.range(of: "LattagShotSync.attachPoster(captureDate: job.captureDate, poster: poster)"))
        let guardCtx = try #require(tail.range(of: "guard let context else { return }"))
        #expect(attach.lowerBound < guardCtx.lowerBound)          // 写真の 書きかえ先が なくても サーバーへは 送る
    }

    @Test("ポスター待ち = meta は あるのに full が ない 1件(送る準備中に 数えない)")
    func awaitingPosterRule() {
        #expect(ShotUploadRules.awaitingPoster(hasMeta: true, hasFull: false))
        #expect(!ShotUploadRules.awaitingPoster(hasMeta: true, hasFull: true))
        #expect(!ShotUploadRules.awaitingPoster(hasMeta: false, hasFull: false))      // 書きかけ ・ ロック中 は 数える(今までどおり)
    }

    @Test("ポスターが 2日 来ない 1件だけ 列から 外す")
    func posterGiveUp() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let ms = { (h: Double) in (now.timeIntervalSince1970 - h * 3600) * 1000 }
        #expect(!ShotUploadRules.posterGaveUp(captureMs: ms(1), now: now))
        #expect(!ShotUploadRules.posterGaveUp(captureMs: ms(40), now: now))    // 翌日の 24:00 までは ひらく 時間
        #expect(ShotUploadRules.posterGaveUp(captureMs: ms(49), now: now))
    }

    @Test("ポスターから 置く full ・ blur に EXIF が ない ・ 本体は 最後に 書く")
    func posterImagesHaveNoExif() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stage37-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let poster = posterWithMetadata()
        #expect(ShotImagePrep.hasExif(poster))
        #expect(ShotImagePrep.writeImages(from: poster, to: dir, options: [.atomic]))
        let full = try Data(contentsOf: dir.appendingPathComponent("full.jpg"))
        let blur = try Data(contentsOf: dir.appendingPathComponent("blur.jpg"))
        #expect(!ShotImagePrep.hasExif(full))
        #expect(!ShotImagePrep.hasExif(blur))
        #expect(full.count < 4_000_000 && blur.count < 16_000)             // サーバーの 上限(shots.ts の upload)
        #expect(!String(decoding: full, as: UTF8.self).contains("secret"))
    }

    @Test("こわれた ポスターでは 何も 置かない")
    func brokenPosterWritesNothing() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stage37-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(!ShotImagePrep.writeImages(from: Data("not a jpeg".utf8), to: dir, options: [.atomic]))
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("full.jpg").path))
    }

    @Test("サーバーが 動画の 1件を ひらいたら、端末の 動画も ひらく(撮った 時刻で 合わせる)")
    func deviceMatchesOpenedVideo() {
        let key = "lattagOpened.v1"
        let saved = UserDefaults.standard.data(forKey: key)
        defer { if let saved { UserDefaults.standard.set(saved, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) } }
        LattagOpenState.clear()
        // 動画を 撮った 時刻 → 列の ID(写真と 同じ 作り方)→ サーバーの 返事から もどす captureMs(LattagReveal.open と 同じ)
        let videoTakenAt = Date(timeIntervalSince1970: 1_799_990_000.123)
        let clientID = QueuedShot.clientID(for: videoTakenAt)
        let ms = Double(clientID.dropFirst(3))
        let now = videoTakenAt.addingTimeInterval(20 * 3600)
        #expect(LattagOpenState.status(takenAt: videoTakenAt, yesterdayCount: 1, now: now) == .waiting(shots: 1))
        LattagOpenState.record(serverID: "srv-video", captureMs: ms, at: now)
        #expect(LattagOpenState.status(takenAt: videoTakenAt, yesterdayCount: 1, now: now) == .open)
    }
}
