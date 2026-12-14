import SwiftUI
import UIKit

// F-A-10 ・ F-A-11 ・ F-A-12:起動の 時の お願い(ID を 決める ・ Apple で つなぎなおす ・ 通知の おすすめ)は 1つの 順番待ち。
//  順番:招待(リンク ・ 貼りつけ ・ 招待の シートが 出て いる 間は 待つ)→ ID → Apple → 通知。
//  1回の 起動で 出す お願いは 1つ まで。ほかの シート(さがす ・ 招待 ・ どの シートでも)が 出て いる 間は 出さず、閉じてから 出す。
//  スヌーズ ・「あとで」・ 聞いた 記録は、本当に 出した 時に だけ 書く。下に 引いて 閉じても「あとで」と 同じ(DESIGN_SPEC 8.3)。

/// 起動の 時の お願い 1つ
enum LaunchPromptV170: Identifiable, Hashable {
    case handle
    case apple
    case notif(NotifAskWhy)
    /// 段階59:最初の 1枚を 撮った あとの ウィジェットの 案内(いちばん あと ・ 1回 だけ)
    case widget

    var id: String {
        switch self {
        case .handle: return "handle"
        case .apple: return "apple"
        case .notif(let w): return "notif.\(w.rawValue)"
        case .widget: return "widget"
        }
    }

    /// 小さい ほど 先(ID → Apple → 通知。通知の 中では 招待 → 申請 → Trip)
    var rank: Int {
        switch self {
        case .handle: return 0
        case .apple: return 1
        case .notif(.invite): return 2
        case .notif(.friend): return 3
        case .notif(.trip): return 4
        case .widget: return 5
        }
    }
}

enum LaunchPromptRulesV170 {
    /// 次に 出す 物(nil = 今は 出さない)。1回の 起動で 1つ まで ・ ふさがって いる 間は 待つ
    static func next(pending: Set<LaunchPromptV170>, askedThisLaunch: Bool, blocked: Bool) -> LaunchPromptV170? {
        guard !askedThisLaunch, !blocked else { return nil }
        return pending.min { $0.rank < $1.rank }
    }

    /// 起動から お願いを 出しはじめる まで(オープニング 約 2.1秒の あと)
    static let startDelay: Double = 2.5
    /// 初回設定が 終わった 直後は、招待の 貼りつけ(1.2秒 あと)を 先に 出す ため 待つ
    static let afterSetupHold: Double = 2.0
    /// シートを 閉じて 次を 開く 所(受信箱 → 友だち ・ QR → 読む ・ 貼りつけ → 招待 ・ 通知から)で 待つ 時間
    static let handOffHold: Double = 1.5
    /// 何も 出て いない 状態が これだけ 続いたら 出す
    static let settleSeconds: Double = 0.9
}

/// F-A-11:通知の おすすめを 自動で 出して よいか(理由ごとに 1回 ・「あとで」から 7日)
enum NotifAskRulesV170 {
    static let laterDays: Double = 7
    static func mayAsk(alreadyAsked: Bool, laterAt: Date?, now: Date = Date()) -> Bool {
        if alreadyAsked { return false }
        if let t = laterAt, now.timeIntervalSince(t) < laterDays * 86400 { return false }
        return true
    }
}

/// オープニングが 終わったか(.openingFinished で true)。段階60:前は 画面の フレーム(使って いないので 消した)の 印を 借りて いた
@MainActor
enum OpeningGateV170 {
    static var finished = false
}

@MainActor @Observable
final class LaunchPromptQueueV170 {
    static let shared = LaunchPromptQueueV170()

    /// いま 出して いる 物
    var current: LaunchPromptV170?
    private(set) var pending: Set<LaunchPromptV170> = []
    /// この 起動で もう 1つ 聞いた
    private(set) var askedThisLaunch = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var holdUntil = Date.distantPast
    @ObservationIgnored private var retry: Task<Void, Never>?
    /// その場で 出す 全画面(撮影 ・ ひらく 演出 など)が 出て いる 理由
    @ObservationIgnored private var busy: Set<String> = []
    /// ふさがって いない 状態が 続いて いる 始まり(シートの 切りかえの すきまで 出さない ため 2回 続けて 空いて いる 時 だけ 出す)
    @ObservationIgnored private var clearSince: Date?

    func request(_ p: LaunchPromptV170) {
        guard current != p else { return }
        pending.insert(p)
        pump()
    }

    /// 起動から しばらく たった(オープニングの あと)。ここから 出しはじめる
    func start() { started = true; pump() }

    /// しばらく 出さない(初回設定の 直後:招待を 先に)
    func hold(seconds: Double) {
        holdUntil = max(holdUntil, Date().addingTimeInterval(seconds))
        pump()
    }

    /// その場の 全画面が 出て いる 間は 出さない(撮影 ・ ひらく 演出 など。理由ごとに)
    func setBusy(_ reason: String, _ on: Bool) {
        if on { busy.insert(reason) } else { busy.remove(reason) }
        if on { clearSince = nil } else { pump() }
    }

    /// お願いの シートが 出て いる 間に 来た ほかの シート(招待 ・ @ID かぶり)。閉じた あとで 出す
    @ObservationIgnored private var afterClose: [@MainActor () -> Void] = []
    /// 閉じてから 控えた シートを 出す まで(閉じる 動きの すきまで 出すと 出ない ことが ある)
    static let afterCloseDelay: Double = 0.5

    /// アプリの 根もとの シート(/i/ 招待 ・ @ID かぶり)を 出す 入口。お願いの シートが 出て いる 間は
    /// 上に 重ねて 出せない(出ない ことが ある)ので 控えて おき、閉じた あとで 出す。出て いなければ すぐ
    func presentAfterPrompt(_ show: @escaping @MainActor () -> Void) {
        if current == nil { show() } else { afterClose.append(show) }
    }

    /// シートが 閉じた(ボタンでも 下に 引いても)。返り値 = 控えた シートを 出す 待ち(テストで 待つ)
    @discardableResult
    func closed() -> Task<Void, Never>? {
        current = nil
        retry?.cancel(); retry = nil
        let waiting = afterClose
        afterClose = []
        guard !waiting.isEmpty else { return nil }
        hold(seconds: LaunchPromptRulesV170.handOffHold)
        return Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.afterCloseDelay))
            for show in waiting { show() }
        }
    }

    #if DEBUG
    /// UI テスト用(-debugLaunchPrompts):まだ 要るかを 見ずに 出す 物
    @ObservationIgnored var debugForced: Set<LaunchPromptV170> = []
    #endif

    func pump() {
        guard started, current == nil, !askedThisLaunch, !pending.isEmpty else { return }
        #if DEBUG
        pending = pending.filter { debugForced.contains($0) || Self.stillNeeded($0) }
        #else
        pending = pending.filter(Self.stillNeeded)
        #endif
        guard !pending.isEmpty else { return }
        // シートを 閉じて 次の シートを 開く すきま(0.45〜0.8秒)で 出さない:空いた 状態が 1秒 以上 続いて から
        var blocked = isBlocked()
        if blocked { clearSince = nil }
        else if let c = clearSince { blocked = Date().timeIntervalSince(c) < LaunchPromptRulesV170.settleSeconds }
        else { clearSince = Date(); blocked = true }
        if let p = LaunchPromptRulesV170.next(pending: pending, askedThisLaunch: askedThisLaunch, blocked: blocked) {
            pending.remove(p)
            askedThisLaunch = true
            current = p
        } else if blocked, retry == nil {
            // ほかの シートが 閉じるのを 待つ(1秒 ごとに 見る ・ 待つ 物が ある 間 だけ)
            retry = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                self.retry = nil
                self.pump()
            }
        }
    }

    /// S114:いま 出して いない ・ この 起動で もう 出す 物が ない ・ ふさがって いない(「Lattagについて」の 帯は この 時 だけ)
    var quiet: Bool {
        guard started, current == nil else { return false }
        #if DEBUG
        let waiting = !askedThisLaunch && pending.contains { debugForced.contains($0) || Self.stillNeeded($0) }
        #else
        let waiting = !askedThisLaunch && pending.contains(where: Self.stillNeeded)
        #endif
        return !waiting && !isBlocked()
    }

    /// 出す 直前に まだ 要るかを 見る(待って いる 間に 済んだ 物は 出さない)
    static func stillNeeded(_ p: LaunchPromptV170) -> Bool {
        switch p {
        case .handle: return !HandleService.hasClaimed
        case .apple: return AppleFirebaseAuth.needsReconnect && !AppleFirebaseAuth.snoozed && !AppleReconnectGateV19.askedThisLaunch   // 友だちの 画面で もう 出した(1回の 起動で 2回 出さない)
        case .notif(let w): return NotifAskCenter.shared.mayAsk(w)
        case .widget: return WidgetOfferRulesS59.shouldOffer(covered: false)
        }
    }

    /// 出せない 間:初回設定の 前 ・ 直後の 待ち ・ うしろに いる ・ ほかの シートや 全画面が 出て いる
    private func isBlocked() -> Bool {
        if Date() < holdUntil || !busy.isEmpty { return true }
        if !OpeningGateV170.finished { return true }        // オープニングが まだ 終わって いない(.openingFinished で true)
        if !UserDefaults.standard.bool(forKey: "isSetupCompleted") { return true }
        if UIApplication.shared.applicationState != .active { return true }
        return Self.somethingPresented()
    }

    private static func somethingPresented() -> Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for s in scenes where s.activationState == .foregroundActive {
            for w in s.windows where w.isKeyWindow {
                if w.rootViewController?.presentedViewController != nil { return true }
            }
        }
        return false
    }
}

/// Home の いちばん 上(MainNavigationView)に 1回 つける。起動の 時の お願いの シートは ここ 1か所から だけ 出す
struct LaunchPromptHostV170: ViewModifier {
    @State private var queue = LaunchPromptQueueV170.shared
    @State private var notif = NotifAskCenter.shared
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .notifAskTrigger)) { n in
                if let raw = n.object as? String, let why = NotifAskWhy(rawValue: raw) { Task { await notif.trigger(why) } }
            }
            // 通知 ・ リンクから 画面を ひらく 時は、その 画面を 先に(すきまで お願いを 出さない)
            .onReceive(NotificationCenter.default.publisher(for: .photoNotificationTapped)) { _ in queue.hold(seconds: LaunchPromptRulesV170.handOffHold) }
            .onReceive(NotificationCenter.default.publisher(for: .chatNotificationTapped)) { _ in queue.hold(seconds: LaunchPromptRulesV170.handOffHold) }
            .onReceive(NotificationCenter.default.publisher(for: .openGroupRequested)) { _ in queue.hold(seconds: LaunchPromptRulesV170.handOffHold) }
            .onReceive(NotificationCenter.default.publisher(for: .friendPushOpenedV170)) { _ in queue.hold(seconds: LaunchPromptRulesV170.handOffHold) }
            .onReceive(NotificationCenter.default.publisher(for: .tripLinkOpened)) { _ in queue.hold(seconds: LaunchPromptRulesV170.handOffHold) }
            .onChange(of: scenePhase) { _, p in
                guard p == .active else { return }
                notif.resumeAfterHandOff()        // F-A-12:LINE から もどった
                queue.pump()
            }
            .task {
                try? await Task.sleep(for: .seconds(LaunchPromptRulesV170.startDelay))
                // ID を まだ 決めて いない 人(前の 自動の ID も ふくむ)は、ID を 決める(とじられない)
                if !HandleService.hasClaimed && !Self.debugSkipsHandle && UserDefaults.standard.bool(forKey: OnboardingStorage.completedKey) {
                    queue.request(.handle)
                }
                // 段階59:前の 起動で 撮ったが まだ 案内を 出せて いない(ほかの お願いが 先だった)
                if WidgetOfferRulesS59.shouldOffer(covered: false) { queue.request(.widget) }
                #if DEBUG
                await Self.debugSeed(queue: queue, notif: notif)
                #endif
                queue.start()
            }
            .sheet(item: $queue.current, onDismiss: { dismissed() }) { p in
                sheet(p).accessibilityElement(children: .contain).accessibilityIdentifier("launchPrompt.\(p.id)")   // UI テストで 数える
            }
    }

    @State private var shown: LaunchPromptV170?

    @ViewBuilder private func sheet(_ p: LaunchPromptV170) -> some View {
        switch p {
        case .handle:
            HandleChangeHost(forced: true) { _ in queue.current = nil }
                .onAppear { shown = p }
        case .apple:
            AppleReconnectSheet()
                .onAppear { shown = p; AppleFirebaseAuth.snooze(); AppleReconnectGateV19.askedThisLaunch = true }   // 出した 時から 24時間 は 出さない(出せなかった 時は 書かない)。F-A-14:この 起動では 友だちの 画面でも くり返さない
        case .notif(let why):
            NotifAskSheetV111(why: why, onOK: {
                notif.answered = true
                queue.current = nil
                Task { await notif.accept(feedback: LTToastAction.home) }
            }, onLater: {
                queue.current = nil            // 「あとで」は 閉じた 時に 1か所で 書く(下に 引いて 閉じた 時と 同じ)
            })
            .sheetFitsContent().presentationDragIndicator(.hidden).presentationCornerRadius(34)
            .presentationBackground(LTColor.surface2)        // F-A-11:中身の 高さ(決めうちの 500 を やめた)
            .onAppear { shown = p; notif.presented(why) }
        case .widget:
            // 段階59 レビュー:見た 印は 本当に 出た 時に だけ 書く(出せなかった 時に 印だけ 残って 二度と 出ない のを ふせぐ)
            WidgetGuideV96Sheet(firstTime: true) { queue.current = nil }
                .onAppear { shown = p; WidgetOfferRulesS59.markOffered() }
        }
    }

    private func dismissed() {
        if case .notif? = shown, !notif.answered { notif.later() }   // F-A-11:下に 引いて 閉じても「あとで」と 同じ
        notif.answered = false
        shown = nil
        queue.closed()
    }

    #if DEBUG
    /// UI テスト ・ 見本どり 用:`-debugLaunchPrompts handle,apple,notif,trip,invite`(起動の 時に 一度に 来た ことに する)。
    /// handle ・ apple は まだ 要るかを 見ずに 出す。通知は ふだんの 道(理由ごとに 1回 ・「あとで」から 7日)を 通す
    @MainActor private static func debugSeed(queue: LaunchPromptQueueV170, notif: NotifAskCenter) async {
        guard let raw = UserDefaults.standard.string(forKey: "debugLaunchPrompts") else { return }
        for item in raw.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch item {
            case "handle": queue.debugForced.insert(.handle); queue.request(.handle)
            case "apple": queue.debugForced.insert(.apple); queue.request(.apple)
            case "notif", "friend": await notif.trigger(.friend)
            case "trip": await notif.trigger(.trip)
            case "invite": await notif.trigger(.invite)
            default: break
            }
        }
    }
    #endif

    /// v144 F1-4:デバッグ用の 飛ばしは DEBUG の 中だけ(Release の 起動引数では 何も 変わらない)
    static var debugSkipsHandle: Bool {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        return a.contains("-debugRoute") || a.contains("-debugNoHandle") || a.contains("-debugOnbStep")
        #else
        return false
        #endif
    }
}

/// F-A-10:その場で 出す 全画面(撮影 ・ ひらく 演出 など)の 間は、起動の お願いを 出さない(理由ごと)
struct LaunchPromptBusyV170: ViewModifier {
    let reason: String
    let busy: Bool
    func body(content: Content) -> some View {
        content
            .onChange(of: busy, initial: true) { _, on in LaunchPromptQueueV170.shared.setBusy(reason, on) }
            .onDisappear { LaunchPromptQueueV170.shared.setBusy(reason, false) }
    }
}

extension View { func launchPromptHostV170() -> some View { modifier(LaunchPromptHostV170()) } }
