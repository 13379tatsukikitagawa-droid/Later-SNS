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

    /// 段階63:横スクロールの 位置を 2組目の 中(w 〜 2w)へ もどす(組は 同じ 見た目 なので とんでも 見えない)。
    /// 指で どちらへ ずらしても 端に 当たらない
    static func wrapCenter(_ x: Double, setWidth w: Double) -> Double {
        guard w > 0 else { return x }
        var r = (x - w).truncatingRemainder(dividingBy: w)
        if r < 0 { r += w }
        return w + r
    }

    /// 段階63:1コマ ぶん 進めた 位置(左へ 流れる = 位置が ふえる ・ reversed = 右へ)。dt は 0.1秒 まで(止めた あとで とばない)
    static func step(_ x: Double, dt: Double, secondsPerLoop: Double, setWidth w: Double, reversed: Bool) -> Double {
        guard secondsPerLoop > 0, w > 0 else { return x }
        let v = w / secondsPerLoop * (reversed ? -1 : 1)
        return wrapCenter(x + v * min(0.1, max(0, dt)), setWidth: w)
    }

    /// 段階63:いちばん 見えて いる 組(見える 幅の まんなかが 入る 組)。組の 幅が まだ ない 時は 2組目
    static func shownCopy(offset x: Double, viewWidth: Double, setWidth w: Double, copies: Int) -> Int {
        guard w > 0, copies > 0 else { return min(1, max(0, copies - 1)) }
        return max(0, min(copies - 1, Int(((x + max(0, viewWidth) / 2) / w).rounded(.down))))
    }
}

/// 段階63:「どこへ行く?」の チップの 列(Trip を つくる ・ 0件の Trip)。ゆっくり 横に 流れる(段ごとに 向きを かえる)・
/// さわると 止まる ・ 指で 横に ずらせる(ふつうの 横スクロール)・ はなすと その 場所から また 流れる ・ 押すと その ことばを 入れる。
/// 視差効果を減らす ・ VoiceOver では 流さず ふつうの 横スクロールの 列。画面の 外 ・ 裏 ・ 別の 段階の 間は 止める
struct MarqueeChipRow: View {
    let words: [String]
    var secondsPerLoop: Double = 44
    var reversed = false
    var selected: String? = nil
    /// 流して よいか(別の 段階を 見せて いる 間は false)
    var active = true
    /// 流さない 時の 左右の 余白
    var margin: CGFloat = 20
    /// 読み上げの 名前(nil = ことば そのまま)
    var a11yLabel: ((String) -> String)? = nil
    var onTap: (String) -> Void

    static let spacing: CGFloat = 8
    /// 並べる 組の 数(2組目を 見せて いる 間に 左右 どちらへ ずらしても 切れめが 出ない)
    static let copies = 4

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var position = ScrollPosition(x: 0)
    @State private var x: CGFloat = 0
    @State private var setWidth: CGFloat = 0
    @State private var touching = false
    @State private var lastFrame: Date?
    @State private var onScreen = true
    /// 読み上げ ・ 音声コントロール ・ UI テストに 出す 組(いちばん 見えて いる 組。かわる 時 だけ 書く)
    @State private var shownCopy = 1
    @State private var viewWidth: CGFloat = 0

    private var flows: Bool { TagCandidateRules.flows(voiceOver: voiceOver, reduceMotion: reduceMotion) }
    private var frozen: Bool { !active || touching || !onScreen || setWidth <= 0 }

    var body: some View {
        if flows { flowing } else { still }
    }

    /// 流さない:ふつうの 横スクロール(1組 だけ)
    private var still: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            MarqueeChipSet(words: words, selected: selected, a11y: true, a11yLabel: a11yLabel, onTap: onTap)
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
    }

    private var flowing: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Self.spacing) {
                ForEach(0..<Self.copies, id: \.self) { i in
                    // 読み上げ ・ UI テストは いちばん 見えて いる 1組 だけ(同じ ことばを 4回 読まない)
                    MarqueeChipSet(words: words, selected: selected, a11y: i == shownCopy, a11yLabel: a11yLabel, onTap: onTap)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { w in if i == 0 { place(w + Self.spacing) } }
                }
            }
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, v in x = v; updateShownCopy() }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewWidth = $0; updateShownCopy() }
        .onScrollPhaseChange { _, phase in
            // 指が ふれた 間は 止める(.tracking から)。はなして 止まったら その 場所から 続ける
            touching = phase == .tracking || phase == .interacting || phase == .decelerating
            if phase == .idle, setWidth > 0 {
                let c = CGFloat(MarqueeMath.wrapCenter(Double(x), setWidth: Double(setWidth)))
                if abs(c - x) > 0.5 { x = c; position.scrollTo(x: c) }
            }
        }
        .onScrollVisibilityChange(threshold: 0.05) { onScreen = $0 }
        .onChange(of: frozen) { _, f in if f { lastFrame = nil } }
        .background {
            // F-C-06:30fps。止めて いる 間は 描かない(位置は その まま)
            PausableTimeline(minimumInterval: MarqueeMath.frameInterval, paused: frozen, stopsForReduceMotion: false) { frame in
                Color.clear.onChange(of: frame.date) { _, d in advance(d) }
            }
            .accessibilityHidden(true)
        }
    }

    /// 1組の 幅が わかった:はじめは 2組目の はじめに 置く(えらんだ チップで 幅が 変わった 時は その 場所の まま)
    private func place(_ w: CGFloat) {
        guard w > 0, abs(w - setWidth) > 0.5 else { return }
        let first = setWidth <= 0
        setWidth = w
        let nx = first ? w : CGFloat(MarqueeMath.wrapCenter(Double(x), setWidth: Double(w)))
        x = nx
        position.scrollTo(x: nx)
    }

    private func updateShownCopy() {
        let c = MarqueeMath.shownCopy(offset: Double(x), viewWidth: Double(viewWidth), setWidth: Double(setWidth), copies: Self.copies)
        if c != shownCopy { shownCopy = c }
    }

    private func advance(_ now: Date) {
        defer { lastFrame = now }
        guard let last = lastFrame, setWidth > 0, !touching else { return }
        let nx = CGFloat(MarqueeMath.step(Double(x), dt: now.timeIntervalSince(last), secondsPerLoop: secondsPerLoop, setWidth: Double(setWidth), reversed: reversed))
        x = nx
        position.scrollTo(x: nx)
    }
}

/// 段階63:流れる チップの 1組(中身が 同じ なら 描きなおさない ・ onTap は くらべない)
struct MarqueeChipSet: View, Equatable {
    let words: [String]
    let selected: String?
    /// 読み上げ ・ UI テストに 出す 組(ほかの 組は 見た目の つなぎ)
    let a11y: Bool
    var a11yLabel: ((String) -> String)?
    var onTap: (String) -> Void

    static func == (a: Self, b: Self) -> Bool { a.words == b.words && a.selected == b.selected && a.a11y == b.a11y }

    var body: some View {
        HStack(spacing: MarqueeChipRow.spacing) {
            ForEach(words, id: \.self) { w in
                Button { onTap(w) } label: { LTChip(w, style: .filter(selected: selected == w)) }
                    .buttonStyle(.lt(.button, haptic: .select))
                    .accessibilityLabel(a11yLabel?(w) ?? w)
                    .accessibilityAddTraits(selected == w ? .isSelected : [])
                    .accessibilityHidden(!a11y)
            }
        }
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
                    .buttonStyle(.ltPlain)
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
                    .buttonStyle(.ltPlain)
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
