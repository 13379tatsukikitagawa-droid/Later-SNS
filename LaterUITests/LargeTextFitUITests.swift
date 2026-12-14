import XCTest

/// 段階6(F-Z-02):文字サイズ AX2(accessibility2)で 主な 画面の 部品が 重ならない。
/// シミュレーターは 1台(iPhone 16)なので、部品の 枠(frame)どうしの 交わりで たしかめる。
/// AX2 は 起動引数で 入れる(`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL`)
final class LargeTextFitUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let ax2 = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let signedIn = ["-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]
    private static let onboarding = ["-isSetupCompleted", "NO", "-onboardingCompleted", "NO", "-debugName", "たつき"]

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += args + Self.ax2
        app.launch()
        return app
    }

    private func assertApart(_ a: XCUIElement, _ b: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let fa = a.frame, fb = b.frame
        XCTAssertFalse(fa.insetBy(dx: 0.5, dy: 0.5).intersects(fb.insetBy(dx: 0.5, dy: 0.5)), "\(what) が 重なって いる:\(fa) / \(fb)", file: file, line: line)
    }

    private func assertInsideWidth(_ e: XCUIElement, _ app: XCUIApplication, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let w = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(e.frame.minX, w.minX - 0.5, "\(what) が 左に はみ出す", file: file, line: line)
        XCTAssertLessThanOrEqual(e.frame.maxX, w.maxX + 0.5, "\(what) が 右に はみ出す", file: file, line: line)
    }

    /// 0人の Home(S116):見出し ・ さがす 欄 ・ 招待 ・ 上の バーが 重ならない。字は 大きく なって いる
    func testZeroFriendsHomeAtAX2() throws {
        let app = launch(Self.signedIn + ["-debugClock", "12:00:00"])      // S116:招待の 行は 9:00〜24:00(夜は 白い ボタン 1つ)
        let cta = app.buttons["home.zero.invite"].firstMatch
        try XCTSkipUnless(cta.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(2)
        // 9:00 まえ(夜)は 見出しと 枠の かわりに 夜の 案内が 出る(ある 物だけ くらべる)
        let seq: [(XCUIElement, String, Bool)] = [
            (app.staticTexts["Find your people"].firstMatch, "見出し", false),
            (app.buttons["home.zero.search"].firstMatch, "さがす 欄", false),
            (cta, "招待", true),
        ]
        var prev: (XCUIElement, String)?
        for (e, name, required) in seq {
            if !e.exists && !required { continue }
            reveal(e, in: app)
            XCTAssertTrue(e.exists, "\(name) が ない")
            assertInsideWidth(e, app, name)
            if let p = prev, p.0.exists { assertApart(p.0, e, "\(p.1) と \(name)") }
            prev = (e, name)
        }
        let bar = app.buttons["home.filmBar"].firstMatch
        if bar.exists, let last = prev { XCTAssertLessThanOrEqual(last.0.frame.maxY, bar.frame.minY + 0.5, "\(last.1) が バーに かくれる") }
        // 字が 大きく なって いる(AX2 が きいて いる):見出しの 下の 1行(14.5pt → AX2 で 20pt より 高い)か 夜の 1行
        let small = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '9:00'")).firstMatch
        if small.exists { XCTAssertGreaterThan(small.frame.height, 20, "文字サイズ AX2 で 本文が 大きく ならない") }
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        let bell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '通知'")).firstMatch
        let profile = app.buttons["プロフィール"].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 5) && profile.exists)
        assertApart(bell, profile, "通知と プロフィール")
    }

    /// 見えるまで 上に すこしずつ 送る(下の バーに かくれない 所まで)
    private func reveal(_ e: XCUIElement, in app: XCUIApplication) {
        let limit = app.windows.firstMatch.frame.maxY - 160
        for _ in 0..<8 {
            if e.exists, e.frame.minY > 60, e.frame.maxY < limit { return }
            app.swipeUp(velocity: .slow)
        }
    }

    /// 初回設定の サインイン:見出し ・ Apple の 丸 ・ メールはかくす ・ 規約が 重ならず、画面の 中
    func testOnboardingSignInAtAX2() throws {
        let app = launch(["-debugOnbStep", "in"] + Self.onboarding)
        let apple = app.buttons["Appleで続ける"].firstMatch
        XCTAssertTrue(apple.waitForExistence(timeout: 20))
        sleep(1)
        let heading = app.descendants(matching: .any)["昨日を共有するSNS"].firstMatch
        let hide = app.descendants(matching: .any)["メールは隠す"].firstMatch
        let terms = app.buttons["利用規約"].firstMatch
        XCTAssertTrue(heading.exists && hide.exists && terms.exists)
        assertApart(heading, apple, "見出しと Apple の 丸")
        assertApart(apple, hide, "Apple の 丸と メールはかくす")
        assertApart(hide, terms, "メールはかくす と 利用規約")
        XCTAssertLessThan(heading.frame.maxY, apple.frame.minY)
        XCTAssertLessThanOrEqual(terms.frame.maxY, app.windows.firstMatch.frame.maxY)
        assertInsideWidth(hide, app, "メールは隠す")
    }

    /// 初回設定の 名前:「つぎへ」・ チェキ(アイコンの 写真を えらぶ)・ 名前の 欄が 重ならない
    func testOnboardingNameAtAX2() throws {
        let app = launch(["-debugOnbStep", "name"] + Self.onboarding)
        let next = app.buttons["次へ"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        sleep(2)
        let icon = app.buttons["ob.cheki"].firstMatch                       // 2026-12-08:アイコンの 行は 消した。チェキ = アイコンの 写真を えらぶ ボタン
        XCTAssertEqual(icon.label, "アイコンの写真を選ぶ")
        let field = app.textFields.firstMatch
        XCTAssertTrue(icon.exists && field.exists)
        assertApart(next, icon, "「つぎへ」と チェキ")
        assertApart(next, field, "「つぎへ」と 名前の 欄")
        assertApart(icon, field, "チェキと 名前の 欄")
        XCTAssertLessThanOrEqual(next.frame.maxY, app.windows.firstMatch.frame.maxY, "「つぎへ」が 画面の 下に 出る")
        assertInsideWidth(icon, app, "チェキ")
    }

    /// 自分の プロフィール:輪と SINCE ・ 右上の［友だち］と 歯車が 重ならない
    func testMyProfileAtAX2() throws {
        let app = launch(["-debugRoute", "profilebereal"])
        let ring = app.descendants(matching: .any)["profileRing"].firstMatch
        XCTAssertTrue(ring.waitForExistence(timeout: 20))
        sleep(1)
        let since = app.descendants(matching: .any)["profileSince"].firstMatch
        XCTAssertTrue(since.exists)
        assertApart(ring, since, "ガラスの 輪と SINCE")
        let friends = app.buttons["profile.friends"].firstMatch
        let gear = app.buttons["設定"].firstMatch
        XCTAssertTrue(friends.exists && gear.exists)
        assertApart(friends, gear, "［友だち］と 歯車")
        assertInsideWidth(friends, app, "［友だち］")
        assertInsideWidth(gear, app, "歯車")
        assertInsideWidth(since, app, "SINCE")
    }

    /// S116B:Trip 0件を AX2 で:［Tripをつくる］と［QRを読む］が 重ならず、画面の 中(参加は たてに ならぶ)
    func testTripEmptyAtAX2() throws {
        let app = launch(["-debugRoute", "yesterday", "-debugTab", "1", "-debugTrips", "none", "-debugClock", "12:00:00"])
        let card = app.buttons["trip.empty.card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20), "Trip 0件の 券が ない")
        sleep(1)
        let join = app.buttons["trip.empty.join.qr"].firstMatch, link = app.buttons["trip.empty.join.link"].firstMatch
        XCTAssertTrue(join.exists && link.exists, "参加の 2枚の タイルが ない")
        assertApart(join, link, "［QRを読む］と［リンク・KEY］")
        assertInsideWidth(card, app, "券")
        assertApart(card, join, "券と［QRを読む］")
        assertInsideWidth(join, app, "［QRを読む］")
    }

    /// 段階47:公開垢の 相手の プロフィール。線の「フォロー」と ライムの「友だちに追加」(a4df32c で「友だち申請」から 改名)が 重ならず 画面の 中
    func testPublicProfileButtonsFit() throws {
        let app = launch(["-debugRoute", "friendprofile", "-debugRel", "none", "-debugVis", "public", "-debugRecent", "4"])
        let follow = app.buttons["profile.follow"].firstMatch
        XCTAssertTrue(follow.waitForExistence(timeout: 20), "フォローの ボタンが ない")
        let request = app.buttons["友達に追加"].firstMatch
        XCTAssertTrue(request.exists, "友だちに追加の ボタンが ない")
        assertApart(follow, request, "フォローと 友だちに追加")
        XCTAssertGreaterThanOrEqual(follow.frame.height, 44)
        assertInsideWidth(follow, app, "フォロー")
        assertInsideWidth(request, app, "友達に追加")
    }

    /// 段階47:鍵 → 公開 の 確認(4行 + ボタン)が 画面の 中に 入り、ボタンが 押せる 大きさ
    func testVisibilityConfirmFits() throws {
        let app = launch(["-debugRoute", "visibility", "-debugVisTarget", "public"])
        let confirm = app.buttons["visibility.confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 20), "確認の ボタンが ない")
        let pub = app.buttons["visibility.public"].firstMatch, priv = app.buttons["visibility.private"].firstMatch
        XCTAssertTrue(pub.exists && priv.exists)
        assertApart(pub, priv, "鍵と 公開")
        XCTAssertLessThanOrEqual(confirm.frame.maxY, app.windows.firstMatch.frame.maxY, "確認の ボタンが 画面の 外")
        XCTAssertGreaterThanOrEqual(confirm.frame.height, 44)
        assertInsideWidth(confirm, app, "確認の ボタン")
    }
    /// S118I:文字サイズ AX2 でも 人の ページの 名前 ・ 主ボタン ・ とじるが 重ならず 画面の 中(主ボタンは 押せる)
    func testPersonPageAtAX2() throws {
        let app = launch(["-debugRoute", "friendscan", "-debugScanFound", "incoming"])
        let primary = app.buttons["personPage.primary"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout: 25), "人の ページが 出ない")
        sleep(1)
        XCTAssertTrue(primary.isHittable, "主ボタンが 押せない")
        assertInsideWidth(primary, app, "主ボタン")
        XCTAssertLessThanOrEqual(primary.frame.maxY, app.windows.firstMatch.frame.maxY - 20, "主ボタンが ホームの バーに かかる")
        let name = app.staticTexts["personPage.name"].firstMatch
        XCTAssertTrue(name.exists, "名前が ない")
        assertInsideWidth(name, app, "名前")
        assertApart(name, primary, "名前と 主ボタン")
        let close = app.buttons["personPage.close"].firstMatch
        XCTAssertTrue(close.exists, "とじるが ない")
        assertApart(close, name, "とじると 名前")
    }

    /// S118P:AX2 でも まだの 写真の 白い ボタンは 押せて 写真の 中(字が 大きく なっても はみ出さない)
    func testLockedYesterdayAtAX2() throws {
        let app = launch(Self.signedIn + ["-debugRoute", "lockeds118", "-debugLockedFocus", "own", "-debugClock", "12:00:00"])
        let shoot = app.buttons["home.yesterday.shoot"].firstMatch
        XCTAssertTrue(shoot.waitForExistence(timeout: 25), "白い ボタンが ない")
        sleep(1)
        XCTAssertTrue(shoot.isHittable, "白い ボタンが 押せない")
        XCTAssertGreaterThanOrEqual(shoot.frame.height, 44, "白い ボタンの 当たりが 小さい")
        assertInsideWidth(shoot, app, "白い ボタン")
        let card = app.descendants(matching: .any)["home.yesterday.locked"].firstMatch
        if card.exists { XCTAssertTrue(card.frame.insetBy(dx: -0.5, dy: -0.5).contains(shoot.frame), "白い ボタンが 写真の 外に 出る") }
    }
}
