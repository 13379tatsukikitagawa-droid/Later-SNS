import SwiftUI
import UIKit

// F-G-08:知らせ(トースト)の 部品は これ 1つ(DESIGN_SPEC 8.4)。
//  形:ガラスの カプセル ・ 14 semibold ・ 白 12% の ふち。字は LTColor.ink。ボタンは ライム(押せる 所 44pt)。
//  時間:成功 ・ ふつうの 知らせは 2.5秒。エラーは 6秒(押すと すぐ とじる)。ボタンつきは 6秒、VoiceOver の 時は 自動で 消さない。
//  読み上げ:出す 時に AccessibilityNotification.Announcement を 送る(合図を 振動 だけに しない)。
//  置き場所(1つの 決まり):シートの 中は いちばん 上に 入れて、上の バーごと 中身を 下へ ずらす(重ねない)。
//   Home は 今日の フィルムの バーの 上に 重ねる(タブと 大きな ボタンの あいだ ・ バーは 知らせが 消えると もどる)。
//   Home から ひらく Friends の 全画面は、下の バーの 上に 重ねる(中身は スクロールで よけられる)。
//   高さが 決まった シート(中身の 高さ ・ 決めうちの 高さ)は、出て いる 間 slotHeight ぶん シートを のばす(下の ボタンを 押し出さない)。
//   どちらも その 画面の 押す ボタン(申請する ・ 承認する ・ タブ など)と 見出しに かぶせない。
//  振動:部品は 鳴らさない(呼ぶ 側が 1つの 動作に 1つ ・ 2重に しない)。
//  9:00 の まわり(ひらく ・ のせる)の 失敗は トーストに しない(今日の フィルムの バーに のこす)。

enum LTToastKind: Equatable, Sendable {
    /// ふつうの 知らせ(2.5秒)
    case note
    /// 成功(2.5秒)。返事の あと だけ(DESIGN_SPEC 0.4 の 1)
    case success
    /// エラー(6秒 か 押して とじる まで)
    case error
}

/// トーストの ボタン(1つ まで)
struct LTToastButton {
    let label: String
    let run: () -> Void
}

struct LTToastItem: Identifiable {
    let id = UUID()
    let text: String
    let kind: LTToastKind
    let button: LTToastButton?
    /// nil = 自動で 消さない
    let seconds: TimeInterval?
}

enum LTToastRules {
    static let noteSeconds: TimeInterval = 2.5
    /// Home の 知らせの 下からの 高さ:今日の フィルムの バーに 重なる 所(下の タブ と 上の 大きな ボタン「撮って招待」「撮る」の あいだ)
    static let homeBottom: CGFloat = 92       // 画面の 下(ホームバーを ふくむ)から
    /// シートの いちばん 上に 入る 知らせの 高さ(44 + 上下 6)。高さが 決まった シートは 出て いる 間 この ぶん のばす(下の ボタンを 画面の 外へ 押し出さない)
    static let slotHeight: CGFloat = 56
    static let errorSeconds: TimeInterval = 6

    /// 出して おく 時間(nil = 自動で 消さない)
    static func seconds(kind: LTToastKind, hasButton: Bool, voiceOver: Bool) -> TimeInterval? {
        if hasButton { return voiceOver ? nil : errorSeconds }     // 時間で 消える ボタンは ゆっくり 押す 人が 押せない
        return kind == .error ? errorSeconds : noteSeconds
    }

    /// 読み上げる 文(改行は 句点で つなぐ ・ ボタンつきは ボタンの 名前も)
    static func spoken(_ text: String, button: String?) -> String {
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var out = ""
        for l in lines {
            if !out.isEmpty, !out.hasSuffix("。"), !out.hasSuffix("、") { out += "。" }
            out += l
        }
        if let button { out += out.hasSuffix("。") ? button : "。\(button)" }
        return out
    }

    /// 置き場所の 決まり(1つ)
    enum Place: Equatable {
        /// シート(と シートの ような 全画面)の 中:いちばん 上に 入れて、上の バーごと 中身を 下へ ずらす(重ねない)
        case underBar
        /// Home:下の バーの 上に 重ねる(画面の 下からの 高さ)
        case aboveBars(CGFloat)
    }
}

/// 知らせを 出す 所(1つの 画面 ・ シートに 1つ)
@MainActor @Observable
final class LTToastCenter {
    private(set) var item: LTToastItem?
    /// 読み上げの 出口(テストで 差しかえる)
    @ObservationIgnored var announce: (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
    /// VoiceOver が 動いて いるか(テストで 差しかえる)
    @ObservationIgnored var voiceOver: () -> Bool = { UIAccessibility.isVoiceOverRunning }
    /// 時間が きたら(テストで 差しかえる)
    @ObservationIgnored var after: (TimeInterval, @escaping @MainActor () -> Void) -> Void = { s, f in
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { MainActor.assumeIsolated { f() } }
    }

    func show(_ text: String, kind: LTToastKind = .note, button: LTToastButton? = nil) {
        let next = LTToastItem(text: text, kind: kind, button: button,
                               seconds: LTToastRules.seconds(kind: kind, hasButton: button != nil, voiceOver: voiceOver()))
        withAnimation(.easeOut(duration: 0.2)) { item = next }
        announce(LTToastRules.spoken(text, button: button?.label))
        if let s = next.seconds { after(s) { [weak self] in if self?.item?.id == next.id { self?.dismiss() } } }
    }

    func dismiss() { withAnimation(.easeOut(duration: 0.2)) { item = nil } }

    /// ボタンを 押した:とじて から 動かす
    func press() {
        guard let b = item?.button else { return }
        dismiss()
        b.run()
    }
}

/// 子の 画面から 知らせを 出す 入口(いちばん 近い ltToastHost。無ければ Home の 下)
struct LTToastAction {
    let show: (String, LTToastKind, LTToastButton?) -> Void
    func callAsFunction(_ text: String, kind: LTToastKind = .note, button: LTToastButton? = nil) { show(text, kind, button) }

    /// 出し先が ない 所(Home の 中)は Home の 下の 知らせへ
    static let home = LTToastAction { text, kind, _ in
        NotificationCenter.default.post(name: .homeToastRequested, object: text, userInfo: ["kind": kind == .error ? "error" : kind == .success ? "success" : "note"])
    }
    /// Home の 知らせの 種類(.homeToastRequested の userInfo["kind"])
    static func kind(of note: Notification) -> LTToastKind {
        switch note.userInfo?["kind"] as? String { case "error": .error; case "success": .success; default: .note }
    }
}

private struct LTToastActionKey: EnvironmentKey {
    static let defaultValue = LTToastAction.home
}

extension EnvironmentValues {
    var ltToast: LTToastAction {
        get { self[LTToastActionKey.self] }
        set { self[LTToastActionKey.self] = newValue }
    }
}

/// トーストの 見た目(1つ)
struct LTToastView: View {
    let item: LTToastItem
    var onClose: () -> Void
    var onButton: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(item.text)
                .font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink)
                .multilineTextAlignment(.center).lineSpacing(3)
                .lineLimit(3).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAction(named: "とじる", onClose)
            if let b = item.button {
                Button(action: onButton) {
                    Text(b.label).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.limeInk)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 12).frame(height: 28).background(LTColor.lime, in: Capsule())
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.ltPlain)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, item.button == nil ? 12 : 4)
        .frame(minHeight: 44)                                    // 押して とじる 所は 44pt
        .ltGlass(in: Capsule(), interactive: true)              // iOS 26 は Liquid Glass ・ それ より 前は すりガラス
        .background(LTColor.surface1.opacity(0.78), in: Capsule())   // 下の 字が すけて 読みにくく ならない ように(バーや 写真の 上でも)
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .contentShape(Capsule())
        .onTapGesture(perform: onClose)
        .accessibilityElement(children: .contain)
        .environment(\.colorScheme, .dark)                      // 白い シートの 上でも 暗い ガラス + 白い 字(読める 濃さ)
    }
}

/// 知らせを この 画面に 出す(置き場所は LTToastRules.Place の 決まり)
struct LTToastHost: ViewModifier {
    let place: LTToastRules.Place
    var external: LTToastCenter?
    @State private var own = LTToastCenter()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let center = external ?? own
        content
            .safeAreaInset(edge: .top, spacing: 0) { if place == .underBar { LTToastSlot() } }     // シート:中身を 下へ ずらす(重ねない)
            .overlay(alignment: .bottom) {
                if case .aboveBars(let bottom) = place, let item = center.item {
                    LTToastView(item: item, onClose: { center.dismiss() }, onButton: { center.press() })
                        .padding(.horizontal, 16).padding(.bottom, bottom)
                        .id(item.id)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
                }
            }
            .environment(\.ltToast, center.action)
            .environment(\.ltToastCenter, center)
    }
}

/// シートの 知らせの 場所(LTToastHost が いちばん 上に 置く)。出て いる 間だけ 高さを とって 中身を 下へ ずらす
private struct LTToastSlot: View {
    @Environment(\.ltToastCenter) private var center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if let center, let item = center.item {
                LTToastView(item: item, onClose: { center.dismiss() }, onButton: { center.press() })
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .id(item.id)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -8)))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: center?.item?.id)
    }
}

extension LTToastCenter {
    /// 子の 画面に わたす 入口
    var action: LTToastAction { LTToastAction { [weak self] t, k, b in self?.show(t, kind: k, button: b) } }
}

private struct LTToastCenterKey: EnvironmentKey {
    static let defaultValue: LTToastCenter? = nil
}

extension EnvironmentValues {
    /// いちばん 近い 知らせの 出し先(LTToastSlot が 読む)
    var ltToastCenter: LTToastCenter? {
        get { self[LTToastCenterKey.self] }
        set { self[LTToastCenterKey.self] = newValue }
    }
}

extension View {
    /// この 画面の 知らせ(子は `@Environment(\.ltToast)` で 出す)。シートは `.underBar`、Home は `.aboveBars(下からの 高さ)`
    func ltToastHost(_ place: LTToastRules.Place = .underBar, center: LTToastCenter? = nil) -> some View {
        modifier(LTToastHost(place: place, external: center))
    }
}
