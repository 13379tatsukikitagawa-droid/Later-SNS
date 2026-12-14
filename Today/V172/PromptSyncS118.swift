import Foundation

// S118L:みんなの お題(撮る 画面の「お題で撮る」→ 9:00 に みんなの 答えが 並ぶ)・ Sync(友だちと 3分 以内に 撮った 2枚が 9:00 に 並ぶ)の 決まり。
// 画面を 持たない ・ テストする。人数は 出さない(名前は 2人まで)・ 場所は 使わない。撮れる 枚数は ふえない。

/// 日付(サーバーの users.tz = Asia/Tokyo の YYYY-MM-DD ・ taken_day と 同じ)
nonisolated enum PromptSyncDayS118 {
    static let tzID = "Asia/Tokyo"
    static func calendar() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: tzID)!
        return c
    }
    static func key(_ date: Date) -> String {
        let c = calendar().dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

// MARK: - みんなの お題(撮る 画面の「お題で撮る」)

/// 今日の お題で 撮る(今日 だけの 下書き)。撮った 瞬間に その 1枚(clientID)に 結びつけて 空に する(ひとことと 同じ)
nonisolated enum PromptDraftS118 {
    static let key = "lattag.promptDraft.v1"
    private static let stampKey = "lattag.promptByShot.v1"

    /// 今日の お題の 日(日本時間 ・ サーバーの taken_day と 同じ)
    static func today(_ now: Date = Date()) -> String { PromptSyncDayS118.key(now) }

    static func isOn(now: Date = Date(), defaults: UserDefaults = .standard) -> Bool { defaults.string(forKey: key) == today(now) }
    static func set(_ on: Bool, now: Date = Date(), defaults: UserDefaults = .standard) {
        if on { defaults.set(today(now), forKey: key) } else { defaults.removeObject(forKey: key) }
    }
    static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    /// 撮った 瞬間の お題を その 1枚に(オンの 時 だけ)。新しい 20件 まで
    static func stamp(clientID: String, captureDate: Date, defaults: UserDefaults = .standard) {
        var d = (defaults.dictionary(forKey: stampKey) as? [String: String]) ?? [:]
        if isOn(now: captureDate, defaults: defaults) { d[clientID] = today(captureDate) } else { d.removeValue(forKey: clientID) }
        if d.count > 20 { for k in d.keys.sorted().prefix(d.count - 20) { d.removeValue(forKey: k) } }
        defaults.set(d, forKey: stampKey)
    }
    /// その 1枚の お題の 日(無ければ nil)
    static func promptKey(clientID: String, defaults: UserDefaults = .standard) -> String? {
        ((defaults.dictionary(forKey: stampKey) as? [String: String]) ?? [:])[clientID]
    }
    /// 撮った 時刻から(自分の きのうの 写真 ・ 2秒 まで ずれて よい)
    static func promptKey(captured: Date, defaults: UserDefaults = .standard) -> String? {
        let d = (defaults.dictionary(forKey: stampKey) as? [String: String]) ?? [:]
        let ms = captured.timeIntervalSince1970 * 1000
        return d.first { k, _ in
            guard k.hasPrefix("ls-"), let v = Double(k.dropFirst(3)) else { return false }
            return abs(v - ms) <= 2000
        }?.value
    }
}

// MARK: - Home の きのうの かたまり(Sync ・ お題)

enum PromptSyncFeedS118 {
    /// 名前の 行(2人まで + ほか ・ 数は 出さない)
    static func names(_ list: [String]) -> String {
        let uniq = list.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard !uniq.isEmpty else { return "" }
        let head = uniq.prefix(2).joined(separator: LTLang.isEnglish ? ", " : "、")
        return uniq.count > 2 ? (LTLang.isEnglish ? "\(head) and others" : "\(head)ほか") : head
    }

    /// お題の 日 → その 日の お題の 文
    static func promptText(forKey key: String, english: Bool = LTLang.isEnglish) -> String? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = PromptSyncDayS118.calendar().date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) else { return nil }
        return DailyQuestion.text(for: d, english: english)
    }

    struct Tile: Identifiable, Equatable {
        let id: String
        let postID: String          // 友だちの 投稿(ストーリーで ひらく) ・ 自分は ""
        let name: String
        let photo: String           // Photo.id
        var isMine = false
    }
    struct SyncPair: Identifiable, Equatable {
        var id: String { friendPhoto }
        let postID: String
        let name: String
        let friendPhoto: String
        let minePhoto: String
        let at: Date
    }

    /// Sync:友だちの 写真に syncAt ・ 自分の ひらいた 1枚で いちばん 近い(10分 以内)。2人まで
    static func syncPairs(posts: [YesterdayV64Input.Post], mine: [YesterdayV64Input.Photo]) -> [SyncPair] {
        var out: [SyncPair] = []
        let opened = mine.filter { $0.opened && $0.captured != nil }
        for p in posts where p.published {
            guard let ph = p.photos.first(where: { $0.syncAt != nil }), let at = ph.syncAt else { continue }
            guard let m = opened.min(by: { abs($0.captured!.timeIntervalSince(at)) < abs($1.captured!.timeIntervalSince(at)) }),
                  abs(m.captured!.timeIntervalSince(at)) <= 600 else { continue }
            out.append(.init(postID: p.id, name: p.name, friendPhoto: ph.id, minePhoto: m.id, at: ph.captured ?? at))
            if out.count == 2 { break }
        }
        return out
    }

    /// お題:きのうの お題で 撮った 写真(自分の ひらいた 1枚 → 友だち)。友だちが 1人も いなければ 出さない
    static func promptTiles(posts: [YesterdayV64Input.Post], mine: [YesterdayV64Input.Photo], key: String) -> [Tile] {
        let friends = posts.filter(\.published).flatMap { p in p.photos.filter { $0.promptKey == key }.prefix(1).map { Tile(id: "p-\($0.id)", postID: p.id, name: p.name, photo: $0.id) } }
        guard !friends.isEmpty else { return [] }
        let me = mine.filter { $0.opened && $0.promptKey == key }.prefix(1).map { Tile(id: "p-\($0.id)", postID: "", name: LTCopy.s118SyncYou, photo: $0.id, isMine: true) }
        return me + friends
    }

    /// Sync の 振動は 1日 1回(同じ 日に 何度も 鳴らさない)
    static let syncFeltKey = "lattag.syncFelt.v1"
    static func shouldFeelSync(day: String, defaults: UserDefaults = .standard) -> Bool { defaults.string(forKey: syncFeltKey) != day }
    static func markSyncFelt(day: String, defaults: UserDefaults = .standard) { defaults.set(day, forKey: syncFeltKey) }
}
