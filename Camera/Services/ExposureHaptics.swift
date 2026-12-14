import CoreHaptics
import UIKit

/// Laterの触覚(Core Haptics)。撮影画面で振動させるのは2か所だけ:
/// ① 長押し中 … 連続振動が1.5秒かけてだんだん強くなる
/// ② 撮れた瞬間 … くっきり1回だけ(単発)
/// それ以外(構えている間・途中で離した時)は一切振動させない。
/// 初回設定(オンボーディング)も同じエンジンを使い、単発・弱い上昇などを追加で鳴らす。
///
/// 触覚に対応していない端末(iPadなど)や、アプリ側で触覚をOFFにしている場合は
/// 何もしない(見た目だけで同じ流れになる)。強さ・鋭さは実機で触って決め直す前提の初期値。
@MainActor
final class ExposureHaptics {
    /// 実機で調整するための数値。
    enum Tuning {
        static let holdIntensity: ClosedRange<Float> = 0.15...0.85
        static let holdSharpness: ClosedRange<Float> = 0.2...0.55
        static let captureIntensity: Float = 1.0
        static let captureSharpness: Float = 0.9
        /// 長押し中の上がり方の曲線を何点で近似するか(点の間は直線補間される)。
        static let curveSteps = 8
    }

    /// アプリ側の触覚設定(UserDefaults)。未設定ならON。
    static let enabledDefaultsKey = "hapticsEnabled"

    private let supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var holdPlayer: CHHapticAdvancedPatternPlayer?
    private var isEngineRunning = false
    private var foregroundObserver: NSObjectProtocol?

    private var isEnabled: Bool {
        supportsHaptics && (UserDefaults.standard.object(forKey: Self.enabledDefaultsKey) as? Bool ?? true)
    }

    /// 撮影画面を開いた時点で呼び、長押しの瞬間に起動待ちが発生しないようにする。
    func prepare() {
        guard isEnabled, engine == nil else { return }
        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            engine.stoppedHandler = { [weak self] _ in
                Task { @MainActor in self?.isEngineRunning = false }
            }
            engine.resetHandler = { [weak self] in
                Task { @MainActor in
                    self?.isEngineRunning = false
                    self?.holdPlayer = nil
                    self?.startEngineIfNeeded()
                }
            }
            self.engine = engine
            startEngineIfNeeded()
        } catch {
            print("[ExposureHaptics] エンジンを作成できませんでした: \(error)")
        }

        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.startEngineIfNeeded() }
        }
    }

    func tearDown() {
        if let foregroundObserver {
            NotificationCenter.default.removeObserver(foregroundObserver)
        }
        foregroundObserver = nil
        try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
        holdPlayer = nil
        // 画面を とじる途中で メインを ふさがないよう、止めるのは 非同期で
        engine?.stop(completionHandler: { _ in })
        engine = nil
        isEngineRunning = false
    }

    /// 長押しの開始と同時に呼ぶ。intensity・sharpnessを渡すと、その範囲でじわっと上げる
    /// (省略時は撮影の値)。
    func beginHold(
        duration: TimeInterval,
        intensity: ClosedRange<Float> = Tuning.holdIntensity,
        sharpness: ClosedRange<Float> = Tuning.holdSharpness
    ) {
        Haptics.noteRequest()   // 段階83:ボタンの 代わりの tick を 足さない
        guard isEnabled, let engine else { return }
        startEngineIfNeeded()
        do {
            let player = try engine.makeAdvancedPlayer(with: Self.holdPattern(duration: duration, intensity: intensity, sharpness: sharpness))
            holdPlayer = player
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            print("[ExposureHaptics] 長押しの振動を再生できませんでした: \(error)")
        }
    }

    /// 途中で離した時に呼ぶ。専用の振動は付けず、すっと止めるだけ。
    func cancelHold() {
        try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
        holdPlayer = nil
    }

    /// 撮影の瞬間に呼ぶ(撮影処理と同じタイミングで鳴らすため、呼び出し側は
    /// capturePhotoの直前に呼ぶ)。tailを渡すと、くっきり1回のあとに弱まっていく余韻を足す。
    func fireCapture(
        intensity: Float? = nil,
        sharpness: Float? = nil,
        tail: (intensity: Float, duration: TimeInterval)? = nil
    ) {
        cancelHold()
        var events = [Self.transientEvent(
            intensity: intensity ?? Tuning.captureIntensity,
            sharpness: sharpness ?? Tuning.captureSharpness
        )]
        var curves: [CHHapticParameterCurve] = []
        if let tail {
            events.append(CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: tail.intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3),
                ],
                relativeTime: 0.02,
                duration: tail.duration
            ))
            curves.append(CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [.init(relativeTime: 0, value: 1), .init(relativeTime: tail.duration, value: 0)],
                relativeTime: 0.02
            ))
        }
        play(events: events, curves: curves, label: "撮影時")
    }

    /// 単発の軽い振動(初回設定のボタン・タグ選択・タイプなど)。
    func playTransient(intensity: Float, sharpness: Float) {
        play(events: [Self.transientEvent(intensity: intensity, sharpness: sharpness)], curves: [], label: "単発")
    }

    /// 弱い連続振動を、指定の強さまでゆっくり上げる(初回設定の開幕で絞りが開く時・プロフィール画像の現像)。
    /// sharpnessToを渡すと、鋭さもsharpnessからsharpnessToへ上げる。
    func playRamp(from start: Float, to end: Float, sharpness: Float, sharpnessTo: Float? = nil, duration: TimeInterval) {
        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: 0,
            duration: duration
        )
        var curves = [CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [.init(relativeTime: 0, value: start), .init(relativeTime: duration, value: end)],
            relativeTime: 0
        )]
        if let sharpnessTo {
            curves.append(CHHapticParameterCurve(
                parameterID: .hapticSharpnessControl,
                controlPoints: [.init(relativeTime: 0, value: 0), .init(relativeTime: duration, value: sharpnessTo - sharpness)],
                relativeTime: 0
            ))
        }
        play(events: [event], curves: curves, label: "上昇")
    }

    /// 起動アニメーション(morning):t=150〜1350msにContinuousでじわっと強く(0.08→0.45、鋭さ0.2)
    /// → t=1350ms(光の球ができる瞬間)にTransientで弱く1回(0.5、鋭さ0.4)。
    /// speed は低電力モードの倍速。cancelHold() ですぐ止まる。
    func playLaunchMorning(speed: Double = 1) {
        Haptics.noteRequest()
        guard isEnabled, let engine else { return }
        startEngineIfNeeded()
        let begin = 0.15 / speed, end = 1.35 / speed
        let duration = end - begin
        let continuous = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
            ],
            relativeTime: begin,
            duration: duration
        )
        let curve = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [.init(relativeTime: 0, value: 0.08), .init(relativeTime: duration, value: 0.45)],
            relativeTime: begin
        )
        do {
            let pattern = try CHHapticPattern(
                events: [continuous, Self.transientEvent(intensity: 0.5, sharpness: 0.4, at: end)],
                parameterCurves: [curve]
            )
            let player = try engine.makeAdvancedPlayer(with: pattern)
            holdPlayer = player
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            print("[ExposureHaptics] 起動の振動を再生できませんでした: \(error)")
        }
    }

    /// ロック中の操作:やわらかく2回(強さ0.4・鋭さ0.2、間90ms)
    func playSoftDouble() {
        play(events: [
            Self.transientEvent(intensity: 0.4, sharpness: 0.2),
            Self.transientEvent(intensity: 0.4, sharpness: 0.2, at: 0.09),
        ], curves: [], label: "ロック")
    }

    /// 灯をともす:soft 0.45 → 50ms後 → medium 0.7(LampRules.placeHaptic)
    func playLampPlace() {
        play(events: LampRules.placeHaptic.map { Self.transientEvent(intensity: $0.intensity, sharpness: $0.sharpness, at: $0.at) }, curves: [], label: "灯")
    }

    /// 灯を取り消す:light 1回
    func playLampCancel() {
        play(events: LampRules.cancelHaptic.map { Self.transientEvent(intensity: $0.intensity, sharpness: $0.sharpness, at: $0.at) }, curves: [], label: "灯を消す")
    }

    /// Home v5 の触覚(HomeHapticPattern の「鳴らす長さ・あき」のならび)。単発のつなぎで鳴らす。
    func playPattern(_ pattern: [Int], sharpness: Float = 0.4) {
        let events = HomeHapticPattern.pulses(pattern).map {
            Self.transientEvent(intensity: $0.intensity, sharpness: sharpness, at: $0.time)
        }
        guard !events.isEmpty else { return }
        play(events: events, curves: [], label: "Home")
    }

    /// 鼓動1拍:「ドクン(強さ0.55)→ ドク(強さ0.3)」
    func playHeartbeat() {
        play(events: [
            Self.transientEvent(intensity: 0.55, sharpness: 0.25),
            Self.transientEvent(intensity: 0.3, sharpness: 0.2, at: 0.16),
        ], curves: [], label: "鼓動")
    }

    /// 現像の早送り:さらさらと弱く始まり、少し強く → 最後にトンと弱く1回
    func playDevelopRustle(duration: TimeInterval, peak: Float) {
        let grains = max(1, Int(duration / 0.06))
        var events: [CHHapticEvent] = []
        for i in 0..<grains {
            let u = Float(i) / Float(grains)
            events.append(Self.transientEvent(intensity: 0.08 + (peak - 0.08) * u * u, sharpness: 0.7, at: Double(i) * 0.06))
        }
        events.append(Self.transientEvent(intensity: 0.4, sharpness: 0.3, at: duration + 0.05))
        play(events: events, curves: [], label: "早送り")
    }

    private static func transientEvent(intensity: Float, sharpness: Float, at time: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1, intensity * AppHapticsSetting.scale)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: time
        )
    }

    private static func transientEvent(intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1, intensity * AppHapticsSetting.scale)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: 0
        )
    }

    private func play(events: [CHHapticEvent], curves: [CHHapticParameterCurve], label: String) {
        Haptics.noteRequest()   // 段階83:ボタンの 代わりの tick を 足さない
        guard isEnabled, let engine else { return }
        startEngineIfNeeded()
        do {
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            print("[ExposureHaptics] \(label)の振動を再生できませんでした: \(error)")
        }
    }

    private func startEngineIfNeeded() {
        guard let engine, !isEngineRunning else { return }
        do {
            try engine.start()
            isEngineRunning = true
        } catch {
            print("[ExposureHaptics] エンジンを起動できませんでした: \(error)")
        }
    }

    /// 連続振動(長さ=duration)の上に、強さ・鋭さをゆるやかに上げるカーブを重ねる。
    /// 強さ(hapticIntensityControl)はイベント側の強さ1.0への掛け算、鋭さ
    /// (hapticSharpnessControl)はイベント側の鋭さ0への足し算として効く。
    private static func holdPattern(
        duration: TimeInterval,
        intensity: ClosedRange<Float>,
        sharpness: ClosedRange<Float>
    ) throws -> CHHapticPattern {
        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.0),
            ],
            relativeTime: 0,
            duration: duration
        )
        let steps = Tuning.curveSteps
        func points(_ range: ClosedRange<Float>) -> [CHHapticParameterCurve.ControlPoint] {
            (0...steps).map { index in
                let t = Float(index) / Float(steps)
                // ease-in-out(sin)で、急に強くならずゆるやかに上がる。
                let eased = (1 - cos(t * .pi)) / 2
                let value = range.lowerBound + (range.upperBound - range.lowerBound) * eased
                return .init(relativeTime: duration * TimeInterval(t), value: value)
            }
        }
        let intensityCurve = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl, controlPoints: points(intensity), relativeTime: 0
        )
        let sharpnessCurve = CHHapticParameterCurve(
            parameterID: .hapticSharpnessControl, controlPoints: points(sharpness), relativeTime: 0
        )
        return try CHHapticPattern(events: [event], parameterCurves: [intensityCurve, sharpnessCurve])
    }
}

// MARK: - アプリ全体の触覚の ON/OFF

/// 設定の「触覚」。OFF のときは、撮る・ひらく・えらぶ も含めて、アプリ全体で鳴らさない。
/// 設定の「バイブ」:つよめ(標準)/ ふつう / オフ。
/// 古い「触覚 ON/OFF」(hapticsEnabled)とも同じ値を書き、古い読み手(ExposureHaptics など)も止まるようにする。
enum AppHapticsSetting {
    enum Level: String, CaseIterable, Identifiable {
        case strong, normal, off
        var id: String { rawValue }
        var title: String {
            switch self {
            case .strong: return String(localized: "しっかり")
            case .normal: return String(localized: "ひかえめ")
            case .off: return String(localized: "オフ")
            }
        }
        /// 強さの倍率
        var scale: Float {
            switch self {
            case .strong: return 1
            case .normal: return 0.65     // v100:ひかえめ = さわる 段を 鳴らさない(Haptics.play の 中)
            case .off: return 0
            }
        }
    }

    static let levelDefaultsKey = "hapticsLevel"

    /// 設定の 振動スイッチ(オン・オフ)を 押した あとの 段。オンは いつも「しっかり」に もどす(F-G-09)。
    static func levelAfterSwitch(on: Bool) -> Level { on ? .strong : .off }

    static var level: Level {
        get {
            if let raw = UserDefaults.standard.string(forKey: levelDefaultsKey), let level = Level(rawValue: raw) { return level }
            // 古い設定で OFF にしていた人は、オフのまま
            let oldOn = UserDefaults.standard.object(forKey: ExposureHaptics.enabledDefaultsKey) as? Bool ?? true
            return oldOn ? .strong : .off
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: levelDefaultsKey)
            UserDefaults.standard.set(newValue != .off, forKey: ExposureHaptics.enabledDefaultsKey)
        }
    }

    static var scale: Float { level.scale }

    static var isEnabled: Bool {
        get { level != .off }
        set { level = newValue ? .strong : .off }
    }
}

// MARK: - Haptics(v14:アプリ全体の触覚の辞書)

/// 画面側は名前だけ呼ぶ(`Haptics.play(.pop)`)。強さ・間隔は Tuning にまとめる(あとで調整する)。
/// 設定の「触覚」が OFF なら全部止める。CoreHaptics が使えない端末は、UIKit の Generator に自動で落とす。
@MainActor
enum Haptics {
    enum Kind: String, CaseIterable, Sendable {
        /// カリッ(つまみの1時間・ふる途中・タブ・リール・ページめくり)0.45 / 0.9
        case tick
        /// v54:コツッ(えらぶ・きりかえ・タブ)11ms・強さ0.50・鋭さ0.7。HAPTICS.md の `sel`。
        case sel
        /// コツッ(やくそくを1枚めくる)0.6 / 0.75
        case detent
        /// ポンッ(チェキ・顔・つまむ・カードが出た)0.75 / 0.45
        case pop
        /// カチッ(「撮る」・21:00 をこえる・Mondo へ)0.8 / 0.65
        case click
        /// ドンッ(9:00 をこえる・タグ3つ目・月が変わる)1.0 / 0.25
        case thud
        /// ふわっ(はなした・もどる)0.35 / 0.3
        case soft
        /// トトッ(まだできないこと)0.6 × 2・0.07秒あけて
        case double
        /// どくん…(つつく・24:00 消灯)0.9 → 0.6
        case heart
        /// バンッ…(写真がひらく・つよく つつく)1.0 → 0 を 0.3秒で
        case burst
        /// ぐらぐら(小刻みに)
        case rumble
        /// パシャ(重 → 軽 → 余韻:0 / 40 / 80ms)
        case shutter
        /// ぽぽんっ(BUMP!・招待OK)0.6, 0.6, 1.0
        case success
        /// トン(チェキが物干しにとまる)0.85 / 0.3
        case land
        /// カタカタ(上映のはじまり)0.45 / 0.85、4回・46ms ごと
        case projector
        /// カタカタ(v34:現像の瞬間・チェキが排出口から出てくる)6回、途中で一度 間をあける
        case rattle
        /// ブッ(タグ4つ目・13人目)
        case warn
        /// v54:ブルブル(短く)120ms・強さ0.75。HAPTICS.md の `buzz`。
        case buzz
        /// v54:ブイッ(上がるカーブ)40-20-320ms・強さ1.0。HAPTICS.md の `vui`。
        case vui
        // v100:新しい 5つ(spec/HAPTICS.md の 20種類)
        /// カリッ(きざみ)0.22 / 0.9
        case notch
        /// コン(はじに 当たる)0.45 / 0.1
        case edge
        /// ググッ(のびる)0.3 / 0.2
        case stretch
        /// コツコツ(かぎの 場所)0.4 / 0.8 を 0ms と 70ms
        case knock
        /// ラ・タッ・グ(Lattag の サイン)
        case sig

        // F-Z-08:LTHaptics と 画面に だけ あった 形を、今の 強さ・形の まま ここへ 移した。
        // 鳴らす 入口は Haptics.play の 1つ(設定・倍率・40ms の 間引き・録画中と うしろの ミュートを 通る)。
        /// 9:00:ふわ×3(0.12秒おき)→ 0.8秒 ふくらんで 消える
        case nineAM
        /// シートが 出る / しまう:light 0.45
        case sheet
        /// 長押しで 写真だけに した:soft 0.5
        case peek
        /// #で 返した:light 0.7
        case react
        /// 見ている 間に 友だちが のせた:soft 0.5
        case friendPosted
        /// Trip の 発券:0.35 / 0.9 を 0.065秒おきに 12回
        case printTicket
        /// 半券が ちぎれる:rigid 0.9 + 0.12秒の 続く 振動
        case tear
        /// 現像中の 写真を 見た:1.2秒 ふくらんで 消える
        case developingPeek
        /// ピンした:rigid 0.8(ほかの 意味には 使わない)
        case pinned
        /// Trip の 山の 長押しで 全部 出た:rigid 0.5
        case peekPile
        /// プロフィールの 写真を 変えて 保存:soft 0.45
        case chekiSoak
        /// チェキに 現像できた:rigid 0.5
        case chekiDone
        /// はじめる:heavy + 0.35秒の 続く 振動
        case enter
        /// レンズを 押した:soft(LensChargeSpec.pressIntensity)
        case lensPress
        /// レンズの 長押しが できた:rigid → 0.08秒 あと success
        case lensDone
        /// 24時間ダイヤルの 1時間(強さは 呼ぶ 側が intensity で 渡す)
        case hour
        /// 絞りの 1/5段(強さ・鋭さは 呼ぶ 側が 渡す)
        case iris
        /// 撮る ボタン(ShotButtonV158)を 押しきった:rigid 1.0 → 0.07秒 あと light 0.6
        case shotFire
        /// v169［撮って招待］を 押した 瞬間:medium(v169 の 強さの まま)
        case invitePress
        /// S118J こすって 現像:指が 24pt 動く ごとの 粒(ザラッ)0.25 / 1.0。下の 続く 振動は LTHaptics.swift の RubTexture
        case rubGrain
        /// LTHaptics の 成功(のせた ・ 申請した ・ 承認した ・ ひらいた):今の まま システムの 成功の 振動。
        /// CHHaptic の success に そろえるのは 手ごたえが 変わるので 質問18 の あと
        case notifySuccess
        /// LTHaptics の できない:今の まま システムの warning の 振動(同じく 質問18 の あと)
        case notifyWarning
        /// Home の 今日 / きのう の 切りかえ:rigid → 0.04秒 あと soft(前の UIKit の 形の まま)
        case homeSwitch
        /// S118L:Sync(友だちと 同じ ころに 撮って いた):2つの どくんが そろって 1つに 重なる
        case sync
        /// F-Z-08:前に 生の UIKit で 鳴らして いた 所。質問18 まで 同じ 形 ・ 同じ 強さで 鳴らす
        /// (強さは 呼ぶ 側が intensity で 渡す。設定の 倍率は かけない ・ さわる 段に 入れない)
        case oldLight, oldMedium, oldHeavy, oldRigid, oldSoft, oldSelection
        /// 前の システムの error の 振動(古い Home の「撮れない」)
        case oldError

        /// さわる 段(「ひかえめ」では 鳴らさない)
        var isTouchTier: Bool {
            switch self { case .tick, .soft, .notch, .edge, .stretch, .knock: return true; default: return false }
        }

        /// F-Z-08(質問18 まで):前の 形を そのまま 鳴らす 種類。設定の「ひかえめ」の 倍率を 全体には かけない
        /// (前から 倍率が かかって いた 部分 だけ、playMoved の 中で かける)
        var keepsOldStrength: Bool {
            switch self {
            case .nineAM, .printTicket, .tear, .developingPeek, .enter, .shotFire, .invitePress, .notifySuccess, .notifyWarning,
                 .homeSwitch, .oldLight, .oldMedium, .oldHeavy, .oldRigid, .oldSoft, .oldSelection, .oldError: return true
            default: return false
            }
        }
    }

    /// 強さ・間隔の定数(実機で調整する)
    enum Tuning {
        typealias Beat = (time: TimeInterval, intensity: Float, sharpness: Float)
        /// 最短の間(秒)。これより早い2回目は鳴らさない
        static let gaps: [Kind: TimeInterval] = [.land: 0.1, .projector: 0.2, .tick: 0.055, .sel: 0.08, .detent: 0.08, .pop: 0.09, .click: 0.1, .thud: 0.12, .soft: 0.08, .double: 0.2, .heart: 0.15, .burst: 0.25, .success: 0.25, .warn: 0.25, .buzz: 0.2, .vui: 0.4, .notch: 0.055, .edge: 0.1, .stretch: 0.05, .knock: 0.12, .sig: 0.4, .notifySuccess: 0.25, .notifyWarning: 0.25, .rubGrain: 0.045]
        /// スクロールで鳴らす tick の最短の間
        static let scrollGap: TimeInterval = 0.07
        /// 長押し中の heart の間隔:520ms → 190ms
        static let heartIntervalRange: ClosedRange<TimeInterval> = 0.19...0.52

        /// v17 の表(強さ / するどさ)
        static func beats(_ kind: Kind) -> [Beat] {
            switch kind {
            case .tick: return [(0, 0.35, 0.6)]
            case .sel: return [(0, 0.50, 0.7)]
            case .detent: return [(0, 0.6, 0.75)]
            case .pop: return [(0, 0.70, 0.35)]
            case .click: return [(0, 0.65, 0.9)]
            case .thud: return [(0, 1.0, 0.3)]
            case .soft: return [(0, 0.30, 0.2)]
            case .double: return [(0, 0.6, 0.5), (0.07, 0.6, 0.5)]
            case .heart: return [(0, 0.9, 0.35), (0.1, 0.55, 0.25)]
            case .burst: return [(0, 1.0, 0.6), (0.06, 0.75, 0.5), (0.13, 0.5, 0.4), (0.2, 0.28, 0.3), (0.3, 0.08, 0.2)]
            // HAPTICS.md:continuous 1.0 を 0.2秒 + transient を 35ms 毎に 6回(連続の ふるえを 近似)
            case .rumble: return [(0, 1.0, 0.6), (0.035, 1.0, 0.6), (0.07, 1.0, 0.6), (0.105, 1.0, 0.6), (0.14, 1.0, 0.6), (0.175, 1.0, 0.6)]
            // 撮れた瞬間:1.0 / 0.9 → 0.7 / 0.5(0.07秒あけて)
            case .shutter: return [(0, 1.0, 0.9), (0.07, 0.7, 0.5)]
            case .land: return [(0, 0.85, 0.4)]
            case .projector: return [(0, 0.45, 0.85), (0.046, 0.45, 0.85), (0.092, 0.45, 0.85), (0.138, 0.45, 0.85)]
            case .rattle: return [(0, 0.5, 0.85), (0.16, 0.4, 0.8), (0.34, 0.5, 0.85), (0.95, 0.4, 0.8), (1.1, 0.5, 0.85), (1.25, 0.42, 0.8)]
            // HAPTICS.md:0.9 を 0 / 80 / 160ms(最後だけ 少し 長く)
            case .success: return [(0, 0.9, 0.5), (0.08, 0.9, 0.5), (0.16, 0.9, 0.6)]
            case .warn: return [(0, 0.8, 0.55), (0.09, 0.8, 0.55)]
            // v54:ブルブル(短く)0〜80ms・40ms毎(continuous 0.75 を 0.12秒ぶんの 近似)
            case .buzz: return [(0, 0.75, 0.6), (0.04, 0.75, 0.6), (0.08, 0.75, 0.6)]
            // v54:ブイッ(上がるカーブ)0〜300ms・60ms毎、強さが だんだん 上がる
            case .notch: return [(0, 0.22, 0.9)]
            case .edge: return [(0, 0.45, 0.1)]
            case .stretch: return [(0, 0.3, 0.2)]
            case .knock: return [(0, 0.4, 0.8), (0.07, 0.4, 0.8)]
            case .sig: return [(0, 0.7, 0.35), (0.11, 0.5, 0.8), (0.18, 0.8, 0.3)]
            case .vui: return [(0, 0.3, 0.5), (0.06, 0.45, 0.55), (0.12, 0.6, 0.6), (0.18, 0.75, 0.65), (0.24, 0.9, 0.7), (0.3, 1.0, 0.75)]
            // F-Z-08:LTHaptics から 移した CHHaptic の 粒(続く 振動と UIImpact の 形は `playMoved` の 中)
            case .nineAM: return [(0, 0.5, 0.2), (0.12, 0.5, 0.2), (0.24, 0.5, 0.2)]
            case .sync: return [(0, 0.7, 0.4), (0.18, 0.7, 0.4), (0.42, 0.8, 0.45), (0.51, 0.8, 0.45), (0.75, 1.0, 0.6)]       // S118L:どくん どくん → 近づく → 1つ
            case .hour: return [(0, 1.0, 0.55)]
            case .iris: return [(0, 1.0, 0.6)]
            case .rubGrain: return [(0, 0.25, 1.0)]
            case .printTicket, .sheet, .peek, .react, .friendPosted, .tear, .developingPeek, .pinned, .peekPile,
                 .chekiSoak, .chekiDone, .enter, .lensPress, .lensDone, .shotFire, .invitePress, .notifySuccess, .notifyWarning,
                 .homeSwitch, .oldLight, .oldMedium, .oldHeavy, .oldRigid, .oldSoft, .oldSelection, .oldError: return []
            }
        }

        /// 長押しでためる(連続):強さ 0.15 → 1.0 / するどさ 0.3 → 0.8
        static let rampIntensity: ClosedRange<Float> = 0.15...1.0
        static let rampSharpness: ClosedRange<Float> = 0.3...0.8
    }

    static var isEnabled: Bool { AppHapticsSetting.isEnabled }

    private static var last: [Kind: Date] = [:]
    private static let selection = UISelectionFeedbackGenerator()
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notify = UINotificationFeedbackGenerator()
    private static let supportsCore = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private static var engine: CHHapticEngine?

    /// 操作の直前に呼ぶ(最初の1回が遅れないように)
    static func prepare(_ kind: Kind? = nil) {
        guard isEnabled else { return }
        startEngine()
        if !supportsCore { selection.prepare(); light.prepare(); softGen.prepare(); rigid.prepare() }
    }

    /// 鳴らす。gap を渡すと、その間隔で間引く(省略時は Tuning.gaps)。intensity は表の強さへの倍率
    /// v100:動画の 録画中は 鳴らさない(マイクに 振動の 音が 入る)。撮影の 流れが 立てる
    static var isMuted = false
    /// v100:全体で 40ms に 1回 まで
    static let globalGap: TimeInterval = 0.04
    private static var lastAny = Date.distantPast
    /// 直前に 実際に 鳴らした もの(テスト用)
    private(set) static var playedLog: [Kind] = []
    static var recordsPlays = false

    /// 段階83:ボタンの「action が 何も 鳴らさなかった 時 だけ tick」(LTPressRules.fire)の ための 数。
    /// play ・ pulse ・ 外の パターン(長押しの ramp ・ ひらく AHAP)が 呼ばれる たびに 1 ふえる
    /// (設定 オフ ・ 間引き ・ 録画中で 実際には 鳴らなかった 時も ふえる = 意味の ある 振動を 呼んだ ボタンには tick を 足さない)
    private(set) static var requestSerial = 0
    /// Haptics.play を 通らない 振動(CHHaptic の パターンを 直に 鳴らす 所)が 呼ぶ
    static func noteRequest() { requestSerial &+= 1 }
    /// 直前に 鳴らしたのが ボタンの 代わりの tick(fallback)か。そうなら つぎの 意味の ある 振動を 40ms の 間引きで 消さない
    private static var lastAnyWasFallback = false

    /// F-Z-08:アプリの 振動は ぜんぶ ここから(LTHaptics は 名前の 付けかえ だけ)。sharpness を 渡すと 粒の 鋭さを 上書き(絞りの 1/5段)
    /// fallback = 段階83 の ボタンの 代わりの tick(LTPressRules.fire だけが true に する)。
    /// 40ms の 間引きは 同じ だが、fallback の あと すぐ 来た 意味の ある 振動(onChange ・ 出た 画面の onAppear)は 消さない
    static func play(_ kind: Kind, gap: TimeInterval? = nil, intensity: Float = 1, sharpness: Float? = nil, fallback isFallback: Bool = false) {
        requestSerial &+= 1
        guard isEnabled, !isMuted else { return }
        // アプリが うしろに いる 時は 鳴らさない(テストでは 判定しない)
        if !recordsPlays, UIApplication.shared.applicationState == .background { return }
        if kind.isTouchTier, AppHapticsSetting.level == .normal { return }
        let now = Date()
        if now.timeIntervalSince(lastAny) < globalGap, isFallback || !lastAnyWasFallback { return }
        if let gap = gap ?? Tuning.gaps[kind], let previous = last[kind], now.timeIntervalSince(previous) < gap { return }
        last[kind] = now
        lastAny = now
        lastAnyWasFallback = isFallback
        if recordsPlays { playedLog.append(kind); return }
        let scale = strength(kind, intensity: intensity, level: AppHapticsSetting.level)
        if playMoved(kind, scale: scale) { return }
        var beats = Tuning.beats(kind)
        if let sharpness { beats = beats.map { (time: $0.time, intensity: $0.intensity, sharpness: sharpness) } }
        if playCore(beats, scale: scale) { return }
        fallback(kind, scale: scale)
    }

    /// 鳴らす 強さ。前の 形を そのまま 鳴らす 種類(keepsOldStrength)は 設定の 倍率を かけない(質問18 まで)
    static func strength(_ kind: Kind, intensity: Float, level: AppHapticsSetting.Level) -> Float {
        kind.keepsOldStrength ? intensity : intensity * level.scale
    }

    /// 1回だけの 短い脈(強さ・鋭さを 指定)。動画の 録画中の 脈・「ピッ」に 使う
    static func pulse(intensity: Float, sharpness: Float) {
        requestSerial &+= 1
        guard isEnabled else { return }
        let scale = AppHapticsSetting.scale
        if playCore([(0, intensity, sharpness)], scale: scale) { return }
        let k = CGFloat(min(1, intensity * scale))
        if sharpness >= 0.7 { rigid.impactOccurred(intensity: k); rigid.prepare() } else { softGen.impactOccurred(intensity: k); softGen.prepare() }
    }

    /// 長押しの強さ(0〜1)から、つぎの heart までの間隔(520ms → 190ms)
    nonisolated static func heartInterval(progress: Double) -> TimeInterval {
        let p = min(1, max(0, progress))
        return Tuning.heartIntervalRange.upperBound - (Tuning.heartIntervalRange.upperBound - Tuning.heartIntervalRange.lowerBound) * p
    }

    /// 間引きの記録を消す(テスト用)
    static func resetForTesting() { last = [:]; lastAny = .distantPast; lastAnyWasFallback = false; playedLog = [] }

    static func sharedEngine() -> CHHapticEngine? {
        startEngine()
        return engine
    }

    private static func startEngine() {
        guard supportsCore, engine == nil else { return }
        do {
            let made = try CHHapticEngine()
            made.isAutoShutdownEnabled = true
            made.resetHandler = { Task { @MainActor in try? Haptics.engine?.start() } }
            try made.start()
            engine = made
        } catch {
            engine = nil
        }
    }

    /// CoreHaptics で鳴らす。鳴らせたら true
    private static func playCore(_ beats: [Tuning.Beat], scale: Float) -> Bool {
        startEngine()
        guard let engine else { return false }
        let events = beats.map { beat in
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1, beat.intensity * scale)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: beat.sharpness),
            ], relativeTime: beat.time)
        }
        guard let pattern = try? CHHapticPattern(events: events, parameters: []),
              let player = try? engine.makePlayer(with: pattern) else { return false }
        try? engine.start()
        return (try? player.start(atTime: CHHapticTimeImmediate)) != nil
    }

    /// CoreHaptics が使えないとき:UIKit の Generator で近いものを
    private static func fallback(_ kind: Kind, scale: Float) {
        let k = CGFloat(scale)
        switch kind {
        case .tick, .detent, .notch, .rubGrain: selection.selectionChanged(); selection.prepare()
        case .edge: rigid.impactOccurred(intensity: k * 0.6); rigid.prepare()
        case .stretch: light.impactOccurred(intensity: k * 0.6); light.prepare()
        case .knock:
            light.impactOccurred(intensity: k)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { light.impactOccurred(intensity: k) }
        case .pop, .sel: light.impactOccurred(intensity: k); light.prepare()
        case .click: medium.impactOccurred(intensity: k); medium.prepare()
        case .thud: rigid.impactOccurred(intensity: k); rigid.prepare()
        case .soft: softGen.impactOccurred(intensity: k); softGen.prepare()
        case .success: notify.notificationOccurred(.success); notify.prepare()
        case .warn: notify.notificationOccurred(.warning); notify.prepare()
        default:
            for beat in Tuning.beats(kind) {
                let value = CGFloat(min(1, beat.intensity * scale))
                if beat.time == 0 { heavy.impactOccurred(intensity: value) }
                else { DispatchQueue.main.asyncAfter(deadline: .now() + beat.time) { heavy.impactOccurred(intensity: value) } }
            }
        }
    }

    // MARK: F-Z-08 LTHaptics と 生の UIKit から 移した 形(形 ・ 強さは 前の まま。前に 倍率が なかった 所は 倍率なし)

    /// 移した 形を 鳴らす。ここで 扱った 時は true
    private static func playMoved(_ kind: Kind, scale: Float) -> Bool {
        switch kind {
        case .nineAM:
            playPattern(scale: scale) { k in
                var events = Tuning.beats(.nineAM).map { transient($0.intensity * k, sharpness: $0.sharpness, at: $0.time) }
                events.append(continuous(duration: 0.8, intensity: k, sharpness: 0.15, at: 0.42))
                let swell = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
                    .init(relativeTime: 0.42, value: 0.2), .init(relativeTime: 0.90, value: 0.7), .init(relativeTime: 1.22, value: 0),
                ], relativeTime: 0)
                return try CHHapticPattern(events: events, parameterCurves: [swell])
            }
        case .sheet: impact(light, 0.45, scale)
        case .peek, .friendPosted: impact(softGen, 0.5, scale)
        case .react: impact(light, 0.7, scale)
        case .tear:
            impact(rigid, 0.9, AppHapticsSetting.scale)   // 前から ここだけ 倍率つき
            playPattern(scale: scale) { k in try CHHapticPattern(events: [continuous(duration: 0.12, intensity: 0.6 * k, sharpness: 1.0, at: 0.02)], parameters: []) }
        case .developingPeek:
            playPattern(scale: scale) { k in
                try CHHapticPattern(events: [continuous(duration: 1.2, intensity: k, sharpness: 0.1, at: 0)], parameterCurves: [
                    CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
                        .init(relativeTime: 0, value: 0.1), .init(relativeTime: 0.6, value: 0.4), .init(relativeTime: 1.2, value: 0),
                    ], relativeTime: 0)])
            }
        case .pinned: impact(rigid, 0.8, scale)
        case .peekPile, .chekiDone: impact(rigid, 0.5, scale)
        case .chekiSoak: impact(softGen, 0.45, scale)
        case .enter:
            impact(heavy, 1, AppHapticsSetting.scale)   // 前から ここだけ 倍率つき
            playPattern(scale: scale) { k in try CHHapticPattern(events: [continuous(duration: 0.35, intensity: k, sharpness: 0.2, at: 0.05)], parameters: []) }
        case .lensPress: impact(softGen, Float(LensChargeSpec.pressIntensity), scale)
        case .lensDone:
            impact(rigid, 1, scale)
            DispatchQueue.main.asyncAfter(deadline: .now() + LensChargeSpec.doneGap) { notify.notificationOccurred(.success); notify.prepare() }
        case .shotFire:
            impact(rigid, 1, scale)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { impact(light, 0.6, scale) }
        case .invitePress: impact(medium, 1, scale)
        case .printTicket:
            playPattern(scale: scale) { k in try CHHapticPattern(events: (0..<12).map { i in transient(0.35 * k, sharpness: 0.9, at: Double(i) * 0.065) }, parameters: []) }
        case .notifySuccess: notify.notificationOccurred(.success); notify.prepare()
        case .notifyWarning: notify.notificationOccurred(.warning); notify.prepare()
        case .homeSwitch:
            impact(rigid, 1, scale)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { impact(softGen, 1, scale) }
        case .oldLight: impact(light, 1, scale)
        case .oldMedium: impact(medium, 1, scale)
        case .oldHeavy: impact(heavy, 1, scale)
        case .oldRigid: impact(rigid, 1, scale)
        case .oldSoft: impact(softGen, 1, scale)
        case .oldSelection: selection.selectionChanged(); selection.prepare()
        case .oldError: notify.notificationOccurred(.error); notify.prepare()
        default: return false
        }
        return true
    }

    private static func impact(_ generator: UIImpactFeedbackGenerator, _ intensity: Float, _ scale: Float) {
        generator.impactOccurred(intensity: CGFloat(min(1, intensity * scale)))
        generator.prepare()
    }

    /// 続く 振動 つきの パターン。make には 倍率(1 を こえない)を 渡し、強さに かける。倍率 0 は 鳴らさない
    private static func playPattern(scale: Float, _ make: (Float) throws -> CHHapticPattern) {
        guard scale > 0, let engine = sharedEngine(), let pattern = try? make(min(1, scale)) else { return }
        try? engine.start()
        if let player = try? engine.makePlayer(with: pattern) { try? player.start(atTime: CHHapticTimeImmediate) }
    }

    private static func transient(_ intensity: Float, sharpness: Float, at t: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: t)
    }

    private static func continuous(duration: TimeInterval, intensity: Float, sharpness: Float, at t: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: t, duration: duration)
    }
}

/// 長押しでためるあいだの、連続した振動(ramp)。level(0〜1)に合わせて強さ・するどさが上がる。
/// CoreHaptics が使えない端末では、間をつめながら UIKit の Generator を鳴らす。
@MainActor
final class HapticRamp {
    private var player: CHHapticAdvancedPatternPlayer?
    private var fallbackTimer: Timer?
    private var level: Float = 0
    private let generator = UIImpactFeedbackGenerator(style: .medium)

    nonisolated init() {}

    var isRunning: Bool { player != nil || fallbackTimer != nil }

    func start() {
        stop()
        Haptics.noteRequest()   // 段階83:ボタンの 代わりの tick を 足さない
        guard Haptics.isEnabled else { return }
        level = 0
        if let engine = Haptics.sharedEngine() {
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5),
            ], relativeTime: 0, duration: 30)
            if let pattern = try? CHHapticPattern(events: [event], parameters: []),
               let made = try? engine.makeAdvancedPlayer(with: pattern) {
                try? engine.start()
                if (try? made.start(atTime: CHHapticTimeImmediate)) != nil {
                    player = made
                    update(0)
                    return
                }
            }
        }
        generator.prepare()
        scheduleFallback()
    }

    /// 0〜1
    func update(_ value: Double) {
        level = Float(min(1, max(0, value)))
        guard let player else { return }
        let i = Haptics.Tuning.rampIntensity, s = Haptics.Tuning.rampSharpness
        let intensity = (i.lowerBound + (i.upperBound - i.lowerBound) * level) * AppHapticsSetting.scale
        let sharpness = s.lowerBound + (s.upperBound - s.lowerBound) * level
        try? player.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: intensity, relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: sharpness, relativeTime: 0),
        ], atTime: CHHapticTimeImmediate)
    }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
    }

    private func scheduleFallback() {
        let interval = 0.2 - 0.13 * Double(level)
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.fallbackTimer != nil else { return }
                let i = Haptics.Tuning.rampIntensity
                self.generator.impactOccurred(intensity: CGFloat((i.lowerBound + (i.upperBound - i.lowerBound) * self.level) * AppHapticsSetting.scale))
                self.scheduleFallback()
            }
        }
    }
}
