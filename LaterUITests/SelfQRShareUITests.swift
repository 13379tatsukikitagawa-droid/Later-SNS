import XCTest

/// F-D-01:自分の QR(友だち用・Trip なし)の「LINE」「メッセージ」「その他」を 押しても 落ちない。
/// 前は 送る 文(shareText)が 自分を 呼びつづけて、LINE・メッセージで アプリが 落ちた。
/// シミュレーターには LINE も メッセージの 送信も ないので、3つとも 共有シートが 出る(出たら とじて 次へ)。
final class SelfQRShareUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-debugRoute", "qr", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle",
                                // API モード(DEBUG の 既定)では 招待リンクを サーバーで 作る ので、サインインして いない シミュレーターでは
                                // 「リンクを作れませんでした」で 共有シートが 出ない(正しい 動き)。F-D-01(送る 文が 自分を 呼びつづけて 落ちた)の 道を ためす ため API を 切る
                                "-socialBackendApi", "NO"] + extra
        app.launch()
        return app
    }

    private func button(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// 押す → 落ちない → 共有シートで 下の 列が かくれる → とじる → また 押せる
    private func pressAndDismiss(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let b = button(app, label)
        XCTAssertTrue(b.waitForExistence(timeout: 10), "「\(label)」が ない", file: file, line: line)
        // 下の 列は 出てくる 動きが ある(0.9秒ほど)ので 押せるまで 待つ
        let hittable = NSPredicate(format: "isHittable == true")
        expectation(for: hittable, evaluatedWith: b)
        waitForExpectations(timeout: 5)
        b.tap()
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground, "「\(label)」を 押して アプリが 落ちた", file: file, line: line)
        // 共有シート(または メッセージの 画面)が 下の 列に かぶる
        let covered = NSPredicate(format: "isHittable == false")
        expectation(for: covered, evaluatedWith: b)
        waitForExpectations(timeout: 8)
        // とじる:「閉じる / Close」が あれば それ、なければ 上の 暗い 所を 押す
        let close = app.buttons.matching(NSPredicate(format: "label IN %@ OR identifier IN %@", ["閉じる", "Close", "キャンセル", "Cancel"], ["Close", "header.closeButton"])).firstMatch
        if close.waitForExistence(timeout: 2), close.isHittable { close.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
        expectation(for: hittable, evaluatedWith: b)
        waitForExpectations(timeout: 10)
        XCTAssertEqual(app.state, .runningForeground, "「\(label)」の シートを とじて アプリが 落ちた", file: file, line: line)
    }

    func testLineMessageAndMoreDoNotCrash() {
        let app = launch()
        for label in ["LINE", "メッセージ", "その他"] { pressAndDismiss(app, label) }
    }

    /// LINE が 入って いる ことに しても(`-debugAssumeLineInstalled YES`)、シミュレーターでは ひらけない。
    /// ひらけなかった 時も 同じ 文の 共有シートが 出る(押して 何も 起きない を 作らない)
    func testLineOpenFailureFallsBackToShareSheet() {
        let app = launch(extra: ["-debugAssumeLineInstalled", "YES"])
        pressAndDismiss(app, "LINE")
    }
}

/// S116A:Memories の ビューア(Apple の 写真の 形)。最近の 1枚を 押すと ズームで ひらく → 情報(ⓘ)の シート →
/// よこに めくる → 1回 タップで バーを かくす / もう1回で 出す → 下へ はらうと とじる(ズームで もどる)
final class MemoriesViewerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testOpenInfoSwipeAndSwipeDownToDismiss() {
        let app = XCUIApplication()
        app.launchArguments += ["-debugRoute", "memories", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle"]
        app.launch()
        let strip = app.descendants(matching: .any)["memories.recent"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "最近の 列が ない")
        let first = strip.buttons.element(boundBy: 1)                       // 0 = きのう(鍵)・ 1 = ひらいた 1枚
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()

        let close = app.buttons["memories.viewer.close"]
        let opened = close.waitForExistence(timeout: 6)
        if !opened {
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
            print("MEMVIEW tree:", app.debugDescription.prefix(4000))
        }
        XCTAssertTrue(opened, "ビューアが ひらかない")
        for id in ["share", "save", "info", "delete"] { XCTAssertTrue(app.buttons["memories.viewer.\(id)"].exists, "下の バーに \(id) が ない") }

        // 情報(ⓘ):中身の 高さの シート → 下へ はらって とじる
        app.buttons["memories.viewer.info"].tap()
        let grabber = app.buttons.matching(NSPredicate(format: "label IN %@", ["シートグラバー", "Sheet Grabber"])).firstMatch   // シートの 上の つまみ(中身を はらうと スクロールに なる ため)
        XCTAssertTrue(grabber.waitForExistence(timeout: 4), "情報の シートが ひらかない")
        sleep(1)
        grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.995)))
        let hittable = NSPredicate(format: "isHittable == true")
        expectation(for: hittable, evaluatedWith: close)
        waitForExpectations(timeout: 6)

        // よこに めくる(前の 1枚へ)→ 落ちない
        app.swipeRight()
        sleep(1)
        XCTAssertEqual(app.state, .runningForeground)

        // 1回 タップで バーを かくす → もう1回で 出す
        let mid = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        mid.tap()
        sleep(1)
        mid.tap()
        expectation(for: hittable, evaluatedWith: close)
        waitForExpectations(timeout: 5)

        // 下へ はらうと とじる(ズームで 最近の 列へ もどる)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: close)
        waitForExpectations(timeout: 6)
        XCTAssertTrue(strip.waitForExistence(timeout: 3), "とじた あと Memories に もどらない")
    }
}
