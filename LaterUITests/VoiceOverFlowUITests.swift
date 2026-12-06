import XCTest

/// 段階10(F-B-02 ・ F-B-10 ・ F-B-11 ・ F-G-07 ・ F-G-09):VoiceOver でも 撮る → ひらく → 見る が 最後まで 行ける。
/// ・ストーリーと 友だちの カードは「調整できる」1つの 要素(名前 + 値)
/// ・同じ 名前の ボタンが 2つ 並ばない(0人 Home の まんなかの チェキは 読み上げから 外した)
/// ・名前の ない スイッチ(Toggle)が ない
final class VoiceOverFlowUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    /// Home の 時計を 昼に 止める(夜 0:00〜9:00 に 回すと 消灯の 層が 出て 中身が 読めない)
    private static let signedIn = ["-debugClock", "12:00:00", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle"]

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += args + Self.signedIn
        app.launch()
        return app
    }
    private func value(_ e: XCUIElement) -> String { e.value as? String ?? "" }
    /// 値が かわるまで 少し 待つ(タップの あと 読み上げの 木が 作りなおされる まで)
    private func waitValue(_ e: XCUIElement, contains s: String, timeout: TimeInterval = 3) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if value(e).contains(s) { return true }; RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        return value(e).contains(s)
    }

    // 注:accessibilityAdjustableAction(上下スワイプ)を 呼ぶ API は iOS の XCUITest に ない(increment / decrement は macOS だけ)。
    // ここでは 1つの 要素で 名前 + 値(「…枚中…枚」)を 読む ことと、写真の 右の タップで 値が かわる ことを 見る。
    // 調整の 操作は 同じ onNext / onBack(step)を 呼ぶ(VoiceOver での 確認は 段階の 終わりに 実機で)

    /// ストーリー:名前 + 値の 1つの 要素。値は「2枚目」の ように 読み、「1/3」を 読まない
    func testStoryReadsAsOneElement() {
        let app = launch(["-debugRoute", "yesterday", "-debugSheet", "story"])
        let p = app.descendants(matching: .any)["story.photo"]
        XCTAssertTrue(p.waitForExistence(timeout: 20), "ストーリーが 出ない")
        XCTAssertFalse(p.label.isEmpty, "ストーリーに 名前が ない")
        XCTAssertTrue(value(p).contains("枚目"), "値が「N枚目」で ない(\(value(p)))")
        XCTAssertFalse(value(p).contains("/"))
    }

    /// 友だちの カード:値は「…待った。3枚中1枚」。右の タップ(カードの 幅の 60%)で 2枚目
    func testFeedCardReadsProgressAndTurns() {
        let app = launch(["-debugRoute", "yesterday"])
        let cards = app.descendants(matching: .any).matching(identifier: "post.photo")
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 20), "友だちの カードが 出ない")
        var card: XCUIElement?
        for _ in 0..<6 {
            card = cards.allElementsBoundByIndex.first { $0.isHittable && self.value($0).contains("枚中1枚") }
            if card != nil { break }
            app.swipeUp()
        }
        guard let c = card else { return XCTFail("2枚 以上の カードが 見つからない") }
        XCTAssertFalse(c.label.isEmpty, "カードに 名前が ない")
        XCTAssertFalse(value(c).contains("/"), "進みを「1/3」で 読んで いる(\(value(c)))")
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.2)).tap()      // 上の 方(まんなかは 下の バーに かくれる 事が ある)
        XCTAssertTrue(waitValue(c, contains: "枚中2枚"), "右の タップで 2枚目に ならない(\(value(c)))")
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.2)).tap()
        XCTAssertTrue(waitValue(c, contains: "枚中1枚"), "左の タップで もどらない(\(value(c)))")
    }

    /// 0人の Home:同じ 名前の ボタンが 2つ ない(まんなかの チェキと［撮って招待］が 2つ 読まれた)
    func testZeroFriendsHomeHasNoDuplicateButtonNames() {
        let app = launch(["-devUID", "sim_user"])
        let invite = app.buttons["撮って招待"]
        XCTAssertTrue(invite.waitForExistence(timeout: 25) || app.buttons["IDでさがす"].waitForExistence(timeout: 5), "0人の Home が 出ない")
        sleep(1)
        assertNoDuplicateButtons(app)
    }

    /// 今日の フィルムの バー:名前は「今日のフィルム」から・値に「あと」(残り時間)
    func testFilmBarSpeaksRemaining() {
        let app = launch(["-devUID", "sim_user"])
        let bar = app.descendants(matching: .any)["home.filmBar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 25), "今日の フィルムの バーが 出ない")
        XCTAssertTrue(bar.label.hasPrefix("今日のフィルム"), "名前が 見えて いる 字から 始まらない(\(bar.label))")
        XCTAssertFalse(bar.label.contains("/"), "「1/3」を 名前で 読んで いる")
        XCTAssertTrue(value(bar).hasPrefix("あと"), "残り時間を 読まない(\(value(bar)))")
    }

    /// 名前の ない スイッチが ない(設定 ・ 設定 › お知らせ)
    func testNoUnlabeledToggles() {
        for route in ["settings143", "settings", "notifsettings"] {
            let app = launch(["-debugRoute", route])
            sleep(4)
            for s in app.switches.allElementsBoundByIndex where s.exists {
                XCTAssertFalse(s.label.trimmingCharacters(in: .whitespaces).isEmpty, "\(route):名前の ない スイッチ")
            }
            assertNoDuplicateButtons(app, context: route)
            app.terminate()
        }
    }

    private func assertNoDuplicateButtons(_ app: XCUIApplication, context: String = "Home", file: StaticString = #filePath, line: UInt = #line) {
        var seen: [String: Int] = [:]
        for b in app.buttons.allElementsBoundByIndex where b.exists && b.isHittable {
            let l = b.label.trimmingCharacters(in: .whitespaces)
            guard !l.isEmpty else { continue }
            seen[l, default: 0] += 1
        }
        let dup = seen.filter { $0.value > 1 }.map(\.key).sorted()
        XCTAssertTrue(dup.isEmpty, "\(context):同じ 名前の ボタンが 2つ 以上 \(dup)", file: file, line: line)
    }
}
