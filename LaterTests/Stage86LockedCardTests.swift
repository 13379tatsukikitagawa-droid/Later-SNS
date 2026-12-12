import Foundation
import Testing
import UIKit
@testable import Later_再度

/// 段階86:まだ ひらいて いない 友だちの 1枚は BeReal の ように 写真だけ かくした カード。
/// 時刻 ・ タグ ・ 場所 ・ 曲は 見せる ・ 写真は サーバーの 32px の ぼかし だけ(無ければ 色の グラデーション)
@MainActor
struct Stage86LockedCardTests {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private func dto(_ json: String) throws -> FeedDTO { try JSONDecoder().decode(FeedDTO.self, from: Data(json.utf8)) }

    @Test("まだの 1枚:時刻 ・ タグ ・ 場所 ・ 曲 を 持つ ・ 新しい 順 ・ 写真は ぼかしの 絵 だけ")
    func lockedPhotos() throws {
        let f = try dto(#"""
        {"posted":[],
         "pending":[
          {"id":"p1","owner":{"uid":"u1","name":"ようこ"},"blurUrl":"https://x/b1","place":"目黒区","takenAt":"2026-12-03T01:00:00.000Z","tags":["朝","駅"],"song":null},
          {"id":"p2","owner":{"uid":"u1","name":"ようこ"},"blurUrl":null,"place":null,"takenAt":"2026-12-03T12:30:00.000Z","tags":["夜のさんぽ"],"song":{"id":"9","title":"Lemon","artist":"米津玄師"}}]}
        """#)
        let blur = UIImage()
        let posts = FeedBuilder.posts(from: f) { $0 == "b-p1" ? blur : nil }
        #expect(posts.count == 1)
        let p = try #require(posts.first)
        #expect(!p.published && p.photos.isEmpty)                     // のせた 写真は 無い(本物の 写真は 持たない)
        #expect(p.locked.map(\.id) == ["p2", "p1"])                    // 新しい 順
        let night = p.locked[0], morning = p.locked[1]
        #expect(!night.opened && night.image == nil)                   // ぼかしが 無い → 色の グラデーション
        #expect(night.tags == ["夜のさんぽ"] && night.tag == "夜のさんぽ")
        #expect(night.music?.title == "Lemon" && night.music?.artist == "米津玄師")
        #expect(night.time == "21:30")                                 // 日本時間
        #expect(morning.image === blur && morning.place == "目黒区" && morning.music == nil)
        #expect(morning.imageKey == nil)                               // 本物の 写真の キーを 持たない
        let c = try #require(morning.captured)
        #expect(LockedPostV86.shotLine(morning, postPlace: "") == "目黒区 • \(LTCopy.clock(c))に撮った")     // 段階97:BeReal の 順(場所 • 時刻)
    }

    @Test("古い サーバー(時刻 ・ タグ ・ 曲 なし)でも カードに なる ・ 3枚まで")
    func oldServer() throws {
        let items = (1...4).map { #"{"id":"p\#($0)","owner":{"uid":"u1","name":"ようこ"},"blurUrl":"https://x/b","place":"渋谷区"}"# }.joined(separator: ",")
        let f = try dto(#"{"posted":[],"pending":[\#(items)]}"#)
        let p = try #require(FeedBuilder.posts(from: f) { _ in nil }.first)
        #expect(p.locked.count == 3)
        #expect(p.locked.allSatisfy { $0.tags.isEmpty && $0.music == nil && $0.captured == nil && !$0.opened })
        #expect(LockedPostV86.shotLine(p.locked[0], postPlace: p.place) == "渋谷区")
    }

    @Test("のせた 人は まだの カードに 出ない")
    func postedWins() throws {
        let f = try dto(#"""
        {"posted":[{"id":"s1","owner":{"uid":"u1","name":"れな"},"takenAt":"2026-12-03T01:00:00.000Z"}],
         "pending":[{"id":"p1","owner":{"uid":"u1","name":"れな"},"blurUrl":"https://x/b","tags":["x"]}]}
        """#)
        let posts = FeedBuilder.posts(from: f) { _ in nil }
        #expect(posts.count == 1 && posts[0].published && posts[0].locked.isEmpty)
    }

    @Test("サーバーの 本物の 返事(e2e_feed_pending)を 読むと タグ ・ 時刻が 入る")
    func e2eFixture() throws {
        let data = try Data(contentsOf: root.appendingPathComponent("LaterTests/Fixtures/e2e/e2e_feed_pending.json"))
        let f = try JSONDecoder().decode(FeedDTO.self, from: data)
        let p = try #require(FeedBuilder.posts(from: f) { _ in nil }.first)
        let photo = try #require(p.locked.first)
        #expect(photo.tags == ["夕焼け"])
        #expect(photo.captured != nil)
        #expect(f.pending?.first?.blurUrl != nil)
    }

    @Test("読み上げ:名前 + まだひらいていない ・ 値に 時刻 ・ タグ ・ 曲 ・ ひらく 条件")
    func spoken() {
        var post = YesterdayV64Input.Post(id: "u1", name: "ようこ", published: false, friendID: "u1")
        var ph = YesterdayV64Input.Photo(id: "p", image: nil, time: "", tag: "朝", music: MusicPick(title: "Lemon", artist: "米津玄師", artworkURL: nil, link: nil, service: .apple, songID: nil), opened: false, place: "目黒区")
        ph.tags = ["朝"]
        post.locked = [ph]
        #expect(LTCopy.s86LockedA11y(name: "ようこ") == "ようこの投稿。まだひらいていない")
        #expect(LockedPostV86.spokenValue(ph, post: post) == "目黒区。#朝。Lemon — 米津玄師。ようこが撮るとひらく")
        #expect(LTCopy.s86LockedToast(name: "ようこ") == "ようこが今日撮って、投稿するとひらく")
    }

    @Test("ぼかしの 絵は 1回 だけ 作る(同じ id は キャッシュ)")
    func plateCached() {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 32)).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 24, height: 32)) }
        let a = LockedPostV86.plate(id: "s86-cache", img), b = LockedPostV86.plate(id: "s86-cache", img)
        #expect(a === b)
    }

    @Test("アップロードの ぼかしは 24×32(サーバーの 32px の 上限 以内)")
    func uploadBlurIsTiny() {
        #expect(max(ShotImagePrep.blurSize.w, ShotImagePrep.blurSize.h) <= 32)
    }

    @Test("Home は まだの 人を 顔の 列 では なく カードで 出す(9:00 まえは サーバーが 何も 返さない)")
    func homeUsesCards() throws {
        let src = try String(contentsOf: root.appendingPathComponent("Today/V134/HomeV134View.swift"), encoding: .utf8)
        #expect(src.contains("LockedPostV86("))
        #expect(!src.contains("pendingFace("))
    }
}
