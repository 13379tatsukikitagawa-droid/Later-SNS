import XCTest

/// 「# じぶんで書く」に 本物の ソフトウェア キーボードで 打つ(日本語の かな・英字)。
/// ・落ちない(以前は 暗い キーボードの 設定で NSInternalInconsistencyException)・字が 入る・「撮る」が キーボードに かくれない・タグは 3つまで
/// Simulator の「Connect Hardware Keyboard」が オンだと キーボードが 出ないので、その 時は スキップする
final class TagInputUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-debugRoute", "tag", "-devUID", "sim_user", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle"]
        app.launch()
        let f = field(app)
        XCTAssertTrue(f.waitForExistence(timeout: 20), "書く欄が ない")
        sleep(2)
        if !app.keyboards.firstMatch.exists { f.tap() }
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 8)
        try XCTSkipUnless(app.keyboards.firstMatch.exists && app.keyboards.firstMatch.frame.minY < app.frame.height - 50,
                          "ソフトウェア キーボードが 出ていない(Simulator → I/O → Keyboard → Connect Hardware Keyboard を オフに)")
        return app
    }

    /// えらんだ タグの チップ(大文字小文字は 問わない:12キーの 英字は 先頭が 大文字に なる ことが ある)
    private func chip(_ app: XCUIApplication, _ word: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ==[c] %@", "\(word)をはずす")).firstMatch
    }

    private func field(_ app: XCUIApplication) -> XCUIElement { app.textFields["ハッシュタグを書く"].firstMatch }

    /// 前の テストで 英字(12キー)のまま だと「あ」が ない → かなに もどす(キーボードの 種類は アプリを 起動しなおしても のこる)
    private func ensureKana(_ app: XCUIApplication) {
        let kb = app.keyboards.firstMatch
        if kb.descendants(matching: .any).matching(NSPredicate(format: "label == 'あ'")).firstMatch.exists { return }
        let back = kb.descendants(matching: .any).matching(NSPredicate(format: "label == '' OR label == 'あいう' OR label == 'かな'")).element(boundBy: 0)
        if back.exists { back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        sleep(1)
    }

    private func tapKey(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        // キー・ボタンの どちらでも(「ABC」は ボタンとして 見える ことが ある)
        let k = app.keyboards.firstMatch.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label)).firstMatch
        if !k.waitForExistence(timeout: 5) {
            try? app.keyboards.firstMatch.debugDescription.write(toFile: "/private/tmp/claude-501/keyboard-tree.txt", atomically: true, encoding: .utf8)
        }
        XCTAssertTrue(k.exists, "キー \(label) が ない", file: file, line: line)
        k.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()                 // AX の スクロール待ちを さけて 座標で 押す
        XCTAssertEqual(app.state, .runningForeground, "\(label) を 打って アプリが 落ちた", file: file, line: line)
    }

    func testJapaneseKanaTyping() throws {
        let app = try launch()
        let f = field(app)
        ensureKana(app)
        for key in ["あ", "か", "さ"] { tapKey(app, key) }
        sleep(1)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertEqual(f.value as? String, "あかさ", "かなが 入らない")
        // 「撮る」は 書く 箱の 中(段階49)・ キーボードに かくれない ・ 欄と かさならない(せまい 画面では 同じ 行の 右)
        let kb = app.keyboards.firstMatch.frame, shoot = app.buttons["tag.shoot"].firstMatch.frame, fr = f.frame
        XCTAssertLessThanOrEqual(shoot.maxY, kb.minY + 1, "「撮る」が キーボードに かくれた")
        XCTAssertFalse(fr.insetBy(dx: 1, dy: 1).intersects(shoot), "書く欄が 「撮る」に かさなった")
        XCTAssertTrue(app.buttons["tag.shoot"].firstMatch.isHittable)
        XCTAssertEqual(app.buttons["tag.shoot"].firstMatch.label, "撮る", "書きかけ(変換中)でも［Shoot］に ならない")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
    }

    func testEnglishTypingAddsChipsAndStopsAtThree() throws {
        let app = try launch()
        let f = field(app)
        ensureKana(app)
        tapKey(app, "文字")      // かなキーボードの 左下「ABC」(AX の ラベルは「文字」)→ 英字(12キー)に なる
        for word in ["hi", "yo", "ok"] {
            f.typeText(word)                                                              // 英字(12キーの 切りかえ 入力)でも 打てる
            XCTAssertEqual(app.state, .runningForeground, "\(word) を 打って アプリが 落ちた")
            XCTAssertEqual((f.value as? String)?.lowercased(), word, "英字が 入らない")
            let add = app.buttons["追加"].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 3), "「追加」が 出ない")
            add.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = chip(app, word).waitForExistence(timeout: 3)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/tag-ui-after-add-\(word).png"))
            XCTAssertTrue(chip(app, word).exists, "\(word) の チップが 出ない")
        }
        // 4つ目:入らない(「タグは 3つまで」)・チップは 3つのまま
        f.typeText("no")
        app.buttons["追加"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["タグは 3つまで"].firstMatch.waitForExistence(timeout: 3), "4つ目の ことわりが 出ない")
        XCTAssertFalse(chip(app, "no").exists, "4つ目が 入った")
        // タグが 3つ 出て 欄が のびても「撮る」は キーボードに かくれない
        let kb = app.keyboards.firstMatch.frame, shoot = app.buttons["tag.shoot"].firstMatch.frame
        XCTAssertLessThanOrEqual(shoot.maxY, kb.minY + 1, "「撮る」が キーボードに かくれた")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/tag-ui-3tags.png"))
        ensureKana(app)                                                                  // つぎの テストの ために かなに もどす
    }
}
