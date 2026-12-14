import Testing
import Foundation
import UIKit
import SwiftUI
@testable import Later_再度

// 段階12:Home の 重さ(見た目は 同じ)。F-B-12 ・ F-B-13 ・ F-Z-09

private enum Stage12Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

// F-B-12 ・ F-B-13 の 舞台 ・ 光の テストは v172(B2 ふたりの枠 ・ くり返しの 動き 無し)で 舞台ごと 消した。v172 の テストは Stage39ZeroHomeTests

// MARK: F-Z-09 友だちの 写真

struct Stage12FeedImageTests {
    @Test("メモリの キャッシュに 大きさの 上限が ある(枚数 だけ では ない)")
    func memoryHasCostLimit() throws {
        #expect(FeedImageCache.memoryTotalCostLimit == FeedImageCache.memoryCostLimit)
        #expect(FeedImageCache.memoryCostLimit > 0 && FeedImageCache.memoryCostLimit <= 64 * 1024 * 1024)
        let img = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 20), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { _ in }
        let cg = try #require(img.cgImage)
        #expect(FeedImageCache.cost(of: img) == cg.bytesPerRow * cg.height)       // 展開した 大きさ(画素の 形式 しだい)
        #expect(FeedImageCache.cost(of: img) >= 10 * 20)
    }

    @Test("表示の 大きさに 縮めて ひらく(アイコン 384px ・ 写真は 1440px まで)")
    func decodesDownsampled() throws {
        let big = UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 1500), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
            .image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 2000, height: 1500)) }
        let data = try #require(big.jpegData(compressionQuality: 0.8))
        let avatar = try #require(FeedImageCache.decode(data, maxPixel: FeedImageCache.maxPixel(forKey: "a-uid-x")))
        #expect(max(avatar.size.width * avatar.scale, avatar.size.height * avatar.scale) <= 384)
        let photo = try #require(FeedImageCache.decode(data, maxPixel: FeedImageCache.maxPixel(forKey: "p-shot")))
        #expect(max(photo.size.width * photo.scale, photo.size.height * photo.scale) <= 1440)
        #expect(FeedImageCache.maxPixel(forKey: "b-shot") < 1440)
    }

    @Test("同時ダウンロードは 4本まで")
    func downloadsAreLimitedToFour() async {
        #expect(FeedImageCache.downloadLimit == 4)
        let gate = AsyncLimiterV12(limit: FeedImageCache.downloadLimit)
        await withTaskGroup(of: Int.self) { g in
            for i in 0..<12 { g.addTask { await gate.run { try? await Task.sleep(for: .milliseconds(30)); return i } } }
            var done = 0
            for await _ in g { done += 1 }
            #expect(done == 12)
        }
        let peak = await gate.peak
        #expect(peak <= 4)
        #expect(peak >= 2)
    }

    @Test("ダウンロードは 4本の 門を 通る(URLSession を 直接 全部 同時に 呼ばない)")
    func fetchUsesTheGate() {
        guard let src = Stage12Source.text("CloudKit/FriendFeedStore.swift") else { return }
        #expect(src.contains("await downloads.run {"))
        #expect(!src.contains("UIImage(data: d)"))                       // フルサイズで ひらかない
    }

    @Test("写真の 置き場所は Caches ・ バックアップから 外す 印つき(投稿の 控えの フォルダも)")
    func cacheIsExcludedFromBackup() throws {
        let dir = FeedImageCache.dir
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        #expect(dir.standardizedFileURL.path.hasPrefix(caches.standardizedFileURL.path))
        let v = try dir.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(v.isExcludedFromBackup == true)
        guard let src = Stage12Source.text("CloudKit/FriendFeedStore.swift") else { return }
        #expect(src.contains("FeedImageCache.excludeFromBackup(&d)"))
    }

    @Test("アイコンは 変えた 時だけ 送る(印は アカウント + 写真)")
    func avatarMarkPersists() throws {
        let d = try #require(UserDefaults(suiteName: "stage12-avatar-\(UUID().uuidString)"))
        let m1 = AvatarSyncMarkV12.mark(account: "u1", imageData: Data([1, 2, 3]))
        #expect(AvatarSyncMarkV12.needsUpload(m1, defaults: d))
        AvatarSyncMarkV12.remember(m1, defaults: d)
        #expect(!AvatarSyncMarkV12.needsUpload(m1, defaults: d))
        #expect(AvatarSyncMarkV12.needsUpload(AvatarSyncMarkV12.mark(account: "u1", imageData: Data([1, 2, 4])), defaults: d))
        #expect(AvatarSyncMarkV12.needsUpload(AvatarSyncMarkV12.mark(account: "u2", imageData: Data([1, 2, 3])), defaults: d))
    }
}
