import SwiftUI
import CoreText

// S114:はじめての 設定を 1から 作りなおした「はじめての 1本」。段が 進むと 中身が 上へ 出て 下から 入る。
// S116C:左右の フィルムの ふちと ななめの 帯は 消した(Apple の 設定画面と 同じ 黒 1色)。サインインは 大きな Lattag + 合言葉 First Take.(OBWordmarkHeroS116)。
// どの 段も 1つの 物(大きな 字 ・ レンズ ・ @ID ・ プロフィール ・ 友だちの 輪 ・ ロック画面 ・ # の シャッター)を さわる 場面。
// 入力 ・ 条件 ・ 進みの 保存 ・ 完了の 印(さいごの ながおし だけ)は 前と 同じ(OnboardingV64View)。
// 動かすのは 位置 ・ 大きさ ・ 角度 ・ 不透明度 だけ。ぼかしの 半径は 動かさない ・ くり返しの 動き なし ・ 視差効果を減らす では 不透明度 だけ。

/// 巻きあげの 決まり(段の 入れかわり)
enum OBRollRulesS114 {
    /// 見える 流れ(段の 数 ・ 入力は 前と 同じ)
    static let order: [OBStep] = [.signin, .name, .id, .tag, .fr, .nt, .go]

    /// 中身の 見え方:出て いる / 出て いく / 入る 前(見えない 位置に 置いた だけ)
    enum Phase: Equatable { case shown, leaving, arriving }

    /// 出る(上へ)→ 入る(下から)。物 → 入力 → ボタン の 順に 少しずつ 遅れる
    static let leaveDuration = 0.18
    static let enterDuration = 0.56
    static let stagger = 0.07
    static let leaveDistance: CGFloat = 56
    static let enterDistance: CGFloat = 110
    static let tiers = 3
    /// 入る 側に 置いてから 動かしはじめる まで(置いた 絵を 1度 出す)
    static let arriveGap = 0.05

    /// 進む = +1(下から 入る)・ もどる = -1(上から 入る)
    static func direction(from a: OBStep, to b: OBStep) -> CGFloat {
        guard let i = order.firstIndex(of: a), let j = order.firstIndex(of: b) else { return 1 }
        return j >= i ? 1 : -1
    }

    /// 縦の ずれ。視差効果を減らす では 0(不透明度 だけ)
    static func offsetY(_ phase: Phase, dir: CGFloat, reduceMotion: Bool) -> CGFloat {
        guard !reduceMotion else { return 0 }
        switch phase {
        case .shown: return 0
        case .leaving: return -leaveDistance * dir
        case .arriving: return enterDistance * dir
        }
    }

    /// 出て いく 物は 少し 小さく(奥へ)・ 入る 物は 少し 大きく(手前から)
    static func scale(_ phase: Phase, reduceMotion: Bool) -> CGFloat {
        guard !reduceMotion else { return 1 }
        switch phase {
        case .shown: return 1
        case .leaving: return 0.94
        case .arriving: return 1.04
        }
    }

    static func opacity(_ phase: Phase) -> Double { phase == .shown ? 1 : 0 }

    /// 入る 前に 置く 時は 動かさない(nil)。視差効果を減らす では 遅れも つけない
    static func animation(_ phase: Phase, order: Int, reduceMotion: Bool) -> Animation? {
        switch phase {
        case .arriving: return nil
        case .leaving: return .easeIn(duration: leaveDuration)
        case .shown:
            if reduceMotion { return LTMotion.reduced }
            return .timingCurve(0.2, 0.9, 0.25, 1, duration: enterDuration).delay(Double(max(0, order)) * stagger)
        }
    }

    /// 全部 入りきる まで(この 間は つぎの 移動を 受けない)
    static func settleTime(reduceMotion: Bool) -> Double {
        reduceMotion ? 0.3 : enterDuration + Double(tiers - 1) * stagger
    }
}

/// 段の 中身を 出し入れする(order = 0 物 ・ 1 入力 ・ 2 ボタン)
struct OBRollInS114: ViewModifier {
    var phase: OBRollRulesS114.Phase
    var dir: CGFloat
    var order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(OBRollRulesS114.scale(phase, reduceMotion: reduceMotion))
            .offset(y: OBRollRulesS114.offsetY(phase, dir: dir, reduceMotion: reduceMotion))
            .opacity(OBRollRulesS114.opacity(phase))
            .animation(OBRollRulesS114.animation(phase, order: order, reduceMotion: reduceMotion), value: phase)
    }
}

extension View {
    func obRoll(_ phase: OBRollRulesS114.Phase, dir: CGFloat, order: Int) -> some View {
        modifier(OBRollInS114(phase: phase, dir: dir, order: order))
    }
}

// MARK: - サインイン:大きな Lattag + First Take.(S116C)

/// サインインの 上の 物:アプリの 印 + 大きな「Lattag」+ 合言葉「First Take.」+ 小さな 1行(昨日を共有するSNS)。
/// 出た 時に 1回 だけ:印が ばねで 来る → Lattag が 1字ずつ 下から 立ちあがる(TextRenderer)→ First Take. を 細い 線で 1回 書いて(Apple の Hello の ように)
/// から 塗る → 最後の「.」が ライムで 置かれる(= 1枚目を 撮った しるし ・ soft 1回)→ 1行が 浮かぶ。
/// 動かすのは 位置 ・ 大きさ ・ 不透明度 ・ 線の 長さ だけ。くり返さない。視差効果を減らす では 不透明度 だけ(線は 書かない)。play が true に なってから 始める
struct OBWordmarkHeroS116: View {
    var k: CGFloat = 1
    /// 印を 出すか(低い 画面 ・ 大きな 文字では 出さない)
    var showsMark = true
    var play = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var markIn = false
    @State private var rise = 0.0
    @State private var write = 0.0
    @State private var inked = false
    @State private var dot = false
    @State private var lineIn = false
    @State private var started = false

    /// 決まり(テストで 見る)
    enum Rules {
        static let markSize: CGFloat = 72
        static let wordSize: CGFloat = 92
        static let lineSize: CGFloat = 15
        static let tracking: CGFloat = -0.065          // ロゴ(TopBar)と 同じ 字間
        static let markDelay = 0.0, riseDelay = 0.16, riseDuration = 0.95
        /// First Take. を 書く(線)→ 塗る → 「.」
        static let writeDelay = 0.85, writeDuration = 1.2, inkDelay = 1.85, dotDelay = 2.05, lineDelay = 2.25
    }

    var body: some View {
        let wordSize = Rules.wordSize * k
        VStack(spacing: 0) {
            if showsMark {
                LTAppMark(size: Rules.markSize * k)
                    .scaleEffect(markIn || reduceMotion ? 1 : 0.72)
                    .offset(y: markIn || reduceMotion ? 0 : 10 * k)
                    .opacity(markIn ? 1 : 0)
                    .padding(.bottom, 20 * k)
            }
            Text(verbatim: Brand.name)
                .font(LTFont.fixed(wordSize, weight: .black)).tracking(Rules.tracking * wordSize)
                .foregroundStyle(LTColor.ink)
                .textRenderer(OBRiseTextS116(progress: reduceMotion ? 1 : rise))
                .opacity(reduceMotion ? rise : 1)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            OBFirstTakeS116(k: k, write: reduceMotion ? 1 : write, inked: inked, dot: dot, reduceMotion: reduceMotion)
                .padding(.top, 2 * k)
            Text("昨日を共有するSNS")
                .font(LTFont.ui(Rules.lineSize, weight: .semibold)).foregroundStyle(LTColor.ink2)      // 読める 濃さ(ink3 は 字に 使わない)
                .lineLimit(1).minimumScaleFactor(0.7)
                .offset(y: lineIn || reduceMotion ? 0 : 6)
                .opacity(lineIn ? 1 : 0)
                .padding(.top, 14 * k)
                .accessibilityLabel("昨日を共有するSNS")
        }
        .padding(.horizontal, 24)
        .onAppear { if play { begin() } }
        .onChange(of: play) { _, p in if p { begin() } }
    }

    /// 1回 だけ(段の 入りが 見えて から)
    private func begin() {
        guard !started else { return }
        started = true
        if reduceMotion {
            withAnimation(LTMotion.reduced) { markIn = true; rise = 1; write = 1; inked = true; dot = true; lineIn = true }
            return
        }
        withAnimation(.smooth(duration: 0.8, extraBounce: 0.18).delay(Rules.markDelay)) { markIn = true }
        withAnimation(.linear(duration: Rules.riseDuration).delay(Rules.riseDelay)) { rise = 1 }
        withAnimation(.timingCurve(0.45, 0, 0.3, 1, duration: Rules.writeDuration).delay(Rules.writeDelay)) { write = 1 }
        withAnimation(.easeOut(duration: 0.5).delay(Rules.inkDelay)) { inked = true }
        withAnimation(.smooth(duration: 0.45, extraBounce: 0.3).delay(Rules.dotDelay)) { dot = true }
        withAnimation(.smooth(duration: 0.6).delay(Rules.lineDelay)) { lineIn = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + Rules.dotDelay + 0.08) { Haptics.play(.soft) }   // 「.」が 置かれた 時(1枚目)
    }
}

/// 合言葉「First Take.」(Instrument Serif ・ 斜体は Take. の 1語 だけ)。字の 形(CoreText の 線)を 1回 だけ 作って 使いまわす。
/// write = 線の 長さ(0 → 1)・ inked = 塗り(線は 消える)・ dot = 最後の「.」(ライム ・ 小さく → 1)
/// S117F:Lattag の 合言葉として アプリの 中でも 使う(撮影画面の はじめての 1回 ・ 撮った 紙 ・ シェアカード)。紙の 上では ink = paperInk ・ dotInk = limeLo
struct OBFirstTakeS116: View {
    var k: CGFloat = 1
    var write: Double = 1
    var inked = true
    var dot = true
    var reduceMotion = false
    /// 字の 色(暗い 地 = ink ・ 紙の 上 = paperInk)
    var ink: Color = LTColor.ink
    /// 最後の「.」の 色(暗い 地 = ライム ・ 明るい 紙の 上 = limeLo)
    var dotInk: Color = LTColor.lime

    static let keyword = "First Take."
    /// 字の 形を 作る 大きさ(pt)
    static let size: CGFloat = 52

    /// S117F:字の 高さ(大文字の 高さ)が capHeight pt に なる 倍率
    static func k(capHeight: CGFloat) -> CGFloat { Glyphs.shared.capHeight > 0 ? capHeight / Glyphs.shared.capHeight : 1 }

    var body: some View {
        let g = Glyphs.shared
        let b = g.bounds
        let words = GlyphShape(glyphs: g.words, box: b.size)
        ZStack {
            words.trim(from: 0, to: write)
                .stroke(ink, style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
                .opacity(inked || reduceMotion ? 0 : 1)
            words.fill(ink).opacity(inked ? 1 : 0)
            GlyphShape(glyphs: g.dot, box: b.size).fill(dotInk)
                .scaleEffect(dot || reduceMotion ? 1 : 0.2, anchor: UnitPoint(x: g.dotAnchor.x, y: g.dotAnchor.y))
                .opacity(dot ? 1 : 0)
        }
        .frame(width: b.width * k, height: b.height * k)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: Self.keyword))
    }

    /// 字の 線(1回 だけ 作る)。座標は 0,0 から の 箱(bounds)に そろえて ある
    final class Glyphs {
        static let shared = Glyphs()
        let words: Path
        let dot: Path
        let bounds: CGRect
        /// 「.」の まんなか(箱の 中の 割合)
        let dotAnchor: CGPoint
        /// S117F:箱の 上から ベースラインまで(pt ・ 52pt の 字)と 大文字の 高さ(ほかの 字と 並べる 時に そろえる)
        let baseline: CGFloat
        let capHeight: CGFloat

        private init() {
            let size = OBFirstTakeS116.size
            let text = NSMutableAttributedString(string: "First ", attributes: [.font: LTFont.cascaded(base: .serif, fallback: .mincho, size: size)])
            text.append(NSAttributedString(string: "Take.", attributes: [.font: LTFont.cascaded(base: .serifItalic, fallback: .mincho, size: size)]))
            let line = CTLineCreateWithAttributedString(text)
            let words = CGMutablePath(), dot = CGMutablePath()
            let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
            for (r, run) in runs.enumerated() {
                let attrs = CTRunGetAttributes(run) as NSDictionary
                guard let value = attrs[kCTFontAttributeName as String] else { continue }
                let font = value as! CTFont
                let n = CTRunGetGlyphCount(run)
                var glyphs = [CGGlyph](repeating: 0, count: n)
                var pos = [CGPoint](repeating: .zero, count: n)
                CTRunGetGlyphs(run, CFRange(location: 0, length: n), &glyphs)
                CTRunGetPositions(run, CFRange(location: 0, length: n), &pos)
                for i in 0..<n {
                    guard let g = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
                    let t = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: pos[i].x, ty: -pos[i].y)   // 上下を 返す(画面の 座標へ)
                    let last = r == runs.count - 1 && i == n - 1
                    (last ? dot : words).addPath(g, transform: t)
                }
            }
            let all = CGMutablePath(); all.addPath(words); all.addPath(dot)
            let box = all.boundingBoxOfPath.insetBy(dx: -2, dy: -2)
            let move = CGAffineTransform(translationX: -box.minX, y: -box.minY)
            self.words = Path(words).applying(move)
            self.dot = Path(dot).applying(move)
            self.bounds = CGRect(origin: .zero, size: box.size)
            self.baseline = -box.minY
            self.capHeight = LTFont.cascaded(base: .serif, fallback: .mincho, size: size).capHeight
            let d = self.dot.boundingRect
            self.dotAnchor = box.width > 0 && box.height > 0 ? CGPoint(x: d.midX / box.width, y: d.midY / box.height) : CGPoint(x: 1, y: 1)
        }

    }

    /// 字の 線を 箱に 合わせて のばす(たて よこ 同じ 割合)
    struct GlyphShape: Shape {
        let glyphs: Path
        let box: CGSize
        func path(in rect: CGRect) -> Path {
            guard box.width > 0, box.height > 0 else { return Path() }
            let s = min(rect.width / box.width, rect.height / box.height)
            return glyphs.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: s, y: s))
        }
    }
}

/// S117F:小さな 並びの 印「Lattag First Take.」(Lattag の 字の 絵 + 合言葉)。シェアカードの 下の 行に 使う。
/// 大文字の 高さと ベースラインを Lattag の 字に そろえる(字の 絵の L の 高さ = 1490 / 1990 ・ ベースライン = 1520 / 1990)
struct FirstTakeLockupS117: View {
    /// Lattag の 字の 絵の 高さ(pt)
    var height: CGFloat
    var ink: Color = LTColor.ink
    var dotInk: Color = LTColor.lime

    enum Rules {
        /// 字の 絵(LattagWordmark.svg の viewBox 1990)の 大文字の 高さ ・ ベースラインの 位置(上から)
        static let wordmarkCap: CGFloat = 1490 / 1990
        static let wordmarkBaseline: CGFloat = 1520 / 1990
        /// 字の 絵と 合言葉の 間(高さに 対する 割合)
        static let gap: CGFloat = 0.5
    }

    var body: some View {
        let g = OBFirstTakeS116.Glyphs.shared
        let k = OBFirstTakeS116.k(capHeight: height * Rules.wordmarkCap)
        HStack(alignment: .top, spacing: height * Rules.gap) {
            Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: height).foregroundStyle(ink)
                .accessibilityHidden(true)
            OBFirstTakeS116(k: k, ink: ink, dotInk: dotInk)
                .offset(y: height * Rules.wordmarkBaseline - g.baseline * k)        // ベースラインを そろえる
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(Brand.name) \(OBFirstTakeS116.keyword)"))
    }
}

/// 字を 1字ずつ 下から 立ちあげる(字の 箱で 切る ・ 字の 並びと 字間は 1つの Text の まま)。progress 0 → 1 を 線形で 動かし、1字ずつの 動きは この 中で ゆるめる
struct OBRiseTextS116: TextRenderer, Animatable {
    var progress: Double
    /// 1字の 動きの 長さ(全体の 割合)
    var span = 0.5
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// 1字ずつの 進み(i 番目 ・ n 字)。0 → 1
    static func local(_ progress: Double, index i: Int, count n: Int, span: Double) -> Double {
        let lag = n > 1 ? (1 - span) / Double(n - 1) : 0
        return min(1, max(0, (progress - lag * Double(i)) / span))
    }

    /// ゆるやかに 止まる(少しだけ 行きすぎて もどる)
    static func ease(_ x: Double) -> Double {
        let c1 = 0.9, c3 = c1 + 1
        return x <= 0 ? 0 : x >= 1 ? 1 : 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        var slices: [Text.Layout.RunSlice] = []
        for line in layout { for run in line { for slice in run { slices.append(slice) } } }
        for (i, slice) in slices.enumerated() {
            let p = Self.local(progress, index: i, count: slices.count, span: span)
            guard p > 0 else { continue }
            let box = slice.typographicBounds.rect
            var c = ctx
            // 字の 箱(横は 広く ・ 縦は 字の 高さ)の 中で 下から 立ちあがる
            c.clip(to: Path(box.insetBy(dx: -box.width, dy: -box.height * 0.06)))
            c.opacity = min(1, p * 2.2)
            c.translateBy(x: 0, y: (1 - Self.ease(p)) * box.height * 0.92)
            c.draw(slice)
        }
    }
}

extension Notification.Name {
    /// Friendリンクを ひらいた(object = 相手の CloudKit ユーザー名)
    static let friendLinkOpened = Notification.Name("friendLinkOpened")
}

/// UI テスト用(-debugFreshOnboarding):前の 起動が のこした「終えた」しるしを 消す キー。
/// S114:removeObject では 消えない ことが あった(plist に 書かれた 値が この プロセスの 中で のこる)ので false を 書く
enum DebugFreshOnboardingS114 {
    static let keys = ["onboardingCompleted", "isSetupCompleted", "invitePastePromptShown", AboutLattagS114.shownKey]
}
