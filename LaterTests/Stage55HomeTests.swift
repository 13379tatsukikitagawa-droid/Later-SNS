import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階55(監査 3-A ・ 2-5 の Home):オフラインの 帯で バーを 動かさない ・ 数の 丸を 1色に ・ タブの 色 ・ 左右の 余白 16 ・
// 写真の 読みこみ / 失敗 ・ 上の ふち ・ フィルムの 帯の 札 ・ シートを 中身の 高さに ・ 銀の グラデを 白に ・ まだの 人を 1列に。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage53Source と 同じ)。

struct Stage55HomeTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ h: Int, _ m: Int) -> Date { tokyo.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: h, minute: m))! }

    // MARK: フィルムの 帯

    @Test("帯:夜は 数字も コマも 出さない(まんなかの 消灯の チェキと 食いちがわない)・ 読み上げも 枚数を 言わない")
    func filmBarNight() {
        let night = HomeV134Rules.filmStatus(shots: 2, now: at(8, 30), calendar: tokyo)
        #expect(!HomeV134Rules.filmBarShowsNumber(night))
        #expect(!HomeV134Rules.filmBarShowsFrames(night))
        for i in 0..<3 { #expect(!HomeV134Rules.filmBarFrameUsed(i, shots: 2, status: night)) }
        let spokenNight = HomeV134Rules.filmAccessibilityValue(night, shots: 2, now: at(8, 30))
        #expect(!spokenNight.contains("枚") && spokenNight.contains("30分"))
        let day = HomeV134Rules.filmStatus(shots: 2, now: at(13, 0), calendar: tokyo)
        #expect(HomeV134Rules.filmBarShowsNumber(day))
        #expect(HomeV134Rules.filmBarShowsFrames(day))
        #expect(HomeV134Rules.filmAccessibilityValue(day, shots: 2, now: at(13, 0)).hasSuffix(HomeV134Rules.spokenProgress(1, of: 3)))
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

    @Test("フィードの 上の 余白:バーの 下から 10(iOS 26 でも 同じ ・ システムの 上の ふちは 消して グラデ 1つ)")
    func feedTopBar() {
        let safeTop: CGFloat = 59
        #expect(HomeV134Rules.feedTopPadding(safeTop: safeTop) == safeTop + HomeV134Rules.topBarRow + 10)
        guard let home = Stage53Source.text("Today/V134/HomeV134View.swift") else { return }
        #expect(home.contains(".scrollEdgeEffectHidden(true, for: .top)"))
        #expect(!home.contains("safeAreaBar(edge: .top"))
    }

    @Test("上の グラデ:バーの 列の 下まで ほぼ 黒(スクロールした 見出しが バーの 下で 読めない)・ その 下で 0 へ")
    func headerScrim() {
        for safeTop: CGFloat in [0, 20, 59, 62] {          // ホームボタンの 機種 ・ SE ・ iPhone 16
            let s = HomeV134Rules.headerScrim(safeTop: safeTop)
            let h = safeTop + HomeV134Rules.headerScrimHeight
            #expect(s.first?.opacity ?? 0 >= 0.95 && s.last?.opacity == 0)
            #expect(zip(s, s.dropFirst()).allSatisfy { $0.opacity >= $1.opacity && $0.location < $1.location })
            // バーの 列の 下(safeTop + topBarRow)までは 0.95 より 濃い
            let solidUntil = s.filter { $0.opacity >= 0.95 }.map(\.location).max() ?? 0
            #expect(solidUntil * h >= safeTop + HomeV134Rules.topBarRow - 0.5)
        }
        #expect(HomeV134Rules.headerScrimHeight > HomeV134Rules.topBarRow)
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

    // MARK: 友だちの 写真の 読みこみ

    @Test("写真が まだ 無い 時:取って いる 間は 失敗と 言わない ・ 失敗は 本当に とれなかった 時 だけ ・ 電波なし ・ フィードごとの 失敗は 写真ごとに 並べない")
    func photoLoadRules() {
        typealias R = FeedPhotoLoadRulesV55
        // 起動 直後の 長い 取得(ensureMe → … → loadImages)の 間は 何秒 たっても ぐるぐる
        #expect(R.state(hasKey: true, offline: false, feedFailed: false, loading: true, photoFailed: false, idleTimedOut: false) == .loading)
        #expect(R.state(hasKey: true, offline: false, feedFailed: false, loading: true, photoFailed: true, idleTimedOut: true) == .loading)
        // 取得が 終わって この 写真が とれなかった → ［もう一度］
        #expect(R.state(hasKey: true, offline: false, feedFailed: false, loading: false, photoFailed: true, idleTimedOut: false) == .failed)
        // 何も 取って いない まま 来ない(ディスクの 絵が 読めない など)→ 時間で ［もう一度］
        #expect(R.state(hasKey: true, offline: false, feedFailed: false, loading: false, photoFailed: false, idleTimedOut: true) == .failed)
        #expect(R.state(hasKey: true, offline: false, feedFailed: false, loading: false, photoFailed: false, idleTimedOut: false) == .loading)
        // 電波なし ・ フィードごと 読めない ・ 取りに 行けない 写真は 静かな 絵(上の 帯 / 行が 知らせる)
        #expect(R.state(hasKey: true, offline: true, feedFailed: false, loading: false, photoFailed: true, idleTimedOut: true) == .quiet)
        #expect(R.state(hasKey: true, offline: false, feedFailed: true, loading: false, photoFailed: false, idleTimedOut: true) == .quiet)
        #expect(R.state(hasKey: false, offline: false, feedFailed: false, loading: false, photoFailed: false, idleTimedOut: true) == .quiet)
    }

    @Test("人の 丸の 色:Home の 丸(LTAvatar)と 押して ひらく 画面(HomeV134Parts.color)で 同じ 人は 同じ 色")
    func avatarColorMatches() {
        for (name, id) in [("れな", "rena"), ("あや", "aya"), ("そら", ""), ("you", "")] {
            #expect(HomeV134Parts.color(name, id: id) == LTAvatarRules.color(for: LTAvatarRules.key(name: name, id: id)))
        }
        #expect(HomeV134Parts.color("ひなた") == LTAvatarRules.color(for: "ひなた"))
        #expect(LTAvatarRules.palette.contains(HomeV134Parts.color("ゆい")))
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
        #expect(home.contains("LTCircleButton(systemImage: \"bell.fill\""))     // 段階76:ぬりの ベル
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

    @Test("友だちの 写真:来る までは 読みこみの 形(待った 時間 ・ 日付は 写真が 出てから)・ 状態は FriendFeedStore から ・ めくると 待ちなおす")
    func photoLoadingState() {
        guard let cards = Stage53Source.text("Today/V134/HomeV134Cards.swift"), let store = Stage53Source.text("CloudKit/FriendFeedStore.swift") else { return }
        #expect(cards.contains("FeedPhotoPendingV55(locked: !p.opened, key: p.id, imageKey: p.imageKey)\n                        .id(p.id)"))
        #expect(cards.contains("if p.opened, shownImage != nil || p.video != nil, !peeking, let c = p.captured {\n                    WaitedBadgeV171"))
        #expect(cards.contains("FeedPhotoLoadRulesV55.state(") && cards.contains("LTErrorRow {") && cards.contains("LTSpinner()"))
        #expect(cards.contains("store.retryPhoto(imageKey)"))
        #expect(!cards.contains("refresh(\"写真をもう一度\")"))          // ［もう一度］は 取得中に 捨てられる refresh を 直に 呼ばない
        #expect(store.contains("photoFailed.insert(k)") && store.contains("func retryPhoto("))
    }

    @Test("GOOD MORNING:並びは s59 に まかせる(説明の 2行を のこす ・「1枚撮るたびに1枚」を 言う)・ 字は 白 1色")
    func goodMorningSource() {
        guard let gm = Stage53Source.text("Today/V134/MorningNightV134.swift") else { return }
        #expect(gm.contains("Text(LTCopy.morningSub)"))
        #expect(!gm.contains("GoodMorningLayoutV55"))
        #expect(LTCopy.morningSub.contains("1枚撮るたびに"))
    }
}

// MARK: - 段階78(監査 v77):Friends の 画面は 1つ ・ 0人の 知り合いかも ・ 夜を 静かに ・ 引っぱって 読みなおす ・ Trip の 題

struct Stage78HomeAuditTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ h: Int, _ m: Int) -> Date { tokyo.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: h, minute: m))! }

    @Test("夜の フィルムの 帯は 題 だけ(送れて いない 写真が ある 時は 理由の 1行を 出す)・ 昼は 下の 行も")
    func filmBarNightTitleOnly() {
        let night = HomeV134Rules.filmStatus(shots: 0, now: at(0, 30), calendar: tokyo)
        #expect(!HomeV134Rules.filmBarShowsSubLine(night, pending: false))
        #expect(HomeV134Rules.filmBarShowsSubLine(night, pending: true))
        let day = HomeV134Rules.filmStatus(shots: 1, now: at(13, 0), calendar: tokyo)
        #expect(HomeV134Rules.filmBarShowsSubLine(day, pending: false))
    }

    @MainActor @Test("浮いた シート(iOS 26)は ホームバーの ぶんを 足さない ・ それより 前は 足す(下の 行が 切れない)")
    func floatingSheetInset() {
        if #available(iOS 26.0, *) { #expect(SheetFitsContent.floatingBottomInset == 0) }
        else { #expect(SheetFitsContent.floatingBottomInset == SheetFitsContent.bottomInset) }
    }

    @Test("0人の Home の 知り合いかもの 列:44〜52pt ・ 入る 高さの 計算に 入る ・ いない 時は 前の 手がかりの 字")
    func zeroSuggestRowFits() {
        typealias L = ZeroFriendsLayoutV172
        #expect(L.suggestRowHeight >= 44 && L.suggestRowHeight <= 52)
        let m = L.metrics(available: 600, width: 390)
        #expect(L.content(m, suggestRow: true) - L.content(m) == L.suggestRowHeight - L.hintHeight)
        // 小さな 画面(SE)でも 列を 入れて 入る(入らない 時は 封筒が 縮む)
        for h in [440.0, 520.0, 600.0] as [CGFloat] {
            let r = L.metrics(available: h, width: 375, suggestRow: true)
            #expect(L.required(r, suggestRow: true) <= h + 0.5 || r.k <= L.floorK + 0.001, "H \(h)")
            #expect(r.k <= L.metrics(available: h, width: 375).k + 0.001)
        }
    }

    @Test("ソース:Home の［+ さがす］・ お知らせの 人の 印は Friends の 画面 1つへ ・ 夜の 1行と ぼかした 0人の 層は 出さない ・ 引っぱって 読みなおす")
    func wiring() throws {
        guard let home = Stage57Source.code("Today/V134/HomeV134View.swift"), let host = Stage57Source.code("Today/V64/HomeV64Host.swift"),
              let friends = Stage57Source.code("Today/V64/FriendsV68View.swift"), let hub = Stage57Source.code("Today/V64/TripHubView.swift"),
              let inbox = Stage57Source.code("Today/V64/InboxV108View.swift") else { return }
        #expect(!home.contains("FriendsSheetV134") && !home.contains("showFriends") && home.contains("Button { actions.openFriends() } label:"))
        #expect(!host.contains("FriendsSheetV134") && host.contains("DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { src.layerActions.openFriends() }"))
        #expect(!FileManager.default.fileExists(atPath: Stage03aSource.root.appendingPathComponent("Today/V134/FriendsSheetV134.swift").path))
        // 前の シートに あった 物は Friends の 画面へ
        #expect(friends.contains("ContactsRowV147()") && friends.contains("ContactInviteV144View(") && friends.contains("LoadFailedBarV170"))
        #expect(friends.contains(".appleReconnectOnFriendsOpen()") && friends.contains(".friendActionNoticeHostV165(.aboveBars(12), center: toastCenter)"))
        // 夜
        #expect(!home.contains("LTCopy.nightInviteLine") && home.contains("if invite && noFriends { LTColor.bg"))
        #expect(home.contains("HomeV134Rules.filmBarShowsSubLine(status, pending: pending != nil)"))
        // 引っぱって 読みなおす(Home は 夜 ・ 0人では 付けない)。段階92:Home の 引っぱりは みんなの 投稿(ひらく 時と 一覧の 中で 読みなおす)
        #expect(!home.contains(".ltRefreshable(feedRefresh)") && home.contains("onRefresh: feedRefresh") && home.contains("guard !night && !noFriends else { return nil }"))
        #expect(friends.contains(".ltRefreshable(") && hub.contains(".ltRefreshable(onRefresh)") && inbox.contains(".ltRefreshable("))
        // Trip の 一覧に 大きな 題を 出さない
        #expect(!hub.contains("DisplayTitle(") && !home.contains("title: \"Trip\""))
    }
}
