import XCTest

/// 段階61(4-A):チャット(ChatKit)を ひらいた 画面で、上の バー ・ 一覧 ・ 入力が 重ならない ・ 押せる 物は 44pt 以上。
/// DEBUG の 見本(`-debugRoute tripchat` ・ `roomchat` ・ `dm`)で たしかめる(通信 しない)
final class ChatKitUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let signedIn = ["-debugClock", "12:00:00", "-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]

    private func launch(_ route: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += Self.signedIn + ["-debugRoute", route] + extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func assertTap(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(e.frame.width, 44, "\(what) の 幅が 44 より 小さい:\(e.frame)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(e.frame.height, 44, "\(what) の 高さが 44 より 小さい:\(e.frame)", file: file, line: line)
    }

    private func assertInside(_ e: XCUIElement, _ app: XCUIApplication, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let w = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(e.frame.minX, w.minX - 0.5, "\(what) が 左に はみ出す", file: file, line: line)
        XCTAssertLessThanOrEqual(e.frame.maxX, w.maxX + 0.5, "\(what) が 右に はみ出す", file: file, line: line)
    }

    /// 上の バー → 一覧 → 入力 の 順に 縦に ならぶ(重ならない)・ もどる / + / ステッカー は 44pt
    private func checkLayout(_ app: XCUIApplication, plus: Bool, sticker: Bool) {
        let header = element(app, "chat.header")
        XCTAssertTrue(header.waitForExistence(timeout: 20), "チャットの 上の バーが ない")
        sleep(1)
        let back = element(app, "chat.back")
        XCTAssertTrue(back.exists, "もどる が ない")
        assertTap(back, "もどる")
        let input = element(app, "chat.input")
        XCTAssertTrue(input.exists, "入力が ない")
        // 字の 欄は 字の 高さ だけ。押せる 所は カプセル 全体(押すと 入力へ)
        let bar = element(app, "chat.inputBar")
        XCTAssertTrue(bar.exists, "入力の カプセルが ない")
        XCTAssertGreaterThanOrEqual(bar.frame.height, 44, "入力の カプセルの 高さ")
        XCTAssertTrue(bar.frame.contains(CGPoint(x: input.frame.midX, y: input.frame.midY)), "字の 欄が カプセルの 外")
        assertInside(input, app, "入力")
        XCTAssertLessThanOrEqual(header.frame.maxY, bar.frame.minY, "上の バーと 入力が 重なる")
        let list = element(app, "chat.list")
        if list.exists {
            XCTAssertLessThanOrEqual(header.frame.maxY, list.frame.minY + 0.5, "上の バーと 一覧が 重なる")
        }
        if plus {
            let p = element(app, "chat.plus")
            XCTAssertTrue(p.exists, "+ が ない")
            assertTap(p, "+")
            XCTAssertFalse(p.frame.insetBy(dx: 0.5, dy: 0.5).intersects(bar.frame.insetBy(dx: 0.5, dy: 0.5)), "+ と 入力が 重なる")
        }
        if sticker {
            let s = element(app, "chat.sticker")
            XCTAssertTrue(s.exists, "ステッカーの ボタンが ない")
            assertTap(s, "ステッカー")
        }
    }

    /// 字を 入れると ライムの ↑ が 出る(44pt ・ 入力と 同じ 行 ・ 画面の 中)
    private func checkSendAppears(_ app: XCUIApplication) {
        let input = element(app, "chat.input")
        XCTAssertFalse(element(app, "chat.send").exists, "字が ない のに 送る ボタンが 出て いる")
        input.tap()
        input.typeText("ok")
        let send = element(app, "chat.send")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "字を 入れても 送る ボタンが 出ない")
        assertTap(send, "送る")
        assertInside(send, app, "送る")
        XCTAssertFalse(element(app, "chat.header").frame.intersects(send.frame), "送る ボタンが 上の バーに 重なる")
    }

    func testTripChatLayout() throws {
        let app = launch("tripchat")
        checkLayout(app, plus: true, sticker: true)
        checkSendAppears(app)
    }

    func testTripChatEmptyAndOffline() throws {
        let app = launch("tripchat", ["-debugChatEmpty", "YES", "-debugOffline", "YES"])
        checkLayout(app, plus: true, sticker: true)
        let empty = element(app, "chat.empty")
        XCTAssertTrue(empty.exists, "0件の 形が ない")
        let offline = element(app, "chat.offline")
        XCTAssertTrue(offline.exists, "オフラインの 帯が ない")
        XCTAssertLessThanOrEqual(element(app, "chat.header").frame.maxY, offline.frame.minY + 0.5, "上の バーと オフラインの 帯が 重なる")
        XCTAssertLessThanOrEqual(empty.frame.maxY, element(app, "chat.inputBar").frame.minY, "0件の 形が 入力に かくれる")
    }

    func testPersonalRoomLayout() throws {
        let app = launch("roomchat")
        checkLayout(app, plus: false, sticker: true)
        let menu = element(app, "chat.menu")
        XCTAssertTrue(menu.exists, "メニューが ない")
        assertTap(menu, "メニュー")
        checkSendAppears(app)
    }

    func testDirectMessageLayout() throws {
        let app = launch("dm")
        checkLayout(app, plus: false, sticker: false)
        let capsule = element(app, "dm.profileCapsule")
        XCTAssertTrue(capsule.exists, "相手の カプセルが ない")
        assertTap(capsule, "相手の カプセル")
        XCTAssertTrue(element(app, "dm.hero").exists, "会話の 頭(相手)が ない")
        XCTAssertFalse(element(app, "dm.hello").exists, "発言が ある のに あいさつが 出て いる")
        checkSendAppears(app)
    }

    /// 0件:頭に 相手 ・ 下に あいさつ(× ・ やっほー)・ 送る ボタンは まだ ない。やっほー を 押すと 送る(見本は 送れない → 下書きに のこる)
    func testDirectMessageEmpty() throws {
        let app = launch("dm", ["-debugChatEmpty", "YES"])
        checkLayout(app, plus: false, sticker: false)
        let bar = element(app, "chat.inputBar")
        let profile = element(app, "dm.viewProfile")
        XCTAssertTrue(profile.exists, "プロフィールを見る が ない")
        assertTap(profile, "プロフィールを見る")
        let hello = element(app, "dm.hello.send")
        XCTAssertTrue(hello.waitForExistence(timeout: 5), "あいさつが ない")
        assertTap(hello, "やっほー")
        assertTap(element(app, "dm.hello.close"), "あいさつの ×")
        XCTAssertLessThanOrEqual(profile.frame.maxY, hello.frame.minY, "頭と あいさつが 重なる")
        XCTAssertLessThanOrEqual(hello.frame.maxY, bar.frame.minY, "あいさつが 入力に かくれる")
        XCTAssertFalse(element(app, "chat.send").exists, "字が ない のに 送る ボタンが 出て いる")
        hello.tap()
        XCTAssertTrue(element(app, "chat.send").waitForExistence(timeout: 5), "送れなかった 時に 下書きに のこらない")
    }

    // MARK: 段階82

    /// 日本語入力で 変換中(下線)の まま 送っても、送った あと 入力は 空(送った 字が もどらない)・ 次に 打った 字に まざらない。
    /// `-debugIMEMark` = キーボードと 同じ `setMarkedText` で 変換中の 字を 作る(シミュレータの UI テストは 日本語キーボードを 通らない)
    func testSendClearsJapaneseMarkedText() throws {
        let app = launch("dm", ["-debugChatSendOK", "YES", "-debugIMEMark", "おわこん"])
        let input = element(app, "chat.input")
        XCTAssertTrue(input.waitForExistence(timeout: 20), "入力が ない")
        input.tap()
        let send = element(app, "chat.send")
        XCTAssertTrue(send.waitForExistence(timeout: 8), "変換中の 字で 送る ボタンが 出ない")
        XCTAssertEqual(input.value as? String, "おわこん", "変換中の 字が 欄に ない")
        XCUIScreen.main.screenshot().pngRepresentation.write(toFile: "s82_input_marked")
        send.tap()
        XCTAssertTrue(app.staticTexts["おわこん"].waitForExistence(timeout: 5), "送った 吹き出しが 出ない")
        sleep(2)
        let after = input.value as? String ?? ""
        XCUIScreen.main.screenshot().pngRepresentation.write(toFile: "s82_input_cleared")
        XCTAssertFalse(after.contains("おわこん"), "送った 字が 入力に のこって いる:\(after)")
        XCTAssertFalse(element(app, "chat.send").exists, "空 なのに 送る ボタンが ある")
        input.typeText("ok")
        XCTAssertEqual(input.value as? String, "ok", "次に 打った 字に 前の 字が まざる")
    }

    /// 写真の 吹き出し:送った ・ 届いた ・ 送って いる 間 ・ 送れなかった(もう一度 44pt)・ 押すと 全画面 ・ 写真の 丸 44pt
    func testPhotoBubbles() throws {
        let app = launch("dm", ["-debugChatPhotos", "YES"])
        let photo = element(app, "chat.photo")
        XCTAssertTrue(photo.waitForExistence(timeout: 20), "写真の 丸が ない")
        assertTap(photo, "写真の 丸")
        XCTAssertFalse(photo.frame.insetBy(dx: 0.5, dy: 0.5).intersects(element(app, "chat.inputBar").frame.insetBy(dx: 0.5, dy: 0.5)), "写真の 丸と 入力が 重なる")
        let retry = element(app, "chat.imageRetry")
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "送れなかった 写真の もう一度 が ない")
        assertTap(retry, "もう一度")
        XCUIScreen.main.screenshot().pngRepresentation.write(toFile: "s82_photo_bubbles")
        let shown = app.descendants(matching: .any).matching(identifier: "chat.image").allElementsBoundByIndex.filter { $0.isHittable }
        XCTAssertGreaterThanOrEqual(shown.count, 1, "写真の 吹き出しが ない")
        XCTAssertTrue(element(app, "chat.imageSending").exists, "送って いる 間の 写真が ない")
        shown.first?.tap()
        let close = element(app, "chat.viewer.close")
        XCTAssertTrue(close.waitForExistence(timeout: 5), "全画面で 見られない")
        assertTap(close, "全画面の ×")
        XCUIScreen.main.screenshot().pngRepresentation.write(toFile: "s82_photo_viewer")
        close.tap()
        XCTAssertTrue(element(app, "chat.header").waitForExistence(timeout: 5))
    }

    /// お知らせ:まだ 読んで いない 1対1 の 行 ・ 顔は 押せる(44pt 以上)・ 上の 丸は 大きい
    func testInboxMessageRows() throws {
        let app = launch("inbox")
        let chat = element(app, "inbox.chat")
        XCTAssertTrue(chat.waitForExistence(timeout: 20), "メッセージの 行が ない")
        assertTap(chat, "メッセージの 行")
        let faces = app.descendants(matching: .any).matching(identifier: "inbox.avatar").allElementsBoundByIndex
        XCTAssertGreaterThanOrEqual(faces.count, 2, "顔の ボタンが ない")
        for f in faces where f.isHittable { assertTap(f, "顔") }
        let close = element(app, "inbox.close")
        XCTAssertTrue(close.exists, "閉じる が ない")
        XCTAssertGreaterThanOrEqual(close.frame.width, 46, "閉じる が 小さい")
        XCUIScreen.main.screenshot().pngRepresentation.write(toFile: "s82_inbox")
        let chatFrame = chat.frame
        for f in faces where f.isHittable && f.frame.minY < chatFrame.maxY && f.frame.maxY > chatFrame.minY {   // 同じ 行の 顔
            XCTAssertLessThanOrEqual(f.frame.maxX, chatFrame.minX + 0.5, "顔(プロフィール)と 行(チャット)が 重なる")
        }
    }

    // MARK: 段階61 の レビュー

    /// リアクションの 丸は 押せる 所 44pt の ボタン ・ 押すと 長押しの 重ねが ひらく
    func testReactionBadgeTapTarget() throws {
        let app = launch("tripchat")
        XCTAssertTrue(element(app, "chat.header").waitForExistence(timeout: 20))
        let badge = app.buttons.matching(identifier: "chat.reactions").firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 5), "リアクションの 丸が ボタンで ない")
        assertTap(badge, "リアクションの 丸")
        badge.tap()
        XCTAssertTrue(element(app, "chat.focus").waitForExistence(timeout: 3), "丸を 押しても 重ねが ひらかない")
    }

    /// 長押しの 重ねは 元の 吹き出しの 位置に 出る(リアクションの 列の 分 上)・ 外を 押すと とじる
    func testLongPressOpensFocusInPlace() throws {
        let app = launch("tripchat")
        XCTAssertTrue(element(app, "chat.header").waitForExistence(timeout: 20))
        sleep(1)
        let bubble = element(app, "chat.bubble.7")
        XCTAssertTrue(bubble.exists, "吹き出しが ない")
        let original = bubble.frame
        bubble.press(forDuration: 0.8)
        let focus = element(app, "chat.focus")
        XCTAssertTrue(focus.waitForExistence(timeout: 3), "長押しで 重ねが ひらかない")
        sleep(1)
        // リアクションの 列(高さ 48)+ あき 12 の 分 上から はじまる(元の 位置に 浮く)
        XCTAssertEqual(focus.frame.minY, original.minY - 60, accuracy: 8, "重ねが 元の 位置に ない:\(focus.frame) / \(original)")
        XCTAssertEqual(focus.frame.maxX, original.maxX, accuracy: 4, "自分の 吹き出しの 右の 端が ずれる")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.15)).tap()
        XCTAssertTrue(focus.waitForNonExistence(timeout: 3), "外を 押しても とじない")
    }

    /// ダブルタップで リアクションが つく(1回の タップでは つかない)
    func testDoubleTapReacts() throws {
        let app = launch("tripchat")
        XCTAssertTrue(element(app, "chat.header").waitForExistence(timeout: 20))
        sleep(1)
        let before = app.buttons.matching(identifier: "chat.reactions").count
        let bubble = element(app, "chat.bubble.8")
        XCTAssertTrue(bubble.exists)
        bubble.tap()
        sleep(1)
        XCTAssertEqual(app.buttons.matching(identifier: "chat.reactions").count, before, "1回の タップで リアクションが ついた")
        bubble.doubleTap()
        let after = NSPredicate(format: "count == %d", before + 1)
        expectation(for: after, evaluatedWith: app.buttons.matching(identifier: "chat.reactions"))
        waitForExpectations(timeout: 3)
        XCTAssertFalse(element(app, "chat.focus").exists, "ダブルタップで 重ねが ひらいた")
    }

    /// 吹き出しの 上から 指を 動かすと、すぐ スクロールに なる(長押しが スクロールを うばわない)
    func testScrollStartsOnBubble() throws {
        let app = launch("tripchat", ["-debugChatMany", "YES"])
        XCTAssertTrue(element(app, "chat.header").waitForExistence(timeout: 20))
        sleep(1)
        let bubble = element(app, "chat.bubble.7")
        XCTAssertTrue(bubble.exists, "吹き出しが ない")
        let before = bubble.frame.minY
        bubble.swipeDown(velocity: .slow)
        sleep(1)
        XCTAssertFalse(element(app, "chat.focus").exists, "スクロールの つもりが 重ねが ひらいた")
        XCTAssertTrue(!bubble.exists || bubble.frame.minY > before + 40, "吹き出しの 上から スクロール できない:\(before) → \(bubble.frame.minY)")
    }

    /// 段階96:チャットの 一覧で 名前を 押すと チャット(プロフィールへ 飛ばない)・ 行は 44pt 以上
    func testChatListNameOpensChat() throws {
        let app = launch("chats")
        let row = element(app, "chats.row")
        XCTAssertTrue(row.waitForExistence(timeout: 20), "チャットの 行が ない")
        assertTap(row, "チャットの 行")
        // 名前の あたり(行の 左から 1/4 ・ 上 1/3)を 押す
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3)).tap()
        XCTAssertTrue(element(app, "chat.header").waitForExistence(timeout: 10), "名前を 押しても チャットが ひらかない")
        XCTAssertFalse(element(app, "profile.cover").exists, "プロフィールが ひらいた")
    }
}

private extension Data {
    /// 見本どり:スクショを テストの 結果に のこす(名前つき ・ 消さない)。`SHOTS_DIR` が あれば そこにも 置く
    func write(toFile name: String) {
        XCTContext.runActivity(named: "shot \(name)") { a in
            let att = XCTAttachment(data: self, uniformTypeIdentifier: "public.png")
            att.name = name; att.lifetime = .keepAlways
            a.add(att)
        }
        guard let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"], !dir.isEmpty else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? self.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}
