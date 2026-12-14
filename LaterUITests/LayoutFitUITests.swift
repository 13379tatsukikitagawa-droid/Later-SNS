import XCTest

/// 段階5(F-A-01 ・ F-B-03 ・ F-C-02 ・ F-E-04):画面の 大きさが ちがっても 部品が 重ならない。
/// どの シミュレータでも 回せる(SE → Pro Max の 順に 1台ずつ)。部品の 枠(frame)どうしで たしかめる
final class LayoutFitUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    /// Home の 時計を 昼に 止める(夜 0:00〜9:00 に 回すと 消灯の 層が 出て 中身が 読めない)
    private static let signedIn = ["-debugClock", "12:00:00", "-devUID", "sim_user", "-debugNoHandle", "-debugSeedProfile", "YES", "-isSetupCompleted", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-userName", "シム", "-userID", "sim_user", "-notifAskLaterAt", "<date>2099-01-01T00:00:00Z</date>"]
    private static let onboarding = ["-isSetupCompleted", "NO", "-onboardingCompleted", "NO", "-debugName", "たつき"]

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += args
        app.launch()
        return app
    }

    private func assertApart(_ a: XCUIElement, _ b: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let fa = a.frame, fb = b.frame
        XCTAssertFalse(fa.insetBy(dx: 0.5, dy: 0.5).intersects(fb.insetBy(dx: 0.5, dy: 0.5)), "\(what) が 重なって いる:\(fa) / \(fb)", file: file, line: line)
    }

    private func assertInsideWidth(_ e: XCUIElement, _ app: XCUIApplication, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let w = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(e.frame.minX, w.minX - 0.5, "\(what) が 左に はみ出す", file: file, line: line)
        XCTAssertLessThanOrEqual(e.frame.maxX, w.maxX + 0.5, "\(what) が 右に はみ出す", file: file, line: line)
    }

    /// F-B-03 ・ S116:Friend 0人の Home(Lattagにいる人)。見出し → さがす 欄 → 招待 が 重ならず、招待は「今日の フィルム」の バーより 上
    func testZeroFriendsHomeFitsAboveFilmBar() throws {
        let app = launch(Self.signedIn)
        let env = app.buttons["home.zero.invite"].firstMatch
        try XCTSkipUnless(env.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(2)
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '今日のフィルム'")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "今日の フィルムの バーが ない")
        XCTAssertLessThanOrEqual(env.frame.maxY, bar.frame.minY, "招待の 行が バーに かくれる")
        XCTAssertGreaterThanOrEqual(env.frame.height, 44)
        let head = app.staticTexts["Find your people"].firstMatch
        XCTAssertTrue(head.exists, "見出しが ない")
        XCTAssertFalse(app.buttons["zero.envelope"].exists, "封筒が のこって いる(S116 で 消した)")
        let search = app.buttons["home.zero.search"].firstMatch
        XCTAssertTrue(search.exists, "さがす 欄が ない")
        XCTAssertLessThanOrEqual(head.frame.maxY, search.frame.minY + 0.5, "見出しと さがす 欄が 重なる")
        XCTAssertLessThanOrEqual(search.frame.maxY, env.frame.minY + 0.5, "さがす 欄と 招待が 重なる")
        let bell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '通知'")).firstMatch
        if bell.exists { XCTAssertLessThanOrEqual(bell.frame.maxY, head.frame.minY, "上の バーと 見出しが 重なる") }
    }

    /// S116:［Lattagに友だちを招待］→ 4行の よぶ シート(LINE ・ QR ・ リンク ・ ストーリー)
    func testZeroFriendsInviteOpensSheet() throws {
        let app = launch(Self.signedIn)
        let cta = app.buttons["home.zero.invite"].firstMatch
        try XCTSkipUnless(cta.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない(この 端末の アカウントに Friend が いる)")
        sleep(1)
        cta.tap()
        // シミュレーターで サーバーに つながらない 時は「リンクを作れませんでした」の 知らせ(direct / story が そろわないと ひらかない ・ 決まり5)
        let line = app.descendants(matching: .any)["invite.line"].firstMatch
        let failed = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'リンクを作れませんでした'")).firstMatch
        let end = Date().addingTimeInterval(15)
        while Date() < end && !line.exists && !failed.exists { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
        try XCTSkipIf(failed.exists && !line.exists, "招待リンクを 作れない(サーバーに つながらない)。見た目は -debugSheet invitecard の スクショで 確かめる")
        XCTAssertTrue(line.exists, "よぶ シートが ひらかない")
        for id in ["invite.qr", "invite.link", "invite.story"] { XCTAssertTrue(app.descendants(matching: .any)[id].firstMatch.exists, "\(id) が ない") }
        XCTAssertTrue(app.buttons["あとで"].firstMatch.exists)
    }

    /// v172 ・ S116:0人の Home の 撮る 入口は 下の # の レンズ → 撮影の 画面
    func testZeroFriendsLensOpensCamera() throws {
        // 時計を 昼に 決める(0:00〜9:00 は 撮れない 時間なので、本当の 時計だと 夜中に 落ちる)
        let app = launch(Self.signedIn + ["-debugClock", "13:00:00"])
        try XCTSkipUnless(app.buttons["home.zero.invite"].firstMatch.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない")
        let lens = app.buttons["撮る"].firstMatch
        try XCTSkipUnless(lens.waitForExistence(timeout: 5), "今日は もう 撮れない")
        sleep(2)
        lens.tap()
        let shutter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '長押しで撮る。' OR label == '今日を撮る'")).firstMatch
        let alert = app.alerts.firstMatch
        let sys = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        let end = Date().addingTimeInterval(15)
        while Date() < end && !shutter.exists && !alert.exists && !sys.exists { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
        if !(shutter.exists || alert.exists || sys.exists) { print("ZERO-LENS-DUMP\n" + app.debugDescription) }
        XCTAssertTrue(shutter.exists || alert.exists || sys.exists, "# の レンズを 押しても 撮影の 画面が ひらかない")
    }

    /// F-A-01:サインイン。見出しと Apple の 丸、規約の 行は 重ならず、画面の 中
    func testOnboardingSignInFits() throws {
        let app = launch(["-debugOnbStep", "in"] + Self.onboarding)
        let apple = app.buttons["Appleで続ける"].firstMatch
        XCTAssertTrue(apple.waitForExistence(timeout: 20))
        sleep(1)
        let heading = app.descendants(matching: .any)["昨日を共有するSNS"].firstMatch
        XCTAssertTrue(heading.exists)
        assertApart(heading, apple, "見出しと Apple の 丸")
        XCTAssertLessThan(heading.frame.maxY, apple.frame.minY)
        let terms = app.buttons["利用規約"].firstMatch
        XCTAssertTrue(terms.exists)
        XCTAssertLessThanOrEqual(terms.frame.maxY, app.windows.firstMatch.frame.maxY)
    }

    /// F-A-01:名前。「つぎへ」は 入力欄 ・ チェキ(アイコンの 写真を えらぶ)に 重ならない(キーボードが 出て いても)
    func testOnboardingNameFits() throws {
        let app = launch(["-debugOnbStep", "name"] + Self.onboarding)
        let next = app.buttons["次へ"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        sleep(2)
        let icon = app.buttons["ob.cheki"].firstMatch                       // 2026-12-08:アイコンの 行は 消した。チェキ = アイコンの 写真を えらぶ ボタン
        XCTAssertEqual(icon.label, "アイコンの写真を選ぶ")
        let field = app.textFields.firstMatch
        XCTAssertTrue(icon.exists && field.exists)
        assertApart(next, icon, "「つぎへ」と チェキ")
        assertApart(next, field, "「つぎへ」と 名前の 欄")
        assertApart(icon, field, "チェキと 名前の 欄")
    }

    /// F-A-01:タグ。「つぎへ」は「+ じぶんで」に 重ならない
    func testOnboardingTagFits() throws {
        let app = launch(["-debugOnbStep", "tag"] + Self.onboarding)
        let next = app.buttons["次へ"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        sleep(1)
        let own = app.buttons["+ 自分で"].firstMatch
        XCTAssertTrue(own.exists)
        assertApart(next, own, "「つぎへ」と「+ じぶんで」")
        XCTAssertLessThan(own.frame.maxY, next.frame.minY)
    }

    /// F-C-02:撮影。はじめての 案内は 1つだけ(シャッターの 上の 吹き出しは 出さない)・タグの 列は シャッターに かからない
    func testCaptureOneHintAndTagsClearShutter() throws {
        let app = launch(["-debugRoute", "capture"])
        let shutter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '長押しで撮る。'")).firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 20))
        sleep(3)                                                   // 案内が 出る なら 1.3秒で 出る
        XCTAssertFalse(app.staticTexts["長押しで撮る"].exists, "シャッターの 上の 吹き出しが 出て いる")
        let chip = app.buttons["#エモい"].firstMatch
        XCTAssertTrue(chip.exists)
        assertApart(chip, shutter, "タグと シャッター")
        XCTAssertLessThan(chip.frame.maxY, shutter.frame.minY)
    }

    /// 段階77:撮影画面の タグの 数は # ボタンの 札(値で 読む)。2つ目の タグも ファインダーの 中に 切れずに 入る
    func testCaptureTagCountOnHashAndChipsInsideFinder() throws {
        let app = launch(["-debugRoute", "capture"])
        let hash = app.buttons["タグを直す"].firstMatch
        XCTAssertTrue(hash.waitForExistence(timeout: 20))
        sleep(2)
        XCTAssertEqual(hash.value as? String, "タグ2個。3個まで")
        let first = app.buttons["#エモい"].firstMatch, second = app.buttons["#天気よすぎ"].firstMatch
        XCTAssertTrue(first.exists && second.exists)
        let w = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(second.frame.maxX, w.maxX - 14, "2つ目の タグが ファインダーの 外に 切れる:\(second.frame)")
        assertApart(first, second, "タグどうし")
        assertApart(second, hash, "タグと # ボタン")
    }

    /// 段階77:ID の 段は 使われて いる ID から 始めない(はじめの ID は たしかめて から 入れる)
    func testOnboardingIDDoesNotStartTaken() throws {
        let app = launch(["-debugOnbStep", "id"] + Self.onboarding)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        let end = Date().addingTimeInterval(15)
        func current() -> String { let v = (field.value as? String) ?? ""; return v == "your_id" ? "" : v }      // 空の 時は 置き字が 値に なる
        while Date() < end && current().isEmpty { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
        let v = current()
        XCTAssertTrue(v.hasPrefix("tatsuki"), "はじめの ID が 入らない:\(v)")
        sleep(8)                                                     // たしかめ おわる まで(6秒で 切る)
        XCTAssertFalse(app.staticTexts["使われてる"].exists, "使われて いる ID から 始まった")
    }

    /// 段階56 の レビュー:撮影画面の 上の 列(もどる)は Dynamic Island / ノッチの 下(安全域の 中)。
    /// DEBUG の 撮影画面も CaptureFlow と 同じ 測りかた(CaptureLayout.fullScreen)。ホームバーの ある 端末(高さ 812 以上)は 上が 44 以上 あく
    func testCaptureTopRowBelowSensorHousing() throws {
        let app = launch(["-debugRoute", "capture"])
        let back = app.buttons["戻る"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 20))
        sleep(1)
        let screen = app.windows.firstMatch.frame
        let minTop: CGFloat = screen.height >= 812 ? 56 : 30
        XCTAssertGreaterThanOrEqual(back.frame.minY, minTop, "もどる が 上の はし(センサーの 所)に かかって いる:\(back.frame)")
        let shutter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '長押しで撮る。'")).firstMatch
        XCTAssertTrue(shutter.exists)
        XCTAssertLessThanOrEqual(shutter.frame.maxY, screen.maxY, "シャッターが 画面の 外")
    }

    /// 段階56 の レビュー:本物の 撮影の 流れ(Home の # の レンズ → CaptureFlow)でも、上の 列は 安全域の 中(本物の 安全域で 測る)
    func testRealCaptureFlowTopRowBelowSensorHousing() throws {
        let app = launch(Self.signedIn + ["-debugClock", "13:00:00"])
        try XCTSkipUnless(app.buttons["home.zero.invite"].firstMatch.waitForExistence(timeout: 25), "Friend 0人の Home が 出ない")
        let lens = app.buttons["撮る"].firstMatch
        try XCTSkipUnless(lens.waitForExistence(timeout: 5), "今日は もう 撮れない")
        sleep(2)
        lens.tap()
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
        let back = app.buttons["戻る"].firstMatch
        XCTAssertTrue(back.exists)
        let screen = app.windows.firstMatch.frame
        let minTop: CGFloat = screen.height >= 812 ? 56 : 30
        XCTAssertGreaterThanOrEqual(back.frame.minY, minTop, "本物の 撮影画面で もどる が センサーの 所に かかって いる:\(back.frame)")
    }

    /// 段階56 の レビュー:ひらいた 直後の「…」→「この写真を消す」→ 2つ目の 確認(「消す」)が 出る(1つ目が 閉じた あとに 出す)
    func testRevealMenuDeleteAsksTwice() throws {
        let app = launch(["-debugRoute", "reveal0"])
        let menu = app.buttons["reveal.menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        sleep(1)
        menu.tap()
        let del = app.buttons["この写真を消す"].firstMatch
        XCTAssertTrue(del.waitForExistence(timeout: 5), "「…」で 消すが 出ない")
        del.tap()
        XCTAssertTrue(app.staticTexts["この写真を消しますか?"].firstMatch.waitForExistence(timeout: 5), "2つ目の 確認が 出ない")
        XCTAssertTrue(app.buttons["消す"].firstMatch.exists, "2つ目の 確認に「消す」が ない")
    }

    /// 段階56 の レビュー:24:00 の きまりは まだ 見て いない 時 だけ、ひらいた あとの 下の 段に 出る
    func testRevealPostRuleOnlyUntilSeen() throws {
        let first = launch(["-debugRoute", "reveal0", "-reveal.postRuleSeen.s56", "NO"])
        XCTAssertTrue(first.buttons["投稿する"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(first.descendants(matching: .any)["reveal.postRule"].waitForExistence(timeout: 3), "はじめての 時に 24:00 の きまりが 出ない")
        first.terminate()
        let again = launch(["-debugRoute", "reveal0", "-reveal.postRuleSeen.s56", "YES"])
        XCTAssertTrue(again.buttons["投稿する"].firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        XCTAssertFalse(again.descendants(matching: .any)["reveal.postRule"].exists, "見た あとも 24:00 の きまりが 出る")
    }

    /// 段階43:PHOTO / VIDEO の 列(ファインダーの 下 ・ 押せる 高さ 44 ・ 選択状態)。タップと 左右スワイプで 切りかわり、
    /// 動画の 時は 秒数の 札と シャッターの 名前が 変わる。タグの カプセル(ファインダーの 中)は 列より 上
    func testCaptureModeRowSwitchesPhotoAndVideo() throws {
        let app = launch(["-debugRoute", "capture"])
        let photo = app.buttons["capture.mode.photo"].firstMatch
        let video = app.buttons["capture.mode.video"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        sleep(1)
        XCTAssertTrue(video.exists)
        XCTAssertGreaterThanOrEqual(photo.frame.height, 44)
        XCTAssertGreaterThanOrEqual(video.frame.height, 44)
        XCTAssertTrue(photo.isSelected, "はじめは 写真")
        XCTAssertFalse(video.isSelected)
        let shutter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '長押しで撮る。'")).firstMatch
        XCTAssertTrue(shutter.exists)
        XCTAssertLessThanOrEqual(photo.frame.maxY, shutter.frame.minY + 0.5, "列が シャッターに かかる")
        let chip = app.buttons["#エモい"].firstMatch
        XCTAssertTrue(chip.exists)
        XCTAssertLessThanOrEqual(chip.frame.maxY, photo.frame.minY + 0.5, "タグの カプセルが 列に かかる")
        XCTAssertFalse(app.descendants(matching: .any)["capture.videoTimer"].exists, "写真の 時に 秒数の 札が 出て いる")

        video.tap()
        let videoShutter = app.buttons["押している間、録画。10秒まで"].firstMatch
        XCTAssertTrue(videoShutter.waitForExistence(timeout: 3), "動画の シャッターに ならない")
        XCTAssertTrue(app.buttons["capture.mode.video"].firstMatch.isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["capture.videoTimer"].exists, "動画の 秒数の 札が ない")
        XCTAssertTrue(app.staticTexts["押している間、録画・10秒まで"].exists)

        // 左右スワイプ(右へ = 写真)
        let row = app.buttons["capture.mode.video"].firstMatch
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 120, dy: 0)))
        XCTAssertTrue(shutter.waitForExistence(timeout: 3), "スワイプで 写真に もどらない")
        XCTAssertTrue(app.buttons["capture.mode.photo"].firstMatch.isSelected)
    }

    /// 段階43:録画中(DEBUG の 止めた 見た目)。秒数の 札 ・ ヒント ・ 録画を 止める シャッター
    func testCaptureRecordingStateShows() throws {
        let app = launch(["-debugRoute", "capture", "-debugCaptureMode", "recording"])
        let stop = app.buttons["録画を止める"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["離すと止まる"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["capture.videoTimer"].exists)
    }

    /// F-E-04:自分の プロフィール。輪は SINCE の 字に 重ならない・右上の［友だち］と 歯車は 1つの カプセルで 同じ 列(重ならない ・ 画面の 中)
    /// (2026-12-09:「カバー」の チップは［友だち］に かえた。カバーは［編集］の 中)
    func testProfileRingAndTopActionsFit() throws {
        let app = launch(["-debugRoute", "profilebereal"])
        let ring = app.descendants(matching: .any)["profileRing"].firstMatch
        XCTAssertTrue(ring.waitForExistence(timeout: 20))
        sleep(1)
        let since = app.descendants(matching: .any)["profileSince"].firstMatch
        XCTAssertTrue(since.exists)
        XCTAssertGreaterThanOrEqual(ring.frame.width, 120, "profileRing が ガラスの 輪(160pt × k)で なく 写真(100pt)を 測って いる")
        assertApart(ring, since, "ガラスの 輪と SINCE")
        XCTAssertLessThanOrEqual(ring.frame.maxX, app.windows.firstMatch.frame.maxX - 8 + 0.5, "輪が 右へ はみ出す")
        let friends = app.buttons["profile.friends"].firstMatch
        let gear = app.buttons["設定"].firstMatch
        XCTAssertTrue(friends.exists && gear.exists)
        XCTAssertFalse(app.buttons["カバーを変える"].exists, "古い「カバー」の チップが のこって いる")
        assertApart(friends, gear, "［友だち］と 歯車")
        XCTAssertLessThan(friends.frame.maxX, gear.frame.minX + 0.5, "［友だち］が 歯車の 左に ない")
        XCTAssertEqual(friends.frame.midY, gear.frame.midY, accuracy: 2, "［友だち］が 歯車と 同じ 列に ない")
        XCTAssertGreaterThanOrEqual(friends.frame.width, 44 - 0.5); XCTAssertGreaterThanOrEqual(friends.frame.height, 44 - 0.5)
        assertInsideWidth(gear, app, "歯車")
    }

    /// S116B:Trip 0件(写真 → 見出し → ライムの［Tripをつくる］→［QRを読む］［リンク・KEY］)が 重ならず、下の バーより 上
    func testTripEmptyFitsAboveFilmBar() throws {
        let app = launch(["-debugRoute", "yesterday", "-debugTab", "1", "-debugTrips", "none", "-debugClock", "12:00:00"])
        let card = app.buttons["trip.empty.card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20), "Trip 0件の 券が ない")
        sleep(1)
        let join = app.buttons["trip.empty.join.qr"].firstMatch, link = app.buttons["trip.empty.join.link"].firstMatch
        XCTAssertTrue(join.exists && link.exists, "参加の 2枚の タイルが ない")
        assertApart(join, link, "［QRを読む］と［リンク・KEY］")
        XCTAssertEqual(card.label, "Tripを作る", "ライムの ボタン = Trip を つくる")
        assertApart(card, join, "券と［QRを読む］")
        XCTAssertGreaterThanOrEqual(card.frame.height, 44); XCTAssertGreaterThanOrEqual(join.frame.height, 44)
        let bar = app.buttons["home.filmBar"].firstMatch
        if bar.exists { XCTAssertLessThanOrEqual(join.frame.maxY, bar.frame.minY + 0.5, "［QRを読む］が バーに かくれる") }
    }

    /// 段階67(C10):友だち前の 相手の プロフィール。頭の 下の 1行(鍵の 説明)は ガラスの 輪の すぐ 下
    /// (輪に 重ならない ・ 前の 204 決めうちの 時の 大きな 空き(約 100pt)を のこさない)
    func testPreFriendHeadHasNoGapUnderRing() throws {
        let app = launch(Self.signedIn + ["-debugRoute", "friendprofile", "-debugRel", "none"])
        let ring = app.descendants(matching: .any)["profileRing"].firstMatch
        XCTAssertTrue(ring.waitForExistence(timeout: 20), "輪が ない")
        sleep(1)
        let line = app.staticTexts["友達だけに写真を見せています"].firstMatch
        XCTAssertTrue(line.exists, "鍵の 説明の 行が ない")
        let gap = line.frame.minY - ring.frame.maxY
        XCTAssertGreaterThanOrEqual(gap, 8, "鍵の 説明が 輪に 近すぎる(\(ring.frame) / \(line.frame))")
        XCTAssertLessThanOrEqual(gap, 64, "輪の 下に 大きな 空きが のこる(\(gap)pt)")
    }

    /// 段階57 の レビュー:鍵垢の 友だち前(申請 なし ・ 申請が 来た)。封を した チェキが ガラスの 輪に 重ならない
    func testSealedChekiClearsProfileRing() throws {
        for rel in ["none", "incoming"] {
            let app = launch(Self.signedIn + ["-debugRoute", "friendprofile", "-debugRel", rel, "-debugStrangerToday", "photo"])
            let ring = app.descendants(matching: .any)["profileRing"].firstMatch
            XCTAssertTrue(ring.waitForExistence(timeout: 20), "輪が ない(\(rel))")
            sleep(1)
            let sealed = app.descendants(matching: .any)["profile.sealed"].firstMatch
            XCTAssertTrue(sealed.exists, "封を した チェキが ない(\(rel))")
            XCTAssertGreaterThanOrEqual(ring.frame.width, 120, "profileRing が ガラスの 輪を 測って いない")
            // 段階93:札は カバーの 上では なく 下の「今日の写真」の ぼかしの 上(輪より 下)
            XCTAssertGreaterThan(sealed.frame.minY, ring.frame.maxY, "札が 輪より 上に ある(\(rel))")
            app.terminate()
        }
    }

    /// 段階57 の レビュー:公開垢の 友だち前は「友だちになると見られる」と 言わない(公開の 写真が 見られる)
    func testPublicProfileHasNoSealedCheki() throws {
        let app = launch(Self.signedIn + ["-debugRoute", "friendprofile", "-debugRel", "none", "-debugVis", "public", "-debugRecent", "4"])
        XCTAssertTrue(app.descendants(matching: .any)["profileRing"].firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        XCTAssertFalse(app.descendants(matching: .any)["profile.sealed"].firstMatch.exists, "公開垢に 封を した チェキが 出て いる")
        XCTAssertFalse(app.staticTexts["友達になると見られる"].exists)
    }

    /// 段階57 の レビュー:Friends の 自分の ID カード。@ID / ［IDを決める］の 押せる 所は 44pt 以上
    func testFriendsMyIDTapTarget() throws {
        let app = launch(Self.signedIn + ["-debugRoute", "friends"])
        let id = app.descendants(matching: .any)["friends.myID"].firstMatch
        XCTAssertTrue(id.waitForExistence(timeout: 20), "自分の ID の ボタンが ない")
        XCTAssertGreaterThanOrEqual(id.frame.height, 44 - 0.5, "押せる 所が 44pt より 小さい:\(id.frame)")
        assertInsideWidth(id, app, "自分の ID")
        let qr = app.buttons["friends.qr"].firstMatch
        if qr.exists { assertApart(id, qr, "自分の ID と QR") }
    }

    /// 段階47:公開垢の 相手の プロフィール。線の「フォロー」と ライムの「友だちに追加」(a4df32c で「友だち申請」から 改名)が 重ならず 画面の 中
    func testPublicProfileButtonsFit() throws {
        let app = launch(["-debugRoute", "friendprofile", "-debugRel", "none", "-debugVis", "public", "-debugRecent", "4"])
        let follow = app.buttons["profile.follow"].firstMatch
        XCTAssertTrue(follow.waitForExistence(timeout: 20), "フォローの ボタンが ない")
        let request = app.buttons["友達に追加"].firstMatch
        XCTAssertTrue(request.exists, "友だちに追加の ボタンが ない")
        assertApart(follow, request, "フォローと 友だちに追加")
        XCTAssertGreaterThanOrEqual(follow.frame.height, 44)
        assertInsideWidth(follow, app, "フォロー")
        assertInsideWidth(request, app, "友達に追加")
    }

    /// 段階47:鍵 → 公開 の 確認(4行 + ボタン)が 画面の 中に 入り、ボタンが 押せる 大きさ
    func testVisibilityConfirmFits() throws {
        let app = launch(["-debugRoute", "visibility", "-debugVisTarget", "public"])
        let confirm = app.buttons["visibility.confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 20), "確認の ボタンが ない")
        let pub = app.buttons["visibility.public"].firstMatch, priv = app.buttons["visibility.private"].firstMatch
        XCTAssertTrue(pub.exists && priv.exists)
        assertApart(pub, priv, "鍵と 公開")
        XCTAssertLessThanOrEqual(confirm.frame.maxY, app.windows.firstMatch.frame.maxY, "確認の ボタンが 画面の 外")
        XCTAssertGreaterThanOrEqual(confirm.frame.height, 44)
        assertInsideWidth(confirm, app, "確認の ボタン")
    }

    // MARK: 段階48:上の バー(通知 ・ Lattag の 題 ・ プロフィール)が ステータスバー(時計)と 重ならない

    /// ステータスバーの 下端。見本どりの 画面(-debugRoute)は 重ねた 見本の 帯、本物は SpringBoard の ステータスバー
    private func statusBarBottom(_ app: XCUIApplication) -> CGFloat? {
        let mock = app.descendants(matching: .any)["debug.statusBar"].firstMatch
        if mock.exists { return mock.frame.maxY }
        for bar in [XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch, app.statusBars.firstMatch] where bar.exists && bar.frame.height > 0 {
            return bar.frame.maxY
        }
        return nil
    }

    /// 通知 ・ 題 ・ プロフィールが ステータスバーの 下に あり、題が 画面の 中で 2つの ボタンと 重ならない。3つの 枠を 返す
    @discardableResult
    private func assertTopBarClear(_ app: XCUIApplication, _ page: String, file: StaticString = #filePath, line: UInt = #line) -> [CGRect] {
        let bell = app.buttons["topBar.bell"].firstMatch
        let title = app.descendants(matching: .any)["topBar.title"].firstMatch
        let profile = app.buttons["topBar.profile"].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 25), "\(page):通知が ない", file: file, line: line)
        XCTAssertTrue(title.exists, "\(page):題(Lattag)が ない", file: file, line: line)
        XCTAssertTrue(profile.exists, "\(page):プロフィールが ない", file: file, line: line)
        guard let bottom = statusBarBottom(app) else { XCTFail("\(page):ステータスバーが 見つからない", file: file, line: line); return [] }
        for (e, what) in [(bell, "通知"), (title, "題"), (profile, "プロフィール")] {
            XCTAssertGreaterThanOrEqual(e.frame.minY, bottom - 0.5, "\(page):\(what)が ステータスバーに 重なる(上端 \(e.frame.minY) < \(bottom))", file: file, line: line)
        }
        let win = app.windows.firstMatch.frame
        XCTAssertGreaterThan(title.frame.width, 20, "\(page):題が つぶれて いる", file: file, line: line)
        XCTAssertTrue(win.contains(title.frame.insetBy(dx: 0.5, dy: 0.5)), "\(page):題が 画面から はみ出す \(title.frame)", file: file, line: line)
        assertApart(title, bell, "\(page):題と 通知", file: file, line: line)
        assertApart(title, profile, "\(page):題と プロフィール", file: file, line: line)
        return [bell.frame, title.frame, profile.frame]
    }

    /// 段階48:本物の Home(Friends)→ Trip。どちらも 時計の 下 ・ 移っても バーは 動かない(v133)
    func testTopBarBelowStatusBarHomeAndTrip() throws {
        let app = launch(Self.signedIn)
        let home = assertTopBarClear(app, "Home")
        let tabBtn = app.tabBars.buttons["Trip"].exists ? app.tabBars.buttons["Trip"].firstMatch : app.buttons["Trip"].firstMatch
        XCTAssertTrue(tabBtn.waitForExistence(timeout: 5), "Trip の タブが ない")
        tabBtn.tap()
        sleep(1)
        let trip = assertTopBarClear(app, "Trip(本物)")
        for (a, b) in zip(home, trip) { XCTAssertEqual(a.minY, b.minY, accuracy: 0.5, "Home → Trip で 上の バーが 動いた") }
    }

    /// 段階48:見本どりの Trip 0件(SE で 題が 時計に 重なって 見えなかった 画面)
    func testTopBarBelowStatusBarTripRoute() throws {
        let app = launch(["-debugRoute", "yesterday", "-debugTab", "1", "-debugTrips", "none", "-debugClock", "12:00:00"])
        XCTAssertTrue(app.descendants(matching: .any)["trip.empty.card"].firstMatch.waitForExistence(timeout: 25), "Trip 0件の カードが ない")
        assertTopBarClear(app, "Trip")
    }

    /// 段階48:見本どりの Friends(友だち あり)
    func testTopBarBelowStatusBarFriendsRoute() throws {
        let app = launch(["-debugRoute", "yesterday", "-debugTab", "0", "-debugClock", "12:00:00"])
        assertTopBarClear(app, "Friends")
    }

    /// 段階51:Friends の 一覧(`-debugRoute friends -debugFriends 3`)。もどる ・ QR ・ 検索欄は 時計の 下に 縦に 並び 重ならない ・ DM の 吹き出し(チャット)は 出ない。
    /// 段階81 から Debug は API モード(DM が ひらく)。見本の 3人は 相互で ない(`-debugDM` なし)ので 行の 吹き出しは 出ない。
    /// DM が 閉じた 版(`-socialBackendApi NO` = CloudKit だけ)では 右上の チャットの 一覧(段階87)も 出ない
    func testFriendsListTopStackAndNoChat() throws {
        let app = launch(["-debugRoute", "friends", "-debugFriends", "3", "-debugClock", "12:00:00"])
        let back = app.buttons["friends.back"].firstMatch
        let qr = app.buttons["friends.qr"].firstMatch
        let field = app.descendants(matching: .any)["friends.search"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 25), "もどるが ない")
        XCTAssertTrue(qr.exists && field.exists, "QR か 検索欄が ない")
        if let bottom = statusBarBottom(app) {
            XCTAssertGreaterThanOrEqual(back.frame.minY, bottom - 0.5, "もどるが ステータスバーに 重なる")
            XCTAssertGreaterThanOrEqual(qr.frame.minY, bottom - 0.5, "QR が ステータスバーに 重なる")
        }
        XCTAssertGreaterThanOrEqual(field.frame.minY, back.frame.maxY, "検索欄が もどるに 重なる")
        assertApart(back, qr, "もどる と QR")
        assertInsideWidth(field, app, "検索欄")
        XCTAssertEqual(app.buttons.matching(identifier: "friends.chat").count, 0, "相互で ない 友だちの 行に DM の 吹き出しが ある")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'SHOT TODAY'")).firstMatch.exists, "撮った 人数が 出て いる")
        app.terminate()

        // DM が 閉じた 版:チャットの 入口は 1つも 出ない(右上の 一覧 ・ 行の 吹き出し)
        let closed = launch(["-debugRoute", "friends", "-debugFriends", "3", "-debugClock", "12:00:00", "-socialBackendApi", "NO"])
        XCTAssertTrue(closed.buttons["friends.back"].firstMatch.waitForExistence(timeout: 25), "もどるが ない(DM が 閉じた 版)")
        XCTAssertEqual(closed.buttons.matching(NSPredicate(format: "label == 'チャット'")).count, 0, "DM が 閉じて いるのに チャットの ボタンが ある")
        XCTAssertFalse(closed.buttons["capsule.chats"].exists, "DM が 閉じて いるのに チャットの 一覧の 入口が ある")
        XCTAssertEqual(closed.buttons.matching(identifier: "friends.chat").count, 0, "DM が 閉じて いるのに 行の 吹き出しが ある")
    }

    /// 段階60:解禁の 選ぶ 画面(UnlockPostView)。ひらいている 間(55%)も ひらいた 後も、上の「きのう・1/3」は 時計の 下 ・ 2つの 状態で 同じ 高さ
    func testUnlockPostHeaderBelowStatusBarBothStates() throws {
        var tops: [CGFloat] = []
        for route in ["unlockdev", "unlockpost"] {
            let app = launch(["-debugRoute", route])
            let header = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '昨日・1/3'")).firstMatch
            XCTAssertTrue(header.waitForExistence(timeout: 25), "\(route):上の 見出しが ない")
            sleep(1)
            if let bottom = statusBarBottom(app) {
                XCTAssertGreaterThanOrEqual(header.frame.minY, bottom - 0.5, "\(route):見出しが ステータスバーに 重なる(上端 \(header.frame.minY) < \(bottom))")
            }
            let win = app.windows.firstMatch.frame
            XCTAssertTrue(win.contains(header.frame.insetBy(dx: 0.5, dy: 0.5)), "\(route):見出しが 画面から はみ出す \(header.frame)")
            if route == "unlockpost" {
                let keep = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '自分だけ' OR label ==[c] 'keep it to me'")).firstMatch
                XCTAssertTrue(keep.waitForExistence(timeout: 5), "自分だけ の ボタンが ない")
                XCTAssertLessThanOrEqual(keep.frame.maxY, win.maxY - 20, "ボタンが ホームの バーに かかる \(keep.frame)")
            }
            tops.append(header.frame.minY)
            app.terminate()
        }
        XCTAssertEqual(tops[0], tops[1], accuracy: 0.5, "ひらいている 間と ひらいた 後で 見出しの 高さが ちがう(セーフエリアの 扱いが ちがう)")
    }
    /// S118I:友だちの QR を 読む → 全画面の 人の ページ(大きな 写真 ・ 大きな 名前 ・ 大きな 主ボタン)。主ボタンは 押せて、下の バーに かからない
    func testScannedFriendShowsBigPersonPage() throws {
        let app = launch(["-debugRoute", "friendscan", "-debugScanFound", "none"])
        let primary = app.buttons["personPage.primary"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout: 25), "QR を 読んだ あとに 人の ページが 出ない")
        sleep(1)
        XCTAssertTrue(primary.isHittable, "主ボタンが 押せない")
        XCTAssertGreaterThanOrEqual(primary.frame.height, 56, "主ボタンが 小さい")
        let win = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(primary.frame.width, win.width - 48, "主ボタンが 画面の 幅いっぱいで ない")
        XCTAssertLessThanOrEqual(primary.frame.maxY, win.maxY - 20, "主ボタンが ホームの バーに かかる")
        let name = app.staticTexts["personPage.name"].firstMatch
        XCTAssertTrue(name.exists, "名前が ない")
        XCTAssertEqual(name.label, "りこ", "読んだ 人の 名前が 出ない")
        XCTAssertTrue(app.staticTexts["@riko_6982"].exists, "@ID が ない")
        XCTAssertGreaterThan(name.frame.minY, win.height * 0.3, "名前が 写真の 下に ない(写真が 小さい)")
        XCTAssertGreaterThanOrEqual(name.frame.height, 34, "名前が 小さい")
        assertApart(name, primary, "名前と 主ボタン")
        let close = app.buttons["personPage.close"].firstMatch
        XCTAssertTrue(close.exists && close.frame.height >= 44, "とじるが ない か 小さい")
        if let bottom = statusBarBottom(app) { XCTAssertGreaterThanOrEqual(close.frame.minY, bottom - 0.5, "とじるが ステータスバーに 重なる") }
        // 押すと 申請中(見本は 送らない)
        primary.tap()
        let requested = app.buttons.matching(NSPredicate(format: "identifier == 'personPage.primary' AND label == 'リクエスト済み'")).firstMatch
        XCTAssertTrue(requested.waitForExistence(timeout: 5), "押した あと「リクエスト済み」に ならない")
    }

    /// S118I:/u/<ID> の 人の ページ。相手から 申請が 来て いれば「追加」(承認)・ 友だち / 申請中 は 灰で 押せない
    func testFriendLinkPersonPageStates() throws {
        for (rel, label, enabled) in [("incoming", "追加", true), ("requested", "リクエスト済み", false), ("friend", "友達", false)] {
            let app = launch(["-debugRoute", "friendlink", "-debugLinkRelation", rel])
            let primary = app.buttons["personPage.primary"].firstMatch
            XCTAssertTrue(primary.waitForExistence(timeout: 25), "\(rel):主ボタンが ない")
            XCTAssertEqual(primary.label, label, "\(rel):字が ちがう")
            XCTAssertEqual(primary.isEnabled, enabled, "\(rel):押せるかが ちがう")
            XCTAssertTrue(primary.isHittable, "\(rel):主ボタンが 見えない")
            assertInsideWidth(primary, app, "\(rel):主ボタン")
            app.terminate()
        }
    }

    /// S118P:まだ 見られない 自分の 昨日(BeReal の ぼかし)。白い ボタンは 押せて 44pt 以上 ・ 写真の 中 ・ 画面の 中
    func testLockedYesterdayShootButtonHittable() throws {
        let app = launch(Self.signedIn + ["-debugRoute", "lockeds118", "-debugLockedFocus", "own"])
        let shoot = app.buttons["home.yesterday.shoot"].firstMatch
        XCTAssertTrue(shoot.waitForExistence(timeout: 25), "白い ボタンが ない")
        sleep(1)
        XCTAssertTrue(shoot.isHittable, "白い ボタンが 押せない")
        XCTAssertGreaterThanOrEqual(shoot.frame.height, 44, "白い ボタンの 当たりが 小さい")
        assertInsideWidth(shoot, app, "白い ボタン")
        let card = app.descendants(matching: .any)["home.yesterday.locked"].firstMatch
        if card.exists { XCTAssertTrue(card.frame.insetBy(dx: -0.5, dy: -0.5).contains(shoot.frame), "白い ボタンが 写真の 外に 出る") }
    }
}
