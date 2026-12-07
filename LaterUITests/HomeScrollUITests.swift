import XCTest

/// 段階22(F-Z-21):本物の Home(HomeV64Host → HomeV134View)で、上の かたまりから なぞっても たてに スクロール する。
/// 前は `-debugRoute home`(古い HomeV64View)を 開いて いたので、今の Home を 見て いなかった(古い 画面は 消した)。
/// Friend 0人の Home(v172 B2 ふたりの枠)は 左の チェキ ・ 右の 空き枠 ・ ひもの 上から なぞっても たてに 動くかを たしかめる
/// (押せる 物は Button だけ。指の ジェスチャーを 付けない)。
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
        let cta = app.buttons["友だちをよぶ"].firstMatch
        try XCTSkipUnless(cta.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(2)
        return app
    }

    private func assertScrolls(from dx: CGFloat, _ dy: CGFloat, file: StaticString = #filePath, line: UInt = #line) throws {
        let app = try launchZeroFriendsHome()
        let target = app.buttons["友だちをよぶ"].firstMatch               // 枠より 下の ライムの ボタン
        XCTAssertTrue(target.waitForExistence(timeout: 8), "［友だちをよぶ］が 見つからない", file: file, line: line)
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
