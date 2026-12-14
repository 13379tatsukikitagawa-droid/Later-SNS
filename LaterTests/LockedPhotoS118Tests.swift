import Testing
import UIKit
@testable import Later_再度

/// S118P:まだ 見られない 写真(BeReal と 同じ ぼかし)と 投稿の 形
@MainActor
struct LockedPhotoS118Tests {
    private func img(_ w: CGFloat, _ h: CGFloat) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { c in
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: w / 2, height: h))
            UIColor.blue.setFill(); c.fill(CGRect(x: w / 2, y: 0, width: w / 2, height: h))
        }
    }
    private func src(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test("ぼかしの 元は 32px まで ・ 板は 96px まで(大きな 写真から 作っても 同じ)")
    func blurSourceIsCapped() {
        let big = img(1440, 1920)
        let tiny = LockedBlurS118.tiny(big)
        #expect(max(tiny.size.width * tiny.scale, tiny.size.height * tiny.scale) <= LockedBlurS118.sourceMax + 0.5)
        let plate = LockedBlurS118.plate(key: "t-\(UUID().uuidString)", big)
        #expect(max(plate.size.width * plate.scale, plate.size.height * plate.scale) <= LockedBlurS118.workMax + 0.5)
        #expect(LockedBlurS118.sourceMax <= 48)
        // 大きな 元でも 小さな 元でも 同じ 板(元の 細かい 所は 板に 入らない)
        let a = LockedBlurS118.make(LockedBlurS118.tiny(big)).pngData(), b = LockedBlurS118.make(LockedBlurS118.tiny(LockedBlurS118.tiny(big))).pngData()
        #expect(a == b)
    }

    @Test("同じ キーは 1回 だけ 作る(毎コマ ぼかさない)")
    func cached() {
        let k = "t-\(UUID().uuidString)", i = img(24, 32)
        #expect(LockedBlurS118.plate(key: k, i) === LockedBlurS118.plate(key: k, i))
        for path in ["Today/V172/LockedPhotoS118.swift", "Today/V134/HomeV134Cards.swift", "Today/V134/StoryV134.swift"] {
            #expect((try? src(path))?.contains(".blur(radius:") == false, "\(path)")
        }
    }

    @Test("ひらく まえの 友だちの 写真は ぼかしの 小さな 絵 だけ(大きな 写真の URL を 持たない)")
    func noFullResBeforeUnlock() throws {
        // まだの DTO は ぼかしの URL だけ(大きな 写真の url の 欄が ない)。動画も ぼかしの 間は null
        let json = #"{"id":"p","owner":null,"blurUrl":"https://x/b.jpg","place":null,"url":"https://x/full.jpg","videoUrl":null}"#
        let p = try JSONDecoder().decode(FeedDTO.Pending.self, from: Data(json.utf8))
        let labels = Mirror(reflecting: p).children.compactMap(\.label)
        #expect(labels.contains("blurUrl") && !labels.contains("url") && !labels.contains("imageUrl"))
        #expect(p.videoUrl == nil)
        let cards = try src("Today/V134/HomeV134Cards.swift")
        let locked = cards.components(separatedBy: "struct LockedPostV86").last ?? ""
        #expect(locked.contains("LockedPhotoS118(") && !locked.contains("AsyncImage("))
    }

    @Test("投稿の 順は BeReal と 同じ")
    func layoutOrder() {
        let o = FeedPostLayoutS118.order
        #expect(o == [.header, .photo, .actions, .caption, .tags, .comments])
        #expect(FeedPostLayoutS118.lockedOrder == [.header, .photo, .caption, .tags])
        #expect(FeedPostLayoutS118.avatar == 36 && FeedPostLayoutS118.photoRadius == 20)
    }

    @Test("上の 灰色の 行:ひらいた 写真は 待った 時間 ・ まだは 撮った 時刻")
    func headerLine() {
        var p = YesterdayV64Input.Photo(id: "p", image: nil, time: "")
        p.place = "鎌倉市"
        p.captured = Date().addingTimeInterval(-3600 * 5)
        p.opened = false
        #expect(FeedPostLayoutS118.headerLine(p, postPlace: "")?.hasPrefix("鎌倉市 • ") == true)
        #expect(FeedPostLayoutS118.headerLine(p, postPlace: "")?.hasSuffix("に撮った") == true)
    }

    @Test("文は 日本語 + 英語(「現像」は 出さない)")
    func copy() {
        for t in [LTCopy.s118pLockOwnTitle, LTCopy.s118pLockOwnBody, LTCopy.s118pLockOwnButton, LTCopy.s118pLockNightTitle, LTCopy.s118pLockNightBody, LTCopy.s118pPostComments] {
            #expect(!t.isEmpty && !t.contains("現像"))
        }
        #expect(LockedPhotoRulesS118.symbol == "eye.slash" && LockedPhotoRulesS118.buttonHeight >= 36)
    }
}
