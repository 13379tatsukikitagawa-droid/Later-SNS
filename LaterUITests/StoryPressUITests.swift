import XCTest

/// F-B-02:ストーリーは 指で おさえて いる 間 だけ 止まる。はなすと また 進む。タップで めくった あとも 自動で 進む。
/// 前の 版は 短い タップでも「止める」が 入った まま もどらず、1回 さわると ストーリーが 進まなく なった。
/// 見本の データ(`-debugRoute yesterday -debugSheet story`):れな 3枚 → あや 3枚 → … 1枚 4.8秒
final class StoryPressUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += extra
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
    /// 値が old から かわるまで 待つ(0.1秒 おきに 自分で 読む)。
    /// XCTNSPredicateExpectation は 外れる たびに 画面 全体の 記録を 取るので、重い 時は 1回に 3〜10秒 かかり、
    /// 9秒の 間に 1回 しか 見ない ことが ある(4.8秒で めくれて いても 見のがす)。待つ 長さは 同じ
    private func waitForValueChange(from old: String, _ e: XCUIElement, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        repeat {
            if e.exists, value(e) != old { return true }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < end
        return false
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
        XCTAssertTrue(waitForValueChange(from: v1, p, timeout: 9), "タップで めくった あと 自動で 進まない(\(v1))")
        let v2 = value(p)

        // おさえて いる 間は 進まない(1枚 4.8秒 より 長く おさえる)。はなした 時も めくらない
        p.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 8)
        XCTAssertEqual(value(p), v2, "おさえて いる 間に 進んだ か、はなした 時に めくれた")

        // はなすと また 進む
        XCTAssertTrue(waitForValueChange(from: v2, p, timeout: 9), "はなした あと 進まない(\(v2))")
    }

    /// 段階66:左へ スワイプ = 次の 人 ・ 右へ = 前の 人(Instagram と 同じ)。めくる 間も「story.photo」は 1つ だけ
    func testSwipeSidewaysTurnsPerson() {
        let app = launch()
        let p = photo(app)
        XCTAssertTrue(p.waitForExistence(timeout: 20), "ストーリーが 出ない")
        let first = p.label
        let right = p.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.55))
        right.press(forDuration: 0.05, thenDragTo: right.withOffset(CGVector(dx: -280, dy: 0)))
        XCTAssertTrue(waitForLabelChange(from: first, p, timeout: 5), "左へ スワイプしても 次の 人に ならない(\(first))")
        let second = p.label
        let left = p.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.55))
        left.press(forDuration: 0.05, thenDragTo: left.withOffset(CGVector(dx: 280, dy: 0)))
        XCTAssertTrue(waitForLabelChange(from: second, p, timeout: 5), "右へ スワイプしても 前の 人に もどらない(\(second))")
        XCTAssertEqual(p.label, first, "右へ スワイプで 前の 人に もどらない")
        XCTAssertTrue(p.exists, "横に めくると とじて しまう")
    }

    /// 名前(ラベル)が old から かわるまで 待つ(0.1秒 おき)
    private func waitForLabelChange(from old: String, _ e: XCUIElement, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        repeat {
            if e.exists, e.label != old { return true }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < end
        return false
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

    // MARK: 段階56 の レビュー:写真の 絵を 待つ

    /// 絵も キーも ない 写真(待っても 来ない)は 待たずに 1枚の 時間で 次へ 進む ・ エラーの 列は 出さない
    func testPhotoWithNothingToLoadAdvances() {
        let app = launch(["-debugStoryPhotos", "none"])
        let p = photo(app)
        XCTAssertTrue(p.waitForExistence(timeout: 20), "ストーリーが 出ない")
        let v0 = value(p)
        XCTAssertTrue(waitForValueChange(from: v0, p, timeout: 9), "絵の ない 写真で 止まった ままに なる(\(v0))")
        XCTAssertFalse(app.descendants(matching: .any)["story.loadFailed"].exists, "読みこむ 物が ないのに エラーの 列が 出た")
    }

    /// 絵が 来ない 写真:5秒 まで 止まる → エラーの 列 → もう一度で 消えて また 待つ → 時間切れの あとは 自動で 次へ 進む
    func testPhotoThatNeverLoadsShowsErrorRetriesAndMovesOn() {
        let app = launch(["-debugStoryPhotos", "keyOnly"])
        let p = photo(app)
        XCTAssertTrue(p.waitForExistence(timeout: 20), "ストーリーが 出ない")
        let v0 = value(p)
        let bar = app.descendants(matching: .any)["story.loadFailed"]
        XCTAssertTrue(bar.waitForExistence(timeout: 9), "5秒 たっても エラーの 列が 出ない")
        XCTAssertEqual(value(p), v0, "絵が 来る 前に 進んだ")
        bar.buttons.firstMatch.tap()                              // もう一度
        XCTAssertTrue(waitUntil(NSPredicate(format: "exists == false"), bar, timeout: 3), "もう一度で エラーの 列が 消えない")
        XCTAssertTrue(bar.waitForExistence(timeout: 9), "もう一度の あと また 5秒で エラーの 列に ならない")
        XCTAssertTrue(waitForValueChange(from: v0, p, timeout: 9), "時間切れの あと 自動で 進まない(\(v0))")
    }
}
