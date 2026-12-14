import SwiftUI

// v143 Phase 3:撮った 写真が ひらく までの 決まり(次の 9:00 ・ 1時間に 1段 ・ 線の 位置)。
// 画面は DevelopingHostV145 → DevelopingView(v145)。段階60:前の 画面(DevelopingV143View)は 呼ぶ 所が 無かったので 消した。

enum DevelopingRulesV143 {
    /// 次の 9:00(撮った 時刻より あとの 最初の 9:00)
    static func nextOpen(after date: Date, calendar: Calendar = .current) -> Date {
        let nine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
        return nine > date ? nine : (calendar.date(byAdding: .day, value: 1, to: nine) ?? nine.addingTimeInterval(86400))
    }

    /// 色づきの 段(1時間に 1段)。0〜1。撮った 時刻 → ひらく 時刻
    static func stage(shot: Date, now: Date, calendar: Calendar = .current) -> Double {
        let open = nextOpen(after: shot, calendar: calendar)
        let total = open.timeIntervalSince(shot)
        guard total > 0, now < open else { return 1 }
        let hours = max(1, (total / 3600).rounded(.up))
        let elapsedHours = floor(max(0, now.timeIntervalSince(shot)) / 3600)
        return min(1, elapsedHours / hours)
    }

    /// 線の 上の つまみの 位置(なめらか)。0〜1
    static func line(shot: Date, now: Date, calendar: Calendar = .current) -> Double {
        let total = nextOpen(after: shot, calendar: calendar).timeIntervalSince(shot)
        guard total > 0 else { return 1 }
        return min(1, max(0.02, now.timeIntervalSince(shot) / total))
    }
}
