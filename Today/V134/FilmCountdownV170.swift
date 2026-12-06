import SwiftUI

// 段階7(F-B-04 ・ F-B-05 ・ F-B-06):9:00 の うそを なくす。
// ・HomeClockV170:Home の「今」。DEBUG だけ `-debugClock 08:59:50` で 時計を ずらせる(8:59 → 9:00 の 切りかえを 見る)。
// ・FilmCountdownV170:残り時間の 部品(バー ・ シート ・ 消灯 ・ 現像中で 1つ)。ふだんは 時:分、最後の 10分だけ 秒。
//   読み上げは「あと7時間5分」を 1分ごとに。

enum HomeClockV170 {
    /// 本物の 時計との ずれ(秒)。Release は いつも 0
    static let offset: TimeInterval = {
        #if DEBUG
        guard let s = UserDefaults.standard.string(forKey: "debugClock"), !s.isEmpty else { return 0 }
        let p = s.split(separator: ":").compactMap { Int($0) }
        guard p.count >= 2, let t = Calendar.current.date(bySettingHour: p[0], minute: p[1], second: p.count > 2 ? p[2] : 0, of: Date()) else { return 0 }
        return t.timeIntervalSinceNow
        #else
        return 0
        #endif
    }()

    /// Home の「今」
    static func now() -> Date { Date().addingTimeInterval(offset) }
    /// Home の 時刻 → 本物の 時刻(TimelineView ・ timerInterval に わたす)
    static func real(_ clock: Date) -> Date { clock.addingTimeInterval(-offset) }
    /// Home を 読みなおす 時刻:いま(画面に もどった 時など)+ 次の 9:00 と 0:00(本物の 時刻)
    static func homeSchedule() -> [Date] { [Date()] + HomeV134Rules.flipTimes(after: now()).map(real) }
}

/// Home の 時計で 1分ごと(分の 変わり目)に 読みなおす
struct ClockMinutesScheduleV170: TimelineSchedule {
    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        let off = HomeClockV170.offset
        var next = Date(timeIntervalSinceReferenceDate: ((startDate.timeIntervalSinceReferenceDate + off) / 60).rounded(.down) * 60 - off)
        return AnyIterator { defer { next = next.addingTimeInterval(60) }; return next }
    }
}

/// 残り時間(数字だけ)。target は Home の 時刻
struct FilmCountdownV170<S: ShapeStyle>: View {
    var target: Date
    var font: Font
    var style: S
    var minimumScale: CGFloat = 0.7

    var body: some View {
        TimelineView(ClockMinutesScheduleV170()) { _ in
            let now = HomeClockV170.now()
            let left = target.timeIntervalSince(now)
            Group {
                if let t = HomeV134Rules.countdownText(remaining: left) {
                    Text(t).contentTransition(.numericText(countsDown: true))
                } else {
                    Text(timerInterval: HomeClockV170.real(now)...HomeClockV170.real(max(target, now.addingTimeInterval(1))), countsDown: true)
                }
            }
            .font(font).monospacedDigit().foregroundStyle(style)
            .lineLimit(1).minimumScaleFactor(minimumScale)
            .accessibilityLabel(HomeV134Rules.remainingSpoken(left))
        }
    }
}

/// 数字の すぐ 上に「何までの 時間か」+ 数字(シート ・ 現像中)
struct FilmCountdownBlockV170<S: ShapeStyle>: View {
    var lead: String
    var target: Date
    var font: Font
    var style: S

    var body: some View {
        VStack(spacing: 2) {
            Text(lead).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            FilmCountdownV170(target: target, font: font, style: style)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
