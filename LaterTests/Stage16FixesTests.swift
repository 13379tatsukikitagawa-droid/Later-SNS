import Testing
import Foundation
@testable import Later_再度

// 段階16:のこした物・失敗の見せ方・設定(F-E-06 ・ F-E-07 ・ F-G-04 ・ F-G-09)。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage03aFixesTests と 同じ やり方)。

private enum Stage16Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

// MARK: F-E-07 Recap の 年は 日付から

struct Stage16RecapYearTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func d(_ y: Int, _ m: Int, _ day: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        tokyo.date(from: DateComponents(year: y, month: m, day: day, hour: h, minute: min))!
    }

    @Test("2027年は Recap 2027(2026 の 決めうちではない)・12.31 9:00 に ひらく")
    func yearFollowsTheDate() {
        #expect(RecapRulesV152.year(now: d(2026, 12, 6), calendar: tokyo) == 2026)
        #expect(RecapRulesV152.year(now: d(2027, 3, 1), calendar: tokyo) == 2027)
        #expect(!RecapRulesV152.isOpen(now: d(2027, 12, 31, 8, 59), calendar: tokyo))
        #expect(RecapRulesV152.isOpen(now: d(2027, 12, 31, 9, 0), calendar: tokyo))
        #expect(!RecapRulesV152.isOpen(now: d(2027, 6, 1), calendar: tokyo))      // 2027年に なっても「2026年が、ひらきました」を 出しつづけない
    }

    @Test("ひらいた 年の Recap は 次の 年の 1.7 9:00 まで 見られる")
    func lastYearStaysOpenForAWeek() {
        #expect(RecapRulesV152.year(now: d(2027, 1, 1, 0, 30), calendar: tokyo) == 2026)
        #expect(RecapRulesV152.isOpen(now: d(2027, 1, 6), calendar: tokyo))
        #expect(RecapRulesV152.year(now: d(2027, 1, 7, 9, 0), calendar: tokyo) == 2027)
        #expect(!RecapRulesV152.isOpen(now: d(2027, 1, 7, 9, 0), calendar: tokyo))
    }

    @Test("数えるのは その 年の 分だけ ・ 同じ 秒の 写し(グループ ・ サーバー)は 1枚")
    func statsUseTheYearAndDedupe() {
        let a = d(2027, 5, 1, 16).timeIntervalSince1970
        let e = [RecapTallyV152.Entry(at: a, tags: ["雨"]), RecapTallyV152.Entry(at: a + 0.4, tags: ["雨"]),   // 同じ 1枚の 写し
                 RecapTallyV152.Entry(at: d(2026, 5, 1).timeIntervalSince1970, tags: [])]
        #expect(RecapStatsV152.make(entries: e, year: 2027, calendar: tokyo).shots == 1)
        #expect(RecapStatsV152.make(entries: e, now: d(2027, 6, 1), calendar: tokyo).shots == 1)
        #expect(RecapStatsV152.make(entries: e, now: d(2026, 6, 1), calendar: tokyo).shots == 1)
    }

    @Test("表紙の スタンプは その 年から('27 01 01 — 12 31)")
    func coverStampFollowsYear() {
        #expect(RecapRulesV152.coverStamp(year: 2027) == "'27 01 01 — 12 31")
        #expect(RecapRulesV152.yy(2030) == "'30")
    }

    @Test("撮った 時 ・ 7日で 片づける 前に 数える(プロフィールを 開かなくても 抜けない)")
    func foldsAtCaptureAndBeforePrune() throws {
        guard let src = Stage16Source.text("Camera/Services/DailyExposure.swift") else { return }
        #expect(src.contains("RecapTallyV152.fold([(QueuedShot.clientID(for: captureDate), captureDate, tags)])"))
        let prune = try #require(src.range(of: "static func pruneExpired"))
        let rest = String(src[prune.upperBound...])
        let fold = try #require(rest.range(of: "RecapTallyV152.fold("))
        let delete = try #require(rest.range(of: "context.delete(photo)"))
        #expect(fold.lowerBound < delete.lowerBound)
    }

    @Test("Recap の 画面に 2026 / 2027 の 決めうちが のこって いない")
    func noHardCodedYear() {
        for path in ["Today/V152/RecapV152.swift", "Today/V149/RecapEntryV152.swift"] {
            guard let src = Stage16Source.text(path) else { continue }
            let code = src.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            #expect(!code.contains("\"2026"), "\(path)")
            #expect(!code.contains("2027"), "\(path)")
            #expect(!code.contains("'26"), "\(path)")
            #expect(!code.contains("PolaroidCard(image: nil"), "\(path)")    // 表紙の チェキを 空に しない
        }
    }
}

// MARK: F-E-06 1年のこす は サーバーで

struct Stage16KeepTests {
    private var tokyo: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }

    @Test("起動時に 戻す:端末に ない 日だけ 戻し、取り消した 1枚は 戻さない ・ サーバーに ない ID の 日は 外す")
    func restorePlan() {
        let kept = [LattagKeep.Kept(id: "s1", url: "https://x/1", takenAt: "2026-12-01T03:00:00.000Z", tags: ["雨"]),     // 12/1 12:00 JST
                    LattagKeep.Kept(id: "s2", url: "https://x/2", takenAt: "2026-12-02T03:00:00.000Z", tags: nil),
                    LattagKeep.Kept(id: "s3", url: "https://x/3", takenAt: "2026-12-03T03:00:00.000Z", tags: nil)]
        let p = LattagKeep.plan(kept: kept, serverIDs: ["2026-12-01": "s1", "2026-11-20": "gone"],
                                hasImage: { $0 == "2026-12-01" }, dropped: ["s3"], calendar: tokyo)
        #expect(Set(p.restore.keys) == ["2026-12-02"])          // 12/1 は もう ある ・ s3 は 取り消した
        #expect(p.restore["2026-12-02"]?.id == "s2")
        #expect(p.drop == ["2026-11-20"])                        // ほかの 端末で 取り消した 1枚
    }

    @Test("端末が 知って いる ID は のこした 日の まま(takenAt の 日が ちがっても 外さない ・ 別の 日に 戻さない)")
    func knownIDKeepsItsDay() {
        // 23:59 に 撮って 0:01 に 届いた(サーバーの takenAt は 次の 日)・タイムゾーンを 変えた 時と 同じ
        let kept = [LattagKeep.Kept(id: "s1", url: "https://x/1", takenAt: "2026-12-01T15:01:00.000Z", tags: nil)]   // 12/2 0:01 JST
        let have = LattagKeep.plan(kept: kept, serverIDs: ["2026-12-01": "s1"], hasImage: { $0 == "2026-12-01" }, dropped: [], calendar: tokyo)
        #expect(have.restore.isEmpty && have.drop.isEmpty)
        let missing = LattagKeep.plan(kept: kept, serverIDs: ["2026-12-01": "s1"], hasImage: { _ in false }, dropped: [], calendar: tokyo)
        #expect(Array(missing.restore.keys) == ["2026-12-01"] && missing.drop.isEmpty)
    }

    @Test("サーバーの ID が ない 1枚(動画 ・ 送れなかった 1枚)は この iPhone だけ ・ 電波の 問題は 失敗")
    func keepRoute() {
        #expect(LattagKeep.route(isAPI: true, serverID: "s1", isVideo: false) == .server("s1"))
        #expect(LattagKeep.route(isAPI: true, serverID: nil, isVideo: false) == .deviceOnly)
        #expect(LattagKeep.route(isAPI: true, serverID: "s1", isVideo: true) == .deviceOnly)
        #expect(LattagKeep.route(isAPI: false, serverID: "s1", isVideo: false) == .deviceOnly)
        #expect(LattagKeep.outcome(for: .offline) == .failed)
        #expect(LattagKeep.outcome(for: .http(503, "")) == .failed)
        #expect(LattagKeep.outcome(for: .http(404, "not_found")) == .deviceOnly)    // サーバーが もう 持って いない
        #expect(ProfileKeepCopyV143.toast(for: .server) == "1年のこしました")
        #expect(ProfileKeepCopyV143.toast(for: .deviceOnly) == "このiPhoneにだけ、1年のこしました")
        #expect(ProfileKeepCopyV143.toast(for: .failed) == "のこせませんでした")
    }

    @Test("サーバーの 時刻は 小数つき / なし どちらも 読める")
    func parsesServerDates() {
        #expect(LattagKeep.date("2026-12-01T03:00:00.000Z") != nil)
        #expect(LattagKeep.date("2026-12-01T03:00:00Z") != nil)
        #expect(LattagKeep.date("きのう") == nil)
    }

    @Test("成功は サーバーの 返事の あと ・ 文言は「1年のこしました」「のこせませんでした」")
    func keepWaitsForServer() throws {
        #expect(ProfileKeepCopyV143.kept == "1年のこしました")
        #expect(ProfileKeepCopyV143.failed == "のこせませんでした")
        guard let src = Stage16Source.text("Today/V134/ProfileV143.swift") else { return }
        let keep = try #require(src.range(of: "private func keep()"))
        let body = String(src[keep.upperBound...].prefix(1200))
        let call = try #require(body.range(of: "await LattagKeep.keep("))
        let set = try #require(body.range(of: "MEPickStore.set("))
        #expect(call.lowerBound < set.lowerBound)                // 届く 前に 端末へ 書かない
        guard let keepSrc = Stage16Source.text("CloudKit/LattagKeep.swift") else { return }
        #expect(keepSrc.contains("\"/v1/shots/\\(sid)/keep\""))
        #expect(keepSrc.contains("\"DELETE\", \"/v1/shots/\\(sid)/keep\""))
        #expect(keepSrc.contains("LattagAPI.get(\"/v1/me\")"))
        #expect(!keepSrc.contains("/v1/me/recap"))                // Recap は サーバーに 置かない(CLAUDE.md:端末 + 自分の iCloud)
    }
}

// MARK: F-G-04 失敗と 空を 分ける ・ オフラインの 帯

struct Stage16LoadStateTests {
    @Test("読めなかった 時は 前の 分を のこす(空で 上書きしない)・空の 案内は 出さない")
    func failureKeepsPrevious() {
        let a = LoadStateRulesV170.merge(previous: ["x"], result: nil as [String]?)
        #expect(a.value == ["x"] && a.failed)
        let b = LoadStateRulesV170.merge(previous: ["x"], result: [] as [String]?)
        #expect(b.value == [] && !b.failed)                      // 本当に 空
        #expect(!LoadStateRulesV170.showsEmpty(isEmpty: true, failed: true))
        #expect(LoadStateRulesV170.showsEmpty(isEmpty: true, failed: false))
        #expect(LoadStateRulesV170.failedTitle == "読みこめませんでした" && LoadStateRulesV170.retry == "もう一度")
    }

    @Test("Home の「読みこめませんでした」は 電波が ある のに 読めなかった 時だけ")
    func feedFailureOnlyWhenOnline() {
        #expect(LoadStateRulesV170.showsFeedFailure(isAPI: true, failed: true, offline: false))
        #expect(!LoadStateRulesV170.showsFeedFailure(isAPI: true, failed: true, offline: true))     // 電波なしは 帯
        #expect(!LoadStateRulesV170.showsFeedFailure(isAPI: true, failed: false, offline: false))
        #expect(!LoadStateRulesV170.showsFeedFailure(isAPI: false, failed: true, offline: false))
    }

    @Test("オフラインの 帯は「オフライン・〇:〇〇時点」(時刻は 中身を 最後に 読めた 時刻)")
    func offlineLine() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let t = c.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 9, minute: 5))!
        #expect(LoadStateRulesV170.offlineLine(asOf: t, calendar: c) == "オフライン・9:05時点")
        #expect(LoadStateRulesV170.offlineLine(asOf: nil) == "オフライン")
    }

    @Test("申請の 一覧 ・ お知らせ は 失敗を 空と 言わない ・ 電波の 見張りは 1つ ・ Home に 帯")
    func wiring() {
        if let s = Stage16Source.text("Today/V64/FriendRequestService.swift") {
            #expect(s.contains("guard let list = await LattagFriends.incoming() else { return nil }"))
        }
        if let s = Stage16Source.text("CloudKit/FriendFeedStore.swift") {
            #expect(!s.contains("LattagFriends.incoming() ?? []"))
        }
        if let s = Stage16Source.text("Today/V64/InboxV108View.swift") {
            #expect(s.contains("LoadFailedBarV170") && s.contains("showsEmpty("))
        }
        if let s = Stage16Source.text("Today/V64/FriendsV68View.swift") {      // 段階78:Friends の 画面は 1つ(前の シートは 消した)
            #expect(s.contains("if requestsFailed { LoadFailedBarV170") && s.contains("FriendRequests.incomingResult()"))
        }
        if let s = Stage16Source.text("Today/V134/HomeV134View.swift") {
            #expect(s.contains("OfflineBandV170(asOf: feedStore.lastUpdated)"))
            #expect(s.contains("LTErrorRow {"))                   // 段階55:前の 名前(LoadFailedBarV170)を 部品の 名前へ
        }
        if let s = Stage16Source.text("CloudKit/LattagShotSync.swift") {
            #expect(!s.contains("NWPathMonitor()"))               // 見張りは ConnectivityMonitor 1つ
        }
    }
}

// MARK: F-G-09 振動の スイッチ

struct Stage16HapticsSwitchTests {
    @Test("オンに もどすと いつも「しっかり」・オフは オフ")
    func onRestoresStrong() {
        #expect(AppHapticsSetting.levelAfterSwitch(on: true) == .strong)
        #expect(AppHapticsSetting.levelAfterSwitch(on: false) == .off)
    }

    @Test("Toggle に「振動」の 名前 ・ 行 全体(高さ 76)が 押せる")
    func rowIsOneButtonWithName() {
        guard let s = Stage16Source.text("Today/V134/SettingsV143.swift") else { return }
        #expect(s.contains("Toggle(\"振動\""))
        #expect(s.contains(".labelsHidden()"))
        #expect(s.contains("Button { setHaptics(!hapticsOn) }"))
        #expect(s.contains(".frame(minHeight: 76).contentShape(Rectangle())"))
        #expect(s.contains(".accessibilityLabel(\"振動\")"))
        #expect(!s.contains("AppHapticsSetting.level == .off ? .normal"))
    }
}
