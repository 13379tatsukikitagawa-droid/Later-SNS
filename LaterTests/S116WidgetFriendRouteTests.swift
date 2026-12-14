import Testing
import Foundation
@testable import Later_再度

// S116B2:友だちの ウィジェット(lattag://yesterday?f=<uid>)→ Home の その 人の きのうの 1枚(ストーリー)。
// 見られる 1枚が 無い(予告 だけ ・ まだ のせて いない ・ 知らない 人 ・ 読みこみが 間に あわない)時は 今 まで どおり Home の きのう の まま。

@MainActor private func post(_ uid: String, published: Bool = true, photos: Int = 1, teaserOnly: Bool = false) -> YesterdayV64Input.Post {
    YesterdayV64Input.Post(id: "post-\(uid)", name: uid, avatar: nil,
                           photos: (0..<photos).map { YesterdayV64Input.Photo(id: "\(uid)-\($0)", image: nil, time: "8:47", tag: nil) },
                           published: published, friendID: uid, teaserOnly: teaserOnly)
}

@MainActor
struct S116WidgetFriendRouteRulesTests {
    typealias R = WidgetFriendRouteS116

    @Test("その 人の のせた 1枚が あれば ストーリーの その 位置 ・ 無ければ nil(Home の きのう の まま)")
    func storyIndex() {
        let people = [post("me"), post("rena"), post("aya", published: false, photos: 0), post("sora", teaserOnly: true)]
        #expect(R.storyIndex(friend: "rena", people: people) == 1)
        #expect(R.storyIndex(friend: "aya", people: people) == nil, "まだ のせて いない")
        #expect(R.storyIndex(friend: "sora", people: people) == nil, "予告 だけ(9:00 まえ)")
        #expect(R.storyIndex(friend: "nobody", people: people) == nil, "Home に いない 人(ミュート ・ 友だちで なくなった)")
        #expect(R.storyIndex(friend: nil, people: people) == nil && R.storyIndex(friend: "", people: people) == nil, "f の ない 前の ウィジェット")
        #expect(R.storyIndex(friend: "rena", people: []) == nil, "読みこみ前")
    }

    @Test("起動 直後は 読みこみを 少し 待つ ・ 待ちが 過ぎたら あとから 来ても ひらかない")
    func step() {
        let t0 = Date(timeIntervalSince1970: 1_000_000), until = t0.addingTimeInterval(R.wait)
        #expect(R.wait > 0 && R.wait <= 10)
        #expect(R.step(friend: "rena", people: [], now: t0, until: until) == .wait)
        #expect(R.step(friend: "rena", people: [post("me"), post("rena")], now: t0.addingTimeInterval(2), until: until) == .open(1))
        #expect(R.step(friend: "rena", people: [post("rena")], now: until.addingTimeInterval(0.1), until: until) == .giveUp)
        #expect(R.step(friend: "aya", people: [post("aya", published: false, photos: 0)], now: t0, until: until) == .wait)
    }

    @Test("リンクの 形は 前の まま(f = 友だちの uid)")
    func route() {
        #expect(WidgetRouteStore.route(from: URL(string: "lattag://yesterday?f=rena")!) == .yesterday(friend: "rena"))
        #expect(WidgetRouteStore.route(from: URL(string: "lattag://yesterday")!) == .yesterday(friend: nil))
    }
}

struct S116WidgetFriendRouteSourceTests {
    private static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private static func code(_ p: String) -> String? { try? String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }

    @Test("つなぎ方:Host は f を Home に わたす(break に しない)・ Home は ストーリーを ひらく")
    func wiring() {
        guard let host = Self.code("Today/V64/HomeV64Host.swift"), let home = Self.code("Today/V134/HomeV134View.swift") else { return }
        #expect(!host.contains("case .yesterday: break"))
        #expect(host.contains("case .yesterday(let friend):") && host.contains("NotificationCenter.default.post(name: .openWidgetFriendS116, object: friend)"))
        #expect(home.contains(".modifier(WidgetFriendHookS116(people: storyPeople) { story = $0 })"))
    }
}
