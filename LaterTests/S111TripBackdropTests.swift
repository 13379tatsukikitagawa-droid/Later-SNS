import Foundation
import Testing
import UIKit
@testable import Later_再度

/// S111:Trip 0件の 背景(BeReal の カードの ような ぼかした 写真の モザイク)。
/// 写真の 出どころの 順 ・ ひらいて いない 写真を 使わない ・ 写真が ない 時は 写真 なし ・ ぼかしは 1回(半径を 動かさない)・ 視差効果を減らす
@MainActor
struct S111TripBackdropTests {
    typealias R = TripBackdropRulesS111

    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        tokyo.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func c(_ id: String, _ s: R.Source, _ t: Date?, opened: Bool = true) -> R.Candidate {
        .init(id: id, source: s, takenAt: t, opened: opened)
    }

    @Test("出どころの 順:Trip → 自分 → 友だち(同じ 出どころは 新しい 順)")
    func priority() {
        let now = date(12, 12)
        let cands = [c("f1", .friend, date(11, 18)), c("o1", .own, date(9, 10)), c("t1", .trip, date(1, 10)),
                     c("o2", .own, date(10, 10)), c("f2", .friend, date(11, 20))]
        #expect(R.pick(cands, now: now, calendar: tokyo).map(\.id) == ["t1", "o2", "o1", "f2", "f1"])
        #expect(R.pick(cands, now: now, calendar: tokyo, limit: 2).map(\.id) == ["t1", "o2"])
    }

    @Test("使わない:ひらいて いない ・ きょうの(9:00 まえ)・ 時刻 なし ・ 先の 時刻 ・ 同じ id は 1つ")
    func excludesLocked() {
        let now = date(12, 12)
        let cands = [c("locked", .own, date(10, 10), opened: false),
                     c("today", .friend, date(12, 10)),               // きょう 10:00 → あすの 9:00 まで ひらかない
                     c("night", .friend, date(12, 8)),                // きょう 8:00 → きょう 9:00 に ひらいた
                     c("nodate", .friend, nil),
                     c("future", .own, date(13, 10)),
                     c("ok", .friend, date(11, 23)), c("ok", .friend, date(11, 23))]
        #expect(R.pick(cands, now: now, calendar: tokyo).map(\.id) == ["night", "ok"])
        // 9:00 まえは きのうの 写真も まだ(撮った あとの 9:00 を すぎて いない)
        #expect(R.pick([c("y", .friend, date(11, 18))], now: date(12, 8, 59), calendar: tokyo).isEmpty)
        #expect(R.pick([c("y", .friend, date(11, 18))], now: date(12, 9), calendar: tokyo).map(\.id) == ["y"])
    }

    @Test("写真が ない 時は 何も えらばない(写真 なしの 背景)・ 空の マスは 出さない")
    func fallback() {
        #expect(R.pick([], now: date(12, 12), calendar: tokyo).isEmpty)
        #expect(R.inputs(days: [], friendPosts: [], now: date(12, 12), calendar: tokyo).pixels.isEmpty)
        #expect(R.grid(0).cols == 0 && R.grid(0).rows == 0)
        // マスの 数 ≧ 枚数 で、余る マスは 2つ まで(はじめから くり返して うめる)
        for n in 1...12 {
            let g = R.grid(n)
            #expect(g.cols * g.rows >= min(n, R.limit), "n=\(n)")
            #expect(g.cols * g.rows - min(n, g.cols * g.rows) <= 2, "n=\(n)")
        }
    }

    @Test("友だちの 投稿:のせた 写真 だけ(まだの 写真 ・ のせて いない 人は 入らない)・ 絵が ない 物は 飛ばす")
    func friendPosts() {
        let now = date(12, 12)
        var a = YesterdayV64Input.Post(id: "a", name: "あや")
        a.photos = [.init(id: "p1", image: UIImage(systemName: "circle"), time: "", tag: nil, captured: date(11, 18)),
                    .init(id: "p2", image: nil, time: "", tag: nil, captured: date(11, 19))]          // 絵 なし ・ キー なし
        a.locked = [.init(id: "l1", image: UIImage(systemName: "circle"), time: "", tag: nil, captured: date(11, 20), opened: false)]
        var b = YesterdayV64Input.Post(id: "b", name: "れな", published: false)
        b.photos = [.init(id: "p3", image: UIImage(systemName: "circle"), time: "", tag: nil, captured: date(11, 18))]
        #expect(R.friendCandidates([a, b]).map(\.id) == ["f-p1", "f-p2"])
        let r = R.inputs(days: [], friendPosts: [a, b], now: now, calendar: tokyo)
        #expect(r.chosen.map(\.id) == ["f-p1"])
        #expect(r.pixels.count == 1)
    }

    @Test("組む:小さな 絵を 1回 ぼかして キャッシュ(同じ キーは 同じ 絵)")
    func renderCaches() async {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { ctx in
            UIColor.orange.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let key = "s111-test-\(UUID().uuidString)"
        let a = await TripBackdropRenderS111.render([.image(img), .image(img)], key: key)
        #expect(a != nil)
        #expect(a?.size == TripBackdropRenderS111.size)
        #expect(TripBackdropRenderS111.cached(key) === a)
        #expect(await TripBackdropRenderS111.render([], key: "s111-empty-\(UUID().uuidString)") == nil)
    }

    @Test("ソース:ぼかしの 半径を 動かさない ・ 入る 動きは 1回 ・ 視差効果を減らす ・ 見えない 時は 動かさない ・ 見本の 写真を 使わない")
    func source() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Today/V64/TripHubView.swift")
        let s = try String(contentsOf: url, encoding: .utf8)
        let part = String(s[s.range(of: "// MARK: - S111")!.lowerBound...])
        #expect(!part.contains(".blur("), "表示で ぼかさない(1回 焼いた 絵を 引きのばす)")
        #expect(!part.contains("repeatForever") && !part.contains("TimelineView"), "くり返しの 動きは ない")
        #expect(part.contains("CIGaussianBlur") && part.contains("cache.setObject"), "小さく 組んで 1回 ぼかし、キャッシュ")
        #expect(!part.contains("SampleData") && !s.contains("SampleData.photo"), "見本の 写真を 使わない")
        #expect(s.contains("if reduceMotion || !visible { backdrop = img } else { withAnimation(TripBackdropRulesS111.settle) { backdrop = img } }"))
        #expect(s.contains("@concurrent static func render("), "組む ・ ぼかすは メインの 外")
        #expect(part.contains("static let blurRadius: CGFloat"), "半径は 決めた 1つ(動かさない)")
        #expect(!s.contains("@State private var blur") && !s.contains(".blur(radius: backdrop"), "半径を 状態に しない")
    }
}
