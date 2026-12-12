import Testing
import Foundation
@testable import Later_再度

// はじめての 設定の 最後:「Lattag」→ # の レンズを ぬけて Home へ(OBEnterRulesV143)

private enum EnterLensSource {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
}

@MainActor struct OnboardingEnterLensTests {
    typealias R = OBEnterRulesV143

    @Test("時間:「Lattag」(2.4秒)の あと 1.2〜1.8秒 足す ・ 前の 順番(印 → ガラス → Home → 着地 → 完了)")
    func timings() {
        #expect(OBMorningV143.enterAt == OBMorningV143.hello + OBMorningV143.wordmark)
        #expect(R.total >= 1.2 && R.total <= 1.8)
        #expect(R.iconIn + R.iconDur <= R.clearAt)            // 印が 来おわって から ガラスが すける(黒の 穴と 印の 穴が そろう)
        #expect(R.wordOut <= R.clearAt)
        #expect(R.clearAt + R.clearDur <= R.homeSettleAt)
        #expect(R.homeSettleAt < R.landAt)
        #expect(R.fadeStart + R.fadeDur <= R.total)
        #expect(R.diveStart + R.diveDur <= R.total)
    }

    @Test("寄り:1 から はじまり、ずっと 大きく なり、完了の 時には ガラスの 穴が いちばん 大きい 画面(440×956)より 大きい")
    func diveCoversScreen() {
        #expect(abs(R.diveScale(0) - 1) < 1e-9)
        var last = 0.0
        for u in stride(from: 0.0, through: R.total, by: 0.01) {
            let s = R.diveScale(u)
            #expect(s >= last - 1e-9)
            last = s
        }
        let hole = Double(R.iconSize) * Double(OPIcon.glassRadius) / 1024 * R.diveScale(R.total)
        let halfDiagonal = (440.0 * 440 + 956 * 956).squareRoot() / 2
        #expect(hole > halfDiagonal)
        // ガラスが すける 時は まだ ほとんど 寄って いない(穴の 向こうの Home が 見える 間が ある)
        #expect(R.diveScale(R.clearAt + R.clearDur) < 2.5)
    }

    @Test("完了(Home へ)の 時には 上の 演出は もう 見えない ・ 黒は ガラスが すける まで")
    func doneAfterOverlayGone() {
        #expect(R.overlayOpacity(R.doneAt(reduceMotion: false), reduceMotion: false) == 0)
        #expect(R.overlayOpacity(R.doneAt(reduceMotion: true), reduceMotion: true) < 1e-6)
        #expect(R.overlayOpacity(0, reduceMotion: false) == 1)
        #expect(R.baseBlackOpacity(R.clearAt - 0.01) == 1)
        #expect(R.baseBlackOpacity(R.clearAt) == 0)
        #expect(R.glassOpacity(R.clearAt) == 1)
        #expect(R.glassOpacity(R.clearAt + R.clearDur) < 1e-6)
    }

    @Test("視差効果を減らす:大きさを 変えない 0.45秒の フェード ・ Home は 寄らない")
    func reduceMotion() throws {
        #expect(R.doneAt(reduceMotion: true) == R.reducedTotal)
        #expect(R.reducedTotal < R.total)
        #expect(R.homeZoom(finishing: true, settled: true) == 1)
        guard let parts = EnterLensSource.text("Onboarding/V64/OnboardingV143Parts.swift") else { return }
        #expect(parts.contains("if reduceMotion { rt.homeSettled = true }"))
        #expect(parts.contains("if u >= 0 && !reduceMotion { OBLensGateV143(u: u) }"))
        #expect(parts.contains(".scaleEffect(u < 0 || reduceMotion ? 1 : R.wordScale(u))"))
    }

    @Test("Home の 大きさ:演出の 間は 1.08 ・ 落ち着いたら 1 ・ ふだんは 1")
    func homeZoom() {
        #expect(R.homeZoom(finishing: true, settled: false) == R.homeFrom)
        #expect(R.homeFrom > 1 && R.homeFrom <= 1.1)
        #expect(R.homeZoom(finishing: false, settled: false) == 1)
        #expect(R.homeZoom(finishing: false, settled: true) == 1)
    }

    @Test("はじめる 時に 前の 演出の 印を 消す")
    func beginResets() {
        let rt = OnboardingRuntime()
        rt.throughLens = true; rt.homeSettled = true
        rt.beginFinish()
        #expect(rt.finishing)
        #expect(!rt.throughLens)
        #expect(!rt.homeSettled)
    }

    @Test("お願い(シート)・ 合図は 演出が 終わる まで 出ない:完了の 印は 演出の 最後(onDone)で だけ 立つ")
    func promptsWaitForOverlay() throws {
        guard let view = EnterLensSource.text("Onboarding/V64/OnboardingV64View.swift"),
              let parts = EnterLensSource.text("Onboarding/V64/OnboardingV143Parts.swift"),
              let prompts = EnterLensSource.text("App/Views/LaunchPromptsV170.swift"),
              let app = EnterLensSource.text("App/Views/LaterApp.swift") else { return }
        #expect(view.contains("OBMorningV143(name: name, start: finishStart, onDone: completeFinish)"))
        #expect(parts.contains("if u >= OBEnterRulesV143.doneAt(reduceMotion: reduceMotion), fired.insert(2).inserted { onDone() }"))
        // 起動の お願いは 完了の 印(isSetupCompleted)が 立つ まで 出ない
        #expect(prompts.contains("if !UserDefaults.standard.bool(forKey: \"isSetupCompleted\") { return true }"))
        // 設定の 画面は レンズを ぬける 間 だけ 消す ・ Home は うしろで 1.08 → 1
        #expect(view.contains("stage.opacity(lensOpen ? 0 : 1)"))
        #expect(view.contains("OnboardingRuntime.shared.beginFinish()"))
        #expect(app.contains(".scaleEffect(OBEnterRulesV143.homeZoom(finishing: OnboardingRuntime.shared.finishing, settled: OnboardingRuntime.shared.homeSettled))"))
    }

    @Test("動きは 大きさ ・ 透明度 だけ(ぼかし ・ 影 なし)")
    func transformOnly() throws {
        guard let parts = EnterLensSource.text("Onboarding/V64/OnboardingV143Parts.swift"),
              let a = parts.range(of: "enum OBEnterRulesV143"), let b = parts.range(of: "struct OBHoleShapeV143") else { return }
        let gate = String(parts[a.lowerBound..<b.lowerBound])
        #expect(!gate.contains(".blur("))
        #expect(!gate.contains(".shadow("))
        #expect(!gate.contains(".spring("))
    }
}
