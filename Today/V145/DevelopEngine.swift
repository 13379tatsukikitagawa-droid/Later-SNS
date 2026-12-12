// DevelopEngine.swift — Lattag v145
// 現像エンジンの「数字」と「時間」。絵は InstaxDevelop.metal（同じ式）。
// モックの parts/app.js（dvGrade / dvEmerge / dvStep / latentT / rvTiming）と同じ。数字を変える時は全部そろえる。

import SwiftUI

enum Develop {
    /// 現像前の膜（うす灰緑）
    static let veil = SIMD3<Float>(0.79, 0.83, 0.81)
    static let veilColor = Color(red: 0.79, green: 0.83, blue: 0.81)

    /// 現像中（9:00 まで）の上限。ここまでは形が出ない（入力も 6×8 の気配だけ）
    static let latentMax: Double = 0.34
    static let latentECap: Double = 0.55
    static let latentSatK: Double = 1.25

    static func sstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let k = min(max((x - a) / (b - a), 0), 1); return k * k * (3 - 2 * k)
    }
    /// 浮かび方：暗い所ほど早い
    static func emerge(y: Float, t: Float) -> Float {
        let a = 0.02 + 0.30 * powf(max(y, 0), 1.2); return sstep(a, a + 0.55, t)
    }

    struct Grade { var sat: Float; var con: Float; var gam: Float; var cast: SIMD3<Float> }
    /// 色づけ：はじめは青みどり寄りでうすく、最後にあたたかく。t>1 は後追い
    static func grade(_ t: Float) -> Grade {
        let deep = min(max((t - 1) / 0.12, 0), 1), cool = 1 - sstep(0.25, 0.85, t), warm = sstep(0.65, 1, t)
        return Grade(sat: (0.30 + 0.70 * sstep(0.2, 0.95, t)) * (1 + 0.08 * deep),
                     con: (0.72 + 0.28 * sstep(0, 0.9, t)) * (1 + 0.05 * deep),
                     gam: 1 + 0.14 * deep,
                     cast: SIMD3(-0.035 * cool + 0.012 * warm, 0.018 * cool + 0.004 * warm, 0.020 * cool - 0.018 * warm))
    }
    /// CPU 版（ステップウェッジの色を出す時だけ使う。絵はシェーダー）
    static func develop(_ src: SIMD3<Float>, t: Float, eCap: Float = 1, satK: Float = 1) -> SIMD3<Float> {
        let y = src.x * 0.299 + src.y * 0.587 + src.z * 0.114
        let e = min(emerge(y: y, t: t), eCap), g = grade(t)
        var c = SIMD3<Float>(repeating: y) + (src - SIMD3<Float>(repeating: y)) * (g.sat * satK)
        c = (c - 0.5) * g.con + 0.5 + g.cast
        if g.gam != 1 { c = SIMD3(powf(max(c.x, 0), g.gam), powf(max(c.y, 0), g.gam), powf(max(c.z, 0), g.gam)) }
        return veil + (c - veil) * e
    }
}

// MARK: - 現像中：1時間に1段

/// 濃くなるのは1時間に1段（何度見に来ても、1時間のうちは変わらない＝見に来る理由を作らない）
struct DevelopStep: Equatable {
    let done: Int            // 済んだ段
    let total: Int           // 段の数（撮った時刻 → 次の日 9:00）
    let totalSeconds: TimeInterval

    init(shotAt: Date, opensAt: Date, now: Date) {
        totalSeconds = opensAt.timeIntervalSince(shotAt)
        total = max(1, Int(ceil(totalSeconds / 3600)))
        done = min(max(Int(floor(now.timeIntervalSince(shotAt) / 3600)), 0), total)
    }
    /// 気配の濃さ。9:00 の前の1時間で、いちばん濃い気配になる
    var latentT: Double {
        let f = min(1, Double(done) / Double(max(1, total - 1)))
        return Develop.latentMax * (1 - pow(1 - f, 1.5))
    }
}

// MARK: - ひらく：現像の時計

/// 絵（シェーダーの t）と振動（AHAP）が同じ時計で進む。あたためる（長押し）間は 8 倍
@Observable final class RevealClock {
    private var base: TimeInterval = 0
    private var since = Date()
    private(set) var rate: Double = 1

    func start(at date: Date = .now) { base = 0; since = date; rate = 1 }
    func value(at date: Date) -> TimeInterval { base + date.timeIntervalSince(since) * rate }
    func setRate(_ r: Double, at date: Date = .now) { base = value(at: date); since = date; rate = r }
}

enum RevealTiming {
    enum Phase { case wave, milky, develop, after }
    struct State { var phase: Phase; var t: Double; var front: Double }   // front: 現像液の先（0＝上・1＝下）。なければ −1

    static let warmRate: Double = 8
    static func doneAt(reduceMotion: Bool) -> TimeInterval { reduceMotion ? 2.3 : 11 }
    static func endAt(reduceMotion: Bool) -> TimeInterval { doneAt(reduceMotion: reduceMotion) + 60 }

    /// | 0–0.7 現像液が下から上へ | 0.7–2.0 真っ白な膜 | 2.0–11 現像 t 0→1 | 11– 後追い t 1→1.12 |
    static func state(at c: TimeInterval, reduceMotion: Bool) -> State {
        if reduceMotion {
            if c < 0.3 { return State(phase: .milky, t: 0, front: -1) }
            if c < 2.3 { return State(phase: .develop, t: (c - 0.3) / 2, front: -1) }
            return State(phase: .after, t: 1 + 0.12 * (1 - exp(-(c - 2.3) / 20)), front: -1)
        }
        if c < 0.7 {
            let k = c / 0.7; return State(phase: .wave, t: Develop.latentMax, front: 1 - k * k * (3 - 2 * k))
        }
        if c < 2 { return State(phase: .milky, t: 0, front: -1) }
        if c < 11 { let k = (c - 2) / 9; return State(phase: .develop, t: k * k * (3 - 2 * k), front: -1) }
        return State(phase: .after, t: 1 + 0.12 * (1 - exp(-(c - 11) / 20)), front: -1)
    }
}

// MARK: - シェーダーを t でなめらかに動かす

/// t を Animatable にして、withAnimation で 0→目標 へ動かせるようにする
struct DevelopEffect: ViewModifier, Animatable {
    var t: Double
    var eCap: Double = 1
    var satK: Double = 1
    var front: Double = -1
    var animatableData: Double { get { t } set { t = newValue } }

    func body(content: Content) -> some View {
        let t = Float(t), eCap = Float(eCap), satK = Float(satK), front = Float(front)
        content.visualEffect { c, proxy in
            c.colorEffect(ShaderLibrary.instaxDevelop(.float2(proxy.size), .float(t), .float(eCap), .float(satK), .float(front)))
        }
    }
}

// MARK: - 段階95:現像中の プリントが 時間で 濃くなる(不透明度 だけ)

/// 前は シェーダーの t を 0〜0.34(latentMax)で 動かして いた。浮かび方(emerge)は t ≒ 0.15〜0.25 から 始まる ので、
/// 撮って 10時間(進み 40%)でも t ≒ 0.20 → 像は 1〜3% しか 出ず、9:00 の 直前でも 中間の 色で 3割 弱。ずっと うすい 灰色の ままだった。
/// 今は できあがりの 色の 気配(6×8 → 60×80 の 1回 だけ 作る ぼやけた 絵)を 膜の 上に 重ね、不透明度 だけを 時間(9:00 まで の 進み)で 上げる。
/// 9:00 まえは 0.85 で 止める(自分にも はっきりは 見せない ・ 形は 6×8 なので もともと 出ない)
enum DevelopProgressV175 {
    /// 9:00 まえの いちばん 濃い 所
    static let maxOpacity: Double = 0.85
    /// 撮った 時 でも 少しだけ 色を 出す(撮った ばかりでも 「現像が 始まった」と わかる)
    static let minOpacity: Double = 0.06

    /// 撮った 時刻 → ひらく 時刻(次の 9:00)の うち、いま どこまで 来たか(0〜1)
    static func progress(shotAt: Date, opensAt: Date, now: Date) -> Double {
        let total = opensAt.timeIntervalSince(shotAt)
        guard total > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(shotAt) / total))
    }

    /// 進み → 像の 不透明度。はじめは 早く 濃くなり(チェキと 同じ)、9:00 の 手前で 0.85 に 近づく
    static func opacity(progress p: Double) -> Double {
        let q = min(1, max(0, p))
        return minOpacity + (maxOpacity - minOpacity) * (1 - pow(1 - q, 1.6))
    }
}

extension LatentGrid {
    /// できあがりの 色(Develop.develop t = 1)に した 気配を 60×80 に のばした 絵。1回 だけ 作って 不透明度 だけで 見せる
    func developedImage() -> CGImage? {
        var out = rgb
        for i in 0..<(Self.cols * Self.rows) where rgb.indices.contains(i * 3 + 2) {
            let c = Develop.develop(SIMD3(rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]), t: 1)
            out[i * 3] = c.x; out[i * 3 + 1] = c.y; out[i * 3 + 2] = c.z
        }
        return LatentGrid(rgb: out).smoothImage()
    }
}
