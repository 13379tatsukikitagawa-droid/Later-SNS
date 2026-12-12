import XCTest
import UIKit

/// 段階11:起動と お願いを 1つずつ(F-A-10 ・ F-A-11 ・ F-A-09 ・ F-A-07 ・ F-Z-13)。
/// どれも 本物の アプリ(-debugRoute なし)を サインイン ずみの 状態で 起動する。
final class LaunchPromptsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    /// Home の 時計を 昼に 止める(夜 0:00〜9:00 に 回すと 消灯の 層が 出て 中身が 読めない)
    private static let signedIn = ["-debugClock", "12:00:00", "-debugSeedProfile", "YES", "-onboardingCompleted", "YES",
                                   "-hasCompletedSurvey", "YES", "-hasSeenWelcomeOnboarding", "YES", "-hasSeenAboutLaterIntro", "YES", "-isProfileSetupCompleted", "YES",
                                   "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user", "-debugNoHandle",
                                   "-invitePastePromptShown", "YES"]

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += Self.signedIn + ["-isSetupCompleted", "YES"] + extra
        app.launch()
        return app
    }

    private func prompts(_ app: XCUIApplication) -> [XCUIElement] {
        ["handle", "apple", "notif.friend", "notif.trip", "notif.invite"].map { app.descendants(matching: .any)["launchPrompt.\($0)"] }
    }
    private func shownCount(_ app: XCUIApplication) -> Int { prompts(app).filter(\.exists).count }

    /// F-A-10:申請が ある 時の コールド起動で、ID ・ Apple ・ 通知が 一度に 来ても シートは 1つ だけ(順番は ID が 先)。
    /// 閉じても その 起動では 次の お願いは 出ない
    func testColdLaunchShowsOnlyOneSheet() {
        let app = launch(["-debugLaunchPrompts", "handle,apple,notif", "-debugNotifUnset", "YES", "-notifAsked.friend", "NO", "-notifAskLaterAt", "0"])
        let handle = app.descendants(matching: .any)["launchPrompt.handle"]
        XCTAssertTrue(handle.waitForExistence(timeout: 15), "ID の シートが 出ない")
        XCTAssertEqual(shownCount(app), 1, "シートが 重なった")
        sleep(5)
        XCTAssertEqual(shownCount(app), 1, "あとから 別の シートが 出た")
    }

    /// F-A-11:通知の おすすめを 下に 引いて 閉じると「あとで」と 同じ(7日 休む)。
    /// 次の 起動で 別の 理由(Trip)が 来ても 出ない(閉じた 時に 休みが 書かれて いなければ 出る)
    func testSwipeDownIsSameAsLater() {
        var app = launch(["-debugLaunchPrompts", "notif", "-debugNotifUnset", "YES", "-notifAsked.friend", "NO", "-notifAskLaterAt", "0"])
        let sheet = app.descendants(matching: .any)["launchPrompt.notif.friend"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15), "通知の おすすめが 出ない")
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 500)))
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: sheet)], timeout: 5) == .completed, "下に 引いても 閉じない")
        app.terminate()

        app = launch(["-debugLaunchPrompts", "trip", "-debugNotifUnset", "YES", "-notifAsked.trip", "NO"])
        XCTAssertFalse(app.descendants(matching: .any)["launchPrompt.notif.trip"].waitForExistence(timeout: 8), "下に 引いて 閉じたのに 休みが 記録されて いない")
    }

    /// F-A-09:オープニングは 前に とばせなかった 時間(0.6秒 まで)でも タップで とばせる。
    /// 0.3秒で 止めた 見本は、とばす 判定も 止めた 時刻(DEBUG)で する → すぐ「ひらく」へ 飛び、時間が 動いて 約 0.66秒で 終わる。
    /// 前の 版(0.6秒 まで とばせない)では 止まった まま 消えない
    func testOpeningSkipsAnyTime() {
        let app = XCUIApplication()
        app.launchArguments += ["-debugRoute", "opening", "-debugT", "0.3"]    // 0.3秒の 所で 止めた オープニング
        app.launch()
        let opening = app.descendants(matching: .any)["opening"]
        XCTAssertTrue(opening.waitForExistence(timeout: 10), "オープニングが 出ない")
        opening.tap()
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: opening)], timeout: 3) == .completed, "タップで とばせない")
    }

    /// F-Z-13:招待された 人の タップ数。招待ページで「App Store で 入手」を 押すと リンクが コピーされ、
    /// 初回設定の あとは 貼りつけ 1回で 招待が ひらく。アプリの 外と 初回設定の 前半は 今の 段の 数(下の 表)で 足す。
    func testInvitedPersonTapCount() {
        // アプリの 外:LINE の リンク 1 ・ 招待ページの「App Store で 入手」1 ・ App Store の 入手 1 ・ 開く 1
        let outside = 4
        // 初回設定:Apple で サインイン 1 ・ Apple の 続ける 1 ・ 名前 つぎへ 1 ・ ID つぎへ 1 ・ タグ 3 + つぎへ 1 ・ 友だち 1 ・ 通知 1
        let onboardingBeforeGo = 10
        UIPasteboard.general.string = "lattag://i/AbCdEfGh2345"      // 招待ページで コピーされた リンク
        let app = XCUIApplication()
        // サインイン ずみ ・ 初回設定は まだ(はじめるの 段から)。終わった 時に 1回 だけ 貼りつけの シートが 出る
        app.launchArguments += ["-debugSeedProfile", "YES", "-appleUserID", "simapple", "-firebaseUID", "sim", "-userName", "シム", "-userID", "sim_user",
                                "-debugNoHandle", "-debugClock", "12:00:00", "-debugOnbStep", "go",
                                "-debugFreshOnboarding"]     // 段階22:前の テスト(この テスト 自身も)が のこした「終えた」しるしを 消して はじめる
        app.launch()
        var taps = 0
        // 最後の 段「長押しで、あしたへ」(長押し 1回)
        let hold = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "あしたへ")).firstMatch
        XCTAssertTrue(hold.waitForExistence(timeout: 15), "「長押しで、あしたへ」が 出ない")
        hold.press(forDuration: 3.5); taps += 1      // 2.4秒 + ゆとり
        // 招待の 貼りつけ(はじめから ひらいて いる)
        let paste = app.descendants(matching: .any)["invitePaste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 20), "招待の 貼りつけが 出ない")
        paste.tap(); taps += 1
        XCTAssertTrue(app.descendants(matching: .any)["inviteLinkSheet"].waitForExistence(timeout: 10), "貼りつけ 1回で 招待が ひらかない")
        taps += 1   // 招待の シートの「友だちになる」(サーバーの 返事が 要るので 押さない)
        XCTAssertLessThanOrEqual(taps, 3, "初回設定の あとが 長い")
        let total = outside + onboardingBeforeGo + taps
        XCTExpectFailure("質問17(タグを 1〜3つに する)の 答えまで、タグ3つで 10 を こえる(今は \(total))") {
            XCTAssertLessThanOrEqual(total, 10)
        }
    }
}
