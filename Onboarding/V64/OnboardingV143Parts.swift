import SwiftUI

// v143 Phase 6:はじめての設定の 最後。見本 09〜12。
// 長押しで、あしたへ(S114:# の シャッターに ライムが たまり、大きな 時計が いま → 9:00 へ ・ OBShutterGoS114。決まりは この OBDialRulesV143)。
// 長押しで いま → あしたの 9:00 まで 2.4秒で 回る(はじめと 終わりが ゆっくり)。1時間ごとに カチ(だんだん 強く)。
// 9:00 の 手前(進み 55%)から プリントが 小さく ふるえる。途中で はなすと 巻きもどる(0.48秒)。
// 9:00 で 止まる → 9:00 の 振動 → 少し 間を おいて 白く 光って「ブイッ」(段階75:「おはよう、〇〇」は 消した)→ 黒に 白い 大きな「Lattag」と 最初の 1枚への 1行(2.4秒)
// → # の レンズが 奥から 来て ガラスが すけ(カチッ)、レンズの 穴を ぬけて Home へ(1.48秒 ・ トン)。視差効果を減らす では 0.45秒の フェード。
// F-A-13:1行は「きょう1枚撮ると、あしたの9:00にひらく」(0:00〜9:00 は Home の 帯と 同じ「9:00から撮れる」)。自動で カメラは ひらかない。
// VoiceOver では「あしたへ進む」の アクションで 長押し なしに 進める。「視差効果を減らす」の 時は 光らせない。

enum OBDialRulesV143 {
    static let holdSeconds = 2.4
    static let rewindSeconds = 0.48
    static let shakeStart = 0.55

    /// はじめと 終わりが ゆっくり(smoothstep)
    static func ease(_ p: Double) -> Double { let x = max(0, min(1, p)); return x * x * (3 - 2 * x) }

    /// いまの 時刻から あしたの 9:00 まで 何時間か(1〜24)
    static func hoursToNine(from now: Date, calendar: Calendar = .current) -> Int {
        let h = calendar.component(.hour, from: now)
        let diff = (9 - h + 24) % 24
        return diff == 0 ? 24 : diff
    }

    /// 1時間 = 15°(24時間で 1周)
    static let degreesPerHour = 15.0
    /// i 番目の 目盛りの 角度(上が 0°・右回り)
    static func tickAngle(_ i: Int) -> Double { Double(i) * degreesPerHour }
    /// 進み p で 文字盤 全体が 回る 角度(いま → あしたの 9:00 へ 左回り)
    static func dialAngle(progress p: Double, total: Int) -> Double { -ease(p) * Double(total) * degreesPerHour }
    /// F-A-18(段階19):数字を いつも 上向きに する 打ち消しの 角度(目盛りの 角度 + 文字盤の 角度 を 0 に もどす)
    static func uprightLabelAngle(index i: Int, dialAngle: Double) -> Double { -(tickAngle(i) + dialAngle) }

    /// 進み p(0〜1)で 何時間 すすんだか
    static func hoursPassed(progress p: Double, total: Int) -> Int { Int(floor(ease(p) * Double(total) + 1e-9)) }

    /// 1コマで 鳴らす もの
    enum Beat: Equatable { case quiet, hour(Int), nineAM }

    /// さいごの コマ(p >= 1)は 9:00 だけ。1時間の カチと 同じ コマで 鳴らすと 40ms の 間引きで 9:00 が 消える
    static func beat(progress p: Double, total: Int, lastHour: Int) -> Beat {
        if p >= 1 { return .nineAM }
        let h = hoursPassed(progress: p, total: total)
        return h != lastHour ? .hour(h) : .quiet
    }

    static func play(_ beat: Beat, progress p: Double) {
        switch beat {
        case .quiet: break
        case .hour: LTHaptics.hourTick(progress: ease(p))     // 1時間ごとの カチ(だんだん 強く)
        case .nineAM: LTHaptics.play(.nineAM)
        }
    }
}

/// 9:00 で 止まった あと:少し 間(黒)→ 白く 光る → 黒に 白い「Lattag」→ # の レンズを ぬけて Home(`OBEnterRulesV143`)
struct OBMorningV143: View {
    var name: String
    var start = Date()
    var onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fired = Set<Int>()

    /// 段階75:「おはよう、〇〇」を 消した。hello は 9:00 で 止まって から 光る まで の 黒い 間
    static let hello = 0.4, flash = 0.3, wordmark = 2.4
    /// レンズへ 入る 時刻(「Lattag」の 終わり)
    static var enterAt: Double { hello + wordmark }

    var body: some View {
        PausableTimeline(minimumInterval: nil, stopsForReduceMotion: false) { ctx in
            let t = OBEnterRulesV143.debugTime(ctx.date.timeIntervalSince(start), enterAt: Self.enterAt)
            let hello = t < Self.hello
            let flashK: Double = reduceMotion ? 0 : (t >= Self.hello && t < Self.hello + Self.flash ? 1 - (t - Self.hello) / Self.flash : (t >= Self.hello ? 0 : 0))
            let u = t - Self.enterAt          // レンズへ 入る 演出の 時間(負 = まだ)
            let R = OBEnterRulesV143.self
            ZStack {
                Color.black.opacity(u < 0 || reduceMotion ? 1 : R.baseBlackOpacity(u)).ignoresSafeArea()
                if u >= 0 && !reduceMotion { OBLensGateV143(u: u) }
                if !hello {
                    VStack(spacing: 20) {
                        Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(width: 230).foregroundStyle(.white)
                            .opacity(min(1, (t - Self.hello) / 0.25)).accessibilityLabel("Lattag")
                        // S116C:サインインの 合言葉で しめる(はじまりと 終わりを そろえる)
                        OBFirstTakeS116(k: 0.7)
                            .padding(.top, -6)
                            .opacity(min(1, max(0, (t - Self.hello - 0.2) / 0.3)))
                        Text(OnboardingFinishRulesV170.line(now: start)).font(LTFont.ui(15, weight: .bold)).foregroundStyle(LTColor.ink2)
                            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).padding(.horizontal, 24)
                            .opacity(min(1, max(0, (t - Self.hello - 0.35) / 0.3)))
                    }
                    // 手前へ ぬける(大きく なって 消える)。視差効果を減らす では 大きさは 変えない
                    .scaleEffect(u < 0 || reduceMotion ? 1 : R.wordScale(u))
                    .opacity(u < 0 || reduceMotion ? 1 : R.wordOpacity(u))
                }
                Color.white.opacity(flashK).ignoresSafeArea().allowsHitTesting(false)
            }
            .opacity(u < 0 ? 1 : R.overlayOpacity(u, reduceMotion: reduceMotion))
            .onChange(of: Int(t * 60)) { _, _ in tick(t) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(OnboardingFinishRulesV170.line(now: start))
    }

    private func tick(_ t: Double) {
        let u = t - Self.enterAt
        let rt = OnboardingRuntime.shared
        if t >= Self.hello, fired.insert(1).inserted { LTHaptics.play(.enter) }                     // 白く 光る 瞬間に「ブイッ」
        if u >= 0, fired.insert(3).inserted {
            rt.throughLens = true                                   // うしろの 設定の 画面を 消す(まだ 黒で おおって いる)
            if reduceMotion { rt.homeSettled = true }               // 視差効果を減らす:Home は 寄らない(フェード だけ)
        }
        if !reduceMotion {
            if u >= OBEnterRulesV143.clearAt, fired.insert(4).inserted { Haptics.play(.click) }      // ガラスが すける:カチッ(オープニングの まばたきと 同じ)
            if u >= OBEnterRulesV143.homeSettleAt, fired.insert(5).inserted {
                // Home は 1.08 → 1 で 落ち着く(根もとの 状態は 1回だけ 書き、あとは アニメーションに まかせる)
                withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: OBEnterRulesV143.homeSettleDur * OBEnterRulesV143.slow)) { rt.homeSettled = true }
            }
            if u >= OBEnterRulesV143.landAt, fired.insert(6).inserted { Haptics.play(.land) }        // 輪を ぬけた:トン(オープニングの 着地と 同じ)
        }
        if u >= OBEnterRulesV143.doneAt(reduceMotion: reduceMotion), fired.insert(2).inserted { onDone() }
    }
}

/// 「Lattag」の あと:アプリの 印(# の レンズ)が 奥から 来て、ガラスが すけて Home が 見え、レンズの 穴を ぬけて Home へ。
/// 動かすのは 大きさ ・ 透明度 だけ(ぼかし ・ 影 なし)。Home は うしろで 用意 済み(この 間に 読みこみは しない)。
/// u = 「Lattag」の 終わり(`OBMorningV143.enterAt`)から の 秒。
enum OBEnterRulesV143 {
    /// 「Lattag」と 1行が 手前へ ぬける(1 → 1.3 ・ 消える)
    static let wordOut = 0.32
    /// 印が 奥から 来る(0.55 → 1)
    static let iconIn = 0.14, iconDur = 0.40
    /// ガラスが すけて、穴の 向こうに Home(カチッ)
    static let clearAt = 0.56, clearDur = 0.24
    /// 寄って → ぬける。大きさは 指数(見た目の 速さが そろう)で、だんだん 速く
    static let diveStart = 0.45, diveDur = 1.0, diveEase = 1.8
    static let maxScale = 56.0
    /// Home が 1.08 → 1 で 落ち着く
    static let homeFrom: CGFloat = 1.08
    static let homeSettleAt = 0.95, homeSettleDur = 0.8
    /// 輪が 画面の 外へ ぬけた(トン)
    static let landAt = 1.36
    /// のこりを 消す → 完了(Home へ)
    static let fadeStart = 1.36, fadeDur = 0.10
    static let total = 1.48
    /// 視差効果を減らす:大きさは 変えず、フェード だけ
    static let reducedTotal = 0.45
    /// 印の 大きさ(オープニングと 同じ 132)
    static let iconSize: CGFloat = 132
    /// 印を 絵に する 倍率(寄った 時の ふちを なめらかに)
    static let iconRaster: CGFloat = 4

    static func doneAt(reduceMotion: Bool) -> Double { reduceMotion ? reducedTotal : total }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

    static func diveScale(_ u: Double) -> Double {
        let x = clamp((u - diveStart) / diveDur)
        return exp(log(maxScale) * pow(x, diveEase))
    }
    static func iconScale(_ u: Double) -> Double { 0.55 + 0.45 * OPBez(0.2, 0.9, 0.3, 1).at(clamp((u - iconIn) / iconDur)) }
    static func iconOpacity(_ u: Double) -> Double { clamp((u - iconIn) / (iconDur * 0.4)) }
    static func glassOpacity(_ u: Double) -> Double { 1 - OPBez(0.3, 0, 0.3, 1).at(clamp((u - clearAt) / clearDur)) }
    static func wordScale(_ u: Double) -> Double { 1 + 0.3 * OPBez(0.45, 0, 0.75, 0.4).at(clamp(u / wordOut)) }
    static func wordOpacity(_ u: Double) -> Double { 1 - OPBez(0.3, 0, 0.5, 1).at(clamp(u / wordOut)) }
    /// 下の 黒:ガラスが すけ はじめたら 消す(外の 黒は 穴あきの 黒 `OBLensGateV143` が 受けもつ)
    static func baseBlackOpacity(_ u: Double) -> Double { u < clearAt ? 1 : 0 }
    static func overlayOpacity(_ u: Double, reduceMotion: Bool) -> Double {
        if reduceMotion { return 1 - OPBez(0.3, 0, 0.3, 1).at(clamp(u / reducedTotal)) }
        return 1 - clamp((u - fadeStart) / fadeDur)
    }
    /// Home の 大きさ:最後の 演出の 間は 1.08(レンズを ぬけた あと 1 へ)
    static func homeZoom(finishing: Bool, settled: Bool) -> CGFloat { finishing && !settled ? homeFrom : 1 }

    /// DEBUG:`-debugFinaleSlow 8` で レンズを ぬける 所 だけ ゆっくり(見本どり 用)。Release は そのまま
    static func debugTime(_ real: Double, enterAt: Double) -> Double { real < enterAt ? real : enterAt + (real - enterAt) / slow }
    static var slow: Double {
        #if DEBUG
        let v = UserDefaults.standard.double(forKey: "debugFinaleSlow")
        return v >= 1 ? v : 1
        #else
        return 1
        #endif
    }
}

/// 穴の あいた 黒(穴の 外を おおう)と アプリの 印(ガラスは 別の 層で すける)。画面の まんなか 中心に 大きく する
struct OBLensGateV143: View {
    var u: Double

    var body: some View {
        let R = OBEnterRulesV143.self
        let s = R.diveScale(u)
        let icon = R.iconScale(u) * s
        // 黒の 穴は 印の 内側の 輪(半径 100 / 1024)まで。ガラスの ふちは 印の 絵が 受けもつ(継ぎ目を 見せない)
        let hole = R.iconSize * 100 / 1024
        // 印は 一度 4倍の 大きさで 絵に して 縮めて 置く(大きく 寄った 時も ふちが ぎざぎざに ならない)
        let base = R.iconRaster
        ZStack {
            OBHoleShapeV143(radius: hole).fill(Color.black, style: FillStyle(eoFill: true)).ignoresSafeArea()
                .scaleEffect(s)
            OPIcon(size: R.iconSize * base, part: .frame)
                .scaleEffect(icon / Double(base)).frame(width: R.iconSize, height: R.iconSize).opacity(R.iconOpacity(u))
            OPIcon(size: R.iconSize * base, part: .glass)
                .scaleEffect(icon / Double(base)).frame(width: R.iconSize, height: R.iconSize).opacity(R.iconOpacity(u) * R.glassOpacity(u))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 四角 から まんなかの 円を ぬいた 形(偶奇で ぬる)
struct OBHoleShapeV143: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        p.addEllipse(in: CGRect(x: rect.midX - radius, y: rect.midY - radius, width: radius * 2, height: radius * 2))
        return p
    }
}

/// F-A-13:初回設定の 終わりの 1行(最初の 1枚へ つなぐ)。夜(0:00〜9:00)は Home の 帯と 同じ 文
enum OnboardingFinishRulesV170 {
    static func line(now: Date, calendar: Calendar = .current) -> String {
        HomeV134Rules.isNight(now, calendar: calendar) ? LTCopy.filmSubNight : LTCopy.onboardingFinishFirstShot
    }
}
