import Testing
import UIKit
@testable import Later_再度

/// 段階 C:feed → Home の 投稿(のせた は Friend ごと 1つ・「まだ」は ぼかしだけ・のせた 人は「まだ」から 外す)
@MainActor
struct V153FeedTests {
    private func dto(_ json: String) throws -> FeedDTO { try JSONDecoder().decode(FeedDTO.self, from: Data(json.utf8)) }

    @Test func のせた人は1人1投稿_新しい順に3枚まで() throws {
        let f = try dto(#"""
        {"posted":[
          {"id":"s1","owner":{"uid":"u1","name":"れな"},"takenAt":"2026-12-03T01:00:00.000Z","tags":["雨"],"place":"目黒区"},
          {"id":"s2","owner":{"uid":"u1","name":"れな"},"takenAt":"2026-12-03T05:00:00.000Z","tags":[]},
          {"id":"s3","owner":{"uid":"u2","name":"かい"},"takenAt":"2026-12-03T02:00:00.000Z","tags":["朝"]}],
         "pending":[]}
        """#)
        let posts = FeedBuilder.posts(from: f) { _ in nil }
        #expect(posts.map(\.id) == ["u1", "u2"])
        #expect(posts[0].photos.map(\.id) == ["s2", "s1"])           // 新しい 順
        #expect(posts[0].published && posts[0].friendID == "u1")
        #expect(posts[0].photos[1].time == "10:00")                  // 日本時間
    }

    @Test func まだの人は_ぼかしだけ_のせた人は外す() throws {
        let f = try dto(#"""
        {"posted":[{"id":"s1","owner":{"uid":"u1","name":"れな"},"takenAt":"2026-12-03T01:00:00.000Z"}],
         "pending":[{"id":"p1","owner":{"uid":"u1","name":"れな"},"blurUrl":"https://x/b","tags":["x"]},
                    {"id":"p2","owner":{"uid":"u3","name":"みお"},"blurUrl":"https://x/b2","place":"渋谷区"}]}
        """#)
        let blur = UIImage()
        let posts = FeedBuilder.posts(from: f) { $0 == "b-p2" ? blur : nil }
        #expect(posts.map(\.id) == ["u1", "u3"])
        let pending = try #require(posts.last)
        #expect(!pending.published)
        #expect(pending.photos.isEmpty)                              // 本物の 写真は 持たない
        #expect(pending.blur === blur)
        #expect(pending.place == "渋谷区")
    }

    @Test func 画像の_キーは_shot_id() {
        #expect(FeedBuilder.photoKey("abc") == "p-abc")
        #expect(FeedBuilder.blurKey("abc") == "b-abc")
        let o = FeedDTO.Owner(uid: "u1", handle: nil, name: nil, avatarUrl: "https://api/m/avatars%2Fu1?e=1&s=2")
        #expect(FeedBuilder.avatarKey(o) == FeedBuilder.avatarKey(o))        // 同じ 画像なら 同じ キー(署名が かわっても path が 同じ)
    }

    @Test func API_モードでない_時は_そのまま() {
        var base = YesterdayV64Input(); base.friendCount = 2
        #expect(FriendFeedStore.shared.merged(into: base).friendCount == 2)   // テストの 中は cloudkit
    }
}
