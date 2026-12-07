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

// MARK: F-B-12 視差効果を 減らす 時の 押した 動き

struct Stage12ReduceMotionTests {
    @Test("ふだんは v169 の まま(舞台 1.5倍・チェキ 1.14倍・白 90% の フラッシュ・0.6秒)")
    func normalIsUnchanged() {
        #expect(StageSnapRulesV169.stageScale(snapped: true, reduceMotion: false) == 1.5)
        #expect(StageSnapRulesV169.heroScale(snapped: true, reduceMotion: false) == 1.14)
        #expect(StageSnapRulesV169.flashPeak(reduceMotion: false) == 0.9)
        #expect(StageSnapRulesV169.stageFadeSeconds(snapped: true, reduceMotion: false) == 0.6)
        #expect(StageSnapRulesV169.stageFadeSeconds(snapped: false, reduceMotion: false) == 0.3)
        #expect(StageSnapRulesV169.heroAnimation(reduceMotion: false) != nil)
    }

    @Test("視差効果を 減らす:拡大 ・ はね なし、0.3秒の 不透明度 だけ、フラッシュ なし")
    func reduceMotionFadesOnly() {
        #expect(StageSnapRulesV169.stageScale(snapped: true, reduceMotion: true) == 1)
        #expect(StageSnapRulesV169.heroScale(snapped: true, reduceMotion: true) == 1)
        #expect(StageSnapRulesV169.flashPeak(reduceMotion: true) == 0)
        #expect(StageSnapRulesV169.stageFadeSeconds(snapped: true, reduceMotion: true) == 0.3)
        #expect(StageSnapRulesV169.heroAnimation(reduceMotion: true) == nil)
    }

    @Test("舞台は 決まりを 通して 動く(直接 1.5 / 1.14 / 0.9 を 書かない)")
    func stageUsesTheRules() throws {
        guard let src = Stage12Source.text("Today/V159/PileStageV159.swift") else { return }
        #expect(src.contains("StageSnapRulesV169.stageScale(snapped: snapped, reduceMotion: reduceMotion)"))
        #expect(src.contains("StageSnapRulesV169.heroScale(snapped: snapped, reduceMotion: reduceMotion)"))
        #expect(src.contains("StageSnapRulesV169.flashPeak(reduceMotion: reduceMotion)"))
        #expect(!src.contains("scaleEffect(snapped ? 1.5"))
        #expect(!src.contains("scaleEffect(snapped ? 1.14"))
        #expect(!src.contains("flash = 0.9"))
    }
}

// MARK: F-B-13 見えて いない 時は 止める ・ 影は 1回だけ

struct Stage12StageMotionTests {
    @Test("動くのは 見えて いる 時だけ(タブ ・ 夜 ・ シート / 裏 / Host の 全画面 / 消えた / スクロールで 外)")
    func liveOnlyWhenVisible() {
        #expect(StageMotionRulesV169.isLive(isActive: true, sceneActive: true, covered: false, appeared: true, onScreen: true))
        #expect(!StageMotionRulesV169.isLive(isActive: false, sceneActive: true, covered: false, appeared: true, onScreen: true))
        #expect(!StageMotionRulesV169.isLive(isActive: true, sceneActive: false, covered: false, appeared: true, onScreen: true))
        #expect(!StageMotionRulesV169.isLive(isActive: true, sceneActive: true, covered: true, appeared: true, onScreen: true))
        #expect(!StageMotionRulesV169.isLive(isActive: true, sceneActive: true, covered: false, appeared: false, onScreen: true))
        #expect(!StageMotionRulesV169.isLive(isActive: true, sceneActive: true, covered: false, appeared: true, onScreen: false))
    }

    @Test("［撮って招待］の 光:動く 30% の 間だけ 1/30秒ごと、のこりは 周期の 頭で 1回")
    func ctaDrawsOnlyWhileMoving() throws {
        let p = HeroSpecV169.ctaPeriod
        let base = (1_000_000 / p).rounded(.down) * p                  // 周期の 頭
        let start = Date(timeIntervalSinceReferenceDate: base + 0.1 * p)
        var it = CTABurstScheduleV169(paused: false).entries(from: start, mode: .normal).makeIterator()
        #expect(it.next() == start)
        let second = it.next()
        let moveStart = try #require(second)
        #expect(abs(moveStart.timeIntervalSinceReferenceDate - (base + 0.7 * p)) < 1e-6)
        var count = 0
        var last = moveStart
        while let d = it.next(), d.timeIntervalSinceReferenceDate < base + p - 1e-6 {
            #expect(d.timeIntervalSince(last) <= 1.0 / 30 + 1e-6)
            last = d; count += 1
            if count > 100 { break }
        }
        #expect(count >= 39 && count <= 42)                            // 0.3 × 4.5秒 × 30 ≒ 40コマ(前は 4.5秒 × 30 = 135コマ)
        // 次の 周期の 頭 → 70% へ とぶ
        let b1 = Date(timeIntervalSinceReferenceDate: base + p)
        let after = CTABurstScheduleV169.after(b1, period: p, moveFrom: 0.7, frame: 1.0 / 30)
        #expect(abs(after.timeIntervalSinceReferenceDate - (base + p + 0.7 * p)) < 1e-6)
    }

    @Test("止めた 時 ・ 常時表示(低頻度)は 1コマ だけ")
    func pausedDrawsOnce() {
        let start = Date(timeIntervalSinceReferenceDate: 12345)
        var a = CTABurstScheduleV169(paused: true).entries(from: start, mode: .normal).makeIterator()
        #expect(a.next() == start); #expect(a.next() == nil)
        var b = CTABurstScheduleV169(paused: false).entries(from: start, mode: .lowFrequency).makeIterator()
        #expect(b.next() == start); #expect(b.next() == nil)
    }

    @Test("影だけの 絵:紙を 上に 重ねると 紙 + 影 に もどる")
    func shadowOnlyRecomposes() throws {
        // 紙(不透明 / 半透明)と 影の アルファを 1列に 並べた 小さな 絵で 確かめる
        let faceA: [UInt8] = [0, 0, 255, 237, 0]
        let fullA: [UInt8] = [0, 120, 255, 245, 30]
        func image(_ alpha: [UInt8]) -> CGImage {
            var px = [UInt8](repeating: 0, count: alpha.count * 4)
            for (i, a) in alpha.enumerated() { px[i * 4 + 3] = a }
            let provider = CGDataProvider(data: Data(px) as CFData)!
            return CGImage(width: alpha.count, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: alpha.count * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        }
        let s = try #require(PileShadowV159.shadowOnly(full: image(fullA), face: image(faceA), scale: 1)?.cgImage)
        let ctx = CGContext(data: nil, width: 5, height: 1, bitsPerComponent: 8, bytesPerRow: 20, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(s, in: CGRect(x: 0, y: 0, width: 5, height: 1))
        let px = Array(UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: 20))
        let sa = (0..<5).map { px[$0 * 4 + 3] }
        for i in 0..<5 {
            let f = Double(faceA[i]) / 255, sh = Double(sa[i]) / 255
            let back = f + sh * (1 - f)                                  // 紙を 上に 重ねた アルファ
            #expect(abs(back * 255 - Double(fullA[i])) <= 1.01, "\(i): \(back * 255) vs \(fullA[i])")
        }
        #expect(sa[2] == 0)                                               // 不透明な 紙の 下は 0
    }

    @Test("焼いた 影は 紙より 上下左右 64pt 大きい・2枚(封なし / 封あり)を 使いまわす")
    @MainActor func bakedShadowIsReused() async throws {
        let a = try #require(await PileShadowV159.image(sealed: false, scale: 2))
        let b = try #require(await PileShadowV159.image(sealed: false, scale: 2))
        #expect(a === b)
        #expect(a.size.width == PileMathV159.cardWidth + PileShadowV159.pad * 2)
        #expect(await PileShadowV159.image(sealed: true, scale: 2) !== a)
    }

    @Test("舞台と 光は 止める 条件を 通す(Host の シート ・ 全画面 ・ scenePhase ・ スクロール)")
    func gatesAreWired() {
        guard let zero = Stage12Source.text("Today/V159/ZeroFriendsHomeV159.swift"),
              let host = Stage12Source.text("Today/V64/HomeV64Host.swift"),
              let hero = Stage12Source.text("Today/V169/HeroAndCTAV169.swift"),
              let pile = Stage12Source.text("Today/V159/PileStageV159.swift") else { return }
        #expect(zero.contains("StageMotionRulesV169.isLive("))
        #expect(zero.contains("onScrollVisibilityChange"))
        #expect(zero.contains(".environment(\\.stageMotionLiveV169"))
        #expect(host.contains(".environment(\\.homeCoveredV169, homeCovered)"))
        #expect(host.contains("src.isCovered"))
        #expect(pile.contains("HeroChekiV169(live: isActive"))
        // 光の 帯と 絞りは 視差効果を 減らす だけで なく 見えない 時も 止まる
        #expect(!hero.contains("TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion))"))
        #expect(hero.contains("CTABurstScheduleV169(paused: paused)"))
        // 影は 毎コマ 計算しない(焼いた 絵を 使う)
        #expect(pile.contains("bakedShadow: shadows[PileMathV159.isSealed(i)]"))
    }
}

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
