import UIKit
import SwiftData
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
nonisolated enum FeedImageCache {
    /// メモリの 上限:展開した 大きさ(幅 × 高さ × 4)の 合計
    static let memoryCostLimit = 48 * 1024 * 1024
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
        c.totalCostLimit = memoryCostLimit
        return c
    }()
    static var memoryTotalCostLimit: Int { mem.totalCostLimit }
    static let downloads = AsyncLimiterV12(limit: downloadLimit)

    /// 写真の 置き場所(Caches/FriendFeed/img・バックアップから 外す 印も つける)
    static var dir: URL {
        var d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed/img", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        excludeFromBackup(&d)
        return d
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
    private static func remember(_ img: UIImage, _ key: String) { mem.setObject(img, forKey: key as NSString, cost: cost(of: img)) }

    /// メモリに ある 時 だけ(画面を 組み立てる 時に 使う。ディスクは 読まない)
    static func memory(_ key: String) -> UIImage? { mem.object(forKey: key as NSString) }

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
        try? d.write(to: file(key), options: .atomic)
        remember(img, key)
        return img
    }
    /// 7日を すぎた 画像を 消す(撮影から 7日で 消える 約束)
    static func prune(olderThanDays days: Double = 7) {
        removeLegacy()
        let limit = Date().addingTimeInterval(-days * 86_400)
        for u in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, m < limit { try? FileManager.default.removeItem(at: u) }
        }
    }
    static func clear() { mem.removeAllObjects(); try? FileManager.default.removeItem(at: dir); removeLegacy() }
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
    /// いま の アカウント(DEBUG の dev ユーザー か Firebase の uid)
    static var account: String { LattagAPI.devUID ?? UserDefaults.standard.string(forKey: "firebaseUID") ?? "" }
}

/// サーバーの feed の 形(必要な 所だけ)
nonisolated struct FeedDTO: Codable, Sendable {
    struct Owner: Codable, Sendable { let uid: String; let handle: String?; let name: String?; let avatarUrl: String? }
    struct Posted: Codable, Sendable { let id: String; let owner: Owner?; let url: String?; let takenAt: String?; let postedAt: String?; let tags: [String]?; let place: String? }
    /// まだ のせて いない 友だち:ぼかしと 場所だけ(F-C-05:タグは サーバーが 送らない)
    struct Pending: Codable, Sendable { let id: String; let owner: Owner?; let blurUrl: String?; let place: String? }
    var lights_off: Bool?
    var posted: [Posted]?
    var pending: [Pending]?
}

nonisolated enum FeedBuilder {
    private static func jst(_ iso: String?) -> (Date?, String) {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let g = ISO8601DateFormatter()
        guard let iso, let d = f.date(from: iso) ?? g.date(from: iso) else { return (nil, "") }
        let t = DateFormatter(); t.dateFormat = "HH:mm"; t.timeZone = TimeZone(identifier: "Asia/Tokyo")
        return (d, t.string(from: d))
    }
    static func avatarKey(_ o: FeedDTO.Owner) -> String? {
        guard let u = o.avatarUrl, let path = URL(string: u)?.path else { return nil }
        return "a-\(o.uid)-\(String(path.utf8.reduce(5381 as UInt64) { ($0 << 5) &+ $0 &+ UInt64($1) }, radix: 36))"
    }
    static func photoKey(_ id: String) -> String { "p-\(id)" }
    static func blurKey(_ id: String) -> String { "b-\(id)" }

    /// のせた 人は 1人 = 1つの 投稿(新しい 順に 3枚まで)。のせた 人は「まだ」から 外す。「まだ」は ぼかしだけ(撮った 時刻は 持たない)
    static func posts(from f: FeedDTO, image: (String) -> UIImage?) -> [YesterdayV64Input.Post] {
        var out: [YesterdayV64Input.Post] = []
        var order: [String] = []
        var byOwner: [String: [FeedDTO.Posted]] = [:]
        for p in f.posted ?? [] { guard let o = p.owner else { continue }; if byOwner[o.uid] == nil { order.append(o.uid) }; byOwner[o.uid, default: []].append(p) }
        for uid in order {
            let list = (byOwner[uid] ?? []).sorted { (jst($0.takenAt).0 ?? .distantPast) > (jst($1.takenAt).0 ?? .distantPast) }
            guard let o = list.first?.owner else { continue }
            let photos = list.prefix(3).map { s -> YesterdayV64Input.Photo in
                let (d, t) = jst(s.takenAt)
                return .init(id: s.id, image: image(photoKey(s.id)), time: t, tag: s.tags?.first, music: nil, captured: d, opened: true)
            }
            out.append(.init(id: uid, name: o.name ?? "Friend", avatar: avatarKey(o).flatMap(image), place: list.first?.place ?? "", when: "きのう", photos: Array(photos), caption: nil, reactors: [], published: true, friendID: uid))
        }
        var seen = Set(order)
        for s in f.pending ?? [] {
            guard let o = s.owner, seen.insert(o.uid).inserted else { continue }
            var post = YesterdayV64Input.Post(id: o.uid, name: o.name ?? "Friend", avatar: avatarKey(o).flatMap(image), place: s.place ?? "", when: "きのう", photos: [], caption: nil, reactors: [], published: false, friendID: o.uid)
            post.blur = image(blurKey(s.id))
            out.append(post)
        }
        return out
    }
}

@MainActor
final class FriendFeedStore: ObservableObject {
    static let shared = FriendFeedStore()

    @Published private(set) var posts: [YesterdayV64Input.Post] = []
    @Published private(set) var lightsOff = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var failed = false          // F-G-04:さいごの 読みこみが 失敗(電波なし・5xx・401・時間切れ)。前の 分は のこす
    @Published private(set) var loading = false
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
            Task { @MainActor in await FriendFeedStore.shared.refresh("電波がもどった") }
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
        guard let dto else { posts = []; return }
        posts = FeedBuilder.posts(from: dto) { FeedImageCache.memory($0) }      // F-Z-09:組み立ては メモリ だけ(ディスクは 裏で 読む)
    }

    /// F-Z-09:前に とった 画像を ディスクから 裏で 読む(縮めて ひらく)。読めたら 画面を 組みなおす
    private func warmFromDisk() async {
        var keys: [String] = []
        if let f = dto {
            for p in f.posted ?? [] { keys.append(FeedBuilder.photoKey(p.id)); if let o = p.owner, let k = FeedBuilder.avatarKey(o) { keys.append(k) } }
            for p in f.pending ?? [] { keys.append(FeedBuilder.blurKey(p.id)); if let o = p.owner, let k = FeedBuilder.avatarKey(o) { keys.append(k) } }
        }
        if let r = roster {
            for p in r.friends + r.requests.map(\.person) + r.requests.flatMap(\.mutual) where p.avatarUrl != nil { keys.append(Self.avatarKey(p)) }
        }
        var found = 0
        for k in Set(keys) where FeedImageCache.memory(k) == nil { if await FeedImageCache.cached(k) != nil { found += 1 } }
        guard found > 0 else { return }
        rebuild(); objectWillChange.send()
    }

    /// ログアウト・退会:持って いる Friend の 投稿・一覧を 空に する
    func reset() { dto = nil; posts = []; roster = nil; lightsOff = false; lastUpdated = nil; failed = false }

    /// Home の 組み立ての 入力に 合わせる(API モードの 時は サーバーの 内容で 置きかえる)
    func merged(into base: YesterdayV64Input) -> YesterdayV64Input {
        guard SocialBackend.isAPI else { return base }
        var m = base
        m.posts = posts
        m.friendCount = max(base.friendCount, posts.count)
        m.shotFriends = posts.filter(\.published).count
        if let r = roster {                 // Friend の 一覧・来た 申請(アバター・共通の Friend)
            func img(_ p: RosterCache.Person) -> UIImage? { p.avatarUrl.flatMap { _ in FeedImageCache.memory(Self.avatarKey(p)) } }
            m.friendList = r.friends.map { .init(id: $0.uid, name: $0.name, avatar: img($0)) }
            m.friendCount = max(m.friendCount, r.friends.count)
            m.requestItems = r.requests.map { q in .init(id: q.id, name: q.person.name, sub: "@\(q.person.handle)", avatar: img(q.person), mutual: q.mutual.map { .init(id: $0.uid, name: $0.name, avatar: img($0)) }) }
        }
        return m
    }
    static func avatarKey(_ p: RosterCache.Person) -> String {
        let path = p.avatarUrl.flatMap { URL(string: $0)?.path } ?? ""
        return "a-\(p.uid)-\(String(path.utf8.reduce(5381 as UInt64) { ($0 << 5) &+ $0 &+ UInt64($1) }, radix: 36))"
    }

    /// サーバーから 取りなおす。失敗(電波なし)でも 前の 分は そのまま
    func refresh(_ why: String) async {
        guard SocialBackend.isAPI, !loading else { return }
        loading = true; defer { loading = false }
        FeedImageCache.prune()
        await LattagAPI.ensureMe()
        await syncMeFromProfile()
        await refreshRoster()
        do {
            let f: FeedDTO = try await LattagAPI.get("/v1/feed")
            failed = false; lastUpdated = Date()
            if f.lights_off == true { lightsOff = true; dto = nil; posts = []; try? FileManager.default.removeItem(at: Self.cacheURL); return }
            lightsOff = false
            dto = f; saveDisk(f); rebuild()
            await loadImages(f)
            print("[FriendFeed] \(why):のせた \(f.posted?.count ?? 0) ・ まだ \(f.pending?.count ?? 0) → 投稿 \(posts.count)")
        } catch {
            failed = true
            print("[FriendFeed] \(why):取れなかった(前の 分を 出す) \((error as? LattagAPI.Failure).map { "\($0.status) \($0.code)" } ?? error.localizedDescription)")
        }
    }

    /// 自分の 名前・タグ・アイコンを サーバーに そろえる(Friend に 見える 名前と アバター)
    private func syncMeFromProfile() async {
        let ctx = LaterApp.sharedModelContainer.mainContext
        guard let p = UserProfile.current(from: (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? []) else { return }
        // F-Z-09:アイコンは 前に 送った 物と ちがう 時だけ 縮めて 送る(送れたら 印を のこす)
        let mark = p.profileImageData.map { AvatarSyncMarkV12.mark(account: AvatarSyncMarkV12.account, imageData: $0) }
        var jpeg: Data?
        if let mark, AvatarSyncMarkV12.needsUpload(mark), let d = p.profileImageData {
            jpeg = await Self.avatarJPEG(d)
        }
        let sent = await LattagFriends.syncMe(name: p.name, tags: p.selfTags, avatarJPEG: jpeg)
        if sent, let mark { AvatarSyncMarkV12.remember(mark) }
    }

    /// アイコンを 長い 辺 512px の JPEG に(裏で)
    @concurrent nonisolated static func avatarJPEG(_ data: Data) async -> Data? {
        FeedImageCache.decode(data, maxPixel: 512)?.jpegData(compressionQuality: 0.8)
    }

    /// Friend の 一覧と 来た 申請を 取る(つながらない 時は 前の 控え)
    func refreshRoster(announce: Bool = true) async {
        func person(_ u: LattagFriends.User) -> RosterCache.Person { .init(uid: u.uid, handle: u.handle, name: u.name, avatarUrl: u.avatarUrl) }
        guard let friends = await LattagFriends.friends() else { return }
        // v165:あたらしい Friend(招待リンク・承認)を 1回だけ「〇〇と友だちになりました」で 知らせる(はじめての 取得は 控えるだけ)
        if !FriendAnnounceStoreV165.update(friends: friends.map { ($0.uid, $0.name) }, announce: announce).isEmpty {
            NotificationCenter.default.post(name: .lattagFriendAnnounce, object: nil)
        }
        // F-G-04:申請を 読めなかった 時は 空で 上書きせず、前に 読めた 分を のこす
        let reqs = await LattagFriends.incoming()
        let disk = RosterCache.Disk(friends: friends.map(person), requests: reqs.map { list in list.map { r in
            .init(id: r.id, createdAt: r.createdAt, person: person(r.user), mutual: (r.mutual ?? []).map { .init(uid: $0.uid, handle: "", name: $0.name, avatarUrl: $0.avatarUrl) }) } } ?? roster?.requests ?? [])
        let changed = roster != disk
        roster = disk; RosterCache.save(disk)
        if changed { NotificationCenter.default.post(name: .lattagFriendsChanged, object: nil) }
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
        for p in f.posted ?? [] {
            if let u = p.url.flatMap(URL.init(string:)) { jobs.append((FeedBuilder.photoKey(p.id), u)) }
            if let o = p.owner, let k = FeedBuilder.avatarKey(o), let u = o.avatarUrl.flatMap(URL.init(string:)) { jobs.append((k, u)) }
        }
        for p in f.pending ?? [] {
            if let u = p.blurUrl.flatMap(URL.init(string:)) { jobs.append((FeedBuilder.blurKey(p.id), u)) }
            if let o = p.owner, let k = FeedBuilder.avatarKey(o), let u = o.avatarUrl.flatMap(URL.init(string:)) { jobs.append((k, u)) }
        }
        let todo = jobs.filter { FeedImageCache.memory($0.0) == nil }       // ディスクに ある 分は fetch が 裏で 読む
        guard !todo.isEmpty else { return }
        await withTaskGroup(of: Void.self) { g in
            for (k, u) in todo { g.addTask { _ = await FeedImageCache.fetch(key: k, url: u) } }
            var n = 0
            for await _ in g { n += 1; if n % 3 == 0 || n == todo.count { await MainActor.run { self.rebuild() } } }
        }
        rebuild()
    }
}
