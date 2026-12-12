import Foundation
import Testing
import UIKit
@testable import Later_再度

/// 段階98:撮る 時の ひとこと(1行 ・ 140字)。撮る 画面で 書く → 撮った 瞬間に その 1枚に 結びつけて 空に → 列で サーバーへ →
/// フィードの のせた 投稿 ・ まだの カードで 写真の 上に(1枚ごと ・ めくると かわる)
@MainActor
struct Stage98CaptionTests {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private func dto(_ json: String) throws -> FeedDTO { try JSONDecoder().decode(FeedDTO.self, from: Data(json.utf8)) }
    private func defaults() -> UserDefaults {
        let name = "stage98-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test("きまり:制御文字を けす ・ 改行は 空白 ・ 前後の 空白を けす ・ 140字(コードポイント)・ 空は nil(サーバーと 同じ)")
    func rules() {
        #expect(CaptionRulesS98.clean("  夕焼け\u{7} きれい\n\nだった  ") == "夕焼け きれい だった")
        #expect(CaptionRulesS98.clean(" \n\t ") == nil)
        #expect(CaptionRulesS98.clean(nil) == nil)
        #expect(CaptionRulesS98.clean(String(repeating: "あ", count: 200)) == String(repeating: "あ", count: 140))
        let emoji = CaptionRulesS98.clean(String(repeating: "😀", count: 150))!
        #expect(CaptionRulesS98.length(emoji) == 140)
        // 家族の 絵文字(7コードポイント)は 途中で 切らない
        let fam = "👨‍👩‍👧‍👦"
        let cut = CaptionRulesS98.clean(String(repeating: "あ", count: 136) + fam)!
        #expect(cut == String(repeating: "あ", count: 136))
        #expect(CaptionRulesS98.length(String(repeating: "あ", count: 133) + fam) == 140)
    }

    @Test("下書き:撮った 瞬間に その 1枚に 結びつけ、下書きは 空に(次の 1枚は 空から)")
    func draftStamp() {
        let d = defaults()
        CaptionDraftS98.save("  帰り道の 空 ", defaults: d)
        #expect(CaptionDraftS98.load(defaults: d) == "帰り道の 空")
        CaptionDraftS98.stamp(clientID: "ls-1", caption: CaptionDraftS98.load(defaults: d), defaults: d)
        CaptionDraftS98.clear(defaults: d)
        #expect(CaptionDraftS98.load(defaults: d) == nil)
        #expect(CaptionDraftS98.caption(clientID: "ls-1", defaults: d) == "帰り道の 空")
        #expect(CaptionDraftS98.caption(clientID: "ls-2", defaults: d) == nil)      // 書いて いない 1枚は 無し(下書きに もどらない)
        CaptionDraftS98.save("   ", defaults: d)
        #expect(CaptionDraftS98.load(defaults: d) == nil)
        for i in 0..<30 { CaptionDraftS98.stamp(clientID: "ls-\(1000 + i)", caption: "x\(i)", defaults: d) }
        #expect(CaptionDraftS98.caption(clientID: "ls-1029", defaults: d) == "x29")
        #expect(CaptionDraftS98.caption(clientID: "ls-1000", defaults: d) == nil)  // 新しい 20件 まで
    }

    @Test("列の 本文:ひとことが ある 時 だけ caption を 送る(140字に 切る ・ 前の 版の 列は 送らない)")
    func createBody() throws {
        var q = QueuedShot(clientID: "ls-1", captureMs: 0, tags: ["空"], place: nil, song: nil)
        #expect(q.createBody["caption"] == nil)
        q.caption = "  夕焼け\nきれい "
        #expect(q.createBody["caption"] as? String == "夕焼け きれい")
        q.caption = String(repeating: "い", count: 160)
        #expect((q.createBody["caption"] as? String)?.count == 140)
        // 前の 版の 列(caption の キーが 無い JSON)も 読める
        let old = #"{"clientID":"ls-2","captureMs":0,"tags":[],"fullDone":false,"blurDone":false,"attempts":0}"#
        let decoded = try JSONDecoder().decode(QueuedShot.self, from: Data(old.utf8))
        #expect(decoded.caption == nil && decoded.createBody["caption"] == nil)
    }

    @Test("フィード:のせた 1枚 ・ まだの 1枚 ・ フォロー中の 1枚に ひとこと(無い 1枚は nil ・ 古い サーバーも 読める)")
    func feed() throws {
        let f = try dto(#"""
        {"posted":[
          {"id":"s1","owner":{"uid":"a","name":"あや"},"url":"https://x/1","takenAt":"2026-12-09T11:00:00.000Z","postedAt":null,"tags":["空"],"place":"目黒区","caption":"夕焼けがきれいだった"},
          {"id":"s2","owner":{"uid":"a","name":"あや"},"url":"https://x/2","takenAt":"2026-12-09T03:00:00.000Z","postedAt":null,"tags":[],"place":null}],
         "pending":[
          {"id":"p1","owner":{"uid":"b","name":"けん"},"blurUrl":null,"place":null,"takenAt":"2026-12-09T12:00:00.000Z","tags":["夜"],"caption":"  ねむい\nけど "}],
         "followed":[
          {"id":"f1","owner":{"uid":"c","name":"Cafe"},"url":"https://x/3","takenAt":"2026-12-09T05:00:00.000Z","postedAt":null,"tags":[],"place":null,"caption":"新作"}]}
        """#)
        let posts = FeedBuilder.posts(from: f) { _ in nil }
        let aya = try #require(posts.first { $0.id == "a" })
        #expect(aya.photos.map(\.caption) == ["夕焼けがきれいだった", nil])
        #expect(aya.caption == nil)                                                  // 投稿の ことばは 使わない(1枚ごと)
        #expect(FeedCaptionV97.text(aya.photos[0], post: aya) == "夕焼けがきれいだった")
        #expect(FeedCaptionV97.text(aya.photos[1], post: aya) == nil)                // めくると かわる(無い 1枚は 出さない)
        let ken = try #require(posts.first { $0.id == "b" })
        #expect(ken.locked.first?.caption == "ねむい けど")                           // 1行に そろえる
        #expect(LockedPostV86.spokenValue(ken.locked.first, post: ken).contains("ねむい けど"))
        let followed = FeedBuilder.followedPosts(from: f) { _ in nil }
        #expect(followed.first?.photos.first?.caption == "新作")
    }

    @Test("撮る 画面:右上に ひとことの 丸(曲 ・ 場所と 同じ 部品)・ シートは 中身の 高さ ・ 撮ったら 空に")
    func screenSource() throws {
        let tag = try String(contentsOf: root.appendingPathComponent("Camera/Views/TagScreenV134.swift"), encoding: .utf8)
        #expect(tag.contains(#"TagAttachButtonS64(systemImage: "text.quote""#))
        #expect(tag.contains(#".accessibilityIdentifier("tag.caption")"#))
        #expect(tag.contains("CaptionSheetS98(current: caption)"))
        #expect(tag.contains(".sheetFitsContent(extra: SheetFitsContent.floatingBottomInset, allowsLarge: false"))
        let pick = try String(contentsOf: root.appendingPathComponent("Camera/Services/MusicPick.swift"), encoding: .utf8)
        #expect(pick.contains("CaptionDraftS98.stamp(clientID: QueuedShot.clientID(for: captureDate)"))
        #expect(pick.contains("CaptionDraftS98.clear()"))
        let save = try String(contentsOf: root.appendingPathComponent("Camera/Services/DailyExposure.swift"), encoding: .utf8)
        #expect(save.contains("photo.caption = caption"))
        let sync = try String(contentsOf: root.appendingPathComponent("CloudKit/LattagShotSync.swift"), encoding: .utf8)
        #expect(sync.contains("item.caption = CaptionDraftS98.caption(clientID: id)"))
    }
}
