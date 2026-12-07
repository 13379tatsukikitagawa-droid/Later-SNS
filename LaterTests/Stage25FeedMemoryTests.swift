import Testing
import SwiftUI
import UIKit
@testable import Later_再度

/// 段階25:レビューの 指摘(友だちの 写真の メモリ ・ アイコンの 送りなおし ・ prune を MainActor の 外へ)
private enum Stage25Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

// MARK: 1 写真は キー だけ ・ 表示中の 分だけ にぎる

@Suite(.serialized)
struct Stage25FeedPhotoMemoryTests {
    /// 焼いた 写真と 同じ 大きさ(1080 × 1440)の JPEG
    static let jpeg: Data = {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: 1080, height: 1440), format: f).image { c in
            UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: 1080, height: 1440))
            UIColor.blue.setFill(); c.fill(CGRect(x: 100, y: 100, width: 400, height: 600))
        }
        return img.jpegData(compressionQuality: 0.7)!
    }()

    /// 友だち 5人 × 3枚 の feed(id は 毎回 ちがう)
    static func feed(run: String) -> FeedDTO {
        var posted: [FeedDTO.Posted] = []
        for f in 0..<5 {
            let owner = FeedDTO.Owner(uid: "s25-\(run)-u\(f)", handle: "u\(f)", name: "友だち\(f)", avatarUrl: nil)
            for i in 0..<3 {
                posted.append(.init(id: "s25\(run)f\(f)p\(i)", owner: owner, url: "https://example.invalid/\(f)/\(i).jpg",
                                    takenAt: "2026-12-06T0\(i + 1):00:00Z", postedAt: nil, tags: nil, place: nil))
            }
        }
        return FeedDTO(lights_off: false, posted: posted, pending: [])
    }

    /// ほかの テスト(V153AccountTests の wipeLocalCaches)が 同じ フォルダを 消す ことが ある ので、置けた ことを 見て から 進む(3回 まで)
    static func storeAll(_ keys: [String]) async -> Bool {
        for _ in 0..<3 {
            for k in keys { _ = await FeedImageCache.store(jpeg, key: k) }
            if keys.allSatisfy(FeedImageCache.isStored) { return true }
        }
        return false
    }

    @Test("友だち 5人 × 3枚 = 15枚:投稿は 絵を にぎらず キー だけ ・ 15枚 ぜんぶ 出る")
    func fifteenPhotosAllShow() async throws {
        let run = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased()
        let f = Self.feed(run: String(run))
        var held: [FeedPhotoReaderV25<EmptyView>.Held] = []
        var photos: [YesterdayV64Input.Photo] = []
        for _ in 0..<3 {                       // ほかの テストが フォルダを 消したら やりなおす
            held = []
            #expect(await Self.storeAll((f.posted ?? []).map { FeedBuilder.photoKey($0.id) }))
            FeedImageCache.clearMemory()
            let posts = FeedBuilder.posts(from: f, image: { FeedImageCache.memory($0) }, stored: FeedImageCache.isStored)
            #expect(posts.count == 5)
            photos = posts.flatMap(\.photos)
            // 15枚 ぶんの 部品が 同時に 出て いる(それぞれ にぎる)
            for p in photos { if let k = p.imageKey, let img = await FeedImageCache.cached(k) { held.append(.init(key: k, image: img)) } }
            if held.count == photos.count && photos.allSatisfy(\.imageReady) { break }
        }
        #expect(photos.count == 15)
        #expect(photos.allSatisfy { $0.image == nil })                  // 投稿は 写真の 絵を 持たない(上限が 効く)
        #expect(photos.allSatisfy { $0.imageKey != nil && $0.imageReady })
        #expect(held.count == 15)                                       // ぜんぶ 絵が 出る
        for (p, h) in zip(photos, held) {
            #expect(FeedPhotoReaderV25<EmptyView>.resolve(p, held: h) === h.image)
        }

        // メモリの 上限は 本当に 効く:キャッシュに のこって いる 写真は 上限 以下(15枚 = 上限 より 大きい)
        let costs = held.map { FeedImageCache.cost(of: $0.image) }
        #expect(costs.reduce(0, +) > FeedImageCache.photoCostLimit)
        let inMemory = photos.compactMap { $0.imageKey.flatMap(FeedImageCache.memory) }
        #expect(inMemory.count < 15)
        #expect(inMemory.map(FeedImageCache.cost(of:)).reduce(0, +) <= FeedImageCache.photoCostLimit)

        FeedImageCache.clearMemory()
    }

    @Test("部品が 消えたら 写真は はなされる(投稿が にぎって いない)")
    func photoIsReleasedWhenNotShown() async throws {
        let id = "s25rel" + UUID().uuidString.prefix(8).lowercased()
        let key = FeedBuilder.photoKey(id)
        #expect(await Self.storeAll([key]))
        let owner = FeedDTO.Owner(uid: "s25-rel", handle: nil, name: "A", avatarUrl: nil)
        let f = FeedDTO(lights_off: false, posted: [.init(id: id, owner: owner, url: nil, takenAt: nil, postedAt: nil, tags: nil, place: nil)], pending: [])
        weak var weakImage: UIImage?
        var posts: [YesterdayV64Input.Post] = []
        do {
            let img = await FeedImageCache.cached(key)
            weakImage = img
            #expect(weakImage != nil)
            // NSCache の 読み出しは autorelease される ので、組み立ては pool の 中で(にぎって いるか だけを 見る)
            posts = autoreleasepool { FeedBuilder.posts(from: f, image: { FeedImageCache.memory($0) }, stored: FeedImageCache.isStored) }
        }
        FeedImageCache.clearMemory()
        #expect(weakImage == nil)                     // posts が のこって いても 絵は 消える
        #expect(posts.first?.photos.first?.imageKey == key)
    }

    @Test("出す 絵の えらび方:自分の 絵 → 同じ キーの にぎった 絵 → メモリ")
    func readerResolve() {
        let mine = UIImage()
        let other = UIImage()
        let own = YesterdayV64Input.Photo(id: "x", image: mine, time: "")
        #expect(FeedPhotoReaderV25<EmptyView>.resolve(own, held: .init(key: "p-x", image: other)) === mine)
        let keyed = YesterdayV64Input.Photo(id: "y", image: nil, time: "", imageKey: "p-s25-none-\(UUID().uuidString)")
        #expect(FeedPhotoReaderV25<EmptyView>.resolve(keyed, held: .init(key: "p-other", image: other)) == nil)   // ちがう キーの 絵は 出さない
        #expect(FeedPhotoReaderV25<EmptyView>.resolve(keyed, held: .init(key: keyed.imageKey!, image: other)) === other)
        #expect(FeedPhotoReaderV25<EmptyView>.resolve(nil, held: nil) == nil)
        // ディスクに 来たら 読みなおす
        var ready = keyed; ready.imageReady = true
        #expect(FeedPhotoReaderV25<EmptyView>.taskID(keyed) != FeedPhotoReaderV25<EmptyView>.taskID(ready))
    }

    @Test("組み立ては メモリ だけ ・ 写真は ダウンロード だけ(ひらかない)・ 表示は 部品を 通す")
    func sourceShape() {
        guard let store = Stage25Source.text("CloudKit/FriendFeedStore.swift") else { return }
        #expect(store.contains("image: nil, time: t"))
        #expect(store.contains("FeedImageCache.prefetch(key: k, url: u)"))
        for path in ["Today/V64/FriendsTabV110.swift", "Today/V64/YesterdayV64View.swift", "Today/V134/StoryV134.swift", "Today/V134/HomeV134Cards.swift"] {
            guard let src = Stage25Source.text(path) else { continue }
            #expect(src.contains("FeedPhotoReaderV25(photo:"), "\(path)")
        }
        if let y = Stage25Source.text("Today/V64/YesterdayV64View.swift") { #expect(!y.contains("photo: big.image")) }
        if let t = Stage25Source.text("Today/V64/FriendsTabV110.swift") { #expect(!t.contains("big?.image")) }
    }
}

// MARK: 2 アイコンの PUT が 失敗したら 次に 送りなおす

@MainActor
struct Stage25AvatarResendTests {
    final class Calls { var patch = 0; var put = 0 }

    @Test("PUT が 失敗:次も 送る(名前 ・ タグの PATCH は くり返さない)")
    func retriesAfterPutFailure() async {
        let c = Calls()
        let jpeg = Data(repeating: 1, count: 1000)
        let r1 = await MeSyncV25.run(name: "A", tags: ["x"], avatarJPEG: jpeg, syncedFor: nil,
                                     patch: { _ in c.patch += 1; return true }, put: { _ in c.put += 1; return false })
        #expect(r1.avatarSent == false)
        #expect(r1.syncedFor == MeSyncV25.profileKey(name: "A", tags: ["x"]))
        // 呼ぶ 側は 印(AvatarSyncMarkV12)を 入れない ので、次も 同じ アイコンが わたされる
        let r2 = await MeSyncV25.run(name: "A", tags: ["x"], avatarJPEG: jpeg, syncedFor: r1.syncedFor,
                                     patch: { _ in c.patch += 1; return true }, put: { _ in c.put += 1; return true })
        #expect(r2.avatarSent)
        #expect(c.patch == 1)
        #expect(c.put == 2)
    }

    @Test("PATCH が 失敗:印を 入れない ・ アイコン なし:PUT しない")
    func patchFailureKeepsMark() async {
        let c = Calls()
        let r = await MeSyncV25.run(name: "B", tags: [], avatarJPEG: nil, syncedFor: "old",
                                    patch: { _ in c.patch += 1; return false }, put: { _ in c.put += 1; return true })
        #expect(r == .init(syncedFor: "old", avatarSent: false))
        #expect(c.put == 0)
        let big = await MeSyncV25.run(name: "B", tags: [], avatarJPEG: Data(count: MeSyncV25.avatarMaxBytes), syncedFor: nil,
                                      patch: { _ in true }, put: { _ in c.put += 1; return true })
        #expect(!big.avatarSent && c.put == 0)
    }

    @Test("アイコンの 印は PUT が 通った あと だけ(FriendFeedStore)")
    func markAfterPut() {
        guard let src = Stage25Source.text("CloudKit/FriendFeedStore.swift"), let f = Stage25Source.text("CloudKit/LattagFriends.swift") else { return }
        #expect(src.contains("if sent, let mark { AvatarSyncMarkV12.remember(mark) }"))
        #expect(f.contains("MeSyncV25.run("))
        #expect(!f.contains("avatarJPEG?.count ?? 0)\""))          // アイコンの 大きさを 名前の 印に 入れない
    }
}

// MARK: 3 prune は MainActor の 外 ・ フォルダは 1回 だけ 作る

struct Stage25PruneTests {
    @Test("7日を すぎた 物だけ 消す")
    func prunesOldFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("s25-prune-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = folder.appendingPathComponent("p-old.jpg"), fresh = folder.appendingPathComponent("p-new.jpg")
        try Data([1]).write(to: old); try Data([2]).write(to: fresh)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-8 * 86_400)], ofItemAtPath: old.path)
        FeedImageCache.prune(in: folder)
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: fresh.path))
    }

    @Test("refresh は prune を 待たずに 裏で ・ dir は static let(file() で 毎回 作らない)")
    func pruneOffMain() {
        guard let src = Stage25Source.text("CloudKit/FriendFeedStore.swift") else { return }
        #expect(src.contains("FeedImageCache.pruneInBackground()"))
        #expect(!src.contains("        FeedImageCache.prune()\n"))
        #expect(src.contains("Task.detached(priority: .utility) { prune() }"))
        #expect(src.contains("static let dir: URL = makeDir()"))
        #expect(!src.contains("static var dir: URL"))
        #expect(FeedImageCache.dir == FeedImageCache.dir)
    }
}
