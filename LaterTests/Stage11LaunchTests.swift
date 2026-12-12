import Foundation
import Testing
@testable import Later_再度

// 段階11:起動と お願いを 1つずつ(F-A-10 ・ F-A-11 ・ F-A-12 ・ F-A-07 ・ F-A-09 ・ F-A-13 ・ F-Z-13)

@Suite("段階11 起動の お願いの 順番待ち")
struct Stage11LaunchPromptTests {
    @Test("招待のあとは ID → Apple → 通知の 順・通知は 招待 → 申請 → Trip")
    func order() {
        let all: Set<LaunchPromptV170> = [.notif(.trip), .apple, .notif(.friend), .handle, .notif(.invite)]
        #expect(LaunchPromptRulesV170.next(pending: all, askedThisLaunch: false, blocked: false) == .handle)
        #expect(LaunchPromptRulesV170.next(pending: [.apple, .notif(.friend)], askedThisLaunch: false, blocked: false) == .apple)
        #expect(LaunchPromptRulesV170.next(pending: [.notif(.trip), .notif(.friend), .notif(.invite)], askedThisLaunch: false, blocked: false) == .notif(.invite))
        #expect(LaunchPromptRulesV170.next(pending: [.notif(.trip), .notif(.friend)], askedThisLaunch: false, blocked: false) == .notif(.friend))
    }

    @Test("1回の 起動で 1つ まで・ほかの シートが 出て いる 間は 出さない")
    func oneAskPerLaunch() {
        let all: Set<LaunchPromptV170> = [.handle, .apple, .notif(.friend)]
        #expect(LaunchPromptRulesV170.next(pending: all, askedThisLaunch: true, blocked: false) == nil)
        #expect(LaunchPromptRulesV170.next(pending: all, askedThisLaunch: false, blocked: true) == nil)
        #expect(LaunchPromptRulesV170.next(pending: [], askedThisLaunch: false, blocked: false) == nil)
    }

    @Test("通知の おすすめ:理由ごとに 1回・「あとで」(下に 引いて 閉じた 時も)から 7日は 出さない")
    func notifAskRule() {
        let now = Date()
        #expect(NotifAskRulesV170.mayAsk(alreadyAsked: false, laterAt: nil, now: now))
        #expect(!NotifAskRulesV170.mayAsk(alreadyAsked: true, laterAt: nil, now: now))
        #expect(!NotifAskRulesV170.mayAsk(alreadyAsked: false, laterAt: now.addingTimeInterval(-6 * 86400), now: now))
        #expect(NotifAskRulesV170.mayAsk(alreadyAsked: false, laterAt: now.addingTimeInterval(-7 * 86400 - 1), now: now))
    }

    @Test("招待を 送った 時の 一言は「来たら知らせる」・字は 表から")
    func inviteReasonCopy() {
        #expect(NotifAskWhy.invite.line == LTCopy.notifAskInviteLine)
        #expect(NotifAskWhy.invite.line.contains("来たら知らせます"))
        #expect(!NotifAskWhy.invite.sub.isEmpty)
        #expect(LTCopy.notifDeniedHint == "設定からいつでもオンにできます")
    }

    @Test("シートを 閉じて 次を 開く すきま(0.45〜0.8秒)で お願いを 出さない")
    func handOffGap() {
        #expect(LaunchPromptRulesV170.handOffHold > 0.8)
        #expect(LaunchPromptRulesV170.settleSeconds > 0.5)
    }

    @Test("撮影 ・ ひらく 演出の 間は 出さない(TodayView が busy を 知らせる)")
    func todayBusySource() throws {
        guard Stage03aSource.available else { return }
        let src = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/TodayView.swift"), encoding: .utf8)
        #expect(src.contains("LaunchPromptBusyV170(reason: \"today\", busy: launchPromptBusy)"))
        #expect(src.contains("screen != .home || revealCover || revealRequest != nil"))
    }

    @Test("お願いの 待ちは オープニングの あと・初回設定の 直後は 招待の 貼りつけ(1.2秒)より あと")
    func timing() {
        #expect(LaunchPromptRulesV170.startDelay * 1000 > OP72.total)
        #expect(LaunchPromptRulesV170.afterSetupHold > 1.2)
    }
}

@Suite("段階11 オープニング")
struct Stage11OpeningTests {
    @Test("いつ タップしても とばせる:ひらく 前は すぐ「ひらく」へ・そのあとは 終わる")
    func skipAnyTime() {
        #expect(OpeningSkipRule.action(variant: .full, elapsedMs: 0, alreadySkipped: false) == .jumpToOpen)
        #expect(OpeningSkipRule.action(variant: .full, elapsedMs: 100, alreadySkipped: false) == .jumpToOpen)    // 前は 0.6秒 まで とばせなかった
        #expect(OpeningSkipRule.action(variant: .full, elapsedMs: OP72.openStart - 1, alreadySkipped: false) == .jumpToOpen)
        #expect(OpeningSkipRule.action(variant: .full, elapsedMs: OP72.openStart + 10, alreadySkipped: false) == .finishNow)
        #expect(OpeningSkipRule.action(variant: .full, elapsedMs: 300, alreadySkipped: true) == .finishNow)
        #expect(OpeningSkipRule.action(variant: .short, elapsedMs: 50, alreadySkipped: false) == .finishNow)
        #expect(OpeningSkipRule.action(variant: .fade, elapsedMs: 50, alreadySkipped: false) == .finishNow)
    }

    @Test("Home の 寄りは 時間の 流れで ひらいた 時 だけ 動く:フェード(視差効果を減らす)と ひらく 前に 終わった 時(短い 版の タップ)は すぐ 出す")
    func zoomOnlyFromTimeline() {
        #expect(OpeningZoomRuleV170.animates(fromTimeline: true, variant: .full))
        #expect(OpeningZoomRuleV170.animates(fromTimeline: true, variant: .short))
        #expect(!OpeningZoomRuleV170.animates(fromTimeline: true, variant: .fade))
        #expect(!OpeningZoomRuleV170.animates(fromTimeline: false, variant: .fade))
        #expect(!OpeningZoomRuleV170.animates(fromTimeline: false, variant: .short))
        #expect(!OpeningZoomRuleV170.animates(fromTimeline: false, variant: .full))
    }

    @Test("Home の 寄りを 毎コマ 根もとの 状態に 書かない")
    func noPerFrameHomeScale() throws {
        guard Stage03aSource.available else { return }
        let opening = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/V64/OpeningV72View.swift"), encoding: .utf8)
        #expect(!opening.contains("homeScale"))
        let app = try String(contentsOf: Stage03aSource.root.appendingPathComponent("App/Views/LaterApp.swift"), encoding: .utf8)
        #expect(!app.contains("homeScale"))
    }
}

@Suite("段階11 初回設定")
struct Stage11OnboardingTests {
    @Test("つぎへ:確かめてから click か warning の 1つ")
    func nextFeedback() {
        typealias R = OnboardingFeedbackRulesV170
        #expect(R.next(step: .name, nameOK: true, idOK: false, tagCount: 0) == .click)
        #expect(R.next(step: .name, nameOK: false, idOK: false, tagCount: 0) == .warning)
        #expect(R.next(step: .id, nameOK: true, idOK: false, tagCount: 0) == .warning)
        #expect(R.next(step: .id, nameOK: true, idOK: true, tagCount: 0) == .afterClaim)   // とれてから click か warn の 1つ
        #expect(R.next(step: .tag, nameOK: true, idOK: true, tagCount: 2) == .warning)
        #expect(R.next(step: .tag, nameOK: true, idOK: true, tagCount: 3) == .click)
        #expect(R.next(step: .fr, nameOK: true, idOK: true, tagCount: 3) == .click)
    }

    @Test("成功の 振動は 通知を 許可して はじめるに 着いた 時の 1回 だけ(ことわった ・ あとで は 鳴らさない)")
    func successOnlyWhenGranted() {
        typealias R = OnboardingFeedbackRulesV170
        #expect(R.arrivalSuccess(step: .go, notification: .granted))
        #expect(!R.arrivalSuccess(step: .go, notification: .denied))
        #expect(!R.arrivalSuccess(step: .go, notification: nil))
        #expect(!R.arrivalSuccess(step: .nt, notification: .granted))
        for s in OBStep.allCases where s != .go { #expect(!R.arrivalSuccess(step: s, notification: .granted)) }
    }

    @Test("打鍵で 鳴らさない・許可を 聞く 前に 成功を 鳴らさない")
    func noTypingHaptic() throws {
        guard Stage03aSource.available else { return }
        let src = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Onboarding/V64/OnboardingV64View.swift"), encoding: .utf8)
        #expect(!src.contains("Haptics.play(.tick, gap: 0.04)"))
        let allow = src.components(separatedBy: "private func allowNotifications()").last ?? ""
        let body = allow.components(separatedBy: "private func beginFinish()").first ?? ""
        #expect(!body.contains(".success"))
        #expect(body.contains("notifDeniedHint"))
    }

    @Test("終わりの 1行:昼は「今日の1枚は、あしたの9:00から、撮るとひらく」・0:00〜9:00 は「9:00から撮れる」")
    func finishLine() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let noon = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 13))!
        let night = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 2))!
        #expect(OnboardingFinishRulesV170.line(now: noon, calendar: cal) == "今日の1枚は、あしたの9:00から、撮るとひらく")
        #expect(OnboardingFinishRulesV170.line(now: night, calendar: cal) == LTCopy.filmSubNight)
    }
}
