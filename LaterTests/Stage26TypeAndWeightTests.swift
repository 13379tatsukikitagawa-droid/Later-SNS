import Foundation
import Observation
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

// 段階26:文字サイズを 環境に つなぐ(開いた まま 変えても そろう ・ 上限 ・ 書き出す 絵は 標準)と 重さ の 直し

@MainActor
private func size(of view: some View, env: DynamicTypeSize = .large) -> CGSize {
    let r = ImageRenderer(content: view.fixedSize().environment(\.dynamicTypeSize, env))
    r.scale = 2
    return r.uiImage?.size ?? .zero
}

@MainActor
private enum Stage26Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

// MARK: 1. 文字サイズ

@MainActor
@Suite(.serialized) struct Stage26TypeScaleTests {
    static let sample = "Lattag 撮って招待 0123"

    /// テストの 間に 変えた ルートの 値を もどす
    private func withRoot(_ s: DynamicTypeSize, _ body: () -> Void) {
        let before = LTTypeScale.current.category
        LTTypeScale.update(s)
        body()
        LTTypeScale.current.category = before
    }

    @Test("ルートの 環境の 大きさが もと(UIApplication を じかに 読まない)・上限は AX2")
    func rootEnvironmentDrivesScale() {
        withRoot(.accessibility1) {
            #expect(LTTypeScale.category == .accessibilityMedium)
            #expect(LTTypeScale.scaled(15) > 15)
        }
        withRoot(.accessibility5) { #expect(LTTypeScale.category == LTTypeScale.maxCategory) }
        withRoot(.large) { #expect(LTTypeScale.scaled(17.5) == 17.5) }
    }

    @Test("開いた まま 変えた 時:LTFont.ui を 読んだ 画面は みんな 描きなおされる(Observation)")
    func changeInvalidatesReaders() {
        withRoot(.large) {
            var fired = false
            withObservationTracking { _ = LTFont.ui(15) } onChange: { fired = true }
            LTTypeScale.update(.xxxLarge)
            #expect(fired)
            // 同じ 値なら 書かない(描きなおさない)
            var again = false
            withObservationTracking { _ = LTFont.ui(15) } onChange: { again = true }
            LTTypeScale.update(.xxxLarge)
            #expect(!again)
        }
    }

    @Test("ふつうの 大きさでは 環境を 読む 字(ltFont ・ typeSize)も 前と 画素まで 同じ")
    func envFontMatchesAtDefault() {
        for (s, w) in [(CGFloat(13.5), Font.Weight.bold), (14, .heavy), (17.5, .heavy)] {
            let old = ImageRenderer(content: Text(Self.sample).font(.system(size: s, weight: w)).fixedSize()).uiImage?.pngData()
            let new = ImageRenderer(content: Text(Self.sample).ltFont(s, weight: w).fixedSize().environment(\.dynamicTypeSize, .large)).uiImage?.pngData()
            #expect(old != nil && old == new, "\(s)pt")
            #expect(LTFont.ui(s, weight: w, typeSize: .large) == LTFont.fixed(s, weight: w))
        }
    }

    @Test("一部の 上限(.dynamicTypeSize(...xxLarge))を 守る:ltFont は その 上限で 止まる")
    func partialCapIsHonored() {
        withRoot(.accessibility2) {
            let capped = size(of: Text(Self.sample).ltFont(14).dynamicTypeSize(...DynamicTypeSize.xxLarge), env: .accessibility2)
            let atCap = size(of: Text(Self.sample).ltFont(14), env: .xxLarge)
            let free = size(of: Text(Self.sample).ltFont(14), env: .accessibility2)
            #expect(capped == atCap)
            #expect(free.height > capped.height)
        }
        #expect(LTTypeScale.scaled(14, category: LTTypeScale.category(for: .accessibility5)) == LTTypeScale.scaled(14, category: .accessibilityLarge))
    }

    @Test("上限の 中の 字は 環境を 読む(現像中の 見出し ・ カウントダウン ・ ロゴ ・ 地球)")
    func cappedSitesReadEnvironment() {
        guard let dev = Stage26Source.text("Today/V145/DevelopingView.swift"),
              let cd = Stage26Source.text("Today/V134/FilmCountdownV170.swift"),
              let header = Stage26Source.text("Today/LaterHeader.swift"),
              let moon = Stage26Source.text("Today/HomeMoon.swift") else { return }
        #expect(dev.contains(".ltFont(13.5)"))
        #expect(cd.contains("Text(lead).ltFont(14, weight: .heavy)"))
        #expect(header.contains("LTFont.fixed(31, weight: .black)"))
        #expect(moon.contains(".font(LTFont.fixed(25, weight: .black))") && !moon.contains(".font(Typo.ui(900, 25))"))
    }

    @Test("ロゴと 地球の 字は .large の Typo と 画素まで 同じ")
    func fixedEqualsTypoAtLarge() {
        LTTypeScale.$override.withValue(.large) {
            #expect(LTFont.fixed(31, weight: .black) == Typo.ui(900, 31))
            #expect(LTFont.fixed(25, weight: .black) == Typo.ui(900, 25))
            #expect(LTFont.fixed(10.5, weight: .heavy).monospacedDigit() == Typo.label(10.5, bold: true))
        }
    }

    @Test("書き出す 絵は 使う 人の 文字サイズに かかわらず 標準の 大きさ")
    func exportIsStandard() throws {
        let normal = try #require(LTTypeScale.$override.withValue(.large) { LTExportImage.uiImage(scale: 1) { Text(Self.sample).font(LTFont.ui(16)).fixedSize() } })
        withRoot(.accessibility2) {
            let big = LTExportImage.uiImage(scale: 1) { Text(Self.sample).font(LTFont.ui(16)).fixedSize() }
            #expect(big?.size == normal.size)
            // 中で 環境を 読む 字も 標準
            let env = LTExportImage.uiImage(scale: 1) { Text(Self.sample).ltFont(16).fixedSize() }
            #expect(env?.size == normal.size)
            // 外では 大きい まま(書き出しの 中 だけ)
            #expect(LTTypeScale.category == .accessibilityLarge)
        }
    }

    @Test("ImageRenderer は LTExportImage だけ(じかに 書かない)")
    func noDirectImageRenderer() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where path != "DesignSystem/LTTheme.swift" {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                if code.contains("ImageRenderer(") && !code.contains("UIGraphicsImageRenderer(") { hits.append("\(path):\(i + 1)") }
            }
        }
        #expect(hits.isEmpty, "書き出しの 字が 文字サイズで 大きく なる: \(hits)")
    }

    @Test("ルート(アプリ ・ DEBUG の 窓)で 環境を 読む")
    func rootSyncIsWired() {
        guard let app = Stage26Source.text("App/Views/LaterApp.swift"), let dbg = Stage26Source.text("Debug/DebugRouter.swift") else { return }
        #expect(app.contains(".modifier(LTTypeScaleSync())"))
        #expect(dbg.contains(".modifier(LTTypeScaleSync())"))
    }
}

// MARK: 2. 重さ

@MainActor
struct Stage26WeightTests {
    @Test("舞台の 影:画素の ループは 裏(Task.detached)・描く 所だけ メイン")
    func pileShadowOffMain() async throws {
        guard let pile = Stage26Source.text("Today/V159/PileStageV159.swift") else { return }
        #expect(pile.contains("Task.detached(priority: .userInitiated, operation: { shadowOnly("))
        #expect(pile.contains("await PileShadowV159.image(sealed: sealed, scale: displayScale)"))
        let img = try #require(await PileShadowV159.image(sealed: true, scale: 2))
        #expect(img.size.height > 0)
    }

    @Test("舞台の 日付の 字は 1回 作って 渡す(毎コマ 計算しない)")
    func stampsComputedOnce() {
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        let s = PileSamplesV159.stamps(today: d)
        #expect(s.count == PileMathV159.count)
        #expect(s == (0..<PileMathV159.count).map { PileSamplesV159.stamp($0, today: d) })
        guard let pile = Stage26Source.text("Today/V159/PileStageV159.swift") else { return }
        #expect(pile.contains("stampText: stamps.indices.contains(i) ? stamps[i] : nil"))
    }

    @Test("［撮って招待］の 外の 光:値は v169 の まま ・ 2枚を opacity で 切りかえる(半径を アニメ しない)")
    func inviteGlowCrossfade() {
        #expect(InviteShotGlowV169.rest == .init(inset: 14, blur: 15, y: 16))
        #expect(InviteShotGlowV169.pressed == .init(inset: 12, blur: 9, y: 8))
        #expect(InviteShotGlowV169.opacity(of: .rest, pressed: false) == 1 && InviteShotGlowV169.opacity(of: .pressed, pressed: false) == 0)
        #expect(InviteShotGlowV169.opacity(of: .rest, pressed: true) == 0 && InviteShotGlowV169.opacity(of: .pressed, pressed: true) == 1)
        guard let hero = Stage26Source.text("Today/V169/HeroAndCTAV169.swift") else { return }
        #expect(!hero.contains("blur(radius: pressed ?"))
    }

    @Test("くり返しの スイッチ:止める 時は 動き なしで もどす ・ 動かせる 時に 入れる(地球の 息)")
    func repeatingSwitchResets() {
        var v = false
        let b = Binding(get: { v }, set: { v = $0 })
        RepeatingAnimationRules.apply(live: true, to: b); #expect(v)
        RepeatingAnimationRules.apply(live: false, to: b); #expect(!v)
        guard let moon = Stage26Source.text("Today/HomeMoon.swift") else { return }
        #expect(moon.contains("value: $isBreathing)"))
    }

    @Test("流れる 候補 ・ Recap:止めて いる 間は CADisplayLink も 休む")
    func displayLinkPauses() {
        let m = MarqueeFlowMotion()
        m.start(seconds: 40, reverse: false)
        #expect(m.clock.isTicking)
        m.paused = true
        #expect(!m.clock.isTicking && m.clock.isRunning)
        m.paused = false
        #expect(m.clock.isTicking)
        m.stop()

        let r = RecapModelV143(scenes: [.title(count: 1), .end(count: 1)])
        r.play(); #expect(r.clock.isTicking)
        r.togglePause(); #expect(!r.clock.isTicking)
        r.togglePause(); #expect(r.clock.isTicking)
        r.covered = true; #expect(!r.clock.isTicking)
        r.covered = false; #expect(r.clock.isTicking)
        r.stop()
        guard let flow = Stage26Source.text("DesignSystem/MarqueeFlow.swift") else { return }
        #expect(flow.contains("PausableTimelineRules.paused(paused || touching"))
    }

    @Test("ふちの 光:視差効果を 減らす では Timer と Core Motion を 動かさない")
    func lightStaysOffForReduceMotion() {
        var reduce = true
        let l = LGLightDirection(reduceMotion: { reduce })
        l.start(); #expect(!l.isRunning && l.angle == 210)
        reduce = false; l.refresh(); #expect(l.isRunning)
        reduce = true; l.refresh(); #expect(!l.isRunning)
        l.stop(); reduce = false; l.refresh(); #expect(!l.isRunning)      // 使う 人が いない
        #expect(!LGLightRules.runs(users: 1, reduceMotion: true) && LGLightRules.runs(users: 1, reduceMotion: false) && !LGLightRules.runs(users: 0, reduceMotion: false))
    }

    @Test("はじめての 設定の 板は 起動の 時に 裏で 焼く")
    func filmPanelsPrewarm() async {
        await OBFilmPanel.prewarm().value
        #expect(OBFilmPanel.panel(index: 0, milk: true).size == OBFilmPanel.pointSize)
        guard let app = Stage26Source.text("App/Views/LaterApp.swift") else { return }
        #expect(app.contains("if !isSetupCompleted { OBFilmPanel.prewarm() }"))
    }
}
