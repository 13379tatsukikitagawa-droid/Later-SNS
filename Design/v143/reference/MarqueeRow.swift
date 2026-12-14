import SwiftUI

// 横に流れつづける候補（#設定のことば 3段・Tripの行き先 4段）— 参考実装（指示書 4-10 / 4-17）
// ・同じ並びを2回つなげて、切れ目なく流す。2回目は読み上げの対象にしない
// ・指をのせている間は止まる（WCAG 2.2.2）。はなすと、止まった所から続く
// ・「視差効果を減らす」の時は流さない（横にスクロールできる1列にする）
// ・1周の秒数：#設定 38秒・46秒（逆向き）・52秒 ／ Trip 44秒・40秒・36秒・48秒（逆向き）

struct MarqueeRow<Content: View>: View {
    let words: [String]
    var secondsPerLoop: Double = 38
    var reverse = false
    @ViewBuilder var chip: (String) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var motion = MarqueeMotion()
    @State private var rowWidth: CGFloat = 0

    var body: some View {
        if reduceMotion {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(words, id: \.self) { chip($0) } }.padding(.horizontal, 16)
            }
        } else {
            GeometryReader { _ in
                HStack(spacing: 8) {
                    HStack(spacing: 8) { ForEach(words, id: \.self) { chip($0) } }
                        .background(GeometryReader { g in Color.clear.preference(key: RowWidthKey.self, value: g.size.width + 8) })
                    HStack(spacing: 8) { ForEach(words, id: \.self) { chip($0) } }
                        .accessibilityHidden(true)
                }
                .offset(x: -motion.phase * rowWidth)
            }
            .frame(height: 36)
            .clipped()
            .onPreferenceChange(RowWidthKey.self) { rowWidth = $0 }
            .simultaneousGesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in motion.paused = true }
                .onEnded { _ in motion.paused = false })
            .onAppear { motion.start(seconds: secondsPerLoop, reverse: reverse) }
            .onDisappear { motion.stop() }
        }
    }
}

private struct RowWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

@MainActor
final class MarqueeMotion: ObservableObject {
    /// 0〜1（1周のどこにいるか）
    @Published private(set) var phase: CGFloat = 0
    var paused = false
    private let clock = FrameClock()

    func start(seconds: Double, reverse: Bool) {
        clock.onFrame = { [weak self] dt in
            guard let self, !self.paused else { return }
            var p = self.phase + CGFloat(dt / seconds) * (reverse ? -1 : 1)
            p -= floor(p)
            self.phase = p
        }
        clock.start()
    }

    func stop() { clock.stop() }
}

// MARK: - タグのきまり（v135〜：1枚に3つまで。v133 の「2つまで」は古い）

enum TagRules {
    static let maxTags = 3
    static let maxLength = 10

    /// 全角→半角（NFKC）・#／＃・空白を消す・10文字まで（打ったそばから直す）
    static func clean(_ text: String) -> String {
        let n = text.precomposedStringWithCompatibilityMapping
        let kept = n.unicodeScalars.filter { s in
            !(s == "#" || s == "＃" || CharacterSet.whitespacesAndNewlines.contains(s))
        }
        return String(String(String.UnicodeScalarView(kept)).prefix(maxLength))
    }

    enum AddResult { case added, alreadyThere, full, empty }

    /// 足す。同じ#がもうある時は、そのシールをゆらして知らせるだけ（.alreadyThere・コツ）
    /// 4つ目は .full（できない：トン、トン＋欄が横にゆれる）。空は .empty（できない）
    static func add(_ raw: String, to tags: inout [String]) -> AddResult {
        let w = clean(raw)
        guard !w.isEmpty else { return .empty }
        if tags.contains(w) { return .alreadyThere }
        guard tags.count < maxTags else { return .full }
        tags.append(w)
        return .added
    }
}
