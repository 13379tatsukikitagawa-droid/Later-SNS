import Foundation
import Testing
@testable import Later_再度

/// S118L:みんなの お題(撮る 画面の「お題で撮る」→ 9:00 に 友だちの 答えと 並ぶ)・ Sync(3分 以内に 撮った 2枚)の 決まり
@MainActor
struct PromptSyncS118Tests {
    private func date(_ s: String) -> Date {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)!
    }

    @Test("日付は 日本時間(サーバーの taken_day と 同じ)")
    func dayKey() {
        #expect(PromptSyncDayS118.key(date("2026-12-14T14:59:00Z")) == "2026-12-14")
        #expect(PromptSyncDayS118.key(date("2026-12-14T15:00:00Z")) == "2026-12-15")
    }

    @Test("お題で撮る:今日 だけ オン ・ 撮った 1枚に 結びつく ・ 時刻から も 引ける ・ お題の 文")
    func promptDraft() {
        let d = UserDefaults(suiteName: "PromptSyncS118Tests.prompt")!
        d.removePersistentDomain(forName: "PromptSyncS118Tests.prompt")
        let now = date("2026-12-14T08:00:00Z")          // 17:00 JST
        #expect(!PromptDraftS118.isOn(now: now, defaults: d))
        PromptDraftS118.set(true, now: now, defaults: d)
        #expect(PromptDraftS118.isOn(now: now, defaults: d))
        #expect(!PromptDraftS118.isOn(now: now.addingTimeInterval(86_400), defaults: d))      // 次の 日は オフ
        let id = QueuedShot.clientID(for: now)
        PromptDraftS118.stamp(clientID: id, captureDate: now, defaults: d)
        #expect(PromptDraftS118.promptKey(clientID: id, defaults: d) == "2026-12-14")
        #expect(PromptDraftS118.promptKey(captured: now.addingTimeInterval(1), defaults: d) == "2026-12-14")
        #expect(PromptDraftS118.promptKey(captured: now.addingTimeInterval(10), defaults: d) == nil)
        PromptDraftS118.clear(defaults: d)
        let later = now.addingTimeInterval(600)
        PromptDraftS118.stamp(clientID: QueuedShot.clientID(for: later), captureDate: later, defaults: d)
        #expect(PromptDraftS118.promptKey(clientID: QueuedShot.clientID(for: later), defaults: d) == nil)     // オフで 撮った 1枚は なし
        // お題の 文は DailyQuestion と 同じ(その 日 = みんな 同じ)
        let noon = PromptSyncDayS118.calendar().date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!
        #expect(PromptSyncFeedS118.promptText(forKey: "2026-12-14", english: false) == DailyQuestion.text(for: noon, english: false))
        #expect(PromptSyncFeedS118.promptText(forKey: "x") == nil)
    }

    @Test("POST /v1/shots の 本文に promptKey(ある 時 だけ)")
    func createBody() {
        var q = QueuedShot(clientID: "ls-1", captureMs: 1, tags: [], place: nil, song: nil)
        #expect(q.createBody["promptKey"] == nil)
        q.promptKey = "2026-12-14"
        #expect(q.createBody["promptKey"] as? String == "2026-12-14")
    }

    private func photo(_ id: String, at: Date? = nil, opened: Bool = true, prompt: String? = nil, sync: Date? = nil) -> YesterdayV64Input.Photo {
        var p = YesterdayV64Input.Photo(id: id, image: nil, time: "", tag: nil, captured: at, opened: opened)
        p.promptKey = prompt; p.syncAt = sync
        return p
    }

    @Test("きのうの かたまり:Sync は 2人まで ・ 自分の ひらいた 1枚と 10分 以内 ・ お題は 友だちが いる 時 だけ ・ 自分が 先")
    func sections() {
        let t = date("2026-12-14T09:00:00Z")
        let mine = [photo("m1", at: t), photo("m2", at: t.addingTimeInterval(3600), prompt: "2026-12-14"), photo("m3", at: t.addingTimeInterval(7200), opened: false, prompt: "2026-12-14")]
        func post(_ id: String, _ photos: [YesterdayV64Input.Photo], published: Bool = true) -> YesterdayV64Input.Post {
            .init(id: id, name: id.uppercased(), avatar: nil, photos: photos, caption: nil, published: published, friendID: id)
        }
        let posts = [post("a", [photo("a1", at: t.addingTimeInterval(30), sync: t)]),
                     post("b", [photo("b1", at: t.addingTimeInterval(60), sync: t)]),
                     post("c", [photo("c1", at: t.addingTimeInterval(90), prompt: "2026-12-14", sync: t)]),
                     post("d", [photo("d1", prompt: "2026-12-14", sync: t)], published: false)]
        let pairs = PromptSyncFeedS118.syncPairs(posts: posts, mine: mine)
        #expect(pairs.map(\.postID) == ["a", "b"])
        #expect(pairs.allSatisfy { $0.minePhoto == "m1" })
        #expect(PromptSyncFeedS118.promptTiles(posts: posts, mine: mine, key: "2026-12-14").map(\.id) == ["p-m2", "p-c1"])   // のせて いない d ・ ひらいて いない m3 は 出さない
        #expect(PromptSyncFeedS118.promptTiles(posts: [], mine: mine, key: "2026-12-14").isEmpty)                            // 自分 だけ では 出さない
        #expect(PromptSyncFeedS118.promptTiles(posts: posts, mine: mine, key: "2026-12-13").isEmpty)
        #expect(PromptSyncFeedS118.syncPairs(posts: posts, mine: [photo("m9", at: t.addingTimeInterval(4000))]).isEmpty)  // 10分 こえ は 組まない
    }

    @Test("名前の 行:2人まで + ほか(数は 出さない)")
    func names() {
        #expect(PromptSyncFeedS118.names([]) == "")
        if !LTLang.isEnglish {
            #expect(PromptSyncFeedS118.names(["れな"]) == "れな")
            #expect(PromptSyncFeedS118.names(["れな", "あや", "れな"]) == "れな、あや")
            #expect(PromptSyncFeedS118.names(["れな", "あや", "そら"]) == "れな、あやほか")
        }
        #expect(!PromptSyncFeedS118.names(["a", "b", "c", "d"]).contains("4"))
    }

    @Test("Sync の 振動は 1日 1回 ・ Haptics を 通る(設定 ・ 40ms ・ 録画中)")
    func syncHaptic() {
        let d = UserDefaults(suiteName: "PromptSyncS118Tests.sync")!
        d.removePersistentDomain(forName: "PromptSyncS118Tests.sync")
        #expect(PromptSyncFeedS118.shouldFeelSync(day: "2026-12-14", defaults: d))
        PromptSyncFeedS118.markSyncFelt(day: "2026-12-14", defaults: d)
        #expect(!PromptSyncFeedS118.shouldFeelSync(day: "2026-12-14", defaults: d))
        #expect(PromptSyncFeedS118.shouldFeelSync(day: "2026-12-15", defaults: d))
        #expect(LTHaptics.kind(for: .sync) == .sync)
        #expect(Haptics.Tuning.beats(.sync).count == 5)
    }

    @Test("ことば:お題 ・ Sync の 文 ・ 朝 9:00 の 通知に その 日の お題")
    func copy() {
        #expect(LTCopy.s118PromptChip == (LTLang.isEnglish ? "Shoot the prompt" : "お題で撮る"))
        #expect(LTCopy.s118SyncLine(name: "れな").contains("れな"))
        let body = NotifScheduleV170.morningBody(prompt: "いまの手元")
        #expect(body.contains("いまの手元"))
        for (k, v) in LTCopy.table where k.hasPrefix("s118_") { #expect(!v.contains("Same Minute") && !v.contains("Late") && !v.contains("10分"), "\(k)") }
    }
}
