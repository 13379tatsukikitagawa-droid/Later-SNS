import Foundation

// v136:通知の画面(ベル)の 決まりごと。見た目から 切りはなして テストできる 形に する。
// ベルの 数 = Friend申請 + Trip の 招待。Friendの 人数は どこにも 数えない。
enum InboxRulesV136 {
    static func badge(requests: Int, tripInvites: Int) -> Int { max(0, requests) + max(0, tripInvites) }

    // MARK: 通知の 許可カード

    enum PermissionAction: Equatable { case turnOn, openSettings }
    struct PermissionCard: Equatable {
        let title: String
        let body: String
        let button: String
        let action: PermissionAction
    }
    /// 許可ずみなら カードは 出さない。「許可しない」の あとは 許可の 画面を 出せないので 設定アプリへ。
    /// F-G-07:まだ 決めて いない 人には「オフ」と 言わない(設定の 画面と 同じ「通知はまだ決めていません」)
    static func permissionCard(_ p: NotifPermission) -> PermissionCard? {
        let body = LTCopy.notifPermissionBody   // 段階29:設定の 画面と 同じ 文(ここに 来るのは 申請と Trip の 招待。9:00 の 知らせは 言わない)
        switch p {
        case .on: return nil
        case .unset: return PermissionCard(title: LTCopy.notifUndecided, body: body, button: String(localized: "オンにする"), action: .turnOn)
        case .off: return PermissionCard(title: String(localized: "通知がオフになっています"), body: body, button: String(localized: "設定をひらく"), action: .openSettings)
        }
    }
    /// 段階57 の レビュー:お知らせの 細い 帯の 1行と 絵。オフの 時に「すぐ届きます」と 言わない(うそに なる)
    static func bandText(_ c: PermissionCard) -> String { c.action == .turnOn ? LTCopy.s57InboxBand : LTCopy.s57InboxBandOff }
    static func bandSymbol(_ c: PermissionCard) -> String { c.action == .turnOn ? "bell" : "bell.slash" }

    // MARK: 日付の かたまり(2026-12-12 BeReal 型:今日 ・ 過去7日 ・ それ以前)

    enum Bucket: Int, CaseIterable { case today, week, older
        var title: String {
            switch self { case .today: LTCopy.activitySectionToday; case .week: LTCopy.activitySectionWeek; case .older: LTCopy.activitySectionOlder }
        }
    }
    /// きょう = 今日 ・ 6日まえまで = 過去7日 ・ それより 古い 物 = それ以前(のこすのは 30日 まで ・ loadPast)。先の 日付(時計の ずれ)は 今日
    static func bucket(of date: Date, now: Date, calendar: Calendar = .current) -> Bucket? {
        if calendar.isDate(date, inSameDayAs: now) { return .today }
        let days = dayGap(date, now: now, calendar: calendar)
        if days <= 0 { return .today }
        return days < 7 ? .week : .older
    }
    private static func dayGap(_ date: Date, now: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 99
    }

    /// 文の あとの 経った 時間:今日 =「3時間前」など ・ きのう =「昨日」・ おととい =「一昨日」・ それより 前 =「3日前」
    static func ago(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        switch dayGap(date, now: now, calendar: calendar) {
        case ...0: return PersonRowRules.ago(date, now: now)
        case 1: return LTCopy.activityAgoYesterday
        case 2: return LTCopy.activityAgoDayBefore
        case let d: return LTCopy.s57AgoD(n: "\(d)")
        }
    }

    // MARK: 太い 名前(文の 中で 名前だけ 太く する しるし)

    private static let open: Character = "\u{1}", close: Character = "\u{2}"
    /// 名前に しるしを つける(segments で 太く なる)
    static func mark(_ name: String) -> String { String(open) + name + String(close) }
    /// 名前を 3人 まで「、」で つなぐ(mark = 名前ごとに しるし)
    static func names(_ names: [String], mark m: Bool = false) -> String {
        names.prefix(3).map { m ? mark($0) : $0 }.joined(separator: LTCopy.activityNamesSep)
    }
    /// しるしの ついた 文 → 字の かたまり(bold = 名前)
    static func segments(_ s: String) -> [(text: String, bold: Bool)] {
        var out: [(text: String, bold: Bool)] = [], cur = "", bold = false
        for ch in s {
            if ch == open || ch == close {
                if !cur.isEmpty { out.append((cur, bold)) }
                cur = ""; bold = ch == open
            } else { cur.append(ch) }
        }
        if !cur.isEmpty { out.append((cur, bold)) }
        return out
    }
    /// 経った 時間を とちゅうで 折らない(「3時 / 間前」に しない):字の 間に 改行しない しるし(U+2060)
    static func unbreakable(_ s: String) -> String { s.map(String.init).joined(separator: "\u{2060}") }
    /// 読み上げ 用(しるしを 消す)
    static func plain(_ s: String) -> String { s.filter { $0 != open && $0 != close } }

    /// 同じ 日に 友だちに なった 人を 1行に まとめる(新しい 順 ・ 同じ 人は 1回)
    static func groupFriendDays(_ past: [InboxV108View.Past], calendar: Calendar = .current) -> [[InboxV108View.Past]] {
        var groups: [[InboxV108View.Past]] = []
        for p in past.sorted(by: { $0.date > $1.date }) {
            if let i = groups.firstIndex(where: { calendar.isDate($0[0].date, inSameDayAs: p.date) }) {
                if !groups[i].contains(where: { !p.otherID.isEmpty && $0.otherID == p.otherID }) { groups[i].append(p) }
            } else { groups.append([p]) }
        }
        return groups
    }

    // MARK: Friendが 0人 ・ 通知が ない 時に 「ここに 来るもの」

    static let emptyTitle = String(localized: "まだ通知はありません")
    /// 段階22(F-G-12):この 画面に 来るのは 申請と Trip の 招待だけ(9:00 の 知らせは 通知で 来て ここには 出ない)
    static let comingLines = [LTCopy.friendRequests, String(localized: "Tripの招待")]
}
