import XCTest

/// 段階22(F-Z-21):本物の Home(HomeV64Host → HomeV134View)で、上の かたまりから なぞっても たてに スクロール する。
/// 前は `-debugRoute home`(古い HomeV64View)を 開いて いたので、今の Home を 見て いなかった(古い 画面は 消した)。
/// Friend 0人の Home(S116:Lattagにいる人)は 上の 題 ・ さがす 欄 ・ 招待の 行の 上から なぞっても たてに 動くかを たしかめる
/// (押せる 物は Button だけ。指の ジェスチャーを 付けない)。Lattag に いる 人は 見本の 12人(`-debugDiscover 12`)で 画面より 長く する
/// (サーバーに つながらない 時の 短い 画面は スクロール しない)。
/// 時計は 昼(12:00)に 止める(夜 0:00〜9:00 は 消灯の 層が 出る)。この クラス だけ 回す:`-only-testing:LaterUITests/HomeScrollUITests`
final class HomeScrollUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let signedIn = ["-debugClock", "12:00:00", "-debugDiscover", "12", "-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]

    /// 本物の Home を ひらき、Friend 0人の 舞台が 出るまで 待つ(この 端末の アカウントに Friend が いれば とばす)
    private func launchZeroFriendsHome() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += Self.signedIn
        app.launch()
        let cta = app.buttons["home.zero.invite"].firstMatch
        try XCTSkipUnless(cta.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(2)
        return app
    }

    private func assertScrolls(from dx: CGFloat, _ dy: CGFloat, file: StaticString = #filePath, line: UInt = #line) throws {
        let app = try launchZeroFriendsHome()
        let target = app.buttons["home.zero.invite"].firstMatch            // S116:招待の 行
        XCTAssertTrue(target.waitForExistence(timeout: 8), "招待の 行が 見つからない", file: file, line: line)
        let before = target.frame.minY
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: max(0.06, dy - 0.32))))
        sleep(1)
        XCTAssertLessThan(target.frame.minY, before - 40, "枠の 上から なぞっても たてに スクロール しなかった (dx \(dx), dy \(dy))", file: file, line: line)
    }

    /// v172 で 舞台(v169 の DragGesture)を 消したので、前の「わかって いる 失敗」(XCTExpectFailure)は 外した
    /// ひもの あたり(まんなか)
    func testScrollFromStageCenter() throws { try assertScrolls(from: 0.50, 0.40) }
    /// 左の チェキ ・ 右の 空き枠の 上
    func testScrollFromStageLeft() throws { try assertScrolls(from: 0.25, 0.45) }
    func testScrollFromStageRight() throws { try assertScrolls(from: 0.75, 0.45) }
    /// くらべる 物:ボタンより 下 から なぞる
    func testScrollFromBelowStage() throws { try assertScrolls(from: 0.50, 0.80) }
}

/// 段階65:Profile は 起動の あと 手が あいた 時(2.5秒)に 作る。作る 前に 右上の 丸を 押しても その場で 作って 開き、
/// どちらでも 画面の 中に 出て「とじる」で Home に もどれる。この クラス だけ:`-only-testing:LaterUITests/Stage65ProfileOpenUITests`
final class Stage65ProfileOpenUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let signedIn = ["-debugClock", "12:00:00", "-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += Self.signedIn + extra
        app.launch()
        return app
    }

    /// 右上の 丸で Profile を 開き、すべり おわったら 画面の 中 ・「とじる」で もどる
    private func openAndClose(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let avatar = app.buttons["topBar.profile"].firstMatch
        XCTAssertTrue(avatar.waitForExistence(timeout: 25), "右上の 丸が ない", file: file, line: line)
        avatar.tap()
        let send = app.buttons["プロフィールを送る"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 8), "Profile が 開かない", file: file, line: line)
        sleep(1)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(send.frame), "Profile が 画面の 中に 来ない \(send.frame)", file: file, line: line)
        let close = app.buttons["とじる"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "「とじる」が ない", file: file, line: line)
        close.tap()
        sleep(1)
        XCTAssertFalse(send.exists, "Home に もどらない", file: file, line: line)
        XCTAssertTrue(avatar.isHittable, "もどった Home の 右上の 丸が 押せない", file: file, line: line)
    }

    /// 作る 前に 押した(先に 作る のを 止めた 起動)
    func testOpensBeforePrebuild() {
        let app = launch(["-debugNoProfilePrebuild", "YES"])
        openAndClose(app)
        openAndClose(app)      // 2回目は 作った 画面を そのまま 使う
    }

    /// 先に 作った あとに 押した
    func testOpensAfterPrebuild() {
        let app = launch()
        XCTAssertTrue(app.buttons["topBar.profile"].firstMatch.waitForExistence(timeout: 25))
        sleep(4)
        openAndClose(app)
    }
}

/// 段階91:友だちの 投稿の 写真 / 動画の 上から なぞっても フィードが たてに スクロール する(前は 写真の 外の 黒い 所 だけ 動いた)。
/// 原因:写真に 付けた `LongPressGesture.sequenced(before: DragGesture(minimumDistance: 0))` の simultaneousGesture が
/// iOS 18 以降 ScrollView の パンより 先に 指を とって いた。長押しは UIKit の 認識(10pt 動いたら 失敗 ・ 同時に 認識)に かえた。
/// 見本の データ(`-debugRoute yesterday`)。この クラス だけ:`-only-testing:LaterUITests/PostMediaScrollUITests`
final class PostMediaScrollUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += extra
        app.launchArguments += ["-debugRoute", "yesterday", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle",
                                "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]
        app.launch()
        return app
    }

    /// 写真の まんなかを おさえて 上へ なぞる → 写真が 上へ 動く(フィードが スクロールした)
    func testDragStartingOnPhotoScrollsFeed() {
        let app = launch()
        let photo = app.descendants(matching: .any)["post.photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 25), "投稿の 写真が ない")
        sleep(3)
        let before = photo.frame.minY
        let start = photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -240)), withVelocity: .fast, thenHoldForDuration: 0.2)
        sleep(1)
        let a = XCTAttachment(screenshot: app.screenshot()); a.lifetime = .keepAlways; add(a)
        XCTAssertLessThan(photo.frame.minY, before - 60, "写真の 上から なぞっても スクロール しなかった(\(before) → \(photo.frame.minY))")
    }

    /// 長押し(0.35秒)で 大きく ひらく → × で とじる。ひらいた あとも なぞれば スクロール する
    func testLongPressOpensViewer() {
        let app = launch()
        let photo = app.descendants(matching: .any)["post.photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 25))
        sleep(3)
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.8)
        let close = app.buttons["postViewer.close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "長押しで 大きく ひらかない")
        close.tap()
        sleep(1)
        XCTAssertFalse(close.exists)
    }
}
