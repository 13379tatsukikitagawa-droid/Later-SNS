import SwiftUI

// ともだち0人の Home：「#の奥へ」（v138）＋ 長押しで「絞りが閉じる」（v139）— 参考実装
// 指示書 4-9 / スクショ 30〜33
//
// 絵：横いっぱい・高さ 380pt。大きなライムの#（止まっている時の幅 422pt・画面からはみ出す）。
//     #のまんなかのレンズ（#の幅の 0.369）の中に 1/5 の#、その中にもまた#…（5段まで描く）
//     z が 1 ふえると、1段おくの#がちょうど今の#の大きさになる → つなぎ目なしで、どこまでも奥へ行ける
// 動き：入ってきた時 z=-0.55 → 0（1.1秒・ease-out）。そのあと 8秒ごとに 1段だけ奥へ（1.3秒・ease-in-out）
//       シートが出ている間・アプリが裏の時は進まない。「視差効果を減らす」の時は勝手に動かない
// なぞる：横 240pt で 1段。1/5段ごとに「コツ」（ピントリングの目盛り）。はなすと惰性 → いちばん近い段で止まる
// 長押し：0.12秒 動かさなければ開始。1.4秒で招待カード。速さ 毎秒 0.25 → 2.4段。36pt 動いたらやめる
//         同時に、絞り（7枚の羽根）が閉じていく（IrisView）。閉じきったら「パキッ＋成功」→ 0.07秒 → 一瞬で開くのと同時に白く光り、招待カード
//         途中ではなす：羽根がすっと開いて戻る（0.38秒）。タップだけ：羽根が少し閉じて戻る（0.46秒・0→0.5→0）＋「長押ししてね」
//         明るさの大きな入れかわりは 毎秒3回まで（WCAG 2.3.1）。速さの上限 2.4段/秒 はそのため
// 文字：絵の下に1行「長押しで招待」だけ（13pt・太め・ink2・中央）。タップすると「長押ししてね」に変わる
//       「ともだちを追加」は読み上げ用の名前としてだけ残す。VoiceOver では長押しなしで招待カードを開ける

// MARK: - 絵（Canvas）

struct HashDiveArt: View {
    /// 奥行き。1 で1段
    var z: Double
    /// 0（全開・羽根は絵の外）〜 1（閉じきる）
    var iris: Double

    static let height: CGFloat = 380
    static let lensCenterY: CGFloat = 190
    static let restWidth: CGFloat = 422      // 止まっている時の#の幅
    static let lensRatio: CGFloat = 0.369    // レンズの直径 ÷ #の幅
    static let levels = 5

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: Self.lensCenterY)
            let zf = CGFloat(z - floor(z))
            var w = Self.restWidth * pow(5, zf)
            var g = ctx
            let glyph = g.resolve(Image("HashGlyph").renderingMode(.template))
            let aspect: CGFloat = 1490.0 / 1356.0   // HashGlyph.svg の縦横比
            for _ in 0..<Self.levels {
                let h = w * aspect
                var gl = glyph
                gl.shading = .linearGradient(Gradient(colors: [Color(hex: 0xD3F86A), Color(hex: 0xBFEA4E)]),
                                             startPoint: CGPoint(x: center.x, y: center.y - h / 2),
                                             endPoint: CGPoint(x: center.x, y: center.y + h / 2))
                g.draw(gl, in: CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h))
                // レンズ（暗いガラス）。ふちは #0B0D06。中に次の段を描くので、ここで切りぬく
                let d = w * Self.lensRatio
                let lens = Path(ellipseIn: CGRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d))
                g.fill(lens, with: .linearGradient(Gradient(colors: [Color(hex: 0x0B0D07), .black]),
                                                   startPoint: CGPoint(x: center.x, y: center.y - d / 2),
                                                   endPoint: CGPoint(x: center.x, y: center.y + d / 2)))
                g.stroke(lens, with: .color(Color(hex: 0x0B0D06)), lineWidth: max(0.5, d * 0.02))
                // レンズのふちの細い弧だけ光らせる（意味のない光・ぼかしは置かない）
                var arc = Path()
                arc.addArc(center: center, radius: d / 2 - max(0.5, d * 0.02), startAngle: .degrees(200), endAngle: .degrees(250), clockwise: false)
                g.stroke(arc, with: .color(.white.opacity(0.35)), lineWidth: max(0.5, d * 0.012))
                g.clip(to: lens)
                w /= 5
                if w < 2 { break }
            }
        }
        .frame(height: Self.height)
        .overlay(IrisView(progress: iris, center: CGPoint(x: 0, y: Self.lensCenterY), centerIsRelativeX: true))
        .clipped()
        .accessibilityHidden(true)
    }
}

// MARK: - 絞り（7枚の羽根）v139

/// 開口部は正7角形。羽根 k は「開口部の辺 k」と「その辺の延長線」と「ひとつ前の辺の延長線」にはさまれた形。
/// 7枚ですき間なく外側をおおう。半径 r = 330 ×（1 − p^1.5）、閉じるにつれて 0 → 38° ねじれる。
struct IrisView: View {
    var progress: Double
    var center: CGPoint
    /// true なら center.x は無視して、横のまんなかを使う
    var centerIsRelativeX = false

    private static let bladeColors: [UInt32] = [0x121215, 0x0D0D10, 0x101013, 0x0B0B0E, 0x131316, 0x0E0E11, 0x0F0F12]

    var body: some View {
        Canvas { ctx, size in
            let p = CGFloat(min(max(progress, 0), 1))
            guard p > 0 else { return }
            let c = CGPoint(x: centerIsRelativeX ? size.width / 2 : center.x, y: center.y)
            let n = 7, L: CGFloat = 1400
            let r = 330 * (1 - pow(p, 1.5))           // 最初はゆっくり、最後に速く閉じる
            let th = -CGFloat.pi / 2 + 0.66 * p        // 0.66rad ≒ 38°
            var v: [CGPoint] = [], dir: [CGVector] = []
            for k in 0..<n {
                let a = th + 2 * .pi * CGFloat(k) / CGFloat(n)
                v.append(CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a)))
            }
            for k in 0..<n {
                let a = th + 2 * .pi * (CGFloat(k) + 0.5) / CGFloat(n) + .pi / 2   // 辺の向き（r=0 でも決まる）
                dir.append(CGVector(dx: cos(a), dy: sin(a)))
            }
            for k in 0..<n {
                let a = v[k], b = v[(k + 1) % n], dk = dir[k], dp = dir[(k + n - 1) % n]
                var blade = Path()
                blade.move(to: a)
                blade.addLine(to: b)
                blade.addLine(to: CGPoint(x: b.x + dk.dx * L, y: b.y + dk.dy * L))
                blade.addLine(to: CGPoint(x: a.x + dp.dx * L, y: a.y + dp.dy * L))
                blade.closeSubpath()
                // 内側のふちが少し明るく、外へいくほど暗い（つや消しの黒い金属）
                let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                let nrm = CGVector(dx: -dk.dy, dy: dk.dx)
                ctx.fill(blade, with: .linearGradient(
                    Gradient(stops: [.init(color: Color(hex: 0x212125), location: 0),
                                     .init(color: Color(hex: Self.bladeColors[k]), location: 0.35),
                                     .init(color: Color(hex: 0x060607), location: 1)]),
                    startPoint: mid, endPoint: CGPoint(x: mid.x - nrm.dx * 260, y: mid.y - nrm.dy * 260)))
                // 左上からのごく弱い反射（白 9% → 0）
                ctx.fill(blade, with: .radialGradient(
                    Gradient(stops: [.init(color: .white.opacity(0.09), location: 0),
                                     .init(color: .white.opacity(0.02), location: 0.55),
                                     .init(color: .white.opacity(0), location: 1)]),
                    center: CGPoint(x: 70, y: 30), startRadius: 0, endRadius: 440))
                // 羽根の重なりの影（黒 55%・5pt）と、ふちの細い光（白 11%・1pt）
                var shadow = Path()
                shadow.move(to: CGPoint(x: b.x - nrm.dx * 3, y: b.y - nrm.dy * 3))
                shadow.addLine(to: CGPoint(x: b.x + dk.dx * L - nrm.dx * 3, y: b.y + dk.dy * L - nrm.dy * 3))
                ctx.stroke(shadow, with: .color(.black.opacity(0.55)), lineWidth: 5)
                var edge = Path()
                edge.move(to: b)
                edge.addLine(to: CGPoint(x: b.x + dk.dx * L, y: b.y + dk.dy * L))
                ctx.stroke(edge, with: .color(.white.opacity(0.11)), lineWidth: 1)
            }
            // 開口部のふち（白 16%・1pt）
            var ap = Path()
            ap.addLines(v)
            ap.closeSubpath()
            ctx.stroke(ap, with: .color(.white.opacity(0.16)), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 動き

@MainActor
final class HashDiveModel: ObservableObject {
    @Published private(set) var z: Double = 0
    @Published private(set) var iris: Double = 0
    @Published private(set) var caption = "長押しで招待"
    /// 招待カードを出す（使う側でシートを出す）
    var onInvite: () -> Void = {}
    /// シートが出ている間などは false にする（8秒ごとの1段を止める）
    var isOnScreen = true
    var reduceMotion = false

    private enum Mode { case off, anim, rest, coast, dive }
    private var mode: Mode = .off
    private let clock = FrameClock()
    private var anim: (from: Double, to: Double, dur: Double, t: Double, ease: (Double) -> Double, then: (() -> Void)?)?
    private var velocity = 0.0
    private var restTime = 0.0
    private var diveTime = 0.0
    private var lastDetent = 0
    private var userTouching = false

    private static let detents = 5.0, idle = 8.0, step = 1.3, intro = 1.1, dive = 1.4, pxPerLevel = 240.0, maxCoast = 2.8

    init() {
        clock.onFrame = { [weak self] dt in self?.frame(dt) }
    }

    func appear() {
        clock.start()
        if reduceMotion { z = 0; mode = .rest; restTime = 0; return }
        z = -0.55
        animate(to: 0, dur: Self.intro, ease: Self.easeOut)
    }

    func disappear() { clock.stop(); mode = .off; setIris(0) }

    // なぞる（横）
    func scrub(deltaX: Double) {
        userTouching = true
        mode = .rest; anim = nil
        z += -deltaX / Self.pxPerLevel
        detent()
    }

    func scrubEnded(velocityX: Double) {
        velocity = max(-Self.maxCoast, min(Self.maxCoast, -velocityX / Self.pxPerLevel))
        mode = .coast
    }

    // 長押し（0.12秒 動かさなかったら始める）
    func beginDive() {
        LattagHaptics.shared.play(.lensDown)
        userTouching = true
        diveTime = 0; mode = .dive; anim = nil
        caption = "長押しで招待"
    }

    func endDive(cancelled: Bool) {
        guard mode == .dive else { return }
        if cancelled {
            LattagHaptics.shared.cancelHoldSmoothly()
            animateIris(to: 0, dur: 0.38)
            settle()
        }
    }

    func tapOnly() {
        LattagHaptics.shared.play(.tap)
        caption = "長押ししてね"
        animateIris(blink: true)
    }

    // MARK: 中身

    private func frame(_ dt: Double) {
        switch mode {
        case .anim:
            guard var a = anim else { mode = .rest; return }
            a.t += dt; anim = a
            let k = min(1, a.t / a.dur)
            z = a.from + (a.to - a.from) * a.ease(k)
            if k >= 1 { anim = nil; z = a.to; detent(); if let then = a.then { then() } else { mode = .rest; restTime = 0 } }
        case .coast:
            z += velocity * dt
            velocity *= pow(0.02, dt)
            if abs(velocity) < 0.35 { settle() }
        case .dive:
            diveTime += dt
            let p = min(1, diveTime / Self.dive)
            let v = reduceMotion ? 0 : 0.25 + 2.15 * p          // 毎秒 0.25 → 2.4段
            z += v * dt
            setIris(p)
            if p >= 1 { finishDive(); return }
        case .rest:
            guard !reduceMotion, isOnScreen else { restTime = 0; return }
            restTime += dt
            if restTime >= Self.idle { restTime = 0; userTouching = false; animate(to: (z).rounded() + 1, dur: Self.step, ease: Self.easeInOut) }
        case .off:
            return
        }
        detent()
    }

    /// 1/5段こえた時だけ鳴らす。勝手に動いている間（入場・8秒ごと）は鳴らさない
    private func detent() {
        let d = Int(floor(z * Self.detents + 1e-6))
        guard d != lastDetent else { return }
        lastDetent = d
        if mode == .dive { LattagHaptics.shared.irisTick(progress: min(1, diveTime / Self.dive)); return }
        if userTouching { LattagHaptics.shared.play(.select) }
    }

    private func finishDive() {
        mode = .rest
        LattagHaptics.shared.play(.chargeDone)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.07))
            self.animateIris(to: 0, dur: 0.24)   // 一瞬で開くのと同時に白く光る（光は使う側で出す）
            self.onInvite()
        }
        settle()
    }

    private func settle() {
        let target = velocity >= 0 ? ceil(z - 0.15) : floor(z + 0.15)
        animate(to: target, dur: min(0.7, 0.26 + 0.42 * abs(target - z)), ease: Self.easeOut)
    }

    private func animate(to: Double, dur: Double, ease: @escaping (Double) -> Double, then: (() -> Void)? = nil) {
        anim = (z, to, dur, 0, ease, then)
        mode = .anim
    }

    private func setIris(_ p: Double) { iris = p }

    private func animateIris(to target: Double, dur: Double) {
        let start = iris
        Task { @MainActor in
            let t0 = Date()
            while true {
                let k = min(1, Date().timeIntervalSince(t0) / dur)
                self.iris = start + (target - start) * Self.easeOut(k)
                if k >= 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func animateIris(blink: Bool) {
        Task { @MainActor in
            let t0 = Date()
            while true {
                let k = min(1, Date().timeIntervalSince(t0) / 0.46)
                self.iris = 0.5 * sin(.pi * k)
                if k >= 1 { self.iris = 0; break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private static func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private static func easeInOut(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
}

// 組み立ての例
//
// @StateObject private var dive = HashDiveModel()
// @Environment(\.accessibilityReduceMotion) private var reduceMotion
// VStack(spacing: 10) {
//     HashDiveArt(z: dive.z, iris: dive.iris)
//         .gesture(...)   // 横の DragGesture(minimumDistance: 8) → scrub / scrubEnded
//                         // 0.12秒 動かさなければ beginDive()、36pt 動いたら endDive(cancelled: true)、はなしたら endDive(cancelled: true)
//                         // 1.4秒たつと中で finishDive → onInvite
//         .accessibilityElement()
//         .accessibilityLabel("ともだちを追加")
//         .accessibilityAction { dive.onInvite() }   // 長押しなしで招待カード
//     Text(dive.caption).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
// }
// .onAppear { dive.reduceMotion = reduceMotion; dive.onInvite = { showInviteCard = true }; dive.appear() }
// .onDisappear { dive.disappear() }
