import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階92:みんなの 投稿(上に 引っぱる 一覧)・ プロフィールの［メッセージ］・ 今日の 写真の カード(友だち ・ 自分)。

@MainActor
struct Stage92GridProfileTests {
    private typealias Post = YesterdayV64Input.Post
    private typealias Photo = YesterdayV64Input.Photo
    private func opened(_ id: String, _ name: String, n: Int = 1) -> Post {
        Post(id: id, name: name, photos: (0..<n).map { Photo(id: "\(id)-\($0)", image: nil, time: "21:04", tag: nil, opened: true, imageKey: "p-\(id)-\($0)") }, published: true, friendID: id)
    }
    private func locked(_ id: String, _ name: String) -> Post {
        var p = Post(id: id, name: name, published: false, friendID: id)
        p.locked = [Photo(id: "\(id)-l", image: nil, time: "12:41", tag: "ひる", opened: false)]
        return p
    }

    // MARK: 一覧

    @Test("引っぱり:80pt で こえる ・ 上の 余白の 内側(正の 位置)は 0 ・ 夜と 0人は 出さない")
    func pullRules() {
        #expect(FeedGridRulesS92.threshold == 80)
        #expect(FeedGridRulesS92.pull(offsetY: 120) == 0)
        #expect(FeedGridRulesS92.pull(offsetY: -79.6) == 80 && FeedGridRulesS92.armed(80) && !FeedGridRulesS92.armed(79))
        #expect(FeedGridRulesS92.progress(40) == 0.5 && FeedGridRulesS92.progress(200) == 1)
        #expect(FeedGridRulesS92.hintOpacity(10) == 0 && FeedGridRulesS92.hintOpacity(80) == 1)
        #expect(FeedGridRulesS92.enabled(night: false, noFriends: false))
        #expect(!FeedGridRulesS92.enabled(night: true, noFriends: false) && !FeedGridRulesS92.enabled(night: false, noFriends: true))
    }

    @Test("はなした 時に こえて いたら 1回 だけ ひらく(夜 ・ 0人の 時は 書かない)")
    func pullRelease() {
        let p = FeedPullS92()
        p.update(90, enabled: false)
        #expect(p.distance == 0 && !p.release())
        p.update(90, enabled: true)
        #expect(p.armed && p.release() && !p.release())
        p.update(30, enabled: true)
        #expect(!p.release())
    }

    @Test("まだの 人の マスは 本物の 写真を 読まない(小さな ぼかし だけ)・ ひらいて いない のせた 1枚も ぼかし")
    func lockedNeverRealPhoto() {
        #expect(FeedGridRulesS92.isLocked(locked("a", "あき")))
        #expect(!FeedGridRulesS92.isLocked(opened("b", "ベン")))
        var half = opened("c", "ちか"); half.photos[0].opened = false
        if case .locked(let img, _) = FeedGridRulesS92.media(half) { #expect(img == nil) } else { Issue.record("ひらいて いない 1枚が 写真に なった") }
        #expect(FeedGridRulesS92.shots(opened("d", "だい", n: 3)) == 3)
    }

    @Test("さがす:名前 か @ID(@ と 大文字は 気に しない)・ 空なら 全部")
    func search() {
        let posts = [opened("u1", "Aki"), opened("u2", "ベン"), locked("u3", "ちか")]
        let handles = ["u2": "ben_88"]
        #expect(FeedGridRulesS92.filter(posts, query: "", handle: { handles[$0] }).count == 3)
        #expect(FeedGridRulesS92.filter(posts, query: "aki", handle: { handles[$0] }).map(\.id) == ["u1"])
        #expect(FeedGridRulesS92.filter(posts, query: "@BEN", handle: { handles[$0] }).map(\.id) == ["u2"])
        #expect(FeedGridRulesS92.filter(posts, query: "zzz", handle: { handles[$0] }).isEmpty)
    }

    @Test("Home:引っぱりと 入口が 同じ 一覧を ひらく ・ 一覧は 引っぱって 読みなおせる ・ notch は こえた 時 1回")
    func homeWiring() {
        guard let home = Stage53Source.text("Today/V134/HomeV134View.swift"), let grid = Stage53Source.text("Today/V134/FeedGridS92View.swift") else { return }
        #expect(home.contains("pull.release() { openGrid() }") && home.contains("Button { openGrid() } label:") && home.contains("FeedGridS92View(posts: visiblePosts"))
        #expect(home.contains("if let r = feedRefresh { Task { await r() } }"))
        #expect(grid.contains(".ltRefreshable(onRefresh)") && grid.contains("if a { Haptics.play(.notch) }"))
        #expect(grid.contains("LockedPostV86.plate(") && !grid.contains(".blur("))
    }

    // MARK: プロフィールの ボタン

    @Test("［メッセージ］は 横いっぱいの 白い カプセル + 紙ひこうき ・ 申請は ライム ・ 申請中は 線(高さは 同じ 56)")
    func profileButtons() {
        #expect(ProfileCTARulesS92.height == 56 && ProfileCTARulesS92.messageSymbol == "paperplane.fill")
        #expect(ProfileCTARulesS92.face(.white) == LTColor.ink && ProfileCTARulesS92.ink(.white) == LTColor.bg)
        #expect(ProfileCTARulesS92.face(.lime) == LTColor.lime && ProfileCTARulesS92.face(.outline) == .clear)
        guard let s = Stage53Source.text("Today/V147/FriendProfileV147.swift") else { return }
        #expect(s.contains("ProfileMessageLabelS92(unread: DirectMessageInbox.shared.isUnread(p.id)).profileCTA(.white)"))
        #expect(s.contains(".profileCTA(.outline)") && s.contains(".profileCTA(.lime)") && !s.contains("ProfileCTAStyleS92"))
        #expect(!s.contains("PrimaryButtonStyle(kind: .gray"))
        #expect(s.contains("CoverGlassButtonV161(symbol: \"chevron.down\"") && !s.contains("\"chevron.left\""))
    }

    // MARK: 今日の 写真

    @Test("友だちの 今日:ひらいた 投稿 / まだ(ぼかし)/ なし。公開垢の フォロー分は 見ない")
    func friendToday() {
        let posts = [opened("a", "あき", n: 2), locked("b", "ベン")]
        if case .opened(let p) = FriendTodayRulesS92.state(friendID: "a", posts: posts) { #expect(p.photos.count == 2) } else { Issue.record("a") }
        if case .locked = FriendTodayRulesS92.state(friendID: "b", posts: posts) {} else { Issue.record("b") }
        if case .none = FriendTodayRulesS92.state(friendID: "c", posts: posts) {} else { Issue.record("c") }
        var f = opened("d", "でん"); f.followed = true
        if case .none = FriendTodayRulesS92.state(friendID: "d", posts: [f]) {} else { Issue.record("d") }
        var ph = Photo(id: "x", image: nil, time: "1", tag: "ひる", music: MusicPick(title: "曲", artist: "人", artworkURL: nil, link: nil, service: .apple, songID: nil), opened: false)
        ph.tags = ["ひる", "代々木"]
        #expect(FriendTodayRulesS92.lockedExtras(ph) == "#ひる #代々木 ♪ 曲 — 人")
    }

    @Test("自分の 今日:今の 窓の 写真 だけ(新しい 順 ・ 3枚)・ 9:00 に ひらく ・ 夜は［撮る］を 出さない ・ 現像中の 決まりを 守る")
    func ownToday() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { c.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
        let now = at(10, 15)
        let photos = [at(9, 22), at(10, 9, 30), at(10, 11), at(10, 12), at(10, 14), at(10, 16)].map { LaterPhoto(imageData: Data(), captureDate: $0, unlockDate: $0) }
        let shots = OwnTodayRulesS92.todayShots(photos, now: now, calendar: c)
        #expect(shots.map(\.captureDate) == [at(10, 14), at(10, 12), at(10, 11)])
        #expect(OwnTodayRulesS92.revealAt(now: now, calendar: c) == at(11, 9))
        #expect(OwnTodayRulesS92.showsShoot(now: now, calendar: c) && !OwnTodayRulesS92.showsShoot(now: at(11, 7), calendar: c))
        #expect(OwnTodayRulesS92.showsUnblurred == false)
        #expect(OwnTodayRulesS92.detail(.init(id: "1", captured: now, caption: " ひるやすみ ", place: "代々木")) == "ひるやすみ ・ 代々木")
        guard let s = Stage53Source.text("Today/V134/ProfileV143.swift") else { return }
        #expect(s.contains("OwnTodayCardS92(shots: OwnTodayRulesS92.shots(") && s.contains("onDevelop: onDevelop)"))
    }
}
