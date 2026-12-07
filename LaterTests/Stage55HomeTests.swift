import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階55(監査 3-A ・ 2-5 の Home):オフラインの 帯で バーを 動かさない ・ 数の 丸を 1色に ・ タブの 色 ・ 左右の 余白 16 ・
// 写真の 読みこみ / 失敗 ・ 上の ふち ・ フィルムの 帯の 札 ・ シートを 中身の 高さに ・ 銀の グラデを 白に ・ まだの 人を 1列に ・ GOOD MORNING の 束。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage53Source と 同じ)。

struct Stage55HomeTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ h: Int, _ m: Int) -> Date { tokyo.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: h, minute: m))! }

    // MARK: フィルムの 帯

    @Test("帯:夜は 数字を 出さない(まんなかに 大きく 出る)・ コマも 空(前の 日の 窓を「今日」に しない)")
    func filmBarNight() {
        let night = HomeV134Rules.filmStatus(shots: 2, now: at(8, 30), calendar: tokyo)
        #expect(!HomeV134Rules.filmBarShowsNumber(night))
        for i in 0..<3 { #expect(!HomeV134Rules.filmBarFrameUsed(i, shots: 2, status: night)) }
        let day = HomeV134Rules.filmStatus(shots: 2, now: at(13, 0), calendar: tokyo)
        #expect(HomeV134Rules.filmBarShowsNumber(day))
        #expect(HomeV134Rules.filmBarFrameUsed(0, shots: 2, status: day) && HomeV134Rules.filmBarFrameUsed(1, shots: 2, status: day))
        #expect(!HomeV134Rules.filmBarFrameUsed(2, shots: 2, status: day))
        #expect(!HomeV134Rules.filmBarFrameUsed(0, shots: -1, status: day))
    }

    @Test("帯の 下の 行:数字の 上に「24:00まで」が ある 日は 同じ 字を 2回 出さない")
    func filmBarSubLine() {
        let zero = HomeV134Rules.filmStatus(shots: 0, now: at(13, 0), calendar: tokyo)
        let z = HomeV134Rules.filmBarSubLine(zero, pending: false, cause: .later, revealSub: nil)
        #expect(z.full == LTCopy.s55FilmBarZero && !z.full.contains("24:00"))
        #expect(zero.shortLabel.contains("24:00"))                       // 数字の 上の 札
        let waiting = HomeV134Rules.filmStatus(shots: 0, now: at(13, 0), yesterdayWaiting: 2, calendar: tokyo)
        let w = HomeV134Rules.filmBarSubLine(waiting, pending: false, cause: .later, revealSub: nil)
        #expect(w.full == waiting.sub && w.short == LTCopy.s54RuleShort)
        // 送る 準備中 ・ ひらく 準備中は 前の まま(段階14 ・ F-G-01)
        let shot = HomeV134Rules.filmStatus(shots: 1, now: at(13, 0), calendar: tokyo)
        #expect(HomeV134Rules.filmBarSubLine(shot, pending: true, cause: .later, revealSub: nil) == HomeV134Rules.filmSubLine(shot, pending: true, cause: .later, revealSub: nil))
        #expect(HomeV134Rules.filmBarSubLine(zero, pending: false, cause: .later, revealSub: "x").full == "x")
        #expect(HomeV134Rules.filmBarSubLine(shot, pending: false, cause: .later, revealSub: nil) == HomeV134Rules.filmSubLine(shot, pending: false, cause: .later, revealSub: nil))
    }

    // MARK: 上の バー

    @Test("フィードの 上の 余白:バーを 登録しても しなくても 中身の 位置は 同じ ・ 0人 Home には 登録しない")
    func feedTopBar() {
        let safeTop: CGFloat = 59
        let modern = HomeV134Rules.feedTopBarHeight(modern: true, safeTop: safeTop, noFriends: false)
        #expect(modern == safeTop + HomeV134Rules.topBarRow)
        #expect(HomeV134Rules.feedTopBarHeight(modern: true, safeTop: safeTop, noFriends: true) == 0)
        #expect(HomeV134Rules.feedTopBarHeight(modern: false, safeTop: safeTop, noFriends: false) == 0)
        #expect(modern + HomeV134Rules.feedTopPadding(safeTop: safeTop, topBar: modern) == HomeV134Rules.feedTopPadding(safeTop: safeTop, topBar: 0))
        #expect(HomeV134Rules.feedTopPadding(safeTop: safeTop, topBar: 0) == safeTop + 66)
    }

    @Test("上の グラデは 上ほど 濃い(明るい 写真でも ロゴ ・ ベルが 沈まない)")
    func headerScrim() {
        let s = HomeV134Rules.headerScrim
        #expect(s.first?.opacity ?? 0 >= 0.9 && s.last?.opacity == 0)
        #expect(zip(s, s.dropFirst()).allSatisfy { $0.opacity >= $1.opacity && $0.location < $1.location })
        #expect(HomeV134Rules.headerScrimHeight > 84)
    }

    @Test("タブ:選んだ タブは 白 ・ # は ライム(撮れない 間は 灰)")
    @MainActor func tabLook() {
        #expect(HomeTabLookV55.selectedTint == LTColor.ink)
        #expect(HomeTabLookV55.selectedTint != LTColor.lime)
        #expect(HomeTabLookV55.hash(locked: false).renderingMode == .alwaysOriginal)
        #expect(HomeTabLookV55.hash(locked: true).renderingMode == .alwaysOriginal)
    }

    // MARK: 文

    @Test("あなたのきのうの 1行は 句で 折る(短い 形)・ ほかの 文は そのまま")
    func yesterdayLine() {
        #expect(HomeV134Rules.yesterdayLineShort("今日1枚撮ると、1枚ひらく") == LTCopy.s55CardShootShort)
        #expect(HomeV134Rules.yesterdayLineShort("きのうは、ぜんぶひらいた") == "きのうは、ぜんぶひらいた")
        let card = HomeV134Rules.yesterdayCard(opened: 0, total: 3, shots: 0, night: false)
        #expect(HomeV134Rules.yesterdayLineShort(card.line1) == LTCopy.s55CardShootShort)
    }

    @Test("「きのう」の 横:3人目からは「など」(名前に 読める「ほか」を やめた ・ 数は 出さない)")
    func feedCaption() {
        #expect(HomeV134Rules.feedCaption(postedNames: ["れな", "あや", "そら"]) == "れな、あやなどがのせた")
        #expect(!HomeV134Rules.feedCaption(postedNames: ["れな", "あや", "そら"]).contains("ほか"))
    }

    @Test("まだの 人の 読み上げは 名前 + まだひらいていない(数を 言わない)")
    func pendingCopy() {
        #expect(LTCopy.s55PendingA11y(name: "ひなた") == "ひなた。まだひらいていない")
        #expect(LTCopy.s55PendingTitle == "まだひらいていない")
    }

    // MARK: GOOD MORNING

    @Test("GOOD MORNING:低い 画面では 小さく ・ 束は 前ほど まっすぐ")
    func goodMorningLayout() {
        #expect(GoodMorningLayoutV55.isShort(height: 647))      // SE(セーフエリアの 中)
        #expect(!GoodMorningLayoutV55.isShort(height: 793))     // iPhone 16
        #expect(abs(GoodMorningLayoutV55.tilt(0, of: 3)) < abs(GoodMorningLayoutV55.tilt(1, of: 3)))
        #expect(abs(GoodMorningLayoutV55.tilt(1, of: 3)) < abs(GoodMorningLayoutV55.tilt(2, of: 3)))
        #expect(abs(GoodMorningLayoutV55.tilt(0, of: 1)) <= 3)
        #expect(GoodMorningLayoutV55.bundleCount(times: 3, waiting: 2) == 2)
        #expect(GoodMorningLayoutV55.bundleCount(times: 3, waiting: 0) == 3)
        #expect(GoodMorningLayoutV55.bundleCount(times: 5, waiting: 5) == 3)
        #expect(GoodMorningLayoutV55.bundleCount(times: 1, waiting: 3) == 1)
    }

    // MARK: ソース(部品へ 置きかえ ・ 決まり)

    @Test("オフラインの 帯は safeAreaInset で 入れない(バーと 中身を 動かさない)・ ロゴの 場所で 入れかえ")
    func offlineBandIsOverlay() {
        guard let home = Stage53Source.text("Today/V134/HomeV134View.swift"), let band = Stage53Source.text("Today/V134/LoadStateV170.swift") else { return }
        #expect(!home.contains("safeAreaInset(edge: .top"))
        #expect(home.contains("OfflineBandV170(asOf: feedStore.lastUpdated)"))
        #expect(!band.contains(".background(LTColor.bg)"))
    }

    @Test("数の 丸は 1色:ベルも タブも LTColor.badge")
    func badgeOneColor() {
        guard let home = Stage53Source.text("Today/V134/HomeV134View.swift") else { return }
        #expect(home.contains("badgeBackgroundColor = badge") && home.contains("UIColor(LTColor.badge)"))
        #expect(home.contains("background(LTColor.badge, in: Capsule())"))
        #expect(!home.contains(".tint(LTColor.lime)"))
    }

    @Test("Home の 押す 物は LTPressStyle ・ 主ボタンは PrimaryButtonStyle ・ 人の 丸は LTAvatar ・ 左右は LTSpacing.gutter")
    func homeUsesDesignSystem() {
        guard let home = Stage53Source.text("Today/V134/HomeV134View.swift"), let cards = Stage53Source.text("Today/V134/HomeV134Cards.swift"),
              let safety = Stage53Source.text("Today/V134/PostSafetyV143.swift") else { return }
        for src in [home, cards] {
            #expect(!src.contains("HVPress("))
            #expect(!src.contains("PressShrinkStyle("))
            #expect(!src.contains("lgGlass("))
            #expect(!src.contains("HomeV134Parts.color("))
            #expect(!src.contains(".padding(.horizontal, 18)") && !src.contains(".padding(.horizontal, 20)"))       // 画面の 端は LTSpacing.gutter
        }
        #expect(home.contains("LTCircleButton(systemImage: \"bell\""))
        #expect(cards.contains("PrimaryButtonStyle(kind: .lime"))
        #expect(home.contains(".padding(.horizontal, LTSpacing.gutter)") && cards.contains("padding(.horizontal, LTSpacing.feedPhotoInset)"))
        #expect(!cards.contains("background(LTColor.lime, in: Capsule())"))
        #expect(!safety.contains("struct PendingPostV143"))           // 古い 大きな ぼかしの 板は 消した
        #expect(!home.contains("PendingPostV143("))
    }

    @Test("今日の フィルムの シート:Spacer で のばさない ・ .ltSheet ・ とじるは LTCloseButton")
    func filmSheetFitsContent() {
        guard let home = Stage53Source.text("Today/V134/HomeV134View.swift"), let cards = Stage53Source.text("Today/V134/HomeV134Cards.swift"),
              let a = cards.range(of: "struct TodaysFilmSheetV134"), let b = cards.range(of: "struct FeedPhotoPendingV55") else { return }
        let sheet = String(cards[a.lowerBound..<b.lowerBound])
        #expect(!sheet.contains("Spacer(minLength: 0)"))
        #expect(sheet.contains("LTCloseButton"))
        #expect(home.contains("TodaysFilmSheetV134(status: status, onShoot: { shoot() })\n                .ltSheet()"))
    }

    @Test("銀の グラデの 字を やめた(見出し ・ 夜の 数字 ・ シートの 数字 ・ GOOD MORNING)")
    func noSilverGradient() {
        guard let theme = Stage53Source.text("DesignSystem/LTTheme.swift"), let gm = Stage53Source.text("Today/V134/MorningNightV134.swift"),
              let cards = Stage53Source.text("Today/V134/HomeV134Cards.swift"),
              let a = theme.range(of: "struct DisplayTitle"), let b = theme.range(of: "struct DateStamp") else { return }
        #expect(!String(theme[a.lowerBound..<b.lowerBound]).contains("LinearGradient"))
        #expect(!gm.contains("LinearGradient(colors: [.white, LTColor.tagGray]"))
        #expect(!gm.contains("LinearGradient(colors: [Color(hex6: 0xDADADF), LTColor.tagGray]"))
        #expect(!cards.contains("LinearGradient(colors: [.white, LTColor.tagGray]"))
    }

    @Test("友だちの 写真:来る までは 読みこみの 形(待った 時間 ・ 日付は 写真が 出てから)・ 5秒で LTErrorRow")
    func photoLoadingState() {
        guard let cards = Stage53Source.text("Today/V134/HomeV134Cards.swift") else { return }
        #expect(cards.contains("FeedPhotoPendingV55(locked: !p.opened"))
        #expect(cards.contains("if p.opened, shownImage != nil || p.video != nil, !peeking, let c = p.captured {\n                    WaitedBadgeV171"))
        #expect(cards.contains("LoadingRulesV171.timeout") && cards.contains("LTErrorRow {") && cards.contains("LTSpinner()"))
    }

    @Test("GOOD MORNING:まんなかに 鍵つきの 束 ・ 説明は 1行(同じ ことを 2回 言わない)")
    func goodMorningSource() {
        guard let gm = Stage53Source.text("Today/V134/MorningNightV134.swift") else { return }
        #expect(gm.contains("bundle(width:"))
        #expect(gm.contains("GoodMorningLayoutV55.lockBadge"))
        #expect(!gm.contains("Text(LTCopy.morningSub)"))
    }
}
