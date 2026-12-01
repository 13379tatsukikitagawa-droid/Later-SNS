import UIKit
import CoreHaptics

// v134 Phase 1:触感。新しい エンジンは 作らない。既存の `Haptics`(辞書)と `HapticRamp`(長押しの だんだん 強く)を 使い、
// 設定の「バイブ」(`AppHapticsSetting`)に 従う。大事な 瞬間 だけ。スクロールでは 鳴らさない。同じ パターンを 別の 意味で 使わない。

@MainActor
enum LTHaptics {
    enum Moment {
        case select     // タグを えらぶ・きりかえ:コツ
        case tap        // ふつうの ボタン:トン
        case shutter    // 撮れた:カシャッ
        case land       // フィルムに 入った:トン
        case nineAM     // 9:00(はじめての設定で 9:00 に なった 時も):ふわ×3 → ふくらむ
        case sheet      // v143 シートが 出る/しまう:スッ。シートを 出す ボタンは tap を 鳴らさない
        case peek       // v143 長押しで 写真だけに した:ふっ
        case react      // v143 ダブルタップで タグを 送った:ポン
        case keep       // v143 1年 のこす 1枚を 決めた:コトン×2
        case friendPosted   // v143 見ている 間に Friendが のせた:ふわっ
        case printTicket    // v143 Trip の 発券:ジジジ
        case tear           // v143 半券が ちぎれる:ビリッ
        case developingPeek // v143 現像中の 写真を 見た:ふわ…
        case opened     // ひらいた:トトトン
        case posted     // のせた:トトン
        case success    // v143 のせた・申請した・承認した・Trip に 参加した・ブロックした:トトン
        case warning    // できない:トン、トン
        case pinned     // v147 ピンした(舞台に 着いた 時):カチッ(rigid 0.8)。ほかの 意味には 使わない
        case friend     // v147 承認(Friend に なった):トトン(.success と 同じ。「のせた」と コード上で 分ける)
        case peekPile   // v147 Trip の 山の 長押しで 全部 出た:トッ(rigid 0.5)。ほかの 意味には 使わない
        case chekiSoak  // v149 P3 プロフィールの 写真を 変えて 保存:ジッ(soft 0.45)。この 意味だけ
        case chekiDone  // v149 P3 チェキに 現像できた(1.6秒あと):トッ(rigid 0.5)。この 意味だけ
        case enter      // はじめる:ブイッ
        case lensPress  // v136 レンズを 押した:ふにっ(soft)
        case lensDone   // v136 レンズの 長押しが できた:パキッ(rigid)→ 0.08秒 あと success。`opened`(9:00 に ひらく)とは 別の 意味なので 別の case
    }

    static func play(_ m: Moment) {
        guard AppHapticsSetting.isEnabled else { return }
        switch m {
        case .select: Haptics.play(.sel)
        case .tap: Haptics.play(.tick)
        case .shutter: Haptics.play(.shutter)
        case .land: Haptics.play(.land)
        case .opened, .posted, .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .pinned: impact(.rigid, 0.8)
        case .chekiSoak: impact(.soft, 0.45)
        case .chekiDone: impact(.rigid, 0.5)
        case .peekPile: impact(.rigid, 0.5)
        case .friend: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)   // v143:トン、トン
        case .nineAM: playPattern(lightsOnPattern)
        case .sheet: impact(.light, 0.45)
        case .peek: impact(.soft, 0.5)
        case .react: impact(.light, 0.7)
        case .friendPosted: impact(.soft, 0.5)
        case .keep:
            impact(.medium, 0.7)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { impact(.medium, 0.7) }
        case .printTicket:
            playPattern { try CHHapticPattern(events: (0..<12).map { i in transientEvent(0.35, sharpness: 0.9, at: Double(i) * 0.065) }, parameters: []) }
        case .tear:
            impact(.rigid, 0.9)
            playPattern { try continuous(duration: 0.12, intensity: 0.6, sharpness: 1.0, at: 0.02) }
        case .developingPeek:
            playPattern {
                try CHHapticPattern(events: [continuousEvent(duration: 1.2, intensity: 1, sharpness: 0.1, at: 0)], parameterCurves: [
                    CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
                        .init(relativeTime: 0, value: 0.1), .init(relativeTime: 0.6, value: 0.4), .init(relativeTime: 1.2, value: 0),
                    ], relativeTime: 0)])
            }
        case .lensPress:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: LensChargeSpec.pressIntensity * CGFloat(AppHapticsSetting.scale))
        case .lensDone:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: CGFloat(AppHapticsSetting.scale))
            DispatchQueue.main.asyncAfter(deadline: .now() + LensChargeSpec.doneGap) { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        case .enter:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: CGFloat(AppHapticsSetting.scale))
            playPattern { try continuous(duration: 0.35, intensity: 1, sharpness: 0.2, at: 0.05) }
        }
    }

    // MARK: 長押し(撮る 1.5秒・ひらく おさえている 間・はじめる 1.6秒)

    private static let ramp = HapticRamp()
    static func beginHold() { ramp.start() }
    /// progress: 0〜1
    static func updateHold(progress: Double) { ramp.update(progress) }
    static func endHold() { ramp.stop() }

    /// 24時間ダイヤル:1時間 すすむ ごと(9:00 に 近づく ほど 強く)。progress 0〜1
    static func hourTick(progress: Double) {
        let p = Float(max(0, min(1, progress)))
        transientNow(intensity: 0.25 + 0.6 * p, sharpness: 0.55)
    }

    /// 絞りが 閉じながら #の 奥へ:1/5段 こえる ごと。progress 0〜1
    static func irisTick(progress: Double) {
        let p = Float(max(0, min(1, progress)))
        transientNow(intensity: 0.25 + 0.6 * p, sharpness: 0.4 + 0.4 * p)
    }

    private static func transientNow(intensity: Float, sharpness: Float) {
        guard AppHapticsSetting.isEnabled else { return }
        playPattern { try CHHapticPattern(events: [transientEvent(intensity * Float(AppHapticsSetting.scale), sharpness: sharpness, at: 0)], parameters: []) }
    }

    private static func transientEvent(_ intensity: Float, sharpness: Float, at t: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: t)
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat) {
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity * CGFloat(AppHapticsSetting.scale))
    }

    // MARK: パターン

    private static func playPattern(_ make: () throws -> CHHapticPattern) {
        guard let engine = Haptics.sharedEngine(), let pattern = try? make() else { return }
        try? engine.start()
        if let player = try? engine.makePlayer(with: pattern) { try? player.start(atTime: CHHapticTimeImmediate) }
    }

    /// 9:00:ふわ・ふわ・ふわ(0.12秒 おき)→ 0.8秒 かけて ふくらんで 消える
    private static func lightsOnPattern() throws -> CHHapticPattern {
        var events: [CHHapticEvent] = (0..<3).map { i in
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
            ], relativeTime: Double(i) * 0.12)
        }
        events.append(continuousEvent(duration: 0.8, intensity: 1, sharpness: 0.15, at: 0.42))
        let swell = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0.42, value: 0.2), .init(relativeTime: 0.90, value: 0.7), .init(relativeTime: 1.22, value: 0),
        ], relativeTime: 0)
        return try CHHapticPattern(events: events, parameterCurves: [swell])
    }

    private static func continuous(duration: Double, intensity: Float, sharpness: Float, at t: Double) throws -> CHHapticPattern {
        try CHHapticPattern(events: [continuousEvent(duration: duration, intensity: intensity, sharpness: sharpness, at: t)], parameters: [])
    }

    private static func continuousEvent(duration: Double, intensity: Float, sharpness: Float, at t: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: t, duration: duration)
    }
}

// MARK: - v152 Phase 1:仕様 4章の「名前つきの 関数」(今の Moment と そろえた 入口。意味は 1対1)
// 設定の「バイブ」が オフ なら Moment 側が 何もしない。同じ パターンを 別の 意味で 使わない。
extension LTHaptics {
    static func tick() { play(.select) }                 // タブ・タグ・日付・めくる:コツ
    static func sheet() { play(.sheet) }                 // シートが 出る/しまう:スッ
    static func tap() { play(.tap) }                     // ふつうの タップ:トン
    static func shutterRamp(progress: Double) { updateHold(progress: progress) }   // 長押し:だんだん 強く(beginHold で 始め endHold で 止める)
    static func shutter() { play(.shutter) }             // カシャッ
    static func film() { play(.land) }                   // フィルムに 入る:トン
    static func lightsOn() { play(.nineAM) }             // 9:00 の あかり
    static func developReveal() { play(.opened) }        // ひらいた:トトトン(AHAP の 本体は RevealHapticsV145)
    static func posted() { play(.posted) }               // のせる・Friend に なった・Trip に 参加:トトン
    static func tagReply() { play(.react) }              // #で 返す:ポン
    static func pinned() { play(.pinned) }               // ピンした:カチッ(ほかに 使わない)
    static func cannot() { play(.warning) }              // できない:トン、トン
    static func begin() { play(.enter) }                 // はじめる:ブイッ
    static func friendOpened() { play(.select) }         // Friend が ひらいた(9:00 の 顔):コツ(1人1回 0.7秒おき は 呼ぶ 側)
    static func friendPosted() { play(.friendPosted) }   // 見ている 間に Friend が のせた:ふわっ
}
