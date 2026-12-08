import SwiftUI

/// v111 §11:くり返しの 動きは「見えて いる 時 だけ」動かす。
/// 止める 条件 = アプリが 前に ない(`scenePhase != .active`)・ 画面から 消えて いる(`onDisappear`)・ 視差を へらす 設定。
/// 段階22(F-Z-22):くり返しの 動きは かならず ここの 部品を 通す。`TimelineView(.animation…)` と `repeatForever` を
/// ほかの ファイルに じかに 書くと テスト(Stage22CleanupTests)で 落ちる。
/// 使い方:
///  - 時計の 動き  →`PausableTimeline`(`TimelineView(.animation)` の かわり)
///  - 呼吸 ・ 点滅 →`.loopWhileVisible(_:autoreverses:value:)`(`withAnimation(... .repeatForever) { x = true }` の かわり)
///  - 値が 変わった 時に くり返す →`.repeatingAnimation(_:running:value:)`(`.animation(... .repeatForever, value:)` の かわり)
/// 止める 決まり(テストで 見る):アプリが 前に ない ・ 画面から 消えた ・ 視差を へらす の どれかで 止める
enum PausableTimelineRules {
    static func paused(reduceMotion: Bool, scenePhase: ScenePhase, visible: Bool) -> Bool {
        reduceMotion || scenePhase != .active || !visible
    }
    /// 段階22:呼ぶ 側の 止める 条件(paused)と 合わせる。
    /// stopsForReduceMotion = false は 押して いる 間の 進み ・ 1回きりの 演出(止めると 先へ 進めない 物)だけ
    static func paused(_ paused: Bool, stopsForReduceMotion: Bool, reduceMotion: Bool, scenePhase: ScenePhase, visible: Bool) -> Bool {
        paused || scenePhase != .active || !visible || (stopsForReduceMotion && reduceMotion)
    }
    /// くり返しの 動きを 流して よいか(loopWhileVisible ・ repeatingAnimation)
    static func loops(active: Bool, reduceMotion: Bool, scenePhase: ScenePhase, visible: Bool) -> Bool {
        active && visible && scenePhase == .active && !reduceMotion
    }
    /// くり返しの 動き(ここ 1か所で 作る)
    static func loop(_ base: Animation, autoreverses: Bool, delay: Double = 0) -> Animation {
        let a = base.repeatForever(autoreverses: autoreverses)
        return delay > 0 ? a.delay(delay) : a
    }
}

/// 段階65:画面に 出て いない 画面の 合図。MainNavigationView は Profile と Home を 消さずに のこす(opacity 0 ・ 画面の 外)ので
/// onDisappear が 来ない。置く 側が false を わたすと、その 中の くり返しの 動き(PausableTimeline ・ loopWhileVisible ・ repeatingAnimation)が 止まる。
/// 見えない 地球(TodayView の moonLayer ・ いつも opacity 0)にも 使う
private struct LTOnScreenKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var ltOnScreen: Bool {
        get { self[LTOnScreenKey.self] }
        set { self[LTOnScreenKey.self] = newValue }
    }
}

/// `TimelineView` の 1コマ(`ctx.date` を そのまま 読める)
struct PausableTimelineFrame {
    let date: Date
}

struct PausableTimeline<Content: View>: View {
    /// nil = 画面の 速さ(`TimelineView(.animation)` と 同じ)
    var minimumInterval: Double? = 1.0 / 30
    /// 呼ぶ 側の 止める 条件(押して いない ・ 終わった など)
    var paused: Bool = false
    /// 視差効果を 減らす で 止めるか。くり返しの 飾りは true。押して いる 間の 進み ・ 1回きりの 演出は false
    var stopsForReduceMotion: Bool = true
    /// 見えて いない 間も 1コマ だけは 出す(止めた 時の 見た目)
    @ViewBuilder var content: (PausableTimelineFrame) -> Content
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ltOnScreen) private var onScreen          // 段階65:うしろに のこした 画面では 止める
    /// はじめは 見えて いる 扱い(マスクや 背景の 中でも 止まった ままに ならない)。消えたら 止める
    @State private var visible = true
    var body: some View {
        TimelineView(.animation(minimumInterval: minimumInterval,
                                paused: PausableTimelineRules.paused(paused, stopsForReduceMotion: stopsForReduceMotion, reduceMotion: reduceMotion, scenePhase: scenePhase, visible: visible && onScreen))) { ctx in
            content(PausableTimelineFrame(date: ctx.date))
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }
}

/// 見えて いる 間 だけ `repeatForever` を 流す。止める 時は 動きを 消して 元の 値に もどす
private struct LoopWhileVisible<V: Equatable>: ViewModifier {
    let animation: Animation
    @Binding var value: V
    let from: V
    let to: V
    var active: Bool = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ltOnScreen) private var onScreen          // 段階65
    @State private var visible = false
    private var live: Bool { PausableTimelineRules.loops(active: active, reduceMotion: reduceMotion, scenePhase: scenePhase, visible: visible && onScreen) }

    func body(content: Content) -> some View {
        content
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: live) {
                if live {
                    value = from
                    withAnimation(animation) { value = to }
                } else {
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { value = from }
                }
            }
    }
}

/// `.animation(running ? A.repeatForever(...) : nil, value: v)` の かわり。見えない ・ 裏 ・ 視差を へらす では くり返さない
private struct RepeatingAnimation<V: Equatable>: ViewModifier {
    let animation: Animation
    let running: Bool
    /// くり返さない 時の 動き(nil = 動かさない)
    let otherwise: Animation?
    let value: V
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ltOnScreen) private var onScreen          // 段階65
    @State private var visible = true
    private var live: Bool { PausableTimelineRules.loops(active: running, reduceMotion: reduceMotion, scenePhase: scenePhase, visible: visible && onScreen) }

    func body(content: Content) -> some View {
        content
            .animation(live ? animation : otherwise, value: value)
            .onAppear { visible = true }
            .onDisappear { visible = false }
    }
}

/// 段階26:`.animation(... repeatForever, value:)` は 値が 変わらないと 止まらない。止まる 条件に なったら
/// 値(Bool の スイッチ)を 動き なしで false に もどし、動かせる 時に true に する(LoopWhileVisible と 同じ 形)
private struct RepeatingAnimationSwitch: ViewModifier {
    let animation: Animation
    let running: Bool
    @Binding var value: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ltOnScreen) private var onScreen          // 段階65
    @State private var visible = true
    private var live: Bool { PausableTimelineRules.loops(active: running, reduceMotion: reduceMotion, scenePhase: scenePhase, visible: visible && onScreen) }

    func body(content: Content) -> some View {
        content
            .animation(live ? animation : nil, value: value)
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: live) { RepeatingAnimationRules.apply(live: live, to: $value) }
    }
}

enum RepeatingAnimationRules {
    /// 動かせる → true(.animation の くり返しが 始まる)・ 止める → 動き なしで false(くり返しが 消える)
    static func apply(live: Bool, to value: Binding<Bool>) {
        if live {
            if !value.wrappedValue { value.wrappedValue = true }
        } else if value.wrappedValue {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { value.wrappedValue = false }
        }
    }
}

extension View {
    /// 例:`.loopWhileVisible(.easeInOut(duration: 1.2), value: $blink)`(false → true を くり返す)
    /// active = false の 間は 止めて 元の 値(false)に もどす
    func loopWhileVisible(_ base: Animation, autoreverses: Bool = true, delay: Double = 0, value: Binding<Bool>, active: Bool = true) -> some View {
        modifier(LoopWhileVisible(animation: PausableTimelineRules.loop(base, autoreverses: autoreverses, delay: delay), value: value, from: false, to: true, active: active))
    }
    func loopWhileVisible(_ base: Animation, autoreverses: Bool = true, delay: Double = 0, value: Binding<Double>, from: Double = 0, to: Double = 1, active: Bool = true) -> some View {
        modifier(LoopWhileVisible(animation: PausableTimelineRules.loop(base, autoreverses: autoreverses, delay: delay), value: value, from: from, to: to, active: active))
    }
    /// 例:`.repeatingAnimation(.easeInOut(duration: 1.7), running: running, value: on)`
    /// 注意:値を 呼ぶ 側が 持つ 形。見えなく なっても 値が 変わらないと くり返しは 止まらない
    /// (呼ぶ 側で 止める 時に 値を もどす。スイッチ だけ なら 下の Binding の 形を 使う)
    func repeatingAnimation<V: Equatable>(_ base: Animation, autoreverses: Bool = true, running: Bool = true, otherwise: Animation? = nil, value: V) -> some View {
        modifier(RepeatingAnimation(animation: PausableTimelineRules.loop(base, autoreverses: autoreverses), running: running, otherwise: otherwise, value: value))
    }
    /// 段階26:スイッチ(Bool)を ここで 動かす 形。見えない ・ 裏 ・ 視差を へらす では false に もどして くり返しを 止める
    /// 例:`.repeatingAnimation(.easeInOut(duration: 1.8), value: $isBreathing)`
    func repeatingAnimation(_ base: Animation, autoreverses: Bool = true, running: Bool = true, value: Binding<Bool>) -> some View {
        modifier(RepeatingAnimationSwitch(animation: PausableTimelineRules.loop(base, autoreverses: autoreverses), running: running, value: value))
    }
}
