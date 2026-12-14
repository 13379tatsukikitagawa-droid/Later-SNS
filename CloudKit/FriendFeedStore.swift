import UIKit
import SwiftUI
import SwiftData
import os
import ImageIO
import CryptoKit
internal import Combine

// 段階 C:Friend の 写真を Home に 出す(DEBUG の API モードだけ。Release は 何も しない)。
// `GET /v1/feed` の「のせた」を Friend ごとの 投稿に、「まだ」を ぼかしつきの 行に 直して `YesterdayV64Input.Post` に する。
// ・取りなおすのは Home を ひらいた 時・アプリが 前に 出た 時・引っぱって 更新した 時だけ(常時ポーリングは しない)
// ・つながらない 時は 前に 取れた 分を そのまま 出す(ディスクに のこす。日が かわったら 使わない)
// ・画像は ID(shot id)で キャッシュ。署名つき URL は 10分で 切れる ため URL では 持たない
// ・0:00〜9:00 の 消灯の 間は 何も 出さない(サーバーが 返さない)

/// F-Z-09:同時に 走らせる 数を しぼる(ダウンロードは 4本まで)。待つ 順は 来た 順
actor AsyncLimiterV12 {
    let limit: Int
    private var running = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []
    /// テスト 用:同時に 走った いちばん 大きな 数
    private(set) var peak = 0

    init(limit: Int) { self.limit = max(1, limit) }

    func run<T: Sendable>(_ work: @Sendable () async -> T) async -> T {
        await acquire()
        let out = await work()
        release()
        return out
    }
    private func acquire() async {
        if running < limit { running += 1; peak = max(peak, running); return }
        await withCheckedContinuation { waiting.append($0) }      // release が 席を そのまま わたす(running は 減らさない)
        peak = max(peak, running)
    }
    private func release() {
        if waiting.isEmpty { running -= 1 } else { waiting.removeFirst().resume() }
    }
}

/// F-Z-09:友だちの 写真の キャッシュ。
/// ・表示の 大きさに 縮めて(ImageIO のサムネイル)裏で ひらく(メインスレッドで 読みこみ・展開を しない)
/// ・メモリは 枚数と 大きさ(バイト)の 両方に 上限 ・ ダウンロードは 4本まで
/// ・置き場所は Caches(iCloud の バックアップに 入れない。7日で 消える 写真を のこさない)
/// 段階25:写真(p-)は 投稿(posts)に 持たせない(キー だけ)。表示する 部品(FeedPhotoReaderV25)が 出て いる 間 だけ にぎる。
/// 写真と 小さな 絵(アイコン ・ ぼかし)は べつの 入れ物(大きな 写真が アイコンを 追い出さない)
nonisolated enum FeedImageCache {
    /// メモリの 上限:展開した 大きさ(幅 × 高さ × 4)の 合計(写真 + 小さな 絵)
    static let memoryCostLimit = 48 * 1024 * 1024
    /// そのうち 写真(p-)の 分。のこりは アイコン ・ ぼかし
    static let photoCostLimit = 40 * 1024 * 1024
    static let memoryCountLimit = 80
    static let downloadLimit = 4
    /// 表示の 大きさ(長い 辺の 画素)。写真 = 画面の 幅の チェキ(1440px の 焼いた 写真より 大きく しない)・アイコン = 128pt × 3・ぼかし = 小さく
    static func maxPixel(forKey key: String) -> Int {
        if key.hasPrefix("a-") { return 384 }
        if key.hasPrefix("b-") { return 512 }
        return 1440
    }

    private static let mem: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = memoryCountLimit
        c.totalCostLimit = memoryCostLimit - photoCostLimit
        return c
    }()
    private static let photoMem: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = memoryCountLimit
        c.totalCostLimit = photoCostLimit
        return c
    }()
    private static func cache(for key: String) -> NSCache<NSString, UIImage> { isPhoto(key) ? photoMem : mem }
    static func isPhoto(_ key: String) -> Bool { key.hasPrefix("p-") }
    static var memoryTotalCostLimit: Int { mem.totalCostLimit + photoMem.totalCostLimit }
    static let downloads = AsyncLimiterV12(limit: downloadLimit)

    /// 段階25:ディスクに ある と 分かって いる キー(メインスレッドで ファイルを 見に 行かない ため)
    private static let onDisk = OSAllocatedUnfairLock(initialState: Set<String>())
    /// メモリ か ディスクに ある(= 表示する 側が 裏で 読める)
    static func isStored(_ key: String) -> Bool { memory(key) != nil || onDisk.withLock { $0.contains(key) } }

    /// 写真の 置き場所(Caches/FriendFeed/img・バックアップから 外す 印も つける)。作るのは 1回 だけ
    static let dir: URL = makeDir()
    @discardableResult private static func makeDir() -> URL {
        var d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed/img", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        excludeFromBackup(&d)
        return d
    }
    /// 書く(フォルダが 消されて いたら 1回 だけ 作りなおす)
    private static func write(_ d: Data, _ key: String) -> Bool {
        if (try? d.write(to: file(key), options: .atomic)) != nil { return true }
        makeDir()
        return (try? d.write(to: file(key), options: .atomic)) != nil
    }
    /// 前の 置き場所(Application Support。バックアップに 入って いた)。1回 だけ 消す
    static var legacyDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed/img", isDirectory: true)
    }
    static func removeLegacy() { try? FileManager.default.removeItem(at: legacyDir) }

    static func excludeFromBackup(_ url: inout URL) {
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? url.setResourceValues(v)
    }

    /// キー → ファイル名(英数字だけ)
    private static func file(_ key: String) -> URL { dir.appendingPathComponent(key.filter { $0.isLetter || $0.isNumber || $0 == "-" } + ".jpg") }

    /// 展開した 大きさ(バイト)= NSCache の cost
    static func cost(of image: UIImage) -> Int {
        guard let cg = image.cgImage else { return Int(image.size.width * image.scale * image.size.height * image.scale * 4) }
        return cg.bytesPerRow * cg.height
    }
    private static func remember(_ img: UIImage, _ key: String) {
        cache(for: key).setObject(img, forKey: key as NSString, cost: cost(of: img))
        onDisk.withLock { _ = $0.insert(key) }
    }

    /// メモリに ある 時 だけ(画面を 組み立てる 時に 使う。ディスクは 読まない)
    static func memory(_ key: String) -> UIImage? { cache(for: key).object(forKey: key as NSString) }

    /// 表示の 大きさに 縮めて ひらく(ImageIO。展開も ここで 済ませる)
    static func decode(_ data: Data, maxPixel: Int) -> UIImage? {
        let srcOpts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, srcOpts) else { return nil }
        let opts = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixel] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// メモリ → ディスク(裏で 読んで 縮める)。無ければ nil
    @concurrent static func cached(_ key: String) async -> UIImage? {
        if let m = memory(key) { return m }
        guard let d = try? Data(contentsOf: file(key)), let img = decode(d, maxPixel: maxPixel(forKey: key)) else { return nil }
        remember(img, key)
        return img
    }
    /// メモリ → ディスク → ダウンロード(4本まで)。とれた 元の データは ディスクに、縮めた 絵は メモリに
    @concurrent static func fetch(key: String, url: URL) async -> UIImage? {
        if let c = await cached(key) { return c }
        let got: Data? = await downloads.run {
            guard let (d, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return d
        }
        guard let d = got, let img = decode(d, maxPixel: maxPixel(forKey: key)) else { return nil }
        _ = write(d, key)
        remember(img, key)
        return img
    }
    /// 段階25:写真は ディスクに 置く だけ(ひらかない ・ メモリに 入れない)。ひらくのは 表示する 部品が 出た 時。置けたら true
    @concurrent static func prefetch(key: String, url: URL) async -> Bool {
        if isStored(key) { return true }
        if FileManager.default.fileExists(atPath: file(key).path) { onDisk.withLock { _ = $0.insert(key) }; return true }
        let got: Data? = await downloads.run {
            guard let (d, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return d
        }
        guard let d = got, let src = CGImageSourceCreateWithData(d as CFData, nil), CGImageSourceGetCount(src) > 0, write(d, key) else { return false }
        onDisk.withLock { _ = $0.insert(key) }
        return true
    }
    /// 段階25:元の データを ディスクに 置く(テスト ・ 前に とった 分)。メモリには 入れない
    @concurrent static func store(_ d: Data, key: String) async -> Bool {
        guard write(d, key) else { return false }
        onDisk.withLock { _ = $0.insert(key) }
        return true
    }
    /// ディスクに ある キーを 裏で 調べて 覚える(ひらかない)。見つかった 数
    @concurrent static func markStoredOnDisk(_ keys: [String]) async -> Int {
        let fm = FileManager.default
        let found = keys.filter { fm.fileExists(atPath: file($0).path) }
        onDisk.withLock { $0.formUnion(found) }
        return found.count
    }
    /// 7日を すぎた 画像を 消す(撮影から 7日で 消える 約束)。ファイルを 見て 回るので メインスレッドでは 呼ばない(pruneInBackground)
    static func prune(olderThanDays days: Double = 7, in folder: URL = dir) {
        removeLegacy()
        let limit = Date().addingTimeInterval(-days * 86_400)
        var gone: [String] = []
        for u in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, m < limit, (try? FileManager.default.removeItem(at: u)) != nil {
                gone.append(u.deletingPathExtension().lastPathComponent)
            }
        }
        if !gone.isEmpty { onDisk.withLock { $0.subtract(gone) } }
    }
    /// 段階25:prune を MainActor の 外で(待たない)
    static func pruneInBackground() {
        Task.detached(priority: .utility) { prune() }
        Task.detached(priority: .utility) { ShotVideoCache.prune() }      // 段階40:友だちの 動画も 7日で
    }
    static func clear() {
        mem.removeAllObjects(); photoMem.removeAllObjects(); onDisk.withLock { $0.removeAll() }
        try? FileManager.default.removeItem(at: dir); makeDir(); removeLegacy()
        ShotVideoCache.clear()                       // 段階40:友だちの 動画も
    }
    /// テスト 用:メモリ だけ 空に する(ディスクの 写真は のこす)
    static func clearMemory() { mem.removeAllObjects(); photoMem.removeAllObjects() }
}

/// 段階25:友だちの 写真を 出す 部品。投稿は キー だけ 持つ ので、出て いる 間 だけ ここで 絵を にぎる。
/// 絵が メモリに あれば すぐ、無ければ 裏で ディスクから 読む(メインスレッドで 読まない)。写真が 自分の(image が ある)時は そのまま
struct FeedPhotoReaderV25<Content: View>: View {
    let photo: YesterdayV64Input.Photo?
    @ViewBuilder var content: (UIImage?) -> Content
    @State private var held: Held?

    struct Held { let key: String; let image: UIImage }

    var body: some View {
        content(Self.resolve(photo, held: held))
            .task(id: Self.taskID(photo)) { await load() }
    }

    /// 出す 絵:自分の 絵 → にぎって いる 絵(同じ キー の 時 だけ)→ メモリ。無ければ nil(枠だけ 出る)
    static func resolve(_ photo: YesterdayV64Input.Photo?, held: Held?) -> UIImage? {
        guard let photo else { return nil }
        if let i = photo.image { return i }
        guard let k = photo.imageKey else { return nil }
        if let held, held.key == k { return held.image }
        return FeedImageCache.memory(k)
    }
    /// キー か「ディスクに 来た」が かわったら 読みなおす
    static func taskID(_ photo: YesterdayV64Input.Photo?) -> String { "\(photo?.imageKey ?? "")|\(photo?.imageReady == true)" }

    private func load() async {
        guard let photo, photo.image == nil, let k = photo.imageKey else { held = nil; return }
        if let held, held.key == k { return }
        if let img = await FeedImageCache.cached(k) { held = .init(key: k, image: img) }
    }
}

/// F-Z-09:自分の アイコンを サーバーへ 送った 印(アカウント + 元の 写真の SHA-256)。同じ なら 縮めも 送りも しない。
/// 印は UserDefaults に のこす(起動の たびに 送りなおさない)。アカウントが かわれば 印も かわる
nonisolated enum AvatarSyncMarkV12 {
    static let defaultsKey = "lattag.avatarSentMark"
    static func mark(account: String, imageData: Data) -> String {
        "\(account)|" + SHA256.hash(data: imageData).map { String(format: "%02x", $0) }.joined()
    }
    static func needsUpload(_ mark: String, defaults: UserDefaults = .standard) -> Bool { defaults.string(forKey: defaultsKey) != mark }
    static func remember(_ mark: String, defaults: UserDefaults = .standard) { defaults.set(mark, forKey: defaultsKey) }
    /// いま の アカウント(DEBUG の dev ユーザー か Firebase の uid)。段階79:つなぐ 先の サーバーも ふくめる
    /// (dev の Worker に 送った 印の まま 本番に 切りかえると、本番に 1回も 送らない ままに なって いた)
    static var account: String {
        let host = LattagAPI.baseURL?.host ?? ""
        #if DEBUG
        if let dev = LattagAPI.devUID { return "\(host)|\(dev)" }      // devUID は DEBUG だけ(Release で ビルドが 落ちて いた)
        #endif
        return "\(host)|" + (UserDefaults.standard.string(forKey: "firebaseUID") ?? "")
    }
}

/// 段階79:自分の アイコンを サーバーに かならず のせる 仕組み。
/// ・原因だった こと:UIImage.jpegData / ImageIO は 何も わたさなくても 小さな Exif(寸法)を 入れる → サーバーが「Exif つき」で 400 → 1枚も のらず、
///   友だちには いつも 頭文字だった(送れなかった ことも 画面に 出ない)。→ 送る 前に Exif を 取り、大きければ 小さく して 上限に おさめる
/// ・端末の 印(AvatarSyncMarkV12)だけを 信じない:ときどき GET /v1/me で サーバーの 絵の 有無と 元の 印(avatarSrc)を 見て、無い ・ ちがえば 送りなおす
/// ・運営が 消した(avatarCleared)絵は、同じ 絵を 自動では 送りなおさない(新しい 絵に かえた 時は 送る)
nonisolated enum AvatarSyncS79 {
    /// サーバーの 様子を 見に 行く 間(同じ 絵 ・ 同じ アカウントの 間)
    static let checkInterval: TimeInterval = 600
    /// 送る 形:長い 辺(px)と 品質を 順に ためす(上限 `maxBytes` に 入る まで)
    static let steps: [(px: Int, q: Double)] = [(512, 0.8), (512, 0.65), (384, 0.65), (320, 0.55), (256, 0.5)]
    /// 送る 上限(MeSyncV25.avatarMaxBytes と 同じ ・ それ 以上は MeSyncV25 が 送らない)
    static let maxBytes = 200_000

    /// 元の 写真の 印(SHA-256 の 頭 32字 ・ 16進)。サーバーは R2 の キーに 入れて GET /v1/me で 返す
    static func src(_ imageData: Data) -> String {
        String(SHA256.hash(data: imageData).map { String(format: "%02x", $0) }.joined().prefix(32))
    }

    /// 送る JPEG:向きを ピクセルに 入れ、Exif ・ XMP ・ IPTC なし、`maxBytes` 未満。作れなければ nil
    static func uploadJPEG(_ data: Data, maxBytes: Int = AvatarSyncS79.maxBytes) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        for s in steps {
            let opts = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: s.px] as CFDictionary
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts) else { return nil }
            let out = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: s.q] as CFDictionary)
            guard CGImageDestinationFinalize(dest) else { return nil }
            let jpeg = ShotImagePrep.stripMetadata(out as Data)
            if jpeg.count < maxBytes, !ShotImagePrep.hasExif(jpeg) { return jpeg }
        }
        return nil
    }

    /// サーバーの 自分の アイコン(GET /v1/me の 一部)
    struct Server: Equatable { var hasAvatar: Bool; var src: String?; var cleared: Bool }
    static func server(from data: Data) -> Server? {
        struct R: Decodable { let avatarUrl: String?; let avatarSrc: String?; let avatarCleared: Bool? }
        guard let r = try? JSONDecoder().decode(R.self, from: data) else { return nil }
        return .init(hasAvatar: r.avatarUrl != nil, src: r.avatarSrc, cleared: r.avatarCleared ?? false)
    }

    /// 送るか。local = 端末の 絵の 印(無い = 送らない)・ server = サーバーの 様子(見て いない ・ 読めない = nil)・ markSaysSent = この 絵を この アカウントで 送れた 印が ある
    static func needsUpload(local: String?, server: Server?, markSaysSent: Bool) -> Bool {
        guard let local else { return false }
        guard let server else { return !markSaysSent }                       // サーバーを 見て いない 時は 前の 印 どおり
        if let s = server.src { return s != local }                         // 印が ある:ちがう 絵なら 送る
        if server.hasAvatar { return !markSaysSent }                        // 印の ない 古い 絵:前の 印 どおり
        if server.cleared && markSaysSent { return false }                  // 運営が 消した 同じ 絵は 送りなおさない
        return true                                                         // サーバーに 絵が 無い → 送る
    }

    /// サーバーを 見に 行く 時か(同じ 印は checkInterval に 1回)。見に 行くと 決めたら 時刻を 入れる
    private static let checked = OSAllocatedUnfairLock(initialState: [String: Date]())
    static func due(_ key: String, now: Date = Date()) -> Bool {
        checked.withLock { m in
            if let t = m[key], now.timeIntervalSince(t) < checkInterval { return false }
            m[key] = now; return true
        }
    }
    static func forget(_ key: String) { checked.withLock { _ = $0.removeValue(forKey: key) } }

    static func log(_ s: String) { print("[AvatarSync] \(s)") }
}

/// サーバーの feed の 形(必要な 所だけ)
nonisolated struct FeedDTO: Codable, Sendable {
    struct Owner: Codable, Sendable { let uid: String; let handle: String?; let name: String?; let avatarUrl: String? }
    struct Posted: Codable, Sendable { let id: String; let owner: Owner?; let url: String?; let takenAt: String?; let postedAt: String?; let tags: [String]?; let place: String?
        /// 段階40:動画(video_contract)。古い サーバーは 送らない → nil = 写真 として 出す
        var kind: String? = nil; var durationMs: Int? = nil; var videoUrl: String? = nil
        /// 段階70:撮った 時に えらんだ 1曲(サーバーの song ・ 無ければ nil)
        var song: Song? = nil
        /// 段階91:コメントの 数(古い サーバーは 送らない)
        var comments: Int? = nil
        /// S118M:その 人の その 日の First Take(いちばん 早い 1枚)の 時 だけ true(古い サーバーは 送らない)
        var firstTake: Bool? = nil
        /// 段階98:撮る 時の ひとこと(無い 時 ・ 古い サーバーは キーごと 来ない)
        var caption: String? = nil
        /// 段階109:デコ(ある 時 だけ 来る ・ 古い サーバーは 送らない)
        var decos: [PostDecoWireS109]? = nil
        /// S118L:お題の 日 ・ Sync(自分の 1枚の id と 時刻)。無い 時 ・ 古い サーバーは キーごと 来ない
        var promptKey: String? = nil; var syncWith: String? = nil; var syncAt: String? = nil }
    struct Song: Codable, Sendable { let id: String?; let title: String?; let artist: String? }
    /// まだ のせて いない 友だち:写真は ぼかし(32px 以下)だけ。段階86:撮った 時刻 ・ タグ ・ 場所 ・ 曲は 見せる(古い サーバーは 送らない → nil)
    struct Pending: Codable, Sendable { let id: String; let owner: Owner?; let blurUrl: String?; let place: String?
        /// 段階40:動画か(videoUrl は ぼかしの 間 いつも null ・ 古い サーバーは 送らない)
        var kind: String? = nil; var durationMs: Int? = nil; var videoUrl: String? = nil
        var takenAt: String? = nil; var tags: [String]? = nil; var song: Song? = nil
        /// 段階98:ひとこと(タグ ・ 曲と 同じく ひらく 前から 見せる)
        var caption: String? = nil
        /// S118M:First Take の 印(古い サーバーは 送らない)
        var firstTake: Bool? = nil }
    var lights_off: Bool?
    var posted: [Posted]?
    var pending: [Pending]?
    /// 段階47:フォロー中で 友だちで ない 公開垢の 公開の 写真(1人 以上 フォロー して いる 時 だけ 来る ・ place は いつも null)。
    /// posted には まぜない(古い アプリは この キーを 知らない ので 友だちの 写真と して 出さない)
    var followed: [Posted]? = nil
    var followedNext: String? = nil
    /// 段階95:友だちの 予告(写真は 32px の ぼかし だけ ・ 無い 時は キーごと 来ない)と 自分の 予告(無ければ 来ない)
    struct Teaser: Codable, Sendable { let id: String; let owner: Owner?; let kind: String?; let takenAt: String?; let opensAt: String?; let blurUrl: String?
        var tags: [String]? = nil; var place: String? = nil }
    struct MyTeaser: Codable, Sendable { let shotId: String; var clientShotId: String? = nil; var kind: String? = nil; var opensAt: String? = nil }
    var teasers: [Teaser]? = nil
    var myTeaser: MyTeaser? = nil
}

nonisolated enum FeedBuilder {
    private static func jst(_ iso: String?) -> (Date?, String) {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let g = ISO8601DateFormatter()
        guard let iso, let d = f.date(from: iso) ?? g.date(from: iso) else { return (nil, "") }
        return (d, LTCopy.clock(d, timeZone: TimeZone(identifier: "Asia/Tokyo") ?? .current))      // 段階54:時刻は H:mm(12時間制の 端末でも)
    }
    static func avatarKey(_ o: FeedDTO.Owner) -> String? {
        guard let u = o.avatarUrl, let path = URL(string: u)?.path else { return nil }
        return "a-\(o.uid)-\(String(path.utf8.reduce(5381 as UInt64) { ($0 << 5) &+ $0 &+ UInt64($1) }, radix: 36))"
    }
    /// 段階70:サーバーの 1曲 → 表示用の MusicPick(題が 無ければ nil)
    static func music(_ s: FeedDTO.Song?) -> MusicPick? {
        guard let s, let title = s.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
        return MusicPick(title: title, artist: s.artist ?? "", artworkURL: nil, link: nil, service: .apple, songID: s.id)
    }
    static func photoKey(_ id: String) -> String { "p-\(id)" }
    static func blurKey(_ id: String) -> String { "b-\(id)" }

    /// のせた 人は 1人 = 1つの 投稿(新しい 順に 3枚まで)。のせた 人は「まだ」から 外す。「まだ」は ぼかしだけ(撮った 時刻は 持たない)
    /// 段階25:写真は 絵を 入れず キー だけ(`imageKey`)。`stored` = ディスク か メモリに ある(表示する 側が 読みに 行く 合図)。アイコン ・ ぼかしは 小さいので 絵で
    static func posts(from f: FeedDTO, image: (String) -> UIImage?, stored: (String) -> Bool = { _ in false }) -> [YesterdayV64Input.Post] {
        var out: [YesterdayV64Input.Post] = []
        var order: [String] = []
        var byOwner: [String: [FeedDTO.Posted]] = [:]
        for p in f.posted ?? [] { guard let o = p.owner else { continue }; if byOwner[o.uid] == nil { order.append(o.uid) }; byOwner[o.uid, default: []].append(p) }
        for uid in order {
            let list = (byOwner[uid] ?? []).sorted { (jst($0.takenAt).0 ?? .distantPast) > (jst($1.takenAt).0 ?? .distantPast) }
            guard let o = list.first?.owner else { continue }
            let photos = list.prefix(3).map { s -> YesterdayV64Input.Photo in
                let (d, t) = jst(s.takenAt)
                let key = photoKey(s.id)
                return .init(id: s.id, image: nil, time: t, tag: s.tags?.first, music: music(s.song), captured: d, opened: true, imageKey: key, imageReady: stored(key),
                             video: ShotVideoSource.server(shotID: s.id, kind: s.kind, durationMs: s.durationMs, videoUrl: s.videoUrl),     // 段階40:full は ポスター
                             place: s.place.flatMap { $0.isEmpty ? nil : $0 },     // 段階70:場所 ・ 音楽も 友だちに 見せる
                             tags: (s.tags ?? []).filter { !$0.isEmpty },     // 段階109:長押しの のぞき見に タグを ぜんぶ
                             commentCount: s.comments ?? 0,   // 段階91
                             caption: FeedCaptionV97.clean(s.caption),     // 段階98
                             decos: (s.decos ?? []).compactMap(DecoRulesS109.deco),     // 段階109
                             promptKey: s.promptKey, syncAt: jst(s.syncAt).0)      // S118L
            }
            // S118M:First Take の 印(のせた 1枚が その 日の 最初の 1枚の 時 だけ)
            let ftIDs = Set(list.filter { $0.firstTake == true }.map(\.id))
            let marked = photos.map { p -> YesterdayV64Input.Photo in var q = p; q.firstTake = ftIDs.contains(p.id); return q }
            out.append(.init(id: uid, name: o.name ?? "Friend", avatar: avatarKey(o).flatMap(image), place: list.first?.place ?? "", when: String(localized: "昨日"), photos: Array(marked), caption: nil, reactors: [], published: true, friendID: uid))
        }
        // 段階86:まだの 人も 1人 = 1つの カード(新しい 順に 3枚まで)。写真は ぼかし だけ、時刻 ・ タグ ・ 場所 ・ 曲は 見せる
        let posted = Set(order)
        var pendingOrder: [String] = []
        var pendingBy: [String: [FeedDTO.Pending]] = [:]
        for s in f.pending ?? [] {
            guard let o = s.owner, !posted.contains(o.uid) else { continue }
            if pendingBy[o.uid] == nil { pendingOrder.append(o.uid) }
            pendingBy[o.uid, default: []].append(s)
        }
        for uid in pendingOrder {
            let list = (pendingBy[uid] ?? []).sorted { (jst($0.takenAt).0 ?? .distantPast) > (jst($1.takenAt).0 ?? .distantPast) }
            guard let first = list.first, let o = first.owner else { continue }
            var post = YesterdayV64Input.Post(id: o.uid, name: o.name ?? "Friend", avatar: avatarKey(o).flatMap(image), place: first.place ?? "", when: String(localized: "昨日"), photos: [], caption: nil, reactors: [], published: false, friendID: o.uid)
            post.blur = image(blurKey(first.id))
            post.locked = list.prefix(3).map { s in
                let (d, t) = jst(s.takenAt)
                let tags = (s.tags ?? []).filter { !$0.isEmpty }
                var p = YesterdayV64Input.Photo(id: s.id, image: image(blurKey(s.id)), time: t, tag: tags.first, music: music(s.song), captured: d, opened: false,
                                               place: s.place.flatMap { $0.isEmpty ? nil : $0 })
                p.tags = tags
                p.caption = FeedCaptionV97.clean(s.caption)                       // 段階98
                p.firstTake = s.firstTake == true                                 // S118M
                return p
            }
            out.append(post)
        }
        return out
    }

    /// 段階95:友だちの 予告 → 丸 ・ ストーリーの 1枚。ぼかしは フィードの「まだ」と 同じ 置き場(blurKey)
    static func teasers(from f: FeedDTO, image: (String) -> UIImage?) -> [TeaserV175] {
        (f.teasers ?? []).compactMap { t in
            guard let o = t.owner, let taken = jst(t.takenAt).0, let opens = jst(t.opensAt).0 else { return nil }
            return TeaserV175(id: t.id, ownerID: o.uid, name: o.name ?? (o.handle.map { "@\($0)" } ?? "Friend"), avatar: avatarKey(o).flatMap(image),
                              kind: TeaserRulesV175.kind(t.kind), takenAt: taken, opensAt: opens, tags: (t.tags ?? []).filter { !$0.isEmpty },
                              place: t.place.flatMap { $0.isEmpty ? nil : $0 }, plate: image(blurKey(t.id)))
        }
    }

    /// 段階47:フォロー中の 公開の 写真 → 1人 = 1つの 投稿(新しい 順に 3枚まで)。友だち(posted ・ pending に いる 人)は のぞく(重ねない)。
    /// 場所は 出さない(サーバーも null)。写真は キー だけ(友だちの 写真と 同じ キャッシュ)
    static func followedPosts(from f: FeedDTO, image: (String) -> UIImage?, stored: (String) -> Bool = { _ in false }) -> [YesterdayV64Input.Post] {
        let friends = Set((f.posted ?? []).compactMap(\.owner?.uid) + (f.pending ?? []).compactMap(\.owner?.uid))
        var order: [String] = []
        var byOwner: [String: [FeedDTO.Posted]] = [:]
        for p in f.followed ?? [] {
            guard let o = p.owner, !friends.contains(o.uid) else { continue }
            if byOwner[o.uid] == nil { order.append(o.uid) }
            byOwner[o.uid, default: []].append(p)
        }
        return order.compactMap { uid in
            let list = (byOwner[uid] ?? []).sorted { (jst($0.takenAt).0 ?? .distantPast) > (jst($1.takenAt).0 ?? .distantPast) }
            guard let o = list.first?.owner else { return nil }
            let photos = list.prefix(3).map { s -> YesterdayV64Input.Photo in
                let (d, t) = jst(s.takenAt)
                let key = photoKey(s.id)
                return .init(id: s.id, image: nil, time: t, tag: s.tags?.first, music: music(s.song), captured: d, opened: true, imageKey: key, imageReady: stored(key),
                             video: ShotVideoSource.server(shotID: s.id, kind: s.kind, durationMs: s.durationMs, videoUrl: s.videoUrl),
                             caption: FeedCaptionV97.clean(s.caption))     // 段階98
            }
            var post = YesterdayV64Input.Post(id: "f-\(uid)", name: o.name ?? (o.handle.map { "@\($0)" } ?? ""), avatar: avatarKey(o).flatMap(image), place: "", when: String(localized: "昨日"),
                                              photos: Array(photos), caption: nil, reactors: [], published: true, friendID: uid)
            post.followed = true
            return post
        }
    }
}

@MainActor
final class FriendFeedStore: ObservableObject {
    static let shared = FriendFeedStore()

    @Published private(set) var posts: [YesterdayV64Input.Post] = []
    /// 段階47:フォロー中の 公開垢の 投稿(友だちの 投稿とは 別)
    @Published private(set) var followedPosts: [YesterdayV64Input.Post] = []
    /// 段階95:友だちの 予告
    @Published private(set) var teasers: [TeaserV175] = []
    @Published private(set) var lightsOff = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var failed = false          // F-G-04:さいごの 読みこみが 失敗(電波なし・5xx・401・時間切れ)。前の 分は のこす
    @Published private(set) var loading = false
    /// 段階55:写真ごとの 取得の 状態(キー = FeedBuilder.photoKey)。失敗 = 取りに 行って とれなかった ・ 取得中 = 1枚 だけ 取りなおして いる
    @Published private(set) var photoFailed: Set<String> = []
    @Published private(set) var photoLoading: Set<String> = []
    private var dto: FeedDTO?
    private var cacheDay: String?
    // Friend の 一覧と 来た 申請(サーバー)。アバター・共通の Friend の 顔を 持つ
    @Published private(set) var roster: RosterCache.Disk?

    private static var cacheURL: URL {
        var d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        FeedImageCache.excludeFromBackup(&d)                     // F-Z-09:友だちの 投稿の 控えも バックアップに 入れない
        return d.appendingPathComponent("feed.json")
    }
    private struct Disk: Codable { var day: String; var savedAt: Date; var feed: FeedDTO }

    init() {
        loadDisk(); if SocialBackend.isAPI { roster = RosterCache.load() }
        if dto != nil || roster != nil { Task { await warmFromDisk() } }      // F-Z-09:ディスクの 画像は 裏で 読んでから 出す
        // F-G-04:電波が もどったら 自動で 取りなおす(見張りは ConnectivityMonitor 1つ)
        NotificationCenter.default.addObserver(forName: ConnectivityMonitor.changed, object: nil, queue: .main) { n in
            guard n.userInfo?["online"] as? Bool ?? false else { return }
            Task { @MainActor in await FriendFeedStore.shared.refresh("電波が戻った") }
        }
    }

    private func loadDisk() {
        guard SocialBackend.isAPI, let d = try? Data(contentsOf: Self.cacheURL), let disk = try? JSONDecoder().decode(Disk.self, from: d),
              disk.day == LattagOpenState.day(of: LattagAPI.now) else { return }          // 日が かわったら 使わない
        dto = disk.feed; cacheDay = disk.day; lastUpdated = disk.savedAt
        rebuild()
    }
    private func saveDisk(_ f: FeedDTO) {
        let day = LattagOpenState.day(of: LattagAPI.now)
        try? JSONEncoder().encode(Disk(day: day, savedAt: Date(), feed: f)).write(to: Self.cacheURL, options: .atomic)
        cacheDay = day
    }
    private func rebuild() {
        guard let dto else { posts = []; followedPosts = []; teasers = []; return }
        // F-Z-09:組み立ては メモリ だけ(ディスクは 裏で 読む)。段階25:写真は キー だけ(絵は 表示する 部品が にぎる)
        posts = FeedBuilder.posts(from: dto, image: { FeedImageCache.memory($0) }, stored: FeedImageCache.isStored)
        followedPosts = FeedBuilder.followedPosts(from: dto, image: { FeedImageCache.memory($0) }, stored: FeedImageCache.isStored)
        teasers = FeedBuilder.teasers(from: dto, image: { FeedImageCache.memory($0) })
    }

    /// F-Z-09:前に とった 画像を ディスクから 裏で 読む(縮めて ひらく)。読めたら 画面を 組みなおす
    private func warmFromDisk() async {
        var keys: [String] = []
        var photoKeys: [String] = []
        if let f = dto {
            for p in (f.posted ?? []) + (f.followed ?? []) { photoKeys.append(FeedBuilder.photoKey(p.id)); if let o = p.owner, let k = FeedBuilder.avatarKey(o) { keys.append(k) } }
            for p in f.pending ?? [] { keys.append(FeedBuilder.blurKey(p.id)); if let o = p.owner, let k = FeedBuilder.avatarKey(o) { keys.append(k) } }
            for t in f.teasers ?? [] { keys.append(FeedBuilder.blurKey(t.id)); if let o = t.owner, let k = FeedBuilder.avatarKey(o) { keys.append(k) } }      // 段階95
        }
        if let r = roster {
            for p in r.friends + r.requests.map(\.person) + r.requests.flatMap(\.mutual) where p.avatarUrl != nil { keys.append(Self.avatarKey(p)) }
        }
        var found = await FeedImageCache.markStoredOnDisk(photoKeys)      // 段階25:写真は ある か だけ 見る(ひらかない)
        for k in Set(keys) where FeedImageCache.memory(k) == nil { if await FeedImageCache.cached(k) != nil { found += 1 } }
        guard found > 0 else { return }
        rebuild(); objectWillChange.send()
    }

    /// ログアウト・退会:持って いる Friend の 投稿・一覧を 空に する
    func reset() { dto = nil; posts = []; followedPosts = []; teasers = []; roster = nil; lightsOff = false; lastUpdated = nil; failed = false; photoFailed = []; photoLoading = []; FriendSuggestStoreS73.shared.reset(); DiscoverStoreS116.shared.reset() }

    /// Home の 組み立ての 入力に 合わせる(API モードの 時は サーバーの 内容で 置きかえる)
    func merged(into base: YesterdayV64Input) -> YesterdayV64Input {
        guard SocialBackend.isAPI else { return base }
        var m = base
        m.posts = posts
        m.followed = followedPosts          // 段階47:人数 ・ 撮った 人数には 数えない
        m.teasers = teasers                 // 段階95:予告(人数には 数えない)
        m.friendCount = Self.friendCount(base: base.friendCount, posts: posts.count, rosterFriends: roster?.friends.count)
        m.shotFriends = posts.filter(\.published).count
        if let r = roster {                 // Friend の 一覧・来た 申請(アバター・共通の Friend)
            func img(_ p: RosterCache.Person) -> UIImage? { p.avatarUrl.flatMap { _ in FeedImageCache.memory(Self.avatarKey(p)) } }
            m.friendList = r.friends.map { .init(id: $0.uid, name: $0.name, avatar: img($0)) }
            m.requestItems = r.requests.map { q in .init(id: q.id, name: q.person.name, sub: "@\(q.person.handle)", avatar: img(q.person), mutual: q.mutual.map { .init(id: $0.uid, name: $0.name, avatar: img($0)) }) }
        }
        return m
    }
    /// 段階68:API モードの Friend の 数 = サーバーの 友だち(相互)と 投稿 だけ。Trip ・ グループの メンバーは 友だちに 数えない
    /// (前は CloudKit の グループの 人数と 大きい 方を とって いて、Trip に だれか いる 0人の 人に 0人の Home が 出なかった)。
    /// 一覧を まだ 読めて いない(入れなおした 直後など)間だけ 前の 数え方
    nonisolated static func friendCount(base: Int, posts: Int, rosterFriends: Int?) -> Int {
        guard let rosterFriends else { return max(base, posts) }
        return max(posts, rosterFriends)
    }

    static func avatarKey(_ p: RosterCache.Person) -> String {
        let path = p.avatarUrl.flatMap { URL(string: $0)?.path } ?? ""
        return "a-\(p.uid)-\(String(path.utf8.reduce(5381 as UInt64) { ($0 << 5) &+ $0 &+ UInt64($1) }, radix: 36))"
    }

    /// サーバーから 取りなおす。失敗(電波なし)でも 前の 分は そのまま
    func refresh(_ why: String) async {
        guard SocialBackend.isAPI, !loading else { return }
        loading = true; defer { loading = false }
        FeedImageCache.pruneInBackground()          // 段階25:ファイルの 走査は MainActor の 外で
        await LattagAPI.ensureMe()
        await syncMeFromProfile()
        await refreshRoster()
        do {
            let started = Date()
            let f: FeedDTO = try await LattagAPI.get("/v1/feed")
            failed = false; lastUpdated = Date()
            if f.lights_off == true { lightsOff = true; dto = nil; posts = []; followedPosts = []; teasers = []; try? FileManager.default.removeItem(at: Self.cacheURL); return }
            TeaserPostStoreV175.shared.reconcile(serverHas: f.myTeaser != nil, serverKind: f.myTeaser?.kind, fetchStartedAt: started)      // 段階95:サーバーが 正
            lightsOff = false
            PostSocialStoreV91.shared.feedRefreshed()
            PostDecoStoreS109.shared.feedRefreshed()           // 段階109:貼った / はがした 分の 重ねも          // 段階91:自分が 書いた / 貼った 分の 重ねは サーバーの 値に もどす
            dto = f; saveDisk(f); rebuild()
            await loadImages(f)
            print("[FriendFeed] \(why):のせた \(f.posted?.count ?? 0) ・ まだ \(f.pending?.count ?? 0) → 投稿 \(posts.count)")
        } catch {
            failed = true
            print("[FriendFeed] \(why):取れなかった(前の 分を 出す) \((error as? LattagAPI.Failure).map { "\($0.status) \($0.code)" } ?? error.localizedDescription)")
        }
    }

    private var syncingMe = false
    /// 段階79:アイコンを かえた ・ 登録が すんだ 時に すぐ そろえる(Home の 取りなおしを 待たない)。サーバーの 様子も 見なおす
    func syncMyAvatarNow() async {
        guard SocialBackend.isAPI else { return }
        await LattagAPI.ensureMe()
        await syncMeFromProfile(forceCheck: true)
    }

    /// 自分の 名前・タグ・アイコンを サーバーに そろえる(Friend に 見える 名前と アバター)
    /// 段階79:アイコンは 端末の 印だけで なく サーバーの 様子(GET /v1/me の avatarUrl ・ avatarSrc ・ avatarCleared)を 10分に 1回 見て、無い ・ ちがえば 送る
    private func syncMeFromProfile(forceCheck: Bool = false) async {
        guard !syncingMe else { return }
        syncingMe = true; defer { syncingMe = false }
        let ctx = LaterApp.sharedModelContainer.mainContext
        guard let p = UserProfile.current(from: (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? []) else { return }
        let data = p.profileImageData
        let mark = data.map { AvatarSyncMarkV12.mark(account: AvatarSyncMarkV12.account, imageData: $0) }
        let src = data.map(AvatarSyncS79.src)
        var server: AvatarSyncS79.Server?
        if let mark {
            if forceCheck { AvatarSyncS79.forget(mark) }
            if AvatarSyncS79.due(mark), let d = try? await LattagAPI.call("GET", "/v1/me") { server = AvatarSyncS79.server(from: d) }
        }
        var jpeg: Data?
        if let data, AvatarSyncS79.needsUpload(local: src, server: server, markSaysSent: mark.map { !AvatarSyncMarkV12.needsUpload($0) } ?? false) {
            jpeg = await Self.avatarJPEG(data)
            if jpeg == nil { AvatarSyncS79.log("アイコンを送る形にできなかった") }
        }
        let sent = await LattagFriends.syncMe(name: p.name, tags: p.selfTags, avatarJPEG: jpeg, avatarSrc: src)
        if sent, let mark { AvatarSyncMarkV12.remember(mark); AvatarSyncS79.log("アイコンをのせた") }
        else if jpeg != nil, let mark { AvatarSyncS79.forget(mark) }      // 送れなかった:次の 取りなおしで もう一度 見る
    }

    /// アイコンを 送る JPEG に(裏で)。段階79:Exif なし ・ 上限 未満(AvatarSyncS79.uploadJPEG)
    @concurrent nonisolated static func avatarJPEG(_ data: Data) async -> Data? {
        AvatarSyncS79.uploadJPEG(data)
    }

    /// Friend の 一覧と 来た 申請を 取る(つながらない 時は 前の 控え)
    func refreshRoster(announce: Bool = true) async {
        guard let friends = await LattagFriends.friends() else { return }
        // v165:あたらしい Friend(招待リンク・承認)を 1回だけ「〇〇と友だちになりました」で 知らせる(はじめての 取得は 控えるだけ)
        if !FriendAnnounceStoreV165.update(friends: friends.map { ($0.uid, $0.name) }, announce: announce).isEmpty {
            NotificationCenter.default.post(name: .lattagFriendAnnounce, object: nil)
        }
        // F-G-04:申請を 読めなかった 時は 空で 上書きせず、前に 読めた 分を のこす
        let reqs = await LattagFriends.incoming()
        let disk = RosterCache.disk(friends: friends, requests: reqs, previous: roster)
        let changed = roster != disk
        roster = disk; RosterCache.save(disk)
        if changed { NotificationCenter.default.post(name: .lattagFriendsChanged, object: nil) }
        let friendIDs = Set(friends.map(\.uid))
        Task { await FriendSuggestStoreS73.shared.refresh(friends: friendIDs) }      // 知り合いかも(友だちが かわったら すぐ ・ それ以外は 10分に 1回)
        var jobs: [(String, URL)] = []
        var people = disk.friends + disk.requests.map(\.person) + disk.requests.flatMap(\.mutual)
        people = people.filter { $0.avatarUrl != nil }
        for p in people { if let u = p.avatarUrl.flatMap(URL.init(string:)) { jobs.append((Self.avatarKey(p), u)) } }
        let todo = jobs.filter { FeedImageCache.memory($0.0) == nil }       // ディスクに ある 分は fetch が 裏で 読む
        if !todo.isEmpty {
            await withTaskGroup(of: Void.self) { g in for (k, u) in todo { g.addTask { _ = await FeedImageCache.fetch(key: k, url: u) } } }
            roster = disk          // 画像が 入った ので 画面を 更新
            objectWillChange.send()
        }
    }

    /// 足りない 画像を 取る。取れた ぶんから 順に 反映
    private func loadImages(_ f: FeedDTO) async {
        var jobs: [(String, URL)] = []
        for p in (f.posted ?? []) + (f.followed ?? []) {          // 段階47:フォロー中の 写真も 同じ 置き場(7日で 消える)
            if let u = p.url.flatMap(URL.init(string:)) { jobs.append((FeedBuilder.photoKey(p.id), u)) }      // 写真は ディスクに 置く だけ(prefetch)
            if let o = p.owner, let k = FeedBuilder.avatarKey(o), let u = o.avatarUrl.flatMap(URL.init(string:)) { jobs.append((k, u)) }
        }
        for p in f.pending ?? [] {
            if let u = p.blurUrl.flatMap(URL.init(string:)) { jobs.append((FeedBuilder.blurKey(p.id), u)) }
            if let o = p.owner, let k = FeedBuilder.avatarKey(o), let u = o.avatarUrl.flatMap(URL.init(string:)) { jobs.append((k, u)) }
        }
        for t in f.teasers ?? [] {                                  // 段階95:予告の ぼかし(32px)・ アイコン
            if let u = t.blurUrl.flatMap(URL.init(string:)) { jobs.append((FeedBuilder.blurKey(t.id), u)) }
            if let o = t.owner, let k = FeedBuilder.avatarKey(o), let u = o.avatarUrl.flatMap(URL.init(string:)) { jobs.append((k, u)) }
        }
        // 写真:ディスクに ある 分は 表示する 側が 裏で 読む ・ アイコン ・ ぼかし:メモリに 無ければ fetch(ディスクに ある 分は 裏で 読む)
        let todo = jobs.filter { FeedImageCache.isPhoto($0.0) ? !FeedImageCache.isStored($0.0) : FeedImageCache.memory($0.0) == nil }
        // 段階55:URL の ない 写真は 取りに 行けない(失敗と して 見せる ・［もう一度］で フィードごと 取りなおす)
        let noURL = Set(((f.posted ?? []) + (f.followed ?? [])).filter { $0.url.flatMap(URL.init(string:)) == nil }.map { FeedBuilder.photoKey($0.id) })
        photoFailed = photoFailed.subtracting(todo.map(\.0)).union(noURL.filter { !FeedImageCache.isStored($0) })
        guard !todo.isEmpty else { return }
        await withTaskGroup(of: (String, Bool).self) { g in
            for (k, u) in todo {
                if FeedImageCache.isPhoto(k) { g.addTask { (k, await FeedImageCache.prefetch(key: k, url: u)) } }
                else { g.addTask { (k, await FeedImageCache.fetch(key: k, url: u) != nil) } }
            }
            var n = 0
            for await (k, ok) in g {
                n += 1
                let failedPhoto = FeedImageCache.isPhoto(k) && !ok, redraw = n % 3 == 0 || n == todo.count
                await MainActor.run {
                    if failedPhoto { self.photoFailed.insert(k) }        // とれなかった 写真(読みこみが 終わったら［もう一度］)
                    if redraw { self.rebuild() }
                }
            }
        }
        rebuild()
    }

    /// 段階55:写真 1枚の［もう一度］。フィードを 取って いる 間は その 取得が 答えを 出す(ぐるぐるの まま)。
    /// フィードが 読めて いない ・ URL を 知らない 写真は フィードごと 取りなおす。それ 以外は その 1枚 だけ 取りなおす
    func retryPhoto(_ key: String) async {
        guard SocialBackend.isAPI, !loading, !photoLoading.contains(key) else { return }
        let url = ((dto?.posted ?? []) + (dto?.followed ?? [])).first { FeedBuilder.photoKey($0.id) == key }?.url.flatMap(URL.init(string:))
        guard let url, !failed else { photoFailed.remove(key); await refresh("写真をもう一度"); return }
        photoFailed.remove(key); photoLoading.insert(key)
        let ok = await FeedImageCache.prefetch(key: key, url: url)
        photoLoading.remove(key)
        if ok { rebuild() } else { photoFailed.insert(key) }
    }
}
