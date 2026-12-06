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

    /// 0人の Home:［撮って招待］・ 3つの 招待 ・ 知りあいかも ・ IDでさがす ・ 上の バーが 重ならない。字は 大きく なって いる
    func testZeroFriendsHomeAtAX2() throws {
        let app = launch(Self.signedIn)
        let story = app.buttons["ストーリーに貼る"].firstMatch
        try XCTSkipUnless(story.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(2)
        // 大きな 文字では 縦に のびるので、上から 順に 画面に 出して となり どうしを くらべる。
        // 9:00 まえ(夜)は 舞台 ・［撮って招待］・ 知りあいかも の かわりに 夜の 案内が 出る(ある 物だけ くらべる)
        let seq: [(XCUIElement, String, Bool)] = [
            (app.descendants(matching: .any).matching(NSPredicate(format: "label == '撮って招待'")).element(boundBy: 0), "［撮って招待］", false),
            (story, "ストーリーに貼る", true), (app.buttons["リンクを送る"].firstMatch, "リンクを送る", true), (app.buttons["QRを見せる"].firstMatch, "QRを見せる", true),
            (app.staticTexts["知りあいかも"].firstMatch, "知りあいかも", false), (app.buttons["連絡先から招待"].firstMatch, "連絡先から招待", false),
            (app.buttons["IDでさがす"].firstMatch, "IDでさがす", true),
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
        // 下の フィルムの バーと IDでさがす(いちばん 下まで 送った 時)
        let bar = app.buttons["home.filmBar"].firstMatch
        if bar.exists { XCTAssertLessThanOrEqual(seq[6].0.frame.maxY, bar.frame.minY + 0.5, "IDでさがす が バーに かくれる") }
        // 字が 大きく なって いる(AX2 が きいて いる):タイルの 字(12pt → AX2 で 20pt より 高い)
        XCTAssertGreaterThan(app.staticTexts["QRを見せる"].firstMatch.frame.height, 20, "文字サイズ AX2 で 本文が 大きく ならない")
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
        let apple = app.buttons["Appleでつづける"].firstMatch
        XCTAssertTrue(apple.waitForExistence(timeout: 20))
        sleep(1)
        let heading = app.descendants(matching: .any)["昨日を共有するSNS"].firstMatch
        let hide = app.descendants(matching: .any)["メールはかくす"].firstMatch
        let terms = app.buttons["利用規約"].firstMatch
        XCTAssertTrue(heading.exists && hide.exists && terms.exists)
        assertApart(heading, apple, "見出しと Apple の 丸")
        assertApart(apple, hide, "Apple の 丸と メールはかくす")
        assertApart(hide, terms, "メールはかくす と 利用規約")
        XCTAssertLessThan(heading.frame.maxY, apple.frame.minY)
        XCTAssertLessThanOrEqual(terms.frame.maxY, app.windows.firstMatch.frame.maxY)
        assertInsideWidth(hide, app, "メールはかくす")
    }

    /// 初回設定の 名前:「つぎへ」・ アイコンの 行 ・ 名前の 欄が 重ならない
    func testOnboardingNameAtAX2() throws {
        let app = launch(["-debugOnbStep", "name"] + Self.onboarding)
        let next = app.buttons["つぎへ"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        sleep(2)
        let icon = app.buttons.matching(NSPredicate(format: "label CONTAINS 'アイコンの写真'")).firstMatch
        let field = app.textFields.firstMatch
        XCTAssertTrue(icon.exists && field.exists)
        assertApart(next, icon, "「つぎへ」と アイコンの 行")
        assertApart(next, field, "「つぎへ」と 名前の 欄")
        assertApart(icon, field, "アイコンの 行と 名前の 欄")
        XCTAssertLessThanOrEqual(next.frame.maxY, app.windows.firstMatch.frame.maxY, "「つぎへ」が 画面の 下に 出る")
        assertInsideWidth(icon, app, "アイコンの 行")
    }

    /// 自分の プロフィール:輪と SINCE ・「カバー」と 歯車が 重ならない
    func testMyProfileAtAX2() throws {
        let app = launch(["-debugRoute", "profilebereal"])
        let ring = app.descendants(matching: .any)["profileRing"].firstMatch
        XCTAssertTrue(ring.waitForExistence(timeout: 20))
        sleep(1)
        let since = app.descendants(matching: .any)["profileSince"].firstMatch
        XCTAssertTrue(since.exists)
        assertApart(ring, since, "ガラスの 輪と SINCE")
        let cover = app.buttons["カバーを変える"].firstMatch
        let gear = app.buttons["設定"].firstMatch
        XCTAssertTrue(cover.exists && gear.exists)
        assertApart(cover, gear, "「カバー」と 歯車")
        assertInsideWidth(cover, app, "「カバー」")
        assertInsideWidth(since, app, "SINCE")
    }
}
