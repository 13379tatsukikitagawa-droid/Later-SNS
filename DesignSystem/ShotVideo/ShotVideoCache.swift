import Foundation
import os

/// 段階40:友だちの 動画(サーバーの 署名つき URL)の ディスクの 置き場所。
/// ・Caches/FriendFeed/video(iCloud の バックアップに 入れない ・ 7日で 消す)
/// ・キーは ショットの ID(署名つき URL は 10分で 切れる ため URL では 持たない)
/// ・同じ 1本を 2回 とりに 行かない(とって いる 間は その 結果を 待つ)。同時に とるのは 2本まで
nonisolated enum ShotVideoCache {
    static let downloadLimit = 2
    private static let downloads = AsyncLimiterV12(limit: downloadLimit)
    private static let inflight = OSAllocatedUnfairLock(initialState: [String: Task<URL?, Never>]())

    static let dir: URL = makeDir()
    @discardableResult private static func makeDir() -> URL {
        var d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed/video", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        FeedImageCache.excludeFromBackup(&d)
        return d
    }

    /// ID → ファイル(英数字 と - _ だけ)
    static func file(_ shotID: String) -> URL {
        dir.appendingPathComponent(String(shotID.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }.prefix(80)) + ".mp4")
    }

    /// ディスクに あれば その 場所
    static func cached(_ shotID: String) -> URL? {
        let f = file(shotID)
        return FileManager.default.fileExists(atPath: f.path) ? f : nil
    }

    /// ディスク → ダウンロード。とれなければ nil(ポスターの まま)
    static func fetch(shotID: String, url: URL) async -> URL? {
        if let c = cached(shotID) { return c }
        let task: Task<URL?, Never> = inflight.withLock { map in
            if let t = map[shotID] { return t }
            let t = Task.detached(priority: .userInitiated) { await download(shotID: shotID, url: url) }
            map[shotID] = t
            return t
        }
        let out = await task.value
        inflight.withLock { _ = $0.removeValue(forKey: shotID) }
        return out
    }

    private static func download(shotID: String, url: URL) async -> URL? {
        await downloads.run {
            guard let (tmp, r) = try? await URLSession.shared.download(from: url),
                  let code = (r as? HTTPURLResponse)?.statusCode, code == 200 || code == 206 else { return nil }
            return place(tmp, shotID: shotID)
        }
    }

    /// とった 一時ファイルを 置き場所へ(フォルダが 消されて いたら 作りなおす)。空の ファイルは 置かない
    static func place(_ tmp: URL, shotID: String) -> URL? {
        let size = (try? FileManager.default.attributesOfItem(atPath: tmp.path)[.size] as? Int) ?? 0
        guard size > 0 else { try? FileManager.default.removeItem(at: tmp); return nil }
        let target = file(shotID)
        makeDir()
        try? FileManager.default.removeItem(at: target)
        do { try FileManager.default.moveItem(at: tmp, to: target) } catch { return nil }
        return target
    }

    /// 7日を すぎた 動画を 消す(ファイルを 見て 回る ので メインスレッドでは 呼ばない)
    static func prune(olderThanDays days: Double = ShotVideoRules.cacheDays, in folder: URL = dir, now: Date = Date()) {
        let limit = now.addingTimeInterval(-days * 86_400)
        for u in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, m < limit {
                try? FileManager.default.removeItem(at: u)
            }
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: dir)
        makeDir()
    }
}
