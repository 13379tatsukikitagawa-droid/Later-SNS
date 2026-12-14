import Testing
import UIKit
@testable import Later_再度

// 段階34:友だちの 写真の 通しテスト(アプリ側)。
// `lattag-server/test/e2e-photo-sharing.test.ts` が ローカルの 本物の Worker から 取った 返事(`LaterTests/Fixtures/e2e/e2e_*.json`)を、
// アプリが 実際に 使う 型(FeedDTO ・ FeedBuilder ・ RevealOpenDTO ・ ShotsMineDTO ・ ShotCreateReplyDTO ・ LattagFriends.User)で 読む。
// サーバーと アプリの 形が ずれたら ここが 落ちる(サーバーを 変えたら `npm test` で JSON を 書き出しなおす)。
// 物語:A が きのうの 20:00 に 撮る → B が 友だちに なる → ぼかし だけ → B が 撮って ひらく → A が のせる → B に 届く → 外す / ブロック → 7日で 消える

private enum E2EFixture {
    static let a = "sim_e2e_a"
    /// 書き出しで ならした ID(サーバーの 返事に 出て きた 順)
    static let aShot = "00000000-0000-4000-8000-000000000001"
    static let bShot = "00000000-0000-4000-8000-000000000002"

    /// テストの バンドル(LaterTests は フォルダ ごと 同期)→ ソースの 場所 の 順に さがす
    static func data(_ name: String) throws -> Data {
        let file = "e2e_\(name)"
        let b = Bundle(for: BundleToken.self)
        if let u = b.url(forResource: file, withExtension: "json") ?? b.url(forResource: file, withExtension: "json", subdirectory: "Fixtures/e2e") {
            return try Data(contentsOf: u)
        }
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/e2e/\(file).json")
        return try Data(contentsOf: src)
    }
    static func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T { try JSONDecoder().decode(T.self, from: data(name)) }
    private final class BundleToken {}
}

@MainActor
struct StageE2EFeedContractTests {
    private func feed(_ name: String) throws -> FeedDTO { try E2EFixture.decode(FeedDTO.self, name) }
    private func posts(_ name: String) throws -> [YesterdayV64Input.Post] { FeedBuilder.posts(from: try feed(name)) { _ in nil } }

    @Test("撮る:POST /v1/shots の 返事を アプリの 型で 読める(前の 送り方 ・ 裏の 送り方 共通)")
    func shotCreateReply() throws {
        let r = try E2EFixture.decode(ShotCreateReplyDTO.self, "shot_create")
        #expect(r.shot_id == E2EFixture.aShot)
    }

    @Test("8:30(消灯):lights_off だけ ・ 投稿は 0")
    func lightsOff() throws {
        let f = try feed("feed_lights_off")
        #expect(f.lights_off == true)
        #expect(f.posted == nil && f.pending == nil)
        #expect(try posts("feed_lights_off").isEmpty)
    }

    @Test("友だちに なる 前:A は どこにも 出ない")
    func notFriendYet() throws {
        let f = try feed("feed_not_friend")
        #expect(f.lights_off == nil)
        #expect(f.posted?.isEmpty == true && f.pending?.isEmpty == true)
        #expect(try posts("feed_not_friend").isEmpty)
        #expect(!String(decoding: try E2EFixture.data("feed_not_friend"), as: UTF8.self).contains(E2EFixture.a))
    }

    @Test("友だち ・ A が まだ のせて いない:ぼかしの 行 1つ ・ 写真なし ・ 作者は A")
    func pendingIsBlurOnly() throws {
        let f = try feed("feed_pending")
        let p = try #require(f.pending?.first)
        #expect(p.id == E2EFixture.aShot)
        #expect(p.blurUrl.flatMap(URL.init(string:)) != nil)
        let list = try posts("feed_pending")
        #expect(list.count == 1)
        let post = try #require(list.first)
        #expect(post.id == E2EFixture.a && post.friendID == E2EFixture.a)
        #expect(post.name == "あおい")
        #expect(!post.published)
        #expect(post.photos.isEmpty, "ぼかしの 間は 本物の 写真を 持たない")
        #expect(post.place == "目黒区")
        #expect(f.posted?.isEmpty == true)
        // 「まだ」の 1件に 出るのは ぼかし ・ 場所 ・ 作者 + 段階86 の 時刻 ・ タグ ・ 曲(フルの URL は ない)
        let raw = try #require(try JSONSerialization.jsonObject(with: E2EFixture.data("feed_pending")) as? [String: Any])
        let row = try #require((raw["pending"] as? [[String: Any]])?.first)
        // 段階41:動画の ▶ の ため kind ・ durationMs も 来る(videoUrl は ぼかしの 間 いつも null)
        #expect(Set(row.keys) == ["id", "owner", "blurUrl", "place", "kind", "durationMs", "videoUrl", "takenAt", "tags", "song", "firstTake"])     // S118M:その 日の 1枚目 だけ firstTake
        #expect(row["firstTake"] as? Bool == true)
        #expect(row["url"] == nil)
        #expect(post.locked.first?.tags == ["夕焼け"])
        #expect(row["kind"] as? String == "photo")
        #expect(row["videoUrl"] is NSNull)
    }

    @Test("A が のせた あと:B の Home に A の 投稿 1つ ・ 写真 1枚 ・ ひらいた ・ 時刻は 日本時間 20:00")
    func postedReachesFriend() throws {
        let f = try feed("feed_posted")
        let s = try #require(f.posted?.first)
        #expect(s.url.flatMap(URL.init(string:)) != nil)
        #expect(f.pending?.isEmpty == true, "のせた 人は「まだ」から 外れる")
        let list = try posts("feed_posted")
        #expect(list.count == 1)
        let post = try #require(list.first)
        #expect(post.id == E2EFixture.a && post.published)
        #expect(post.photos.count == 1)
        let photo = try #require(post.photos.first)
        #expect(photo.id == E2EFixture.aShot)
        #expect(photo.opened)
        #expect(photo.time == "20:00")
        #expect(photo.tag == "夕焼け")
        #expect(photo.imageKey == FeedBuilder.photoKey(E2EFixture.aShot))
        #expect(post.place == "目黒区")
    }

    @Test("外した ・ ブロックした ・ 7日で 消えた あと:投稿は 0")
    func goneAfterUnfriendBlockAndCron() throws {
        for name in ["feed_unfriended", "feed_blocked", "feed_after_cron"] {
            let f = try feed(name)
            #expect(f.lights_off == nil, "\(name)")
            #expect(f.posted?.isEmpty == true && f.pending?.isEmpty == true, "\(name)")
            #expect(try posts(name).isEmpty, "\(name)")
        }
    }

    @Test("ひらく:B が まだ 撮って いない 時は opened = null(アプリは .nothing)")
    func openNothing() throws {
        let r = try E2EFixture.decode(RevealOpenDTO.self, "shots_open_nothing")
        #expect(r.opened == nil)
    }

    @Test("ひらく:B が 撮った あと ひらいた 1枚を アプリの Opened に 直せる(日付 ・ URL ・ タグ)")
    func openOpened() throws {
        let r = try E2EFixture.decode(RevealOpenDTO.self, "shots_open_opened")
        let s = try #require(r.opened)
        #expect(s.id == E2EFixture.bShot)
        let o = LattagReveal.opened(from: s, captureMs: nil)
        #expect(o.serverID == E2EFixture.bShot)
        let taken = try #require(o.takenAt, "サーバーの 日付の 形が アプリで 読めない")
        #expect(LattagOpenState.day(of: taken) == "2026-12-01")
        #expect(o.imageURL != nil)
        #expect(o.tags == ["夜"])
        #expect(o.place == "目黒区")
    }

    @Test("自分の 一覧:sealed の 間は URL なし ・ ひらいた あとは URL あり")
    func mine() throws {
        let sealed = try E2EFixture.decode(ShotsMineDTO.self, "shots_mine_sealed")
        #expect(sealed.shots.map(\.id) == [E2EFixture.aShot])
        #expect(sealed.shots.first?.url == nil)
        let opened = try E2EFixture.decode(ShotsMineDTO.self, "shots_mine_opened")
        #expect(opened.shots.map(\.id) == [E2EFixture.bShot])
        #expect(opened.shots.first?.url.flatMap(URL.init(string:)) != nil)
    }

    @Test("送る 画像:通しテストと 同じ カメラの 写真(EXIF つき)を アプリが 直すと、サーバーの 受け入れ(JPEG ・ EXIF なし ・ 大きさ)を みたす")
    func preparedImagesPassServerRules() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let server = root.appendingPathComponent("lattag-server")
        guard let raw = try? Data(contentsOf: server.appendingPathComponent("test/fixtures/e2e_full.jpg")),
              let shots = try? String(contentsOf: server.appendingPathComponent("src/routes/shots.ts"), encoding: .utf8) else { return }   // ソースが 手元に ある 時だけ
        #expect(ShotImagePrep.hasExif(raw), "前提:カメラの 出力には EXIF が ある")
        // サーバーの 上限(shots.ts の upload:full / blur の バイト数)を ソースから 読む
        let re = try NSRegularExpression(pattern: #"which === "full" \? ([0-9_]+) : ([0-9_]+)"#)
        let m = try #require(re.firstMatch(in: shots, range: NSRange(shots.startIndex..., in: shots)), "shots.ts の 大きさの 上限が 見つからない")
        let num = { (i: Int) -> Int? in Range(m.range(at: i), in: shots).flatMap { Int(shots[$0].replacingOccurrences(of: "_", with: "")) } }
        let fullMax = try #require(num(1)), blurMax = try #require(num(2))
        let full = try #require(ShotImagePrep.fullJPEG(from: raw)), blur = try #require(ShotImagePrep.blurJPEG(from: raw))
        for (d, limit) in [(full, fullMax), (blur, blurMax)] {
            #expect(d.prefix(2) == Data([0xff, 0xd8]))
            #expect(!ShotImagePrep.hasExif(d), "EXIF が のこると サーバーが exif_not_allowed で 断る")
            #expect(d.count <= limit)
        }
    }

    @Test("友だちの 一覧:LattagFriends.User で 読める(タグは {t} の 形)")
    func friends() throws {
        struct R: Decodable { let friends: [LattagFriends.User] }
        let r = try E2EFixture.decode(R.self, "friends")
        #expect(r.friends.map(\.uid) == [E2EFixture.a])
        #expect(r.friends.first?.name == "あおい")
        #expect(r.friends.first?.tagNames == ["散歩"])
    }
}
