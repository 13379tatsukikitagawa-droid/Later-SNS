import SwiftUI
import SwiftData
import ImageIO

// v145 D2:「気配」(6×8 の 色)を 撮った 時に 作る・消す・足りない 分を 1回だけ 作る。
// ・端末の 中だけ(LatentStore)。サーバー・CloudKit・SwiftData の スキーマには 入れない
// ・保存先の 名前は 写真の「dedupeKey」(グループごとの 写しを 1つに まとめる キー)を 安全な 文字に した もの

enum LatentKey {
    /// ファイル名に して 安全な 文字だけ(A–Z a–z 0–9 _ -)
    static func sanitize(_ raw: String) -> String {
        String(raw.unicodeScalars.map { ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "-" ? Character($0) : "_" })
    }
    static func of(_ photo: LaterPhoto) -> String { sanitize(photo.dedupeKey) }
}

extension LatentGrid {
    /// 写真の データから(向きを 直して 小さく 読む。大きい 写真を まるごと デコードしない)
    init?(imageData: Data) {
        guard let src = CGImageSourceCreateWithData(imageData as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 240, kCGImageSourceShouldCacheImmediately: true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        self.init(photo: cg)
    }
}

enum LatentService {
    /// 撮った 直後:メインの 外で 作って 保存(失敗しても 撮影は 止めない)
    static func record(imageData: Data, key: String) {
        Task.detached(priority: .utility) {
            guard let grid = LatentGrid(imageData: imageData) else { return }
            try? LatentStore.save(grid, id: key)
        }
    }

    /// すでに 撮ってあって 気配が ない 写真に、端末の 中の 写真から 1回だけ 作る(画面には 出さない)
    @MainActor static func backfill(_ photos: [LaterPhoto]) {
        var seen = Set<String>()
        for p in photos where !p.imageData.isEmpty {
            let key = LatentKey.of(p)
            guard seen.insert(key).inserted, LatentStore.load(id: key) == nil else { continue }
            record(imageData: p.imageData, key: key)
        }
    }

    /// v148 S4:きのう・きょうの 写真で 気配が ない 物に、起動の たびに 1回だけ 作る(画面には 出さない。端末に ない 写真は とばす)
    @MainActor static func backfillRecent(context: ModelContext, now: Date = Date()) {
        let cutoff = now.addingTimeInterval(-40 * 3600)
        var d = FetchDescriptor<LaterPhoto>(predicate: #Predicate { $0.captureDate > cutoff })
        d.fetchLimit = 60
        guard let list = try? context.fetch(d) else { return }
        backfill(list)
    }

    /// 写真が もう ない 気配は 消す(消した・24:00 に 消えた・7日で 消えた)
    @MainActor static func sweep(context: ModelContext) {
        guard let all = try? context.fetch(FetchDescriptor<LaterPhoto>()) else { return }
        LatentStore.sweep(keeping: Set(all.map { LatentKey.of($0) }))
    }
}

extension LatentStore {
    static func sweep(keeping ids: Set<String>) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("latent", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for f in files where f.hasSuffix(".json") && !ids.contains(String(f.dropLast(5))) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(f))
        }
    }
}
