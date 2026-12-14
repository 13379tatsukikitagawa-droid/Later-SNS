import Testing
import Foundation
import CoreGraphics
@testable import Later_再度

/// S118J:こすって 現像(指の 速さ → 時計の 倍率 ・ 続く 振動 ・ 粒の 間引き)
@MainActor
@Suite(.serialized)
struct RubDevelopS118Tests {
    private func setup(_ level: AppHapticsSetting.Level = .strong) {
        AppHapticsSetting.level = level
        Haptics.recordsPlays = true
        Haptics.isMuted = false
        Haptics.resetForTesting()
    }
    private func teardown() { Haptics.recordsPlays = false; Haptics.isMuted = false; AppHapticsSetting.level = .strong; Haptics.resetForTesting() }

    @Test("速さ → 倍率:止まって いれば おさえる と 同じ 8倍、1200pt/秒 以上で 16倍、その 間は 単調に ふえる")
    func speedToRate() {
        #expect(RubDevelopRules.rate(speed: 0) == RevealTiming.warmRate)
        #expect(RubDevelopRules.rate(speed: -50) == RevealTiming.warmRate)
        #expect(RubDevelopRules.rate(speed: 600) == 12)
        #expect(RubDevelopRules.rate(speed: 1200) == RubDevelopRules.maxRate)
        #expect(RubDevelopRules.rate(speed: 5000) == RubDevelopRules.maxRate)
        var prev = 0.0
        for v in stride(from: 0.0, through: 1500, by: 50) {
            let r = RubDevelopRules.rate(speed: v)
            #expect(r >= prev); prev = r
        }
        // こすって いちばん 速い 時の 現像(2〜11秒の 9秒)は おさえる だけ より 速い
        #expect(9 / RubDevelopRules.maxRate < 9 / RevealTiming.warmRate)
    }

    @Test("続く 振動:下地 0.15 → 速いと 0.7。ひかえめ は 0.65 倍 ・ オフ は 0。鋭さの 上乗せは 0〜0.35")
    func textureFollowsSpeed() {
        #expect(abs(RubDevelopRules.textureIntensity(speed: 0, scale: 1) - 0.15) < 0.0001)
        #expect(abs(RubDevelopRules.textureIntensity(speed: 1200, scale: 1) - 0.70) < 0.0001)
        #expect(abs(RubDevelopRules.textureIntensity(speed: 1200, scale: 0.65) - 0.70 * 0.65) < 0.0001)
        #expect(RubDevelopRules.textureIntensity(speed: 1200, scale: 0) == 0)
        #expect(RubDevelopRules.textureSharpness(speed: 0) == 0)
        #expect(abs(RubDevelopRules.textureSharpness(speed: 9999) - 0.35) < 0.0001)
    }

    @Test("続く 振動の 値は 40ms に 1回 まで 送る(全体の 間引きと 同じ)")
    func parameterSendRateLimit() {
        #expect(RubDevelopRules.updateInterval >= Haptics.globalGap)
        #expect(RubDevelopRules.shouldSend(last: nil, now: 10))
        #expect(!RubDevelopRules.shouldSend(last: 10, now: 10.02))
        #expect(RubDevelopRules.shouldSend(last: 10, now: 10.04))
    }

    @Test("指の 動き:8pt までは おさえる、そのあと こする。24pt ごとに 粒 1つ。止まると 速さは 消える")
    func trackerRubbingAndGrains() {
        var t = RubTracker()
        t.begin(at: .zero, time: 0)
        #expect(t.move(to: CGPoint(x: 4, y: 0), time: 0.01) == 0)
        #expect(!t.isRubbing)
        var grains = 0, x: CGFloat = 4, time = 0.01
        for _ in 0..<20 { x += 6; time += 1.0 / 120; grains += t.move(to: CGPoint(x: x, y: 0), time: time) }
        #expect(t.isRubbing)
        // こすると 決まった 動き から 6pt × 20 = 120pt → 24pt ごとに 粒 5つ
        #expect(grains == 5)
        #expect(t.speed(at: time) > 300)                      // 6pt × 120Hz = 720pt/秒 に 近づく
        #expect(t.speed(at: time) < 720.0001)
        #expect(t.speed(at: time + 0.8) < 0.1)                // 指が 止まったら 8倍(warmRate)に もどる
        #expect(RubDevelopRules.rate(speed: t.speed(at: time + 0.8)) < RevealTiming.warmRate + RubDevelopRules.rateStep)
    }

    @Test("粒は Haptics.play を 通る:40ms に 1回 まで ・ 設定 オフ と 録画中は 鳴らさない ・ ひかえめ でも 鳴る")
    func grainGoesThroughGlobalLimiter() {
        setup()
        let tex = RubTexture()
        tex.grain(); tex.grain(); tex.grain()
        #expect(Haptics.playedLog == [.rubGrain])
        setup(.off)
        tex.grain()
        #expect(Haptics.playedLog.isEmpty)
        #expect(!RubTexture.allowed)
        setup(.normal)
        tex.grain()
        #expect(Haptics.playedLog == [.rubGrain])            // さわる 段 では ない(こする 手ざわりが 本体)
        setup()
        Haptics.isMuted = true
        tex.grain()
        #expect(Haptics.playedLog.isEmpty)
        #expect(!RubTexture.allowed)
        teardown()
    }

    @Test("こする 粒は LTHaptics の 名前から 1対1 ・ さわる 段 では ない")
    func momentsMapOneToOne() {
        #expect(LTHaptics.kind(for: .rubGrain) == .rubGrain)
        #expect(!Haptics.Kind.rubGrain.isTouchTier)
        #expect(!Haptics.Kind.rubGrain.keepsOldStrength)
        #expect(Haptics.Tuning.beats(.rubGrain).count == 1)
    }

    @Test("はじめての 1行:ひらく 動きが ある 時に 1回 だけ ・ 英語が ある")
    func hintOnce() {
        #expect(RubDevelopRules.showsHint(seen: false, playsReveal: true))
        #expect(!RubDevelopRules.showsHint(seen: true, playsReveal: true))
        #expect(!RubDevelopRules.showsHint(seen: false, playsReveal: false))
        let en = Bundle.main.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:))
        if let en { #expect(en.localizedString(forKey: "写真をこすると、早く浮かび上がります", value: nil, table: nil) == "Rub the photo to bring it up faster") }
    }
}
