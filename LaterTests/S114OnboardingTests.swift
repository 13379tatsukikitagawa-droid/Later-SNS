import Foundation
import SwiftUI
import Testing
@testable import Later_再度

// S114:はじめての 設定(はじめての 1本)と「Lattagについて」の 帯。
// 入力 ・ 条件 ・ 進みの 保存 ・ 完了の 印(さいごの ながおし だけ)・ Apple の 丸 ・ 視差効果を減らす ・ ぼかしと くり返しの 見張りは 前と 同じ 強さで 見る。

private enum S114Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
    /// 関数の 中身(つぎの `private func` まで)
    static func body(_ src: String, of fn: String) -> String {
        guard let r = src.range(of: "private func \(fn)(") else { return "" }
        let rest = src[r.upperBound...]
        let end = rest.range(of: "\n    private func ")?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }
    /// 型の 中身(つぎの 行頭の `struct ` / `enum ` / `// MARK:` まで)
    static func type(_ src: String, _ head: String) -> String {
        guard let r = src.range(of: head) else { return "" }
        let rest = src[r.upperBound...]
        let ends = ["\nstruct ", "\nprivate struct ", "\nenum ", "\n// MARK:", "\nextension "].compactMap { rest.range(of: $0)?.lowerBound }
        return String(rest[..<(ends.min() ?? rest.endIndex)])
    }
    /// コメントを 除いた コード
    static func code(_ src: String) -> String {
        src.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
    }
    static let view = "Onboarding/V64/OnboardingV64View.swift"
    static let roll = "Onboarding/V64/OnboardingS114Roll.swift"
    static let scenes = "Onboarding/V64/OnboardingS114Scenes.swift"
    static let about = "Onboarding/V64/AboutLattagS114.swift"
}

@MainActor
struct S114OnboardingFlowTests {
    @Test("段の 順番は 前と 同じ:サインイン → 名前 → ID → タグ → 友だち → 通知 → はじめる")
    func stepOrderUnchanged() {
        let R = OBRollRulesS114.self
        #expect(R.order == [.signin, .name, .id, .tag, .fr, .nt, .go])
        #expect(Array(R.order.dropFirst()) == OBProgressRulesS59.steps)                       // 進みバーの 6段と 同じ
        for (a, b) in zip(R.order.dropFirst(), R.order.dropFirst(2)) { #expect(b.back == a) }  // もどる 先も 同じ
        #expect(OBStep.name.back == nil)
    }

    @Test("入力と 条件は 前と 同じ(名前 1〜20 ・ ID 英小文字 ・ 数字 ・ _ . の 3〜20 ・ タグ ちょうど 3つ)")
    func inputsUnchanged() {
        #expect(OnboardingRules.nameMaxLength == 20)
        #expect(OnboardingRules.validateName("").problem != nil)
        #expect(OnboardingRules.validateName("ゆい").problem == nil)
        #expect(HandleRules.minLength == 3 && HandleRules.maxLength == 20)
        #expect(HandleRules.validate("ab") == .tooShort)
        #expect(HandleRules.validate("yui_1209") == nil)
        #expect(HandleRules.validate("yui.lattag") == nil)
        #expect(HandleRules.validate("Yui") == .badChar)
        #expect(HandleRules.normalize("ＹＵＩ-1") == "yui1")
        #expect(OnboardingTagRulesS59.needed == 3)
        #expect(OnboardingTagRulesS59.ready(3) && !OnboardingTagRulesS59.ready(2) && !OnboardingTagRulesS59.ready(4))
        guard let view = S114Source.text(S114Source.view) else { return }
        for s in ["focused($focus, equals: .name)", "HandleField(text: $handle", "IconPickerV81Sheet(", "toggleTag(", "DailyOpenNotification.requestAuthorization(",
                  "@AppStorage(\"hideEmailOnApple\") private var hideEmail = true", "OBAppleCircle(busy: busy", "LegalLink"] {
            #expect(view.contains(s), "\(s)")
        }
    }

    @Test("進みは 段ごとに 保存 ・ さいごの # の ながおしの あと だけ 完了")
    func progressPersistsAndFinishOnlyOnLongPress() {
        #expect(OnboardingRouter.resume(saved: "tag", signedIn: true) == .tag)
        #expect(OnboardingRouter.resume(saved: "nt", signedIn: true) == .nt)
        #expect(OnboardingRouter.resume(saved: "tag", signedIn: false) == .signin)
        #expect(OnboardingRouter.gate(name: "ゆい", onboardedAt: nil, recordCreatedAt: Date()) == .resume)
        #expect(OnboardingRouter.gate(name: "ゆい", onboardedAt: Date(), recordCreatedAt: Date()) == .finished)
        guard let view = S114Source.text(S114Source.view), let scenes = S114Source.text(S114Source.scenes) else { return }
        let go = S114Source.body(view, of: "go")
        #expect(go.contains("savedStep = s.rawValue"))
        #expect(!go.contains("markCompleted"))
        #expect(view.components(separatedBy: "onboardingCompleted = true").count == 2)
        #expect(S114Source.body(view, of: "markCompleted").contains("onboardingCompleted = true"))
        #expect(view.components(separatedBy: "finishingOnboarding: true").count == 2)
        #expect(S114Source.body(view, of: "completeFinish").contains("finishingOnboarding: true"))
        #expect(view.contains("OBShutterGoS114(onFinish: beginFinish"))
        let begin = S114Source.body(view, of: "beginFinish")
        #expect(!begin.contains("markCompleted") && !begin.contains("onboardingCompleted"))
        // シャッターは ながおし(はなすと 巻きもどる)・ VoiceOver は アクションで 進める
        let shutter = S114Source.type(scenes, "struct OBShutterGoS114")
        #expect(shutter.contains("DragGesture(minimumDistance: 0)") && shutter.contains("OBDialRulesV143.holdSeconds"))
        #expect(shutter.contains("p = 0 }") && shutter.contains("accessibilityAction(named:"))
        #expect(!shutter.contains("onTapGesture"))
        // ID の はんこの 間も 進みの 保存は go(.tag) の 中
        let claim = S114Source.body(view, of: "confirmHandle")
        #expect(claim.contains("go(.tag)") && !claim.contains("savedStep"))
    }

    @Test("巻きあげ:進む = 下から 入る ・ もどる = 上から ・ 物 → 入力 → ボタン の 順")
    func rollDirectionAndStagger() {
        let R = OBRollRulesS114.self
        #expect(R.direction(from: .name, to: .id) == 1)
        #expect(R.direction(from: .tag, to: .id) == -1)
        #expect(R.offsetY(.arriving, dir: 1, reduceMotion: false) > 0)
        #expect(R.offsetY(.arriving, dir: -1, reduceMotion: false) < 0)
        #expect(R.offsetY(.leaving, dir: 1, reduceMotion: false) < 0)
        #expect(R.offsetY(.shown, dir: 1, reduceMotion: false) == 0)
        #expect(R.opacity(.shown) == 1 && R.opacity(.leaving) == 0 && R.opacity(.arriving) == 0)
        #expect(R.animation(.arriving, order: 0, reduceMotion: false) == nil)                // 入る 前の 位置へは 動かさずに 置く
        #expect(R.animation(.shown, order: 0, reduceMotion: false) != R.animation(.shown, order: 2, reduceMotion: false))
        #expect(R.leaveDuration < 0.2 && R.settleTime(reduceMotion: false) < 0.8)             // 待たせない
        #expect(R.arriveGap >= 0.03 && R.arriveGap < 0.1)                                     // 置いた 絵を 1度 出して から 入れる
        guard let view = S114Source.text(S114Source.view) else { return }
        for o in 0...2 { #expect(view.contains(".obRoll(rollPhase, dir: rollDir, order: \(o))")) }
        #expect(S114Source.body(view, of: "go").contains("OBRollRulesS114.arriveGap"))
    }

    @Test("S116C:左右の フィルムの ふちと ななめの 帯は 消した ・ 段の 入れかえは 鳴らさない")
    func noFilmRails() {
        guard let view = S114Source.text(S114Source.view), let roll = S114Source.text(S114Source.roll) else { return }
        let viewCode = S114Source.code(view), rollCode = S114Source.code(roll)
        for old in ["OBFilmRailS114", "windRails", "railShift", "railFrame", "OBStripHeroS114", "OBStripBaseS114"] {
            #expect(!viewCode.contains(old) && !rollCode.contains(old), "\(old)")
        }
        #expect(!S114Source.body(view, of: "go").contains("Haptics.play"))                     // F-A-07:入れかえは 鳴らさない
    }

    @Test("視差効果を減らす:位置 ・ 大きさは 動かさず 不透明度 だけ ・ はんこ ・ 帯 ・ ロック画面 ・ 名前 も 止める")
    func reduceMotion() {
        let R = OBRollRulesS114.self
        for p in [R.Phase.shown, .leaving, .arriving] {
            for d: CGFloat in [1, -1] { #expect(R.offsetY(p, dir: d, reduceMotion: true) == 0) }
            #expect(R.scale(p, reduceMotion: true) == 1)
        }
        #expect(R.animation(.shown, order: 2, reduceMotion: true) == LTMotion.reduced)       // 遅れも つけない
        #expect(R.settleTime(reduceMotion: true) <= 0.3)
        guard let scenes = S114Source.text(S114Source.scenes), let roll = S114Source.text(S114Source.roll) else { return }
        #expect(scenes.contains("v.scaleEffect(reduceMotion ? 1 : k.scale)"))
        #expect(scenes.contains("if reduceMotion { atNine = true; dropped = true; return }"))
        #expect(scenes.contains(".transition(reduceMotion ? .opacity :"))
        #expect(scenes.contains(".scaleEffect(holding && !reduceMotion ? 0.95 : 1)"))
        // S116C:大きな Lattag は 視差効果を減らす では 不透明度 だけ(字は 立ちあがらない ・ 印は 大きさが 変わらない)
        #expect(roll.contains(".textRenderer(OBRiseTextS116(progress: reduceMotion ? 1 : rise))"))
        #expect(roll.contains(".scaleEffect(markIn || reduceMotion ? 1 : 0.72)"))
        #expect(roll.contains("withAnimation(LTMotion.reduced) { markIn = true; rise = 1; write = 1; inked = true; dot = true; lineIn = true }"))
        #expect(roll.contains("OBFirstTakeS116(k: k, write: reduceMotion ? 1 : write"))           // 線は 書かない(塗った 字が 透明度で 出る)
    }

    @Test("@ID の しるし:来た 瞬間に land 1回 ・ 見せてから つぎへ ・ @ID の 字に 重ねない(S116C:ななめの 消印 → ライムの チェック)")
    func idStamp() {
        let R = OBStampRulesS114.self
        #expect(R.impact > 0 && R.impact < R.advanceAfter && R.advanceAfter < 0.8)
        guard let view = S114Source.text(S114Source.view), let scenes = S114Source.text(S114Source.scenes) else { return }
        let claim = S114Source.body(view, of: "confirmHandle")
        #expect(claim.contains("stampGen += 1"))
        #expect(claim.contains("Haptics.play(.land)"))
        #expect(!claim.contains("Haptics.play(.click)"))
        #expect(view.contains("OBHandlePosterS114(handle: handle, stamp: stampGen"))
        // しるしは「@」の 行(@ID の 字の 行とは 別)・ 大きさの 切りかえは scaleEffect(字の 大きさを 変えない)
        let poster = S114Source.type(scenes, "struct OBHandlePosterS114")
        #expect(poster.contains("OBClaimSealS116(size: 72)") && poster.contains(".frame(height: 100 * k)"))
        #expect(!scenes.contains("OBPostmarkS114"))
        #expect(!poster.contains("compact ? 40") && !poster.contains("contentTransition"))
    }

    @Test("動きの 見張り:ぼかしの 半径を 動かさない ・ くり返しの 動きを 足さない ・ 生の ばね なし")
    func motionGuards() {
        guard let view = S114Source.text(S114Source.view), let roll = S114Source.text(S114Source.roll),
              let scenes = S114Source.text(S114Source.scenes), let about = S114Source.text(S114Source.about) else { return }
        for (name, src) in [("roll", roll), ("scenes", scenes), ("about", about)] {
            let code = S114Source.code(src)
            for bad in [".blur(", "repeatForever", "PausableTimeline", "TimelineView", ".spring(", "Timer."] { #expect(!code.contains(bad), "\(name): \(bad)") }
        }
        let viewCode = S114Source.code(view)
        for bad in [".blur(", "repeatForever", "PausableTimeline", "TimelineView", "Timer."] { #expect(!viewCode.contains(bad), "view: \(bad)") }
        // 前の 段の 物(壁 ・ チェキ ・ 光の 帯 ・ ダイヤル)は のこさない
        for old in ["OBWall(", "OBCheki(", "OBShine", "OBLatentPrint", "OBDialGoV143(", "OBFinishView", "obReveal(", "OBFlowRulesS113", "OBStripHeroS114(", "ZeroEnvelopeLayerV172("] {
            #expect(!viewCode.contains(old), "\(old)")
        }
        // S116C:大きな Lattag と First Take. の 入りは 出た 時の 1回 だけ(最後の「.」で soft 1回)
        let hero = S114Source.type(roll, "struct OBWordmarkHeroS116")
        #expect(hero.contains("guard !started else { return }") && hero.contains("Haptics.play(.soft)"))
    }

    @Test("Apple の 丸:中は 白い 面 + 黒い ロゴ の まま ・ 外の 輪は 出た 時に 1回 だけ ・ くり返さない")
    func appleCircle() {
        guard let view = S114Source.text(S114Source.view) else { return }
        let circle = S114Source.type(view, "struct OBAppleCircle")
        #expect(circle.contains("Circle().fill(Color.white).frame(width: 88, height: 88)"))
        #expect(circle.contains("Image(systemName: \"apple.logo\")"))
        #expect(circle.contains(".disabled(busy)"))
        for bad in ["repeatForever", "PausableTimeline", "TimelineView", ".blur("] { #expect(!circle.contains(bad), "\(bad)") }
        #expect(circle.contains("rippled || reduceMotion ? 0") && circle.contains("entered || reduceMotion ? 0 : -60"))
    }

    @Test("タグは ポップの 3色 だけ ・ 3つの 席")
    func stickers() {
        #expect(OBPrintS114.slotCount == OnboardingTagRulesS59.needed)
        #expect(OBPrintS114.stickerColors.count == 3)
        guard let scenes = S114Source.text(S114Source.scenes) else { return }
        #expect(scenes.contains("(PopColor.pink, LTColor.paperInk), (PopColor.sky, LTColor.paperInk), (PopColor.sun, LTColor.paperInk)"))
    }
}

// MARK: - S116C:サインインの 大きな Lattag ・ かたむけない

@MainActor
struct S116COnboardingTests {
    @Test("サインイン:大きな Lattag(ロゴと 同じ 字 ・ 字間)+ 合言葉 First Take. + 小さな 昨日を共有するSNS ・ Apple の 丸 ・ メールは かくす ・ 規約は 前と 同じ")
    func signinHero() {
        let R = OBWordmarkHeroS116.Rules.self
        #expect(R.wordSize >= 80)                                   // ヒーローの 大きさ(上の バーの ロゴ 30pt の 3倍)
        #expect(R.tracking == -0.065)                               // TopBar の ロゴと 同じ 字間
        #expect(R.riseDelay > R.markDelay && R.writeDelay > R.riseDelay && R.dotDelay > R.inkDelay && R.lineDelay > R.dotDelay)
        // First Take.(英語の 合言葉):セリフ ・ 斜体は Take. の 1語 だけ ・ 最後の「.」は ライム
        #expect(OBFirstTakeS116.keyword == "First Take.")
        let g = OBFirstTakeS116.Glyphs.shared
        #expect(g.bounds.width > g.bounds.height * 3 && g.bounds.height > 20)            // 字の 線が 作れて いる(横長の 1行)
        #expect(!g.dot.isEmpty && g.dotAnchor.x > 0.9)                                    // 「.」は 右はし
        guard let view = S114Source.text(S114Source.view), let roll = S114Source.text(S114Source.roll) else { return }
        let hero = S114Source.type(roll, "struct OBWordmarkHeroS116")
        #expect(hero.contains("Text(verbatim: Brand.name)") && hero.contains("LTFont.fixed(wordSize, weight: .black)"))
        #expect(hero.contains("Text(\"昨日を共有するSNS\")") && hero.contains(".accessibilityLabel(\"昨日を共有するSNS\")"))
        let take = S114Source.type(roll, "struct OBFirstTakeS116")
        #expect(take.contains("base: .serif,") && take.contains("base: .serifItalic,"))
        #expect(take.contains("var dotInk: Color = LTColor.lime") && take.contains(".fill(dotInk)") && take.contains(".accessibilityLabel(Text(verbatim: Self.keyword))"))   // S117F:「.」は 既定で ライム(明るい 紙の 上 だけ 濃い ライム)
        #expect(view.contains("OBWordmarkHeroS116(k: k, play: rollPhase == .shown)"))
        for s in ["OBAppleCircle(busy: busy", "@AppStorage(\"hideEmailOnApple\") private var hideEmail = true", "legalLinksRow", "OBAppleCoordinator(hideEmail: hideEmail)"] {
            #expect(view.contains(s), "\(s)")
        }
        // 上の 小さな Lattag は 出さない(大きな 字と 2つに しない)
        if let a = view.range(of: "private var topBar"), let b = view.range(of: "// MARK: - 物", range: a.upperBound..<view.endIndex) {
            #expect(!S114Source.code(String(view[a.upperBound..<b.lowerBound])).contains("Brand.name"))
        }
    }

    @Test("字の 立ちあがり:1字ずつ 遅れて 0 → 1 ・ 最後の 字も 1 で 止まる")
    func riseMath() {
        let n = 6
        #expect(OBRiseTextS116.local(0, index: 0, count: n, span: 0.5) == 0)
        #expect(OBRiseTextS116.local(1, index: n - 1, count: n, span: 0.5) == 1)
        #expect(OBRiseTextS116.local(0.3, index: 0, count: n, span: 0.5) > OBRiseTextS116.local(0.3, index: 3, count: n, span: 0.5))
        #expect(OBRiseTextS116.ease(0) == 0 && OBRiseTextS116.ease(1) == 1)
        #expect(OBRiseTextS116.ease(0.8) > 1 && OBRiseTextS116.ease(0.8) < 1.06)    // 少しだけ 行きすぎる(字の 箱の 上の あき 6% より 小さい)
    }

    @Test("かたむけない:名前の 字 ・ プリント(写真)・ タグ ・ しるし ・ 友だちの 物 に 角度を つけない")
    func noTilt() {
        guard let view = S114Source.text(S114Source.view), let scenes = S114Source.text(S114Source.scenes) else { return }
        #expect(!S114Source.code(scenes).contains("rotationEffect"))
        // 画面の 中で のこる 角度は Apple の 丸の 外の 目盛りの 輪(出た 時に 1回 まわる)だけ
        let viewCode = S114Source.code(view)
        #expect(viewCode.components(separatedBy: "rotationEffect").count == 2)
        #expect(S114Source.type(view, "struct OBAppleCircle").contains("rotationEffect"))
        #expect(view.contains("OBFriendSeatsS116(initial: initial, colors: colors, image: iconImage"))
    }
}

// MARK: - Lattagについて(初回設定の あと 1回 だけの 帯)

@MainActor
struct S114AboutLattagTests {
    @Test("動画の URL は 1か所 だけ(YouTube の 本物の URL)")
    func urlConstant() {
        #expect(AboutLattagS114.videoURL.absoluteString == "https://youtu.be/Y0hCdCzL_IA")
        #expect(AboutLattagS114.thumbnailURL.absoluteString == "https://img.youtube.com/vi/Y0hCdCzL_IA/maxresdefault.jpg")
        guard Stage03aSource.available else { return }
        let hits = Stage03aSource.swiftFiles().filter { $0.lines.contains { $0.contains("Y0hCdCzL_IA") } }.map(\.path)
        #expect(hits == ["Onboarding/V64/AboutLattagS114.swift"], "\(hits)")
    }

    @Test("1回 だけ:初回設定を 終えた 人に 出して、出した しるしの あとは 出さない")
    func shownOnce() throws {
        let suite = "S114AboutTests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        #expect(!AboutLattagS114.shouldAnnounce(defaults: d))                // 初回設定の 前は 出さない
        d.set(true, forKey: "isSetupCompleted")
        #expect(AboutLattagS114.shouldAnnounce(defaults: d))                 // 前から 使って いる 人も つぎの 起動で 1回
        AboutLattagS114.markShown(defaults: d)
        #expect(!AboutLattagS114.shouldAnnounce(defaults: d))
        #expect(DebugFreshOnboardingS114.keys.contains(AboutLattagS114.shownKey))
    }

    @Test("ほかの お願いの あと:ふさがって いない 状態が 2回 続いた 時 だけ ・ 出て いる 間は 順番を 止める")
    func queuedAfterOtherPrompts() throws {
        #expect(AboutLattagS114.quietChecks >= 2)
        #expect(AboutLattagS114.startDelay > LaunchPromptRulesV170.startDelay)
        var n = 0
        n = AboutLattagS114.nextQuietCount(n, quiet: true); #expect(n == 1)
        n = AboutLattagS114.nextQuietCount(n, quiet: false); #expect(n == 0)        // シートの すきまでは 数えなおし
        n = AboutLattagS114.nextQuietCount(AboutLattagS114.nextQuietCount(n, quiet: true), quiet: true); #expect(n == AboutLattagS114.quietChecks)
        // 順番が まだ 始まって いない ・ お願いを 出して いる 間は 空いて いない
        let q = LaunchPromptQueueV170()
        #expect(!q.quiet)
        q.start(); q.current = .handle
        #expect(!q.quiet)
        guard let about = S114Source.text(S114Source.about), let app = S114Source.text("App/Views/LaterApp.swift") else { return }
        #expect(about.contains("AboutLattagS114.shouldAnnounce() && LaunchPromptQueueV170.shared.quiet"))
        let show = S114Source.body(about, of: "show")
        #expect(show.contains("AboutLattagS114.markShown()") && show.contains("setBusy(AboutLattagS114.busyReason, true)"))
        #expect(show.contains("Haptics.play(.sig)"))
        #expect(about.contains("setBusy(AboutLattagS114.busyReason, false)"))
        #expect(app.contains(".launchPromptHostV170().aboutLattagHostS114()"))
    }

    @Test("動画を見る は アプリの 外(YouTube / Safari)で ひらく")
    func opensExternally() throws {
        var opened: URL?
        AboutLattagS114.openVideo(OpenURLAction { url in opened = url; return .handled })
        #expect(opened == AboutLattagS114.videoURL)
        guard let about = S114Source.text(S114Source.about) else { return }
        #expect(about.contains("AboutLattagS114.openVideo(openURL)"))
        for bad in ["WKWebView", "SFSafariViewController", "AVPlayer"] { #expect(!about.contains(bad), "\(bad)") }
        #expect(about.contains("accessibilityIdentifier(\"aboutLattag.watch\")"))
    }

    @Test("あとからは 設定 > 困ったときは の 上の 行から")
    func settingsRow() {
        #expect(LTCopy.s114AboutTitle == "Lattagについて" && LTCopy.s114AboutWatch == "動画を見る")
        guard let settings = S114Source.text("Today/V134/SettingsV143.swift") else { return }
        #expect(settings.contains("accessibilityIdentifier(\"settings.about\")"))
        #expect(settings.contains("AboutLattagCardS114"))
        #expect(settings.contains("LTCopy.s114AboutTitle"))
    }
}
