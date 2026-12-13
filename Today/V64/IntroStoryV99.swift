import SwiftUI

// v99 / P42:はじめて ひらいた 時の 説明(Friends ・ Trip)。ストーリーの 形 ・ 4場面 × 3.6秒 ・ 文字は 1行だけ。
// 進み具合と 自動送りは 1つの TimelineView の 時間から 計算(場面ごとの タイマーは 作らない)。一時停止 = その 時計を 止める だけ。
// 場面の 動きは `IntroScenesV99.swift`(時間 t の 関数)。
// S116C:Apple の 機能紹介の 見た目に。はじめに 大きな 題が 1字ずつ 立ちあがって 左上へ ・ 進みは 白い 線 ・ 1行は SF の 太字 ・ ライムは 最後の ボタン だけ。
// 英語の 小さな 札(SHOOT など)と タップの 合図の 点は 出さない(札は 読み上げ だけ)。

enum IntroKind: String, CaseIterable, Identifiable {
    case friends, trip
    var id: String { rawValue }
    var seenKey: String { "introSeen.\(rawValue)" }
    var name: String { ["friends": "Friends", "trip": "Trip"][rawValue] ?? "" }
    var icon: HVIconKind { [IntroKind.friends: HVIconKind.friends, .trip: .trip][self] ?? .friends }

    struct Scene {
        let label: String
        let line: String
        var night = false
        let haptics: [(Double, Haptics.Kind)]
    }

    var scenes: [Scene] {
        switch self {
        case .friends: return [
            .init(label: "SHOOT", line: String(localized: "友だちも、1日3枚"), haptics: [(0.7, .click), (1.4, .click), (2.1, .click)]),
            .init(label: "SLEEP", line: String(localized: "夜は、ひみつ"), night: true, haptics: [(0.3, .soft), (1.3, .tick), (1.5, .tick), (1.7, .tick)]),
            .init(label: "OPEN", line: String(localized: "9:00に、みんなでひらく"), haptics: [(0.9, .success), (1.1, .pop), (1.3, .pop), (2.2, .heart)]),
            .init(label: "CONNECT", line: String(localized: "@IDでつながる"), haptics: [(0.25, .tick), (0.4, .tick), (0.55, .tick), (0.7, .tick), (0.85, .tick), (1.0, .tick), (1.15, .pop), (2.0, .click), (2.6, .success)]),
        ]
        case .trip: return [
            .init(label: "PRINT", line: String(localized: "旅のパスをつくる"), haptics: [(0.1, .soft), (1.0, .tick), (1.3, .tick), (1.6, .tick), (2.2, .success)]),
            .init(label: "BOARD", line: String(localized: "リンクで、\(LTCopy.wordFriend)を招待する"), haptics: [(0.15, .pop), (1.52, .pop), (1.82, .pop), (2.12, .pop), (2.42, .pop), (2.72, .success)]),
            .init(label: "SHARE", line: String(localized: "1日23枚を、みんなで"), haptics: [(0.5, .tick), (0.9, .tick), (1.3, .tick), (1.7, .tick), (2.1, .tick), (2.5, .tick)]),
            .init(label: "DEVELOP", line: String(localized: "あしたの9:00に、まとめてひらく"), haptics: [(0.2, .soft), (1.0, .land), (2.45, .thud), (2.6, .success)]),
        ]
        }
    }
}

/// 見た 記録(出した 時点で true)・ 出す きっかけ
enum IntroStore {
    static let requested = Notification.Name("introRequested")
    static let goCameraPage = Notification.Name("introGoCameraPage")
    static let dismissedOnce = "introHintShown"

    static func seen(_ k: IntroKind) -> Bool { UserDefaults.standard.bool(forKey: k.seenKey) }
    static func markSeen(_ k: IntroKind) { UserDefaults.standard.set(true, forKey: k.seenKey) }
    /// アカウントを 消した ・ 「説明 リセット」
    static func resetAll() { for k in IntroKind.allCases { UserDefaults.standard.removeObject(forKey: k.seenKey) }; UserDefaults.standard.removeObject(forKey: dismissedOnce) }
}

struct IntroRequest: Identifiable {
    let id = UUID()
    let kind: IntroKind
    /// 先に 説明を 見せた 入口の 続き(スキップ でも 最後の ボタン でも もとの 画面へ)
    var then: (() -> Void)? = nil
}

struct IntroStoryView: View {
    let kind: IntroKind
    var shotToday = false
    /// DEBUG:見本どり(秒)
    var startAt = 0.0
    /// finished = 最後の ボタンを 押した
    let onClose: (_ pressedAction: Bool) -> Void

    private static let titleDur = 0.9, sceneDur = 3.6
    private var total: Double { Self.titleDur + Self.sceneDur * 4 }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var accum = 0.0
    @State private var runStart: Date? = Date()
    @State private var paused = false
    @State private var holdTask: Task<Void, Never>?
    @State private var heldPause = false
    @State private var lastIdx = -1
    @State private var prevT = -1.0
    @State private var closing = false
    /// 大きな 題の 幅(まんなか から 左上へ 動かす ため)
    @State private var titleW: CGFloat = 240

    private func elapsed(_ now: Date) -> Double {
        min(total, accum + (runStart.map { now.timeIntervalSince($0) } ?? 0))
    }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / 390, geo.size.height / 844)
            PausableTimeline(minimumInterval: nil, paused: paused, stopsForReduceMotion: false) { ctx in
                let e = elapsed(ctx.date)
                stage(e)
                    .frame(width: 390, height: 844)
                    .scaleEffect(s)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .onChange(of: ctx.date) { _, now in tick(elapsed(now)) }
            }
            .background(LTColor.sheet)
            .overlay { gestureLayer(width: geo.size.width) }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onAppear { IntroStore.markSeen(kind); accum = startAt; runStart = Date() }
        .onDisappear { holdTask?.cancel() }
        .accessibilityAction(named: "つぎへ") { go(by: 1) }
        .accessibilityAction(named: "スキップ") { close(false) }
    }

    // MARK: 時計

    private func index(_ e: Double) -> Int { e < Self.titleDur ? 0 : min(3, Int((e - Self.titleDur) / Self.sceneDur)) }
    private func sceneT(_ e: Double) -> Double { e - Self.titleDur - Double(index(e)) * Self.sceneDur }

    private func tick(_ e: Double) {
        let i = index(e), t = sceneT(e)
        if i != lastIdx { lastIdx = i; prevT = -0.001 }
        guard !reduceMotion || true else { return }
        for (time, kind) in kind.scenes[i].haptics where time > prevT && time <= t { Haptics.play(kind) }
        prevT = t
        if voiceOver, t < 0.05 { UIAccessibility.post(notification: .announcement, argument: "\(kind.scenes[i].label)。\(kind.scenes[i].line)") }
    }

    private func jump(to i: Int) {
        let target = Self.titleDur + Self.sceneDur * Double(i) + 0.0001
        accum = target
        runStart = paused ? nil : Date()
        lastIdx = -1
    }

    private func go(by d: Int) {
        let now = Date()
        let i = index(elapsed(now))
        Haptics.play(.sel)
        if d > 0 && i >= 3 { return }
        jump(to: max(0, min(3, i + d)))
    }

    private func setPaused(_ p: Bool) {
        guard p != paused else { return }
        let now = Date()
        if p { accum = elapsed(now); runStart = nil } else { runStart = now }
        paused = p
    }

    private func close(_ action: Bool) {
        guard !closing else { return }
        closing = true
        Haptics.play(action ? .pop : .soft)
        onClose(action)
    }

    // MARK: さわり方

    private func gestureLayer(width: CGFloat) -> some View {
        Color.clear.contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard holdTask == nil else { return }
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(240))
                            guard !Task.isCancelled else { return }
                            heldPause = true; setPaused(true)
                        }
                    }
                    .onEnded { v in
                        holdTask?.cancel(); holdTask = nil
                        if heldPause { heldPause = false; setPaused(false); return }
                        if v.translation.height > 80 { close(false); return }
                        if abs(v.translation.width) > 20 || abs(v.translation.height) > 20 { return }
                        go(by: v.location.x < width * 0.32 ? -1 : 1)
                    }
            )
            .padding(.top, 110).padding(.bottom, 120)   // ボタンの 上は さわらない
            .accessibilityHidden(true)
    }

    // MARK: 画面(390 × 844 の 座標)

    @ViewBuilder private func stage(_ e: Double) -> some View {
        let i = index(e)
        let sc = kind.scenes[i]
        let t = reduceMotion ? Self.sceneDur : max(0, sceneT(e))
        let intro = e < Self.titleDur && !reduceMotion
        ZStack(alignment: .topLeading) {
            LTColor.sheet
            progress(e, i)
            topRow(i, shownName: !intro)
            IntroSceneView(kind: kind, index: i, t: t, reduce: reduceMotion)
                .frame(width: 390, height: 440)
                .mask(Self.stageFade)                                   // 上下の ふちは やわらかく 消す(切り口を 見せない)
                .offset(y: 128)
                .opacity(intro ? 0 : 1)
            lineBlock(sc, t: t)
                .opacity(intro ? 0 : 1)
            bottom(e, i, t)
            if intro { titleFly(e) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.name)の説明。\(sc.label)。\(sc.line)")
    }

    /// 進み(白い 線 4本 ・ いまの 線が 左から のびる)
    private func progress(_ e: Double, _ i: Int) -> some View {
        let w = (390.0 - 40 - 18) / 4
        return HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { n in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule().fill(.white).frame(width: w * (n < i ? 1 : n == i ? max(0, min(1, sceneT(e) / Self.sceneDur)) : 0))
                }.frame(width: w, height: 3)
            }
        }.offset(x: 20, y: 56)
    }

    /// 題(ロゴと 同じ SF Pro Black)+ スキップ(ガラスの カプセル)
    private func topRow(_ i: Int, shownName: Bool) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: kind.name).font(LTFont.fixed(30, weight: .black)).tracking(-0.065 * 30).foregroundStyle(LTColor.ink)
                .opacity(shownName ? 1 : 0)
            Spacer()
            Button { close(false) } label: {
                Text(i == 3 ? "とじる" : "スキップ").font(LTFont.fixed(15, weight: .bold)).foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 16).frame(height: 36)
                    .ltGlass(in: Capsule(), interactive: true)
                    .frame(minWidth: 44, minHeight: 44)
            }.buttonStyle(.ltPlain).accessibilityLabel(i == 3 ? "とじる" : "スキップ")
        }
        .frame(width: 350).offset(x: 20, y: 72)
    }

    /// 場面の 絵の 上下の ふち(440pt の 箱の はし 7% で 0 → 1)
    private static let stageFade = LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07),
                                                          .init(color: .black, location: 0.93), .init(color: .clear, location: 1)],
                                                  startPoint: .top, endPoint: .bottom)

    /// 1行(SF の 太字 ・ 場面の はじめに 下から 浮かぶ)。v99:文字は 場面ごとに 1行(長い 時は 字を 小さく)
    private func lineBlock(_ sc: IntroKind.Scene, t: Double) -> some View {
        let p = reduceMotion ? 1 : IntroMath.ease(t, 0.15, 0.5)
        return Text(sc.line).font(LTFont.fixed(28, weight: .heavy)).tracking(-0.4).multilineTextAlignment(.center).foregroundStyle(LTColor.ink)
            .lineLimit(1).minimumScaleFactor(0.6).frame(width: 350)
            .frame(width: 390).offset(y: 604 + CGFloat(1 - p) * 14).opacity(p)
    }

    private func bottom(_ e: Double, _ i: Int, _ t: Double) -> some View {
        Group {
            if i == 3 {
                VStack(spacing: 4) {
                    PrimaryButton(title: actionTitle, size: .hero, haptic: nil) { close(true) }
                    Button { Haptics.play(.sel); jump(to: 0); accum = 0.0; runStart = paused ? nil : Date() } label: {
                        Label { Text("もう一度見る") } icon: { Image(systemName: "arrow.counterclockwise") }
                            .font(LTFont.fixed(15, weight: .semibold)).foregroundStyle(LTColor.ink2).frame(minHeight: 44)
                    }.buttonStyle(.ltPlain).opacity(t > 1.2 || reduceMotion ? 1 : 0)
                }
                .frame(width: 350).offset(x: 20, y: 708)
                .opacity(reduceMotion ? 1 : IntroMath.ease(t, 0.4, 0.5))
            }
        }
    }

    private var actionTitle: String {
        switch kind {
        case .friends: return String(localized: "友だちをさがす")
        case .trip: return String(localized: "Tripをつくる")
        }
    }

    /// はじめの 0.9秒:大きな 題が 1字ずつ 立ちあがり(サインインの Lattag と 同じ 動き)、左上の 題の 位置へ 小さく なって 入る
    private func titleFly(_ e: Double) -> some View {
        let p = e / Self.titleDur
        let rise = IntroMath.clamp(p / 0.6)
        let fly = IntroMath.clamp((p - 0.62) / 0.38)
        let ef = CGFloat(1 - pow(1 - fly, 3))
        let big: CGFloat = 76, small: CGFloat = 30
        return Text(verbatim: kind.name).font(LTFont.fixed(big, weight: .black)).tracking(-0.065 * big).foregroundStyle(LTColor.ink)
            .textRenderer(OBRiseTextS116(progress: rise))
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { titleW = $0 }
            .scaleEffect(1 + (small / big - 1) * ef, anchor: .leading)
            // まんなか → 左上(題の 左はし 20pt ・ 題の 行の まんなか 94pt)
            .position(x: 195 + (20 + titleW / 2 - 195) * ef, y: 400 + (94 - 400) * ef)
    }
}

enum IntroMath {
    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    /// a 秒から d 秒かけて 0 → 1(easeOut)
    static func ease(_ t: Double, _ a: Double, _ d: Double = 0.4) -> Double { 1 - pow(1 - clamp((t - a) / d), 3) }
    /// 少し 行きすぎて 戻る(ポン)
    static func pop(_ t: Double, _ a: Double, _ d: Double = 0.45) -> Double {
        let x = clamp((t - a) / d); let c1 = 1.70158, c3 = c1 + 1
        return x <= 0 ? 0 : 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }
    static func lerp(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
}
