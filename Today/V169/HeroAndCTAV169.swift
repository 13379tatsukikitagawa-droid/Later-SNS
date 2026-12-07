import SwiftUI
import UIKit

// v169:Friend 0人の Home の「まんなかのチェキ(A 気配)」と［撮って招待］の 磨き(正解:Reference/v169/DESIGN_SPEC_v169_hero_and_cta.md)
// ・チェキ:紙の ふち・うしろの 光・中の「気配」・ちぎった テープ。光は opacity だけ、影は うごかさない(軽く する)
// ・ボタン:つや・厚み・黒い ふち、丸 38pt の 中は 絞り、4.5秒ごとに 光が 横切って 絞りが 回る、押すと 2pt しずんで .medium の 振動
// ・視差効果を 減らす:光・気配・光の 帯・絞りの 回転を 止める
// 前の HeroChekiV159 は 消さずに のこす(使わない)

enum HeroSpecV169 {
    static let paperW: CGFloat = PileMathV159.heroWidth            // 150(今の まま)
    static let edge: CGFloat = 7
    static let windowW: CGFloat = paperW - edge * 2                // 136
    static let windowH: CGFloat = windowW * 4 / 3
    static let captionH: CGFloat = 32
    static let paperH: CGFloat = edge + windowH + captionH
    static let tilt: Double = -1.5
    static let glowPeriod = 3.4, ghostPeriod = 4.2
    static let ctaPeriod = 4.5
    /// 光の 帯:4.5秒の 最初の 70% は 止まって、のこり 30% で 左の 外から 右の 外へ(ease-in-out)。nil = 見えない
    static func sheen(phase p: Double) -> Double? {
        guard p >= 0.70 else { return nil }
        return ease((p - 0.70) / 0.30)
    }
    /// 絞りの 回転(度):70〜85% で 0 → 60 に 回って 止まる(次の 周期で 0 に もどる)
    static func irisDegrees(phase p: Double) -> Double {
        if p < 0.70 { return 0 }
        if p >= 0.85 { return 60 }
        return 60 * ease((p - 0.70) / 0.15)
    }
    static func ease(_ t: Double) -> Double { t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 }
}

// MARK: - 段階12:見えて いない 時は 止める(F-B-13)・視差効果を 減らす 時の 押した 動き(F-B-12)

/// F-B-13:舞台(16枚の チェキ・奥の 光・通知の 見本)と まんなかの チェキの 光・［撮って招待］の 光の 帯と 絞りを 動かして よいか。
/// 見た目は 同じ。止める 条件 = Home の ほかの タブ・夜・Home の シート(isActive)/ アプリが 前に ない / Host の シートや 全画面の 下 / 画面から 消えた・スクロールで 外に 出た
enum StageMotionRulesV169 {
    static func isLive(isActive: Bool, sceneActive: Bool, covered: Bool, appeared: Bool, onScreen: Bool) -> Bool {
        isActive && sceneActive && !covered && appeared && onScreen
    }
}

/// F-B-12(質問4 の ③):［撮って招待］・まんなかの チェキを 押した 時。ふだんは v169 の まま(舞台 1.5倍 + 消える・チェキ 1.14倍の はね・白 90% の フラッシュ 0.5秒)。
/// 視差効果を 減らす 時は 拡大と はねを やめて 0.3秒の 不透明度 だけで 消し、フラッシュは 出さない
enum StageSnapRulesV169 {
    static func stageScale(snapped: Bool, reduceMotion: Bool) -> CGFloat { snapped && !reduceMotion ? 1.5 : 1 }
    static func heroScale(snapped: Bool, reduceMotion: Bool) -> CGFloat { snapped && !reduceMotion ? 1.14 : 1 }
    static func flashPeak(reduceMotion: Bool) -> Double { reduceMotion ? 0 : 0.9 }
    static func stageFadeSeconds(snapped: Bool, reduceMotion: Bool) -> Double { reduceMotion ? 0.3 : (snapped ? 0.6 : 0.3) }
    static func stageAnimation(snapped: Bool, reduceMotion: Bool) -> Animation { .easeOut(duration: stageFadeSeconds(snapped: snapped, reduceMotion: reduceMotion)) }
    /// はね(ばね)。視差効果を 減らす 時は 動かさない
    static func heroAnimation(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.6) }
}

/// F-B-13:Home の Host の シート・全画面が 出て いる(Host が 入れる)
private struct HomeCoveredKeyV169: EnvironmentKey { static let defaultValue = false }
/// F-B-13:0人 Home の 光を 動かして よいか(ZeroFriendsHomeV159 が 入れる。ほかで 使う 時は いつもの とおり 動く)
private struct StageMotionLiveKeyV169: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var homeCoveredV169: Bool { get { self[HomeCoveredKeyV169.self] } set { self[HomeCoveredKeyV169.self] = newValue } }
    var stageMotionLiveV169: Bool { get { self[StageMotionLiveKeyV169.self] } set { self[StageMotionLiveKeyV169.self] = newValue } }
}

/// F-B-13:［撮って招待］の 光の 帯と 絞り。4.5秒の うち 動くのは 最後の 30%(70〜100%)だけ なので、その 間 だけ 1/30秒ごとに 描き、
/// のこりの 70% は 周期の 頭で 1回 描いて 止まる(前の 30fps の 描きっぱなしと 同じ 絵)。止める 時は 1コマ だけ
struct CTABurstScheduleV169: TimelineSchedule {
    var period: Double = HeroSpecV169.ctaPeriod
    var moveFrom: Double = 0.70
    var frame: Double = 1.0 / 30
    var paused: Bool

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        Entries(upcoming: startDate, period: period, moveFrom: moveFrom, frame: frame, stopped: paused || mode == .lowFrequency)
    }

    struct Entries: Sequence, IteratorProtocol {
        var upcoming: Date?
        let period: Double, moveFrom: Double, frame: Double, stopped: Bool

        mutating func next() -> Date? {
            guard let now = upcoming else { return nil }
            upcoming = stopped ? nil : CTABurstScheduleV169.after(now, period: period, moveFrom: moveFrom, frame: frame)
            return now
        }
    }

    /// `date` の 次に 描く 時刻
    static func after(_ date: Date, period: Double, moveFrom: Double, frame: Double) -> Date {
        let t = date.timeIntervalSinceReferenceDate
        let cycle = (t / period).rounded(.down) * period
        let moveStart = cycle + moveFrom * period
        let cycleEnd = cycle + period
        if t < moveStart - 1e-6 { return Date(timeIntervalSinceReferenceDate: moveStart) }
        let step = t + frame
        return Date(timeIntervalSinceReferenceDate: step >= cycleEnd - 1e-6 ? cycleEnd : step)
    }
}

// MARK: - まんなかのチェキ

struct HeroChekiV169: View {
    /// F-B-13:見えて いない 時(舞台と 同じ 条件)は 光・気配を 止める
    var live = true
    var onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false            // 光・気配の くり返しを 動かす 1つの スイッチ(opacity と 2pt の 動きだけ)
    private var running: Bool { live && !reduceMotion }

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .top) {
                glowPlate
                paper
                tape.offset(y: -12)
            }
            .frame(width: HeroSpecV169.paperW, height: HeroSpecV169.paperH, alignment: .top)
            .rotationEffect(.degrees(HeroSpecV169.tilt))
        }
        .buttonStyle(HeroPressV159())
        // F-B-11(決まり4の⑤):まんなかの チェキは 飾り。下の［撮って招待］と 同じ 名前が 2つ 並ばない ように 読み上げから 外す(見た目・押せるのは そのまま)
        .accessibilityHidden(true)
        // F-B-13:動かす 時だけ くり返す。止める 時は 動きを 消して 止まった 形(視差効果を 減らす と 同じ 絵)に もどす
        .task(id: running) {
            if running { on = true } else { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { on = false } }
        }
    }

    // うしろの 光:紙より 6pt 大きい 角丸 10 の 板・ライム 36%・ぼかし 60(= 半径 30)。動かすのは opacity だけ(1 → .5 → 1・3.4秒)
    private var glowPlate: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LTColor.lime.opacity(0.36))
            .frame(width: HeroSpecV169.paperW + 12, height: HeroSpecV169.paperH + 12)
            .blur(radius: 30)
            .compositingGroup().drawingGroup()                  // 1枚の 絵に して から opacity を うごかす
            .opacity(on ? 0.5 : 1)
            .repeatingAnimation(.easeInOut(duration: HeroSpecV169.glowPeriod / 2), running: running, value: on)
            .allowsHitTesting(false)
    }

    private var paper: some View {
        VStack(spacing: 0) {
            window
                .padding(.top, HeroSpecV169.edge)
            Text(PileScrimV162.caption).font(LTFont.handV169(13)).tracking(-13 * 0.02).foregroundStyle(LTColor.chekiInkV169)
                .lineLimit(1).minimumScaleFactor(11.0 / 13.0).frame(maxWidth: .infinity).frame(height: HeroSpecV169.captionH).padding(.horizontal, 4)
        }
        .frame(width: HeroSpecV169.paperW, height: HeroSpecV169.paperH, alignment: .top)
        .background {
            ZStack {
                // 影(うごかさない):① 黒・y30・ぼかし46・広がり -16 ② 黒 45%・y3・ぼかし8
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(.black).padding(16).blur(radius: 23).offset(y: 30)
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(.black.opacity(0.45)).blur(radius: 4).offset(y: 3)
            }
            .compositingGroup().drawingGroup()
            LinearGradient(stops: [.init(color: Color(hex6: 0xFCFBF7), location: 0), .init(color: Color(hex6: 0xF2EFE7), location: 0.58), .init(color: Color(hex6: 0xE5E0D3), location: 1)], startPoint: .top, endPoint: .bottom)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(.black.opacity(0.16), lineWidth: 0.5))      // 紙の ふちの 線(内側)
        .overlay(alignment: .top) { Rectangle().fill(.white).frame(height: 1).padding(.horizontal, 2) }                          // 紙の 上の つや
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(LTColor.lime.opacity(0.5), lineWidth: 1))          // 外の ふち(細く)
    }

    // 写真の 窓(3:4・角 1pt)
    private var window: some View {
        ZStack {
            RadialGradient(stops: [.init(color: Color(hex6: 0x26310F), location: 0), .init(color: Color(hex6: 0x080A05), location: 0.76)],
                           center: UnitPoint(x: 0.5, y: 0.46), startRadius: 0, endRadius: HeroSpecV169.windowW)
            RadialGradient(colors: [LTColor.stamp.opacity(0.20), LTColor.stamp.opacity(0)],
                           center: UnitPoint(x: 0.82, y: 0.06), startRadius: 0, endRadius: HeroSpecV169.windowW * 0.9 * 0.55)
            LinearGradient(colors: [LTColor.stamp.opacity(0.10), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.36))
            ghost
            Image("FilmGrain").resizable(resizingMode: .tile).blendMode(.screen).opacity(0.2).allowsHitTesting(false)      // 粒(小さな 画像を しきつめる)
            // 窓の 内側の 影
            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom).frame(height: 18).frame(maxHeight: .infinity, alignment: .top)
            Rectangle().strokeBorder(.black.opacity(0.7), lineWidth: 0.5)
        }
        .frame(width: HeroSpecV169.windowW, height: HeroSpecV169.windowH)
        .clipShape(RoundedRectangle(cornerRadius: 1, style: .continuous))
        .overlay(alignment: .bottomTrailing) { tomorrowStamp }
    }

    // だれかの 気配:頭と 体の ぼんやりした 光の 2つの 楕円(ぼかし 5)。opacity 1 → .55 → 1 と 上へ 2pt(4.2秒)
    private var ghost: some View {
        let h = HeroSpecV169.windowH, w = HeroSpecV169.windowW
        return ZStack {
            blob(width: 52, height: 58).position(x: w / 2, y: h * 0.30 + 29)
            blob(width: 120, height: 110).position(x: w / 2, y: h * 0.56 + 55)
        }
        .frame(width: w, height: h)
        .compositingGroup().drawingGroup()
        .opacity(on ? 0.55 : 1).offset(y: on ? -2 : 0)
        .repeatingAnimation(.easeInOut(duration: HeroSpecV169.ghostPeriod / 2), running: running, value: on)
        .allowsHitTesting(false)
    }
    private func blob(width: CGFloat, height: CGFloat) -> some View {
        Ellipse().fill(RadialGradient(stops: [.init(color: LTColor.lime.opacity(0.55), location: 0), .init(color: LTColor.lime.opacity(0.18), location: 0.6), .init(color: LTColor.lime.opacity(0), location: 1)],
                                      center: .center, startRadius: 0, endRadius: min(width, height) / 2 * 1.0))
            .frame(width: width, height: height).blur(radius: 5)
    }

    /// 写真の 右下(右 8pt・下 7pt)に あしたの 日付(今の まま)
    private var tomorrowStamp: some View {
        TimelineView(.everyMinute) { ctx in
            Text(CoverRulesV161.stamp(PileScrimV162.tomorrow(ctx.date))).font(LTFont.stamp(10)).foregroundStyle(LTColor.stamp)
                .shadow(color: LTColor.stamp.opacity(0.7), radius: 2).padding(.trailing, 8).padding(.bottom, 7)
        }.accessibilityHidden(true)
    }

    // ちぎった テープ(76×23・-4°・上の ふちから 12pt はみ出す)
    private var tape: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 226 / 255, green: 252 / 255, blue: 150 / 255).opacity(0.92), LTColor.lime.opacity(0.88)], startPoint: .top, endPoint: .bottom)
            TapeFibersV169().stroke(.white.opacity(0.12), lineWidth: 2)
            Text("9:00").font(LTFont.stampV169(11.5)).tracking(11.5 * 0.06).foregroundStyle(LTColor.limeInk)
        }
        .frame(width: 76, height: 23)
        .clipShape(TornTapeShapeV169())
        .shadow(color: .black.opacity(0.3), radius: 1, y: 2)
        .rotationEffect(.degrees(-4))
        .accessibilityHidden(true)
    }
}

/// テープの 左右の ちぎれた ふち(モックの clip-path の 16点)
struct TornTapeShapeV169: Shape {
    static let points: [(Double, Double)] = [(0, 0.12), (0.04, 0), (0.09, 0.10), (0.15, 0.02), (0.85, 0), (0.91, 0.09), (0.96, 0.01), (1, 0.14), (0.99, 0.86), (0.95, 1), (0.89, 0.90), (0.83, 0.99), (0.14, 1), (0.08, 0.91), (0.03, 0.99), (0, 0.87)]
    func path(in r: CGRect) -> Path {
        var p = Path()
        for (i, q) in Self.points.enumerated() {
            let pt = CGPoint(x: r.minX + r.width * q.0, y: r.minY + r.height * q.1)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }
}
/// テープの 繊維(白 12% の 縦線 2pt を 5pt ごと)
private struct TapeFibersV169: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); var x = r.minX + 1
        while x < r.maxX { p.move(to: CGPoint(x: x, y: r.minY)); p.addLine(to: CGPoint(x: x, y: r.maxY)); x += 5 }
        return p
    }
}

// MARK: - ［撮って招待］

/// カメラの 絞り(6枚羽根・viewBox 24・線 1.6pt)
struct ApertureShapeV169: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 24, ox = r.minX, oy = r.minY
        func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        var p = Path()
        p.addEllipse(in: CGRect(x: ox + 2 * s, y: oy + 2 * s, width: 20 * s, height: 20 * s))
        // M12 2 l4.2 7.3 / M22 12 h-8.4 / M17 20.7 l-4.2 -7.3 / M12 22 l-4.2 -7.3 / M2 12 h8.4 / M7 3.3 l4.2 7.3
        for (a, b) in [((12.0, 2.0), (16.2, 9.3)), ((22.0, 12.0), (13.6, 12.0)), ((17.0, 20.7), (12.8, 13.4)), ((12.0, 22.0), (7.8, 14.7)), ((2.0, 12.0), (10.4, 12.0)), ((7.0, 3.3), (11.2, 10.6))] {
            p.move(to: P(a.0, a.1)); p.addLine(to: P(b.0, b.1))
        }
        return p
    }
}

struct InviteShotButtonV169: View {
    var title = "撮って招待"
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.stageMotionLiveV169) private var live          // F-B-13:0人 Home が 見えて いない 時は false
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false

    var body: some View {
        Button(action: action) { InviteShotLabelV169(title: title, reduceMotion: reduceMotion, paused: reduceMotion || !live || scenePhase != .active || !appeared) }
            .buttonStyle(InviteShotPressV169())
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .onAppear { appeared = true }
            .onDisappear { appeared = false }
    }
}

/// 押した 時:2pt しずむ・下の 厚み 4 → 1・影 y 16 → 8(0.12秒)・押した 瞬間に .medium の 振動(これだけ。ほかの 振動は 付けない)
struct InviteShotPressV169: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.inviteShotPressedV169, configuration.isPressed)
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.play(.invitePress) }   // F-Z-08:v169 の medium の まま。入口だけ Haptics.play
            }
    }
}
/// 段階26:［撮って招待］の 外の 光(v169 の 値の まま)。ぼかしの 半径は 変えず、2枚の opacity で 切りかえる
enum InviteShotGlowV169 {
    struct Layer: Equatable { let inset: CGFloat; let blur: CGFloat; let y: CGFloat }
    enum Kind { case rest, pressed }
    static let rest = Layer(inset: 14, blur: 15, y: 16)
    static let pressed = Layer(inset: 12, blur: 9, y: 8)
    static func opacity(of kind: Kind, pressed isPressed: Bool) -> Double {
        switch kind { case .rest: isPressed ? 0 : 1; case .pressed: isPressed ? 1 : 0 }
    }
}
private struct InviteShotPressedKeyV169: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var inviteShotPressedV169: Bool { get { self[InviteShotPressedKeyV169.self] } set { self[InviteShotPressedKeyV169.self] = newValue } } }

private struct InviteShotLabelV169: View {
    var title: String
    var reduceMotion: Bool
    /// F-B-13:止める 時は 光の 帯も 絞りも 止まった 形(周期の 頭)で 1コマ だけ
    var paused: Bool
    @Environment(\.inviteShotPressedV169) private var pressed
    private func cyclePhase(_ date: Date) -> Double {
        paused ? 0 : (date.timeIntervalSinceReferenceDate / HeroSpecV169.ctaPeriod).truncatingRemainder(dividingBy: 1)
    }
    private let ink = LTColor.limeInk

    var body: some View {
        HStack(spacing: 12) {
            ring
            Text(title).font(LTFont.ui(17.5, weight: .heavy)).tracking(17.5 * 0.06).foregroundStyle(Color(hex6: 0x0B0F02))
                .lineLimit(1).minimumScaleFactor(0.6)                                       // 段階6:文字サイズで 大きく なる(ボタンの 高さは そのまま)
        }
        .frame(maxWidth: .infinity).frame(height: ShotButtonSpecV158.height)
        .background { face }
        .background {                                                                       // 外の 光(弱め):ライム 65%・y16・ぼかし30・広がり -14(押すと y8・広がり -12)
            // 段階26:ぼかしの 半径を アニメ しない。2枚(ふだん / 押した)を 用意して opacity で 切りかえる(止まった 形は 前と 同じ)
            ZStack {
                glow(InviteShotGlowV169.rest).opacity(InviteShotGlowV169.opacity(of: .rest, pressed: pressed))
                glow(InviteShotGlowV169.pressed).opacity(InviteShotGlowV169.opacity(of: .pressed, pressed: pressed))
            }
            .allowsHitTesting(false)
        }
        .contentShape(Capsule())
    }

    private func glow(_ g: InviteShotGlowV169.Layer) -> some View {
        Capsule().fill(LTColor.lime.opacity(0.65)).padding(g.inset).blur(radius: g.blur).offset(y: g.y)
    }

    private var face: some View {
        ZStack {
            Capsule().fill(LinearGradient(stops: [.init(color: LTColor.ctaTopV169, location: 0), .init(color: LTColor.ctaMidV169, location: 0.42), .init(color: LTColor.ctaBottomV169, location: 1)], startPoint: .top, endPoint: .bottom))
            Capsule().stroke(Color(red: 70 / 255, green: 100 / 255, blue: 0).opacity(0.4), lineWidth: pressed ? 2 : 8).offset(y: pressed ? -1 : -4).clipShape(Capsule())     // 下の 厚み(4 → 1)
            Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.14)), lineWidth: 1.5)           // 上の つや
            Capsule().strokeBorder(Color(red: 60 / 255, green: 90 / 255, blue: 0).opacity(0.25), lineWidth: 1)                                                           // 内側の ふち
            sheen
            Capsule().stroke(.black.opacity(0.55), lineWidth: 1)                                                                                                            // 外の ふち
        }
    }

    /// 光の 帯:ボタンの 幅の 30%・白 55%・-20° 傾き・4.5秒ごとに 最後の 30% で 通る。ボタンの 形で 切りぬく
    private var sheen: some View {
        TimelineView(CTABurstScheduleV169(paused: paused)) { ctx in
            let phase = cyclePhase(ctx.date)
            GeometryReader { g in
                if !reduceMotion, let u = HeroSpecV169.sheen(phase: phase) {
                    let width: CGFloat = g.size.width
                    let bandW: CGFloat = width * 0.30
                    let startX: CGFloat = -0.40 * width
                    let travel: CGFloat = 1.68 * width                        // -40% → 128%
                    let x: CGFloat = startX + CGFloat(u) * travel
                    let band = LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.55), location: 0.5), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                    band.frame(width: bandW).frame(maxHeight: .infinity).modifier(SkewV169(angle: -20)).offset(x: x)
                }
            }
        }
        .clipShape(Capsule()).allowsHitTesting(false)
    }

    private var ring: some View {
        ZStack {
            Circle().fill(RadialGradient(stops: [.init(color: Color(hex6: 0x2A3214), location: 0), .init(color: ink, location: 0.7)], center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0, endRadius: 38))
                .frame(width: 38, height: 38)
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.25)), lineWidth: 1).frame(width: 38, height: 38)
            Circle().stroke(ink.opacity(0.2), lineWidth: 2).frame(width: 40, height: 40)
            TimelineView(CTABurstScheduleV169(paused: paused)) { ctx in
                let phase = cyclePhase(ctx.date)
                ApertureShapeV169().stroke(LTColor.lime, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                    .frame(width: 26, height: 26)
                    .rotationEffect(.degrees(reduceMotion ? 0 : HeroSpecV169.irisDegrees(phase: phase)))
            }
        }
        .frame(width: 40, height: 40).accessibilityHidden(true)
    }
}

/// 横に ななめに かたむける(skewX)
private struct SkewV169: GeometryEffect {
    var angle: Double
    func effectValue(size: CGSize) -> ProjectionTransform {
        var t = CGAffineTransform.identity
        t.c = CGFloat(tan(angle * .pi / 180))
        let shifted = CGAffineTransform(translationX: -size.height / 2 * t.c, y: 0)       // 高さの まんなかを 軸に
        return ProjectionTransform(t.concatenating(shifted))
    }
}
