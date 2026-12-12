import SwiftUI
import UIKit

// S112:0人の Home の 封筒を ていねいな 物に する(紙の すき目 ・ 型押し ・ 机の 光 ・ 封蝋の つや ・ 切手の 彫り ・ 傾き ・ 押す ・ 送る)。
// 動かすのは 位置 ・ 傾き ・ 大きさ ・ 不透明度 だけ(ぼかしの 半径は 変えない)。くり返さない。
// 止まって いる 時に 動くのは 端末を 傾けた 時 だけ(GlassTilt ・ 見えて いる 間 だけ ・ 視差効果を減らす では 止める)。
// 封筒から 何も 出さない(ユーザーの 決定 2026-12-08)。紙の 絵は 1回 だけ 描いて 並べる(毎コマ 描かない)。

// MARK: - 送る(タップ)

/// タップ:封筒が 少し 持ち上がる → 右上へ 飛んで 消える(この 間に 前と 同じ 行き先 = よぶ シート / お知らせ を ひらく)。
/// 上の シートが 閉じたら 下から そっと 置かれる。シートが 出なかった 時は fallback 秒で もどる。視差効果を減らす では 飛ばさず すぐ ひらく
enum ZeroEnvelopeSendS112 {
    enum Phase: Int { case rest, lift, away, returning }

    static func flies(reduceMotion: Bool) -> Bool { !reduceMotion }
    /// 持ち上がる(はやく 止まる)→ 飛ぶ(だんだん 速く)→ もどる(紙が 置かれる 時と 同じ 曲線)
    static let liftDuration: Double = 0.14
    static let lift = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: liftDuration)
    static let awayDuration: Double = 0.42
    static let away = Animation.timingCurve(0.55, 0, 0.8, 0.35, duration: awayDuration)
    static let back = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.75)
    /// 行き先を ひらく 時(秒):持ち上がり おわって 飛びはじめる 時
    static var actionAt: Double { liftDuration }
    /// 上に 何も 出なかった 時に もどす(飛んで から の 秒)
    static let fallback: Double = 1.2
    /// 飛ぶ 時の 振動(上がる 曲線)。HAPTICS の 20種類 から
    static let haptic: Haptics.Kind = .vui

    /// 位置(k = 1 の pt)・ 傾き(度)・ 大きさ ・ 不透明度
    static func offset(_ p: Phase) -> CGSize {
        switch p {
        case .rest: .zero
        case .lift: CGSize(width: 0, height: -7)
        case .away: CGSize(width: 96, height: -150)
        case .returning: CGSize(width: 0, height: 26)
        }
    }
    static func spin(_ p: Phase) -> Double {
        switch p { case .rest: 0; case .lift: -1.5; case .away: 12; case .returning: -3 }
    }
    static func scale(_ p: Phase) -> CGFloat {
        switch p { case .rest: 1; case .lift: 1.035; case .away: 0.82; case .returning: 0.96 }
    }
    static func opacity(_ p: Phase) -> Double { p == .away || p == .returning ? 0 : 1 }
}

// MARK: - 傾き(端末)

/// 端末の 傾き(GlassTilt ・ -1〜1)で 封筒を 3D に 少し 傾け、紙と 封蝋の つやを 動かす。
/// まっすぐ 持てば 0(紙の 光は 見えない)。登場 ・ 送る 間 ・ 画面の 外 ・ 上に シート ・ 視差効果を減らす では 止める
enum ZeroEnvelopeTiltS112 {
    static let yaw: Double = 7, pitch: Double = 5
    static let perspective: CGFloat = 0.6

    static func runs(onScreen: Bool, covered: Bool, reduceMotion: Bool, resting: Bool) -> Bool {
        onScreen && !covered && !reduceMotion && resting
    }

    @MainActor static func value(_ t: GlassTilt?) -> (x: Double, y: Double) {
        #if DEBUG
        if let d = debugValue { return d }
        #endif
        guard let t else { return (0, 0) }
        return (t.x, t.y)
    }

    /// 紙の 光の 強さ:傾けた ぶん だけ(0 〜 0.28)
    static func gleam(_ v: (x: Double, y: Double)) -> Double { min(1, hypot(v.x, v.y) * 1.4) * 0.28 }
    /// 紙の 光の 位置(紙の 幅 ・ 高さに 対する 割合):傾けた 向きと 逆へ 流れる
    static func gleamShift(_ v: (x: Double, y: Double)) -> CGSize { CGSize(width: -v.x * 0.42, height: -v.y * 0.5) }
    /// 封蝋の つやの 位置(封蝋の 直径に 対する 割合)。まっすぐ なら 左上
    static func sealShift(_ v: (x: Double, y: Double)) -> CGSize { CGSize(width: -0.13 - v.x * 0.16, height: -0.15 - v.y * 0.14) }

    #if DEBUG
    /// DEBUG `-debugEnvelopeTilt 0.6,-0.4`(シミュレータは 傾きが 取れない ・ スクショ 用)
    static let debugValue: (x: Double, y: Double)? = {
        guard let raw = UserDefaults.standard.string(forKey: "debugEnvelopeTilt") else { return nil }
        let n = raw.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        return n.count == 2 ? (max(-1, min(1, n[0])), max(-1, min(1, n[1]))) : nil
    }()
    #endif
}

/// 封筒 全体を 傾ける(この 修飾の 中 だけ 毎コマ 読む ・ 中身は 描きなおさない)
struct ZeroEnvelopeTiltModS112: ViewModifier {
    var tilt: GlassTilt?
    func body(content: Content) -> some View {
        let v = ZeroEnvelopeTiltS112.value(tilt)
        content
            .rotation3DEffect(.degrees(v.x * ZeroEnvelopeTiltS112.yaw), axis: (x: 0, y: 1, z: 0), perspective: ZeroEnvelopeTiltS112.perspective)
            .rotation3DEffect(.degrees(-v.y * ZeroEnvelopeTiltS112.pitch), axis: (x: 1, y: 0, z: 0), perspective: ZeroEnvelopeTiltS112.perspective)
    }
}

/// 紙の 上を 流れる やわらかい 光(決まった グラデを 位置 ・ 不透明度 だけで 動かす)
struct ZeroPaperGleamS112: View {
    var tilt: GlassTilt?
    var w: CGFloat
    var h: CGFloat
    var body: some View {
        let v = ZeroEnvelopeTiltS112.value(tilt), s = ZeroEnvelopeTiltS112.gleamShift(v)
        Rectangle()
            .fill(EllipticalGradient(colors: [.white, .white.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
            .frame(width: w * 0.9, height: h * 0.9)
            .offset(x: s.width * w, y: s.height * h)
            .opacity(ZeroEnvelopeTiltS112.gleam(v))
            .frame(width: w, height: h)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 封蝋の つや(ろうの 形で 切る ・ 位置 だけ 動かす)
struct ZeroSealGleamS112: View {
    var tilt: GlassTilt?
    var d: CGFloat
    var body: some View {
        let s = ZeroEnvelopeTiltS112.sealShift(ZeroEnvelopeTiltS112.value(tilt))
        Rectangle()
            .fill(EllipticalGradient(colors: [.white.opacity(0.5), .white.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
            .frame(width: d * 0.5, height: d * 0.3)
            .rotationEffect(.degrees(-38))
            .offset(x: s.width * d, y: s.height * d)
            .frame(width: d, height: d)
            .clipShape(ZeroWaxShapeV172())
            .blendMode(.screen)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - 紙 ・ インクの 絵(1回 だけ 描く)

enum ZeroEnvelopeTextureS112 {
    /// すき目(2.4pt ごとの 細い 横の 線)・ 鎖の 線(縦 30pt ごと)・ 長い 繊維。120pt 四方 ・ 並べて 敷く
    @MainActor static let laid: UIImage = ZeroPaperTextureV172.render(side: 120) { c, s in
        var rng = ZeroLCGV172(seed: 0x1A1D_5112)
        let ink = UIColor(LTColor.chekiInkV169)
        var y: CGFloat = 0
        while y < s - 0.01 {
            c.setFillColor(ink.withAlphaComponent(0.012 + rng.next() * 0.014).cgColor)
            c.fill(CGRect(x: 0, y: y, width: s, height: 0.5))
            y += 2.4
        }
        for i in 0..<4 {
            c.setFillColor(ink.withAlphaComponent(0.022).cgColor)
            c.fill(CGRect(x: CGFloat(i) * 30 + 14, y: 0, width: 0.6, height: s))
        }
        for _ in 0..<16 {
            let x = rng.next() * s, y = rng.next() * s, len = 8 + rng.next() * 10, a = rng.next() * .pi * 2, bend = (rng.next() - 0.5) * 4
            let color = ink.withAlphaComponent(0.03 + rng.next() * 0.025)
            ZeroPaperTextureV172.wrap(c, s, x, y) { px, py in
                c.setStrokeColor(color.cgColor); c.setLineWidth(0.3); c.setLineCap(.round)
                c.move(to: CGPoint(x: px, y: py))
                c.addQuadCurve(to: CGPoint(x: px + cos(a) * len, y: py + sin(a) * len),
                               control: CGPoint(x: px + cos(a) * len / 2 - sin(a) * bend, y: py + sin(a) * len / 2 + cos(a) * bend))
                c.strokePath()
            }
        }
    }

    /// 消印の インクの かすれ(黒の 地に 小さな 抜け ・ マスクに 使う)。80pt 四方
    @MainActor static let inkWear: UIImage = ZeroPaperTextureV172.render(side: 80) { c, s in
        c.setFillColor(UIColor.black.cgColor)
        c.fill(CGRect(x: 0, y: 0, width: s, height: s))
        c.setBlendMode(.destinationOut)
        var rng = ZeroLCGV172(seed: 0x1C4E_5112)
        for _ in 0..<260 {
            let x = rng.next() * s, y = rng.next() * s, r = 0.25 + rng.next() * 0.8
            let a = 0.45 + rng.next() * 0.55
            ZeroPaperTextureV172.wrap(c, s, x, y) {
                c.setFillColor(UIColor.black.withAlphaComponent(a).cgColor)
                c.fillEllipse(in: CGRect(x: $0 - r, y: $1 - r, width: r * 2, height: r * 2))
            }
        }
    }
}

// MARK: - 形(決まった 形 ・ 毎コマ 計算しない)

/// ふたの 型押し:ふたの 2つの 辺に 平行な 細い 線(inset だけ 内側)。上の ふちには つけない
struct ZeroFlapEmbossS112: Shape {
    var inset: CGFloat
    func path(in r: CGRect) -> Path {
        let dx = r.width / 2, dy = r.height
        guard dx > 0, dy > inset * 2 else { return Path() }
        let len = hypot(dx, dy)
        let tip = CGPoint(x: r.midX, y: r.maxY - inset * len / dx - r.height * 0.035)
        let top = r.minY + inset
        let run = (tip.y - top) * dx / dy
        var p = Path()
        p.move(to: CGPoint(x: tip.x - run, y: top))
        p.addLine(to: tip)
        p.addLine(to: CGPoint(x: tip.x + run, y: top))
        return p
    }
}

/// 封蝋の 目盛り(時計の 印 ・ 12時と 6時は 長い)。3時と 9時は 刻印 9:00 の 字に かかるので 置かない(10本)
struct ZeroSealTicksS112: Shape {
    var length: CGFloat
    static let hours: [Int] = (0..<12).filter { $0 % 6 != 0 }
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), rad = min(r.width, r.height) / 2
        var p = Path()
        for i in Self.hours {
            let t = Double(i) / 12 * 2 * .pi
            let l = i % 3 == 0 ? length * 1.7 : length
            p.move(to: CGPoint(x: c.x + rad * cos(t), y: c.y + rad * sin(t)))
            p.addLine(to: CGPoint(x: c.x + (rad - l) * cos(t), y: c.y + (rad - l) * sin(t)))
        }
        return p
    }
}

/// 切手の 彫り(まんなか から 外へ 放射の 細い 線 ・ まんなかは あける)
struct ZeroStampRaysS112: Shape {
    var count = 36
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        let r0 = min(r.width, r.height) * 0.36, r1 = hypot(r.width, r.height) * 0.6
        var p = Path()
        for i in 0..<count {
            let t = Double(i) / Double(count) * 2 * .pi
            p.move(to: CGPoint(x: c.x + r0 * cos(t), y: c.y + r0 * sin(t)))
            p.addLine(to: CGPoint(x: c.x + r1 * cos(t), y: c.y + r1 * sin(t)))
        }
        return p
    }
}

/// 机の 上の 光の だまり(紙の 色 ・ ごく うすく)。黒い 地でも 封筒の 影が 見える ように 下に 敷く(動かさない)
struct ZeroDeskLightS112: View {
    var w: CGFloat
    var h: CGFloat
    var k: CGFloat
    var body: some View {
        Rectangle()
            .fill(EllipticalGradient(colors: [LTColor.paperMidV169.opacity(0.085), LTColor.paperMidV169.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
            .frame(width: w * 1.6, height: h * 1.3)
            .offset(y: 22 * k)
            .frame(width: w, height: h)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
