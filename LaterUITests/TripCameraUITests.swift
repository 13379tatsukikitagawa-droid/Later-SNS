import XCTest

/// 段階63:期間中の Trip を 一覧から ひらくと すぐ Trip の カメラ(setlog の 形)・ アルバム(今の 部屋)へ 行って もどれる ・
/// 「どこへ行く?」の チップは 流れて いて、押すと 入力に 入る
final class TripCameraUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let signedIn = ["-debugClock", "12:00:00", "-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// 消える まで 待つ(うしろの 一覧は 重なって いても ある ので、上の 画面が 消えた ことを 見る)
    private func waitGone(_ e: XCUIElement, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while e.exists, Date() < end { usleep(200_000) }
        return !e.exists
    }

    private func assertTap(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(e.frame.width, 44, "\(what) の 幅が 44 より 小さい:\(e.frame)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(e.frame.height, 44, "\(what) の 高さが 44 より 小さい:\(e.frame)", file: file, line: line)
    }

    /// 本物の 一覧(Home の Trip)→ 前の パス → Trip カメラ → アルバム(部屋)→ カメラ → もどる
    func testLiveTripOpensCameraAndAlbum() throws {
        let app = launch(Self.signedIn + ["-debugSeedTrip", "live"])
        let tab = app.tabBars.buttons["Trip"].exists ? app.tabBars.buttons["Trip"].firstMatch : app.buttons["Trip"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 25), "Trip の タブが ない")
        tab.tap()
        let front = element(app, "trip.hub.front")
        XCTAssertTrue(front.waitForExistence(timeout: 10), "一覧に 期間中の Trip の パスが ない")
        front.tap()

        let camera = element(app, "tripCamera")
        XCTAssertTrue(camera.waitForExistence(timeout: 10), "期間中の Trip を ひらいたのに カメラに ならない")
        // シミュレータ:はじめは カメラの 許可を 聞かれる(カメラは ない)。許可しない → 窓に 案内(押せる 物は そのまま)
        let sys = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if sys.waitForExistence(timeout: 4), sys.buttons.count > 0 { sys.buttons.element(boundBy: 0).tap(); sleep(1) }
        let shutter = element(app, "tripCamera.shutter")
        XCTAssertTrue(shutter.exists, "シャッターが ない")
        let win = app.windows.firstMatch.frame
        let roomBar = element(app, "trip.room.chatBar")
        XCTAssertFalse(roomBar.exists && roomBar.frame.minX < win.maxX - 1, "カメラの 上に 部屋が 出て いる")
        for id in ["tripCamera.back", "tripCamera.label", "tripCamera.flash", "tripCamera.stack", "tripCamera.timer", "tripCamera.flip", "tripCamera.tab.camera", "tripCamera.tab.album"] {
            let e = element(app, id)
            XCTAssertTrue(e.exists, "\(id) が ない")
            assertTap(e, id)
        }
        // 窓は 画面の 中 ・ 下の 列(切りかえ)は 窓の 下
        XCTAssertTrue(win.insetBy(dx: -0.5, dy: -0.5).contains(camera.frame), "窓が 画面から はみ出す \(camera.frame)")
        let albumTab = element(app, "tripCamera.tab.album")
        XCTAssertGreaterThanOrEqual(albumTab.frame.minY, camera.frame.maxY - 0.5, "切りかえが 窓に 重なる")

        // アルバム(今の 部屋)へ → 下の トークの バーが 切りかえに 重ならない
        albumTab.tap()
        let chatBar = element(app, "trip.room.chatBar")
        XCTAssertTrue(chatBar.waitForExistence(timeout: 8), "アルバム(部屋)に ならない")
        sleep(1)
        XCTAssertTrue(chatBar.isHittable, "アルバムの ページが 出て いない")
        XCTAssertLessThanOrEqual(chatBar.frame.maxY, albumTab.frame.minY + 0.5, "トークの バーと 切りかえが 重なる")
        XCTAssertFalse(element(app, "trip.room.lens").exists, "アルバムに「Trip で 撮る」が 出て いる(撮るのは カメラの ページ)")

        // カメラへ もどる
        element(app, "tripCamera.tab.camera").tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertTrue(shutter.isHittable, "カメラに もどれない")

        // もどる → 一覧
        element(app, "tripCamera.back").tap()
        XCTAssertTrue(waitGone(camera, timeout: 6), "もどる で カメラが 閉じない")
        XCTAssertTrue(front.waitForExistence(timeout: 5) && front.isHittable, "もどる で 一覧に もどらない")
    }

    /// 見本(`-debugRoute tripcamera`):押すと すぐ 撮れて(連写)、束の のこりが へる ・ アルバムの ページへ スワイプで 行ける
    func testShutterBurstCountsDown() throws {
        let app = launch(Self.signedIn + ["-debugRoute", "tripcamera"])
        let shutter = element(app, "tripCamera.shutter")
        XCTAssertTrue(shutter.waitForExistence(timeout: 25), "Trip カメラが ない")
        let stack = element(app, "tripCamera.stack")
        func remaining() -> Int? {
            // 「きょうの写真。あと19枚。アルバムをひらく」
            let label = stack.label
            guard let r = label.range(of: "あと"), let e = label.range(of: "枚", range: r.upperBound..<label.endIndex) else { return nil }
            return Int(label[r.upperBound..<e.lowerBound])
        }
        let before = try XCTUnwrap(remaining(), "のこりの 数が 読めない:\(stack.label)")
        shutter.tap()
        shutter.tap()
        shutter.tap()
        let deadline = Date().addingTimeInterval(6)
        var after = remaining() ?? before
        while after > before - 3, Date() < deadline { usleep(200_000); after = remaining() ?? after }
        XCTAssertEqual(after, before - 3, "3回 押して 3枚 へらない(\(before) → \(after))")

        // 横に スワイプ → アルバム
        element(app, "tripCamera").swipeLeft()
        XCTAssertTrue(element(app, "trip.room.chatBar").waitForExistence(timeout: 8), "スワイプで アルバムに 行けない")
    }

    /// 段階67(B7):アルバム(Trip カメラの 2ページ目)の メンバーの 列が 下の トークの バー + 切りかえに かくれない
    /// (いちばん 下まで スクロールすると メンバーの 顔と 名前が トークの バーの 上に ぜんぶ 出る)
    func testAlbumMembersClearTheTalkBar() throws {
        let app = launch(Self.signedIn + ["-debugRoute", "tripcamera", "-debugTripPage", "album"])
        let chatBar = element(app, "trip.room.chatBar")
        XCTAssertTrue(chatBar.waitForExistence(timeout: 25), "アルバム(部屋)が 出ない")
        sleep(1)
        let members = element(app, "trip.room.members")
        XCTAssertTrue(members.exists, "メンバーの 列が ない")
        let atRest = XCTAttachment(screenshot: app.screenshot()); atRest.name = "s67_album_rest"; atRest.lifetime = .keepAlways; add(atRest)
        // 部屋の 中身を 上へ(チケットの 所を つかむ ・ 横の ページ送りに ならない よう まっすぐ 上)
        let win = app.windows.firstMatch.frame
        for _ in 0..<3 {
            let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: win.midX, dy: win.height * 0.55))
            let to = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: win.midX, dy: win.height * 0.15))
            from.press(forDuration: 0.05, thenDragTo: to)
        }
        sleep(1)
        let end = XCTAttachment(screenshot: app.screenshot()); end.name = "s67_album_scrolled"; end.lifetime = .keepAlways; add(end)
        // 顔の ボタン(「あなたのプロフィール」など)と ＋(メンバーを 追加)は トークの バーの 上に ぜんぶ 出る
        let faces = members.buttons.allElementsBoundByIndex.filter { $0.exists && !$0.frame.isEmpty }
        XCTAssertFalse(faces.isEmpty, "メンバーの 顔が ない")
        for face in faces {
            XCTAssertLessThanOrEqual(face.frame.maxY, chatBar.frame.minY + 0.5, "\(face.label) が トークの バーに かくれる(\(face.frame) / バー \(chatBar.frame))")
        }
        XCTAssertTrue(chatBar.isHittable, "トークの バーが 押せない")
    }

    /// 「どこへ行く?」:チップは 時間で 流れる ・ 押すと その ことばが 入力に 入る
    func testDestinationChipsFlowAndFill() throws {
        let app = launch(["-debugRoute", "tripnew143"])
        let words = ["京都", "大阪", "沖縄", "北海道", "東京", "福岡", "名古屋", "金沢", "広島", "箱根", "横浜", "神戸", "仙台"]
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 25), "行き先の 入力が ない")
        let win = app.windows.firstMatch.frame
        func visibleChip() -> (String, XCUIElement)? {
            for w in words {
                let all = app.buttons.matching(NSPredicate(format: "label == %@", w))
                for i in 0..<all.count {
                    let b = all.element(boundBy: i)
                    // 先に 位置を 見る(画面の 外の チップに isHittable を 聞くと 「押せる 点が ない」で 落ちる)
                    guard b.exists else { continue }
                    let f = b.frame
                    guard !f.isEmpty, win.insetBy(dx: 40, dy: 0).contains(f) else { continue }
                    if b.isHittable { return (w, b) }
                }
            }
            return nil
        }
        sleep(1)
        let (word, chip) = try XCTUnwrap(visibleChip(), "見えて いる チップが ない")
        let x0 = chip.frame.minX
        sleep(3)
        let moved = app.buttons.matching(NSPredicate(format: "label == %@", word))
        var changed = false
        for i in 0..<moved.count where abs(moved.element(boundBy: i).frame.minX - x0) > 4 { changed = true }
        XCTAssertTrue(changed, "チップが 流れて いない(\(word) は \(x0) の まま)")

        let (pick, target) = try XCTUnwrap(visibleChip(), "押せる チップが ない")
        target.tap()
        let deadline = Date().addingTimeInterval(4)
        while (field.value as? String) != pick, Date() < deadline { usleep(200_000) }
        XCTAssertEqual(field.value as? String, pick, "押した チップが 入力に 入らない")
    }
}
