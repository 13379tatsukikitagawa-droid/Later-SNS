import SwiftUI
import UIKit

// v172 C2:友だち 0人の Home = 封筒 + 封蝋(ユーザーの 決定 2026-12-07。v169 の まんなかの チェキ と［撮って招待］・ v159 の 舞台を 置きかえる)。
// 正解:Reference/v172/DESIGN_SPEC_v172_zero_friends_B.md と モック home0_C2.html(閉じた 封筒 = C2_shot.png)。
// ・上から:見出し「Open it together.」+ 1行 → 閉じた 封筒(封蝋 9:00)→ 小さな 手がかり「タップして送る」→ S110 の 知り合いかもの カード
// ・S110:画面いっぱいに 引きのばさない(上の 黒い あきを 消す)。中身は 上から 詰めて、カードの ぶん スクロール する
// ・S110:はじめて 画面に 入った 時 1回 だけ、封筒が 机に 置かれ → 封蝋が 押され(thud)→ 消印 → 紙に 光が 1回 すべる
// ・封筒は いつも 閉じて いる(ユーザーの 決定 2026-12-08:中から 何も 出さない 方が かっこいい)。チェキは 出さない
// ・封筒 全体 = 1つの ボタン(よぶ シート ・ ⑥ は お知らせ)。撮る 入口は 下の # の レンズ。ライムは 切手 1つ
// ・くり返しの 動きは 無し。押すと 紙が 机に しずみ(2pt)、遠い 影が うすく なり、封蝋が 少し 持ち上がる
// ・人数 ・ 名前 ・ 友だち前の 相手の 写真は 出さない

// MARK: - 状態(①〜⑥)

enum ZeroFriendsStateV172 {
    /// 自分の 今日:① 撮る前 ② 1〜2枚 撮った ③ 3枚 撮りきった ④ 9:00 後 ・ きのうの 1枚が まだ 封
    enum Left: Equatable { case ready, sealed, full, yesterday }
    struct State: Equatable {
        var left: Left
        /// ⑥ 申請 ・ Trip の 招待が とどいて いる(数と 名前は 出さない)
        var inbox: Bool
    }

    static func resolve(shots: Int, yesterdayWaiting: Int, inboxCount: Int) -> State {
        let left: Left = shots >= 3 ? .full : (shots >= 1 ? .sealed : (yesterdayWaiting > 0 ? .yesterday : .ready))
        return State(left: left, inbox: inboxCount > 0)
    }

    static func sub(_ l: Left) -> String {
        switch l {
        case .ready: LTCopy.zeroSub
        case .sealed, .full: LTCopy.zeroSubShot
        case .yesterday: LTCopy.zeroSubYesterday
        }
    }
    /// 封筒を 押した 時の 名前(読み上げ)と 説明
    static func cta(inbox: Bool) -> String { inbox ? LTCopy.zeroCtaInbox : LTCopy.zeroCta }
    static func hint(inbox: Bool) -> String { inbox ? LTCopy.zeroHintInbox : LTCopy.zeroHint }
    /// TO の 欄(⑥ は「だれか来ています」・ 人数 ・ 名前は 出さない)
    static func toLine(inbox: Bool) -> String { inbox ? LTCopy.zeroEnvelopeToInbox : LTCopy.zeroEnvelopeToEmpty }
    /// 封筒の 下の 手がかり(点滅 しない)
    static func tapHint(inbox: Bool) -> String { inbox ? LTCopy.zeroEnvelopeTapInbox : LTCopy.zeroEnvelopeTap }

    /// 消印の 日(その 1枚が ひらく 日):きのうの 1枚 = きょう。ほか = 9:00 より 前なら きょう、後なら あした
    static func stampDate(now: Date, left: Left, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        if left == .yesterday || calendar.component(.hour, from: now) < 9 { return today }
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
    }

    /// 消印の 日付(その 1枚が ひらく 日 ・ 月.日 の 数字 だけ)
    static func postmark(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.month, .day], from: d)
        return String(format: "%02d.%02d", c.month ?? 1, c.day ?? 1)
    }
}

// MARK: - 置き方(SE 〜 Pro Max)

/// 見える 高さ H(上の バーの 下 〜 下の バーの 上)と 幅 から k を 決める。k = clamp(H ÷ 560, 0.82, 1.12)、幅は 左右 31 を のこす(傾けても 端に つかない)。
/// 入らない 時は k を 0.72 まで 下げる。S110:のこりの 高さで 引きのばさない(上から 詰めて、下に 知り合いかもの カード)
enum ZeroFriendsLayoutV172 {
    static let baseHeight: CGFloat = 560
    /// 封筒(見本 328×200)
    static let envW: CGFloat = 328, envH: CGFloat = 200
    /// 封筒の 上の あき(傾き ・ 封蝋の 影の ぶん)
    static let roomAbove: CGFloat = 20
    static let headingLarge: CGFloat = 48, headingSmall: CGFloat = 40
    static let minEdge: CGFloat = 12
    static let sideMargin: CGFloat = 31
    static let minK: CGFloat = 0.82, maxK: CGFloat = 1.12, floorK: CGFloat = 0.72
    /// 傾き(紙 だけ)
    static let tilt: Double = -1.5

    struct Metrics: Equatable {
        var k: CGFloat
        var heading: CGFloat
        var envW: CGFloat { ZeroFriendsLayoutV172.envW * k }
        var envH: CGFloat { ZeroFriendsLayoutV172.envH * k }
        var room: CGFloat { ZeroFriendsLayoutV172.roomAbove * k }
        /// 説明 → 封筒の 上の あき
        var gap: CGFloat { 24 * k }
        /// 封筒 → 手がかり の 1行
        var hintGap: CGFloat { 22 * k }
    }

    /// 封筒の 下の 手がかりの 字の 高さ
    static let hintHeight: CGFloat = 17
    /// S110:上の バーの 下 → 見出し(決まった あき ・ 引きのばさない)・ 手がかり → 知り合いかもの カード
    static let topGap: CGFloat = 20
    static let cardGap: CGFloat = 36

    /// 封筒まで の 中身の 高さ(字が ふつうの 大きさ)。SE で 封筒を 縮める ために 使う
    static func content(_ m: Metrics) -> CGFloat {
        m.heading + 12 + 20 + m.room + m.envH + m.hintGap + hintHeight
    }

    /// 1画面目に 入る ために いる 高さ(中身 + 説明 → 封筒の あき + 上の あき + 下の 最小の あき)
    static func required(_ m: Metrics) -> CGFloat {
        content(m) + m.gap + topGap + minEdge
    }

    static func metrics(available h: CGFloat, width w: CGFloat = 390) -> Metrics {
        let widthK = max(floorK, (w - sideMargin * 2) / envW)
        func make(_ k: CGFloat) -> Metrics { Metrics(k: k, heading: k < 0.9 ? headingSmall : headingLarge) }
        guard h > 0 else { return make(min(1, widthK)) }      // まだ 測って いない
        var k = min(maxK, widthK, max(minK, h / baseHeight))
        while required(make(k)) > h && k > floorK + 0.001 { k = max(floorK, k - 0.02) }
        return make(k)
    }
}

/// 動き:くり返さない。視差効果を減らす では 切りかえ だけ
enum ZeroEnvelopeMotionV172 {
    /// 状態が かわる 時(説明の 1行 ・ TO の 欄)
    static let change = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5)
    static func animation(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : change }
    /// 押した 時:封筒は 2 しずみ、封蝋は 2 持ち上がる。遠い 影は うすく なる(紙が 机に 近づく ・ 不透明度 だけ)
    static let sink: CGFloat = 2, sealLift: CGFloat = 2
    static let shadowRest: Double = 0.55, shadowPressed: Double = 0.3
    static func press(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : .easeOut(duration: 0.12) }
}

/// S110:はじめて 画面に 入った 時の 1回 だけの 登場(起動 1回に 1度 ・ くり返さない ・ 画面の 外では 始めない)。
/// 動かすのは 位置 ・ 傾き ・ 大きさ ・ 不透明度 だけ(ぼかしの 半径は 変えない)。視差効果を減らす では 出さない(はじめから 置いた 形)
enum ZeroEnvelopeIntroS110 {
    enum Stage: Int, Comparable {
        case hidden, settled, sealed, stamped, done
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }
    /// 始まりから の 時間(秒):紙が 置かれる → 封蝋 → 消印 → 光
    static let sealAt: Double = 0.42, stampAt: Double = 0.66, sheenAt: Double = 0.9
    static let settle = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.7)
    static let seal = LTMotion.tap
    static let stamp = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)
    static let sheenDuration: Double = 1.5
    static let sheen = Animation.timingCurve(0.45, 0, 0.25, 1, duration: sheenDuration)
    /// 振動(封蝋 = thud ・ 消印 = tick)。HAPTICS の 20種類 から
    static let sealHaptic: Haptics.Kind = .thud
    static let stampHaptic: Haptics.Kind = .tick

    /// 起動の 間に 1回(Home を 行き来しても くり返さない)
    @MainActor static var played = false
    static func shouldPlay(intro: Bool, reduceMotion: Bool, alreadyPlayed: Bool) -> Bool { intro && !reduceMotion && !alreadyPlayed }

    // 紙(封筒 全体):少し 下 ・ もう少し 傾いた 所から 机に 置かれる
    static func paperOpacity(_ s: Stage) -> Double { s == .hidden ? 0 : 1 }
    static func paperOffset(_ s: Stage) -> CGFloat { s == .hidden ? 28 : 0 }
    static func paperExtraTilt(_ s: Stage) -> Double { s == .hidden ? -4 : 0 }
    static func paperScale(_ s: Stage) -> CGFloat { s == .hidden ? 0.96 : 1 }
    // 封蝋:上から 押される(大きい → 1)
    static func sealScale(_ s: Stage) -> CGFloat { s < .sealed ? 1.45 : 1 }
    static func sealOpacity(_ s: Stage) -> Double { s < .sealed ? 0 : 1 }
    // 消印:ぽんと 押される
    static func stampScale(_ s: Stage) -> CGFloat { s < .stamped ? 1.3 : 1 }
    static func stampOpacity(_ s: Stage) -> Double { s < .stamped ? 0 : 1 }
    /// 光の 帯の 位置(封筒の 幅の 何倍 ・ 左の 外 → 右の 外)。done で 右の 外に 抜けて 見えなく なる
    static func sheenX(_ s: Stage) -> CGFloat { s == .done ? 1.3 : -1.3 }
}

// MARK: - 画面

struct ZeroFriendsHomeV172<Below: View>: View {
    var state: ZeroFriendsStateV172.State
    var myName: String
    var now: Date
    var safeTop: CGFloat = 0
    var onInvite: () -> Void
    var onInbox: () -> Void
    /// S110:封筒の 下(知り合いかもの カード ・ いない 時は 友だちを見つけよう)
    @ViewBuilder var below: () -> Below

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var visible: CGSize = .zero

    /// 上の バー(ベル ・ ロゴ ・ プロフィール)の ぶん
    private var topInset: CGFloat { safeTop + 56 }
    private var available: CGFloat {
        guard visible.height > 0 else { return 0 }
        var v = visible.height
        if #unavailable(iOS 26.0) { v -= HomeV134Rules.bottomBarInset(safeBottom: 0) - 10 }       // 自作の 下の バーは スクロールの 上に 重なる
        return max(0, v - topInset)
    }

    var body: some View {
        let m = ZeroFriendsLayoutV172.metrics(available: available, width: visible.width > 0 ? visible.width : 390)
        VStack(spacing: 0) {
            header(m).padding(.top, ZeroFriendsLayoutV172.topGap)
            ZeroEnvelopeV172(state: state, myName: myName, now: now, k: m.k, intro: true, onInvite: onInvite, onInbox: onInbox)
                .padding(.top, m.gap)
            Text(ZeroFriendsStateV172.tapHint(inbox: state.inbox)).font(LTFont.ui(13, weight: .semibold)).tracking(0.4).foregroundStyle(LTColor.ink2)
                .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center).padding(.horizontal, 24).padding(.top, m.hintGap)
                .contentTransition(.opacity)
                .accessibilityHidden(true)                                                  // 封筒の ボタンの 説明で 読む
            below()
                .padding(.horizontal, LTSpacing.gutter).padding(.top, ZeroFriendsLayoutV172.cardGap)
        }
        .animation(ZeroEnvelopeMotionV172.animation(reduceMotion: reduceMotion), value: state)
        .frame(maxWidth: .infinity)
        .padding(.top, topInset)
        .background {
            // 入って いる スクロールの 見える 大きさを 測る(UIScreen を 読まない)
            Color.clear.containerRelativeFrame([.horizontal, .vertical])
                .onGeometryChange(for: CGSize.self) { $0.size } action: { s in
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { visible = s }
                }
                .hidden().allowsHitTesting(false)
        }
    }

    private func header(_ m: ZeroFriendsLayoutV172.Metrics) -> some View {
        VStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                ZeroFriendsHeadingV172(size: m.heading)
                ZeroFriendsHeadingV172(size: ZeroFriendsLayoutV172.headingSmall)
            }
            Text(ZeroFriendsStateV172.sub(state.left)).font(LTFont.ui(14.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .contentTransition(.opacity)
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 封筒(C2 ・ いつも 閉じて 封蝋 9:00)

/// 封筒 全体が 1つの ボタン(よぶ シート ・ ⑥ は お知らせ)。中からは 何も 出さない。
/// かざりは 封蝋(控えめな 黒)と ライムの 切手(# ・ この 画面の ライムは これ 1つ)+ 切手に かかる うすい 消印(ひらく 日)。
/// 紙の 粒子は 1回 だけ 描いた 絵(ZeroPaperTextureV172)。名前は ふつうの ゴシック 太字(ユーザーの 決定 2026-12-08 ・ 明朝に しない)
struct ZeroEnvelopeV172: View {
    var state: ZeroFriendsStateV172.State
    var myName: String
    var now: Date
    var k: CGFloat = 1
    /// S110:はじめて 画面に 入った 時の 登場(0人の Home だけ ・ 夜の 封筒は しない)
    var intro: Bool = false
    var onInvite: () -> Void
    var onInbox: () -> Void

    @Environment(\.ltOnScreen) private var onScreen
    @State private var stage: ZeroEnvelopeIntroS110.Stage

    init(state: ZeroFriendsStateV172.State, myName: String, now: Date, k: CGFloat = 1, intro: Bool = false, onInvite: @escaping () -> Void, onInbox: @escaping () -> Void) {
        self.state = state; self.myName = myName; self.now = now; self.k = k; self.intro = intro; self.onInvite = onInvite; self.onInbox = onInbox
        let plays = ZeroEnvelopeIntroS110.shouldPlay(intro: intro, reduceMotion: UIAccessibility.isReduceMotionEnabled, alreadyPlayed: ZeroEnvelopeIntroS110.played)
        _stage = State(initialValue: plays ? .hidden : .done)
    }

    private var m: ZeroFriendsLayoutV172.Metrics { .init(k: k, heading: 0) }
    private typealias I = ZeroEnvelopeIntroS110

    var body: some View {
        Button { state.inbox ? onInbox() : onInvite() } label: {
            ZeroEnvelopeLayerV172(inbox: state.inbox, name: myName, k: k,
                                postmark: ZeroFriendsStateV172.postmark(ZeroFriendsStateV172.stampDate(now: now, left: state.left)), intro: stage)
                .frame(width: m.envW, height: m.envH)
                .contentShape(Rectangle())
        }
        .buttonStyle(ZeroEnvelopePressV172())
        .padding(.top, m.room)
        .scaleEffect(I.paperScale(stage))
        .rotationEffect(.degrees(ZeroFriendsLayoutV172.tilt + I.paperExtraTilt(stage)))
        .offset(y: I.paperOffset(stage))
        .opacity(I.paperOpacity(stage))
        .frame(maxWidth: .infinity)
        .accessibilityLabel(ZeroFriendsStateV172.cta(inbox: state.inbox))
        .accessibilityHint(ZeroFriendsStateV172.hint(inbox: state.inbox))
        .accessibilityIdentifier("zero.envelope")
        .task(id: onScreen) { await playIntro() }
    }

    /// 画面に 入った 時に 1回(画面の 外では 始めない ・ とちゅうで 外れたら 置いた 形に して 終わる)
    private func playIntro() async {
        guard stage == .hidden, onScreen else { return }
        I.played = true
        do {
            withAnimation(I.settle) { stage = .settled }
            try await Task.sleep(for: .seconds(I.sealAt))
            withAnimation(I.seal) { stage = .sealed }
            Haptics.play(I.sealHaptic)
            try await Task.sleep(for: .seconds(I.stampAt - I.sealAt))
            withAnimation(I.stamp) { stage = .stamped }
            Haptics.play(I.stampHaptic)
            try await Task.sleep(for: .seconds(I.sheenAt - I.stampAt))
            withAnimation(I.sheen) { stage = .done }
        } catch {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { stage = .done }
        }
    }
}

/// 押した 瞬間に 振動 1つ。しずむ ・ 影 ・ 封蝋の 動きは 絵の 中で 押した 状態を 読む(視差効果を減らす では 切りかえ だけ)
struct ZeroEnvelopePressV172: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.envelopePressedV172, configuration.isPressed)
            .animation(ZeroEnvelopeMotionV172.press(reduceMotion: reduceMotion), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.play(.invitePress) }
            }
    }
}
private struct EnvelopePressedKeyV172: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var envelopePressedV172: Bool { get { self[EnvelopePressedKeyV172.self] } set { self[EnvelopePressedKeyV172.self] = newValue } } }

/// 閉じた 封筒の 絵:机に 落ちる 影 → 紙(ポケットの 折り ・ 閉じた ふた)→ 封蝋 ・ 切手 ・ 消印 ・ FROM / TO
struct ZeroEnvelopeLayerV172: View {
    var inbox: Bool
    var name: String
    var k: CGFloat
    /// 消印の 日付(空なら 出さない)
    var postmark: String = ""
    /// S110:登場の 段(封蝋 ・ 消印 ・ 光)。ふだんは done
    var intro: ZeroEnvelopeIntroS110.Stage = .done
    @Environment(\.envelopePressedV172) private var pressed

    /// ふたの 深さ(封蝋は この 先に のる)
    /// 段階69:0.52 → 0.48(小さな 封筒でも 封蝋が 宛名に かからない)
    static let flapDepth: CGFloat = 0.48
    /// 紙の 角丸
    static let corner: CGFloat = 3
    private var paperShape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.corner, style: .continuous) }
    /// 閉じた ふた:上は 光、先は 少し 沈む
    static let flapLight: [Gradient.Stop] = [
        Gradient.Stop(color: .white.opacity(0.35), location: 0), Gradient.Stop(color: .white.opacity(0), location: 0.35),
        Gradient.Stop(color: LTColor.chekiInkV169.opacity(0.07), location: 1),
    ]
    /// ポケットの 左右の 三角:折り目(まんなか)に 向かって 少し 沈む
    static let sideShade: [Gradient.Stop] = [
        Gradient.Stop(color: LTColor.chekiInkV169.opacity(0.015), location: 0), Gradient.Stop(color: LTColor.chekiInkV169.opacity(0.075), location: 0.36),
        Gradient.Stop(color: LTColor.chekiInkV169.opacity(0.075), location: 0.64), Gradient.Stop(color: LTColor.chekiInkV169.opacity(0.015), location: 1),
    ]
    /// 折りが 消えて いく 所(上 → 下 ・ 宛名の 上で 消える)
    static let foldFade: [Gradient.Stop] = [
        Gradient.Stop(color: .black, location: 0.42), Gradient.Stop(color: .black.opacity(0), location: 0.7),
    ]
    /// 紙の ゆるい 反りに 当たる 光の 帯(左上 → 右下)
    static let curlSheen: [Gradient.Stop] = [
        Gradient.Stop(color: .white.opacity(0), location: 0.3), Gradient.Stop(color: .white.opacity(0.16), location: 0.55),
        Gradient.Stop(color: .white.opacity(0), location: 0.8),
    ]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let flapH = h * Self.flapDepth
            let sink = pressed ? ZeroEnvelopeMotionV172.sink : 0
            ZStack(alignment: .topLeading) {
                // 机に 落ちる 遠い 影(ぼかしは 決まった 半径 ・ 押すと 不透明度 だけ 下げる ・ 紙と 一緒に しずまない)
                paperShape.fill(.black).blur(radius: 22 * k).offset(y: 18 * k).padding(.horizontal, 6 * k)
                    .opacity(pressed ? ZeroEnvelopeMotionV172.shadowPressed : ZeroEnvelopeMotionV172.shadowRest)
                ZStack(alignment: .topLeading) {
                    pocket.shadow(color: .black.opacity(0.55), radius: 1.2, y: 1)                     // 近い 影(紙の 厚み)
                    flap.frame(height: flapH)
                    ZeroSealV172(k: k)
                        .scaleEffect(ZeroEnvelopeIntroS110.sealScale(intro)).opacity(ZeroEnvelopeIntroS110.sealOpacity(intro))
                        .position(x: w / 2, y: flapH - 2 * k).offset(y: pressed ? -ZeroEnvelopeMotionV172.sealLift : 0)
                    ZeroStampV172(k: k).position(x: w - 36 * k, y: 36 * k)
                    if !postmark.isEmpty {
                        // 消印:輪の まんなかが 切手の 左下に かかる(輪 + 波線 = 1つの 印)
                        ZeroPostmarkV172(date: postmark, k: k)
                            .scaleEffect(ZeroEnvelopeIntroS110.stampScale(intro)).opacity(ZeroEnvelopeIntroS110.stampOpacity(intro))
                            .position(x: w - 83 * k, y: 56 * k)
                    }
                    address(w: w, h: h)
                    sheen(w: w, h: h)
                }
                .offset(y: sink)
            }
        }
    }

    /// S110:紙の 上を 1回 だけ すべる 光(位置 だけ 動かす ・ 紙の 形で 切る ・ 終わると 右の 外)
    private func sheen(w: CGFloat, h: CGFloat) -> some View {
        LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.38), location: 0.5), .init(color: .white.opacity(0), location: 1)],
                       startPoint: .leading, endPoint: .trailing)
            .frame(width: w * 0.32, height: h * 1.6)
            .rotationEffect(.degrees(18))
            .offset(x: ZeroEnvelopeIntroS110.sheenX(intro) * w)
            .frame(width: w, height: h)
            .clipShape(paperShape)
            .blendMode(.softLight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 封筒の 体:左右の 三角は 折り目に 向かって 少し 沈み、下の ふたは 上から 光。折り目は やわらかい 影 + 光の 線。
    /// 紙の ふちは 上が 明るく 下が 暗い(厚み)。右下へ うすい 光の 帯(紙の ゆるい 反り)
    private var pocket: some View {
        ZStack {
            ZeroEnvelopePaperV172(tone: .front)
            // 折り(左右の 三角 ・ 折り目)は 下へ 行くほど 消える:宛名は 何も ない 紙の 上に のる
            ZStack {
                ZeroPocketSidesV172().fill(LinearGradient(stops: Self.sideShade, startPoint: .leading, endPoint: .trailing))
                ZeroPocketFoldsV172().stroke(LTColor.chekiInkV169.opacity(0.16), lineWidth: 1.6).blur(radius: 1.2)
                ZeroPocketFoldsV172().stroke(.white.opacity(0.75), lineWidth: 0.6).offset(y: 0.8)
                ZeroPocketFoldsV172().stroke(LTColor.chekiInkV169.opacity(0.1), lineWidth: 0.4)
            }
            .mask { LinearGradient(stops: Self.foldFade, startPoint: .top, endPoint: .bottom) }
            LinearGradient(stops: Self.curlSheen, startPoint: .topLeading, endPoint: .bottomTrailing)
            paperShape.strokeBorder(LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0.2), LTColor.chekiInkV169.opacity(0.2)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
        }
        .clipShape(paperShape)
    }

    /// 閉じた ふた:上は 光、先は 少し 沈む。ふたの 下に やわらかい 影(1回 だけ ぼかす ・ 動かさない)
    private var flap: some View {
        ZStack(alignment: .top) {
            ZeroFlapShapeV172().fill(LTColor.chekiInkV169.opacity(0.26)).blur(radius: 4).offset(y: 3)
            ZeroEnvelopePaperV172(tone: .flap)
                .overlay { LinearGradient(stops: Self.flapLight, startPoint: .top, endPoint: .bottom) }
                .clipShape(ZeroFlapShapeV172())
                .overlay { ZeroFlapShapeV172().stroke(.white.opacity(0.7), lineWidth: 0.6) }
        }
    }

    /// 宛名の 字は 封筒と 同じ 割合で 縮む(段階69:下限で 字だけ 大きく のこり、封蝋に かかって いた)
    static func nameSize(_ k: CGFloat) -> CGFloat { 17.5 * k }
    static func toSize(_ k: CGFloat) -> CGFloat { 14 * k }
    /// 封蝋の 下の はし(封筒の 高さ h に 対して)。宛名は この 下に のる
    static func sealBottom(h: CGFloat, k: CGFloat) -> CGFloat { h * flapDepth - 2 * k + 24 * k }

    /// 宛名書き:FROM / TO は 小さな 大文字(字間 広め)・ 名前は ふつうの ゴシック 太字(SF Pro + ヒラギノ)・ 細い 罫線
    private func address(w: CGFloat, h: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8 * k) {
            line(LTCopy.zeroEnvelopeFrom) {
                Text(name.isEmpty ? String(localized: "じぶん") : name).font(LTFont.fixed(Self.nameSize(k), weight: .bold)).tracking(-0.2)
                    .foregroundStyle(LTColor.chekiInkV169)
            }
            line(LTCopy.zeroEnvelopeTo) {
                Text(ZeroFriendsStateV172.toLine(inbox: inbox)).font(LTFont.fixed(Self.toSize(k), weight: inbox ? .bold : .medium))
                    .foregroundStyle(inbox ? LTColor.chekiInkV169 : LTColor.paperInk2)
                    .contentTransition(.opacity)
            }
        }
        .padding(.leading, 24 * k).padding(.trailing, 28 * k).padding(.bottom, 18 * k)
        .frame(width: w, height: h, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func line<V: View>(_ key: String, @ViewBuilder _ v: () -> V) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            Text(key).font(LTFont.fixed(11, weight: .bold)).tracking(2).foregroundStyle(LTColor.paperLabel)      // 飾りの字(読み上げは 封筒の ボタン)
                .fixedSize().frame(width: max(50, 46 * k), alignment: .leading)        // SE でも FROM が 名前に つかない
            v().lineLimit(1).minimumScaleFactor(0.7).padding(.leading, 2).padding(.bottom, 5 * k)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(LTColor.paperInk2.opacity(0.3)).frame(height: 0.5) }
        }
    }
}

/// 封筒の 紙:クリームの 縦の 階調 + 1回 だけ 描いた 粒子と 繊維の 絵を 敷く(毎コマ 計算しない)+ 角の うすい 陰。
/// ふた(.flap)は 先まで 明るい。ZeroPaperV172(Trip の パス)は そのまま
struct ZeroEnvelopePaperV172: View {
    enum Tone { case front, flap }
    var tone: Tone
    static let sheetStops: [Gradient.Stop] = [
        Gradient.Stop(color: LTColor.paperTopV169, location: 0), Gradient.Stop(color: LTColor.paperMidV169, location: 0.55),
        Gradient.Stop(color: LTColor.paperBottomV169, location: 1),
    ]
    static let flapStops: [Gradient.Stop] = [
        Gradient.Stop(color: LTColor.paperTopV169, location: 0), Gradient.Stop(color: LTColor.paperTopV169, location: 0.25),
        Gradient.Stop(color: LTColor.paperMidV169, location: 1),
    ]
    var body: some View {
        ZStack {
            LinearGradient(stops: tone == .flap ? Self.flapStops : Self.sheetStops, startPoint: .top, endPoint: .bottom)
            Image(uiImage: ZeroPaperTextureV172.grain).resizable(resizingMode: .tile)
            RadialGradient(colors: [.clear, LTColor.chekiInkV169.opacity(0.08)], center: UnitPoint(x: 0.4, y: 0.12), startRadius: 90, endRadius: 360)
        }
        .allowsHitTesting(false)
    }
}

/// 紙の 絵(1回 だけ 描いて 並べて 敷く ・ 決まった 乱数 ・ ふちで つながる)
enum ZeroPaperTextureV172 {
    /// 粒子(濃い 点 ・ 明るい 点)と 短い 繊維。120pt 四方
    @MainActor static let grain: UIImage = render(side: 120) { c, s in
        var rng = ZeroLCGV172(seed: 0x51A7_7A6E)
        let ink = UIColor(LTColor.chekiInkV169)
        for _ in 0..<1100 {
            let x = rng.next() * s, y = rng.next() * s, r = 0.22 + rng.next() * 0.4
            let light = rng.next() < 0.3
            let color = light ? UIColor.white.withAlphaComponent(0.4) : ink.withAlphaComponent(0.05 + rng.next() * 0.09)
            wrap(c, s, x, y) { c.setFillColor(color.cgColor); c.fillEllipse(in: CGRect(x: $0 - r, y: $1 - r, width: r * 2, height: r * 2)) }
        }
        for _ in 0..<70 {
            let x = rng.next() * s, y = rng.next() * s, len = 2.5 + rng.next() * 6, a = rng.next() * .pi * 2, bend = (rng.next() - 0.5) * 2
            let color = ink.withAlphaComponent(0.05 + rng.next() * 0.04)
            wrap(c, s, x, y) { px, py in
                c.setStrokeColor(color.cgColor); c.setLineWidth(0.35); c.setLineCap(.round)
                c.move(to: CGPoint(x: px, y: py))
                c.addQuadCurve(to: CGPoint(x: px + cos(a) * len, y: py + sin(a) * len),
                               control: CGPoint(x: px + cos(a) * len / 2 - sin(a) * bend, y: py + sin(a) * len / 2 + cos(a) * bend))
                c.strokePath()
            }
        }
    }

    private static func render(side: CGFloat, _ draw: (CGContext, CGFloat) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).image { draw($0.cgContext, side) }
    }
    /// ふちに かかる 物は 反対の ふちにも 描く(並べた 時に 継ぎ目が 出ない)
    private static func wrap(_ c: CGContext, _ s: CGFloat, _ x: CGFloat, _ y: CGFloat, _ body: (CGFloat, CGFloat) -> Void) {
        for dx in [-s, 0, s] { for dy in [-s, 0, s] { body(x + dx, y + dy) } }
    }
}

/// 決まった 乱数(毎回 同じ 絵に なる)
struct ZeroLCGV172 {
    var seed: UInt64
    mutating func next() -> CGFloat {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return CGFloat((seed >> 33) & 0xFF_FFFF) / CGFloat(0xFF_FFFF)
    }
}

/// 消印:2重の 細い 輪 + ひらく 日(月.日)+ 左へ 流れる 3本の 波線。インクは うすく 掛け合わせ(下の 切手が 透ける)、かすれて 左ほど 消える
struct ZeroPostmarkV172: View {
    var date: String
    var k: CGFloat = 1
    var body: some View {
        let d = 46 * k
        HStack(spacing: 0) {
            ZeroWaveLinesV172().stroke(LTColor.paperInk2, style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
                .frame(width: 50 * k, height: d * 0.6)
                .mask { LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing) }
            ZStack {
                Circle().strokeBorder(LTColor.paperInk2, lineWidth: 0.9)
                Circle().strokeBorder(LTColor.paperInk2, lineWidth: 0.5).padding(3.2 * k)
                VStack(spacing: 2.5 * k) {
                    Rectangle().fill(LTColor.paperInk2).frame(width: d * 0.4, height: 0.5)
                    Text(date).font(LTFont.fixed(max(9.5, 10.5 * k), weight: .bold)).monospacedDigit().tracking(0.4)
                        .foregroundStyle(LTColor.paperInk2).lineLimit(1).minimumScaleFactor(0.7)      // 飾りの字(消印)
                    Rectangle().fill(LTColor.paperInk2).frame(width: d * 0.4, height: 0.5)
                }
            }
            .frame(width: d, height: d)
        }
        .mask { LinearGradient(colors: [.black, .black.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing) }
        .opacity(0.6)
        .blendMode(.multiply)
        .rotationEffect(.degrees(-9))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 消印の 波線(決まった 形)
struct ZeroWaveLinesV172: Shape {
    var lines = 3
    func path(in r: CGRect) -> Path {
        var p = Path()
        let gap = r.height / CGFloat(lines + 1), seg = r.width / 4, amp = gap * 0.3
        for i in 1...lines {
            let y0 = r.minY + gap * CGFloat(i)
            var x = r.minX, up = true
            p.move(to: CGPoint(x: x, y: y0))
            while x < r.maxX - 0.5 {
                let nx = min(r.maxX, x + seg)
                p.addQuadCurve(to: CGPoint(x: nx, y: y0), control: CGPoint(x: (x + nx) / 2, y: y0 + (up ? -amp : amp)))
                x = nx; up.toggle()
            }
        }
        return p
    }
}

/// 紙(クリームの 縦の 階調 ・ 細かな 粒子 ・ 上の 光 ・ ふちの うすい 陰)。shade で 裏 ・ ふたの 暗さを かえる
struct ZeroPaperV172: View {
    var shade: Double = 1
    var sheen = false
    var body: some View {
        ZStack {
            LinearGradient(stops: [.init(color: LTColor.paperTopV169, location: 0), .init(color: LTColor.paperMidV169, location: 0.55), .init(color: LTColor.paperBottomV169, location: 1)], startPoint: .top, endPoint: .bottom)
            ZeroGrainV172().opacity(0.55)
            RadialGradient(colors: [.clear, LTColor.chekiInkV169.opacity(0.09)], center: UnitPoint(x: 0.42, y: 0.1), startRadius: 80, endRadius: 380)
            if sheen { LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0), LTColor.chekiInkV169.opacity(0.06)], startPoint: .top, endPoint: .bottom) }
            if shade < 1 { Color.black.opacity(1 - shade) }
        }
    }
}

/// 粒子:決まった 点を 1回 だけ 描く(毎コマ 計算しない ・ 乱数を 使わない)。濃い 点と 明るい 点の 2つで 紙の 繊維に
struct ZeroGrainV172: View {
    static let dots: [(CGFloat, CGFloat, CGFloat)] = (0..<320).map { i in
        let a = CGFloat((i * 7919) % 1000) / 1000, b = CGFloat((i * 104_729) % 997) / 997, r = CGFloat((i * 31) % 5) / 10 + 0.3
        return (a, b, r)
    }
    var body: some View {
        Canvas { c, s in
            for (i, d) in Self.dots.enumerated() {
                let light = i % 3 == 0
                c.fill(Path(ellipseIn: CGRect(x: d.0 * s.width, y: d.1 * s.height, width: d.2, height: d.2)),
                       with: .color(light ? Color.white.opacity(0.5) : LTColor.chekiInkV169.opacity(0.2)))
            }
        }
        .drawingGroup().allowsHitTesting(false)
    }
}

/// ふた:上の 辺 → まんなか(先は 少し 丸める)
struct ZeroFlapShapeV172: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX + r.width * 0.035, y: r.maxY - r.height * 0.035))
        p.addQuadCurve(to: CGPoint(x: r.midX - r.width * 0.035, y: r.maxY - r.height * 0.035), control: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// ポケットの 折り目(左右の 下の 角へ)
struct ZeroPocketFoldsV172: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.40))
        p.move(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX - r.width * 0.36, y: r.minY + r.height * 0.40))
        return p
    }
}

/// ポケットの 左右の 三角(下の ふたより 1段 奥 = うすく 暗い)
struct ZeroPocketSidesV172: Shape {
    func path(in r: CGRect) -> Path {
        let tip = CGPoint(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.40)
        let tipR = CGPoint(x: r.maxX - r.width * 0.36, y: tip.y)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: tip); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: tipR); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath()
        return p
    }
}

/// 封蝋(控えめな 黒):少し いびつな ふち(ろうが 流れた 形)・ 盛り上がった 外の 輪 ・ 押した 内の 輪 ・ 左上の 光 ・ 刻印 9:00(セリフ = 大きな 数字)
struct ZeroSealV172: View {
    var k: CGFloat = 1
    var body: some View {
        let d = 48 * k
        ZStack {
            // ろう:外の ふちは 左上が 明るく 右下が 暗い(盛り上がり)
            ZeroWaxShapeV172().fill(RadialGradient(stops: [.init(color: LTColor.sealRimV172, location: 0), .init(color: LTColor.chekiInkV169, location: 0.55),
                                                            .init(color: LTColor.windowLoV172, location: 1)],
                                                    center: UnitPoint(x: 0.36, y: 0.3), startRadius: 0, endRadius: d * 0.75))
            ZeroWaxShapeV172().stroke(LinearGradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.75)
            // 盛り上がった ふちの 粒(印の ふち ・ ごく うすく)
            ZeroBeadRingV172(count: 30, bead: 0.5 * k).fill(.white.opacity(0.13)).frame(width: d * 0.84, height: d * 0.84)
            // 押した 内の 輪(へこみ:上が 暗く 下が 明るい)
            Circle().fill(LinearGradient(colors: [LTColor.windowLoV172, LTColor.chekiInkV169, LTColor.sealRimV172.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                .frame(width: d * 0.68, height: d * 0.68)
            Circle().strokeBorder(LinearGradient(colors: [.black.opacity(0.75), .white.opacity(0.2)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .frame(width: d * 0.68, height: d * 0.68)
            // 左上の 光:ふちに 沿った 細い 三日月(1回 だけ 描く ・ 動かさない)
            Circle().trim(from: 0.56, to: 0.74).stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.3 * k, lineCap: .round))
                .frame(width: d * 0.86, height: d * 0.86).blur(radius: 0.5)
            // 刻印:へこんだ 字(下に 光 ・ 上に 影)
            Text("9:00").font(LTFont.serif(max(15, 17 * k))).foregroundStyle(LTColor.paperMidV169.opacity(0.78))
                .shadow(color: .white.opacity(0.14), radius: 0, y: 0.75)
                .shadow(color: .black.opacity(0.9), radius: 0, y: -0.75)
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.35), radius: 0.5, y: 0.75)
        .shadow(color: .black.opacity(0.4), radius: 3, y: 2.5)
        .accessibilityHidden(true)
    }
}

/// ろうの 形:円に ごく 小さな うねり(決まった 形 ・ 毎コマ 計算しない)
struct ZeroWaxShapeV172: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), base = min(r.width, r.height) / 2
        var p = Path()
        let n = 72
        for i in 0...n {
            let t = Double(i) / Double(n) * 2 * .pi
            let rr = base * (0.975 + 0.012 * sin(t * 5 + 0.7) + 0.008 * sin(t * 11 + 2.1))
            let pt = CGPoint(x: c.x + rr * cos(t), y: c.y + rr * sin(t))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// 封蝋の ふちの 粒(円の 上に 小さな 丸を 等間隔 ・ 決まった 形)
struct ZeroBeadRingV172: Shape {
    var count: Int
    var bead: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), rad = min(r.width, r.height) / 2 - bead
        for i in 0..<count {
            let t = Double(i) / Double(count) * 2 * .pi
            p.addEllipse(in: CGRect(x: c.x + rad * cos(t) - bead, y: c.y + rad * sin(t) - bead, width: bead * 2, height: bead * 2))
        }
        return p
    }
}

/// 切手(ライムは ここ だけ ・ Lattag の #):白い 紙に ミシン目の ふち ・ ライムの 図柄(上に 刷りの つや)・ 細い 内わく ・ 少し 傾ける
struct ZeroStampV172: View {
    var k: CGFloat = 1
    var body: some View {
        let w = 38 * k, h = 46 * k, inset = 3.5 * k
        ZStack {
            LTColor.paperTopV169
            Rectangle().fill(LTColor.lime).padding(inset)
            LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0), LTColor.limeInk.opacity(0.06)], startPoint: .top, endPoint: .bottom).padding(inset)
            Rectangle().strokeBorder(LTColor.limeInk.opacity(0.35), lineWidth: 0.5).padding(inset + 2.5 * k)
            Text("#").font(LTFont.fixed(19 * k, weight: .heavy)).foregroundStyle(LTColor.limeInk)
        }
        .frame(width: w, height: h)
        .clipShape(ZeroPerforationV172(hole: 1.6 * k, pitch: 4.6 * k))
        .shadow(color: .black.opacity(0.3), radius: 0.6, y: 0.6)
        .shadow(color: .black.opacity(0.12), radius: 2.5, y: 1.5)
        .rotationEffect(.degrees(4))
        .accessibilityHidden(true)
    }
}

/// ミシン目:四角から ふちの 小さな 半円を ぬく(Path の 引き算 ・ 1回 だけ)
struct ZeroPerforationV172: Shape {
    var hole: CGFloat
    var pitch: CGFloat
    func path(in r: CGRect) -> Path {
        var holes = Path()
        func row(from a: CGPoint, to b: CGPoint) {
            let len = hypot(b.x - a.x, b.y - a.y)
            let n = max(2, Int((len / pitch).rounded()))
            for i in 0...n {
                let t = CGFloat(i) / CGFloat(n)
                let x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t
                holes.addEllipse(in: CGRect(x: x - hole, y: y - hole, width: hole * 2, height: hole * 2))
            }
        }
        row(from: CGPoint(x: r.minX, y: r.minY), to: CGPoint(x: r.maxX, y: r.minY))
        row(from: CGPoint(x: r.minX, y: r.maxY), to: CGPoint(x: r.maxX, y: r.maxY))
        row(from: CGPoint(x: r.minX, y: r.minY), to: CGPoint(x: r.minX, y: r.maxY))
        row(from: CGPoint(x: r.maxX, y: r.minY), to: CGPoint(x: r.maxX, y: r.maxY))
        return Path(r).subtracting(holes)
    }
}

/// 見出し:英語の セリフ(Instrument Serif)。斜体は 1語(together.)だけ。書体を 替える 時は ここ 1か所
struct ZeroFriendsHeadingV172: View {
    var size: CGFloat
    static func font(_ size: CGFloat, italic: Bool = false) -> Font { Typo.title(size, italic: italic) }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.24) {
            Text(LTCopy.zeroHeadingLead).font(Self.font(size))
            Text(LTCopy.zeroHeadingEm).font(Self.font(size, italic: true))
        }
        .tracking(-size * 0.01)
        .foregroundStyle(.white).lineLimit(1).fixedSize()
    }
}

// MARK: - Home の 覆い(GOOD MORNING を 出さない 判定に 使う)

/// Home の Host の シート ・ 全画面が 出て いる(Host が 入れる)
private struct HomeCoveredKeyV169: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var homeCoveredV169: Bool { get { self[HomeCoveredKeyV169.self] } set { self[HomeCoveredKeyV169.self] = newValue } }
}
