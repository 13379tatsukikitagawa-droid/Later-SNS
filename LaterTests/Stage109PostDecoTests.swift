import Testing
import Foundation
import CoreGraphics
@testable import Later_再度

private enum Stage109Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
}

/// 段階109:デコる(友だちの のせた 写真に スタンプ ・ ひとこと ・ ペン)と 長押しの のぞき見
@MainActor
struct Stage109PostDecoTests {
    // MARK: 位置 ・ はんい

    @Test func clampKeepsPlacementInsidePhoto() {
        let d = DecoRulesS109.clamped(PostDecoS109(id: "a", kind: .stamp(.heart, .pink), x: 1.4, y: -0.2, scale: 9, rot: 270))
        #expect(d.x == 1 && d.y == 0)
        #expect(d.scale == DecoRulesS109.scaleRange.upperBound)
        #expect(d.rot == -90)
        let tiny = DecoRulesS109.clamped(PostDecoS109(id: "b", kind: .stamp(.star, .sun), x: .nan, y: 0.5, scale: 0.01, rot: -540))
        #expect(tiny.x == 0.5 && tiny.scale == DecoRulesS109.scaleRange.lowerBound && abs(tiny.rot) == 180)
    }

    /// 0〜1 で もつ ので 画面の 幅が かわっても 同じ 所(写真に 対して)
    @Test func normalizedPlacementIsScreenIndependent() {
        let d = PostDecoS109(id: "a", kind: .stamp(.emo, .sky), x: 0.25, y: 0.75)
        let small = DecoRulesS109.point(d, in: CGSize(width: 375, height: 500))
        let big = DecoRulesS109.point(d, in: CGSize(width: 430, height: 573.33))
        #expect(abs(small.x / 375 - big.x / 430) < 0.0001 && abs(small.y / 500 - big.y / 573.33) < 0.0001)
        let n = DecoRulesS109.normalized(CGPoint(x: 600, y: -10), in: CGSize(width: 390, height: 520))
        #expect(n.x == 1 && n.y == 0)
    }

    @Test func tiltIsSlightAndStored() {
        var g = SystemRandomNumberGenerator()
        for _ in 0..<50 { let t = DecoRulesS109.tilt(using: &g); #expect(abs(t) <= 8 && t == t.rounded()) }
    }

    // MARK: 数

    @Test func limitsPerPersonAndPerPhoto() {
        let mine = (0..<2).map { PostDecoS109(id: "m\($0)", kind: .stamp(.heart, .pink), x: 0.5, y: 0.5, mine: true) }
        let others = (0..<10).map { PostDecoS109(id: "o\($0)", kind: .stamp(.star, .sun), x: 0.5, y: 0.5, mine: false) }
        #expect(DecoRulesS109.remaining(existing: [], drafts: 0) == 3)
        #expect(DecoRulesS109.remaining(existing: mine + others, drafts: 0) == 1)
        #expect(DecoRulesS109.remaining(existing: mine + others, drafts: 1) == 0)
        #expect(DecoRulesS109.remaining(existing: mine, drafts: 5) == 0)
        let crowded = (0..<29).map { PostDecoS109(id: "c\($0)", kind: .stamp(.star, .sun), x: 0.5, y: 0.5, mine: false) }
        #expect(DecoRulesS109.remaining(existing: crowded, drafts: 0) == 1)
        #expect(DecoRulesS109.perAuthor == 3 && DecoRulesS109.perShot == 30)
        // まだの 写真 ・ 自分の 投稿 ・ フォロー中(social でない)は デコれない
        #expect(DecoRulesS109.canDecorate(opened: true, social: true, isOwner: false))
        #expect(!DecoRulesS109.canDecorate(opened: false, social: true, isOwner: false))
        #expect(!DecoRulesS109.canDecorate(opened: true, social: false, isOwner: false))
        #expect(!DecoRulesS109.canDecorate(opened: true, social: true, isOwner: true))
    }

    @Test func textIsOneLineAndTwentyChars() {
        #expect(DecoRulesS109.cleanText("  ") == nil)
        #expect(DecoRulesS109.cleanText("a\nb") == "a b")
        #expect(DecoRulesS109.cleanText(String(repeating: "あ", count: 25))?.count == 20)
        #expect(DecoRulesS109.limitTyping("ab\ncd") == "abcd")
    }

    // MARK: 送る 形 ・ 受ける 形

    @Test func payloadRoundTrip() throws {
        let pieces: [PostDecoS109] = [
            PostDecoS109(id: "1", kind: .stamp(.wakaru, .lime), x: 0.123456, y: 0.5, scale: 1.234, rot: -7.4),
            PostDecoS109(id: "2", kind: .text("また行こ", .pen, .white), x: 0.2, y: 0.8),
            PostDecoS109(id: "3", kind: .pen([CGPoint(x: -0.1, y: 0), CGPoint(x: 0.1, y: 0.05)], width: 2, .pink), x: 0.5, y: 0.5),
        ]
        for p in pieces {
            var w = DecoRulesS109.wire(p)
            w["id"] = p.id
            let data = try JSONSerialization.data(withJSONObject: w)
            let wire = try JSONDecoder().decode(PostDecoWireS109.self, from: data)
            let back = try #require(DecoRulesS109.deco(wire))
            #expect(back.kind == p.kind)
            #expect(abs(back.x - p.x) < 0.001 && abs(back.scale - p.scale) < 0.01)
        }
        // サーバーが 受ける キー だけ
        let w = DecoRulesS109.wire(pieces[0])
        #expect(Set(w.keys) == ["kind", "payload", "x", "y", "scale", "rot"])
        #expect((w["payload"] as? [String: Any])?["id"] as? String == "wakaru")
        #expect(w["rot"] as? Double == -7)
    }

    @Test func unknownKindsAreDropped() throws {
        let json = #"{"id":"x","kind":"sticker3d","payload":{},"x":0.5,"y":0.5,"scale":1,"rot":0}"#
        let wire = try JSONDecoder().decode(PostDecoWireS109.self, from: Data(json.utf8))
        #expect(DecoRulesS109.deco(wire) == nil)
        let bad = #"{"id":"y","kind":"stamp","payload":{"id":"smile"},"x":0.5,"y":0.5,"scale":1,"rot":0}"#
        #expect(DecoRulesS109.deco(try JSONDecoder().decode(PostDecoWireS109.self, from: Data(bad.utf8))) == nil)
        // フィードの 1枚に decos が 無い(古い サーバー)= 空
        let feed = #"{"posted":[{"id":"s","owner":{"uid":"u","handle":null,"name":"れな","avatarUrl":null},"url":null,"takenAt":"2026-12-10T10:00:00Z","postedAt":null,"tags":["海"],"place":null}]}"#
        let f = try JSONDecoder().decode(FeedDTO.self, from: Data(feed.utf8))
        #expect(f.posted?.first?.decos == nil)
        let posts = FeedBuilder.posts(from: f, image: { _ in nil })
        #expect(posts.first?.photos.first?.decos.isEmpty == true)
        #expect(posts.first?.photos.first?.tags == ["海"])
    }

    @Test func penIsSimplifiedAndCapped() throws {
        let size = CGSize(width: 390, height: 520)
        let line = (0..<300).map { CGPoint(x: 50 + CGFloat($0), y: 200 + sin(CGFloat($0) / 9) * 40) }
        let r = try #require(DecoRulesS109.penPiece(line, in: size))
        #expect(r.points.count <= DecoRulesS109.penMaxPoints && r.points.count >= 2)
        #expect(r.points.allSatisfy { abs($0.x) <= 1.5 && abs($0.y) <= 1.5 })
        let straight = DecoRulesS109.simplify((0..<50).map { CGPoint(x: CGFloat($0), y: 0) }, tolerance: 1)
        #expect(straight.count == 2)
        #expect(DecoRulesS109.penPiece([CGPoint(x: 1, y: 1)], in: size) == nil)
    }

    // MARK: 長押し

    /// 長押しの 間は デコを かくす ・ はなすと もどる
    @Test func longPressHidesDecos() {
        #expect(DecoRulesS109.decosVisible(peeking: false))
        #expect(!DecoRulesS109.decosVisible(peeking: true))
        let card = Stage109Source.text("Today/V134/HomeV134Cards.swift")
        #expect(card.contains(".opacity(DecoRulesS109.decosVisible(peeking: peeking) ? 1 : 0)"))
        #expect(card.contains("MediaLongPressV91(onEnded: { endPeek() })"))
        let rail = Stage109Source.text("Today/V134/PostRailV91.swift")
        #expect(rail.contains("case .ended, .cancelled, .failed: onEnded?()"))
        // のぞき見の 窓は 押せない(指は 下の 長押しの まま ・ はなすと とじる)
        let views = Stage109Source.text("Today/V134/PostDecoViewsS109.swift")
        #expect(views.contains("w.isUserInteractionEnabled = false"))
        // 写真の 高さは 下の 詳しい ことを のこす(写真に 重ねない)
        let s = DecoPeekViewS109.photoSize(screen: CGSize(width: 375, height: 667), details: 210)
        #expect(s.height <= 667 - 210 + 0.5 && abs(s.width / s.height - 0.75) < 0.001)
    }

    /// スクロールを 止めない:写真の 上に 0pt の ドラッグを 足さない ・ 長押しは UIKit の まま(10pt で やめる ・ 指を 横取り しない)
    @Test func scrollIsNotBlocked() {
        let card = Stage109Source.text("Today/V134/HomeV134Cards.swift")
        #expect(!card.contains("DragGesture(minimumDistance: 0)"))
        #expect(!card.contains("LongPressGesture("), "SwiftUI の 長押しは スクロールより 先に 指を とる")
        let rail = Stage109Source.text("Today/V134/PostRailV91.swift")
        #expect(rail.contains("allowableMovement = 10") && rail.contains("cancelsTouchesInView = false") && rail.contains("delaysTouchesBegan = false"))
        #expect(rail.contains("shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }"))
    }

    // MARK: きまり

    @Test func railStaysThreeButtonsAndRulesHold() {
        let rail = Stage109Source.text("Today/V134/PostRailV91.swift")
        let ids = ["post.rail.deco", "post.rail.share", "post.rail.comments"].filter { rail.contains("\"\($0)\"") }
        #expect(ids.count == 3)
        #expect(rail.components(separatedBy: "button(LTCopy.").count - 1 <= 3)
        for path in ["Today/V134/PostDecoS109.swift", "Today/V134/PostDecoViewsS109.swift", "Today/V134/PostDecoEditorS109.swift"] {
            let code = Stage109Source.text(path)
            #expect(!code.isEmpty, "\(path)")
            #expect(!code.contains(".blur("), "\(path):毎コマ ぼかさない")
            #expect(!code.contains("drawingGroup"), "\(path):毎コマ 絵に しない")
            #expect(!code.contains("face.smiling") && !code.contains("person."), "\(path):顔 ・ 人の 絵は 使わない")
            for hex in ["24A03C", "3BD35A", "239E3C", "7EE08F"] { #expect(!code.contains(hex)) }
        }
        // ライムは 編集で「完了」1つ
        let editor = Stage109Source.text("Today/V134/PostDecoEditorS109.swift")
        #expect(editor.components(separatedBy: "LTColor.lime").count - editor.components(separatedBy: "LTColor.limeInk").count == 1)
        #expect(Set(DecoColorS109.allCases.map(\.rawValue)) == ["lime", "pink", "sky", "sun", "white"])
        #expect(DecoStampS109.allCases.count == 12)
    }
}
