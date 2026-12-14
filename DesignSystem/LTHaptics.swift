import Foundation
import CoreGraphics
import CoreHaptics

// v134 Phase 1:触感。新しい エンジンは 作らない。既存の `Haptics`(辞書)と `HapticRamp`(長押しの だんだん 強く)を 使い、
// 設定の「バイブ」(`AppHapticsSetting`)に 従う。大事な 瞬間 だけ。スクロールでは 鳴らさない。同じ パターンを 別の 意味で 使わない。

@MainActor
enum LTHaptics {
    enum Moment: CaseIterable {
        case select     // タグを えらぶ・きりかえ:コツ
        case tap        // ふつうの ボタン:トン
        case shutter    // 撮れた:カシャッ
        case land       // フィルムに 入った:トン
        case nineAM     // 9:00(はじめての設定で 9:00 に なった 時も):ふわ×3 → ふくらむ
        case sheet      // v143 シートが 出る/しまう:スッ。シートを 出す ボタンは tap を 鳴らさない
        case peek       // v143 長押しで 写真だけに した:ふっ
        case react      // v143 ダブルタップで タグを 送った:ポン
        case friendPosted   // v143 見ている 間に Friendが のせた:ふわっ
        case printTicket    // v143 Trip の 発券:ジジジ
        case tear           // v143 半券が ちぎれる:ビリッ
        case developingPeek // v143 現像中の 写真を 見た:ふわ…
        case opened     // ひらいた:トトトン
        case posted     // のせた:トトン
        case success    // v143 のせた・申請した・承認した・Trip に 参加した・ブロックした:トトン
        case warning    // 本当の 失敗 ・ 消す 前の 確認:トン、トン(まだ ひらかない 物には 使わない。F-Z-15)
        case notYet     // F-Z-15 まだ ひらかない 物に さわった:コツコツ(knock)。叱らない
        case pinned     // v147 ピンした(舞台に 着いた 時):カチッ(rigid 0.8)。ほかの 意味には 使わない
        case friend     // v147 承認(Friend に なった):トトン(.success と 同じ。「のせた」と コード上で 分ける)
        case peekPile   // v147 Trip の 山の 長押しで 全部 出た:トッ(rigid 0.5)。ほかの 意味には 使わない
        case chekiSoak  // v149 P3 プロフィールの 写真を 変えて 保存:ジッ(soft 0.45)。この 意味だけ
        case chekiDone  // v149 P3 チェキに 現像できた(1.6秒あと):トッ(rigid 0.5)。この 意味だけ
        case enter      // はじめる:ブイッ
        case lensPress  // v136 レンズを 押した:ふにっ(soft)
        case lensDone   // v136 レンズの 長押しが できた:パキッ(rigid)→ 0.08秒 あと success。`opened`(9:00 に ひらく)とは 別の 意味なので 別の case
        case sent       // 段階61 チャットで 送った(字 ・ ステッカー ・ 写真):ポッ。送る たびに 1回
        case sync       // S118L Sync(友だちと 同じ ころに 撮って いた ・ 1日 1回):どくん どくん → 1つに 重なる
        case rubGrain   // S118J こすって 現像:指が 24pt 動く ごと の 粒:ザラッ(0.25 / 1.0)。下の 続く 振動は RubTexture
    }

    /// F-Z-08:名前の 付けかえ だけ。鳴らすのは `Haptics.play` の 1つの 入口
    /// (設定の オフ・倍率・全体で 40ms に 1回・録画中と うしろの ミュートを ぜんぶ 通る)。
    /// 成功と warning は 今の 手ごたえ(システムの 通知の 振動)の まま(notifySuccess / notifyWarning)。
    /// CHHaptic の success / warn に して 倍率を かけるのは、手ごたえが 変わるので 質問18 の あと。
    static func play(_ m: Moment) { Haptics.play(kind(for: m)) }

    /// 段階83:ボタンの 代わりの 小さな 振動(LTPressRules.fire が action の あとに 1回 だけ 呼ぶ)。
    /// ふつうの play と 同じ 入口(設定 ・ 40ms ・ 録画中)だが、この あと すぐ 来た 意味の ある 振動を 間引かない
    static func playFallback(_ m: Moment) { Haptics.play(kind(for: m), fallback: true) }

    /// Moment → Haptics の 種類(1対1。同じ パターンを 別の 意味に 使わない)
    static func kind(for m: Moment) -> Haptics.Kind {
        switch m {
        case .select: return .sel
        case .tap: return .tick
        case .shutter: return .shutter
        case .land: return .land
        case .opened, .posted, .success, .friend: return .notifySuccess
        case .warning: return .notifyWarning
        case .notYet: return .knock
        case .nineAM: return .nineAM
        case .sheet: return .sheet
        case .peek: return .peek
        case .react: return .react
        case .friendPosted: return .friendPosted
        case .printTicket: return .printTicket
        case .tear: return .tear
        case .developingPeek: return .developingPeek
        case .pinned: return .pinned
        case .peekPile: return .peekPile
        case .chekiSoak: return .chekiSoak
        case .chekiDone: return .chekiDone
        case .enter: return .enter
        case .lensPress: return .lensPress
        case .lensDone: return .lensDone
        case .sent: return .pop
        case .sync: return .sync
        case .rubGrain: return .rubGrain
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
        Haptics.play(.hour, intensity: 0.25 + 0.6 * p)
    }

    /// 絞りが 閉じながら #の 奥へ:1/5段 こえる ごと。progress 0〜1
    static func irisTick(progress: Double) {
        let p = Float(max(0, min(1, progress)))
        Haptics.play(.iris, intensity: 0.25 + 0.6 * p, sharpness: 0.4 + 0.4 * p)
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

// MARK: - S118J こすって 現像(Rub to develop)

/// 数字だけ(テストできる)。ひらく 画面(`ReleaseRevealV89View`)で 写真を 指で こすると、こする 速さで 現像が はやく なる。
/// 何もしない = 今の まま 9秒(時計 1倍)・ おさえる だけ = 今の まま 8倍(`RevealTiming.warmRate`)・ こする = 8倍 〜 16倍(指の 速さ 1200pt/秒 で いちばん 速い)。
/// 絵は 今の 時計(RevealClock)を 速く する だけ(ぼかしの 半径は 変えない ・ 毎コマ 作る 物は ない)。
enum RubDevelopRules {
    /// 指が ここまで 動いたら「こする」(それまでは おさえる = あたためる)
    static let startDistance: CGFloat = 8
    /// この 速さ(pt/秒)で いちばん 速く ・ いちばん 強い 手ざわり
    static let fullSpeed: Double = 1200
    /// こする 時の いちばん 速い 時計の 倍率(おさえる だけ = warmRate 8)
    static let maxRate: Double = 16
    /// 時計の 倍率を 変える 最小の 差(小さな ゆれで 毎回 計算しなおさない)
    static let rateStep: Double = 0.5
    /// 粒(`rubGrain`)を 1つ 鳴らす 指の 長さ
    static let grainStep: CGFloat = 24
    /// 指が 止まった あと、速さが 消える 速さ(秒)
    static let decayTau: Double = 0.08
    /// 速さの なめらかさ(新しい 値の 重み)
    static let smoothing: Double = 0.35
    /// 続く 振動の 強さ ・ 時計を 見なおす 間(全体の 40ms と 同じ ・ これより 早く 送らない)
    static let updateInterval: TimeInterval = 0.04
    /// 続く 振動の 下地(強さ 0.15 ・ 鋭さ 0.15)と、速い 時の 上乗せ
    static let textureBase: Float = 0.15
    static let textureGain: Float = 0.55
    static let sharpnessGain: Float = 0.35
    /// はじめての 1回 だけ 出す 1行(写真の 下)
    static let hintSeenKey = "reveal.rubHintSeen.s118"

    /// 指の 速さ → 0〜1
    static func level(speed: Double) -> Double { min(1, max(0, speed) / fullSpeed) }

    /// 指の 速さ → 時計の 倍率(おさえる だけ = 8 ・ 1200pt/秒 以上 = 16)
    static func rate(speed: Double, warmRate: Double = RevealTiming.warmRate) -> Double {
        warmRate + (maxRate - warmRate) * level(speed: speed)
    }

    /// 続く 振動の 強さ(設定の 倍率 scale を かける)。止まって いても 下地は 残す(「指が のって いる」手ざわり)
    static func textureIntensity(speed: Double, scale: Float) -> Float {
        min(1, (textureBase + textureGain * Float(level(speed: speed))) * scale)
    }
    /// 続く 振動の 鋭さの 上乗せ(下地 0.15 に 足す 分)
    static func textureSharpness(speed: Double) -> Float { sharpnessGain * Float(level(speed: speed)) }

    /// はじめての 1行を 出すか(ひらく 動きが ある 時 だけ。見たら もう 出さない)
    static func showsHint(seen: Bool, playsReveal: Bool) -> Bool { !seen && playsReveal }

    /// 続く 振動の 値を 送って よいか(前に 送って から updateInterval 以上)
    static func shouldSend(last: TimeInterval?, now: TimeInterval) -> Bool {
        guard let last else { return true }
        return now - last >= updateInterval - 0.0001
    }
}

/// 指の 動きから 速さ(なめらか ・ 止まると 消える)と 粒の 数を 出す。テストできる 値 だけ
struct RubTracker: Equatable {
    private(set) var start: CGPoint?
    private(set) var last: CGPoint?
    private(set) var lastTime: TimeInterval = 0
    /// lastTime の 時の 速さ(pt/秒)
    private(set) var speedAtLast: Double = 0
    private(set) var isRubbing = false
    private var sinceGrain: CGFloat = 0

    init() {}

    mutating func begin(at p: CGPoint, time t: TimeInterval) {
        self = RubTracker(); start = p; last = p; lastTime = t
    }

    /// 指が 動いた。鳴らす 粒の 数(0 か 1。速く 動いても 1回の 動きで 1つ まで ・ 間引きは Haptics.play)を 返す
    @discardableResult
    mutating func move(to p: CGPoint, time t: TimeInterval) -> Int {
        guard let last, let start else { begin(at: p, time: t); return 0 }
        let d = hypot(p.x - last.x, p.y - last.y)
        let dt = max(t - lastTime, 1.0 / 240)
        let inst = Double(d) / dt
        let a = RubDevelopRules.smoothing
        speedAtLast = speed(at: t) * (1 - a) + inst * a
        self.last = p; lastTime = t
        if !isRubbing, hypot(p.x - start.x, p.y - start.y) >= RubDevelopRules.startDistance { isRubbing = true }
        guard isRubbing else { return 0 }
        sinceGrain += d
        guard sinceGrain >= RubDevelopRules.grainStep else { return 0 }
        sinceGrain = sinceGrain.truncatingRemainder(dividingBy: RubDevelopRules.grainStep)
        return 1
    }

    /// 時刻 t の 速さ。指が 止まると decayTau で 消える
    func speed(at t: TimeInterval) -> Double {
        guard last != nil else { return 0 }
        let idle = max(0, t - lastTime)
        return speedAtLast * exp(-idle / RubDevelopRules.decayTau)
    }
}

/// こする 間の 続く 振動(ザラザラ)。強さ ・ 鋭さは 指の 速さ(`sendParameters`)・ 指を はなすと すぐ 止める。
/// 設定の「バイブ」オフ ・ 動画の 録画中(Haptics.isMuted)は 鳴らさない ・「ひかえめ」は 倍率 0.65。粒は `LTHaptics.play(.rubGrain)`(40ms の 間引きを 通る)。
@MainActor
final class RubTexture {
    private var player: CHHapticAdvancedPatternPlayer?
    private var lastSent: TimeInterval?

    nonisolated init() {}

    static var allowed: Bool { AppHapticsSetting.level != .off && !Haptics.isMuted }
    var isRunning: Bool { player != nil }

    func start() {
        stop()
        Haptics.noteRequest()   // 段階83:ボタンの 代わりの tick を 足さない
        guard Self.allowed, let engine = Haptics.sharedEngine() else { return }
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: RubDevelopRules.textureBase),
        ], relativeTime: 0, duration: 30)
        guard let pattern = try? CHHapticPattern(events: [event], parameters: []),
              let made = try? engine.makeAdvancedPlayer(with: pattern) else { return }
        try? engine.start()
        guard (try? made.start(atTime: CHHapticTimeImmediate)) != nil else { return }
        player = made
        update(speed: 0, now: Date().timeIntervalSinceReferenceDate, force: true)
    }

    /// 指の 速さで 強さ ・ 鋭さを 変える(40ms に 1回 まで)
    func update(speed: Double, now: TimeInterval, force: Bool = false) {
        guard let player, force || RubDevelopRules.shouldSend(last: lastSent, now: now) else { return }
        lastSent = now
        try? player.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: RubDevelopRules.textureIntensity(speed: speed, scale: AppHapticsSetting.scale), relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: RubDevelopRules.textureSharpness(speed: speed), relativeTime: 0),
        ], atTime: CHHapticTimeImmediate)
    }

    /// 粒(ザラッ)。設定 ・ 40ms ・ 録画中は Haptics.play の 中で 見る
    func grain() { LTHaptics.play(.rubGrain) }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil; lastSent = nil
    }
}
