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

    /// 段階76:上の バーの ベル ・ プロフィールの 丸(見た目 46 ・ 押せる 所 52)。ユーザーの 決定 2026-12-09「もう少し 大きく」
    static let topBarButton: CGFloat = 46
    static let topBarHit: CGFloat = 52
    static func isNight(_ now: Date, calendar: Calendar = .current) -> Bool { calendar.component(.hour, from: now) < 9 }

    /// 今日の フィルムの バーの VoiceOver。下の 行の かわりに、送れずに のこって いる 写真の 1行 →
    /// まだ 見て いない 送れなかった 写真の 1行(F-G-01。画面の バーと 同じ じゅん)
    /// F-B-11:名前は 見えて いる 字から(「今日のフィルム」)。「1/3」は「3分の1」と 読まれる ので 名前に 入れず、値で「3枚中1枚」と 読む
    static func filmAccessibilityLabel(_ s: FilmStatus, waiting: Int, cause: ShotUploadRules.WaitCause, dropLine: String?, revealLine: String? = nil) -> String {
        "\(filmTitle)。\(ShotUploadRules.pendingLine(waiting, cause: cause) ?? revealLine ?? dropLine ?? s.sub)"
    }
    static let filmTitle = String(localized: "今日のフィルム")

    /// 段階20(F-C-10):バーの 題。3枚 撮りきって 着いた すぐ あと(数秒)だけ「今日のフィルム、ぜんぶ撮った」。それ 以外は いつもの 題(送る 準備中 など)
    static func filmBarTitle(fallback: String, filmDone: Bool, shots: Int) -> String {
        filmDone && shots >= 3 ? LTCopy.filmDoneTitle : fallback
    }

    /// F-B-11:今日の フィルムの バーの 読み上げの 値「あと7時間5分。3枚中1枚」(0枚の 日は 残り時間 だけ)。1分ごとに 作りなおす。
    /// 段階55:夜は 帯に コマを 出さない ので 枚数も 言わない(見た目と 合わせる)
    static func filmAccessibilityValue(_ s: FilmStatus, shots: Int, now: Date) -> String {
        var parts = [LTCopy.a11yRemaining(time: spokenDuration(s.target.timeIntervalSince(now)))]
        if shots > 0, !s.night { parts.append(spokenProgress(min(3, shots) - 1, of: 3)) }
        return parts.joined(separator: "。")
    }

    /// 読み上げの 残り時間「7時間5分」「5分」「1分」(分は 切りすてる。0秒 より 先は 1分)
    static func spokenDuration(_ secs: TimeInterval) -> String {
        let total = max(0, Int(secs))
        let m = total > 0 ? max(1, total / 60) : 0
        let h = m / 60, mm = m % 60
        if h == 0 { return String(localized: "\(mm)分") }
        return mm == 0 ? String(localized: "\(h)時間") : String(localized: "\(h)時間\(mm)分")
    }

    /// 読み上げの 進み「3枚中2枚」(F-Z-24。index は 0から)
    static func spokenProgress(_ index: Int, of count: Int) -> String { LTCopy.a11yProgress(total: "\(count)", n: "\(index + 1)") }
    /// 段階20(F-Z-24):読み上げの 進みは ここ だけで 作る(見た目の「3 / 5」は そのまま)。「数字/数字」を 読み上げに 入れない
    /// 段の 進み「5段のうち3段目」(index は 0から)
    static func spokenStep(_ index: Int, of count: Int) -> String { LTCopy.a11yStep(total: "\(count)", n: "\(index + 1)") }
    /// 案内の 場面「5場面のうち1場面目」(index は 0から)
    static func spokenScene(_ index: Int, of count: Int) -> String { LTCopy.a11yScene(total: "\(count)", n: "\(index + 1)") }
    /// ページ「5ページのうち1ページ目」(index は 0から)
    static func spokenPage(_ index: Int, of count: Int) -> String { LTCopy.a11yPage(total: "\(count)", n: "\(index + 1)") }
    /// Trip の 席「5人中3人」(n は 数 そのもの)。Trip の 人数は 友だちの 数 では ない(質問3)ので Trip の 席 だけに 使う。友だちの 数には 使わない
    static func spokenTripSeats(_ n: Int, of count: Int) -> String { String(localized: "\(count)人中\(n)人") }

    /// F-B-10:友だちの カードの 写真の 値「16時間20分待った。3枚中2枚」(名前は ラベル)。まだの 写真は「まだひらいていません」。1枚 だけの 時は 進みを 言わない
    static func cardSpokenValue(index: Int, count: Int, captured: Date?, opened: Bool, calendar: Calendar = .current) -> String {
        var parts: [String] = []
        if opened, let c = captured { parts.append(waitedSpoken(captured: c, calendar: calendar)) }
        else if !opened { parts.append(LTCopy.a11yPhotoLocked) }
        if count > 1 { parts.append(spokenProgress(index, of: count)) }
        return parts.joined(separator: "。")
    }

    /// 今日の フィルム(バー ・ シート ・ 消灯)の 文と 数える 先。文は ここ だけで 作る(F-B-04)。
    /// yesterdayWaiting = きのうの 写真で まだ ひらいて いない 枚数(0枚の 日だけ「撮るとひらく・24:00まで」を 出す。F-Z-06)
    static func filmStatus(shots: Int, now: Date, yesterdayWaiting: Int = 0, calendar: Calendar = .current) -> FilmStatus {
        let todayNine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let tomorrowNine = calendar.date(byAdding: .day, value: 1, to: todayNine) ?? now.addingTimeInterval(86400)
        let midnight = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        if isNight(now, calendar: calendar) {
            return .init(title: String(localized: "今日のフィルム"), sub: LTCopy.filmSubNight, shortLabel: LTCopy.filmLeadNight, target: todayNine, lensLocked: true, night: true, lead: LTCopy.filmLeadNight, endLabel: "9:00")
        }
        if shots <= 0 {
            if yesterdayWaiting > 0 {
                return .init(title: String(localized: "今日のフィルム"), sub: LTCopy.filmSubWaitingCount(count: "\(yesterdayWaiting)"), shortLabel: String(localized: "24:00まで"), target: midnight, lensLocked: false, night: false,
                             subShort: LTCopy.filmSubWaiting, lead: LTCopy.filmLeadZero, endLabel: "24:00")
            }
            return .init(title: String(localized: "今日のフィルム"), sub: LTCopy.filmSubZero, shortLabel: String(localized: "24:00まで"), target: midnight, lensLocked: false, night: false, lead: LTCopy.filmLeadZero, endLabel: "24:00")
        }
        let n = min(3, shots)
        return .init(title: String(localized: "今日のフィルム・\(n)/3"), sub: LTCopy.filmSubShot, shortLabel: LTCopy.filmLeadShot, target: tomorrowNine, lensLocked: n >= 3, night: false, subShort: LTCopy.filmSubShotShort, lead: LTCopy.filmLeadShot, endLabel: String(localized: "明日の9:00"))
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

    /// 最後の 何秒だけ 秒まで 出すか。段階77:ライブ アクティビティの ラストコール(CLAUDE v97:最後の 10分)と そろえて 10分。
    /// それ より 前は「8h 29m」→ 1時間を 切っても「29m」(前は 1時間を 切ると いきなり「29:54」に かわった)
    static let secondsWindow: TimeInterval = 600

    /// 段階77:のこり / 待った 時間の 字は これ 1つ(小文字の h ・ m ・ 分は 切りすて)。例「8h 29m」「8h」「29m」
    static func hmText(seconds: TimeInterval) -> String {
        let p = hmParts(seconds: seconds)
        return p.hours == 0 ? "\(p.minutes)\(LTCopy.s54UnitM)"
            : (p.minutes == 0 ? "\(p.hours)\(LTCopy.s54UnitH)" : "\(p.hours)\(LTCopy.s54UnitH) \(p.minutes)\(LTCopy.s54UnitM)")
    }

    /// 時間 と 分(分は 切りすて)
    static func hmParts(seconds: TimeInterval) -> CountdownParts {
        let s = max(0, Int(seconds))
        return .init(hours: s / 3600, minutes: (s % 3600) / 60)
    }

    /// 見た目の 字。ふだんは「7h 5m」(hmText)。最後の 10分は nil(「9:54」と 秒まで 動く 字に まかせる)。
    /// 段階54:前の「7:05」は 時刻に 見えた(19:59 = 夜の 7時59分?)ので 単位を つける
    static func countdownText(remaining: TimeInterval) -> String? {
        countdownParts(remaining: remaining).map { _ in hmText(seconds: remaining) }
    }

    /// 見た目の 字を 数字と 単位に わけた 形(大きな 数字 + 小さな h ・ m)。countdownText と 同じ 時に nil
    struct CountdownParts: Equatable { var hours: Int; var minutes: Int }
    static func countdownParts(remaining: TimeInterval) -> CountdownParts? {
        guard Double(max(0, Int(remaining))) >= secondsWindow else { return nil }
        return hmParts(seconds: remaining)
    }

    /// 読み上げ。例「あと7時間5分」「あと45分」「あと1分」(1分ごとに 新しく する。F-B-05 ・ F-B-11)
    /// 分は 切りすてる(見た目の countdownText ・ spokenDuration と そろえる。0秒 より 先は 1分)
    static func remainingSpoken(_ remaining: TimeInterval) -> String {
        let total = max(0, Int(remaining))
        let m = max(1, total / 60)
        let h = m / 60, mm = m % 60
        let t = h == 0 ? String(localized: "\(mm)分") : (mm == 0 ? String(localized: "\(h)時間") : String(localized: "\(h)時間\(mm)分"))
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

    // MARK: 今日の フィルムの バーを 押した 先(F-B-16)

    enum FilmBarRoute: Equatable { case develop, sheet }

    /// 1枚 以上 撮った 日は 現像中(v145 の DevelopingView ・「予告する」つき)。0枚の 日だけ 今日の フィルムの シート(F-B-04 の 0枚の 形)。
    /// shotCount は バーの 状態と 同じ 数(FilmCounter.used = input.shotsUsed)。バーの「1/3」と 行き先が くいちがわない
    static func filmBarRoute(shotCount: Int) -> FilmBarRoute { shotCount > 0 ? .develop : .sheet }

    /// F-B-11:バーを 押すと 何が ひらくか(読み上げの Hint)。ひらく 先に あわせる
    /// 夜(0:00〜9:00)の シートには 撮るボタンが ない ので「残り時間をひらく」
    static func filmBarHint(_ r: FilmBarRoute, night: Bool = false) -> String {
        if r == .develop { return LTCopy.a11yFilmHintDevelop }
        return night ? LTCopy.a11yFilmHintNight : LTCopy.a11yFilmHintSheet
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
            return .init(line1: String(localized: "初めての1枚を撮ろう"), line2: night ? String(localized: "9:00から撮れます") : nil, button: button)
        }
        // S106:1枚 撮ったら 1枚 ひらく。「ぜんぶ」は 本当に ぜんぶ ひらいた 時 だけ
        if opened >= total { return .init(line1: String(localized: "昨日は、全部開いた"), line2: nil, button: button) }
        if opened <= 0 {
            return .init(line1: night ? String(localized: "9:00から撮れます") : String(localized: "1枚撮ると、昨日の1枚が開く"), line2: nil, button: button)
        }
        return .init(line1: String(localized: "\(opened)枚開いた"), line2: night ? String(localized: "9:00から撮れます") : String(localized: "あと1枚撮ると、もう1枚開く"), button: button)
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
        if h == 0 { return String(localized: "\(m)分待った") }
        return m == 0 ? String(localized: "\(h)時間待った") : String(localized: "\(h)時間\(m)分待った")
    }

    /// 撮った 時刻から(翌朝 9:00 まで)。例 "16時間20分待った"
    static func waitedLabel(captured: Date, calendar: Calendar = .current) -> String {
        waitedText(seconds: unlockTime(captured: captured, calendar: calendar).timeIntervalSince(captured))
    }

    /// 読み上げ 用(見た目と 同じ 文 = waitedLabel。F-B-02 の ストーリーの 読み上げ)
    static func waitedSpoken(captured: Date, calendar: Calendar = .current) -> String { waitedLabel(captured: captured, calendar: calendar) }

    // MARK: 日付の 書き方

    /// S117G:フィードの 見出しの 日付(端末の 言語の 形 ・ 例「12月13日(日)」「Sun, Dec 13」)
    static func feedDay(_ d: Date) -> String {
        d.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated))
    }

    /// 例 "11.25 WED"
    static func dayLabel(_ d: Date) -> String {
        dayFormatter.string(from: d).uppercased()
    }
    /// 段階42:1回だけ 作る(タグ画面では 字を 打つ たびに 呼ばれて いた)
    nonisolated(unsafe) private static let dayFormatter: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "M.dd EEE"
        return f
    }()

    /// 例 "'26 11 25"(写真の 日付スタンプ)
    static func stamp(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "''yy MM dd"
        return f.string(from: d)
    }

    /// 例 "16:42" ・ "9:05"(段階54:時刻は H:mm 1つ。LTCopy.clock)
    static func clock(_ d: Date) -> String { LTCopy.clock(d) }

    // MARK: 見ないで待った(自分だけに 見える 数字 ・ シェアカード)

    /// 例 "19h 18m"(シェアカード)。段階77:Home の のこり時間と 同じ 書き方(小文字 ・ hmText)
    static func waitedBig(captured: Date, calendar: Calendar = .current) -> String {
        hmText(seconds: waitedSeconds(captured: captured, calendar: calendar))
    }

    /// 撮ってから 翌朝 9:00 までの 秒
    static func waitedSeconds(captured: Date, calendar: Calendar = .current) -> TimeInterval {
        max(0, unlockTime(captured: captured, calendar: calendar).timeIntervalSince(captured))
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
    /// S118M:First Take(1枚目)は 9:00 に ひらく ので 待つ 枚数に 入れない
    static func morningWaiting(yesterday: Int, shotsToday: Int) -> Int { max(0, yesterday - 1 - max(0, shotsToday)) }

    /// F-B-15:見出しは 時間で 変える。11:00 より 後は「おはよう」と 言わない(YESTERDAY)
    static func goodMorningHeadline(now: Date, calendar: Calendar = .current) -> [String] {
        calendar.component(.hour, from: now) < 11 ? ["GOOD", "MORNING"] : ["YESTERDAY"]
    }

    /// 9:00 の 振動を 判定の 時に 鳴らすか。夜 → 朝に かわった(flipped)時 だけ、GOOD MORNING を 出さない と 決めた 時に 1回。
    /// 出す 時は GOOD MORNING が 出た 時に 1回 鳴る(onChange では 鳴らさない ・ 2回に しない)
    static func ringsNineAMOnCheck(flipped: Bool, willShowGoodMorning: Bool) -> Bool { flipped && !willShowGoodMorning }

    /// 前の 判定で 見た 夜か(nil = まだ 見て いない)→ 今。夜 → 朝 だけ true(ひらいた 時に もう 朝 なら 鳴らさない)
    static func morningFlipped(lastCheckedNight: Bool?, night: Bool) -> Bool { lastCheckedNight == true && !night }

    /// GOOD MORNING を 今 出せるか。Home の シート ・ Host の 全画面 ・ 撮影画面(covered)の 上には 出さない。
    /// 1回 出せなかった(blocked)時は、覆いが かわる か 前面に もどる まで 待つ だけ(くりかえし 出しなおさない)
    static func canPresentGoodMorning(sheetOpen: Bool, covered: Bool, blocked: Bool) -> Bool { !sheetOpen && !covered && !blocked }

    // MARK: あなたのきのう(自分の 写真の 本当の 出どころから)

    struct MyYesterdayShot: Equatable {
        var key: String
        var captured: Date
        var opened: Bool
    }

    /// 自分の きのう(DailyWindow.yesterday)の 写真。同じ 1枚(グループごとの 写し)は 1つ ・ 古い 順。
    /// 1枚 撮ると 1枚 ひらく(古い 順に openedCount 枚)。数え方は OwnReveal.openedYesterdayCount と 同じ
    static func myYesterdayShots(_ photos: [(key: String, captured: Date)], window: (open: Date, close: Date), openedCount: Int) -> [MyYesterdayShot] {
        myYesterdayShots(photos, window: window) { i, _ in i < max(0, openedCount) }
    }

    /// S106:1枚ずつ OwnReveal で 決める(サーバーが えらんだ 1枚 ・ 今日の 枚数で 上限)。古い 順の 番号と 撮った 時刻を 渡す
    static func myYesterdayShots(_ photos: [(key: String, captured: Date)], window: (open: Date, close: Date), isOpen: (Int, Date) -> Bool) -> [MyYesterdayShot] {
        var seen = Set<String>()
        let list = photos.filter { $0.captured >= window.open && $0.captured < window.close }
            .sorted { $0.captured < $1.captured }
            .filter { seen.insert($0.key).inserted }
        return list.enumerated().map { i, p in .init(key: p.key, captured: p.captured, opened: isOpen(i, p.captured)) }
    }

    /// きのうの 投稿を 作者ごとに まとめる キー(表示名 では なく ID。同じ 名前の 2人を 1つに しない)
    static func authorKey(recordName: String?, ownerRecordName: String?, ownerID: String?, name: String) -> String {
        if let r = recordName, !r.isEmpty { return r }
        if let r = ownerRecordName, !r.isEmpty { return r }
        if let r = ownerID, !r.isEmpty { return r }
        return "name:" + name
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
