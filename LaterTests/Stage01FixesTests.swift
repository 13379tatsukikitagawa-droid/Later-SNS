import Testing
import Foundation
import UserNotifications
@testable import Later_再度

// 段階1(落ちる ・ 出られない ・ 黙って 捨てる)の きまり

/// F-D-01:QR の「LINE」「メッセージ」「その他」で 送る 文(前は 自分を 呼びつづけて 落ちた)
@MainActor
struct SelfQRShareTextTests {
    /// 友だちの 文は `ShareCardRulesV164.friendText` 1か所(ここで 文言を 決めない)。名前が 空でも 同じ
    @Test func 友だちの文は_v164の文と同じ() {
        for (name, link) in [("ゆい", "https://lattag.app/u/maple?openExternalBrowser=1"), ("  ", "https://lattag.app/u/a")] {
            let text = SelfQRChekiV92View.inviteText(name: name, link: link, tripDest: nil)
            #expect(text == ShareCardRulesV164.friendText(name: name, link: URL(string: link)!), "\(name)")
        }
    }

    /// Trip の 文言は 質問 7 で 決める。ここでは Trip の 名前と リンクが 入る ことだけ 見る
    @Test func Tripの文は_Trip名と_リンクを_ふくむ() {
        let link = "https://lattag.app/t/abc"
        let text = SelfQRChekiV92View.inviteText(name: "ゆい", link: link, tripDest: "京都")
        #expect(text.contains("京都") && text.contains(link))
    }

    /// リンクに できない 時は そのまま かえす(友だちの 文を ここで 作らない)
    @Test func リンクに_できない_時は_そのまま() {
        #expect(SelfQRChekiV92View.inviteText(name: "ゆい", link: "", tripDest: nil) == "")
    }

    @Test func LINEのURLは_記号まで_エンコードする() throws {
        let original = "ゆいが Lattag で待ってる\nhttps://lattag.app/u/a?x=1&y=2"
        let url = try #require(SelfQRChekiV92View.lineURL(text: original))
        let s = url.absoluteString
        #expect(s.hasPrefix("line://msg/text/"))
        let body = String(s.dropFirst("line://msg/text/".count))
        #expect(!body.contains("?") && !body.contains("&") && !body.contains("=") && !body.contains(" "))
        #expect(body.removingPercentEncoding == original)
    }
}

/// F-F-02:毎週の Recap 通知は もう 予約しない(前の 版の 予約と 届いた 物は 起動で 消す)
@MainActor
struct RecapWeeklyRemovedTests {
    final class FakeCenter: RecapNotifier.Center {
        var pending: [[String]] = []
        var delivered: [[String]] = []
        func removePendingNotificationRequests(withIdentifiers identifiers: [String]) { pending.append(identifiers) }
        func removeDeliveredNotifications(withIdentifiers identifiers: [String]) { delivered.append(identifiers) }
    }

    @Test func 起動で_予約と_届いた物を_消す() {
        let c = FakeCenter()
        RecapNotifier.cancelWeekly(center: c)
        #expect(c.pending == [["recap.weekly"]])
        #expect(c.delivered == [["recap.weekly"]])
    }

    @Test func 予約の中に_recap_weekly_が_ない() async {
        RecapNotifier.cancelWeekly()
        let ids = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
        #expect(!ids.contains(RecapNotifier.weeklyID))
    }

    @Test func コードに_毎週の予約が_のこって_いない() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent("Later 再度.xcodeproj").path) else { return }
        for f in ["Today/V64/MEV86Host.swift", "App/Services/AppDelegate.swift"] {
            let text = try String(contentsOf: root.appendingPathComponent(f), encoding: .utf8)
            #expect(!text.contains("scheduleWeekly"), "\(f) に 毎週の 予約が のこって いる")
            #expect(!text.contains("UNCalendarNotificationTrigger"), "\(f) に くり返しの 予約が のこって いる")
        }
    }
}

/// F-F-03:9:00 を すぎた Live Activity は「9:00になりました ・ 1枚撮るとひらく」・ 押すと カメラ
@MainActor
struct LiveAfterNineTests {
    @Test func 九時をすぎたら_待つ_ひらく前は_9時になりました() {
        #expect(LattagLiveCopy.showsOpened(phase: .waiting, isStale: true))
        #expect(LattagLiveCopy.showsOpened(phase: .opening, isStale: true))
        #expect(!LattagLiveCopy.showsOpened(phase: .waiting, isStale: false))
        #expect(!LattagLiveCopy.showsOpened(phase: .opening, isStale: false))
        #expect(!LattagLiveCopy.showsOpened(phase: .film, isStale: true))
        #expect(!LattagLiveCopy.showsOpened(phase: .opened, isStale: true))
        #expect(LattagLiveCopy.openedTitle == "9:00になりました")
        #expect(LattagLiveCopy.openedSub == "1枚撮るとひらく")
    }

    @Test func staleDateが_来なくても_9時をすぎたら_すぎた形() {
        let nine = Date(timeIntervalSince1970: 1_796_000_400)
        #expect(LattagLiveCopy.isStale(contextStale: false, endsAt: nine, now: nine))
        #expect(LattagLiveCopy.isStale(contextStale: false, endsAt: nine, now: nine.addingTimeInterval(60)))
        #expect(!LattagLiveCopy.isStale(contextStale: false, endsAt: nine, now: nine.addingTimeInterval(-60)))
        #expect(LattagLiveCopy.isStale(contextStale: true, endsAt: nine, now: nine.addingTimeInterval(-60)))
    }

    @Test func 九時をすぎて押すと_カメラ() {
        #expect(LattagLiveCopy.link(phase: .waiting, isStale: true) == LattagShared.Link.shoot)
        #expect(LattagLiveCopy.link(phase: .opening, isStale: true) == LattagShared.Link.shoot)
        #expect(LattagLiveCopy.link(phase: .waiting, isStale: false) == LattagShared.Link.yesterday())
        #expect(LattagLiveCopy.link(phase: .opened, isStale: false) == LattagShared.Link.yesterday())
        #expect(LattagLiveCopy.link(phase: .film, isStale: false) == LattagShared.Link.shoot)
    }
}

/// F-E-03:プロフィールの 読みこみで 閉じこめない(読めない 時は すぐ 「読みこめませんでした」へ)
@MainActor
struct ProfileLoaderTrapTests {
    @Test func API_で_ない_時は_すぐ_false() async {
        guard !SocialBackend.isAPI else { return }          // ほかの テストが API に 切りかえて いる 間は 見ない
        #expect(await ProfileLoaderV153.load("nobody-\(UUID().uuidString)") == false)
    }

    @Test func 待つのは_長くても_数秒() {
        #expect(ProfileLoaderV153.timeout > 0 && ProfileLoaderV153.timeout <= 8)
    }
}

/// F-C-01:カメラが 使えない 時の 案内(許可なし = 設定 ・ ひらけない = もう一度)
@MainActor
struct CameraNoticeTests {
    @Test func 許可なしと_失敗の_時だけ_案内を出す() {
        #expect(CameraNoticeRulesV21.kind(for: .denied) == .denied)
        #expect(CameraNoticeRulesV21.kind(for: .failed) == .failed)
        #expect(CameraNoticeRulesV21.kind(for: .idle) == nil)
        #expect(CameraNoticeRulesV21.kind(for: .ready) == nil)
    }

    @Test func 文と_ボタン() {
        #expect(CameraNoticeRulesV21.button(.denied) == "設定をひらく")
        #expect(CameraNoticeRulesV21.secondaryButton(.denied) == "もう一度")       // 設定をひらく + もう一度
        #expect(CameraNoticeRulesV21.button(.failed) == "もう一度")
        #expect(CameraNoticeRulesV21.secondaryButton(.failed) == nil)
        #expect(CameraNoticeRulesV21.spoken(.denied) == "カメラがオフになっています。設定でカメラをオンにすると撮れます")
        #expect(CameraNoticeRulesV21.spoken(.failed) == "カメラをひらけませんでした。少し待ってから、もう一度ためしてください")
    }

    /// 音量ボタンの 1回だけの 案内は カメラが 動いて いる 時 だけ(許可なし ・ 失敗の 案内に かぶせない ・ その 間に 使いきらない)
    @Test func 音量ボタンの案内は_カメラが動いている時だけ() {
        #expect(CameraNoticeRulesV21.showsVolumeChip(.ready))
        #expect(!CameraNoticeRulesV21.showsVolumeChip(.idle))
        #expect(!CameraNoticeRulesV21.showsVolumeChip(.denied))
        #expect(!CameraNoticeRulesV21.showsVolumeChip(.failed))
    }

    /// はじめての 合図「長押しで 撮る」も カメラが 動いて いる 時 だけ(許可なしの 間に 出して 使いきらない)
    @Test func 長押しで撮るの合図は_カメラが動いている時だけ() {
        #expect(CameraNoticeRulesV21.showsShootHint(.ready))
        #expect(!CameraNoticeRulesV21.showsShootHint(.idle))
        #expect(!CameraNoticeRulesV21.showsShootHint(.denied))
        #expect(!CameraNoticeRulesV21.showsShootHint(.failed))
    }
}

/// F-C-03:現像中の 画面(SE で プリントが 切れない ・ 下に 引いて 閉じる)
@MainActor
struct DevelopingLayoutTests {
    @Test func 大きい画面は_今までの大きさ() {
        #expect(DevelopingLayoutV145.printWidth(rowHeight: DevelopingLayoutV145.rowHeight) == DevelopingLayoutV145.fullPrintWidth)
        #expect(DevelopingLayoutV145.emptyHeight(width: DevelopingLayoutV145.fullPrintWidth) == DevelopingLayoutV145.fullEmptyHeight)
    }

    @Test func 低い列でも_プリントが_切れない() {
        for h: CGFloat in [392, 360, 320, 300, 280, 261] {
            let w = DevelopingLayoutV145.printWidth(rowHeight: h)
            #expect(w <= DevelopingLayoutV145.fullPrintWidth)
            #expect(DevelopingLayoutV145.printHeight(width: w) <= h - 9 + 0.001, "列 \(h) に 幅 \(w) の プリントが 入らない")
            #expect(DevelopingLayoutV145.emptyHeight(width: w) <= h + 0.001)
        }
        #expect(DevelopingLayoutV145.printWidth(rowHeight: 120) == DevelopingLayoutV145.minPrintWidth)
    }

    /// 列の いちばん 低い 高さ(大きな 文字の SE でも ここより 低く しない)で、いちばん 小さい プリントが 切れずに 入る
    @Test func 列の_いちばん_低い_高さでも_プリントが_入る() {
        let h = DevelopingLayoutV145.minRowHeight
        #expect(h < DevelopingLayoutV145.rowHeight)
        #expect(abs(DevelopingLayoutV145.printWidth(rowHeight: h) - DevelopingLayoutV145.minPrintWidth) < 0.001)
        #expect(DevelopingLayoutV145.printHeight(width: DevelopingLayoutV145.minPrintWidth) <= h - 9 + 0.001)
        #expect(DevelopingLayoutV145.emptyHeight(width: DevelopingLayoutV145.minPrintWidth) <= h + 0.001)
    }

    @Test func ホームバーの_ない_画面は_下のあきを_小さく() {
        #expect(DevelopingLayoutV145.bottomPadding(screenHeight: 667) == 16)
        #expect(DevelopingLayoutV145.bottomPadding(screenHeight: 844) == 8)       // s105:ボタンを 下に 置く(safeArea の 上に 8)
        #expect(DevelopingLayoutV145.isCompact(screenHeight: 667) && !DevelopingLayoutV145.isCompact(screenHeight: 844))
    }

    /// s105:空いた ページは 中が 空の 枠 では なく 白い チェキ 1枚。ライムは 下の「撮る」1つ ・ 予告は ふちの カプセル ・ 下の 行は ページで 高さを かえない
    @Test func 空いたページは_チェキ_ライムは_撮る_1つ() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Today/V145/DevelopingView.swift")
        guard let src = try? String(contentsOf: url, encoding: .utf8) else { return }
        #expect(!src.contains("EmptySlotV145") && !src.contains("DevelopingEmptyFilmV145"))
        #expect(src.contains("EmptyPrintV145(") && src.contains("FilmCounterV145("))
        #expect(src.components(separatedBy: "LTColor.lime").count - 1 == 0)          // ライムの 面は PrimaryButton(.lime) だけ
        #expect(src.contains("PrimaryButton(title: LTCopy.filmEmptyShoot"))
        #expect(src.contains("PostQuietButtonS96(") && !src.contains("ltGlass(in: Capsule(), interactive: true)"))
        #expect(DevelopingLayoutV145.infoHeight.truncatingRemainder(dividingBy: 4) == 0)
        #expect(DevelopingLayoutV145.emptyPrintTilt == 0)          // S116A:写真 ・ チェキは 傾けない
    }

    @Test func 下に_引くと_閉じる() {
        #expect(DevelopingLayoutV145.isPullDown(dx: 10, dy: 50))
        #expect(!DevelopingLayoutV145.isPullDown(dx: 60, dy: 50))         // 横に 送って いる(ページを めくる)
        #expect(!DevelopingLayoutV145.isPullDown(dx: 0, dy: -80))         // 上向き
        #expect(DevelopingLayoutV145.closes(dx: 0, dy: 130, predictedDY: 0))
        #expect(DevelopingLayoutV145.closes(dx: 0, dy: 60, predictedDY: 300))
        #expect(!DevelopingLayoutV145.closes(dx: 0, dy: 60, predictedDY: 100))
        #expect(!DevelopingLayoutV145.closes(dx: 200, dy: 130, predictedDY: 300))
    }
}

/// F-G-01:送れない 写真を 黙って 捨てない(列の きまり ・ バーの 文 ・ 知らせ)
@MainActor
struct ShotUploadRulesTests {
    @Test func 歩みの_順番() {
        #expect(ShotUploadRules.nextStep(serverID: nil, fullDone: false, blurDone: false) == .create)
        #expect(ShotUploadRules.nextStep(serverID: "s", fullDone: false, blurDone: false) == .full)
        #expect(ShotUploadRules.nextStep(serverID: "s", fullDone: true, blurDone: false) == .blur)
        #expect(ShotUploadRules.nextStep(serverID: "s", fullDone: true, blurDone: true) == nil)
    }

    @Test func 電波_429_401_5xx_は_あとで_もう一度() {
        let failures: [LattagAPI.Failure] = [.offline, .noToken, .decode, .http(429, "rate_limited"), .http(401, "unauthorized"), .http(500, ""), .http(503, ""), .http(408, "")]
        for f in failures { #expect(ShotUploadRules.outcome(for: f) == .retryLater, "\(f)") }
    }

    @Test func 撮れる時間の外_3枚_そのほかは_理由つきで_あきらめる() {
        #expect(ShotUploadRules.outcome(for: .http(409, "lights_off")) == .drop(.lightsOff))
        #expect(ShotUploadRules.outcome(for: .http(409, "daily_limit")) == .drop(.dailyLimit))
        #expect(ShotUploadRules.outcome(for: .http(400, "exif_not_allowed")) == .drop(.rejected))
        #expect(ShotUploadRules.outcome(for: .http(404, "not_found")) == .drop(.rejected))
    }

    @Test func 日をまたいだ_lights_off_は_日をまたいだと_言う() {
        #expect(ShotUploadRules.reason(.lightsOff, stale: true) == .stale)
        #expect(ShotUploadRules.reason(.lightsOff, stale: false) == .lightsOff)
        #expect(ShotUploadRules.reason(.dailyLimit, stale: true) == .dailyLimit)
    }

    /// 「電波がもどったら送ります」は 電波が ない 時 だけ。429 ・ 5xx ・ 時間切れは「少ししたら、もう一度送ります」
    @Test func バーと_シートの_文は_止まった_わけで_かわる() {
        #expect(ShotUploadRules.waitCause(online: false) == .offline)
        #expect(ShotUploadRules.waitCause(online: true) == .later)
        #expect(ShotUploadRules.pendingLine(1, cause: .offline) == "1枚、送る準備中・電波がもどったら送ります")
        #expect(ShotUploadRules.pendingLine(1, cause: .later) == "1枚、送る準備中・少ししたら、もう一度送ります")
        #expect(ShotUploadRules.pendingTitle(2) == "2枚、送る準備中")
        #expect(ShotUploadRules.pendingSub(.offline) == "電波がもどったら送ります")
        #expect(ShotUploadRules.pendingSub(.later) == "少ししたら、もう一度送ります")
        #expect(ShotUploadRules.pendingLine(0, cause: .offline) == nil && ShotUploadRules.pendingTitle(0) == nil)
    }

    /// バーの 読み上げは 画面と 同じ じゅん(準備中 → 送れなかった 1行 → ふだんの 下の 行)
    @Test func バーの_読み上げ() {
        let s = HomeV134Rules.FilmStatus(title: "今日のフィルム 1/3", sub: "あしたの9:00にひらく", shortLabel: "ひらくまで", target: Date(), lensLocked: false, night: false)
        let drop = "2枚、送れませんでした・日をまたいだため"
        #expect(HomeV134Rules.filmAccessibilityLabel(s, waiting: 1, cause: .offline, dropLine: nil) == "今日のフィルム。1枚、送る準備中・電波がもどったら送ります")
        #expect(HomeV134Rules.filmAccessibilityLabel(s, waiting: 1, cause: .later, dropLine: drop) == "今日のフィルム。1枚、送る準備中・少ししたら、もう一度送ります")
        #expect(HomeV134Rules.filmAccessibilityLabel(s, waiting: 0, cause: .later, dropLine: drop) == "今日のフィルム。\(drop)")
        #expect(HomeV134Rules.filmAccessibilityLabel(s, waiting: 0, cause: .later, dropLine: nil) == "今日のフィルム。あしたの9:00にひらく")
    }

    @Test func あきらめた_時の_1行() {
        #expect(ShotUploadRules.dropTitle([]) == nil)
        #expect(ShotUploadRules.dropTitle([.stale, .stale]) == "2枚、送れませんでした")          // せまい バーの 短い 形
        #expect(ShotUploadRules.dropLine([]) == nil)
        #expect(ShotUploadRules.dropLine([.stale]) == "1枚、送れませんでした・日をまたいだため")
        #expect(ShotUploadRules.dropLine([.stale, .stale]) == "2枚、送れませんでした・日をまたいだため")
        #expect(ShotUploadRules.dropLine([.lightsOff]) == "1枚、送れませんでした・撮れる時間の外だったため")
        #expect(ShotUploadRules.dropLine([.dailyLimit]) == "1枚、送れませんでした・今日の3枚をこえたため")
        #expect(ShotUploadRules.dropLine([.rejected]) == "1枚、送れませんでした")
        #expect(ShotUploadRules.dropLine([.stale, .dailyLimit]) == "2枚、送れませんでした")
    }

    @Test func 裏での_もう一度の_間() {
        #expect(ShotUploadRules.backgroundRetryDelay(attempt: 1) == 60)
        #expect(ShotUploadRules.backgroundRetryDelay(attempt: 2) == 120)
        #expect(ShotUploadRules.backgroundRetryDelay(attempt: 7) == 3600)
        #expect(ShotUploadRules.maxBackgroundAttempts >= 3)
        // 1つの 裏の 仕事は 1時間で 切る(何日も 電波を 待たない)・ いちばん 長い 待ちも その 中
        #expect(ShotUploadRules.backgroundResourceTimeout > 0 && ShotUploadRules.backgroundResourceTimeout <= 3600)
        #expect(ShotUploadRules.backgroundRetryDelay(attempt: ShotUploadRules.maxBackgroundAttempts) < ShotUploadRules.backgroundResourceTimeout)
    }

    /// 裏での もう一度(401 ・ 429 の あと)が 日を またいだら、作る(POST)は 送らずに あきらめる(次の 日の 3枚を 使わない)。
    /// もう サーバーに ある 1枚の 画像(full ・ blur)は 日を 見ない
    @Test func 日をまたいだ_もう一度は_作らない() throws {
        var jst = Calendar(identifier: .gregorian)
        jst.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        func at(_ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
            try #require(jst.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
        }
        let ms = try at(4, 23, 30).timeIntervalSince1970 * 1000          // 12/4 23:30 に 撮った
        let sameNight = try at(4, 23, 59), midnight = try at(5, 0, 0), nextMorning = try at(5, 9, 31)
        #expect(!ShotUploadRules.tooLateToCreate(.create, captureMs: ms, now: sameNight))
        #expect(ShotUploadRules.tooLateToCreate(.create, captureMs: ms, now: midnight))
        #expect(ShotUploadRules.tooLateToCreate(.create, captureMs: ms, now: nextMorning))
        #expect(!ShotUploadRules.tooLateToCreate(.full, captureMs: ms, now: nextMorning))
        #expect(!ShotUploadRules.tooLateToCreate(.blur, captureMs: ms, now: nextMorning))
    }

    /// 待って いる 間に 裏の 送信が 先に 終えた 1件を「送れませんでした」に しない ・ 2回 数えない
    @Test func 列の_1件の_あつかい() {
        #expect(ShotUploadRules.entryAction(dirExists: false, alreadySent: false, meta: .missing) == .skip)      // 裏の 送信が 列から 消した
        #expect(ShotUploadRules.entryAction(dirExists: false, alreadySent: true, meta: .missing) == .skip)
        #expect(ShotUploadRules.entryAction(dirExists: true, alreadySent: true, meta: .ok) == .cleanUp)         // 送れた あとの のこり
        #expect(ShotUploadRules.entryAction(dirExists: true, alreadySent: true, meta: .missing) == .cleanUp)
        #expect(ShotUploadRules.entryAction(dirExists: true, alreadySent: false, meta: .ok) == .send)
        #expect(ShotUploadRules.entryAction(dirExists: true, alreadySent: false, meta: .locked) == .skip)       // ロック中で 読めない(あとで)
        #expect(ShotUploadRules.entryAction(dirExists: true, alreadySent: false, meta: .missing) == .drop)      // 列に あるのに 中身が ない
        #expect(ShotUploadRules.entryAction(dirExists: true, alreadySent: false, meta: .broken) == .drop)
    }

    @Test func 列に_ない_1件は_あきらめても_知らせない() {
        let before = LattagUploadStatus.shared.unseenDrops.count
        LattagShotSync.drop("ls-gone-\(UUID().uuidString)", .rejected)
        #expect(LattagUploadStatus.shared.unseenDrops.count == before)
    }

    @Test func 裏の_仕事の_名札() {
        let d = LattagBackgroundUpload.describe("ls-1733", .full)
        #expect(d == "ls-1733|full")
        #expect(LattagBackgroundUpload.parse(d)?.clientID == "ls-1733")
        #expect(LattagBackgroundUpload.parse(d)?.step == .full)
        #expect(LattagBackgroundUpload.parse("ls-1|create")?.step == .create)
        #expect(LattagBackgroundUpload.parse("x")?.clientID == nil)
        #expect(LattagBackgroundUpload.parse("|full")?.clientID == nil)
        #expect(LattagBackgroundUpload.parse("ls-1|other")?.clientID == nil)
        #expect(LattagBackgroundUpload.parse(nil)?.clientID == nil)
    }

    @Test func 準備中の数と_わけは_送り終えた時に_決まり_途中は_へるだけ() throws {
        let name = "stage01.upload.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: name))
        defer { d.removePersistentDomain(forName: name) }
        let s = LattagUploadStatus(defaults: d)
        s.update(pending: 2, cause: .offline)
        #expect(s.waiting == 2 && s.cause == .offline)
        s.lower(to: 3)
        #expect(s.waiting == 2)            // 送って いる 途中に「準備中」を ふやさない
        s.lower(to: 1)
        #expect(s.waiting == 1)
        s.update(pending: 1, cause: .later)
        #expect(s.cause == .later)         // 429 ・ 5xx ・ 時間切れ
        s.update(pending: 0)
        #expect(s.waiting == 0)
    }

    /// 送れなかった 知らせは 見るまで のこる(アプリを 閉じても)。見たら 消えて、見せた 分を かえす
    @Test func 送れなかった_知らせは_見るまで_のこる() throws {
        let name = "stage01.notes.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: name))
        defer { d.removePersistentDomain(forName: name) }
        let s = LattagUploadStatus(defaults: d)
        s.holdAnnouncements()
        defer { _ = s.takeAnnouncement(); s.releaseAnnouncements() }
        #expect(s.dropLine == nil && s.dropTitle == nil)
        s.noteDrop(.stale)
        s.noteDrop(.stale)
        #expect(s.dropLine == "2枚、送れませんでした・日をまたいだため")
        #expect(s.dropTitle == "2枚、送れませんでした")
        let reopened = LattagUploadStatus(defaults: d)                  // 閉じて また ひらいた
        #expect(reopened.unseenDrops == [.stale, .stale])
        #expect(reopened.markDropsSeen() == [.stale, .stale])
        #expect(reopened.dropLine == nil && reopened.markDropsSeen().isEmpty)
        #expect(LattagUploadStatus(defaults: d).unseenDrops.isEmpty)
    }

    /// VoiceOver は 1回の 送り(drain)で 送れなかった 分を まとめて 1回
    @Test func 読み上げは_まとめて_1回() throws {
        let name = "stage01.say.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: name))
        defer { d.removePersistentDomain(forName: name) }
        let s = LattagUploadStatus(defaults: d)
        s.holdAnnouncements()
        s.noteDrop(.stale)
        s.noteDrop(.dailyLimit)
        #expect(s.takeAnnouncement() == "2枚、送れませんでした")
        #expect(s.takeAnnouncement() == nil)          // 取り出したら 空
        s.releaseAnnouncements()                      // 空 なので 何も 読まない
        #expect(s.takeAnnouncement() == nil)
        #expect(s.unseenDrops == [.stale, .dailyLimit])   // バーと シートには のこる
    }
}
