import SwiftUI

// v152 Phase 3:プロフィールの「Recap(年は 日付から)」の入口。Friends の下・Pinned の上。
// 12.31 9:00 まで 閉じている(3つの 空の コマ + 「12.31 9:00 に ひらく」)。閉じている 間に 押すと knock + コマが 4pt 浮いて 戻る(F-Z-15:叱らない)。
// ひらいた あとの 中身(7枚の ストーリー)は フェーズ 4。それまで ひらいた 状態の 入口は onOpen を 呼ぶだけ(TODO(phase4))。
// 順位・%・連続記録は 出さない。

enum RecapRulesV152 {
    /// F-E-07:どの 年の Recap か(日付から きめる)。12.31 9:00 に ひらき、次の 年の 1.7 9:00 まで(写真と 同じ 7日)は その 年を 見せる。
    /// そのあとは 今年の Recap(12.31 9:00 まで 閉じて いる)
    static func year(now: Date = Date(), calendar: Calendar = .current) -> Int {
        let y = calendar.component(.year, from: now)
        let graceEnd = calendar.date(from: DateComponents(year: y, month: 1, day: 7, hour: 9)) ?? now
        return now < graceEnd ? y - 1 : y
    }
    /// その 年の 12-31 9:00(端末の タイムゾーン)
    static func opensAt(year: Int, calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: 12, day: 31, hour: 9)) ?? .distantFuture
    }
    /// 「'27」の 形(日付の スタンプ 用)
    static func yy(_ year: Int) -> String { "'" + String(format: "%02d", year % 100) }
    /// 表紙の チェキの スタンプ「'27 01 01 — 12 31」
    static func coverStamp(year: Int) -> String { yy(year) + " 01 01 — 12 31" }
    static func isOpen(now: Date = Date(), year: Int? = nil, calendar: Calendar = .current) -> Bool {
        now >= opensAt(year: year ?? self.year(now: now, calendar: calendar), calendar: calendar)
    }
}

struct RecapEntryV152: View {
    var now: Date = Date()
    var onOpen: () -> Void = {}
    /// 段階100:プロフィールの 1つの カードの 中の 行(箱 ・ 外の 余白は 呼ぶ 側)
    var asRow = false
    @State private var nudge = 0

    private var year: Int { RecapRulesV152.year(now: now) }
    private var open: Bool { RecapRulesV152.isOpen(now: now) }

    var body: some View {
        Button {
            if open { LTHaptics.tap(); onOpen() }
            else {
                NotYetV171.touch(condition: String(localized: "12.31 9:00にひらく")); nudge += 1
            }
        } label: {
            HStack(spacing: asRow ? 12 : 14) {
                HStack(spacing: -6) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 4).fill(open ? Color(hex6: 0xF4F2EC) : LTColor.surface3)
                            .frame(width: 22, height: 30).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.12)))
                    }
                }.notYetLift(trigger: nudge).frame(width: asRow ? 64 : nil, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recap \(String(year))").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    Text(open ? "\(String(year))年が、ひらきました" : "12.31 9:00にひらく").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
                }
                Spacer(minLength: 0)
                Image(systemName: open ? "chevron.right" : "lock.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(LTColor.ink3)
            }
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 64)
            .background(asRow ? Color.clear : LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(asRow ? Color.clear : LTColor.hair))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.98))
        .padding(.horizontal, asRow ? 0 : 20)
        .accessibilityLabel(open ? "Recap \(String(year))。ひらく" : "Recap \(String(year))。12月31日の9時にひらきます")
    }
}
