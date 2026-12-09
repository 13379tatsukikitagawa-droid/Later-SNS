import SwiftUI

// 段階7(F-B-04 ・ F-B-05 ・ F-B-06):9:00 の うそを なくす。
// ・HomeClockV170:Home の「今」。DEBUG だけ `-debugClock 08:59:50` で 時計を ずらせる(8:59 → 9:00 の 切りかえを 見る)。
// ・FilmCountdownV170:残り時間の 部品(バー ・ シート ・ 消灯 ・ 現像中で 1つ)。ふだんは「7時間5分」、1時間を 切ったら「59:12」(段階54)。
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
    /// Home の 時刻 → 本物の 時刻(のこり時間の 終わり などに わたす)
    static func real(_ clock: Date) -> Date { clock.addingTimeInterval(-offset) }
    /// 段階68:Home を 読みなおす 次の 時刻(次の 9:00 か 0:00 ・ 本物の 時刻)。画面に もどった 時は HomeV64Host が 読みなおす
    static func nextFlip(after clock: Date = now()) -> Date? { HomeV134Rules.flipTimes(after: clock, count: 1).first.map(real) }
}

// MARK: - 段階68:TimelineView を 使わない 時計(iOS 27.3 の 起動 フリーズ)

/// iOS 27.3 の 実機で、先の 時刻を 待つ `TimelineView`(.everyMinute ・ .periodic ・ .explicit ・ 自前の 分ごと)が 画面に あると、
/// SwiftUI が その 時刻まで 画面を 描きなおし つづけた。最初の 1コマが 次の 分の 変わり目まで 出ず 0x8BADF00D(scene-create)で 落ち、
/// 出た あとも CPU 100% の まま(シミュレーターの iOS 26.5 では 起きない)。
/// アプリの 中では その TimelineView を 使わず、分の 変わり目に だけ 値が かわる この 時計を 読む(読んだ 部品だけ 組みなおす)。
/// `TimelineView(.animation)` は 動いて いる 間 だけの PausableTimeline に のこす。
@Observable
final class LTMinuteClock {
    static let shared = LTMinuteClock()

    /// いまの 分の はじめ(本物の 時刻。DEBUG の 時計の ずれも 分の 変わり目に ふくむ)
    private(set) var minute: Date
    @ObservationIgnored private var loop: Task<Void, Never>?

    private init() {
        minute = LTClockRules.minuteStart(of: Date(), offset: HomeClockV170.offset)
        // 分の 変わり目 + 0.05 秒に 1回 だけ 起きる(裏に いる 間は 止まり、もどった 時に すぐ 読みなおす)
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(LTClockRules.secondsToNextMinute(from: Date(), offset: HomeClockV170.offset)))
                guard !Task.isCancelled, let self else { return }
                self.refresh()
            }
        }
    }

    /// 分が かわって いたら 書く(同じ 分は 書かない = 読んで いる 部品を 組みなおさない)
    func refresh(now: Date = Date()) {
        let m = LTClockRules.minuteStart(of: now, offset: HomeClockV170.offset)
        if m != minute { minute = m }
    }
}

/// 段階68:時計の 計算(テスト 用に 分けた)
enum LTClockRules {
    /// その 時刻を ふくむ 分の はじめ(Home の 時計で 数え、本物の 時刻で かえす)
    nonisolated static func minuteStart(of date: Date, offset: TimeInterval = 0) -> Date {
        Date(timeIntervalSinceReferenceDate: ((date.timeIntervalSinceReferenceDate + offset) / 60).rounded(.down) * 60 - offset)
    }

    /// 次の 分の 変わり目までの 秒(0.05 秒 あとに 起きる ・ 早く 起きて 同じ 分を 読まない)
    nonisolated static func secondsToNextMinute(from date: Date, offset: TimeInterval = 0) -> TimeInterval {
        max(0.05, minuteStart(of: date, offset: offset).addingTimeInterval(60).timeIntervalSince(date) + 0.05)
    }

    /// 次の 秒の 変わり目までの 秒(0.02 秒 あと)
    nonisolated static func secondsToNextSecond(from date: Date) -> TimeInterval {
        let t = date.timeIntervalSinceReferenceDate
        return max(0.02, t.rounded(.down) + 1 - t + 0.02)
    }

    /// 秒まで 動く のこり時間の 字(`Text(timerInterval:countsDown:)` と 同じ 形)。「59:12」「0:05」・ 1時間 以上は「7:05:09」
    nonisolated static func timerText(remaining: TimeInterval) -> String {
        let s = max(0, Int(remaining.rounded(.down)))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}

/// 段階68:`TimelineView(.everyMinute)` の かわり。中身は 分の 変わり目に だけ 組みなおす(わたす 時刻 = いまの 分の はじめ)
struct LTEveryMinute<Content: View>: View {
    @ViewBuilder var content: (Date) -> Content
    var body: some View { content(LTMinuteClock.shared.minute) }
}

/// 段階68:`TimelineView(.periodic(by: 1))` の かわり。画面に ある 間 だけ 秒の 変わり目ごとに 組みなおす
struct LTEverySecond<Content: View>: View {
    @ViewBuilder var content: (Date) -> Content
    @State private var now = Date()
    var body: some View {
        content(now)
            .task {
                while !Task.isCancelled {
                    now = Date()
                    try? await Task.sleep(for: .seconds(LTClockRules.secondsToNextSecond(from: Date())))
                }
            }
    }
}

/// 段階68:秒まで 動く のこり時間(`Text(timerInterval:countsDown:)` の かわり)。end は 本物の 時刻
struct LTCountdownText: View {
    var end: Date
    var body: some View {
        LTEverySecond { now in Text(verbatim: LTClockRules.timerText(remaining: end.timeIntervalSince(now))) }
    }
}

/// 残り時間(数字だけ)。target は Home の 時刻
struct FilmCountdownV170<S: ShapeStyle>: View {
    var target: Date
    var font: Font
    var style: S
    var minimumScale: CGFloat = 0.7
    /// 段階54:「時間」「分」の 字(数字より 小さく)。nil = 数字と 同じ 字
    var unitFont: Font? = nil

    var body: some View {
        LTEveryMinute { _ in                                     // 段階68:TimelineView を 使わない(iOS 27.3 の 起動 フリーズ)
            let now = HomeClockV170.now()
            let left = target.timeIntervalSince(now)
            Group {
                if let parts = HomeV134Rules.countdownParts(remaining: left) {
                    Self.styled(parts, unitFont: unitFont).contentTransition(.numericText(countsDown: true))
                } else {
                    LTCountdownText(end: HomeClockV170.real(max(target, now.addingTimeInterval(1))))
                }
            }
            .font(font).monospacedDigit().foregroundStyle(style)
            .lineLimit(1).minimumScaleFactor(minimumScale)
            .accessibilityLabel(HomeV134Rules.remainingSpoken(left))
        }
    }
}

extension FilmCountdownV170 {
    static func styled(_ parts: HomeV134Rules.CountdownParts, unitFont: Font?) -> Text { LTDurationText.styled(parts, unitFont: unitFont) }
}

/// 「19h 59m」を 数字 と 単位 に わけて 組む(単位だけ unitFont)。段階69:単位は 英語(h ・ m)。読み上げは 日本語の まま(remainingSpoken)
/// 段階77:Home の のこり時間 と シェアカードの 待った 時間で 同じ 部品(字は HomeV134Rules.hmText と 同じ)
enum LTDurationText {
    static func styled(_ parts: HomeV134Rules.CountdownParts, unitFont: Font?) -> Text {
        func unit(_ s: String) -> Text { unitFont.map { Text(verbatim: s).font($0) } ?? Text(verbatim: s) }
        if parts.hours == 0 { return Text(verbatim: "\(parts.minutes)") + unit(LTCopy.s54UnitM) }      // 1時間を 切ったら「29m」
        var t = Text(verbatim: "\(parts.hours)") + unit(LTCopy.s54UnitH)
        if parts.minutes > 0 { t = t + Text(verbatim: " \(parts.minutes)") + unit(LTCopy.s54UnitM) }
        return t
    }

    /// 秒から(シェアカードの 待った 時間)
    static func styled(seconds: TimeInterval, unitFont: Font?) -> Text { styled(HomeV134Rules.hmParts(seconds: seconds), unitFont: unitFont) }
}

/// 数字の すぐ 上に「何までの 時間か」+ 数字(シート ・ 現像中)
struct FilmCountdownBlockV170<S: ShapeStyle>: View {
    var lead: String
    var target: Date
    var font: Font
    var style: S
    var unitFont: Font? = nil

    var body: some View {
        VStack(spacing: 2) {
            Text(lead).ltFont(14, weight: .heavy).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            FilmCountdownV170(target: target, font: font, style: style, unitFont: unitFont)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
