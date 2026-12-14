import Foundation
import Testing
import UIKit
@testable import Later_再度

/// 段階97:フィードの カードを BeReal の 形に(作者の 指摘「タグが 安っぽい」)。
/// ・タグ ・ 曲は 白い 字の 1行(箱 ・ オレンジの「#」・ ピンクの グラデーション なし)
/// ・上の 行は アイコン 40 + 名前 + 灰色の「場所 • 時刻」・ ひとことは 写真の 上
/// ・まだの 写真の ぼかしは 1つの 作り方(暗く ・ 色が のこる ・ 1回 だけ 作って キャッシュ)
@MainActor
struct Stage97FeedCardTests {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private func code(_ rel: String) throws -> String { try String(contentsOf: root.appendingPathComponent(rel), encoding: .utf8) }

    private func part(_ src: String, from a: String, to b: String) -> String {
        guard let s = src.range(of: a), let e = src.range(of: b, range: s.upperBound..<src.endIndex) else { return "" }
        return String(src[s.lowerBound..<e.lowerBound])
    }

    @Test("S118P:タグ ・ 曲は 灰色の 小さな 1行(BeReal の キャプションの 下)・ 色の 箱は 使わない")
    func chipsAreWhite() throws {
        let src = try code("Today/V134/HomeV134Cards.swift")
        let chips = part(src, from: "struct PostChipsV134", to: "struct FeedTagV97")
        #expect(!chips.isEmpty)
        for gone in ["TagChip(", "TagHashColor", "LTColor.stamp", "tagPink", "Color(hex6:", "LinearGradient"] {
            #expect(!chips.contains(gone), "\(gone) が のこって いる")
        }
        #expect(chips.contains(".ltText(.caption).foregroundStyle(LTText.secondaryInk)"))
        let m = MusicPick(title: "Lemon", artist: "米津玄師", artworkURL: nil, link: nil, service: .apple, songID: nil)
        #expect(PostChipsV134.line(tags: ["月", " "], music: m).map { String($0.characters) } == "#月  ♪ Lemon — 米津玄師")
        #expect(PostChipsV134.line(tags: [], music: nil) == nil)
    }

    @Test("S118P:BeReal の 順(上の 行 → 写真 → ボタンの 列 → ひとこと → タグ ・ 曲 → コメント)")
    func layoutLikeBeReal() throws {
        let src = try code("Today/V134/HomeV134Cards.swift")
        #expect(src.components(separatedBy: "FeedPostHeaderV97(name: post.name").count - 1 == 2)
        #expect(src.contains("ForEach(FeedPostLayoutS118.order") && src.contains("ForEach(FeedPostLayoutS118.lockedOrder"))
        #expect(src.contains("LTAvatar(name: name, id: friendID, image: avatar, size: FeedPostLayoutS118.avatar)"))
        // 写真の 上には 何も のせない(列 ・ レコード ・ 待った 札は 写真の 外)
        let post = part(src, from: "struct PostV134", to: "struct PostChipsV134")
        #expect(!post.contains("WaitedBadgeV171(captured: c)") && !post.contains("DateStamp("))
        for keep in ["PostRailV91(", "VinylButtonV91(", ".gesture(MediaLongPressV91"] {
            #expect(src.contains(keep), "\(keep)")
        }
    }

    @Test("場所 • 時刻 の 順(片方 だけ でも)")
    func shotLineOrder() {
        var p = YesterdayV64Input.Photo(id: "p", image: nil, time: "")
        p.place = "鎌倉市"
        #expect(LockedPostV86.shotLine(p, postPlace: "") == "鎌倉市")
        p.place = nil
        #expect(LockedPostV86.shotLine(p, postPlace: "") == nil)
        #expect(LockedPostV86.shotLine(p, postPlace: "藤沢市") == "藤沢市")
    }

    @Test("まだの カード:目の 記号 + 太字 + 灰色の 1行 ・ ボタンは なし(ひらくのは 相手が 撮った 時)")
    func lockedOverlay() throws {
        let src = try code("Today/V134/HomeV134Cards.swift")
        let locked = part(src, from: "struct LockedPostV86", to: "/// 前後に めくる(はしでは 止まる)。めくれたら true")
        #expect(locked.contains("LockedPhotoS118("))
        #expect(locked.contains("LTCopy.s86LockedBadge(name: post.name)") && locked.contains("LTCopy.s97LockedSub"))
        #expect(!locked.contains("Button(") && !locked.contains("PrimaryButtonStyle"))
    }

    @Test("ぼかしは 1つの 作り方(フィード ・ まだの カード ・ グリッド ・ 予告 ・ プロフィール)")
    func oneVeil() throws {
        let src = try code("Today/V134/HomeV134Cards.swift")
        #expect(src.contains("static func lockedImage(id: String, _ img: UIImage) -> UIImage { LockedVeilV97.plate(key: \"post-\\(id)\", img) }"))
        #expect(src.contains("static func plate(id: String, _ img: UIImage) -> UIImage { LockedVeilV97.plate(key: \"card-\\(id)\", img) }"))
        #expect(try code("Today/V134/FeedGridS92View.swift").contains("LockedPostV86.plate("))
        #expect(try code("Today/V152/TeaserV152.swift").contains("PostV134.lockedImage("))
        #expect(try code("Today/V147/FriendTodayCardS92.swift").contains("LockedPostV86.plate("))
        #expect(!src.contains(".blur(radius: LockedVeilV97"))
    }

    @Test("ぼかしは 暗く 色が のこる(白く かすまない)・ 同じ キーは キャッシュ")
    func veilIsDarkAndCached() throws {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 32)).image { c in
            UIColor(red: 0.95, green: 0.9, blue: 0.85, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 24, height: 32))
        }
        let a = LockedVeilV97.plate(key: "s97-test", img), b = LockedVeilV97.plate(key: "s97-test", img)
        #expect(a === b)
        #expect(LockedBlurS118.brightness >= 0.7 && LockedBlurS118.brightness <= 0.85)       // S118P:BeReal の 暗さ(黒 15〜30%)
        #expect(LockedBlurS118.saturation > 1)
        // まんなかの 1点:明るい 元より 暗い(白い もや に ならない)
        let cg = try #require(a.cgImage)
        let ctx = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let px = try #require(ctx.data?.assumingMemoryBound(to: UInt8.self))
        #expect(Int(px[0]) < 200 && Int(px[1]) < 200)
    }
}
