import SwiftUI

// S114:はじめての 設定を 1から 作りなおした「はじめての 1本」。
// 画面の 左右に フィルムの ふち(送り穴 ・ ふちの 印字)が 通り、段が 進むと フィルムが 1コマ 巻きあがる(次の コマ)。
// どの 段も 1つの 物(大きな 字 ・ レンズ ・ はんこ ・ シール ・ 封筒 ・ ロック画面 ・ # の シャッター)を さわる 場面。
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

    /// フィルムの 送り穴の 間(pt)と 1コマの 穴の 数(35mm と 同じ 8つ)
    static let perfPitch: CGFloat = 22
    static let perfsPerFrame = 8
    static var frameAdvance: CGFloat { perfPitch * CGFloat(perfsPerFrame) }
    /// 巻きあげ(ふちが 1コマ 動く ・ 振動は 押した 時の 1つ だけ = F-A-07)
    static let windDuration = 0.6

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

    /// ふちの 動く 量(進む = 上へ 1コマ)。視差効果を減らす では 動かさない
    static func railShift(dir: CGFloat, reduceMotion: Bool) -> CGFloat { reduceMotion ? 0 : -frameAdvance * dir }

    /// コマの 番号(サインイン = 0 ・ 名前 = 1 …)
    static func frameNumber(_ s: OBStep) -> Int { order.firstIndex(of: s) ?? 0 }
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

// MARK: - フィルムの ふち(画面の 左右)

/// 画面の 左右を 通る フィルムの ふち(送り穴 + ふちの 印字)。絵は Canvas で 1回 描き、動かすのは 位置 だけ。
/// 1コマ 動いた あとは 動かさずに 0 へ もどす(同じ 絵なので つなぎ目は 見えない)
struct OBFilmRailS114: View {
    /// 巻きあげの 位置(0 → ±1コマ)
    var shift: CGFloat
    /// いまの コマの 番号(ふちの 数字)
    var frame: Int
    var leading: Bool

    static let width: CGFloat = 16

    var body: some View {
        GeometryReader { g in
            let span = OBRollRulesS114.frameAdvance
            Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
                draw(&ctx, size: size, span: span)
            }
            .frame(width: Self.width, height: g.size.height + span * 2)
            .offset(y: -span + shift)
        }
        .frame(width: Self.width)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, span: CGFloat) {
        let w = size.width, pitch = OBRollRulesS114.perfPitch
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(LTColor.surface2))
        // 内側の ふちの 細い 光(フィルムの 切り口)
        let inner = leading ? w - 0.5 : 0.5
        var edge = Path(); edge.move(to: CGPoint(x: inner, y: 0)); edge.addLine(to: CGPoint(x: inner, y: size.height))
        ctx.stroke(edge, with: .color(.white.opacity(0.07)), lineWidth: 1)
        // 送り穴(角の 丸い 四角 ・ 地の 黒が 見える)
        let hole = CGSize(width: 7, height: 10)
        var y: CGFloat = 6
        while y < size.height {
            let r = CGRect(x: (w - hole.width) / 2, y: y, width: hole.width, height: hole.height)
            ctx.fill(Path(roundedRect: r, cornerRadius: 1.8), with: .color(.black))
            y += pitch
        }
        // ふちの 印字(1コマに 1つ:番号 と「LATTAG 400」)。左は 下から 上へ、右は 上から 下へ 読む
        let frames = Int(size.height / span) + 1
        for k in 0..<frames {
            let n = frame - 1 + k
            guard n >= 0 else { continue }
            let mid = CGFloat(k) * span + span / 2
            var c = ctx
            c.translateBy(x: w / 2, y: mid)
            c.rotate(by: .degrees(leading ? -90 : 90))
            let label = leading ? "\(n)" : "LATTAG 400"
            c.draw(Text(label).font(LTFont.fixed(7.5, weight: .heavy)).foregroundColor(LTColor.ink3), at: .zero)   // 飾りの字(フィルムの ふちの 印字)
        }
    }
}

// MARK: - サインインの 物:ななめに 横切る フィルムの 帯

/// サインインの 上の 物。あしたの 9:00 に ひらく コマ(まんなか)を 中心に、焼いた 板(OBFilmPanel)の コマが ならぶ 帯。
/// 出た 時に 1回 だけ 右から すべりこむ(位置 だけ)。人の 顔 ・ 見本の 写真は 使わない
struct OBStripHeroS114: View {
    var k: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inPlace = false

    static let frameSize = CGSize(width: 128, height: 92)
    static let tilt = -7.0

    var body: some View {
        let fw = Self.frameSize.width * k, fh = Self.frameSize.height * k, gap = 10 * k
        HStack(spacing: gap) {
            ForEach(0..<5, id: \.self) { i in
                cell(i, w: fw, h: fh)
            }
        }
        .padding(.horizontal, gap)
        .padding(.vertical, 20 * k)
        .background(OBStripBaseS114(k: k))
        .shadow(color: .black.opacity(0.7), radius: 18 * k, y: 14 * k)
        .rotationEffect(.degrees(Self.tilt))
        .offset(x: inPlace || reduceMotion ? 0 : 520)
        .frame(height: (fh + 40 * k) * 1.25)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .onAppear {
            guard !inPlace else { return }
            if reduceMotion { inPlace = true; return }
            Haptics.play(.projector)
            withAnimation(.timingCurve(0.16, 0.9, 0.2, 1, duration: 1.05)) { inPlace = true }
        }
    }

    @ViewBuilder private func cell(_ i: Int, w: CGFloat, h: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3 * k, style: .continuous)
        ZStack {
            switch i {
            case 2:
                // あしたの コマ:まだ 白い 膜の 上に 9:00
                Image(uiImage: OBFilmPanel.milkWindow).resizable()
                Text(verbatim: "9:00").font(Typo.title(46 * k)).foregroundStyle(LTColor.paperInk).tracking(-1)
            case 1:
                Image(uiImage: OBFilmPanel.latent).resizable().scaledToFill()
            default:
                Image(uiImage: OBFilmPanel.panel(index: i * 2 + 1, milk: i == 3)).resizable()
            }
        }
        .frame(width: w, height: h)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }
}

/// 帯の 地(上下の 送り穴)。1回 描く
struct OBStripBaseS114: View {
    var k: CGFloat = 1
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 2), with: .color(LTColor.surface3))
            let hole = CGSize(width: 9 * k, height: 7 * k), pitch = 17 * k
            var x: CGFloat = 6 * k
            while x < size.width - hole.width {
                for y in [6.5 * k, size.height - 6.5 * k - hole.height] {
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: hole.width, height: hole.height), cornerRadius: 1.6 * k), with: .color(.black))
                }
                x += pitch
            }
            ctx.draw(Text(verbatim: "LATTAG 400   ▸ 9").font(LTFont.fixed(7.5 * k, weight: .heavy)).foregroundColor(LTColor.ink3), at: CGPoint(x: size.width * 0.3, y: size.height - 17 * k))   // 飾りの字(帯の 印字)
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
