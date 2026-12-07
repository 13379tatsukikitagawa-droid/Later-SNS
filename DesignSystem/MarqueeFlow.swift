internal import Combine
import SwiftUI

// v143:横に 流れ つづける 候補(Trip の 行き先 4段)。同じ 並びを 2回 つなげて 切れ目なく 流す。2回目は 読み上げの 対象に しない。
// 指を のせている 間は 止まる(WCAG 2.2.2)。はなすと 止まった 所から 続く。
// 「視差効果を減らす」の 時は 流さない(横に スクロールできる 1列)。
// 1周の 秒数:Trip 44秒・40秒・36秒・48秒(逆向き)。

struct MarqueeFlow<Content: View>: View {
    let words: [String]
    var secondsPerLoop: Double = 44
    var reverse = false
    var rowHeight: CGFloat = 44
    /// 段階26:呼ぶ 側の 止める 条件(上に シートが ある など)
    var paused = false
    @ViewBuilder var chip: (String) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var motion = MarqueeFlowMotion()
    @State private var rowWidth: CGFloat = 0
    @State private var visible = false
    @State private var touching = false
    /// 段階26:指で 止めた ・ 見えない ・ 裏 ・ 呼ぶ 側が 止めた 間は 1コマの 時計も 止める(PausesWhenHidden と 同じ 決まり)
    private var clockPaused: Bool {
        PausableTimelineRules.paused(paused || touching, stopsForReduceMotion: true, reduceMotion: reduceMotion, scenePhase: scenePhase, visible: visible)
    }

    /// v148 S2:空の 言葉の チップは 作らない。幅は 字に 合わせる(HStack に 縮められて 字が 消え、黒い 箱に なっていた)
    private var shown: [String] { words.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

    var body: some View {
        if reduceMotion {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(shown, id: \.self) { chip($0).fixedSize() } }.padding(.horizontal, 16)
            }.frame(height: rowHeight)
        } else {
            GeometryReader { _ in
                HStack(spacing: 8) {
                    HStack(spacing: 8) { ForEach(shown, id: \.self) { chip($0).fixedSize() } }.fixedSize()
                        .background(GeometryReader { g in Color.clear.preference(key: MarqueeFlowWidthKey.self, value: g.size.width + 8) })
                    HStack(spacing: 8) { ForEach(shown, id: \.self) { chip($0).fixedSize() } }.fixedSize().accessibilityHidden(true)
                }
                .offset(x: -motion.phase * rowWidth)
            }
            .frame(height: rowHeight).clipped()
            .onPreferenceChange(MarqueeFlowWidthKey.self) { rowWidth = $0 }
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in if !touching { touching = true } }.onEnded { _ in touching = false })
            .onAppear { visible = true; motion.start(seconds: secondsPerLoop, reverse: reverse) }
            .onDisappear { visible = false; motion.stop() }
            .onChange(of: clockPaused, initial: true) { _, p in motion.paused = p }
        }
    }
}

private struct MarqueeFlowWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

@MainActor
final class MarqueeFlowMotion: ObservableObject {
    /// 0〜1(1周の どこに いるか)
    @Published private(set) var phase: CGFloat = 0
    /// 段階26:止めて いる 間は 時計(CADisplayLink)も 休む
    var paused = false { didSet { clock.isPaused = paused } }
    let clock = FrameClock()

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
