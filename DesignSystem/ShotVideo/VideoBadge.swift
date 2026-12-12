import SwiftUI

/// 段階40:小さな 表示(サムネ ・ ひも の チェキ ・ アルバム)に 置く 動画の 印「▶ 0:07」。
/// compact = 入らない 小さな マス(月の カレンダー)では ▶ だけ(読み上げには 秒数を 入れる)
struct VideoBadge: View {
    var durationMs: Int?
    var compact = false

    private var text: String? { ShotVideoRules.durationText(ms: durationMs) }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "play.fill").font(LTFont.fixed(compact ? 9 : 10, weight: .black))
            if !compact, let text { Text(text).font(LTFont.fixed(12, weight: .heavy)).monospacedDigit().lineLimit(1).fixedSize() }
        }
        .foregroundStyle(LTColor.ink)
        .padding(.horizontal, compact ? 6 : 8)
        .frame(minWidth: compact ? 20 : nil, minHeight: compact ? 20 : 24)
        .background(Color.black.opacity(0.55), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.map { LTCopy.videoBadgeA11y(time: $0) } ?? LTCopy.videoBadgePlainA11y)
    }
}
