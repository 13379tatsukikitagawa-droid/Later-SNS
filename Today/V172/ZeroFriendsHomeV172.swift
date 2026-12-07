import SwiftUI
import UIKit
import CoreImage

// v172 C2:友だち 0人の Home = 封筒 + 封蝋(ユーザーの 決定 2026-12-07。v169 の まんなかの チェキ と［撮って招待］・ v159 の 舞台を 置きかえる)。
// 正解:Reference/v172/DESIGN_SPEC_v172_zero_friends_B.md と モック home0_C2.html。
// ・上から:見出し「Open it together.」+ 1行 → 封筒(撮る前 = ひらいて 自分の チェキ ・ 撮った後 = 閉じて 封蝋 9:00)→ 小さな 手がかり「タップして送る」
// ・封筒 全体 = よぶ シート(⑥ は お知らせ)、チェキ = 撮る。ボタンは 置かない。ライムは 切手 1つ
// ・くり返しの 動きは 無し。封が 閉じる 動きは 撮った 時に 1回(0.5秒 ・ 視差効果を減らす では 切りかえ)
// ・人数 ・ 名前 ・ 友だち前の 相手の 写真は 出さない

// MARK: - 状態(①〜⑥)

enum ZeroFriendsStateV172 {
    /// 左の チェキ:① 撮る前 ② 1〜2枚 撮った(封)③ 3枚 撮りきった(封)④ 9:00 後 ・ きのうの 1枚が まだ 封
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

    /// 左を 押した 時
    enum Tap: Equatable { case shoot, notYet, notYetFull }
    static func tap(_ l: Left) -> Tap {
        switch l {
        case .ready, .yesterday: .shoot
        case .sealed: .notYet
        case .full: .notYetFull
        }
    }
    static func isShootable(_ l: Left) -> Bool { tap(l) == .shoot }

    static func sub(_ l: Left) -> String {
        switch l {
        case .ready: LTCopy.zeroSub
        case .sealed, .full: LTCopy.zeroSubShot
        case .yesterday: LTCopy.zeroSubYesterday
        }
    }
    static func windowText(_ l: Left) -> String {
        switch l {
        case .ready: LTCopy.zeroChekiTap
        case .sealed, .full: LTCopy.zeroChekiSealed
        case .yesterday: LTCopy.zeroChekiYesterday
        }
    }
    static func a11y(_ l: Left) -> String {
        switch l {
        case .ready: LTCopy.zeroChekiA11yReady
        case .sealed, .full: LTCopy.zeroChekiA11ySealed
        case .yesterday: LTCopy.zeroChekiA11yYesterday
        }
    }
    /// 封筒を 押した 時の 名前(読み上げ)と 説明
    static func cta(inbox: Bool) -> String { inbox ? LTCopy.zeroCtaInbox : LTCopy.zeroCta }
    static func hint(inbox: Bool) -> String { inbox ? LTCopy.zeroHintInbox : LTCopy.zeroHint }
    /// TO の 欄(⑥ は「だれか来ています」・ 人数 ・ 名前は 出さない)
    static func toLine(inbox: Bool) -> String { inbox ? LTCopy.zeroEnvelopeToInbox : LTCopy.zeroEnvelopeToEmpty }
    /// 封筒の 下の 手がかり(点滅 しない)
    static func tapHint(inbox: Bool) -> String { inbox ? LTCopy.zeroEnvelopeTapInbox : LTCopy.zeroEnvelopeTap }
    /// 封筒が ひらいて チェキが 出て いる(撮れる 時)。撮った あと(② ③)は 閉じて 封蝋
    static func isOpen(_ l: Left) -> Bool { isShootable(l) }

    /// 窓の 右下の 日付(その 1枚が ひらく 日):きのうの 1枚 = きょう。ほか = 9:00 より 前なら きょう、後なら あした
    static func stampDate(now: Date, left: Left, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        if left == .yesterday || calendar.component(.hour, from: now) < 9 { return today }
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
    }
}

// MARK: - 置き方(SE 〜 Pro Max)

/// 見える 高さ H(上の バーの 下 〜 下の バーの 上)と 幅 から k を 決める。k = clamp(H ÷ 560, 0.82, 1.12)、幅は 左右 31 を のこす(傾けても 端に つかない)。
/// 入らない 時は k を 0.72 まで 下げる。のこりの 高さは 上と 下に 半分ずつ(見出し と 下の バー との 間を そろえる)
enum ZeroFriendsLayoutV172 {
    static let baseHeight: CGFloat = 560
    /// 封筒(見本 328×200)
    static let envW: CGFloat = 328, envH: CGFloat = 200
    /// ひらいた ふたと チェキが 封筒の 上に 出る ぶん(閉じた 時は 小さい)
    static let openRoom: CGFloat = 108, closedRoom: CGFloat = 20
    /// チェキ(窓 100 + ふち)
    static let chekiW: CGFloat = 112, chekiH: CGFloat = 164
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
        var chekiW: CGFloat { ZeroFriendsLayoutV172.chekiW * k }
        var chekiH: CGFloat { ZeroFriendsLayoutV172.chekiH * k }
        func room(open: Bool) -> CGFloat { (open ? ZeroFriendsLayoutV172.openRoom : ZeroFriendsLayoutV172.closedRoom) * k }
        /// 説明 → 封筒の 上の あき
        var gap: CGFloat { 24 * k }
        /// 封筒 → 手がかり の 1行
        var hintGap: CGFloat { 22 * k }
    }

    /// 字が ふつうの 大きさの 時の 高さ(見出し + 12 + 説明 20 + あき + ひらいた 封筒 + 手がかり + 上下の 最小の あき)
    static func required(_ m: Metrics) -> CGFloat {
        m.heading + 12 + 20 + m.gap + m.room(open: true) + m.envH + m.hintGap + 17 + minEdge * 2
    }

    /// 中身の 高さ(その 状態の 封筒 ・ 字が ふつうの 大きさ)。あきを 決める ために 使う
    static func content(_ m: Metrics, open: Bool) -> CGFloat {
        m.heading + 12 + 20 + m.room(open: open) + m.envH + m.hintGap + 17
    }

    /// 縦の あき(段階45):のこりを「見出しの 上 ・ 説明 → 封筒 ・ 手がかりの 下」の 3つに そろえて 分ける。
    /// まんなかは 24k 〜 64k(封筒と 見出しが はなれすぎない)。上と 下は のこりを 半分ずつ(Spacer)
    static let midMax: CGFloat = 64
    static func midGap(available h: CGFloat, _ m: Metrics, open: Bool) -> CGFloat {
        guard h > 0 else { return m.gap }
        let free = max(0, h - content(m, open: open) - minEdge * 2)
        return min(midMax * m.k, max(m.gap, free / 3))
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

/// 封が 閉じる 動き:撮った 時に 1回 だけ(0.5秒 ・ くり返さない ・ 視差効果を減らす では 切りかえ だけ)
enum ZeroEnvelopeMotionV172 {
    static let close = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5)
    static func animation(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : close }
    /// 押した 時:封筒は 2 しずみ、封蝋は 2 持ち上がる
    static let sink: CGFloat = 2, sealLift: CGFloat = 2
}

/// ② の 窓:自分の 写真を 1回 だけ ぼかして 使う(毎コマ 計算しない)
enum ZeroFriendsBlurV172 {
    @MainActor private static var cache: (ObjectIdentifier, UIImage)?
    private static let ci = CIContext()
    @MainActor static func sealed(_ src: UIImage) -> UIImage? {
        if let c = cache, c.0 == ObjectIdentifier(src) { return c.1 }
        guard let cg = src.cgImage else { return nil }
        let input = CIImage(cgImage: cg)
        let sigma = Double(max(cg.width, cg.height)) / 18
        let out = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
        guard let img = ci.createCGImage(out, from: input.extent) else { return nil }
        let u = UIImage(cgImage: img)
        cache = (ObjectIdentifier(src), u)
        return u
    }
}

// MARK: - 画面

struct ZeroFriendsHomeV172: View {
    var state: ZeroFriendsStateV172.State
    var myName: String
    var todayPhoto: UIImage?
    var now: Date
    var safeTop: CGFloat = 0
    var onShoot: () -> Void
    var onInvite: () -> Void
    var onInbox: () -> Void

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
    private var open: Bool { ZeroFriendsStateV172.isOpen(state.left) }

    var body: some View {
        let m = ZeroFriendsLayoutV172.metrics(available: available, width: visible.width > 0 ? visible.width : 390)
        VStack(spacing: 0) {
            Spacer(minLength: ZeroFriendsLayoutV172.minEdge)
            header(m)
            Color.clear.frame(height: ZeroFriendsLayoutV172.midGap(available: available, m, open: open))
            ZeroEnvelopeV172(state: state, myName: myName, todayPhoto: todayPhoto, now: now, k: m.k,
                             onShoot: onShoot, onInvite: onInvite, onInbox: onInbox)
            Text(ZeroFriendsStateV172.tapHint(inbox: state.inbox)).font(LTFont.ui(13, weight: .semibold)).tracking(0.4).foregroundStyle(LTColor.ink2)
                .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center).padding(.horizontal, 24).padding(.top, m.hintGap)
                .accessibilityHidden(true)                                                  // 封筒の ボタンの 説明で 読む
            Spacer(minLength: ZeroFriendsLayoutV172.minEdge)
        }
        .animation(ZeroEnvelopeMotionV172.animation(reduceMotion: reduceMotion), value: open)
        .frame(maxWidth: .infinity)
        .frame(minHeight: available > 0 ? available : nil)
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

// MARK: - 封筒(C2 ・ 撮る前 = ひらいて チェキ ・ 撮った後 = 閉じて 封蝋 9:00)

/// 押せる 所は 2つ:封筒 全体(よぶ シート ・ ⑥ は お知らせ)と、ひらいて いる 時の チェキ(撮る)。
/// かざりは 封蝋(控えめな 黒)と ライムの 切手(# ・ この 画面の ライムは これ 1つ)
struct ZeroEnvelopeV172: View {
    var state: ZeroFriendsStateV172.State
    var myName: String
    var todayPhoto: UIImage?
    var now: Date
    var k: CGFloat = 1
    var onShoot: () -> Void
    var onInvite: () -> Void
    var onInbox: () -> Void

    @State private var pressed = false
    private var open: Bool { ZeroFriendsStateV172.isOpen(state.left) }
    private var m: ZeroFriendsLayoutV172.Metrics { .init(k: k, heading: 0) }
    private var primary: () -> Void { state.inbox ? onInbox : onInvite }

    var body: some View {
        ZStack(alignment: .top) {
            // ① 裏 と ひらいた ふた(絵 だけ。押す 所は ③ の 前 と ② の チェキ)
            ZeroEnvelopeLayerV172(part: .back, open: open, inbox: state.inbox, name: myName, k: k).frame(width: m.envW, height: m.envH)
                .offset(y: pressed ? ZeroEnvelopeMotionV172.sink : 0)
                .padding(.top, m.room(open: open))
                .allowsHitTesting(false).accessibilityHidden(true)

            // ② チェキ:ひらいて いる 時は 封筒の 口から 出て いて 押すと 撮る。閉じると 封筒の 中へ(offset だけ)
            if open {
                Button { onShoot() } label: {
                    ZeroChekiV172(left: state.left, name: myName, photo: todayPhoto, stamp: CoverRulesV161.stamp(ZeroFriendsStateV172.stampDate(now: now, left: state.left)), k: k)
                        .frame(width: m.chekiW, height: m.chekiH)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleV147(scale: 0.97))
                .rotationEffect(.degrees(-4))
                .padding(.top, m.room(open: true) - 78 * k)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ZeroFriendsStateV172.a11y(state.left))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("zero.cheki")
                .transition(.offset(y: 96 * k).combined(with: .opacity))
            }

            // ③ 前(ポケット ・ 閉じた ふた ・ 封蝋 ・ 切手 ・ FROM / TO)。ひらいて いる 時は V の 切れこみを 押しても チェキに とどく
            Button { primary() } label: {
                ZeroEnvelopeLayerV172(part: .front, open: open, inbox: state.inbox, name: myName, k: k)
                    .frame(width: m.envW, height: m.envH)
                    .environment(\.envelopePressedV172, pressed)
                    .contentShape(open ? AnyShape(ZeroPocketShapeV172()) : AnyShape(Rectangle()))
            }
            .buttonStyle(ZeroEnvelopePressV172 { pressed = $0 })
            .offset(y: pressed ? ZeroEnvelopeMotionV172.sink : 0)
            .padding(.top, m.room(open: open))
            .accessibilityLabel(ZeroFriendsStateV172.cta(inbox: state.inbox))
            .accessibilityHint(ZeroFriendsStateV172.hint(inbox: state.inbox))
            .accessibilityIdentifier("zero.envelope")
        }
        .rotationEffect(.degrees(ZeroFriendsLayoutV172.tilt))
        .frame(maxWidth: .infinity)
    }
}

/// 押した 瞬間に 振動 1つ。しずむ 動きは 封筒 全体(裏 と 前)で そろえる
struct ZeroEnvelopePressV172: ButtonStyle {
    var onPress: (Bool) -> Void = { _ in }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.play(.invitePress) }
                withAnimation(.easeOut(duration: 0.12)) { onPress(pressed) }
            }
    }
}
private struct EnvelopePressedKeyV172: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var envelopePressedV172: Bool { get { self[EnvelopePressedKeyV172.self] } set { self[EnvelopePressedKeyV172.self] = newValue } } }

/// 封筒の 絵。裏(裏 ・ ひらいた ふた)と 前(ポケット ・ 閉じた ふた ・ 封蝋 ・ 切手 ・ FROM / TO)に 分けて、間に チェキを はさむ
struct ZeroEnvelopeLayerV172: View {
    enum Part { case back, front }
    var part: Part
    var open: Bool
    var inbox: Bool
    var name: String
    var k: CGFloat
    @Environment(\.envelopePressedV172) private var pressed

    /// ふたの 深さ(封蝋は この 先に のる)
    static let flapDepth: CGFloat = 0.52

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let flapH = h * Self.flapDepth
            ZStack(alignment: .topLeading) {
                if part == .back {
                    // 裏:紙の ふちに 細い 影の 線 + 下へ 落ちる 影(近い 影 と 遠い 影の 2つ)
                    ZeroPaperV172(shade: 0.86).clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
                        .shadow(color: .black.opacity(0.6), radius: 22, y: 18)
                    // ひらいた ふたの 内がわ:折り目に 近い ほど 少し 暗い
                    ZStack {
                        ZeroPaperV172(shade: 0.9)
                        LinearGradient(colors: [LTColor.chekiInkV169.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom)
                    }
                    .clipShape(ZeroFlapShapeV172()).frame(height: flapH)
                    .scaleEffect(x: 1, y: -1, anchor: .top).opacity(open ? 1 : 0)
                } else {
                    // ポケット:左右の 三角と 下の ふたを うすく 塗りわけ、折り目は 影の 線 + 光の 線(紙の 段)
                    ZeroPaperV172(shade: 1).clipShape(ZeroPocketShapeV172())
                        .overlay { ZeroPocketSidesV172().fill(LTColor.chekiInkV169.opacity(0.035)) }
                        .overlay { ZeroPocketFoldsV172().stroke(.white.opacity(0.55), lineWidth: 0.75).offset(y: 0.75) }
                        .overlay { ZeroPocketFoldsV172().stroke(LTColor.chekiInkV169.opacity(0.13), lineWidth: 0.5) }
                        .overlay { RoundedRectangle(cornerRadius: 2.5, style: .continuous).strokeBorder(LTColor.paperBottomV169, lineWidth: 0.5) }
                    // 閉じた ふた:ふたの 下に 落ちる やわらかい 影(ふちから 少し だけ)
                    ZStack(alignment: .top) {
                        ZeroFlapShapeV172().fill(LTColor.chekiInkV169.opacity(0.22)).blur(radius: 3).offset(y: 2.5)
                        ZeroPaperV172(shade: 1, sheen: true).clipShape(ZeroFlapShapeV172())
                            .overlay { ZeroFlapShapeV172().stroke(.white.opacity(0.5), lineWidth: 0.5) }
                    }
                    .frame(height: flapH)
                    .scaleEffect(x: 1, y: open ? -1 : 1, anchor: .top).opacity(open ? 0 : 1)
                    ZeroSealV172(k: k).position(x: w / 2, y: flapH - 2 * k).offset(y: pressed ? -ZeroEnvelopeMotionV172.sealLift : 0)
                        .opacity(open ? 0 : 1)
                    ZeroStampV172(k: k).position(x: w - 36 * k, y: 36 * k).opacity(open ? 0 : 1)
                    address(w: w, h: h)
                }
            }
        }
    }

    /// 宛名書き:FROM / TO は 小さな ゴシック(字間 控えめ)・ 名前は 明朝 ・ TO の 1行は 細めの インクの 色
    private func address(w: CGFloat, h: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 9 * k) {
            line(LTCopy.zeroEnvelopeFrom) {
                Text(name.isEmpty ? "じぶん" : name).font(LTFont.mincho(19 * k)).foregroundStyle(LTColor.chekiInkV169)
            }
            line(LTCopy.zeroEnvelopeTo) {
                Text(ZeroFriendsStateV172.toLine(inbox: inbox)).font(LTFont.fixed(max(13, 14 * k), weight: inbox ? .semibold : .regular))
                    .tracking(0.3 * k)
                    .foregroundStyle(inbox ? LTColor.chekiInkV169 : LTColor.paperInk2)
            }
        }
        .padding(.leading, 24 * k).padding(.trailing, 30 * k).padding(.bottom, 18 * k)
        .frame(width: w, height: h, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func line<V: View>(_ key: String, @ViewBuilder _ v: () -> V) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            Text(key).font(LTFont.fixed(12, weight: .semibold)).tracking(0.9).foregroundStyle(LTColor.paperLabel)
                .fixedSize().frame(width: max(48, 44 * k), alignment: .leading)        // SE でも FROM が 名前に つかない
            v().lineLimit(1).minimumScaleFactor(0.7).padding(.leading, 2).padding(.bottom, 5 * k)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(LTColor.paperInk2.opacity(0.42)).frame(height: 0.5) }
        }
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

/// 前の ポケット:左右の 三角 + 下
struct ZeroPocketShapeV172: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.52))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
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
            // 押した 内の 輪(へこみ:上が 暗く 下が 明るい)
            Circle().fill(LinearGradient(colors: [LTColor.windowLoV172, LTColor.chekiInkV169], startPoint: .top, endPoint: .bottom))
                .frame(width: d * 0.7, height: d * 0.7)
            Circle().strokeBorder(LinearGradient(colors: [.black.opacity(0.7), .white.opacity(0.16)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .frame(width: d * 0.7, height: d * 0.7)
            // 左上の 光(1回 だけ 描く ・ 動かさない)
            Ellipse().fill(.white.opacity(0.14)).frame(width: d * 0.3, height: d * 0.14).rotationEffect(.degrees(-35)).blur(radius: 1.5)
                .offset(x: -d * 0.26, y: -d * 0.3)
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

/// 切手(ライムは ここ だけ ・ Lattag の #):白い 紙に ミシン目の ふち ・ ライムの 図柄 ・ 細い 内わく ・ 少し 傾ける
struct ZeroStampV172: View {
    var k: CGFloat = 1
    var body: some View {
        let w = 36 * k, h = 44 * k, inset = 3.5 * k
        ZStack {
            LTColor.paperTopV169
            Rectangle().fill(LTColor.lime).padding(inset)
            Rectangle().strokeBorder(LTColor.limeInk.opacity(0.22), lineWidth: 0.5).padding(inset + 2.5 * k)
            Text("#").font(LTFont.fixed(17 * k, weight: .bold)).foregroundStyle(LTColor.limeInk)
        }
        .frame(width: w, height: h)
        .clipShape(ZeroPerforationV172(hole: 1.6 * k, pitch: 4.6 * k))
        .shadow(color: .black.opacity(0.28), radius: 0.6, y: 0.6)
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

// MARK: - 自分の チェキ(v169 の 紙 ・ 封筒から 出て いる)

struct ZeroChekiV172: View {
    var left: ZeroFriendsStateV172.Left
    var name: String
    var photo: UIImage?
    var stamp: String
    var k: CGFloat = 1

    private var sealed: Bool { left != .ready }
    private var edge: CGFloat { 8 * k }

    var body: some View {
        GeometryReader { g in
            let winW = g.size.width - edge * 2
            let winH = winW * 4 / 3
            VStack(spacing: 0) {
                window(width: winW, height: winH).padding(.top, edge)
                Text(name.isEmpty ? "じぶん" : name).font(LTFont.hand(14 * k)).foregroundStyle(LTColor.chekiInkV169)
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
        }
        .background { paper }
    }

    private var paper: some View {
        ZStack {
                        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(.black.opacity(0.45)).blur(radius: 4).offset(y: 3)       // 影 ②
            LinearGradient(stops: [.init(color: LTColor.paperTopV169, location: 0), .init(color: LTColor.paperMidV169, location: 0.58), .init(color: LTColor.paperBottomV169, location: 1)], startPoint: .top, endPoint: .bottom)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(.black.opacity(0.16), lineWidth: 0.5)
            Rectangle().fill(.white).frame(height: 1).padding(.horizontal, 2).frame(maxHeight: .infinity, alignment: .top)
        }
        .compositingGroup()
    }

    private func window(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            RadialGradient(stops: [.init(color: LTColor.windowHiV172, location: 0), .init(color: LTColor.windowLoV172, location: 0.76)],
                           center: UnitPoint(x: 0.5, y: 0.44), startRadius: 0, endRadius: 150 * k)
            // ② ③:自分の 写真を ぼかした 1枚(1回 だけ 作る)。写真が ない 時は 暗い 窓の まま
            if let p = photo, let b = ZeroFriendsBlurV172.sealed(p) {
                Image(uiImage: b).resizable().scaledToFill().frame(width: width, height: height).opacity(left == .sealed || left == .full ? 1 : 0)
            }
            VStack(spacing: 10 * k) {
                ZStack {
                    shutter.opacity(sealed ? 0 : 1)
                    lock.opacity(sealed ? 1 : 0).animation(.easeOut(duration: 0.3).delay(0.2), value: sealed)
                }
                Text(ZeroFriendsStateV172.windowText(left)).font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(.white.opacity(sealed ? 1 : 0.82))
                    .shadow(color: .black.opacity(sealed ? 0.6 : 0), radius: 3, y: 1)
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 6)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: 16).frame(maxHeight: .infinity, alignment: .top)
            Rectangle().strokeBorder(.black.opacity(0.7), lineWidth: 0.5)
        }
        .animation(.easeOut(duration: 0.35), value: left)
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 1, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Text(stamp).font(LTFont.stamp(10)).foregroundStyle(LTColor.stamp).shadow(color: LTColor.stamp.opacity(0.7), radius: 2)
                .padding(.trailing, 7).padding(.bottom, 6).accessibilityHidden(true)
        }
    }

    /// シャッターの 丸(押すと 撮れる)
    private var shutter: some View {
        ZStack {
            Circle().strokeBorder(.white.opacity(0.85), lineWidth: 2)
            Circle().fill(.white.opacity(0.92)).padding(6 * k)
        }
        .frame(width: 46 * k, height: 46 * k)
    }

    private var lock: some View {
        Image(systemName: "lock").font(LTFont.fixed(18 * k, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 44 * k, height: 44 * k).background(.black.opacity(0.38), in: Circle())
    }
}


// MARK: - Home の 覆い(GOOD MORNING を 出さない 判定に 使う)

/// Home の Host の シート ・ 全画面が 出て いる(Host が 入れる)
private struct HomeCoveredKeyV169: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var homeCoveredV169: Bool { get { self[HomeCoveredKeyV169.self] } set { self[HomeCoveredKeyV169.self] = newValue } }
}
