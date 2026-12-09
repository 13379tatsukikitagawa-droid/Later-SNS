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

    // MARK: 「今日」「今週」

    enum Bucket: Int, CaseIterable { case today, week
        var title: String { self == .today ? String(localized: "今日") : String(localized: "今週") }
    }
    /// きょう = 今日 ・ 6日まえまで = 今週 ・ それより 古い 物は 出さない。
    static func bucket(of date: Date, now: Date, calendar: Calendar = .current) -> Bucket? {
        if calendar.isDate(date, inSameDayAs: now) { return .today }
        let d0 = calendar.startOfDay(for: date), n0 = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: d0, to: n0).day ?? 99
        return (days > 0 && days < 7) ? .week : nil
    }

    // MARK: Friendが 0人 ・ 通知が ない 時に 「ここに 来るもの」

    static let emptyTitle = String(localized: "まだ通知はありません")
    /// 段階22(F-G-12):この 画面に 来るのは 申請と Trip の 招待だけ(9:00 の 知らせは 通知で 来て ここには 出ない)
    static let comingLines = [String(localized: "友だち申請"), String(localized: "Tripの招待")]
}
