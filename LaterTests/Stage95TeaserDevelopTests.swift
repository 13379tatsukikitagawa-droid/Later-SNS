import Testing
import SwiftUI
@testable import Later_再度

// 段階95:現像中の 濃さ(進み → 不透明度)・ 予告の 丸の 並び ・ フィードの 予告 ・ 自分の 予告の 片づけ

@MainActor
struct Stage95TeaserDevelopTests {
    private let shot = Date(timeIntervalSince1970: 1_765_000_000)

    @Test func progressFollowsTheClockToNextNine() {
        let opens = shot.addingTimeInterval(23 * 3600 + 22 * 60)              // 9:38 → あしたの 9:00
        #expect(DevelopProgressV175.progress(shotAt: shot, opensAt: opens, now: shot) == 0)
        let p = DevelopProgressV175.progress(shotAt: shot, opensAt: opens, now: shot.addingTimeInterval(10 * 3600 + 43 * 60))   // 20:21
        #expect(abs(p - 0.459) < 0.01)
        #expect(DevelopProgressV175.progress(shotAt: shot, opensAt: opens, now: shot.addingTimeInterval(-60)) == 0)
        #expect(DevelopProgressV175.progress(shotAt: shot, opensAt: opens, now: opens.addingTimeInterval(60)) == 1)
        #expect(DevelopProgressV175.progress(shotAt: shot, opensAt: shot, now: shot) == 1)
    }

    @Test func opacityGrowsWithProgressAndStaysBelowSharp() {
        let o10 = DevelopProgressV175.opacity(progress: 0.1), o40 = DevelopProgressV175.opacity(progress: 0.4), o90 = DevelopProgressV175.opacity(progress: 0.9)
        #expect(o10 < o40 && o40 < o90)                                             // 時間で 濃くなる
        #expect(o40 > 0.4)                                                            // 40% で はっきり 色が ある(前は 1〜3%)
        #expect(DevelopProgressV175.opacity(progress: 1) <= DevelopProgressV175.maxOpacity + 1e-9)
        #expect(DevelopProgressV175.maxOpacity <= 0.85)                             // 9:00 まえは 自分にも はっきり 見せない
        #expect(DevelopProgressV175.opacity(progress: 0) == DevelopProgressV175.minOpacity)
        #expect(DevelopProgressV175.opacity(progress: -1) == DevelopProgressV175.minOpacity)
        #expect(DevelopProgressV175.opacity(progress: 2) == DevelopProgressV175.opacity(progress: 1))
        var last = -1.0
        for i in 0...100 { let o = DevelopProgressV175.opacity(progress: Double(i) / 100); #expect(o >= last); last = o }
    }

    @Test func developedImageIsTinyAndDarkerThanVeil() throws {
        let grid = LatentGrid(rgb: Array(repeating: [0.2, 0.25, 0.4], count: 48).flatMap { $0 })
        let img = try #require(grid.developedImage())
        #expect(img.width == 60 && img.height == 80)                                // 6×8 を のばした だけ(形は 出ない)
        let c = Develop.develop(SIMD3(0.2, 0.25, 0.4), t: 1)
        #expect((c.x + c.y + c.z) < (Develop.veil.x + Develop.veil.y + Develop.veil.z) - 0.5)   // 膜より ずっと 濃い
    }

    private func teaser(_ owner: String, opens: Date) -> TeaserV175 {
        TeaserV175(id: "t-\(owner)", ownerID: owner, name: owner, avatar: nil, kind: .sealed, takenAt: shot, opensAt: opens)
    }

    @Test func storyRowPutsMineFirstAndAttachesFriendsTeasers() {
        let now = shot.addingTimeInterval(3600), opens = shot.addingTimeInterval(20 * 3600)
        var posted = YesterdayV64Input.Post(id: "rena", name: "れな", photos: [.init(id: "r1", image: nil, time: "")], friendID: "rena")
        posted.published = true
        let pending = YesterdayV64Input.Post(id: "hina", name: "ひなた", published: false, friendID: "hina")
        let mine = TeaserV175(id: "me", ownerID: "", name: "自分", avatar: nil, kind: .guess, takenAt: shot, opensAt: opens)
        let out = TeaserRulesV175.storyPeople(posts: [posted, pending], teasers: [teaser("rena", opens: opens), teaser("yoko", opens: opens), teaser("old", opens: now.addingTimeInterval(-1))],
                                              mine: mine, now: now)
        #expect(out.map(\.friendID) == ["", "rena", "yoko", "hina"])               // 自分 → のせた 人 → 予告 だけ → まだ(切れた 予告は 出さない)
        #expect(out[0].teaser?.isMine == true && out[0].teaserOnly)
        #expect(out[1].teaser?.ownerID == "rena" && !out[1].teaserOnly)            // 丸は 1人 1つ(最後の 1枚に 予告)
        #expect(out[2].teaserOnly && out[2].photos.isEmpty)
        #expect(out[3].teaser == nil)
        // 9:00 を すぎたら 自分の 予告も 消える
        #expect(TeaserRulesV175.storyPeople(posts: [], teasers: [], mine: mine, now: opens.addingTimeInterval(1)).isEmpty)
    }

    @Test func feedTeasersDecodeWithoutRealPhoto() throws {
        let json = """
        {"posted":[],"pending":[],"teasers":[{"id":"s1","owner":{"uid":"u1","handle":"yoko","name":"ようこ","avatarUrl":null},"kind":"guess",
          "takenAt":"2026-12-10T02:38:00.000Z","opensAt":"2026-12-11T00:00:00.000Z","blurUrl":"https://x/m/abc","tags":["カフェ"],"place":"吉祥寺"}],
         "myTeaser":{"shotId":"s0","clientShotId":"ls-1","kind":"sealed","opensAt":"2026-12-11T00:00:00.000Z"}}
        """
        let f = try JSONDecoder().decode(FeedDTO.self, from: Data(json.utf8))
        let t = try #require(FeedBuilder.teasers(from: f, image: { _ in nil }).first)
        #expect(t.ownerID == "u1" && t.name == "ようこ" && t.kind == .guess && t.tags == ["カフェ"] && t.place == "吉祥寺")
        #expect(t.opensAt.timeIntervalSince(t.takenAt) == 21 * 3600 + 22 * 60)
        #expect(f.myTeaser?.shotId == "s0")
        // 古い 返事(キー なし)でも 読める
        let old = try JSONDecoder().decode(FeedDTO.self, from: Data(#"{"posted":[],"pending":[]}"#.utf8))
        #expect(old.teasers == nil && old.myTeaser == nil)
    }

    @Test func reconcileDropsMineOnlyWhenServerLacksItAndItIsOlder() {
        let store = TeaserPostStoreV175.shared
        let saved = store.mine
        defer { store.set(saved) }
        let m = MyTeaserV175(clientShotID: "ls-1", latentKey: "k", kind: 0, shotAt: shot, opensAt: Date().addingTimeInterval(3600), tags: [], place: nil, postedAt: Date())
        store.set(m)
        store.reconcile(serverHas: false, serverKind: nil, fetchStartedAt: m.postedAt.addingTimeInterval(-5))   // 読みはじめた あとに のせた
        #expect(store.mine != nil)
        store.reconcile(serverHas: true, serverKind: "guess", fetchStartedAt: m.postedAt.addingTimeInterval(5))
        #expect(store.mine?.kind == TeaserKindV152.guess.rawValue)
        #expect(store.isPosted(clientShotID: "ls-1", kind: .guess))
        store.reconcile(serverHas: false, serverKind: nil, fetchStartedAt: m.postedAt.addingTimeInterval(5))
        #expect(store.mine == nil)
    }
}
