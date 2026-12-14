import Foundation
import CoreHaptics

/// v145 D5:ひらく 時の 振動。1つの AHAP(現像液 → 影 t0.15 → 色 t0.55)を、絵と 同じ 時計の 速さで 1回 鳴らす。
/// あたためる 間は playbackRate = 8。視差効果を 減らす 時は 2.24 秒目から rate 3.26(影 0.6 秒・色 1.4 秒に そろう)。
/// アプリの「バイブ オフ」では 鳴らさない。振動が 使えない 端末でも 絵は そのまま 動く。
final class RevealHapticsV145 {
    static let reducedOffset: TimeInterval = 2.24
    static let reducedRate: Float = 3.26

    private var engine: CHHapticEngine?
    private var player: CHHapticAdvancedPatternPlayer?

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics,
              let url = Bundle.main.url(forResource: "DevelopReveal", withExtension: "ahap") else { return }
        do {
            let engine = try CHHapticEngine()
            engine.isAutoShutdownEnabled = true
            engine.resetHandler = { [weak engine] in try? engine?.start() }
            try engine.start()
            player = try engine.makeAdvancedPlayer(with: CHHapticPattern(contentsOf: url))
            self.engine = engine
        } catch { player = nil }
    }

    /// 設定の「バイブ」が オフ なら 鳴らさない(AppHapticsSetting を 見る)
    static var allowed: Bool { AppHapticsSetting.level != .off }

    func start(reduceMotion: Bool) {
        Haptics.noteRequest()   // 段階83:ボタンの 代わりの tick を 足さない
        guard Self.allowed, let player else { return }
        do {
            if reduceMotion { player.playbackRate = Self.reducedRate; try player.seek(toOffset: Self.reducedOffset) }
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {}
    }
    func setRate(_ r: Float) { player?.playbackRate = r }
    func stop() { try? player?.stop(atTime: CHHapticTimeImmediate) }
}
