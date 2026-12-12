import Foundation
import SwiftUI
import Testing
@testable import Later_再度

// S113:はじめての 設定の 流れ(動き と 絵)。入力 ・ 条件 ・ 進みの 保存 ・ 完了の 印は 前と 同じ ことを 見張る。

private enum S113Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
    /// 関数の 中身(つぎの `private func` まで)
    static func body(_ src: String, of fn: String) -> String {
        guard let r = src.range(of: "private func \(fn)(") else { return "" }
        let rest = src[r.upperBound...]
        let end = rest.range(of: "\n    private func ")?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }
}

@MainActor
struct S113OnboardingFlowTests {
    @Test("段の 順番は 前と 同じ:サインイン → 名前 → ID → タグ → 友だち → 通知 → はじめる")
    func stepOrderUnchanged() {
        typealias F = OBFlowRulesS113
        #expect(F.order == [.signin, .name, .id, .tag, .fr, .nt, .go])
        #expect(Array(F.order.dropFirst()) == OBProgressRulesS59.steps)                     // 進みバーの 6段と 同じ
        for (a, b) in zip(F.order.dropFirst(), F.order.dropFirst(2)) { #expect(b.back == a) }  // もどる 先も 同じ
        #expect(OBStep.name.back == nil)                                                      // 名前から サインインへは もどらない
    }

    @Test("入力と 条件は 前と 同じ(名前 1〜20 ・ ID 英小文字 ・ 数字 ・ _ . の 3〜20 ・ タグ ちょうど 3つ)")
    func inputsUnchanged() {
        #expect(OnboardingRules.nameMaxLength == 20)
        #expect(OnboardingRules.validateName("").problem != nil)
        #expect(OnboardingRules.validateName("ゆい").problem == nil)
        #expect(HandleRules.minLength == 3 && HandleRules.maxLength == 20)
        #expect(HandleRules.validate("ab") == .tooShort)
        #expect(HandleRules.validate("yui_1209") == nil)
        #expect(HandleRules.validate("yui.lattag") == nil)
        #expect(HandleRules.validate("Yui") == .badChar)
        #expect(HandleRules.normalize("ＹＵＩ-1") == "yui1")
        #expect(OnboardingTagRulesS59.needed == 3)
        #expect(OnboardingTagRulesS59.ready(3) && !OnboardingTagRulesS59.ready(2) && !OnboardingTagRulesS59.ready(4))
        guard let view = S113Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        // 入力の 部品は 同じ(名前の 欄 ・ ID の 欄 ・ アイコンの シート ・ タグ ・ 通知の 許可 ・ メールは かくす)
        for s in ["focused($focus, equals: .name)", "HandleField(text: $handle", "IconPickerV81Sheet(", "toggleTag(", "DailyOpenNotification.requestAuthorization(",
                  "@AppStorage(\"hideEmailOnApple\") private var hideEmail = true", "OBAppleCircle(busy: busy"] {
            #expect(view.contains(s), "\(s)")
        }
    }

    @Test("進みは 段ごとに 保存(とちゅうで Home を 出さない)・ さいごの ながおしの あと だけ 完了")
    func progressPersistsAndFinishOnlyOnLongPress() {
        #expect(OnboardingRouter.resume(saved: "tag", signedIn: true) == .tag)
        #expect(OnboardingRouter.resume(saved: "nt", signedIn: true) == .nt)
        #expect(OnboardingRouter.resume(saved: "tag", signedIn: false) == .signin)
        #expect(OnboardingRouter.gate(name: "ゆい", onboardedAt: nil, recordCreatedAt: Date()) == .resume)
        #expect(OnboardingRouter.gate(name: "ゆい", onboardedAt: Date(), recordCreatedAt: Date()) == .finished)
        guard let view = S113Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        let go = S113Source.body(view, of: "go")
        #expect(go.contains("savedStep = s.rawValue"))
        #expect(!go.contains("markCompleted"))
        // 完了の 印は markCompleted の 中 だけ ・ 公開 ディレクトリへの「おわった」は ながおしの 演出の あと だけ
        #expect(view.components(separatedBy: "onboardingCompleted = true").count == 2)
        #expect(S113Source.body(view, of: "markCompleted").contains("onboardingCompleted = true"))
        #expect(view.components(separatedBy: "finishingOnboarding: true").count == 2)
        #expect(S113Source.body(view, of: "completeFinish").contains("finishingOnboarding: true"))
        #expect(view.contains("OBDialGoV143(name: name, onFinish: beginFinish)"))
        let begin = S113Source.body(view, of: "beginFinish")
        #expect(!begin.contains("markCompleted") && !begin.contains("onboardingCompleted"))
        // ID の はんこの 間も 進みの 保存は go(.tag) の 中(はんこ だけで 先へ 書かない)
        let claim = S113Source.body(view, of: "confirmHandle")
        #expect(claim.contains("go(.tag)") && !claim.contains("savedStep"))
    }

    @Test("入れかわり:進む = 右から ・ もどる = 左から ・ 見出し → 入力 → ボタン の 順")
    func transitionDirectionAndStagger() {
        typealias F = OBFlowRulesS113
        #expect(F.direction(from: .name, to: .id) == 1)
        #expect(F.direction(from: .tag, to: .id) == -1)
        #expect(F.offsetX(.arriving, dir: 1, reduceMotion: false) > 0)
        #expect(F.offsetX(.arriving, dir: -1, reduceMotion: false) < 0)
        #expect(F.offsetX(.leaving, dir: 1, reduceMotion: false) < 0)
        #expect(F.offsetX(.shown, dir: 1, reduceMotion: false) == 0)
        #expect(F.opacity(.shown) == 1 && F.opacity(.leaving) == 0 && F.opacity(.arriving) == 0)
        #expect(F.animation(.arriving, order: 0, reduceMotion: false) == nil)                 // 入る 前の 位置へは 動かさずに 置く
        #expect(F.animation(.shown, order: 0, reduceMotion: false) != F.animation(.shown, order: 2, reduceMotion: false))
        #expect(F.leaveDuration < 0.2 && F.settleTime(reduceMotion: false) < 0.8)              // 待たせない
    }

    @Test("視差効果を減らす:位置は 動かさず 不透明度 だけ ・ チェキの はねと はんこの 大きさも 止める")
    func reduceMotion() throws {
        typealias F = OBFlowRulesS113
        for p in [F.Phase.shown, .leaving, .arriving] { for d: CGFloat in [1, -1] { #expect(F.offsetX(p, dir: d, reduceMotion: true) == 0) } }
        #expect(F.animation(.shown, order: 2, reduceMotion: true) == LTMotion.reduced)       // 遅れも つけない
        #expect(F.settleTime(reduceMotion: true) <= 0.3)
        guard let motion = S113Source.text("Onboarding/V64/OnboardingS113Motion.swift") else { return }
        #expect(motion.contains("if reduceMotion {\n            content\n        } else {"))              // はねは 出さない
        #expect(motion.contains("v.scaleEffect(reduceMotion ? 1 : k.scale, anchor: .leading)"))      // はんこは 不透明度 だけ
        #expect(motion.contains(".rotationEffect(.degrees(reduceMotion ? 0 : k.angle), anchor: .leading)"))
    }

    @Test("@ID の はんこ:押した 瞬間に land 1回 ・ 見せてから つぎへ")
    func idStamp() {
        let R = OBStampRulesS113.self
        #expect(R.impact > 0 && R.impact < R.advanceAfter && R.advanceAfter < 0.8)
        guard let view = S113Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        let claim = S113Source.body(view, of: "confirmHandle")
        #expect(claim.contains("stampGen += 1"))
        #expect(claim.contains("Haptics.play(.land)"))
        #expect(!claim.contains("Haptics.play(.click)"))                                     // とれた 時の 振動は 1つ だけ
        #expect(view.contains("stampTrigger: stampGen"))
    }

    @Test("動きの 見張り:ぼかしの 半径を 動かさない ・ くり返しの 動きを 足さない ・ 生の ばね なし")
    func motionGuards() {
        guard let motion = S113Source.text("Onboarding/V64/OnboardingS113Motion.swift"),
              let parts = S113Source.text("Onboarding/V64/OnboardingV64Parts.swift"),
              let view = S113Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        let code = motion.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        for bad in [".blur(", "repeatForever", "PausableTimeline", "TimelineView", ".spring(", "Timer."] { #expect(!code.contains(bad), "\(bad)") }
        // チェキは ずっと ふわふわ しない(段が かわった 時に 1回 はねる だけ)・ 光の 帯は 1回 だけ 走る
        guard let a = parts.range(of: "struct OBCheki: View"), let b = parts.range(of: "private var card: some View", range: a.upperBound..<parts.endIndex) else { Issue.record("OBCheki"); return }
        let chekiHead = String(parts[a.lowerBound..<b.lowerBound])
        #expect(!chekiHead.contains("PausableTimeline"))
        guard let s = parts.range(of: "private struct OBShine"), let e = parts.range(of: "/// 2026-12-09:サインインの チェキの", range: s.upperBound..<parts.endIndex) else { Issue.record("OBShine"); return }
        let shine = String(parts[s.lowerBound..<e.lowerBound])
        #expect(!shine.contains("PausableTimeline") && !shine.contains("truncatingRemainder"))
        // 段の 中身の 背景の 色の にじみは サインインの 時 だけ ただよう
        #expect(view.contains("drifting: step == .signin"))
        // 前の 縦の すべり(slideY)は のこさない
        #expect(!view.contains("slideY") && !view.contains("slideOpacity"))
        #expect(view.contains(".obReveal(revealPhase, dir: flowDir, order: 0)"))
        #expect(view.contains(".obReveal(revealPhase, dir: flowDir, order: 2)"))
    }

    @Test("進みバー:いまの 段が 左から のびる(大きさ だけ ・ 視差効果を減らす では 不透明度)")
    func progressFill() {
        guard let steps = S113Source.text("Onboarding/V64/OnboardingV134Steps.swift") else { return }
        #expect(steps.contains(".scaleEffect(x: reduceMotion || on ? 1 : 0.001, anchor: .leading)"))
        #expect(steps.contains(".opacity(!reduceMotion || on ? 1 : 0)"))
    }
}
