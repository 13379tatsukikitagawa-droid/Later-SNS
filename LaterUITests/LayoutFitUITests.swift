import XCTest

/// 段階5(F-A-01 ・ F-B-03 ・ F-C-02 ・ F-E-04):画面の 大きさが ちがっても 部品が 重ならない。
/// どの シミュレータでも 回せる(SE → Pro Max の 順に 1台ずつ)。部品の 枠(frame)どうしで たしかめる
final class LayoutFitUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    /// Home の 時計を 昼に 止める(夜 0:00〜9:00 に 回すと 消灯の 層が 出て 中身が 読めない)
    private static let signedIn = ["-debugClock", "12:00:00", "-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]
    private static let onboarding = ["-isSetupCompleted", "NO", "-onboardingCompleted", "NO", "-debugName", "たつき"]

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += args
        app.launch()
        return app
    }

    private func assertApart(_ a: XCUIElement, _ b: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let fa = a.frame, fb = b.frame
        XCTAssertFalse(fa.insetBy(dx: 0.5, dy: 0.5).intersects(fb.insetBy(dx: 0.5, dy: 0.5)), "\(what) が 重なって いる:\(fa) / \(fb)", file: file, line: line)
    }

    /// F-B-03:Friend 0人の Home。3つの 招待の タイルは「今日の フィルム」の バーより 上(かくれない)
    func testZeroFriendsInviteTilesAboveFilmBar() throws {
        let app = launch(Self.signedIn)
        let tile = app.buttons["ストーリーに貼る"].firstMatch
        try XCTSkipUnless(tile.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(2)
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '今日のフィルム'")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "今日の フィルムの バーが ない")
        XCTAssertLessThanOrEqual(tile.frame.maxY, bar.frame.minY, "招待の タイルが バーに かくれる")
        let cta = app.buttons["撮って招待"].firstMatch
        XCTAssertTrue(cta.exists)
        XCTAssertLessThanOrEqual(cta.frame.maxY, tile.frame.minY)
    }

    /// F-A-01:サインイン。見出しと Apple の 丸、規約の 行は 重ならず、画面の 中
    func testOnboardingSignInFits() throws {
        let app = launch(["-debugOnbStep", "in"] + Self.onboarding)
        let apple = app.buttons["Appleでつづける"].firstMatch
        XCTAssertTrue(apple.waitForExistence(timeout: 20))
        sleep(1)
        let heading = app.descendants(matching: .any)["昨日を共有するSNS"].firstMatch
        XCTAssertTrue(heading.exists)
        assertApart(heading, apple, "見出しと Apple の 丸")
        XCTAssertLessThan(heading.frame.maxY, apple.frame.minY)
        let terms = app.buttons["利用規約"].firstMatch
        XCTAssertTrue(terms.exists)
        XCTAssertLessThanOrEqual(terms.frame.maxY, app.windows.firstMatch.frame.maxY)
    }

    /// F-A-01:名前。「つぎへ」は 入力欄 ・ アイコンの 行に 重ならない(キーボードが 出て いても)
    func testOnboardingNameFits() throws {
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
    }

    /// F-A-01:タグ。「つぎへ」は「+ じぶんで」に 重ならない
    func testOnboardingTagFits() throws {
        let app = launch(["-debugOnbStep", "tag"] + Self.onboarding)
        let next = app.buttons["つぎへ"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        sleep(1)
        let own = app.buttons["+ じぶんで"].firstMatch
        XCTAssertTrue(own.exists)
        assertApart(next, own, "「つぎへ」と「+ じぶんで」")
        XCTAssertLessThan(own.frame.maxY, next.frame.minY)
    }

    /// F-C-02:撮影。はじめての 案内は 1つだけ(シャッターの 上の 吹き出しは 出さない)・タグの 列は シャッターに かからない
    func testCaptureOneHintAndTagsClearShutter() throws {
        let app = launch(["-debugRoute", "capture"])
        let shutter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '長押しで撮る。'")).firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 20))
        sleep(3)                                                   // 案内が 出る なら 1.3秒で 出る
        XCTAssertFalse(app.staticTexts["長押しで 撮る"].exists, "シャッターの 上の 吹き出しが 出て いる")
        let chip = app.buttons["#エモい"].firstMatch
        XCTAssertTrue(chip.exists)
        assertApart(chip, shutter, "タグと シャッター")
        XCTAssertLessThan(chip.frame.maxY, shutter.frame.minY)
    }

    /// F-E-04:自分の プロフィール。輪は SINCE の 字に 重ならない・「カバー」と 歯車は 12pt 以上 はなれる
    func testProfileRingAndCoverChipFit() throws {
        let app = launch(["-debugRoute", "profilebereal"])
        let ring = app.descendants(matching: .any)["profileRing"].firstMatch
        XCTAssertTrue(ring.waitForExistence(timeout: 20))
        sleep(1)
        let since = app.descendants(matching: .any)["profileSince"].firstMatch
        XCTAssertTrue(since.exists)
        XCTAssertGreaterThanOrEqual(ring.frame.width, 120, "profileRing が ガラスの 輪(160pt × k)で なく 写真(100pt)を 測って いる")
        assertApart(ring, since, "ガラスの 輪と SINCE")
        XCTAssertLessThanOrEqual(ring.frame.maxX, app.windows.firstMatch.frame.maxX - 8 + 0.5, "輪が 右へ はみ出す")
        let cover = app.buttons["カバーを変える"].firstMatch
        let gear = app.buttons["設定"].firstMatch
        XCTAssertTrue(cover.exists && gear.exists)
        XCTAssertGreaterThanOrEqual(gear.frame.minX - cover.frame.maxX, 12 - 0.5, "「カバー」と 歯車が 近すぎる")
        XCTAssertEqual(cover.frame.midY, gear.frame.midY, accuracy: 2, "「カバー」が 歯車と 同じ 列に ない")
    }
}
