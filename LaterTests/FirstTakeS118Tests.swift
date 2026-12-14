import Testing
import Foundation
@testable import Later_再度

/// S118M:First Take = その日の 最初の 1枚。見ずに 撮る(暗い ファインダー)・ 次の 9:00 に みんなで 現像。
/// 1日の 区切りは 9:00(0:00〜8:59 は 前の 日)・ 自分の First Take は 9:00 から 見える ・ 札は「7:42のFirst Take」
@MainActor
struct FirstTakeS118Tests {
    private static let tokyo: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }()
    private static let newYork: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/New_York")!; return c }()
    private static func jst(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        tokyo.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }

    @Test("カメラ:今日 まだ 撮って いない 時 だけ First Take(のこり 0 の 日は ちがう)")
    func cameraMode() {
        #expect(FirstTakeRulesS118.isFirstTakeMode(used: 0, remaining: 3))
        #expect(!FirstTakeRulesS118.isFirstTakeMode(used: 1, remaining: 2))
        #expect(!FirstTakeRulesS118.isFirstTakeMode(used: 2, remaining: 1))
        #expect(!FirstTakeRulesS118.isFirstTakeMode(used: 0, remaining: 0))
    }

    @Test("その日の 最初の 1枚:9:00 で 日が かわる(0:00 を またいでも 同じ 日)")
    func firstShotAcrossMidnight() {
        let c = Self.tokyo
        let a = Self.jst(14, 9, 5), b = Self.jst(14, 23, 58), late = Self.jst(15, 0, 20), next = Self.jst(15, 9, 1)
        let shots = [b, late, a, next]
        #expect(FirstTakeRulesS118.isFirstTake(a, among: shots, calendar: c))
        #expect(!FirstTakeRulesS118.isFirstTake(b, among: shots, calendar: c))
        #expect(!FirstTakeRulesS118.isFirstTake(late, among: shots, calendar: c))     // 0:20 は 14日の つづき(14日の 1枚目では ない)
        #expect(FirstTakeRulesS118.isFirstTake(next, among: shots, calendar: c))       // 15日 9:01 は 15日の 1枚目
        let firsts = FirstTakeRulesS118.firstTakes(shots, calendar: c)
        #expect(firsts["2026-12-14"] == a && firsts["2026-12-15"] == next)
        // 同じ 1枚の 写し(1秒 以内)も First Take
        #expect(FirstTakeRulesS118.isFirstTake(a.addingTimeInterval(0.8), among: shots, calendar: c))
        // 一覧に その 日が 無い = その 1枚 だけ = First Take
        #expect(FirstTakeRulesS118.isFirstTake(Self.jst(20, 12), among: shots, calendar: c))
    }

    @Test("時差:日の 区切りは その 人の 時計の 9:00(東京 と ニューヨーク で 組みが かわる)")
    func firstShotTimeZone() {
        // 12/14 9:30 JST = 12/13 19:30 NY ・ 12/14 23:30 JST = 12/14 9:30 NY
        let x = Self.jst(14, 9, 30), y = Self.jst(14, 23, 30)
        #expect(FirstTakeRulesS118.dayKey(x, calendar: Self.tokyo) == FirstTakeRulesS118.dayKey(y, calendar: Self.tokyo))
        #expect(!FirstTakeRulesS118.isFirstTake(y, among: [x, y], calendar: Self.tokyo))
        #expect(FirstTakeRulesS118.dayKey(x, calendar: Self.newYork) == "2026-12-13")
        #expect(FirstTakeRulesS118.dayKey(y, calendar: Self.newYork) == "2026-12-14")
        #expect(FirstTakeRulesS118.isFirstTake(y, among: [x, y], calendar: Self.newYork))      // NY では 別の 日の 1枚目
    }

    @Test("自分の First Take は 次の 9:00 から 見える(撮った 時刻に かかわらず)")
    func ownVisibility() {
        let c = Self.tokyo
        for shot in [Self.jst(14, 9, 0), Self.jst(14, 12, 30), Self.jst(14, 23, 59)] {
            #expect(FirstTakeRulesS118.opensAt(shot, calendar: c) == Self.jst(15, 9, 0))
            #expect(!FirstTakeRulesS118.ownVisible(takenAt: shot, now: Self.jst(15, 8, 59), calendar: c))
            #expect(FirstTakeRulesS118.ownVisible(takenAt: shot, now: Self.jst(15, 9, 0), calendar: c))
        }
        #expect(!FirstTakeRulesS118.ownVisible(takenAt: Self.jst(14, 10), now: Self.jst(14, 23, 0), calendar: c))     // 撮った 日の うちは 見えない
    }

    @Test("札:「7:42のFirst Take」・ 英語は First Take · 7:42 ・ 時刻は H:mm(0 で うめない)")
    func labelFormat() {
        #expect(LTCopy.raw("s118_ft.label", english: false) == "{time}のFirst Take")
        #expect(LTCopy.raw("s118_ft.label", english: true) == "First Take · {time}")
        let t = Self.jst(14, 7, 5)
        let label = FirstTakeRulesS118.label(takenAt: t, timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        #expect(label == LTCopy.s118FtLabel(time: "7:05"))
        #expect(!label.contains("07:05"))
        #expect(LTCopy.clock(Self.jst(14, 21, 40), timeZone: TimeZone(identifier: "Asia/Tokyo")!) == "21:40")
    }

    @Test("自分の きのう:First Take は 9:00 に かならず ひらく ・ のこりは 1枚 撮ったら 1枚")
    func ownRevealFirstTake() {
        let y = [Self.jst(13, 9, 10), Self.jst(13, 13), Self.jst(13, 21)]
        #expect(OwnReveal.openFlagsFirstTake(yesterday: y, todayShots: 0, serverOpened: nil) == [true, false, false])
        #expect(OwnReveal.openFlagsFirstTake(yesterday: y, todayShots: 1, serverOpened: nil) == [true, true, false])
        #expect(OwnReveal.openFlagsFirstTake(yesterday: y, todayShots: 3, serverOpened: nil) == [true, true, true])
        // サーバー(First Take が 先に ひらく):First Take の 分は のこりに 数えない
        #expect(OwnReveal.openFlagsFirstTake(yesterday: y, todayShots: 1, serverOpened: [y[0]]) == [true, false, false])
        #expect(OwnReveal.openFlagsFirstTake(yesterday: y, todayShots: 2, serverOpened: [y[0], y[2]]) == [true, false, true])
        #expect(OwnReveal.openFlagsFirstTake(yesterday: [], todayShots: 2, serverOpened: nil).isEmpty)
        // 端末の 判定(9:00 すぎ ・ 今日 0枚):1枚目 だけ ひらく
        let now = Self.jst(14, 9, 30)
        #expect(OwnReveal.status(takenAt: y[0], now: now, ownCaptureDates: y, calendar: Self.tokyo) == .open)
        #expect(OwnReveal.status(takenAt: y[1], now: now, ownCaptureDates: y, calendar: Self.tokyo) == .waiting(shots: 1))
        // GOOD MORNING の 待つ 枚数に First Take は 入れない
        #expect(HomeV134Rules.morningWaiting(yesterday: 3, shotsToday: 0) == 2)
        #expect(HomeV134Rules.morningWaiting(yesterday: 1, shotsToday: 0) == 0)
    }

    @Test("9:00 の 現像:自分 → 友だち(撮った 順)・ 友だちは のせた First Take だけ ・ 見た 1枚と 夜は 出さない")
    func morningFrames() {
        func photo(_ id: String, _ t: Date, ft: Bool = false, opened: Bool = true) -> YesterdayV64Input.Photo {
            var p = YesterdayV64Input.Photo(id: id, image: nil, time: LTCopy.clock(t, timeZone: TimeZone(identifier: "Asia/Tokyo")!), tag: nil, captured: t, opened: opened)
            p.firstTake = ft
            return p
        }
        let mine = [photo("m2", Self.jst(13, 15)), photo("m1", Self.jst(13, 9, 12))]
        var rena = YesterdayV64Input.Post(id: "rena", name: "れな"); rena.photos = [photo("r2", Self.jst(13, 20)), photo("r1", Self.jst(13, 7, 42), ft: true)]
        var sora = YesterdayV64Input.Post(id: "sora", name: "そら"); sora.photos = [photo("s1", Self.jst(13, 6, 30), ft: true)]
        var kai = YesterdayV64Input.Post(id: "kai", name: "かい"); kai.photos = [photo("k2", Self.jst(13, 18))]       // 2枚目 だけ のせた
        var locked = YesterdayV64Input.Post(id: "yui", name: "ゆい"); locked.published = false; locked.photos = [photo("y1", Self.jst(13, 9, 0), ft: true)]
        let frames = FirstTakeMorningRulesS118.frames(mine: mine, posts: [rena, kai, sora, locked], youName: "あなた")
        #expect(frames.map(\.id) == ["me-m1", "p-s1", "p-r1"])
        #expect(frames[0].isMine && frames[0].name == "あなた" && frames[0].time == "9:12")
        #expect(frames[2].label == LTCopy.s118FtLabel(time: "7:42"))
        // 自分の 1枚目が まだ ひらいて いない(9:00 まえ)なら 出さない
        let closed = [photo("m1", Self.jst(13, 9, 12), opened: false)]
        #expect(FirstTakeMorningRulesS118.frames(mine: closed, posts: []).isEmpty)
        #expect(FirstTakeMorningRulesS118.unseen(frames, seen: ["me-m1"], night: false).map(\.id) == ["p-s1", "p-r1"])
        #expect(FirstTakeMorningRulesS118.unseen(frames, seen: [], night: true).isEmpty)
        #expect(FirstTakeMorningRulesS118.developSeconds(reduceMotion: true) < 0.5)
    }

    @Test("見た 印は その 日 だけ(9:00 で 空に なる)")
    func seenStore() {
        let d = UserDefaults(suiteName: "FirstTakeS118Tests")!
        d.removePersistentDomain(forName: "FirstTakeS118Tests")
        let now = Date()
        FirstTakeSeenStoreS118.mark("p-1", now: now, defaults: d)
        #expect(FirstTakeSeenStoreS118.seen(now: now, defaults: d) == ["p-1"])
        #expect(FirstTakeSeenStoreS118.seen(now: now.addingTimeInterval(86_400), defaults: d).isEmpty)
    }

    @Test("フィード:サーバーの firstTake → 友だちの 写真の 印(無い 時 ・ 古い サーバーは false)")
    func feedFlag() throws {
        let json = """
        {"posted":[{"id":"r1","owner":{"uid":"u1","name":"れな"},"url":null,"takenAt":"2026-12-13T07:42:00.000+09:00","postedAt":null,"tags":[],"place":null,"firstTake":true},
                   {"id":"r2","owner":{"uid":"u1","name":"れな"},"url":null,"takenAt":"2026-12-13T20:00:00.000+09:00","postedAt":null,"tags":[],"place":null}],
         "pending":[{"id":"p1","owner":{"uid":"u2","name":"そら"},"blurUrl":null,"place":null,"takenAt":"2026-12-13T08:59:00.000+09:00","firstTake":true}]}
        """
        let f = try JSONDecoder().decode(FeedDTO.self, from: Data(json.utf8))
        let posts = FeedBuilder.posts(from: f, image: { _ in nil })
        let rena = try #require(posts.first { $0.id == "u1" })
        #expect(rena.photos.first { $0.id == "r1" }?.firstTake == true)
        #expect(rena.photos.first { $0.id == "r2" }?.firstTake == false)
        let sora = try #require(posts.first { $0.id == "u2" })
        #expect(sora.locked.first?.firstTake == true)
    }

    @Test("つなぎ:撮影画面に 入る 2つの 道で First Take を 決める ・ 暗い ファインダー ・ 気配を 出さない")
    func wiring() {
        guard Stage03aSource.available else { return }
        func src(_ p: String) -> String { (try? String(contentsOf: Stage03aSource.root.appendingPathComponent(p), encoding: .utf8)) ?? "" }
        let flow = src("Camera/Views/CaptureFlow.swift")
        #expect(flow.components(separatedBy: "enterFirstTakeIfNeeded()").count - 1 == 3)       // 定義 + 入口 2つ
        #expect(flow.contains("firstTake: firstTake,"))
        #expect(flow.contains("if firstTake { FirstTakeHapticsS118.wind() }"))
        let screen = src("Camera/Services/CaptureScreenV21.swift")
        #expect(screen.contains("FirstTakeFinderS118(reduceMotion: reduceMotion)"))
        #expect(screen.contains("LTColor.bg.opacity(firstTake ? 1"))                       // 窓の 外も 見せない
        let host = src("Today/V145/DevelopingHostV145.swift")
        #expect(host.contains("var grid = firstTake ? nil : LatentStore.load(id: key)"))
        let teaser = src("Today/V152/TeaserV152.swift")
        #expect(teaser.contains("FirstTakeRulesS118.isFirstTake(m.shotAt, among: OwnShotLedger.shared.captureDates) ? nil"))
        // 巻き上げの 粒は 40ms より あける
        let beats = FirstTakeHapticsS118.windBeats + [FirstTakeHapticsS118.windEnd]
        #expect(zip(beats, beats.dropFirst()).allSatisfy { $1 - $0 >= 0.04 })
    }

    @Test("ことば:9:00 の 通知 ・ 使いかた ・ ファインダー(英語は 日本語なし)")
    func copy() {
        #expect(LTCopy.raw("s118_morning.withPrompt", english: false).hasPrefix("9:00になりました。昨日のFirst Takeが開きました。"))
        #expect(LTCopy.raw("s117_faq.a", english: false).contains("見ずに撮ります"))
        #expect(LTCopy.raw("s117_faq.a", english: false).contains("9:00"))
        #expect(LTCopy.raw("push.f.postFirstTake", english: false) == "First Takeを投稿しました")
        #expect(LTCopy.raw("push.f.post", english: false) == "写真を投稿しました")
        for (k, v) in LTCopy.table where k.hasPrefix("s118_ft.") { #expect(!v.contains("現像"), "\(k)") }       // Stage54:画面に「現像」を 出さない
        for k in ["s118_ft.label", "s118_ft.finderLine", "s118_ft.finderA11y", "s118_ft.latentLine", "s118_ft.latentA11y", "s118_ft.revealTitle", "s118_ft.revealNext", "s118_ft.revealDone", "s118_ft.notifTitle", "push.f.postFirstTake"] {
            let en = LTCopy.raw(k, english: true)
            #expect(en != k && !en.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }, "\(k): \(en)")
        }
    }
}
