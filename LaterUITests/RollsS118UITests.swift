import XCTest

/// S118K:フィルム1本(Roll of 24)。ベタ焼きの 全画面(とじる ・ ベタ焼き ・ シェアが 重ならない ・ 画面に 入る)と Memories の 列。
/// 文字サイズ AX2 でも シェアまで スクロールで とどく
final class RollsS118UITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let ax2 = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += args
        app.launch()
        return app
    }

    private func assertFits(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let w = app.windows.firstMatch.frame
        let close = app.buttons["roll.close"].firstMatch
        let sheet = app.otherElements["roll.sheet"].firstMatch.exists ? app.otherElements["roll.sheet"].firstMatch : app.descendants(matching: .any)["roll.sheet"].firstMatch
        let share = app.buttons["roll.share"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 20), "とじる が ない", file: file, line: line)
        XCTAssertTrue(close.isHittable, "とじる が 押せない", file: file, line: line)
        XCTAssertGreaterThanOrEqual(close.frame.width, 44, file: file, line: line)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "ベタ焼きが ない", file: file, line: line)
        XCTAssertGreaterThanOrEqual(sheet.frame.minX, w.minX - 0.5, file: file, line: line)
        XCTAssertLessThanOrEqual(sheet.frame.maxX, w.maxX + 0.5, file: file, line: line)
        XCTAssertTrue(share.waitForExistence(timeout: 8), "シェア が ない", file: file, line: line)
        var tries = 0
        while !share.isHittable && tries < 4 { app.swipeUp(); tries += 1 }
        XCTAssertTrue(share.isHittable, "シェア に とどかない", file: file, line: line)
        XCTAssertGreaterThanOrEqual(share.frame.minY, sheet.frame.maxY - 0.5, "シェア が ベタ焼きに 重なる", file: file, line: line)
        XCTAssertLessThanOrEqual(share.frame.maxY, w.maxY + 0.5, file: file, line: line)
    }

    func testRollSheetFits() throws {
        let app = launch(["-debugRoute", "rollsheet"])
        assertFits(app)
    }

    func testRollRevealEndsWithShare() throws {
        let app = launch(["-debugRoute", "rollreveal"])
        assertFits(app)
    }

    func testRollSheetFitsAtAX2() throws {
        let app = launch(["-debugRoute", "rollsheet"] + Self.ax2)
        assertFits(app)
    }

    func testSealedFramesShowNoteNotShare() throws {
        let app = launch(["-debugRoute", "rollsealed"])
        let note = app.descendants(matching: .any)["roll.sealedNote"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 20), "まだの コマの 1行が ない")
        XCTAssertFalse(app.buttons["roll.share"].exists, "まだの コマが ある のに シェアが 出る")
    }

    func testMemoriesRollsRowOpensSheet() throws {
        let app = launch(["-debugRoute", "memoriesrolls"])
        let row = app.descendants(matching: .any)["memories.rolls"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "Memories の フィルムの 列が ない")
        var tries = 0
        while !row.isHittable && tries < 4 { app.swipeUp(); tries += 1 }
        XCTAssertTrue(app.descendants(matching: .any)["memories.roll.current"].firstMatch.exists, "いまの 本が ない")
        XCTAssertTrue(app.descendants(matching: .any)["memories.flashback"].firstMatch.exists, "フラッシュバックが ない")
        let roll = app.buttons["memories.roll.3"].firstMatch
        XCTAssertTrue(roll.waitForExistence(timeout: 5))
        roll.tap()
        XCTAssertTrue(app.buttons["roll.close"].firstMatch.waitForExistence(timeout: 8), "本を 押しても ベタ焼きが ひらかない")
        XCTAssertTrue(app.buttons["roll.share"].firstMatch.waitForExistence(timeout: 5))
    }
}
