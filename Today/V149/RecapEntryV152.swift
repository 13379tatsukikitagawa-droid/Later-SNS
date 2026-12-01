import SwiftUI

// v152 Phase 3:プロフィールの「Recap 2026」の入口。Friends の下・Pinned の上。
// 12.31 9:00 まで 閉じている(3つの 空の コマ + 「12.31 9:00 に ひらく」)。閉じている 間に 押すと .warning + 0.5秒 ゆれる。
// ひらいた あとの 中身(7枚の ストーリー)は フェーズ 4。それまで ひらいた 状態の 入口は onOpen を 呼ぶだけ(TODO(phase4))。
// 順位・%・連続記録は 出さない。

enum RecapRulesV152 {
    /// 2026-12-31 9:00(端末の タイムゾーン)
    static func opensAt(year: Int = 2026, calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: 12, day: 31, hour: 9)) ?? .distantFuture
    }
    static func isOpen(now: Date = Date(), year: Int = 2026, calendar: Calendar = .current) -> Bool { now >= opensAt(year: year, calendar: calendar) }
}

struct RecapEntryV152: View {
    var now: Date = Date()
    var onOpen: () -> Void = {}
    @State private var shake: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var open: Bool { RecapRulesV152.isOpen(now: now) }

    var body: some View {
        Button {
            if open { LTHaptics.tap(); onOpen() }
            else {
                LTHaptics.cannot()
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.5)) { shake += 1 }
            }
        } label: {
            HStack(spacing: 14) {
                HStack(spacing: -6) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 4).fill(open ? Color(hex6: 0xF4F2EC) : LTColor.surface3)
                            .frame(width: 22, height: 30).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.12)))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recap 2026").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    Text(open ? "2026年が、ひらきました" : "12.31 9:00 にひらく").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
                }
                Spacer(minLength: 0)
                Image(systemName: open ? "chevron.right" : "lock.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(LTColor.ink3)
            }
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 64)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hair))
        }
        .buttonStyle(PressScaleV147(scale: 0.98))
        .modifier(ShakeV152(t: shake))
        .padding(.horizontal, 20)
        .accessibilityLabel(open ? "Recap 2026。ひらく" : "Recap 2026。12月31日の9時にひらきます")
    }
}

/// 横に 小さく ゆれる(0.5秒)
struct ShakeV152: GeometryEffect {
    var t: CGFloat
    var animatableData: CGFloat { get { t } set { t = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(t * .pi * 6), y: 0))
    }
}
