import CloudKit
import Foundation
import SwiftUI
import Testing
@testable import Later_再度

/// 段階68:iOS 27.3 の 実機で 起動が 止まる(0x8BADF00D scene-create ・ 出た あとも CPU 100%)。
/// 先の 時刻を 待つ TimelineView(.everyMinute ・ .periodic ・ .explicit ・ 自前の 分ごと)が 画面に あると、
/// その 時刻まで SwiftUI が 画面を 描きなおし つづけ、最初の 1コマが 次の 分の 変わり目まで 出なかった。
/// アプリの 中では TimelineView(.animation の PausableTimeline だけ のこす)と Text(timerInterval:) を 使わず、LTMinuteClock を 読む。
@MainActor
struct Stage68LaunchHangTests {
    /// TimelineView を じかに 書いて よい 所(動いて いる 間 だけの PausableTimeline)
    static let timelineFile = "DesignSystem/PausesWhenHidden.swift"
    /// Text(timerInterval:) を 書いて よい 所(ウィジェット ・ ライブ アクティビティ = システムが 描く)
    static let widgetDirs = ["LaterWidget/", "Shared/"]

    @Test("アプリの 中に 先の 時刻を 待つ TimelineView を 書かない(PausableTimeline の .animation だけ)")
    func noWaitingTimelines() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where path != Self.timelineFile && !Self.widgetDirs.contains(where: path.hasPrefix) {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                if code.contains("TimelineView(") || code.contains(": TimelineSchedule") { hits.append("\(path):\(i + 1)") }
            }
        }
        #expect(hits.isEmpty, "TimelineView を じかに 書いて いる(LTEveryMinute ・ LTEverySecond を 使う): \(hits.prefix(20))")
        let comp = (try? String(contentsOf: Stage03aSource.root.appendingPathComponent(Self.timelineFile), encoding: .utf8)) ?? ""
        let codeLines = comp.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart)
        #expect(codeLines.filter { $0.contains("TimelineView(") }.allSatisfy { $0.contains("TimelineView(.animation(") }, "部品の 中も .animation だけ")
    }

    @Test("アプリの 中で Text(timerInterval:) を 使わない(秒は LTCountdownText)")
    func noTimerTexts() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where !Self.widgetDirs.contains(where: path.hasPrefix) {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                if Stage03aSource.codePart(line).contains("Text(timerInterval") { hits.append("\(path):\(i + 1)") }
            }
        }
        #expect(hits.isEmpty, "\(hits.prefix(20))")
    }

    @Test("Home 全体を TimelineView で つつまない ・ 9:00 と 0:00 は task で 読みなおす")
    func homeHostReloadsAtFlips() {
        guard Stage03aSource.available else { return }
        let raw = (try? String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/V64/HomeV64Host.swift"), encoding: .utf8)) ?? ""
        let host = raw.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
        #expect(!host.contains("TimelineView("))
        #expect(host.contains("HomeClockV170.nextFlip()"))
        #expect(host.contains("flipTick &+= 1"))
    }

    @Test("分の はじめ ・ 次の 分までの 秒(本物の 時刻 ・ DEBUG の 時計の ずれ)")
    func minuteRules() {
        let t = Date(timeIntervalSinceReferenceDate: 60 * 1000 + 42.5)          // ある 分の 42.5 秒
        #expect(LTClockRules.minuteStart(of: t) == Date(timeIntervalSinceReferenceDate: 60 * 1000))
        #expect(abs(LTClockRules.secondsToNextMinute(from: t) - 17.55) < 0.0001)
        // ちょうど 分の 変わり目は その 分(次の 分まで 60 秒)
        let edge = Date(timeIntervalSinceReferenceDate: 60 * 1000)
        #expect(LTClockRules.minuteStart(of: edge) == edge)
        #expect(abs(LTClockRules.secondsToNextMinute(from: edge) - 60.05) < 0.0001)
        // ずれ 10 秒:Home の 時計で 分が かわるのは 本物の 50 秒
        #expect(LTClockRules.minuteStart(of: t, offset: 10) == Date(timeIntervalSinceReferenceDate: 60 * 999 + 50))
        #expect(LTClockRules.minuteStart(of: Date(timeIntervalSinceReferenceDate: 60 * 1000 + 49), offset: 10) == Date(timeIntervalSinceReferenceDate: 60 * 999 + 50))
        #expect(LTClockRules.minuteStart(of: Date(timeIntervalSinceReferenceDate: 60 * 1000 + 50), offset: 10) == Date(timeIntervalSinceReferenceDate: 60 * 1000 + 50))
        // 早く 起きすぎない(0 や 負に ならない)
        #expect(LTClockRules.secondsToNextMinute(from: Date(timeIntervalSinceReferenceDate: 60 * 1000 + 59.999)) > 0.04)
        #expect(abs(LTClockRules.secondsToNextSecond(from: Date(timeIntervalSinceReferenceDate: 100.25)) - 0.77) < 0.0001)
    }

    @Test("秒まで 動く 字は Text(timerInterval:) と 同じ 形")
    func timerText() {
        #expect(LTClockRules.timerText(remaining: 59 * 60 + 12) == "59:12")
        #expect(LTClockRules.timerText(remaining: 5.9) == "0:05")
        #expect(LTClockRules.timerText(remaining: 0) == "0:00")
        #expect(LTClockRules.timerText(remaining: -3) == "0:00")
        #expect(LTClockRules.timerText(remaining: 7 * 3600 + 5 * 60 + 9) == "7:05:09")
    }

    @Test("時計は 分が かわった 時 だけ 書く(同じ 分では 組みなおさない)")
    func clockWritesOnlyOnNewMinute() {
        let clock = LTMinuteClock.shared
        let start = clock.minute
        clock.refresh(now: start.addingTimeInterval(30))
        #expect(clock.minute == start)
        clock.refresh(now: start.addingTimeInterval(61))
        #expect(clock.minute == start.addingTimeInterval(60))
        clock.refresh()                                                     // 本物の 今に もどす
    }

    @Test("プロフィールの マスの 写しは 1回 読んだら おぼえ、書く ・ 消す 時に わすれる")
    func keptThumbnailCache() {
        let day = "2099-02-03"
        MEPickStore.remove(day: day)
        defer { MEPickStore.remove(day: day) }
        #expect(MEPickStore.thumbnail(day: day) == nil)                       // 無い 日(おぼえる)
        let red = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 60)).jpegData(withCompressionQuality: 0.9) { c in
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 40, height: 60))
        }
        MEPickStore.setPrepared(day: day, shotID: "s68", jpeg: red, tags: [])
        let first = MEPickStore.thumbnail(day: day)
        #expect(first != nil)                                                 // 書いたら「無い」を わすれる
        #expect(MEPickStore.thumbnail(day: day) === first)                    // 2回目は ディスクを 読まない(同じ 1枚)
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 90, height: 30)).jpegData(withCompressionQuality: 0.9) { c in
            UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 0, width: 90, height: 30))
        }
        MEPickStore.setPrepared(day: day, shotID: "s68b", jpeg: wide, tags: [])
        let second = MEPickStore.thumbnail(day: day)
        #expect(second != nil && second !== first)                            // 書きかえたら 新しい 1枚
        #expect((second?.size.width ?? 0) > (second?.size.height ?? 0))
        MEPickStore.remove(day: day)
        #expect(MEPickStore.thumbnail(day: day) == nil)                       // 消したら 出さない
    }

    @Test("iCloud へ 送る バッチは 入れる 時に 1件ずつ 組み立てる(待ち 全部を 先に 組み立てない)")
    func lazyRecordBatch() {
        guard Stage03aSource.available else { return }
        let raw = (try? String(contentsOf: Stage03aSource.root.appendingPathComponent("CloudKit/CloudKitManager.swift"), encoding: .utf8)) ?? ""
        guard let start = raw.range(of: "func nextRecordZoneChangeBatch(") else { Issue.record("nextRecordZoneChangeBatch が ない"); return }
        let body = String(raw[start.lowerBound...].prefix(1400))
        #expect(body.contains("await self.buildRecord(for: recordID)"))
        #expect(!body.contains("for change in changes"))
    }

    @Test("衝突の あとの 送りなおしは、まだ 送る 待ちに ある 時 だけ(同じ レコードを 2本 同時に 送らない)")
    func conflictRetryOnlyIfStillPending() {
        let a = CKRecord.ID(recordName: "group_a"), b = CKRecord.ID(recordName: "group_b")
        #expect(CloudKitManager.stillPending(a, in: [.saveRecord(b), .saveRecord(a)]))
        #expect(!CloudKitManager.stillPending(a, in: [.saveRecord(b), .deleteRecord(a)]))
        #expect(!CloudKitManager.stillPending(a, in: []))
        #expect(CloudKitManager.conflictRetryFallbackDelay >= 1)
        guard Stage03aSource.available else { return }
        let raw = (try? String(contentsOf: Stage03aSource.root.appendingPathComponent("CloudKit/CloudKitManager.swift"), encoding: .utf8)) ?? ""
        guard let start = raw.range(of: "private func retrySendAfterCurrentDelegateCallback(") else { Issue.record("送りなおしの 関数が ない"); return }
        let body = String(raw[start.lowerBound...].prefix(700))
        #expect(body.contains("asyncAfter(deadline: .now() + Self.conflictRetryFallbackDelay)"))
        #expect(body.contains("Self.stillPending(recordID, in: syncEngine.state.pendingRecordZoneChanges)"))
    }

    @Test("サーバーの 友だちが 0人なら、Trip の メンバーが いても Friend 0人(0人の Home を 出す)")
    func zeroFriendsIgnoresTripMembers() {
        // 実機:Trip の 共有に 人が いて(CloudKit の グループ = 2人)、サーバーの 友だちは 0人 → 前は 2 に なり ふつうの Home が 出た
        #expect(FriendFeedStore.friendCount(base: 2, posts: 0, rosterFriends: 0) == 0)
        #expect(HomeV134Rules.hasNoFriends(friendCount: FriendFeedStore.friendCount(base: 2, posts: 0, rosterFriends: 0)))
        #expect(FriendFeedStore.friendCount(base: 2, posts: 0, rosterFriends: 3) == 3)
        #expect(FriendFeedStore.friendCount(base: 0, posts: 1, rosterFriends: 0) == 1)      // 投稿が ある 人は 友だち
        #expect(FriendFeedStore.friendCount(base: 2, posts: 0, rosterFriends: nil) == 2)    // 一覧を まだ 読めて いない 間は 前の まま
        guard Stage03aSource.available else { return }
        let src = (try? String(contentsOf: Stage03aSource.root.appendingPathComponent("CloudKit/FriendFeedStore.swift"), encoding: .utf8)) ?? ""
        #expect(src.contains("m.friendCount = Self.friendCount(base: base.friendCount, posts: posts.count, rosterFriends: roster?.friends.count)"))
        #expect(!src.contains("m.friendCount = max(m.friendCount, r.friends.count)"))
    }

    @Test("タグの 欄の うすい 見本:1字ずつ 書いて 止まり、消えて 次へ")
    func tagGhostFrames() {
        let w = Array("帰り道")
        #expect(TagGhostRules.steps(count: w.count) == 6)
        let frames = (0..<6).map { TagGhostRules.frame(word: w, step: $0) }
        #expect(frames.map(\.text) == ["帰", "帰り", "帰り道", "帰り", "帰", ""])
        #expect(frames[0].wait == TagGhostRules.typeStep)
        #expect(frames[2].wait == TagGhostRules.hold)                 // 書ききったら 止まる
        #expect(frames[3].wait == TagGhostRules.eraseStep)
        #expect(frames[5].wait == TagGhostRules.gap)                  // 空で ひと呼吸
        #expect(TagGhostRules.eraseStep < TagGhostRules.typeStep)     // 消すのは 書くより はやい
        #expect(TagGhostRules.alpha < 0.4)                            // ふつうの 字や「3つまで」より うすい
        #expect(TagGhostRules.frame(word: [], step: 0).text.isEmpty)
        #expect(TagGhostRules.words.allSatisfy { TagRules.clean($0) == $0 && !$0.isEmpty })   // そのまま タグに できる ことば
        guard Stage03aSource.available else { return }
        let screen = (try? String(contentsOf: Stage03aSource.root.appendingPathComponent("Camera/Views/TagScreenV134.swift"), encoding: .utf8)) ?? ""
        #expect(screen.contains("ghostWords: TagGhostRules.words"))
    }

    @Test("今日の フィルムの 帯は 1行 + 残り時間(昼)・ 内カメに 広くの ボタン")
    func simpleFilmBarAndFrontWide() {
        #expect(HomeV134Rules.filmBarSimpleLine(shots: 0) == "24:00まで撮れる")
        #expect(HomeV134Rules.filmBarSimpleLine(shots: 1) == "9:00にひらく")
        #expect(HomeV134Rules.filmBarSimpleLine(shots: 3) == "9:00にひらく")
        guard Stage03aSource.available else { return }
        let cam = (try? String(contentsOf: Stage03aSource.root.appendingPathComponent("Camera/Services/CaptureScreenV21.swift"), encoding: .utf8)) ?? ""
        #expect(cam.contains("private var wideOn: Bool { front && frontWide }"))     // 外カメでは 広くに ならない
        #expect(cam.contains("height: wideOn ? win.width * 4 / 3 : nil"))            // 3:4 全体
    }

    @Test("Home の 次の 読みなおしは 次の 9:00 か 0:00")
    func nextFlip() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let day = cal.startOfDay(for: Date())
        let evening = day.addingTimeInterval(19 * 3600)
        #expect(HomeV134Rules.flipTimes(after: evening, count: 1, calendar: cal).first == cal.date(byAdding: .day, value: 1, to: day))
        let morning = day.addingTimeInterval(8 * 3600 + 59 * 60)
        #expect(HomeV134Rules.flipTimes(after: morning, count: 1, calendar: cal).first == day.addingTimeInterval(9 * 3600))
        if let next = HomeClockV170.nextFlip() { #expect(next > Date()) }
    }
}
