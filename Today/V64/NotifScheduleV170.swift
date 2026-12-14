import Foundation
import UserNotifications

// 段階7(F-F-01 ・ F-F-04):朝 9:00 と ラストコール(23:50)は くり返しの 予約を やめ、先の 7日を 1日ずつ 予約する。
// 撮った 時 ・ アプリを ひらいた 時に 作りなおす(撮らない 日が つづいても 予約が 切れない ように 毎回 7日 ぶん 入れる)。
// ・朝 9:00:前の 日(LaterDay)に 1枚でも 撮った 日だけ(ひらく 物が ない 朝に「ひらく」と 言わない。質問8 の 答えまで 案A の しくみ)。
//   まだ 来て いない 日に 撮るかは わからない ので、わかって いる 次の 朝 だけ。撮ったら その 時に 作りなおす。
// ・ラストコール:その 日 まだ 撮って いない 日だけ。今日 撮ったら 今日の 分は 消える。
//   きのう 撮った 日は「あと10分。撮ると、きのうの1枚がひらく」、ほかは「あと10分。今日の1枚を撮ろう」。

enum NotifScheduleV170 {
    static let days = 7
    static let morningPrefix = DailyOpenNotification.identifier + "."     // later.daily.open.yyyy-MM-dd
    static let lastCallPrefix = LastCallNotification.identifier + "."     // later.lastcall.yyyy-MM-dd

    enum Kind: Equatable { case morning, lastCall }

    struct Entry: Equatable {
        var kind: Kind
        var id: String
        var fire: Date
        var title: String?
        var bodyKey: String?        // 朝は Localizable の キー(届いた 時の 言語で 出す)
        var body: String
    }

    /// 予約の 中身(純粋な 計算。テストは ここ)。
    /// shotsToday = いまの LaterDay(9:00 はじまり)に 撮った 枚数 ・ shotsYesterday = その 前の LaterDay の 枚数(わからなければ 0)
    static func plan(now: Date, shotsToday: Int, shotsYesterday: Int, morningOn: Bool, lastCallOn: Bool, calendar: Calendar = .current) -> [Entry] {
        let dayStart = LaterDay.start(of: now, calendar: calendar)        // いまの 日の 9:00
        var out: [Entry] = []
        for i in 0..<days {
            guard let start = calendar.date(byAdding: .day, value: i, to: dayStart) else { continue }
            let key = LaterDay.key(for: start, calendar: calendar)
            // その 日の 前の 日に 撮った 枚数(わかる のは 今日と きのう だけ。先の 日は まだ 撮って いない ので 0)
            let shotsBefore = i == 0 ? shotsYesterday : (i == 1 ? shotsToday : 0)
            let shotsThatDay = i == 0 ? shotsToday : 0
            if morningOn, i >= 1, shotsBefore > 0, start > now {
                // S118L:その 日の みんなの お題を 入れる(撮る 時の「お題で撮る」と 同じ 文 ・ 予約した 時の 言語)
                out.append(.init(kind: .morning, id: morningPrefix + key, fire: start, title: nil, bodyKey: nil, body: morningBody(prompt: DailyQuestion.text(for: start, english: LTLang.isEnglish))))
            }
            if lastCallOn, shotsThatDay == 0,
               let fire = calendar.date(bySettingHour: 23, minute: 50, second: 0, of: start), fire > now {
                out.append(.init(kind: .lastCall, id: lastCallPrefix + key, fire: fire, title: LTCopy.notifLastCallTitle,
                                 bodyKey: nil, body: shotsBefore > 0 ? LTCopy.notifLastCallBodyYesterday : LTCopy.notifLastCallBody))
            }
        }
        return out.sorted { $0.fire < $1.fire }
    }

    /// 朝の 文(Localizable の キー。見本(初回設定の 通知の 段)も 同じ キーから 出す。F-A-06)
    static let morningBodyKey = "notification.daily.body"
    static var morningBody: String { NSLocalizedString(morningBodyKey, comment: "") }
    /// S118L:朝の 文に その 日の お題(「9:00になりました。きょうのお題は「…」。今日の1枚を撮ると、きのうの写真がひらきます。」)
    static func morningBody(prompt: String) -> String { LTCopy.s118MorningWithPrompt(prompt: prompt) }

    // MARK: 日ごとの 枚数(朝と ラストコールの ために、前の 日の 枚数を 1つ 覚える)

    private static let countsKey = "notifScheduleV170.counts"
    /// いまの 日の 枚数を 覚えて(今の 枚数で 上書き)、前の 日の 枚数を 返す
    static func rememberShots(_ shots: Int, now: Date, calendar: Calendar = .current, defaults: UserDefaults = .standard) -> Int {
        let key = LaterDay.key(for: now, calendar: calendar)
        let prevKey = LaterDay.key(for: LaterDay.start(of: now, calendar: calendar).addingTimeInterval(-3600), calendar: calendar)
        var d = (defaults.dictionary(forKey: countsKey) as? [String: Int]) ?? [:]
        d[key] = max(0, shots)                                            // 今の 枚数で 上書き(戻した 1枚を 数えたまま に しない)
        d = d.filter { $0.key >= prevKey }                                // 2日 ぶん だけ のこす
        defaults.set(d, forKey: countsKey)
        return d[prevKey] ?? 0
    }

    // MARK: 予約する

    /// 作りなおす(アプリを ひらいた 時 ・ 撮った 時 ・ スイッチを 変えた 時)。許可が ない ・ はじめての 設定の 前は 予約しない
    @MainActor static func refresh(prefs given: NotifPrefs? = nil) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        guard allowed, UserDefaults.standard.bool(forKey: "isSetupCompleted") else { await removeAll(); return }
        let now = Date()
        let shots = FilmCounter.shared.used
        let before = rememberShots(shots, now: now)
        let prefs = given ?? NotifPrefsStore.load()
        let entries = plan(now: now, shotsToday: shots, shotsYesterday: before, morningOn: prefs.opened, lastCallOn: prefs.lastcall)
        await removeAll()
        let cal = Calendar.current
        for e in entries {
            let content = UNMutableNotificationContent()
            if let t = e.title { content.title = t }
            content.body = e.bodyKey.map { NSString.localizedUserNotificationString(forKey: $0, arguments: nil) } ?? e.body
            content.sound = .default
            let dc = cal.dateComponents([.year, .month, .day, .hour, .minute], from: e.fire)
            try? await center.add(UNNotificationRequest(identifier: e.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: false)))
        }
    }

    /// 撮った 直後(待たずに 呼ぶ)
    static func refreshSoon() { Task { @MainActor in await refresh() } }

    /// 朝 ・ ラストコールの 予約を 全部 消す(前の 版の くり返しの 予約も)
    static func removeAll() async { await remove(prefixes: [morningPrefix, lastCallPrefix], plain: [DailyOpenNotification.identifier, LastCallNotification.identifier]) }

    static func remove(prefixes: [String], plain: [String]) async {
        let c = UNUserNotificationCenter.current()
        let ids = await c.pendingNotificationRequests().map(\.identifier).filter { id in prefixes.contains { id.hasPrefix($0) } }
        c.removePendingNotificationRequests(withIdentifiers: ids + plain)
    }
}
