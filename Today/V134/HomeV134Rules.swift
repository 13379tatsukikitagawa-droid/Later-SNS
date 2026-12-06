import Foundation

// v134 Phase 2:Home の 文言と 状態の 決まり(純粋な ロジック。テストは ここ)。
// 夜 = 0:00〜9:00(消灯)。「ひらく」の 時刻は 撮った 日の 翌朝 9:00(`PhotoDevelop` と 同じ)。

enum HomeV134Rules {
    // MARK: 今日の フィルム(下の アクセサリ)

    struct FilmStatus: Equatable {
        var title: String
        var sub: String
        var shortLabel: String
        var target: Date
        /// #レンズが 鍵の 状態(消灯中 ・ 3枚 撮りきった あと)
        var lensLocked: Bool
        var night: Bool
        /// 下の 行の 短い 形(せまい 時 ・ SE)。nil = 同じ
        var subShort: String? = nil
    }

    /// 今日の フィルムの バーの 下の 行(長い 形, 短い 形)。送る 準備中 → ひらく 準備中(LattagRevealStatus.sub:電波なし / 少ししたら)→ ふだん。
    /// 送れなかった 1行(dropLine)は FilmDropLineV134 が 出す。「…」で 切らない ように 短い 形を 持つ(F-G-01 ・ F-G-08 ・ F-C-04)
    static func filmSubLine(_ s: FilmStatus, pending: Bool, cause: ShotUploadRules.WaitCause, revealSub: String?) -> (full: String, short: String) {
        if pending {
            let full = ShotUploadRules.pendingSub(cause)
            return (full, cause == .later ? LTCopy.filmPendingLaterShort : full)
        }
        if let r = revealSub { return (r, r) }
        return (s.sub, s.subShort ?? s.sub)
    }

    static func isNight(_ now: Date, calendar: Calendar = .current) -> Bool { calendar.component(.hour, from: now) < 9 }

    /// 今日の フィルムの バーの VoiceOver。下の 行の かわりに、送れずに のこって いる 写真の 1行 →
    /// まだ 見て いない 送れなかった 写真の 1行(F-G-01。画面の バーと 同じ じゅん)
    /// F-B-11:名前は 見えて いる 字から(「今日のフィルム」)。「1/3」は「3分の1」と 読まれる ので 名前に 入れず、値で「3枚中1枚」と 読む
    static func filmAccessibilityLabel(_ s: FilmStatus, waiting: Int, cause: ShotUploadRules.WaitCause, dropLine: String?, revealLine: String? = nil) -> String {
        "\(filmTitle)。\(ShotUploadRules.pendingLine(waiting, cause: cause) ?? revealLine ?? dropLine ?? s.sub)"
    }
    static let filmTitle = "今日のフィルム"

    /// F-B-11:今日の フィルムの バーの 読み上げの 値「あと7時間5分。3枚中1枚」(0枚の 日は 残り時間 だけ)。1分ごとに 作りなおす
    static func filmAccessibilityValue(_ s: FilmStatus, shots: Int, now: Date) -> String {
        var parts = [LTCopy.a11yRemaining(time: spokenDuration(s.target.timeIntervalSince(now)))]
        if shots > 0 { parts.append(spokenProgress(min(3, shots) - 1, of: 3)) }
        return parts.joined(separator: "。")
    }

    /// 読み上げの 残り時間「7時間5分」「5分」「1分」(分は 切りすてる。0秒 より 先は 1分)
    static func spokenDuration(_ secs: TimeInterval) -> String {
        let total = max(0, Int(secs))
        let m = total > 0 ? max(1, total / 60) : 0
        let h = m / 60, mm = m % 60
        if h == 0 { return "\(mm)分" }
        return mm == 0 ? "\(h)時間" : "\(h)時間\(mm)分"
    }

    /// 読み上げの 進み「3枚中2枚」(F-Z-24。index は 0から)
    static func spokenProgress(_ index: Int, of count: Int) -> String { LTCopy.a11yProgress(total: "\(count)", n: "\(index + 1)") }

    /// F-B-10:友だちの カードの 写真の 値「16時間20分待った。3枚中2枚」(名前は ラベル)。まだの 写真は「まだひらいていません」。1枚 だけの 時は 進みを 言わない
    static func cardSpokenValue(index: Int, count: Int, captured: Date?, opened: Bool, calendar: Calendar = .current) -> String {
        var parts: [String] = []
        if opened, let c = captured { parts.append(waitedSpoken(captured: c, calendar: calendar)) }
        else if !opened { parts.append(LTCopy.a11yPhotoLocked) }
        if count > 1 { parts.append(spokenProgress(index, of: count)) }
        return parts.joined(separator: "。")
    }

    /// yesterdayWaiting:まだ ひらいて いない 自分の きのうの 写真の 枚数(F-B-08:0枚の 日の 下の 行に「きのうの2枚が待ってる・撮るとひらく」。
    /// せまい 時は 段階7 の「撮るとひらく・24:00まで」)
    static func filmStatus(shots: Int, now: Date, yesterdayWaiting: Int = 0, calendar: Calendar = .current) -> FilmStatus {
        let todayNine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let tomorrowNine = calendar.date(byAdding: .day, value: 1, to: todayNine) ?? now.addingTimeInterval(86400)
        let midnight = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        if isNight(now, calendar: calendar) {
            return .init(title: "今日のフィルム", sub: LTCopy.filmSubNight, shortLabel: "9:00まで", target: todayNine, lensLocked: true, night: true)
        }
        if shots <= 0 {
            if yesterdayWaiting > 0 {
                return .init(title: "今日のフィルム", sub: LTCopy.filmSubWaitingCount(count: "\(yesterdayWaiting)"), shortLabel: "24:00まで", target: midnight, lensLocked: false, night: false,
                             subShort: LTCopy.filmSubWaiting)
            }
            return .init(title: "今日のフィルム", sub: LTCopy.filmSubZero, shortLabel: "24:00まで", target: midnight, lensLocked: false, night: false)
        }
        let n = min(3, shots)
        return .init(title: "今日のフィルム \(n)/3", sub: LTCopy.filmSubShot, shortLabel: "ひらくまで", target: tomorrowNine, lensLocked: n >= 3, night: false, subShort: LTCopy.filmSubShotShort)
    }

    // MARK: 今日の フィルムの バーを 押した 先(F-B-16)

    enum FilmBarRoute: Equatable { case develop, sheet }

    /// 1枚 以上 撮った 日は 現像中(v145 の DevelopingView ・「予告する」つき)。0枚の 日だけ 今日の フィルムの シート(F-B-04 の 0枚の 形)。
    /// shotCount は バーの 状態と 同じ 数(FilmCounter.used = input.shotsUsed)。バーの「1/3」と 行き先が くいちがわない
    static func filmBarRoute(shotCount: Int) -> FilmBarRoute { shotCount > 0 ? .develop : .sheet }

    /// F-B-11:バーを 押すと 何が ひらくか(読み上げの Hint)。ひらく 先に あわせる
    static func filmBarHint(_ r: FilmBarRoute) -> String { r == .develop ? LTCopy.a11yFilmHintDevelop : LTCopy.a11yFilmHintSheet }

    // MARK: あなたのきのう(カード)

    enum CardButton: Equatable { case shoot, tomorrow, from9 }

    struct YesterdayCard: Equatable {
        var line1: String
        var line2: String?
        var button: CardButton
    }

    static func yesterdayCard(opened: Int, total: Int, shots: Int, night: Bool) -> YesterdayCard {
        let button: CardButton = shots >= 3 ? .tomorrow : (night ? .from9 : .shoot)
        if total <= 0 {
            return .init(line1: "はじめての1枚を撮ろう", line2: night ? "9:00から撮れます" : nil, button: button)
        }
        if opened >= total { return .init(line1: "きのうは、ぜんぶひらいた", line2: nil, button: button) }
        if opened <= 0 {
            return .init(line1: night ? "9:00から撮れます" : "今日1枚撮ると、1枚ひらく", line2: nil, button: button)
        }
        return .init(line1: "\(opened)枚ひらいた", line2: "あと\(total - opened)枚は、撮るたびにひらく", button: button)
    }

    // MARK: 待った時間(unlockDate − captureDate の 近似 = 翌朝 9:00 − 撮った 時刻)

    static func unlockTime(captured: Date, calendar: Calendar = .current) -> Date {
        let nextDay = calendar.date(byAdding: .day, value: 1, to: captured) ?? captured
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: nextDay) ?? nextDay
    }

    /// 待った 時間の 書き方は これ 1つ(F-Z-12)。見た目も 読み上げも 同じ 文。例 "16時間20分待った" ・ "16時間待った" ・ "20分待った"
    static func waitedText(seconds: TimeInterval) -> String {
        let secs = max(0, Int(seconds))
        let h = secs / 3600, m = (secs % 3600) / 60
        if h == 0 { return "\(m)分待った" }
        return m == 0 ? "\(h)時間待った" : "\(h)時間\(m)分待った"
    }

    /// 撮った 時刻から(翌朝 9:00 まで)。例 "16時間20分待った"
    static func waitedLabel(captured: Date, calendar: Calendar = .current) -> String {
        waitedText(seconds: unlockTime(captured: captured, calendar: calendar).timeIntervalSince(captured))
    }

    /// 読み上げ 用(見た目と 同じ 文 = waitedLabel。F-B-02 の ストーリーの 読み上げ)
    static func waitedSpoken(captured: Date, calendar: Calendar = .current) -> String { waitedLabel(captured: captured, calendar: calendar) }

    // MARK: 日付の 書き方

    /// 例 "11.25 WED"
    static func dayLabel(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "M.dd EEE"
        return f.string(from: d).uppercased()
    }

    /// 例 "'26 11 25"(写真の 日付スタンプ)
    static func stamp(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "''yy MM dd"
        return f.string(from: d)
    }

    /// 例 "16:42"
    static func clock(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    // MARK: 見ないで待った(自分だけに 見える 数字 ・ シェアカード)

    /// 例 "19H 18M"(シェアカード)
    static func waitedBig(captured: Date, calendar: Calendar = .current) -> String {
        let secs = max(0, Int(unlockTime(captured: captured, calendar: calendar).timeIntervalSince(captured)))
        return String(format: "%dH %02dM", secs / 3600, (secs % 3600) / 60)
    }

    /// その 月に 撮った 写真が 待った 時間の 合計(時間)と、日ごとの 時間(1日 = index 0)
    static func waitedTotals(captures: [Date], month: Date, calendar: Calendar = .current) -> (hours: Int, perDay: [Double]) {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return (0, []) }
        var per = [Double](repeating: 0, count: range.count)
        for c in captures where calendar.isDate(c, equalTo: month, toGranularity: .month) {
            let h = unlockTime(captured: c, calendar: calendar).timeIntervalSince(c) / 3600
            let d = calendar.component(.day, from: c) - 1
            if per.indices.contains(d) { per[d] += max(0, h) }
        }
        return (Int(per.reduce(0, +).rounded(.down)), per)
    }

    // MARK: GOOD MORNING(9:00 以降に はじめて ひらいた とき 1日1回)

    static func dayKey(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// F-B-15:見出しは 時間で 変える。11:00 より 後は「おはよう」と 言わない(YESTERDAY)
    static func goodMorningHeadline(now: Date, calendar: Calendar = .current) -> [String] {
        calendar.component(.hour, from: now) < 11 ? ["GOOD", "MORNING"] : ["YESTERDAY"]
    }

    /// きのう 撮った 写真が あり、9:00 を すぎて いて、きょうは まだ 出して いない
    /// (判定は Home が 出た 時と、アプリが 前面に もどった 時の 両方で する。F-B-15)
    static func shouldShowGoodMorning(now: Date, lastShownDay: String?, hasYesterday: Bool, calendar: Calendar = .current) -> Bool {
        hasYesterday && !isNight(now, calendar: calendar) && lastShownDay != dayKey(now, calendar: calendar)
    }
    // MARK: v136 下のバーの 上で ふわっと きえる

    /// 下のバー(撮る・タブ・フィルム帯)が スクロールの 上に かぶる 高さ。スクロールの 下に この 分の 余白(safeAreaInset)を とり、
    /// iOS 26 以降は システムの `scrollEdgeEffectStyle(.soft)` で 中身が その 余白の 上で ふわっと きえる(自作の マスクは 使わない)。
    /// 帯(76)+ すきま(10)+ タブ・レンズ(64)+ 下の 余白。
    static func bottomBarInset(safeBottom: CGFloat) -> CGFloat { 76 + 10 + 64 + max(safeBottom, 10) + 2 }

    // MARK: v136 Friend 0人の Home

    /// Friendが 0人(自分を のぞく)。0人の Home は #レンズが 主役。
    static func hasNoFriends(friendCount: Int) -> Bool { friendCount <= 0 }

    /// レンズの 直径。大きい 画面は 168。低い 画面(iPhone SE 375×667)は、レンズと「QRを見せる / IDでさがす」が スクロールなしで 見える 大きさまで 小さくする(下限 100)。
    static func lensDiameter(screenHeight h: CGFloat) -> CGFloat {
        min(168, max(100, 168 - max(0, 780 - h) * 0.6))
    }
}

/// 「1日1回」の 目じるし(日付だけ UserDefaults に 書く)
enum GoodMorningStore {
    static let key = "goodMorning.lastDay"
    static var lastShownDay: String? { UserDefaults.standard.string(forKey: key) }
    static func markShown(now: Date = Date()) { UserDefaults.standard.set(HomeV134Rules.dayKey(now), forKey: key) }
}
