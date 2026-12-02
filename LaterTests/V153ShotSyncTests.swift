import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Later_再度

/// 段階 A:撮った 1枚を サーバーへ 送る 形(メタデータなし・サイズ・ぼかし・本文・日またぎ)
@MainActor
struct V153ShotSyncTests {
    /// Exif と GPS を わざと 入れた 3000×2250 の JPEG
    private func sampleWithMetadata() -> Data {
        let size = CGSize(width: 3000, height: 2250)
        let img = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { c in
            UIColor.orange.setFill(); c.fill(CGRect(origin: .zero, size: size))
            UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 0, width: 1500, height: 1125))
        }
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
        let props: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 35.6, kCGImagePropertyGPSLongitude: 139.7, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitudeRef: "E"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "secret"],
            kCGImagePropertyOrientation: 6,
        ]
        CGImageDestinationAddImage(dest, img.cgImage!, props as CFDictionary)
        CGImageDestinationFinalize(dest)
        return out as Data
    }

    @Test func 元の写真には_Exifがあり_送る形には_ない() throws {
        let src = sampleWithMetadata()
        #expect(ShotImagePrep.hasExif(src))                       // テストの 前提:元には 入って いる
        let full = try #require(ShotImagePrep.fullJPEG(from: src))
        #expect(!ShotImagePrep.hasExif(full))
        let blur = try #require(ShotImagePrep.blurJPEG(from: src))
        #expect(!ShotImagePrep.hasExif(blur))
        #expect(!String(decoding: full, as: UTF8.self).contains("secret"))
    }

    @Test func 長い辺は2048以下_向きは直る() throws {
        let src = sampleWithMetadata()                            // 3000×2250・向き 6(右に 90°)→ 縦長に なる
        let full = try #require(ShotImagePrep.fullJPEG(from: src))
        let s = try #require(CGImageSourceCreateWithData(full as CFData, nil))
        let p = try #require(CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any])
        let w = try #require(p[kCGImagePropertyPixelWidth] as? Int), h = try #require(p[kCGImagePropertyPixelHeight] as? Int)
        #expect(max(w, h) == 2048)
        #expect(h > w)                                            // 向きが ピクセルに 反映された
        #expect(full.count < 4_000_000)                           // サーバーの 上限
    }

    @Test func ぼかしは_24x32で_16KB未満() throws {
        let blur = try #require(ShotImagePrep.blurJPEG(from: sampleWithMetadata()))
        #expect(blur.count < 16_000)
        let s = try #require(CGImageSourceCreateWithData(blur as CFData, nil))
        let p = try #require(CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any])
        #expect(p[kCGImagePropertyPixelWidth] as? Int == 24)
        #expect(p[kCGImagePropertyPixelHeight] as? Int == 32)
    }

    @Test func 撮影の本文は_タグ3つ_10文字_場所20文字までに切る() {
        let q = QueuedShot(clientID: "ls-1", captureMs: 0, tags: ["あいうえおかきくけこさしすせそ", "", "b", "c", "d"], place: String(repeating: "あ", count: 30), song: .init(id: "i", title: "t", artist: "a"))
        let b = q.createBody
        #expect(b["client_shot_id"] as? String == "ls-1")
        #expect((b["tags"] as? [String])?.count == 3)
        #expect((b["tags"] as? [String])?.first?.count == 10)
        #expect((b["place_label"] as? String)?.count == 20)
        #expect(b["song"] != nil)
    }

    @Test func 日本時間で日をまたいだ写真は送らない() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let shot = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 23, minute: 50))!
        let sameDay = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 23, minute: 59))!
        let nextDay = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 9, minute: 5))!
        #expect(!QueuedShot.isStale(captureMs: shot.timeIntervalSince1970 * 1000, now: sameDay))
        #expect(QueuedShot.isStale(captureMs: shot.timeIntervalSince1970 * 1000, now: nextDay))
    }

    @Test func 端末の写真の_IDと_サーバーの_IDの対応() {
        LattagShotMap.record(client: "ls-test-1", server: "srv-1")
        #expect(LattagShotMap.serverID(forClient: "ls-test-1") == "srv-1")
        #expect(LattagShotMap.clientID(forServer: "srv-1") == "ls-test-1")
    }
}
