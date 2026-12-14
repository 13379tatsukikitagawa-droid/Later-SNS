import XCTest

/// S118M:First Take(その日の 最初の 1枚は 見ずに 撮る)。暗い ファインダーは 今日の 1枚目 だけ。
/// 2枚目は ふつうの カメラ(写真 / 動画の 列が もどる)。9:00 の 現像は 札「…のFirst Take」と「つぎ」が 押せる
final class FirstTakeS118UITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += args
        app.launch()
        return app
    }

    func testDarkFinderOnlyForFirstShot() throws {
        // 今日 0枚:暗い ファインダー(First Take)
        var app = launch(["-debugRoute", "firsttakecam", "-debugShotsUsed", "0", "-debugCameraStatus", "ready"])
        let finder = app.descendants(matching: .any)["capture.firstTake"].firstMatch
        XCTAssertTrue(finder.waitForExistence(timeout: 20), "1枚目 なのに 暗い ファインダーが ない")
        XCTAssertTrue(app.descendants(matching: .any)["capture.hint"].firstMatch.exists)
        app.terminate()

        // 今日 1枚 撮った あと:ふつうの カメラ(暗い ファインダーは 出ない)
        app = launch(["-debugRoute", "firsttakecam", "-debugShotsUsed", "1", "-debugCameraStatus", "ready"])
        let hint = app.descendants(matching: .any)["capture.hint"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 20), "撮影画面が 出ない")
        XCTAssertFalse(app.descendants(matching: .any)["capture.firstTake"].firstMatch.exists, "2枚目 なのに 暗い ファインダー")
    }

    func testMorningRevealLabelAndNext() throws {
        let app = launch(["-debugRoute", "firsttakereveal", "-debugFTFreeze", "1"])
        let label = app.descendants(matching: .any)["firstTake.label"].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 20), "札が ない")
        XCTAssertTrue(label.label.contains("First Take"), label.label)
        let next = app.buttons["firstTake.next"].firstMatch
        XCTAssertTrue(next.exists && next.isHittable)
        XCTAssertGreaterThanOrEqual(next.frame.height, 44)
        let w = app.windows.firstMatch.frame
        let print = app.descendants(matching: .any)["firstTake.print"].firstMatch
        XCTAssertTrue(print.exists)
        XCTAssertLessThanOrEqual(print.frame.maxY, next.frame.minY + 0.5, "写真が つぎ に 重なる")
        XCTAssertGreaterThanOrEqual(print.frame.minX, w.minX - 0.5)
        XCTAssertLessThanOrEqual(print.frame.maxX, w.maxX + 0.5)
    }
}
