import ImageIO
import SwiftData
import SwiftUI
import UIKit

/// F-Z-20 の のこり:古い Home(HomeV22 ・ HomeV5Group ・ MEScreenV19 ・ HomeDarkroom)の 画面は 消し、今の 画面が 使う きまり だけを ここへ 移した。

// MARK: - HomeV22.swift から のこした 物
/// 初回(アプリを入れた日から、はじめての 9:00 まで)。端末に保存する
enum HomeFirstDay {
    private static let key = "home.firstOpenedAt"

    static func firstOpenedAt(now: Date = Date(), defaults: UserDefaults = .standard) -> Date {
        if let date = defaults.object(forKey: key) as? Date { return date }
        defaults.set(now, forKey: key)
        return now
    }

    /// はじめての 9:00 が まだ来ていない
    static func isInitial(now: Date = Date(), calendar: Calendar = .current, defaults: UserDefaults = .standard) -> Bool {
        let first = firstOpenedAt(now: now, defaults: defaults)
        return now < PhotoDevelop.developDate(takenAt: first, calendar: calendar)
    }
}

// まんなかに「いま いちばんの こと」を 1つ。ほかは まわりの 4つの ステッカーに。
// 見た目と 行き先だけ。保存・解禁・投稿・グループ・招待の 処理は 今の まま(ChicHomeView が つなぐ)。

// MARK: - HomeV5Group.swift から のこした 物
/// 黒地に巨大な「ME」+ フィルム3枚がふわふわ浮く。タップで ME 画面(円形に広がる)。
/// ME 画面が広がりはじめる位置(最後に押した ME カードの中心。nil ならアバターのあたり)
@MainActor
enum MERevealOrigin {
    static var point: CGPoint?
}

enum FriendRules {
    /// 友達の上限(v14 確定)
    static let maxFriends = 12
    static let fullMessage = String(localized: "友達は\(maxFriends)人まで")

    /// つながれるか(自分・相手の、どちらかが 12人なら、つながれない)
    static func canConnect(myCount: Int, theirCount: Int) -> Bool {
        myCount < maxFriends && theirCount < maxFriends
    }
}

// MARK: - MEScreenV19.swift から のこした 物
/// 前の 版で「1年のこす」に した 1枚の 写し(720px ・ 端末)。S104:のこす 機能は なくした。
/// 写しは 期限なしで ずっと のこし、Memories に 出す(消すのは 本人が「消す」を 押した 時 だけ)。新しく 書くのは 引っこし(LegacyKeptImport)だけ
enum MEPickStore {
    private static let key = "me.picks.v1"
    /// v47:ON THIS DAY の裏面に出す、その日のタグ(端末だけ)
    private static let tagsKey = "me.picks.tags.v1"

    /// dayKey → のこした 1枚の id
    static var picks: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func pick(day: String) -> String? { picks[day] }

    static func tags(day: String) -> [String] {
        ((UserDefaults.standard.dictionary(forKey: tagsKey) as? [String: [String]]) ?? [:])[day] ?? []
    }

    /// 写しの JPEG(ビューアが main の 外で 縮める)
    static func imageData(day: String) -> Data? { try? Data(contentsOf: fileURL(day: day)) }

    static func image(day: String) -> UIImage? {
        UIImage(contentsOfFile: fileURL(day: day).path)
    }

    /// 段階68:プロフィールの マスに 出す 小さな 1枚(300px)。前は 画面を 組みなおす たびに 全部の マスが
    /// ディスクから 読みなおして いた(同期の たびに 何十回)。1回 読んだ 物と「無い」日は おぼえ、書く ・ 消す 時に わすれる
    /// (この 写しを 書く ・ 消すのは この enum の 中 だけ)
    static func thumbnail(day: String) -> UIImage? {
        if let hit = thumbCache.object(forKey: day as NSString) { return hit }
        if missingDays.contains(day) { return nil }
        guard let data = try? Data(contentsOf: fileURL(day: day)) else { missingDays.insert(day); return nil }
        guard let cg = MEImageLoader.downscale(data, maxPixel: 300) else { return nil }
        let img = UIImage(cgImage: cg)
        thumbCache.setObject(img, forKey: day as NSString, cost: cg.width * cg.height * 4)
        return img
    }
    private static let thumbCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 32 * 1024 * 1024
        return c
    }()
    private static var missingDays: Set<String> = []
    private static func forgetImage(day: String) {
        thumbCache.removeObject(forKey: day as NSString)
        missingDays.remove(day)
    }

    /// 写しが あるか(画像を 読まない ・ 軽い)
    static func hasImage(day: String) -> Bool { FileManager.default.fileExists(atPath: fileURL(day: day).path) }

    /// 720px に 縮めた JPEG(main の 外でも 呼べる)
    nonisolated static func smallJPEG(_ data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 720, kCGImageSourceCreateThumbnailWithTransform: true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg).jpegData(compressionQuality: 0.82)
    }

    /// F-E-06:サーバーから 戻した 1枚(もう 縮めた JPEG)を 置く。書くのは 辞書と ファイル だけ
    static func setPrepared(day: String, shotID: String, jpeg: Data, tags: [String]) {
        var all = picks; all[day] = shotID; picks = all
        var allTags = (UserDefaults.standard.dictionary(forKey: tagsKey) as? [String: [String]]) ?? [:]
        allTags[day] = tags
        UserDefaults.standard.set(allTags, forKey: tagsKey)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? jpeg.write(to: fileURL(day: day), options: .atomic)
        forgetImage(day: day)
    }

    /// 本人が 消した(その 日の 記録と 端末の 写しを 消す)
    static func remove(day: String) {
        var all = picks
        all[day] = nil
        picks = all
        try? FileManager.default.removeItem(at: fileURL(day: day))
        try? FileManager.default.removeItem(at: videoFileURL(day: day))
        forgetImage(day: day)
    }

    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MEPicks", isDirectory: true)
    }

    private static func fileURL(day: String) -> URL { folder.appendingPathComponent("\(day).jpg") }
    static func videoFileURL(day: String) -> URL { folder.appendingPathComponent("\(day).mp4") }

    /// のこした 動画の 写し(なければ nil)
    static func video(day: String) -> URL? {
        let u = videoFileURL(day: day)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
}

/// 写真を小さくして読む(チェキ1枚ぶん)
enum MEImageLoader {
    private static let cache = NSCache<NSString, UIImage>()

    static func downscale(_ data: Data, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func cached(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }

    static func load(key: String, data: Data) async -> UIImage? {
        if let hit = cached(key) { return hit }
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            downscale(data, maxPixel: 420).map { UIImage(cgImage: $0) }
        }.value
        if let image { cache.setObject(image, forKey: key as NSString) }
        return image
    }
}

// MARK: - HomeDarkroom.swift から のこした 物
enum Darkroom {
    // 段階60:色(bg ・ card ・ weak ・ stamp …)と 禁止の 緑(orange ・ paleGreen)は 使う 所が なくなったので 消した。色は LTColor

    /// 見出し:S118T2 英字も 日本語も システムの 太字(セリフ ・ 明朝 なし)
    static func title(_ text: String, size: CGFloat) -> Font {
        let japanese = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
        return japanese ? LTText.heading(size * 0.82).font : LTFont.fixed(size, weight: .bold)
    }

    /// ラベル(大文字・字間 広め)
    static func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .monospaced) }

    /// タグの ステッカーの 色(名前から)
    static func stickerColors(_ tag: String) -> (Color, Color) {
        let table: [(String, String)] = [("EE5E9C", "FFFFFF"), ("C8F25A", "111111"), ("9ED8FF", "111111"), ("FFD60A", "111111"), ("9B8CFF", "FFFFFF")]
        let hash = tag.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        let pair = table[hash % table.count]
        return (Color(hex: pair.0), Color(hex: pair.1))
    }

    /// 「09:12」
    static func time(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// 「15h 24m」
    static func span(_ seconds: TimeInterval) -> String {
        let m = max(0, Int(seconds / 60))
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}

// iOS 26 未満は ultraThinMaterial + 上のふちに 白い線で 代用
