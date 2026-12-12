import Foundation
import SwiftUI

// v21 B:画面のシャッターと音量ボタン(サイドボタン・Camera Control)を、同じ「長押しの状態機械」につなぐ。
// 入力元(画面 / 音量)だけがちがう。先に押した方が勝ち、はなすのも同じ入力元。2回押しは なし。
// 写真:1.0秒おしつづけて撮る(HapticRamp + 約170msごとの click)。はやく はなす → 何も撮らない(soft・「もうすこし、長く」)
// 動画(段階43):押した 瞬間に 録画(ためない ・ 写真の 長押しと 手ざわりを 分ける。始まりの「ピッ」は 押した 瞬間)→ おしている間まわる → はなすと とまる。10秒で自動。1秒未満は使わない。
// タップ式(設定・VoiceOver・スイッチコントロール):動画は 1回目で はじまり、もう1回で とまる(音量ボタンも同じ)。

enum ShutterSource: Equatable {
    case screen, volume
}

enum ShutterRules {
    static let photoHold: Double = FocusPullRules.hold   // v143:1.0秒(ピント合わせ)

    /// F-C-08:写真の 長押しの 間の click の 間かく(等間隔)。あいだは HapticRamp(続く 振動)に まかせる。完成の shutter は CaptureFlow で 1回
    static let clickInterval: Double = 0.17

    /// 長押しを はじめて elapsed 秒までに 鳴らす click の 数(完成の 瞬間 = photoHold には 鳴らさない)
    static func clickBeats(elapsed: Double) -> Int {
        guard elapsed > 0 else { return 0 }
        let lastBeforeShot = Int(((photoHold - 0.0001) / clickInterval).rounded(.down))
        return min(lastBeforeShot, Int((elapsed / clickInterval).rounded(.down)))
    }

    /// 長押しの 間に click が 鳴る 時刻(秒)。テストと 見本用
    static var clickTimes: [Double] {
        (0..<clickBeats(elapsed: photoHold)).map { Double($0 + 1) * clickInterval }
    }

    /// 写真のヒント(○ ○ ○ そのまま / ● ○ ○ もうすこし / ● ● ○ いま)
    static func photoHint(stage: Int) -> String {
        switch stage {
        case 0: return String(localized: "○ ○ ○  そのまま")
        case 1: return String(localized: "● ○ ○  もうすこし")
        default: return String(localized: "● ● ○  いま")
        }
    }

    /// 段階20(F-C-10):シャッターを ことわった 時の 振動。カメラは 使えて、のこりが 0 の 時だけ soft(ほかは 今の warn)
    static func refusalHaptic(cameraReady: Bool, left: Int) -> Haptics.Kind {
        cameraReady && left <= 0 ? .soft : .warn
    }

    static func idleHint(mode: CaptureMode, left: Int) -> String {
        if left <= 0 { return LTCopy.captureHintDone }
        return mode == .video ? LTCopy.captureHintVideo : LTCopy.captureHintPhoto
    }

    /// 段階43:シャッターの 下の 1行(わかち書き なし)。長押し中(写真)は 出さない
    static func hint(mode: CaptureMode, left: Int, recording: Bool, elapsed: Double, holdingPhoto: Bool) -> String {
        if recording { return VideoShutterRules.isWarning(elapsed: elapsed) ? LTCopy.captureHintLate : LTCopy.captureHintRecording }
        if holdingPhoto { return "" }
        return idleHint(mode: mode, left: left)
    }

    /// 動画の 録画が 始まった 合図(押した 瞬間 ・ 録画中の 無音の 決まりより 前に 鳴らす)
    static let recordStartPulse: (intensity: Float, sharpness: Float) = (1, 0.9)
}

/// F-C-09:シャッターの 進みだけを 持つ 小さな Observable
@MainActor @Observable
final class ShutterMeter {
    var progress: Double = 0
    nonisolated init() {}
}

@MainActor @Observable
final class ShutterGesture {
    enum Phase: Equatable {
        case idle
        /// 写真:おしつづけている
        case holding(start: Date)
        /// 動画:録画中
        case recording(start: Date)
    }

    private(set) var phase: Phase = .idle { didSet { Haptics.isMuted = isRecording } }   // v100:録画中は 鳴らさない
    private(set) var source: ShutterSource?
    /// F-C-09:進み(写真 0〜1)は 小さな Observable に 分ける。
    /// 進みが 16ms ごとに かわっても、読んで いる 部品(目もり ・ カギ ・ ふち)だけが 描きなおされる(撮影画面 全体は 描きなおさない)
    let meter = ShutterMeter()
    /// 進み。画面の 本体では 読まない(読むと 本体が 毎コマ 描きなおされる)。部品は meter を 受けとって 読む
    private(set) var progress: Double {
        get { meter.progress }
        set { meter.progress = newValue }
    }
    /// 灯っている目もり
    private(set) var lit = 0
    /// 録画の経過
    private(set) var elapsed: Double = 0
    /// はやく はなした(ヒント「もうすこし、長く」)
    private(set) var releasedEarlyToken = 0
    /// 撮れた(芯が きゅっと点 → ぱっと戻る)
    private(set) var snapToken = 0

    var mode: CaptureMode = .photo
    /// 撮れる状態か(カメラが動いている・のこりがある)
    @ObservationIgnored var canStart: () -> Bool = { true }
    @ObservationIgnored var onRefused: () -> Void = {}
    /// 段階20(F-C-10):ことわった 時の 振動。カメラが 使えない 時は warn、3枚 撮りきった あとは soft(叱らない)
    @ObservationIgnored var refusalHaptic: () -> Haptics.Kind = { .warn }
    @ObservationIgnored var onPhoto: (ShutterSource) -> Void = { _ in }
    @ObservationIgnored var onStartRecording: () -> Void = {}
    @ObservationIgnored var onStopRecording: (_ took: Double, _ auto: Bool) -> Void = { _, _ in }

    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let ramp = HapticRamp()

    nonisolated init() {}

    var isBusy: Bool { phase != .idle }
    var isRecording: Bool { if case .recording = phase { return true } else { return false } }

    /// タップ式(動画だけ)
    var tapToRecord: Bool { RetroSettings.usesTapRecording }

    // MARK: 入力

    func press(_ from: ShutterSource) {
        if from == .volume { Haptics.play(.click) }
        switch phase {
        case .idle:
            guard canStart() else {
                Haptics.play(refusalHaptic())
                onRefused()
                return
            }
            source = from
            if mode == .photo { beginPhoto() } else { beginRecording() }
        case .recording where tapToRecord && from == source:
            stopRecording(auto: false)
        default:
            break   // 先に押した方が勝ち
        }
    }

    func release(_ from: ShutterSource) {
        guard from == source else { return }
        switch phase {
        case .holding:
            cancelPhoto()
        case .recording where !tapToRecord:
            stopRecording(auto: false)
        default:
            break
        }
    }

    /// アプリが うしろへ:写真は捨てる。動画は 1秒以上なら そこまで保存(未満は捨てる)
    func interrupt() {
        switch phase {
        case .holding: cancelPhoto()
        case .recording: stopRecording(auto: false)
        case .idle: break
        }
    }

    /// VoiceOver の操作:長押しなしで撮る / はじめる・とめる
    func accessibilityActivate() {
        guard phase == .idle || isRecording else { return }
        if isRecording { stopRecording(auto: false); return }
        guard canStart() else { Haptics.play(refusalHaptic()); onRefused(); return }
        source = .screen
        if mode == .photo {
            snapToken += 1
            onPhoto(.screen)
            source = nil
        } else {
            beginRecording()
        }
    }

    // MARK: 写真

    private func beginPhoto() {
        let start = Date()
        phase = .holding(start: start)
        progress = 0
        lit = 0
        Haptics.play(.pop)
        ramp.start()
        loop?.cancel()
        loop = Task { @MainActor [weak self] in
            var clicks = 0
            while let self, !Task.isCancelled, case .holding = self.phase {
                let elapsed = Date().timeIntervalSince(start)
                let k = min(1, elapsed / ShutterRules.photoHold)
                self.progress = k
                self.ramp.update(0.12 + 0.78 * k)
                // F-C-08:見えない 目もりの 数では 鳴らさない。約170msごとの 等間隔の click だけ(1回の ループで 2つ 進んでも 1つだけ 鳴らす)
                let want = ShutterRules.clickBeats(elapsed: elapsed)
                if want > clicks { clicks = want; Haptics.play(.click) }
                if k >= 1 {
                    self.finishPhoto()
                    return
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func finishPhoto() {
        ramp.stop()
        let from = source ?? .screen
        phase = .idle
        source = nil
        snapToken += 1
        onPhoto(from)
        progress = 0
    }

    private func cancelPhoto() {
        loop?.cancel()
        ramp.stop()
        phase = .idle
        source = nil
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { progress = 0 }
        Haptics.play(.soft)
        releasedEarlyToken += 1
    }

    // MARK: 動画

    private func beginRecording() {
        // 段階43:押した 瞬間の「ピッ」(録画中は 鳴らさない 決まりの 前 = phase を 変える 前に 1回)
        Haptics.pulse(intensity: ShutterRules.recordStartPulse.intensity, sharpness: ShutterRules.recordStartPulse.sharpness)
        let start = Date()
        phase = .recording(start: start)
        progress = 0
        lit = 0
        ramp.stop()
        onStartRecording()
        loop?.cancel()
        loop = Task { @MainActor [weak self] in
            var pulsed = 0
            while let self, !Task.isCancelled, case .recording = self.phase {
                let e = Date().timeIntervalSince(start)
                self.elapsed = e
                let now = VideoShutterRules.litTicks(elapsed: e)
                if now > self.lit { self.lit = now }   // 目もりは 見た目だけ(バイブは 鳴らさない)
                // 1秒おきに 弱い脈。のこり 3秒(7・8・9秒)は 少しずつ 強く
                let second = Int(e)
                if second > pulsed, second >= 1, Double(second) < VideoRules.maxDuration {
                    pulsed = second
                    Haptics.pulse(intensity: VideoShutterRules.pulseIntensity(second: second), sharpness: 0.2)
                }
                if e >= VideoRules.maxDuration { self.stopRecording(auto: true); return }
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    private func stopRecording(auto: Bool) {
        guard case .recording(let start) = phase else { return }
        loop?.cancel()
        ramp.stop()
        let took = Date().timeIntervalSince(start)
        phase = .idle
        source = nil
        elapsed = 0
        lit = 0
        // おわりの バイブ(success / みじかすぎは warning)は、録画が 止まった あとに 撮影画面が 鳴らす
        // (動画の 音に 振動の 音が 入らないように)
        onStopRecording(took, auto)
    }

    #if DEBUG
    /// DEBUG:録画中の 見た目を 止めて 見る(`-debugRoute capture -debugCaptureMode recording`)。録画は しない ・ 鳴らさない
    func debugShowRecording(elapsed: Double) {
        phase = .recording(start: Date().addingTimeInterval(-elapsed))
        self.elapsed = elapsed
        Haptics.isMuted = false
    }
    #endif
}
