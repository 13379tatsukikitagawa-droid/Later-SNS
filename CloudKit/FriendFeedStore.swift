import UIKit
internal import Combine

// 段階 C:Friend の 写真を Home に 出す(DEBUG の API モードだけ。Release は 何も しない)。
// `GET /v1/feed` の「のせた」を Friend ごとの 投稿に、「まだ」を ぼかしつきの 行に 直して `YesterdayV64Input.Post` に する。
// ・取りなおすのは Home を ひらいた 時・アプリが 前に 出た 時・引っぱって 更新した 時だけ(常時ポーリングは しない)
// ・つながらない 時は 前に 取れた 分を そのまま 出す(ディスクに のこす。日が かわったら 使わない)
// ・画像は ID(shot id)で キャッシュ。署名つき URL は 10分で 切れる ため URL では 持たない
// ・0:00〜9:00 の 消灯の 間は 何も 出さない(サーバーが 返さない)

nonisolated enum FeedImageCache {
    private static let mem: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 80; return c }()
    private static var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed/img", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    /// キー → ファイル名(英数字だけ)
    private static func file(_ key: String) -> URL { dir.appendingPathComponent(key.filter { $0.isLetter || $0.isNumber || $0 == "-" } + ".jpg") }

    static func cached(_ key: String) -> UIImage? {
        if let m = mem.object(forKey: key as NSString) { return m }
        guard let d = try? Data(contentsOf: file(key)), let img = UIImage(data: d) else { return nil }
        mem.setObject(img, forKey: key as NSString)
        return img
    }
    static func fetch(key: String, url: URL) async -> UIImage? {
        if let c = cached(key) { return c }
        guard let (d, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200, let img = UIImage(data: d) else { return nil }
        try? d.write(to: file(key), options: .atomic)
        mem.setObject(img, forKey: key as NSString)
        return img
    }
    /// 7日を すぎた 画像を 消す(撮影から 7日で 消える 約束)
    static func prune(olderThanDays days: Double = 7) {
        let limit = Date().addingTimeInterval(-days * 86_400)
        for u in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, m < limit { try? FileManager.default.removeItem(at: u) }
        }
    }
    static func clear() { mem.removeAllObjects(); try? FileManager.default.removeItem(at: dir) }
}

/// サーバーの feed の 形(必要な 所だけ)
nonisolated struct FeedDTO: Codable, Sendable {
    struct Owner: Codable, Sendable { let uid: String; let handle: String?; let name: String?; let avatarUrl: String? }
    struct Posted: Codable, Sendable { let id: String; let owner: Owner?; let url: String?; let takenAt: String?; let postedAt: String?; let tags: [String]?; let place: String? }
    struct Pending: Codable, Sendable { let id: String; let owner: Owner?; let blurUrl: String?; let tags: [String]?; let place: String? }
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
    @Published private(set) var offline = false
    @Published private(set) var loading = false
    private var dto: FeedDTO?
    private var cacheDay: String?

    private static var cacheURL: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FriendFeed", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("feed.json")
    }
    private struct Disk: Codable { var day: String; var savedAt: Date; var feed: FeedDTO }

    init() { loadDisk() }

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
        posts = FeedBuilder.posts(from: dto) { FeedImageCache.cached($0) }
    }

    /// Home の 組み立ての 入力に 合わせる(API モードの 時は サーバーの 内容で 置きかえる)
    func merged(into base: YesterdayV64Input) -> YesterdayV64Input {
        guard SocialBackend.isAPI else { return base }
        var m = base
        m.posts = posts
        m.friendCount = max(base.friendCount, posts.count)
        m.shotFriends = posts.filter(\.published).count
        return m
    }

    /// サーバーから 取りなおす。失敗(電波なし)でも 前の 分は そのまま
    func refresh(_ why: String) async {
        guard SocialBackend.isAPI, !loading else { return }
        loading = true; defer { loading = false }
        FeedImageCache.prune()
        await LattagAPI.ensureMe()
        do {
            let f: FeedDTO = try await LattagAPI.get("/v1/feed")
            offline = false; lastUpdated = Date()
            if f.lights_off == true { lightsOff = true; dto = nil; posts = []; try? FileManager.default.removeItem(at: Self.cacheURL); return }
            lightsOff = false
            dto = f; saveDisk(f); rebuild()
            await loadImages(f)
            print("[FriendFeed] \(why):のせた \(f.posted?.count ?? 0) ・ まだ \(f.pending?.count ?? 0) → 投稿 \(posts.count)")
        } catch {
            offline = true
            print("[FriendFeed] \(why):取れなかった(前の 分を 出す) \((error as? LattagAPI.Failure).map { "\($0.status) \($0.code)" } ?? error.localizedDescription)")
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
        let todo = jobs.filter { FeedImageCache.cached($0.0) == nil }
        guard !todo.isEmpty else { return }
        await withTaskGroup(of: Void.self) { g in
            for (k, u) in todo { g.addTask { _ = await FeedImageCache.fetch(key: k, url: u) } }
            var n = 0
            for await _ in g { n += 1; if n % 3 == 0 || n == todo.count { await MainActor.run { self.rebuild() } } }
        }
        rebuild()
    }
}
