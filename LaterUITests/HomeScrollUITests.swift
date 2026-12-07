import XCTest

/// 段階22(F-Z-21):本物の Home(HomeV64Host → HomeV134View)で、上の かたまりから なぞっても たてに スクロール する。
/// 前は `-debugRoute home`(古い HomeV64View)を 開いて いたので、今の Home を 見て いなかった(古い 画面は 消した)。
/// Friend 0人の Home は まんなかの 舞台(v169 ・ DragGesture(minimumDistance: 0) を simultaneousGesture で 付けて いる)の 上から なぞっても
/// 下の「知りあいかも」まで 動くかを たしかめる。舞台の 動きは 変えない(質問4 待ち)。
/// 時計は 昼(12:00)に 止める(夜 0:00〜9:00 は 消灯の 層が 出る)。この クラス だけ 回す:`-only-testing:LaterUITests/HomeScrollUITests`
final class HomeScrollUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let signedIn = ["-debugClock", "12:00:00", "-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]

    /// 本物の Home を ひらき、Friend 0人の 舞台が 出るまで 待つ(この 端末の アカウントに Friend が いれば とばす)
    private func launchZeroFriendsHome() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += Self.signedIn
        app.launch()
        let cta = app.buttons["撮って招待"].firstMatch
        try XCTSkipUnless(cta.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(2)
        return app
    }

    private func assertScrolls(from dx: CGFloat, _ dy: CGFloat, file: StaticString = #filePath, line: UInt = #line) throws {
        let app = try launchZeroFriendsHome()
        let target = app.staticTexts["知りあいかも"].firstMatch           // 舞台より 下の 見出し
        XCTAssertTrue(target.waitForExistence(timeout: 8), "「知りあいかも」が 見つからない", file: file, line: line)
        let before = target.frame.minY
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: max(0.06, dy - 0.32))))
        sleep(1)
        XCTAssertLessThan(target.frame.minY, before - 40, "舞台の 上から なぞっても たてに スクロール しなかった (dx \(dx), dy \(dy))", file: file, line: line)
    }

    /// 段階22 で 本物の Home に 向けて 見つかった こと:舞台の 上から 始めた スワイプは 今は スクロールに ならない
    /// (舞台の DragGesture(minimumDistance: 0) が 先に とる。舞台の 下から なら 動く = testScrollFromBelowStage)。
    /// 直すには v169 の 舞台の 指の 動きに さわる ので 質問4 の 答え 待ち。それまでは「わかって いる 失敗」として 記録し、
    /// 直った 時は ここが 失敗に なって 知らせる(strict)。答えの あと XCTExpectFailure を 外す
    private static let stageIssue = "F-Z-21:v169 の 舞台の DragGesture(minimumDistance: 0) が スクロールを 止める(質問4 待ち)"

    /// 舞台の まんなか(チェキの 上)
    func testScrollFromStageCenter() throws { XCTExpectFailure(Self.stageIssue); try assertScrolls(from: 0.50, 0.40) }
    /// 舞台の 左右(散らばった チェキの 上)
    func testScrollFromStageLeft() throws { XCTExpectFailure(Self.stageIssue); try assertScrolls(from: 0.15, 0.35) }
    func testScrollFromStageRight() throws { XCTExpectFailure(Self.stageIssue); try assertScrolls(from: 0.85, 0.35) }
    /// くらべる 物:舞台より 下(招待の タイルの あたり)から なぞる
    func testScrollFromBelowStage() throws { try assertScrolls(from: 0.50, 0.80) }
}
