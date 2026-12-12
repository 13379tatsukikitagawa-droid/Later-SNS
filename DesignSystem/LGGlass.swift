import SwiftUI
internal import Combine
import CoreMotion

/// ふちの 光の 向き(PROMPT_v65 §6)。端末の かたむき(Core Motion)を なめらかに 追う。
/// 角度 = 210° + 横の かたむき × 70°。2.5秒 触らないと ゆっくり 自動で ゆれる。Reduce Motion では 210° で 止める。
@MainActor
final class LGLightDirection: ObservableObject {
    static let shared = LGLightDirection()
    @Published private(set) var angle: Double = 210

    private let motion = CMMotionManager()
    private var smoothRoll = 0.0, smoothPitch = 0.0
    private var lastTouch = Date.distantPast
    private var timer: Timer?
    private var users = 0
    /// 段階26:視差効果を 減らす か(テストで 差しかえる)
    private let reduceMotion: () -> Bool
    private var observer: NSObjectProtocol?
    /// Timer と Core Motion が 動いて いるか
    var isRunning: Bool { timer != nil }

    init(reduceMotion: @escaping () -> Bool = { UIAccessibility.isReduceMotionEnabled }) {
        self.reduceMotion = reduceMotion
        observer = NotificationCenter.default.addObserver(forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func start() {
        users += 1
        refresh()
    }

    func stop() {
        users = max(0, users - 1)
        refresh()
    }

    /// 段階26:使う 人が いて、視差効果を 減らす で ない 時 だけ Timer と Core Motion を 動かす(減らす では 210° で 止めて 何も 動かさない)
    func refresh() {
        let want = LGLightRules.runs(users: users, reduceMotion: reduceMotion())
        if !want, reduceMotion(), angle != 210 { angle = 210 }
        guard want != isRunning else { return }
        if want {
            if motion.isDeviceMotionAvailable {
                motion.deviceMotionUpdateInterval = 1.0 / 30
                motion.startDeviceMotionUpdates()
            }
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } else {
            timer?.invalidate(); timer = nil
            motion.stopDeviceMotionUpdates()
        }
    }

    /// 指で なぞって いる 間の 位置(-1〜1)
    func touch(x: Double) { lastTouch = Date(); smoothRoll = max(-1, min(1, x)) }

    private func tick() {
        // 画面が 前に 出て いない とき(バックグラウンド)は 計算しない
        guard UIApplication.shared.applicationState == .active else { return }
        if reduceMotion() { if angle != 210 { angle = 210 }; return }
        var roll = smoothRoll, pitch = smoothPitch
        let idle = Date().timeIntervalSince(lastTouch) > 2.5
        if let m = motion.deviceMotion {
            roll = max(-1, min(1, m.attitude.roll / (.pi / 4)))
            pitch = max(-1, min(1, m.attitude.pitch / (.pi / 4)))
        } else if idle {
            let t = Date.timeIntervalSinceReferenceDate
            roll = sin(2 * .pi * 0.35 * t)
            pitch = sin(2 * .pi * 0.27 * t)
        }
        if Date().timeIntervalSince(lastTouch) > 0.2 {
            smoothRoll += (roll - smoothRoll) * 0.08
            smoothPitch += (pitch - smoothPitch) * 0.08
        }
        // 0.4° 未満の 変化では 公開しない(読んで いる 全部の ふちが 作り直されるのを へらす)
        let next = 210 + smoothRoll * 70
        if abs(next - angle) >= 0.4 { angle = next }
    }
}

enum LGLightRules {
    static func runs(users: Int, reduceMotion: Bool) -> Bool { users > 0 && !reduceMotion }
}

/// ふちの 光の 絵(角度の グラデーション)。1回 だけ 作って 使いまわす(ジェネリックな 型には static を 置けない ため ここ)
enum LGGlassConic {
    /// 白 95% → 22% 地点 18% → 45% 地点 8% → 52% 地点 55% → 72% 地点 12% → 白 95%(PROMPT_v65 §6)
    static let image: UIImage = {
        let n = 256
        return UIGraphicsImageRenderer(size: CGSize(width: n, height: n)).image { ctx in
            let stops: [(Double, CGFloat)] = [(0, 0.95), (0.22, 0.18), (0.45, 0.08), (0.52, 0.55), (0.72, 0.12), (1, 0.95)]
            func alpha(_ t: Double) -> CGFloat {
                for i in 1..<stops.count where t <= stops[i].0 {
                    let a = stops[i - 1], b = stops[i], k = CGFloat((t - a.0) / (b.0 - a.0))
                    return a.1 + (b.1 - a.1) * k
                }
                return stops.last!.1
            }
            let c = CGPoint(x: Double(n) / 2, y: Double(n) / 2)
            let steps = 360
            for i in 0..<steps {
                let t = Double(i) / Double(steps)
                let a0 = t * 2 * .pi - .pi / 2, a1 = (t + 1.0 / Double(steps) * 1.2) * 2 * .pi - .pi / 2
                let path = UIBezierPath()
                path.move(to: c)
                path.addArc(withCenter: c, radius: CGFloat(n), startAngle: CGFloat(a0), endAngle: CGFloat(a1), clockwise: true)
                path.close()
                UIColor.white.withAlphaComponent(alpha(t)).setFill()
                path.fill()
            }
        }
    }()
}

/// ふちの 光(角度の グラデーション)。iOS 26 より 前の 端末で 使う。
/// 角度の グラデーションの 絵は 1回 だけ 作って 使いまわし、傾きでは 絵を 回転させる だけ(毎回 描きなおさない)。
/// 段階53:形は 角丸の 四角 だけで なく、カプセル ・ 丸 にも 使える(ふちを 形に そって 切る)
struct LGGlassEdge<S: InsettableShape>: View {
    var shape: S
    var width: CGFloat = 1.2
    @ObservedObject private var light = LGLightDirection.shared

    init(shape: S, width: CGFloat = 1.2) { self.shape = shape; self.width = width }

    var body: some View {
        // 角度 0 = 真上。モックの `from <angle>deg` と 同じ 向きで 回す
        Color.clear
            .overlay {
                Image(uiImage: LGGlassConic.image).resizable().frame(width: 600, height: 600)
                    .rotationEffect(.degrees(light.angle))
            }
            .mask(shape.strokeBorder(Color.white, lineWidth: width))
            .allowsHitTesting(false)
            .onAppear { light.start() }
            .onDisappear { light.stop() }
    }
}

/// 動かない ふちの 光(角度 210° で 止めた 同じ 絵)。`.ltGlass` の iOS 26 より 前の ふち。
/// LGLightDirection を 見ない ので、Core Motion ・ 30Hz の Timer ・ 毎回の 描きなおしが 動かない
/// (カメラの ズーム ・ トーストなど、撮影中や 動きの 間にも 出る ガラスに 重い 仕事を させない。CLAUDE.md 重さ)
struct LGGlassStaticEdge<S: InsettableShape>: View {
    /// 止めた 角度(LGLightDirection の 初めの 値 ・ 視差効果を減らす の 時と 同じ)
    static var angle: Double { 210 }
    var shape: S
    var width: CGFloat = 1.2

    var body: some View {
        Color.clear
            .overlay {
                Image(uiImage: LGGlassConic.image).resizable().frame(width: 600, height: 600)
                    .rotationEffect(.degrees(Self.angle))
            }
            .mask(shape.strokeBorder(Color.white, lineWidth: width))
            .allowsHitTesting(false)
    }
}

extension LGGlassEdge where S == RoundedRectangle {
    init(radius: CGFloat, width: CGFloat = 1.2) { self.init(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), width: width) }
}

/// すりガラス(1つの 入口 `.ltGlass`)。iOS 26:`.glassEffect`(押せる 物は `.interactive()`)。
/// それ より 前:`.ultraThinMaterial` + 白 12% + ふちの 光(CLAUDE.md の ガラスの 決まり)。
/// ふちの 光は ふだん 止めた まま(LGGlassStaticEdge)。傾きに ついて 動く ふち(LGGlassEdge ・ Core Motion + 30Hz)は
/// 前から ある `.lgGlass` だけ(段階53 より 前と 同じ)。
struct LTGlassModifier<S: InsettableShape>: ViewModifier {
    var shape: S
    var interactive: Bool
    var edge: CGFloat
    /// ふちの 光を 端末の 傾きで 動かすか(`.lgGlass` だけ true)
    var followsTilt: Bool = false

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), LGGlassMode.native {
            if interactive { content.glassEffect(.regular.interactive(), in: shape) }
            else { content.glassEffect(.regular, in: shape) }
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(Color.white.opacity(0.12), in: shape)
                .overlay {
                    if followsTilt { LGGlassEdge(shape: shape, width: edge) }
                    else { LGGlassStaticEdge(shape: shape, width: edge) }
                }
        }
    }
}

extension View {
    /// 段階53:ガラスの 入口は これ 1つ。ガラスは「浮いている 操作」だけに 使う(DESIGN_SPEC 4.3 ・ 1画面 8枚まで)。
    /// iOS 26 は Liquid Glass、それより 前は マテリアル + 白 12% + 止めた ふちの 光(Core Motion ・ Timer は 動かさない)。
    /// 生の `.ultraThinMaterial` は 画面で 書かない
    func ltGlass<S: InsettableShape>(in shape: S, interactive: Bool = false, edge: CGFloat = 1.2) -> some View {
        modifier(LTGlassModifier(shape: shape, interactive: interactive, edge: edge, followsTilt: false))
    }

    /// 前の 名前(角丸の 四角の ガラス)。iOS 26 より 前は ふちの 光が 傾きで 動く(段階53 より 前と 同じ)
    func lgGlass(radius: CGFloat = 18, interactive: Bool = false, edge: CGFloat = 1.2) -> some View {
        modifier(LTGlassModifier(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), interactive: interactive, edge: edge, followsTilt: true))
    }
}

// MARK: - iOS の 版の 分かれ目(ここだけに まとめる。画面ごとには 書かない)

enum LGGlassMode {
    /// iOS 26 の 本物の Liquid Glass を 使うか。DEBUG は `-debugLegacyGlass 1` で iOS 26 でも 代わりの 見た目を 出せる
    static var native: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugLegacyGlass") { return false }
        #endif
        if #available(iOS 26.0, *) { return true }
        return false
    }
}

extension View {
    /// スクロールの ふちを やわらかく(iOS 26 だけ。それ より 前は なにも しない)
    @ViewBuilder func lgScrollEdgeSoft() -> some View {
        if #available(iOS 26.0, *) { self.scrollEdgeEffectStyle(.soft, for: .top) } else { self }
    }

    /// 下へ スクロールで タブバーが ちぢむ(iOS 26 だけ)
    @ViewBuilder func lgTabBarMinimize() -> some View {
        if #available(iOS 26.0, *) { self.tabBarMinimizeBehavior(.onScrollDown) } else { self }
    }
}

/// ガラスを まとめる 入れもの。iOS 26 = `GlassEffectContainer`(近づくと くっつく)、それ より 前 = ただの まとまり。
struct LGGlassGroup<Content: View>: View {
    var spacing: CGFloat = 20
    @ViewBuilder var content: () -> Content
    var body: some View {
        if #available(iOS 26.0, *), LGGlassMode.native {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

/// 段階72:ガラスの 字(夜の 画面 ・ ユーザーの 決定 2026-12-09「文字の 部分は グラスの 質感」)。
/// 字の 形の 中に すりガラス(上が 明るい 白の グラデ)+ ななめの 光 + 上の ふちの 光 + 下の 影。色は 白の 濃さ だけ(新しい 色は 作らない)。
/// 動きなし(毎コマ 計算する ぼかし なし)。字の 色は `LTGlassText.fill(_:)` を foregroundStyle に わたす
enum LTGlassText {
    /// strength 1 = 大きな 数字、0.72 = 小さな 字(ink2 の 明るさ)
    static func fill(_ strength: Double = 1) -> LinearGradient {
        LinearGradient(stops: [.init(color: .white.opacity(0.97 * strength), location: 0),
                               .init(color: .white.opacity(0.58 * strength), location: 0.56),
                               .init(color: .white.opacity(0.80 * strength), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
    static let sheen = LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.18),
                                              .init(color: .white.opacity(0.6), location: 0.42),
                                              .init(color: .white.opacity(0), location: 0.62)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct LTGlassTextModifier: ViewModifier {
    var strength: Double
    func body(content: Content) -> some View {
        content
            .overlay { LTGlassText.sheen.opacity(strength).mask(content).blendMode(.plusLighter).allowsHitTesting(false).accessibilityHidden(true) }
            .shadow(color: .white.opacity(0.22 * strength), radius: 0.6, y: -0.6)      // 上の ふち
            .shadow(color: .black.opacity(0.5), radius: 8, y: 4)                       // 下に うく
    }
}

extension View {
    /// 段階72:ガラスの 字の 光と 影(字の 色は LTGlassText.fill で)
    func ltGlassText(_ strength: Double = 1) -> some View { modifier(LTGlassTextModifier(strength: strength)) }
}
