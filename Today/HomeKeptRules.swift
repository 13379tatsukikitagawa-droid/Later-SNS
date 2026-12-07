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
    static let fullMessage = "Friendは \(maxFriends)人まで"

    /// つながれるか(自分・相手の、どちらかが 12人なら、つながれない)
    static func canConnect(myCount: Int, theirCount: Int) -> Bool {
        myCount < maxFriends && theirCount < maxFriends
    }
}

// MARK: - MEScreenV19.swift から のこした 物
enum MEPickStore {
    private static let key = "me.picks.v1"
    /// v47:ON THIS DAY の裏面に出す、その日のタグ(端末だけ)
    private static let tagsKey = "me.picks.tags.v1"
    static let keepDays = 365

    /// dayKey → えらんだ1枚の id
    static var picks: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func pick(day: String) -> String? { picks[day] }

    static func tags(day: String) -> [String] {
        ((UserDefaults.standard.dictionary(forKey: tagsKey) as? [String: [String]]) ?? [:])[day] ?? []
    }

    /// えらぶ(その日の前の★は移る)。画像は小さくして、端末に1年のこす
    static func set(day: String, shotID: String, imageData: Data?, videoURL: URL? = nil, tags: [String] = []) {
        var all = picks
        all[day] = shotID
        picks = all
        var allTags = (UserDefaults.standard.dictionary(forKey: tagsKey) as? [String: [String]]) ?? [:]
        allTags[day] = tags
        UserDefaults.standard.set(allTags, forKey: tagsKey)
        // v20:えらんだのが動画なら、本体の写しも1年のこす(7日の削除とは別の場所)
        try? FileManager.default.removeItem(at: videoFileURL(day: day))
        if let videoURL, FileManager.default.fileExists(atPath: videoURL.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: videoURL, to: videoFileURL(day: day))
        }
        if let imageData, let small = MEImageLoader.downscale(imageData, maxPixel: 720),
           let jpeg = UIImage(cgImage: small).jpegData(compressionQuality: 0.82) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? jpeg.write(to: fileURL(day: day), options: .atomic)
        }
    }

    static func image(day: String) -> UIImage? {
        UIImage(contentsOfFile: fileURL(day: day).path)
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
    }

    /// v143:のこした 1枚を はずす(その 日の 選びと 端末の 写しを 消す)
    static func remove(day: String) {
        var all = picks
        all[day] = nil
        picks = all
        try? FileManager.default.removeItem(at: fileURL(day: day))
        try? FileManager.default.removeItem(at: videoFileURL(day: day))
    }

    /// 1年より前のものを消す
    static func prune(now: Date, calendar: Calendar = .current) {
        guard let limit = calendar.date(byAdding: .day, value: -keepDays, to: now) else { return }
        let limitKey = ExposureDayStore.dayKey(for: limit, calendar: calendar)
        var all = picks
        var allTags = (UserDefaults.standard.dictionary(forKey: tagsKey) as? [String: [String]]) ?? [:]
        for day in all.keys where day < limitKey {
            all[day] = nil
            allTags[day] = nil
            try? FileManager.default.removeItem(at: fileURL(day: day))
            try? FileManager.default.removeItem(at: videoFileURL(day: day))
        }
        picks = all
        UserDefaults.standard.set(allTags, forKey: tagsKey)
    }

    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MEPicks", isDirectory: true)
    }

    private static func fileURL(day: String) -> URL { folder.appendingPathComponent("\(day).jpg") }
    static func videoFileURL(day: String) -> URL { folder.appendingPathComponent("\(day).mp4") }

    /// えらんだ動画の写し(なければ nil)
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
    static let bg = Color(hex: "0A0A0B")
    static let card = Color(hex: "161618")
    static let card2 = Color(hex: "232326")
    static let line = Color(hex: "1E1E21")
    static let weak = Color(hex: "8C8C93")
    static let faint = Color(hex: "55555B")
    /// v42:フジの緑(主役の色。もとは オレンジ #FF6A1A だった場所ぜんぶ)
    static let orange = Color(hex: "24A03C")
    static let paleGreen = Color(hex: "9ED6A5")
    /// 例外:チェキの 日付スタンプ と 7セグの 時刻 だけ(v42で オレンジの まま のこす)
    static let stamp = Color(hex: "E0481A")
    static let star = Color(hex: "FFD60A")

    /// 見出し:英字は Instrument Serif、日本語が 入れば ヒラギノ明朝 W6
    static func title(_ text: String, size: CGFloat) -> Font {
        let japanese = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
        return japanese ? Typo.mincho(size * 0.82) : LTFont.face(.serif, size)
    }

    /// 数字・名前:Instrument Serif イタリック(日本語は 明朝)
    static func italic(_ text: String, size: CGFloat) -> Font {
        let japanese = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
        return japanese ? Typo.mincho(size * 0.8) : LTFont.face(.serifItalic, size)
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

    /// 「Nov 10」(英語の 月。どちらの 言語でも 同じ 形)
    static func dayLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d"
        return f.string(from: date)
    }

    static func weekday(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE"
        return f.string(from: date).uppercased()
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
