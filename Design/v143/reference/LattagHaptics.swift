import UIKit
import CoreHaptics

// Lattag v143 の触感（参考実装）
// design/v133 の LattagHaptics.swift をこのファイルで置きかえる。
//
// ルール
// ・1つのしぐさに、振動は1回だけ
// ・同じパターン＝同じ意味。別の意味に使い回さない（「ためる」振動は #レンズと絞りだけ、など）
// ・自分で起こしたことだけ鳴らす。勝手に動いた時（プリントが自動で出る・Recapの再生・返事が来た・8秒ごとの#）は鳴らさない
// ・スクロールでは鳴らさない
// ・シートを出すボタンは「トン」ではなく「スッ」だけ。画面を移る時にシートをしまっても鳴らさない
// ・システムの画面（Appleのサインイン・通知の確認・キーボード）には、こちらの振動をつけない
// ・設定でオフにできる（UserDefaults "hapticsEnabled"）。オフなら全部止まる
// ・「ふってつながる」（ブルブル）は v136 で削除

@MainActor
final class LattagHaptics {
    static let shared = LattagHaptics()

    enum Moment {
        case select         // コツ：タブ・タグ・曲・日付・DAY・写真をめくる・ピントの場所をタップ・シールをはがす
        case tap            // トン：ふつうのボタン
        case sheet          // スッ：シートが出る／しまう
        case peek           // ふっ：長押しで写真だけにした
        case react          // ポン：ダブルタップでタグを送った
        case shutter        // カシャッ：撮れた（ピントが合った瞬間）
        case land           // トン（中）：フィルムに入った・シールがプリントに貼られた
        case nineAM         // ふわ・ふわ・ふわ → ふくらむ：9:00（はじめての設定で9:00になった時も）
        case opened         // トトトン：きのうの写真がひらいた
        case success        // トトン：のせた・申請した・承認した・Tripに参加した
        case warning        // トン、トン：できない（4つ目のタグ・過去の日・消す前の確認・現像中の写真をさわる）
        case enter          // ブイッ：はじめての設定の最後（白い Lattag）
        case keep           // コトン×2：1年のこす1枚を決めた
        case friendPosted   // ふわっ：見ている間に、ともだちがのせた（その場で現像される）
        case lensDown       // ふにっ：#レンズ・ダイヤル・絞りを押した
        case chargeDone     // パキッ＋成功：招待カードができた（絞りが閉じきった）
        case printTicket    // ジジジ：Tripの発券（バーコードの印字）
        case tear           // ビリッ：搭乗券の半券がちぎれる
        case developingPeek // ふわ…：現像中の写真を見た
    }

    private var engine: CHHapticEngine?
    private var holdPlayer: CHHapticAdvancedPatternPlayer?
    private var tickTask: Task<Void, Never>?

    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsEnabled") as? Bool ?? true
    }

    private init() { prepareEngine() }

    private func prepareEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let e = try CHHapticEngine()
            e.isAutoShutdownEnabled = true
            e.resetHandler = { [weak e] in try? e?.start() }
            try e.start()
            engine = e
        } catch {
            engine = nil
        }
    }

    // MARK: 1回だけ鳴らす

    func play(_ m: Moment) {
        guard isEnabled else { return }
        switch m {
        case .select:
            UISelectionFeedbackGenerator().selectionChanged()
        case .tap:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .sheet:
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
        case .peek:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
        case .react:
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7)
        case .shutter:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1.0)
            after(0.07) { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6) }
        case .land:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .opened, .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .nineAM:
            playPattern { try Self.nineAMPattern() }
        case .enter:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            playPattern { try Self.pattern([Self.continuous(0.35, intensity: 1.0, sharpness: 0.2, at: 0.05)]) }
        case .keep:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)
            after(0.06) { UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7) }
        case .friendPosted:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
        case .lensDown:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6)
        case .chargeDone:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1.0)
            after(0.08) { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        case .printTicket:
            // transient ×12・0.065秒おき（強さ0.35・鋭さ0.9）。バーコードの印字に合わせる
            playPattern { try Self.pattern((0..<12).map { Self.transient(0.35, sharpness: 0.9, at: Double($0) * 0.065) }) }
        case .tear:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.9)
            playPattern { try Self.pattern([Self.continuous(0.12, intensity: 0.6, sharpness: 1.0, at: 0.02)]) }
        case .developingPeek:
            // continuous 1.2秒（強さ 0.1→0.4→0・鋭さ0.1）。色づく動きの山に合わせる
            playPattern {
                try CHHapticPattern(
                    events: [Self.continuous(1.2, intensity: 1.0, sharpness: 0.1, at: 0)],
                    parameterCurves: [CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
                        .init(relativeTime: 0, value: 0.1), .init(relativeTime: 0.6, value: 0.4), .init(relativeTime: 1.2, value: 0)
                    ], relativeTime: 0)])
            }
        }
    }

    // MARK: 長押しの「だんだん強く」
    // 使う所：撮影のピント合わせ（1.0秒）・ひらく（写真をおさえている間）
    // continuous（強さ 0.15→1.0・鋭さ 0.3→0.8）＋ 細かいカチ（間隔 0.17→0.045秒）

    func beginHold() {
        guard isEnabled, let engine else { return }
        do {
            let p = try engine.makeAdvancedPlayer(with: try Self.pattern([Self.continuous(30, intensity: 1.0, sharpness: 0.5, at: 0)]))
            try p.start(atTime: CHHapticTimeImmediate)
            holdPlayer = p
            updateHold(progress: 0)
        } catch { holdPlayer = nil }
        startTicks { progress in
            // 間隔 0.17→0.045秒
            (gap: 0.17 - 0.125 * progress, intensity: Float(0.3 + 0.6 * progress), sharpness: Float(0.4 + 0.4 * progress))
        }
    }

    private var holdProgress: Double = 0

    /// progress: 0〜1
    func updateHold(progress: Double) {
        holdProgress = max(0, min(1, progress))
        let p = Float(holdProgress)
        try? holdPlayer?.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0.15 + 0.85 * p, relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: 0.3 + 0.5 * p, relativeTime: 0)
        ], atTime: CHHapticTimeImmediate)
    }

    /// 成功で終わる時は止めるだけ（このあと .shutter などを鳴らす）
    func endHold() {
        tickTask?.cancel(); tickTask = nil
        try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
        holdPlayer = nil
    }

    /// 途中ではなした：すっと止まる（continuous の強さを 0.15秒で 0）。warning は鳴らさない
    func cancelHoldSmoothly() {
        tickTask?.cancel(); tickTask = nil
        guard let player = holdPlayer else { return }
        let fade = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.15 + 0.85 * Float(holdProgress)), .init(relativeTime: 0.15, value: 0)
        ], relativeTime: 0)
        try? player.scheduleParameterCurve(fade, atTime: CHHapticTimeImmediate)
        after(0.16) { [weak self] in
            try? player.stop(atTime: CHHapticTimeImmediate)
            if self?.holdPlayer === player { self?.holdPlayer = nil }
        }
    }

    // MARK: 目盛りのカチ（使う側で「目盛りをこえた瞬間」に鳴らす）

    /// 絞りが閉じながら#の奥へ（ともだち0人のHome・1.4秒）：1/5段こえるごと。progress 0〜1
    func irisTick(progress: Double) {
        let p = Float(max(0, min(1, progress)))
        transientNow(intensity: 0.25 + 0.6 * p, sharpness: 0.4 + 0.4 * p)
    }

    /// 24時間ダイヤル（はじめての設定の最後）：1時間すすむごと。progress 0〜1（9:00 に近づくほど強く）
    /// 下に continuous（強さ 0→0.35）をしく時は beginUnderlay() / updateUnderlay() を使う
    func hourTick(progress: Double) {
        let p = Float(max(0, min(1, progress)))
        transientNow(intensity: 0.25 + 0.6 * p, sharpness: 0.55)
    }

    func beginUnderlay() {
        guard isEnabled, let engine else { return }
        do {
            let p = try engine.makeAdvancedPlayer(with: try Self.pattern([Self.continuous(30, intensity: 1.0, sharpness: 0.3, at: 0)]))
            try p.start(atTime: CHHapticTimeImmediate)
            holdPlayer = p
            try? p.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0, relativeTime: 0)], atTime: CHHapticTimeImmediate)
        } catch { holdPlayer = nil }
    }

    func updateUnderlay(progress: Double) {
        holdProgress = max(0, min(1, progress))
        try? holdPlayer?.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0.35 * Float(holdProgress), relativeTime: 0)], atTime: CHHapticTimeImmediate)
    }

    // MARK: 中身

    private func startTicks(_ shape: @escaping (Double) -> (gap: Double, intensity: Float, sharpness: Float)) {
        tickTask?.cancel()
        tickTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled {
                let s = shape(self.holdProgress)
                self.transientNow(intensity: s.intensity, sharpness: s.sharpness)
                try? await Task.sleep(for: .seconds(s.gap))
            }
        }
    }

    private func transientNow(intensity: Float, sharpness: Float) {
        guard isEnabled else { return }
        playPattern { try Self.pattern([Self.transient(intensity, sharpness: sharpness, at: 0)]) }
    }

    private func playPattern(_ make: () throws -> CHHapticPattern) {
        guard let engine else { return }
        do {
            let player = try engine.makePlayer(with: try make())
            try player.start(atTime: CHHapticTimeImmediate)
        } catch { }
    }

    private func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            work()
        }
    }

    /// 9:00：ふわ・ふわ・ふわ（0.12秒おき）→ 0.8秒かけてふくらんで消える
    private static func nineAMPattern() throws -> CHHapticPattern {
        var events: [CHHapticEvent] = (0..<3).map { transient(0.5, sharpness: 0.2, at: Double($0) * 0.12) }
        events.append(continuous(0.8, intensity: 1.0, sharpness: 0.15, at: 0.42))
        let swell = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0.42, value: 0.2),
            .init(relativeTime: 0.90, value: 0.7),
            .init(relativeTime: 1.22, value: 0.0)
        ], relativeTime: 0)
        return try CHHapticPattern(events: events, parameterCurves: [swell])
    }

    private static func pattern(_ events: [CHHapticEvent]) throws -> CHHapticPattern {
        try CHHapticPattern(events: events, parameters: [])
    }

    private static func transient(_ intensity: Float, sharpness: Float, at t: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
        ], relativeTime: t)
    }

    private static func continuous(_ duration: Double, intensity: Float, sharpness: Float, at t: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
        ], relativeTime: t, duration: duration)
    }
}
