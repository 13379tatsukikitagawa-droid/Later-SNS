import XCTest

/// 「# じぶんで書く」に 本物の ソフトウェア キーボードで 打つ(日本語の かな・英字)。
/// ・落ちない(以前は 暗い キーボードの 設定で NSInternalInconsistencyException)・字が 入る・「撮る」が キーボードに かくれない・タグは 3つまで
/// Simulator の「Connect Hardware Keyboard」が オンだと キーボードが 出ないので、その 時は スキップする
final class TagInputUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private static let signed = ["-devUID", "sim_user", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                 "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                 "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle"]

    private func launch(_ extra: [String] = []) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-debugRoute", "tag"] + Self.signed + extra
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
        // 4つ目:入らない(「タグは3つまで」)・チップは 3つのまま
        f.typeText("no")
        app.buttons["追加"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["タグは3つまで"].firstMatch.waitForExistence(timeout: 3), "4つ目の ことわりが 出ない")
        XCTAssertFalse(chip(app, "no").exists, "4つ目が 入った")
        // タグが 3つ 出て 欄が のびても「撮る」は キーボードに かくれない
        let kb = app.keyboards.firstMatch.frame, shoot = app.buttons["tag.shoot"].firstMatch.frame
        XCTAssertLessThanOrEqual(shoot.maxY, kb.minY + 1, "「撮る」が キーボードに かくれた")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/tag-ui-3tags.png"))
        ensureKana(app)                                                                  // つぎの テストの ために かなに もどす
    }

    // MARK: 段階64(ユーザーの スクショ 13:32 の 形の まま)

    /// 開いたら すぐ キーボード(欄を タップ しなくても フォーカス)
    func testFieldFocusedWithoutTapping() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-debugRoute", "tag"] + Self.signed
        app.launch()
        let f = field(app)
        XCTAssertTrue(f.waitForExistence(timeout: 20), "書く欄が ない")
        let focused = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: f)
        wait(for: [focused], timeout: 3)
        keep(app.screenshot(), "s64_tag_open")
    }

    /// 改行:変換中は 確定 だけ(タグに ならない)・ 確定した あとの 改行で タグに なる
    func testReturnAddsTagAfterConversion() throws {
        let app = try launch()
        let f = field(app)
        ensureKana(app)
        for key in ["あ", "か", "さ"] { tapKey(app, key) }
        XCTAssertEqual(f.value as? String, "あかさ", "かなが 入らない")
        tapReturn(app, f)                                                                // 変換中:確定 だけ
        sleep(1)
        XCTAssertFalse(chip(app, "あかさ").exists, "変換中の 改行で タグに なった")
        XCTAssertEqual(f.value as? String, "あかさ", "確定で 字が きえた")
        tapReturn(app, f)                                                                // 確定した あと:タグに なる
        XCTAssertTrue(chip(app, "あかさ").waitForExistence(timeout: 3), "確定した あとの 改行で タグに ならない")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "改行で キーボードが 閉じた(続けて 書けない)")
        keep(app.screenshot(), "s64_tag_return")
    }

    /// 右上に ♪ 曲 ・ 📍 場所(× と 同じ 行 ・ 並ぶ ・ 44pt 以上)。📍 は 位置が とれなくても 押せて 場所の シートが 出る
    func testTopRightMusicAndPlace() throws {
        let app = try launch()
        let close = app.buttons["とじる"].firstMatch, music = app.buttons["tag.music"].firstMatch, place = app.buttons["tag.place"].firstMatch
        XCTAssertTrue(music.waitForExistence(timeout: 5) && place.exists && close.exists, "右上の ♪ ・ 📍 が ない")
        let c = close.frame, m = music.frame, p = place.frame, width = app.frame.width
        for (name, r) in [("♪", m), ("📍", p)] {
            XCTAssertGreaterThanOrEqual(min(r.width, r.height), 44, "\(name) が 44pt より 小さい:\(r)")
        }
        XCTAssertEqual(m.midY, c.midY, accuracy: 1, "♪ が × と 同じ 行に ない")
        XCTAssertEqual(p.midY, c.midY, accuracy: 1, "📍 が × と 同じ 行に ない")
        XCTAssertGreaterThanOrEqual(p.minX, m.maxX - 0.5, "♪ と 📍 が かさなった")
        XCTAssertGreaterThan(m.minX, width / 2, "♪ が 右に ない")
        XCTAssertEqual(width - p.maxX, c.minX, accuracy: 1, "右の はしの あきが × と ちがう")
        XCTAssertTrue(music.isHittable && place.isHittable)
        place.tap()                                                                      // 位置が とれて いなくても 押せる
        func item(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch }
        XCTAssertTrue(item("場所をつけない").waitForExistence(timeout: 5), "場所の シートが 出ない")
        XCTAssertTrue(item("ことばで書く").exists, "ことばで 書けない")
        if place.label == "場所をつける" {
            XCTAssertTrue(app.buttons["place.access"].firstMatch.exists, "位置が とれない 時に 許可 / 設定 の ボタンが ない")
        }
        keep(app.screenshot(), "s64_place_sheet")
        // S116E:シートの × は 共通の 部品(LTCloseButton ・ 名前は「とじる」)。タグの 画面の × と 同じ 名前 なので、上に ある シートの 方(あと の 方)を 押す
        let closes = app.buttons.matching(NSPredicate(format: "label == 'とじる'")).allElementsBoundByIndex
        XCTAssertGreaterThanOrEqual(closes.count, 2, "場所の シートの × が ない")
        closes.last?.tap()
    }

    /// 流れる 候補:押した ことばが 入る(3回 続けて 押して 3つ とも 入る ・ タップが 外れない)
    func testFlowingChipTapsLand() throws {
        let app = try launch()
        let add = app.buttons["追加"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        let width = app.frame.width
        var added: [String] = []
        for round in 0..<3 {
            // いま 見えて いる 候補を 1回で 読む(読む あいだに 流れて 位置が ずれない ように)。
            // S117G:チップが 入った 直後は 箱が のびて 候補の 列が 下へ 動く(動きの とちゅうの 木を 読まない よう、見えるまで 少し 待つ ・ 最大 3秒)
            var targets: [(label: String, frame: CGRect)] = []
            for _ in 0..<8 {
                let top = add.frame.maxY                                                   // 箱が のびると「追加」の 行も 下がる(毎回 読む)
                let bottom = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.minY : app.frame.height
                let snap = try app.snapshot()
                var found: [(label: String, frame: CGRect)] = []
                collectButtons(snap, into: &found)
                targets = found.filter { b in
                    b.frame.minY > top && b.frame.maxY < bottom - 2 && b.frame.width >= 60 && b.frame.height >= 40
                        && b.frame.midX > 40 && b.frame.midX < width - 40 && !b.label.hasSuffix("をはずす") && !added.contains(b.label) && b.label != "追加"
                }
                if !targets.isEmpty { break }
                RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            }
            guard let t = targets.first else { XCTFail("押せる 候補が 見えない(\(round))"); return }
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: t.frame.midX, dy: t.frame.midY)).tap()
            XCTAssertTrue(chip(app, t.label).waitForExistence(timeout: 3), "\(t.label) を 押したのに 入らない(タップが 外れた)")
            added.append(t.label)
        }
        keep(app.screenshot(), "s64_tag_chips")
    }

    /// Home → 撮る → タグ画面 → カメラ:画面の ふちまで 黒(ライムの 枠 ・ 内側に 小さく なった 画面 なし)
    func testShootFlowIsBlackToTheEdges() throws {
        let app = XCUIApplication()
        app.launchArguments += Self.signed + ["-debugClock", "13:00:00", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]
        app.launch()
        try XCTSkipUnless(app.buttons["home.zero.invite"].firstMatch.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない")
        let lens = app.buttons["撮る"].firstMatch                                          // 撮る 入口 = 下の # の レンズ(封筒は 閉じた まま)
        try XCTSkipUnless(lens.waitForExistence(timeout: 5), "今日は もう 撮れない")
        sleep(2)
        lens.tap()
        for i in 0..<3 { keep(XCUIScreen.main.screenshot(), "s64_flow_opening\(i)") }   // ひらく 途中(見るだけ)
        let f = field(app)
        XCTAssertTrue(f.waitForExistence(timeout: 10), "タグ画面が 出ない")
        let early = XCUIScreen.main.screenshot()
        sleep(1)
        let settled = XCUIScreen.main.screenshot()
        assertEdges(early, width: app.frame.width, dark: true, "タグ画面(出た 直後)")
        assertEdges(settled, width: app.frame.width, dark: true, "タグ画面")
        keep(settled, "s64_flow_tag")
        let shutter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '長押しで撮る。'")).firstMatch
        let tagShoot = app.buttons["tag.shoot"].firstMatch
        let sys = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        let end = Date().addingTimeInterval(20)
        while Date() < end && !shutter.exists {
            if sys.exists { sys.buttons.element(boundBy: sys.buttons.count - 1).tap() }        // カメラの 許可(どちらでも 画面の 形は 同じ)
            else if tagShoot.exists && tagShoot.isHittable { tagShoot.tap() }
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        try XCTSkipUnless(shutter.exists, "撮影の 画面まで 行けない(今日は もう 撮れない など)")
        sleep(1)
        let cam = XCUIScreen.main.screenshot()
        assertEdges(cam, width: app.frame.width, dark: false, "カメラ")
        keep(cam, "s64_flow_camera")
    }

    /// 段階67(B8):Home の 撮る → タグ画面 は 待たない(前は 見えない 月が ふくらむ 0.7秒 まで 切りかえず、約0.3秒 まっ黒 だった)。
    /// XCUITest の タップは アプリが 落ちつく まで もどらない ので、アプリの 中の 計測(BackTiming の Home→タグ画面)を
    /// 見えない 読み口(`-debugTimingProbe YES`)から 読む:①タップ → ②次の 画面の 最初の コマ → ③キーボードが 出た
    func testShootOpensTagWithoutWaiting() throws {
        let app = XCUIApplication()
        app.launchArguments += Self.signed + ["-debugClock", "13:00:00", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>", "-debugTimingProbe", "YES"]
        app.launch()
        try XCTSkipUnless(app.buttons["home.zero.invite"].firstMatch.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない")
        let lens = app.buttons["撮る"].firstMatch
        try XCTSkipUnless(lens.waitForExistence(timeout: 5), "今日は もう 撮れない")
        sleep(2)
        let probe = app.descendants(matching: .any)["debug.timing"].firstMatch
        XCTAssertTrue(probe.exists, "計測の 読み口が ない")
        lens.tap()
        let deadline = Date().addingTimeInterval(6)
        while !probe.label.contains("③"), Date() < deadline { usleep(200_000) }
        keep(XCUIScreen.main.screenshot(), "s67_open_after_tap")
        XCTAssertTrue(field(app).waitForExistence(timeout: 3), "タグ画面が 出ない")
        let line = probe.label
        let timing = XCTAttachment(string: line); timing.name = "s67_open_timing"; timing.lifetime = .keepAlways; add(timing)
        print("S67_OPEN_TIMING \(line)")
        func ms(_ stage: String) -> Double? {
            guard let part = line.components(separatedBy: "|").first(where: { $0.hasPrefix(stage) }),
                  let v = part.components(separatedBy: "=").last else { return nil }
            return Double(v)
        }
        XCTAssertTrue(line.hasPrefix("Home→タグ画面"), "計測が Home→タグ画面 で ない:\(line)")
        let firstFrame = try XCTUnwrap(ms("②"), "次の 画面の 最初の コマが 記録されない:\(line)")
        let keyboard = try XCTUnwrap(ms("③"), "キーボードが 出ない:\(line)")
        XCTAssertLessThan(firstFrame, Self.firstFrameBudget, "押してから 次の 画面が 出はじめる まで:\(line)")
        XCTAssertLessThan(keyboard, Self.keyboardBudget, "押してから キーボード まで:\(line)")
    }

    /// 段階67:押してから 次の 画面の 最初の コマ(ms ・ Debug の シミュレーター)。
    /// はかった 値:前(0.7秒 待って 切りかえ)991〜1683 → 後 661〜723。のこりは タグ画面を 作る 重さ(約 400)+ はじめての キーボード(約 300)
    private static let firstFrameBudget: Double = 900
    /// 押してから キーボードが 出きる まで(ms)。前 2310〜2546 → 後 1301〜1542
    private static let keyboardBudget: Double = 2000

    // MARK: 段階64 の 道具

    private func keep(_ shot: XCUIScreenshot, _ name: String) {
        let a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    /// 改行キー(右下の 青い キー:変換中は「確定」・ あとは「完了」)。左上の「完了」(変換中 だけ 押せる 別の キー)は さける。
    /// キーボードの 今の 形を 1回 読んで、位置で 押す(要素を 番号で 引きなおすと、キーボードが かわった 時に 外れる)。
    /// 見つからない 時は キーボードの 中身を のこして 改行を 打つ
    private func tapReturn(_ app: XCUIApplication, _ f: XCUIElement) {
        let names: Set<String> = ["確定", "完了", "Done", "done", "Return", "return", "改行", "\n"]
        let kb = app.keyboards.firstMatch
        var keys: [CGRect] = []
        if kb.exists, let snap = try? kb.snapshot() { collectKeys(snap, names: names, into: &keys) }
        if let r = keys.max(by: { $0.maxX + $0.maxY < $1.maxX + $1.maxY }) {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: r.midX, dy: r.midY)).tap()
        } else {
            let tree = XCTAttachment(string: kb.debugDescription); tree.name = "keyboard"; tree.lifetime = .keepAlways; add(tree)
            f.typeText("\n")
        }
    }

    private func collectKeys(_ e: XCUIElementSnapshot, names: Set<String>, into out: inout [CGRect]) {
        if e.elementType == .key || e.elementType == .button, e.isEnabled, names.contains(e.label) || names.contains(e.identifier),
           e.frame.width > 0, e.frame.height > 0 { out.append(e.frame) }
        for c in e.children { collectKeys(c, names: names, into: &out) }
    }

    private func collectButtons(_ e: XCUIElementSnapshot, into out: inout [(label: String, frame: CGRect)]) {
        if e.elementType == .button { out.append((e.label, e.frame)) }
        for c in e.children { collectButtons(c, into: &out) }
    }

    /// 画面の 左右の ふち(はしから 3pt)を 上 15% ・ 25% ・ 35% で 見る。ライムで ない ・ dark なら 黒
    private func assertEdges(_ shot: XCUIScreenshot, width: CGFloat, dark: Bool, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let cg = shot.image.cgImage else { XCTFail("スクショが 読めない", file: file, line: line); return }
        let w = cg.width, h = cg.height, scale = CGFloat(w) / width
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        XCTAssertTrue(drawn, file: file, line: line)
        let inset = Int((3 * scale).rounded())
        for frac in [0.15, 0.25, 0.35] {
            for x in [inset, w - 1 - inset] {
                let y = Int(Double(h) * frac), i = (y * w + x) * 4
                let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
                let lime = g > 170 && r > 120 && b < 150 && g > b + 60
                XCTAssertFalse(lime, "\(name):ふち(\(x),\(y))が ライム rgb(\(r),\(g),\(b))", file: file, line: line)
                if dark { XCTAssertLessThanOrEqual(max(r, g, b), 40, "\(name):ふち(\(x),\(y))が 黒で ない rgb(\(r),\(g),\(b))", file: file, line: line) }
            }
        }
    }
}
