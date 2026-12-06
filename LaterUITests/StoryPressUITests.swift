import XCTest

/// F-B-02:ストーリーは 指で おさえて いる 間 だけ 止まる。はなすと また 進む。タップで めくった あとも 自動で 進む。
/// 前の 版は 短い タップでも「止める」が 入った まま もどらず、1回 さわると ストーリーが 進まなく なった。
/// 見本の データ(`-debugRoute yesterday -debugSheet story`):れな 3枚 → あや 3枚 → … 1枚 4.8秒
final class StoryPressUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-debugRoute", "yesterday", "-debugSheet", "story", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle"]
        app.launch()
        return app
    }

    private func photo(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["story.photo"] }
    private func value(_ e: XCUIElement) -> String { e.value as? String ?? "" }
    private func waitUntil(_ predicate: NSPredicate, _ e: XCUIElement, timeout: TimeInterval) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: e)], timeout: timeout) == .completed
    }

    /// 右を タップ → めくれる → さわらずに 待つと 次へ 進む(止まりが のこらない)
    /// → 8秒 おさえる → その 間は 進まない ・ はなしても めくらない → はなすと また 進む
    func testTapTurnsHoldPausesAndReleaseResumes() {
        let app = launch()
        let p = photo(app)
        XCTAssertTrue(p.waitForExistence(timeout: 20), "ストーリーが 出ない")

        let v0 = value(p)
        p.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        let v1 = value(p)
        XCTAssertNotEqual(v1, v0, "右の タップで めくれない(\(v0))")

        // タップの あとも 自動で 進む(前の 版は ここで 止まった まま)
        XCTAssertTrue(waitUntil(NSPredicate(format: "value != %@", v1), p, timeout: 9), "タップで めくった あと 自動で 進まない(\(v1))")
        let v2 = value(p)

        // おさえて いる 間は 進まない(1枚 4.8秒 より 長く おさえる)。はなした 時も めくらない
        p.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 8)
        XCTAssertEqual(value(p), v2, "おさえて いる 間に 進んだ か、はなした 時に めくれた")

        // はなすと また 進む
        XCTAssertTrue(waitUntil(NSPredicate(format: "value != %@", v2), p, timeout: 9), "はなした あと 進まない(\(v2))")
    }

    /// 下に 引くと とじる(おさえて 止める 仕組みが 引く 動きを じゃましない)
    func testSwipeDownCloses() {
        let app = launch()
        let p = photo(app)
        XCTAssertTrue(p.waitForExistence(timeout: 20), "ストーリーが 出ない")
        let start = p.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 360)))
        XCTAssertTrue(waitUntil(NSPredicate(format: "exists == false"), p, timeout: 6), "下に 引いても とじない")
    }
}
