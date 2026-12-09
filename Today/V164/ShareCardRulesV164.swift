import Foundation

// v164:招待を シェアする 時の「送る 文」と「リンクカード(og:image)」の きまり(仕様 DESIGN_SPEC_v164_share_card.md)。
// 画面に 依存しない 計算だけ(テストできる)。

enum ShareCardRulesV164 {
    // MARK: 大きさ
    static let width: CGFloat = 1200
    static let height: CGFloat = 630
    /// サーバーが うけとる 上限(400KB)
    static let maxBytes = 400 * 1024
    /// 上げるのに 待つ 長さ(これを こえたら 待たずに シェアを つづける)
    static let uploadBudget: TimeInterval = 3

    // MARK: 送る 文(0)
    /// 友だち:「{名前}が Lattag で待ってる」+ 改行 1つ + リンク。空行・説明・?openExternalBrowser=1 は 入れない。日付・時刻も 書かない
    static func friendText(name: String, link: URL) -> String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(n.isEmpty ? String(localized: "Lattag で待ってる") : String(localized: "\(n)が Lattag で待ってる"))\n\(plain(link).absoluteString)"
    }
    /// Trip:「「{Trip名}」の写真、みんなで撮ろう」+ 改行 1つ + リンク
    static func tripText(name: String, link: URL) -> String {
        String(localized: "「\(name)」の写真、みんなで撮ろう\n\(plain(link).absoluteString)")
    }
    /// `?openExternalBrowser=1` を とる(ほかの 引数は のこす)
    static func plain(_ url: URL) -> URL {
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false), var q = c.queryItems else { return url }
        q.removeAll { $0.name == "openExternalBrowser" }
        c.queryItems = q.isEmpty ? nil : q
        return c.url ?? url
    }

    // MARK: カードの 下の 字(1)= サーバーの og:title / og:description と 同じ
    static func friendTitle(name: String) -> String { String(localized: "\(name)から Lattag の招待") }
    static let friendDescription = String(localized: "撮った写真は、あしたの9:00 にいっしょにひらく。")
    static func tripTitle(from name: String, trip: String) -> String { String(localized: "\(name)から Trip「\(trip)」の招待") }
    static func tripDescription(start: Date, end: Date, calendar: Calendar = .current) -> String {
        let n = days(start: start, end: end, calendar: calendar)
        let a = calendar.dateComponents([.month, .day], from: start), b = calendar.dateComponents([.month, .day], from: end)
        if n <= 1 { return String(localized: "\(a.month ?? 0)/\(a.day ?? 0) の1日だけ。撮った写真は次の日の9:00 にひらく。") }
        return String(localized: "\(a.month ?? 0)/\(a.day ?? 0)〜\(b.month ?? 0)/\(b.day ?? 0) の\(n)日間。撮った写真は次の日の9:00 にひらく。")
    }

    // MARK: 日付
    static let weekdayJA = [String(localized: "日"), String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土")]
    static let weekdayEN = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]

    /// ロック画面の 日付の 行:シェアした 日の 次の 日「12月5日 土曜日」
    static func lockDateLine(shared now: Date, calendar: Calendar = .current) -> String {
        let t = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let c = calendar.dateComponents([.month, .day, .weekday], from: t)
        return String(localized: "\(c.month ?? 0)月\(c.day ?? 0)日 \(weekdayJA[((c.weekday ?? 1) - 1) % 7])曜日")
    }
    /// 「12.20」(月は ゼロなし・日は 2けた)
    static func md(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.month, .day], from: d)
        return "\(c.month ?? 0).\(String(format: "%02d", c.day ?? 0))"
    }
    static func weekday(_ d: Date, calendar: Calendar = .current) -> String { weekdayEN[((calendar.component(.weekday, from: d)) - 1) % 7] }
    static func year(_ d: Date, calendar: Calendar = .current) -> String { String(calendar.component(.year, from: d)) }
    /// 日数(開始・終了を ふくむ。終了が 開始より 前なら 1日)
    static func days(start: Date, end: Date, calendar: Calendar = .current) -> Int {
        let a = calendar.startOfDay(for: start), b = calendar.startOfDay(for: end)
        return max(1, (calendar.dateComponents([.day], from: a, to: b).day ?? 0) + 1)
    }

    // MARK: 名前
    /// 字の 幅(全角 = 1・半角 = 0.55)。モックの nameFs と 同じ 数え方
    static func units(_ s: String) -> Double { s.unicodeScalars.reduce(0) { $0 + ($1.value > 255 ? 1 : 0.55) } }

    /// ロック画面の 通知の 名前:10字を こえたら「…」
    static func notificationName(_ name: String) -> String {
        let chars = Array(name)
        return chars.count > 10 ? String(chars.prefix(10)) + "…" : name
    }

    /// 搭乗券の Trip 名:幅 640 に 入る 大きさ(最大 104・最小 56)。最小でも 入らなければ「…」
    static func tripNameFit(_ name: String, width: Double = 640, maxSize: Double = 104, minSize: Double = 56) -> (text: String, size: Double) {
        let u = max(1, units(name))
        let size = min(maxSize, (width / u).rounded(.down))
        if size >= minSize { return (name, size) }
        var chars = Array(name)
        while chars.count > 1, units(String(chars) + "…") * minSize > width { chars.removeLast() }
        return (String(chars) + "…", minSize)
    }
    /// 搭乗券の FROM の 名前(入らない 時は「…」)。幅 360 に 32pt
    static func fromName(_ name: String, width: Double = 360, size: Double = 32) -> String {
        if units(name) * size <= width { return name }
        var chars = Array(name)
        while chars.count > 1, units(String(chars) + "…") * size > width { chars.removeLast() }
        return String(chars) + "…"
    }

    // MARK: 招待コード
    /// `https://lattag.app/i/<コード>` の コード
    static func code(from link: URL) -> String? {
        let p = link.pathComponents
        guard p.count >= 3, p[p.count - 2] == "i" else { return nil }
        let c = p[p.count - 1]
        return LattagInvite.isValid(code: c) ? c : nil
    }
}
