import SwiftUI

// F-D-02(段階2):申請・承認の 部品は これ 1つ(相手の プロフィール・Friends シート・お知らせ・知りあいかも・Friends 画面の 申請の 行・
//  /u/<ID> の カード・「続きから」の @ID)。
//  押した →(置き場所の 今の 押した 振動)→ 読みこみ表示で 押せなく する → サーバーの 返事 →
//   成功:そこで はじめて 表示を 変え(呼ぶ 側の onSuccess)置き場所の 今の 成功の 振動
//   失敗:表示は 元のまま(返事の 前に 何も 変えない)・ warn ・「送れませんでした」の 1行(読み上げ つき)
//  振動の 種類は 置き場所ごとの まま(段階2 では 鳴らす 時だけ 返事の あとへ)。見た目(ボタンの 形)も 置き場所ごとの まま。
//  正しい 形の 見本は @ID で さがす 画面(FriendsV68View の approve / sendRequest)。

enum FriendActionV165 {
    /// 送れなかった 時の 1行(DESIGN_SPEC 7.6「送れない」)
    static let failedText = "送れませんでした"
}

/// 押してから 返事までの 動き。画面から 切りはなして テストする(LaterTests/Stage02FixesTests)
@MainActor @Observable
final class FriendActionRunnerV165 {
    /// 返事を 待って いる 間(読みこみ表示・押せない)
    private(set) var busy = false
    /// 押した 時と 失敗(warn)の 振動の 出口(本番は Haptics.play。テストで 差しかえる)
    @ObservationIgnored var haptic: (Haptics.Kind) -> Void = { Haptics.play($0) }
    /// 押した 振動から 結果の 振動までを あける 待ち(本番は Task.sleep。テストで 差しかえる)
    @ObservationIgnored var wait: (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    /// 押した 時の 振動から 結果の 振動までの 最短の 間。すぐ 返る 失敗(通信なし・相手が 見つからない)でも
    /// warn が Haptics の 全体の 間引き(40ms)で 消えない ように。押した 時に 鳴らさない 所では 待たない
    static let resultGap: TimeInterval = Haptics.globalGap + 0.02

    /// pressHaptic = 押した 時の 振動(nil = 鳴らさない)・ onBusy = 返事を 待つ 間 true(同じ 行の ×・「けす」を 止める)・
    /// successHaptic = 成功の 振動(返事の あと・onSuccess の すぐ あと)。
    /// 返り値:nil = 返事を 待って いる 間に 押された(2回 送らない)・ true = 成功 ・ false = 失敗
    @discardableResult
    func press(pressHaptic: Haptics.Kind? = nil,
               perform: () async -> Bool,
               onBusy: (Bool) -> Void = { _ in },
               onSuccess: () -> Void,
               successHaptic: @MainActor () -> Void = { Haptics.play(.success) },
               onFailure: (String) -> Void) async -> Bool? {
        guard !busy else { return nil }
        busy = true
        onBusy(true)
        let pressed = Date()
        if let pressHaptic { haptic(pressHaptic) }
        let ok = await perform()
        if pressHaptic != nil {
            let rest = Self.resultGap - Date().timeIntervalSince(pressed)
            if rest > 0 { await wait(rest) }
        }
        busy = false
        onBusy(false)
        if ok {
            onSuccess()                                       // 表示を 変えるのは 返事の あと だけ
            successHaptic()
        } else {
            haptic(.warn)
            onFailure(FriendActionV165.failedText)            // 表示は 元のまま
        }
        return ok
    }
}

/// 申請・承認の ボタン。`label` は 置き場所ごとの 今の 見た目。読みこみ中(busy)は 字だけ 消して(形と 色は のこす)
/// まんなかに くるくるを 出し、押せなく する
struct FriendActionButtonV165<Label: View>: View {
    /// 読み上げの 名前(見た目の 字と 同じ)
    let title: String
    /// くるくるの 色(ライムの 上は 濃い 字の 色)
    var spinner: Color = LTColor.limeInk
    /// 押した 時の 振動(置き場所ごとの 今の 種類。nil = 鳴らさない)
    var pressHaptic: Haptics.Kind? = nil
    let perform: () async -> Bool
    var onSuccess: () -> Void = {}
    /// 成功の 振動(置き場所ごとの 今の 種類。返事の あとに 鳴らす)
    var successHaptic: @MainActor () -> Void = { Haptics.play(.success) }
    /// 返事を 待つ 間 true(同じ 行・同じ 人の ×・「けす」・プロフィールを ひらく を 止める)
    var onBusyChange: (Bool) -> Void = { _ in }
    /// busy = 返事を 待って いる 間(字を `.opacity(busy ? 0 : 1)` で 消す。ボタンの 形は 消さない)
    @ViewBuilder var label: (_ busy: Bool) -> Label

    @State private var runner = FriendActionRunnerV165()
    @Environment(\.friendActionNoticeV165) private var notice
    #if DEBUG
    @Environment(\.friendActionDebugV165) private var debugMode
    #endif

    private var busy: Bool {
        #if DEBUG
        if debugMode == "busy" { return true }              // 見本どり 用(押した あとの 読みこみ中)
        #endif
        return runner.busy
    }

    var body: some View {
        Button {
            Task {
                await runner.press(pressHaptic: pressHaptic, perform: perform, onBusy: onBusyChange,
                                   onSuccess: onSuccess, successHaptic: successHaptic, onFailure: notice)
            }
        } label: {
            label(busy)
                .overlay { if busy { ProgressView().controlSize(.small).tint(spinner).accessibilityHidden(true) } }
        }
        .disabled(busy)
        .accessibilityLabel(title)
        #if DEBUG
        .onAppear { if debugMode == "busy" { onBusyChange(true) } }   // 見本どり:読みこみ中の 間は ×・「けす」も 止まって 見える
        #endif
    }
}

// MARK: - 失敗の 1行

private struct FriendActionNoticeKeyV165: EnvironmentKey {
    /// お知らせの 場所が ない 所(Home の 中)は Home の トーストへ
    static let defaultValue: (String) -> Void = { text in NotificationCenter.default.post(name: .homeToastRequested, object: text) }
}
#if DEBUG
/// 見本どり 用:"busy" = 押した あとの 読みこみ中 ・ "fail" = 失敗の 1行(`-debugFriendAction busy|fail`)。
/// 起動引数を そのまま 読む ので、本物の Home の シート(お知らせ・Friends シート)でも 効く
private struct FriendActionDebugKeyV165: EnvironmentKey {
    nonisolated static var defaultValue: String { UserDefaults.standard.string(forKey: "debugFriendAction") ?? "" }
}
#endif

extension EnvironmentValues {
    /// 申請・承認が 送れなかった 時の 1行を 出す 先(いちばん 近い FriendActionNoticeHostV165)
    var friendActionNoticeV165: (String) -> Void {
        get { self[FriendActionNoticeKeyV165.self] }
        set { self[FriendActionNoticeKeyV165.self] = newValue }
    }
    #if DEBUG
    var friendActionDebugV165: String {
        get { self[FriendActionDebugKeyV165.self] }
        set { self[FriendActionDebugKeyV165.self] = newValue }
    }
    #endif
}

/// シート・全画面の 中は Home の トーストが 見えない ので、そこで 1行を 出す。
/// 形は DESIGN_SPEC 8.4(ガラスの カプセル・14 semibold・白 12% の ふち)。エラーは 6秒 か 押して とじる まで・出す 時に 読み上げる。
/// 置き場所は 上(上の バーの すぐ 下 = `top`)。小さい 画面では［申請する］が 下に あり、下に 出すと もう一度 押す ボタンに かぶる
struct FriendActionNoticeHostV165: ViewModifier {
    static let seconds: TimeInterval = 6
    /// ふつうの 上の バー(もどる・とじる 44pt + すきま)の 下
    static let defaultTop: CGFloat = 56
    /// 画面の 上から 1行の 上の はし まで(見出しが 高い 画面は その 下を わたす)
    var top: CGFloat = Self.defaultTop

    @State private var text: String?
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if DEBUG
    @Environment(\.friendActionDebugV165) private var debugMode
    #endif

    func body(content: Content) -> some View {
        content
            .environment(\.friendActionNoticeV165, { show($0) })
            .overlay(alignment: .top) {
                if let text {
                    Text(text)
                        .font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .frame(minHeight: 44)                                    // 押して とじる 所は 44pt
                        .ltGlass(in: Capsule(), interactive: true)              // iOS 26 は Liquid Glass ・ それ より 前は すりガラス
                        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
                        .contentShape(Capsule())
                        .onTapGesture { hide() }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("とじる")
                        .padding(.horizontal, 16).padding(.top, top)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -12)))
                }
            }
            #if DEBUG
            .onAppear { if debugMode == "fail" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { show(FriendActionV165.failedText) } } }
            #endif
    }

    private func show(_ t: String) {
        shown += 1
        let mine = shown
        withAnimation(.easeOut(duration: 0.2)) { text = t }
        AccessibilityNotification.Announcement(t).post()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.seconds) { if shown == mine { hide() } }
    }

    private func hide() { withAnimation(.easeOut(duration: 0.2)) { text = nil } }
}

extension View {
    /// 申請・承認の 失敗の 1行を この 画面の 上(上から `top`)に 出す
    func friendActionNoticeHostV165(top: CGFloat = FriendActionNoticeHostV165.defaultTop) -> some View {
        modifier(FriendActionNoticeHostV165(top: top))
    }
}

/// 部品の 外から 同じ 1行を 出したい 時に、いちばん 近い 出し先を 読む(お知らせの Trip の 行など)
struct FriendActionNoticeReaderV165<Content: View>: View {
    @Environment(\.friendActionNoticeV165) private var notice
    @ViewBuilder var content: (_ notice: @escaping (String) -> Void) -> Content
    var body: some View { content(notice) }
}
