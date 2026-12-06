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
        /// 残り時間の 数字の すぐ 上に 書く「何までの 時間か」(F-B-04:0枚 = 24:00まで ・ 撮った あと = あしたの 9:00まで ・ 夜 = 9:00まで)
        var lead: String = ""
        /// シートの 線の 右の 端(何時まで)
        var endLabel: String = ""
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
    static func filmAccessibilityLabel(_ s: FilmStatus, waiting: Int, cause: ShotUploadRules.WaitCause, dropLine: String?, revealLine: String? = nil) -> String {
        "\(s.title)。\(ShotUploadRules.pendingLine(waiting, cause: cause) ?? revealLine ?? dropLine ?? s.sub)"
    }

    /// 今日の フィルム(バー ・ シート ・ 消灯)の 文と 数える 先。文は ここ だけで 作る(F-B-04)。
    /// yesterdayWaiting = きのうの 写真で まだ ひらいて いない 枚数(0枚の 日だけ「撮るとひらく・24:00まで」を 出す。F-Z-06)
    static func filmStatus(shots: Int, now: Date, yesterdayWaiting: Int = 0, calendar: Calendar = .current) -> FilmStatus {
        let todayNine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let tomorrowNine = calendar.date(byAdding: .day, value: 1, to: todayNine) ?? now.addingTimeInterval(86400)
        let midnight = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        if isNight(now, calendar: calendar) {
            return .init(title: "今日のフィルム", sub: LTCopy.filmSubNight, shortLabel: LTCopy.filmLeadNight, target: todayNine, lensLocked: true, night: true, lead: LTCopy.filmLeadNight, endLabel: "9:00")
        }
        if shots <= 0 {
            return .init(title: "今日のフィルム", sub: yesterdayWaiting > 0 ? LTCopy.filmSubWaiting : LTCopy.filmSubZero, shortLabel: "24:00まで", target: midnight, lensLocked: false, night: false, lead: LTCopy.filmLeadZero, endLabel: "24:00")
        }
        let n = min(3, shots)
        return .init(title: "今日のフィルム \(n)/3", sub: LTCopy.filmSubShot, shortLabel: LTCopy.filmLeadShot, target: tomorrowNine, lensLocked: n >= 3, night: false, subShort: LTCopy.filmSubShotShort, lead: LTCopy.filmLeadShot, endLabel: "あしたの9:00")
    }

    /// シートの 進みの 線(0〜1)。撮って いない 日は 0(ライムの 点を 出さない)
    static func filmProgress(shotTimes: [Date], target: Date, now: Date) -> Double {
        guard let first = shotTimes.min() else { return 0 }
        let total = target.timeIntervalSince(first)
        return total > 0 ? min(1, max(0.02, now.timeIntervalSince(first) / total)) : 0
    }

    /// 空の コマに ライムの「撮る」を 置く 場所(1つだけ)。撮れない 時(夜 ・ 3枚)は nil
    static func shootSlot(shots: Int, status: FilmStatus) -> Int? {
        status.lensLocked || status.night || shots >= 3 ? nil : max(0, shots)
    }

    // MARK: 残り時間(バー ・ シート ・ 現像中で 1つの 部品 `FilmCountdownV170`)

    /// 最後の 何秒だけ 秒まで 出すか(ふだんは 時:分)
    static let secondsWindow: TimeInterval = 600

    /// 見た目の 字。ふだんは「7:05」(時:分 ・ 切りすて)。最後の 10分は nil(秒まで 動く timerInterval に まかせる)
    static func countdownText(remaining: TimeInterval) -> String? {
        let s = max(0, Int(remaining))
        guard Double(s) > secondsWindow else { return nil }
        return "\(s / 3600):" + String(format: "%02d", (s % 3600) / 60)
    }

    /// 読み上げ。例「あと7時間5分」「あと45分」「あと1分」(1分ごとに 新しく する。F-B-05 ・ F-B-11)
    static func remainingSpoken(_ remaining: TimeInterval) -> String {
        let m = max(0, Int((remaining / 60).rounded(.up)))
        let h = m / 60, mm = m % 60
        let t = h == 0 ? "\(max(1, mm))分" : (mm == 0 ? "\(h)時間" : "\(h)時間\(mm)分")
        return LTCopy.timeLeft(time: t)
    }

    // MARK: 消灯(0:00〜9:00)の 文(F-B-05)

    /// 枚数から 作る。撮った 日 =「9:00から、1枚撮るたびに1枚ひらく」・ 0枚の 日 =「9:00から、今日の3枚が撮れる」
    static func nightLead(shots: Int) -> String { shots > 0 ? LTCopy.nightLeadShot : LTCopy.nightLeadZero }

    /// 読み上げは 見た目と 同じ 文 + のこり時間
    static func nightSpoken(shots: Int, now: Date, target: Date) -> String {
        LTCopy.nightA11y(left: remainingSpoken(target.timeIntervalSince(now)), lead: nightLead(shots: shots).replacingOccurrences(of: "\n", with: ""))
    }

    // MARK: 9:00 と 0:00 の 切りかえ(F-B-06)

    enum Flip: Equatable { case none, morning, night }

    /// 前に 見た 時刻 → 今。夜(消灯)から 朝に なった = .morning(1回だけ ぼかしを 消して nineAM)
    static func flip(from old: Date, to new: Date, calendar: Calendar = .current) -> Flip {
        let a = isNight(old, calendar: calendar), b = isNight(new, calendar: calendar)
        if a && !b { return .morning }
        if !a && b { return .night }
        return .none
    }

    /// now より あとの 9:00 と 0:00(count 個 ・ 古い 順)。Home は この 時刻 だけで 読みなおす(30秒ごとに 読まない)
    static func flipTimes(after now: Date, count: Int = 14, calendar: Calendar = .current) -> [Date] {
        var out: [Date] = []
        var day = calendar.startOfDay(for: now)
        while out.count < count {
            let nine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
            for t in [day, nine] where t > now && out.count < count { out.append(t) }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
        }
        return out
    }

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

    /// 例 "16h20m"
    static func waitedLabel(captured: Date, calendar: Calendar = .current) -> String {
        let secs = max(0, Int(unlockTime(captured: captured, calendar: calendar).timeIntervalSince(captured)))
        return String(format: "%dh%02dm", secs / 3600, (secs % 3600) / 60)
    }

    /// 読み上げ 用。例 "16時間20分待った"(DESIGN_SPEC 7.2 の 書き方 ・ F-B-02 の ストーリーの 読み上げ)
    static func waitedSpoken(captured: Date, calendar: Calendar = .current) -> String {
        let secs = max(0, Int(unlockTime(captured: captured, calendar: calendar).timeIntervalSince(captured)))
        let h = secs / 3600, m = (secs % 3600) / 60
        if h == 0 { return "\(m)分待った" }
        return m == 0 ? "\(h)時間待った" : "\(h)時間\(m)分待った"
    }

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

    /// GOOD MORNING の 見出し。まだ ひらいて いない 枚数だけ(うその 数を 言わない ・ 0枚 なら 出さない)
    static func morningWaiting(yesterday: Int, shotsToday: Int) -> Int { max(0, yesterday - max(0, shotsToday)) }

    /// きのう 撮った 写真が あり、9:00 を すぎて いて、きょうは まだ 出して いない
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
