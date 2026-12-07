// MarqueeRow.swift
// ことばの横流れ(6-3)。1段ぶん。TimelineView で毎フレーム位置を決める
// (Timer や repeatForever は、止める・再開が不安定なので使わない)。
// 止めたときは「止まっていた時間」をためて引き継ぐので、再開しても位置がとばない。

import SwiftUI

/// 3段のわけ方と、流れの位置の計算(テストできるよう View から分けている)
nonisolated enum MarqueeMath {
    /// 段ごとの速さ(1周の秒数)と向き(v143)。上=左へ38秒 / 中=右へ46秒 / 下=左へ52秒
    static let rowSeconds: [Double] = [38, 46, 52]
    static let rowReversed: [Bool] = [false, true, false]
    /// 「視差効果を減らす」のときは、とてもゆっくり(#設定の 候補は 流さずに 折り返す:TagCandidateRules)
    static let reducedSeconds: Double = 200
    /// F-C-06:流す 時の コマの 間かく(30fps)
    static let frameInterval: Double = 1.0 / 30

    /// ことばを、ならびを変えてから rowCount 段にわける(1段の数は、ほぼ同じ)
    static func rows(_ words: [String], rowCount: Int = 3) -> [[String]] {
        guard rowCount > 0 else { return [] }
        var result = Array(repeating: [String](), count: rowCount)
        for (index, word) in words.enumerated() {
            result[index % rowCount].append(word)
        }
        return result
    }

    /// 1セット分の幅 w のとき、流れの横位置。時刻は「止まっていた時間」を引いたもの
    static func offset(time: Double, secondsPerLoop: Double, phase: Double, setWidth: Double, reversed: Bool) -> Double {
        guard secondsPerLoop > 0, setWidth > 0 else { return 0 }
        let t = time / secondsPerLoop + phase
        let fraction = t - floor(t)
        return reversed ? fraction * setWidth - setWidth : -fraction * setWidth
    }
}

struct MarqueeRow: View {
    let words: [String]
    let secondsPerLoop: Double
    let reversed: Bool
    /// はじまり位置(0〜1)。ひらくたびにランダム
    let phase: Double
    let selected: [String]
    let shakeCounts: [String: Int]
    /// タップした。位置は、名前つきの座標(coordinateSpaceName)で渡す
    var coordinateSpaceName: String
    /// v22 H:白と黒の ガラスの まる(カラフルなテープを使わない)
    var glass = false
    var onTap: (String, CGPoint) -> Void = { _, _ in }
    /// さわって 止めた(tick)
    var onHold: () -> Void = {}
    /// L-2:1列の 高さ(ガラスのとき)。2列に するときは 48
    var rowHeight: CGFloat = 56

    @State private var paused = false
    @State private var pausedAt: Date?
    /// 止まっていた時間の合計
    @State private var pausedTotal: TimeInterval = 0
    @State private var setWidth: CGFloat = 0
    @State private var resumeToken = UUID()
    /// F-C-06:画面に 出て いる 間だけ 流す(裏 ・ 画面の 外では 止める)
    @State private var onScreen = false
    @Environment(\.scenePhase) private var scenePhase

    /// 止めて いる か(さわって 止めた ・ 裏に いる ・ 画面の 外)
    private var frozen: Bool { paused || scenePhase != .active || !onScreen }

    var body: some View {
        // F-C-06:30fps。止めて いる 間は 描かない(位置は pausedAt で 止まった まま)
        PausableTimeline(minimumInterval: MarqueeMath.frameInterval, paused: frozen, stopsForReduceMotion: false) { context in
            let date = pausedAt ?? context.date
            let x = MarqueeMath.offset(
                time: date.timeIntervalSinceReferenceDate - pausedTotal,
                secondsPerLoop: secondsPerLoop,
                phase: phase,
                setWidth: Double(setWidth),
                reversed: reversed
            )
            // 同じ列を3回ならべる(1セットが画面より短いときも、つなぎ目が見えない)
            // F-C-06:読み上げは 1組目だけ(2組目 ・ 3組目は 見た目の つなぎ)
            // 段階42:1コマごとに かわるのは 横の 位置 だけ。チップの 組は Equatable なので 毎コマ つくりなおさない
            HStack(spacing: 10) {
                tapeSet
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { setWidth = $0 + 10 }
                tapeSet.accessibilityHidden(true)
                tapeSet.accessibilityHidden(true)
            }
            .fixedSize()
            .offset(x: CGFloat(x))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: glass ? rowHeight : 46)
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pause() }
                .onEnded { _ in scheduleResume() }
        )
        .onHover { inside in
            if inside { pause() } else { scheduleResume() }
        }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
    }

    private var tapeSet: some View {
        MarqueeTapeSet(words: words, selected: selected, shakeCounts: shakeCounts, coordinateSpaceName: coordinateSpaceName,
                       glass: glass, rowHeight: rowHeight, onTap: onTap).equatable()
    }

    private func pause() {
        resumeToken = UUID()
        guard pausedAt == nil else { return }
        onHold()
        pausedAt = Date()
        paused = true
    }

    /// 離して0.7秒後に、また流れる(そのあいだにまた触れたら、取り消す)
    private func scheduleResume() {
        let token = UUID()
        resumeToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            guard resumeToken == token, let pausedAt else { return }
            pausedTotal += Date().timeIntervalSince(pausedAt)
            self.pausedAt = nil
            paused = false
        }
    }
}

/// 段階42:流れる 列の 1組(ことばの チップ)。中身が 同じ なら 描きなおさない(onTap は くらべない)
struct MarqueeTapeSet: View, Equatable {
    let words: [String]
    let selected: [String]
    let shakeCounts: [String: Int]
    let coordinateSpaceName: String
    let glass: Bool
    let rowHeight: CGFloat
    var onTap: (String, CGPoint) -> Void

    static func == (a: Self, b: Self) -> Bool {
        a.words == b.words && a.selected == b.selected && a.shakeCounts == b.shakeCounts && a.glass == b.glass
            && a.rowHeight == b.rowHeight && a.coordinateSpaceName == b.coordinateSpaceName
    }

    var body: some View {
        HStack(spacing: 10) {
            ForEach(words, id: \.self) { word in
                if glass {
                    // F-C-06:候補は ボタン(読み上げで「ボタン」と 読まれ、ダブルタップで つけられる)。位置は 使わない
                    Button { onTap(word, .zero) } label: {
                        chip(word)
                            .modifier(ShakeEffect(animatableData: CGFloat(shakeCounts[word] ?? 0)))
                            .animation(.linear(duration: 0.28), value: shakeCounts[word] ?? 0)
                            .padding(.vertical, max(2, (rowHeight - chipHeight) / 2))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(TagCandidateRules.label(word))   // 読み上げも「#」なし
                    .accessibilityAddTraits(selected.contains(word) ? .isSelected : [])
                } else {
                    chip(word)
                        .modifier(ShakeEffect(animatableData: CGFloat(shakeCounts[word] ?? 0)))
                        .animation(.linear(duration: 0.28), value: shakeCounts[word] ?? 0)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .named(coordinateSpaceName)) { location in
                            onTap(word, location)
                        }
                }
            }
        }
    }

    @ViewBuilder
    private func chip(_ word: String) -> some View {
        if glass {
            // F-C-06:候補は「#」なしに そろえる(辞書の ことばだけ「#」が 付いて、世界の ことばに 付かない ことが あった)
            TagGlassChip(text: TagCandidateRules.chipText(word), style: .glass, large: true, height: chipHeight)
                .opacity(selected.contains(word) ? 0.3 : 1)
        } else {
            DymoTape(kind: .word(word), selected: selected.contains(word), tilted: true)
        }
    }

    /// ガラスの まるの 高さ(列が 低いときは 小さく)
    private var chipHeight: CGFloat { min(44, rowHeight - 8) }
}

/// F-C-06:#設定の 流れる 候補の きまり
nonisolated enum TagCandidateRules {
    /// 候補の 字(「#」なし)
    static func label(_ word: String) -> String {
        var w = word
        while w.hasPrefix("#") || w.hasPrefix("＃") { w.removeFirst() }
        return w
    }

    /// 段階49:チップに 見せる 字(見本 userfb/12 の とおり ぜんぶ「#」つき に そろえる。読み上げは label =「#」なし)
    static func chipText(_ word: String) -> String { "#" + label(word) }

    /// 流すか(VoiceOver か「視差効果を減らす」の 時は 止めて 折り返す)
    static func flows(voiceOver: Bool, reduceMotion: Bool) -> Bool { !voiceOver && !reduceMotion }
}

/// F-C-06:流さない 時の 候補(折り返して ならべる ・ 1回ずつ 読む)。高さは 流す 時の 段の ぶんまで(はみ出す 分は たてに スクロール)
struct TagCandidateWrap: View {
    let words: [String]
    let selected: [String]
    let shakeCounts: [String: Int]
    let height: CGFloat
    var onTap: (String) -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            TagCandidateFlow(spacing: 8, lineSpacing: 8) {
                ForEach(words, id: \.self) { word in
                    Button { onTap(word) } label: {
                        TagGlassChip(text: TagCandidateRules.chipText(word), style: .glass, large: true, height: 44)
                            .opacity(selected.contains(word) ? 0.3 : 1)
                            .modifier(ShakeEffect(animatableData: CGFloat(shakeCounts[word] ?? 0)))
                            .animation(.linear(duration: 0.28), value: shakeCounts[word] ?? 0)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(TagCandidateRules.label(word))   // 読み上げも「#」なし
                    .accessibilityAddTraits(selected.contains(word) ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: height)
    }
}

/// 左から ならべて、はばが 足りなく なったら 次の 行へ
struct TagCandidateFlow: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(width: width, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let used = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        var y: CGFloat = 0
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let next = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if !current.items.isEmpty, next > width {
                rows.append(current)
                y += current.height + lineSpacing
                current = Row(y: y)
            }
            current.width = current.items.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.items.append(index)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}
