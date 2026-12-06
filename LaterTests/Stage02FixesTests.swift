import Testing
import Foundation
@testable import Later_再度

// 段階2(押した 結果を うそに しない ・ ストーリーで 止まらない)の きまり

/// 振動と 1行の 記録
final class Stage02Log {
    var haptics: [Haptics.Kind] = []
    var hapticTimes: [Date] = []
    var notices: [String] = []
    var changed = 0
    var label = "申請する"
    var order: [String] = []
    var busy: [Bool] = []
    var busyWhenShown: Bool?
}

/// 返事を テストが 決める まで 待たせる サーバー
final class Stage02GateServer {
    private var waiter: CheckedContinuation<Bool, Never>?
    private(set) var calls = 0
    var waiting: Bool { waiter != nil }

    func reply() async -> Bool {
        calls += 1
        return await withCheckedContinuation { waiter = $0 }
    }

    func answer(_ ok: Bool) { waiter?.resume(returning: ok); waiter = nil }

    /// 押した 処理が サーバーの 返事を 待つ ところまで 進むのを 待つ
    func untilWaiting() async {
        var spins = 0
        while !waiting && spins < 10_000 { await Task.yield(); spins += 1 }
    }
}

/// F-D-02:申請・承認の 部品(FriendActionRunnerV165)。表示を 変えるのも 成功の 振動も サーバーの 返事の あと だけ。失敗は 元のまま + warn + 1行。
/// 振動の 種類は 置き場所ごとの 前の まま(押した 時の 振動は ある 所 だけ ・ 成功の 振動は 置き場所が わたす)
@MainActor
@Suite(.serialized)
struct FriendActionRunnerTests {
    private func runner(_ log: Stage02Log) -> FriendActionRunnerV165 {
        let r = FriendActionRunnerV165()
        r.haptic = { log.haptics.append($0); log.hapticTimes.append(Date()) }
        return r
    }

    /// 置き場所の 成功の 振動(テストでは 記録 だけ)
    private func success(_ log: Stage02Log) -> () -> Void { { log.haptics.append(.success); log.hapticTimes.append(Date()) } }

    @Test func サーバーが失敗したら_表示は元のまま_成功の振動は鳴らない() async {
        let log = Stage02Log()
        let r = runner(log)
        let server = Stage02GateServer()
        // 押した 時に 振動が ある 置き場所(Friends 画面の .click)
        let pressing = Task { await r.press(pressHaptic: .click, perform: { await server.reply() }, onSuccess: { log.label = "申請中"; log.changed += 1 },
                                            successHaptic: success(log), onFailure: { log.notices.append($0) }) }
        await server.untilWaiting()
        // 返事の 前:読みこみ中で 押せない ・ 表示は 変えない ・ 鳴ったのは 押した 時の 振動 だけ
        #expect(server.waiting)
        #expect(r.busy)
        #expect(log.label == "申請する")
        #expect(log.haptics == [.click])
        server.answer(false)
        let result = await pressing.value
        #expect(result == false)
        #expect(log.label == "申請する")
        #expect(log.changed == 0)
        #expect(log.haptics == [.click, .warn])
        #expect(!log.haptics.contains(.success))
        #expect(log.notices == ["送れませんでした"])
        #expect(r.busy == false)
        // もう一度 押せる(元に もどって いる)
        let again = await r.press(perform: { false }, onSuccess: {}, successHaptic: success(log), onFailure: { _ in })
        #expect(again == false)
    }

    @Test func 成功の表示と振動は_返事が来てから() async {
        let log = Stage02Log()
        let r = runner(log)
        let server = Stage02GateServer()
        // 押した 時に 振動が ない 置き場所(相手の プロフィール・Friends シート・知りあいかも)
        let pressing = Task { await r.press(perform: { await server.reply() }, onSuccess: { log.changed += 1; log.order.append("表示") },
                                            successHaptic: { log.order.append("振動"); log.haptics.append(.success) }, onFailure: { log.notices.append($0) }) }
        await server.untilWaiting()
        #expect(r.busy)
        #expect(log.changed == 0)
        #expect(log.haptics.isEmpty)                                       // 押した 時の 振動は 足さない(前の まま)
        // 返事を 待って いる 間に もう一度 押しても 2回 送らない
        let second = await r.press(perform: { Issue.record("返事を 待つ 間に 2回目を 送った"); return true }, onSuccess: { log.changed += 1 },
                                   successHaptic: success(log), onFailure: { _ in })
        #expect(second == nil)
        #expect(server.calls == 1)
        server.answer(true)
        let result = await pressing.value
        #expect(result == true)
        #expect(log.changed == 1)
        #expect(log.haptics == [.success])
        #expect(log.order == ["表示", "振動"])
        #expect(log.notices.isEmpty)
        #expect(r.busy == false)
    }

    /// すぐ 返る 失敗(通信なし・相手が 見つからない)でも warn が 全体の 間引き(40ms)で 消えない(押した 時に 振動が ある 置き場所)
    @Test func すぐ返る失敗でも_warnは間引かれない間をあけて鳴る() async {
        let log = Stage02Log()
        let r = runner(log)
        _ = await r.press(pressHaptic: .pop, perform: { false }, onSuccess: {}, successHaptic: success(log), onFailure: { log.notices.append($0) })
        #expect(log.haptics == [.pop, .warn])
        #expect(log.hapticTimes.count == 2)
        if log.hapticTimes.count == 2 {
            #expect(log.hapticTimes[1].timeIntervalSince(log.hapticTimes[0]) >= Haptics.globalGap)
        }
        #expect(log.notices == [FriendActionV165.failedText])
    }

    /// 押した 時に 振動が ない 置き場所では、間引きの ための 待ちも 入れない
    @Test func 押した時の振動がない所では_待たずにwarnだけ() async {
        let log = Stage02Log()
        let r = runner(log)
        r.wait = { _ in Issue.record("押した 時の 振動が ない のに 待った") }
        _ = await r.press(perform: { false }, onSuccess: {}, successHaptic: success(log), onFailure: { log.notices.append($0) })
        #expect(log.haptics == [.warn])
        #expect(log.notices == [FriendActionV165.failedText])
    }

    /// 返事を 待つ 間は onBusy が true(同じ 行の ×・「けす」・プロフィールを ひらく を 止める)。表示を 変える 前に false に もどる
    @Test func 返事を待つ間だけ_同じ行の断るを止める合図が出る() async {
        let log = Stage02Log()
        let r = runner(log)
        let server = Stage02GateServer()
        let pressing = Task { await r.press(perform: { await server.reply() }, onBusy: { log.busy.append($0) },
                                            onSuccess: { log.busyWhenShown = log.busy.last }, successHaptic: success(log), onFailure: { _ in }) }
        await server.untilWaiting()
        #expect(log.busy == [true])
        server.answer(true)
        _ = await pressing.value
        #expect(log.busy == [true, false])
        #expect(log.busyWhenShown == false)
        // 失敗の 時も もどる
        log.busy = []
        _ = await r.press(perform: { false }, onBusy: { log.busy.append($0) }, onSuccess: {}, successHaptic: success(log), onFailure: { _ in })
        #expect(log.busy == [true, false])
    }

    /// 承認の 返事が 来た 時、待つ 間に 消えた 行・もう 終わった 行は「友だちになりました」に しない
    @Test func 待つ間に消えた行は_承認の返事でよみがえらない() {
        #expect(InboxV108View.approvalLands(on: .pending))
        #expect(InboxV108View.approvalLands(on: .gone) == false)
        #expect(InboxV108View.approvalLands(on: .done) == false)
        #expect(InboxV108View.approvalLands(on: nil) == false)
    }

    /// 申請・承認の ボタンは 1つの 部品(相手の プロフィール・Friends シート・お知らせ・知りあいかも・Friends 画面の 申請の 行・/u/<ID> の カード・「続きから」の @ID)
    @Test func 申請と承認のボタンは_1つの部品() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent("Later 再度.xcodeproj").path) else { return }
        for f in ["Today/V147/FriendProfileV147.swift", "Today/V134/FriendsSheetV134.swift", "Today/V64/InboxV108View.swift",
                  "Today/V64/FriendsV68View.swift", "Today/V64/FriendLinkSheetV108.swift",
                  "Today/GroupJoinFlow.swift"] {   // ZeroFriendsHomeV159 は 段階4(F-D-07)で 知りあいかもの 候補の 行(申請ボタン)が なくなった
            let text = try String(contentsOf: root.appendingPathComponent(f), encoding: .utf8)
            // 段階9(F-D-08):申請の 行は FriendRequestRowV170 1つ(中の 承認は FriendActionButtonV165)
            #expect(text.contains("FriendActionButtonV165(") || text.contains("FriendRequestRowV170("), "\(f) が 共通の 部品を 使って いない")
        }
        let row = try String(contentsOf: root.appendingPathComponent("Today/V165/FriendRequestRowV170.swift"), encoding: .utf8)
        #expect(row.contains("FriendActionButtonV165("), "申請の 行の 承認が 共通の ボタンで ない")
    }
}

/// F-D-02:お知らせの Trip の 行は、入る 画面で 本当に 入れた あと だけ「参加しました」を のこす
@MainActor
@Suite(.serialized)
struct InboxTripJoinTests {
    private func freshDefaults() -> UserDefaults {
        let name = "stage02.inbox.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private let invite = URL(string: "https://www.icloud.com/share/0stage02Invite")!

    @Test func 入る画面へわたしただけでは_参加しましたを出さない() {
        InboxTripJoinV108.resetForTesting()
        let d = freshDefaults()
        InboxTripJoinV108.expect(invite, cardID: "card-1")
        #expect(InboxV108View.storedPast(defaults: d).isEmpty)
        #expect(InviteCardStore.status("card-1", defaults: d) == .pending)
        InboxTripJoinV108.resetForTesting()
    }

    @Test func 入れた時に_履歴に参加しましたと_カードを参加ずみに() {
        InboxTripJoinV108.resetForTesting()
        let d = freshDefaults()
        InboxTripJoinV108.expect(invite, cardID: "card-1")
        #expect(InboxTripJoinV108.joined(url: invite, name: "大阪", defaults: d))
        #expect(InboxV108View.storedPast(defaults: d).map(\.text) == ["『大阪』に参加しました"])
        #expect(InboxV108View.storedPast(defaults: d).map(\.kind) == ["trip"])
        #expect(InviteCardStore.status("card-1", defaults: d) == .accepted)
        // 同じ 招待で もう一度 来ても 2行 のこさない
        #expect(InboxTripJoinV108.joined(url: invite, name: "大阪", defaults: d) == false)
        #expect(InboxV108View.storedPast(defaults: d).count == 1)
        InboxTripJoinV108.resetForTesting()
    }

    @Test func リンクの行は_カードなしで_名前がなければTripに参加しました() {
        InboxTripJoinV108.resetForTesting()
        let d = freshDefaults()
        InboxTripJoinV108.expect(invite, cardID: nil)
        #expect(InboxTripJoinV108.joined(url: invite, name: "", defaults: d))
        #expect(InboxV108View.storedPast(defaults: d).map(\.text) == ["Tripに参加しました"])
        InboxTripJoinV108.resetForTesting()
    }

    /// もう 入って いた 時(入る 画面の「もう 入っています」)。カードは 参加ずみに して お知らせと ベルから 消す ・ 今 入った わけでは ない ので「参加しました」は 書かない
    @Test func もう入っていた時は_カードを参加ずみにして_参加しましたは書かない() {
        InboxTripJoinV108.resetForTesting()
        let d = freshDefaults()
        InboxTripJoinV108.expect(invite, cardID: "card-1")
        #expect(InboxTripJoinV108.alreadyMember(url: invite, defaults: d))
        #expect(InviteCardStore.status("card-1", defaults: d) == .accepted)
        #expect(InboxV108View.storedPast(defaults: d).isEmpty)
        // 同じ 招待で もう一度 来ても 何も しない ・ わたして いない 招待も 何も しない
        #expect(InboxTripJoinV108.alreadyMember(url: invite, defaults: d) == false)
        #expect(InboxTripJoinV108.alreadyMember(url: URL(string: "https://www.icloud.com/share/0other")!, defaults: d) == false)
        #expect(InboxTripJoinV108.alreadyMember(url: nil, defaults: d) == false)
        InboxTripJoinV108.resetForTesting()
    }

    @Test func わたしていない招待で入っても_何ものこさない() {
        InboxTripJoinV108.resetForTesting()
        let d = freshDefaults()
        InboxTripJoinV108.expect(invite, cardID: "card-1")
        #expect(InboxTripJoinV108.joined(url: URL(string: "https://www.icloud.com/share/0other")!, name: "京都", defaults: d) == false)
        #expect(InboxTripJoinV108.joined(url: nil, name: "京都", defaults: d) == false)
        #expect(InboxV108View.storedPast(defaults: d).isEmpty)
        #expect(InviteCardStore.status("card-1", defaults: d) == .pending)
        InboxTripJoinV108.resetForTesting()
    }
}

/// F-B-02:ストーリーの 進み(StoryPlaybackV134)。止まるのは おさえて いる 間 だけ ・ めくったら 止まりを のこさない ・ 読み上げ中は 自動で 進めない
@MainActor
struct StoryPlaybackTests {
    private let seconds = StoryPlaybackV134.seconds

    @Test func おさえている間だけ止まり_指を離すと進む() {
        var p = StoryPlaybackV134()
        #expect(p.tick(1, autoAdvance: true) == false)
        let before = p.progress
        #expect(before > 0)
        p.press(true)
        #expect(p.paused)
        #expect(p.tick(seconds * 2, autoAdvance: true) == false)
        #expect(p.progress == before)
        p.press(false)
        #expect(!p.paused)
        _ = p.tick(1, autoAdvance: true)
        #expect(p.progress > before)
    }

    /// 前の 版は 短い タップでも「止める」が 入った まま もどらず、めくった あと 進まなく なった
    @Test func タップでめくった後も_自動で進む() {
        // 指を はなして から めくる 順
        var p = StoryPlaybackV134()
        _ = p.tick(2, autoAdvance: true)
        let t0 = Date()
        p.press(true, at: t0)
        p.press(false, at: t0.addingTimeInterval(0.08))
        #expect(p.isTap(at: t0.addingTimeInterval(0.08)))
        p.turned()
        #expect(p.progress == 0)
        #expect(!p.paused)
        #expect(p.tick(seconds, autoAdvance: true) == true)

        // めくって から 指を はなす 順
        var q = StoryPlaybackV134()
        q.press(true, at: t0)
        #expect(q.isTap(at: t0.addingTimeInterval(0.1)))
        q.turned()
        #expect(!q.paused)
        q.press(false, at: t0.addingTimeInterval(0.12))
        #expect(q.tick(seconds, autoAdvance: true) == true)
    }

    @Test func 長くおさえてはなしたら_めくらない() {
        var p = StoryPlaybackV134()
        let t0 = Date()
        p.press(true, at: t0)
        #expect(p.isTap(at: t0.addingTimeInterval(1.2)) == false)          // はなす 前に タップが 来ても
        p.press(false, at: t0.addingTimeInterval(1.2))
        #expect(p.isTap(at: t0.addingTimeInterval(1.2)) == false)          // はなした あと すぐ
        // その あとの 別の タップ(おさえ が 来なかった 時も)は めくる
        #expect(p.isTap(at: t0.addingTimeInterval(6)))
    }

    @Test func 下に引いている間は止まる() {
        var p = StoryPlaybackV134()
        p.dragging = true
        #expect(p.tick(1, autoAdvance: true) == false)
        #expect(p.progress == 0)
        p.dragging = false
        _ = p.tick(1, autoAdvance: true)
        #expect(p.progress > 0)
    }

    @Test func 消す確認などで_呼ぶ側が止めている間は進まない() {
        var p = StoryPlaybackV134()
        #expect(p.tick(seconds * 2, autoAdvance: true, blocked: true) == false)
        #expect(p.progress == 0)
    }

    @Test func VoiceOverとスイッチコントロールでは_自動で進まない() {
        #expect(StoryPlaybackV134.autoAdvances(voiceOver: true, switchControl: false) == false)
        #expect(StoryPlaybackV134.autoAdvances(voiceOver: false, switchControl: true) == false)
        #expect(StoryPlaybackV134.autoAdvances(voiceOver: true, switchControl: true) == false)
        #expect(StoryPlaybackV134.autoAdvances(voiceOver: false, switchControl: false) == true)
        var p = StoryPlaybackV134()
        let auto = StoryPlaybackV134.autoAdvances(voiceOver: true, switchControl: false)
        #expect(p.tick(seconds * 3, autoAdvance: auto) == false)
        #expect(p.progress == 0)
        // 自分で めくった あとも 進まない
        p.turned()
        #expect(p.tick(seconds * 3, autoAdvance: auto) == false)
        #expect(p.progress == 0)
    }

    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    private func at(_ h: Int, _ m: Int) -> Date {
        tokyo.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: h, minute: m))!
    }

    /// 読み上げは 名前(ラベル = 見えて いる 名前)の あとに 値「2枚目。16時間20分待った」。別の 人へ めくった 直後 だけ 値の 頭にも 名前
    @Test func 読み上げは_名前_何枚目_待った時間() {
        #expect(StoryPlaybackV134.spokenValue(index: 1, captured: at(16, 40), opened: true, calendar: tokyo) == "2枚目。16時間20分待った")
        #expect(StoryPlaybackV134.spokenValue(name: "れな", index: 0, captured: at(16, 40), opened: true, calendar: tokyo) == "れな。1枚目。16時間20分待った")
        // ひらく 前の 写真は 待った 時間を 言わない
        #expect(StoryPlaybackV134.spokenValue(index: 0, captured: at(16, 40), opened: false, calendar: tokyo) == "1枚目")
        // 自分の きのう(まだ 出して いない 写真)
        #expect(StoryPlaybackV134.spokenValue(index: 2, captured: at(18, 5), opened: false, note: "自分だけ", calendar: tokyo) == "3枚目。自分だけ")
        // まだ ひらいて いない 人(画面の 文と 同じ)
        #expect(StoryPlaybackV134.pendingValue() == "まだひらいていません")
        #expect(StoryPlaybackV134.pendingValue(name: "れな") == "れなは、まだひらいていません")
    }

    @Test func 待った時間の読み上げは_時間と分() {
        #expect(HomeV134Rules.waitedSpoken(captured: at(17, 0), calendar: tokyo) == "16時間待った")
        #expect(HomeV134Rules.waitedSpoken(captured: at(23, 59), calendar: tokyo) == "9時間1分待った")
        #expect(HomeV134Rules.waitedSpoken(captured: at(9, 12), calendar: tokyo) == "23時間48分待った")
    }
}
