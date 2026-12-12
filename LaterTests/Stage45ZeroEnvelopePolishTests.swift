import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階45:友だち 0人の Home の 封筒の 仕上げ(字組み ・ 紙 ・ 封蝋 ・ 切手 ・ 縦の あき)。書体は 今 ある 物 だけ

private enum Stage45Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

struct Stage45ZeroEnvelopeLayoutTests {
    typealias L = ZeroFriendsLayoutV172

    @Test("S110:縦の あきは 決まった 値(画面いっぱいに 引きのばさない ・ 上の 黒い あきを 消す)")
    func compactGaps() {
        #expect(L.topGap <= 24 && L.cardGap <= 40)
        for (h, w) in [(440.0, 375.0), (600.0, 390.0), (900.0, 440.0)] as [(CGFloat, CGFloat)] {
            let m = L.metrics(available: h, width: w)
            #expect(m.gap == 24 * m.k, "H \(h)")                     // 説明 → 封筒 は 24k の まま(大きな 画面でも のびない)
        }
    }
}

struct Stage45ZeroEnvelopeTypeTests {
    @Test("字組み:FROM / TO は 小さな ゴシック(等幅を 使わない)・ 名前は ふつうの ゴシック 太字(明朝に しない)・ 封蝋の 9:00 は セリフ ・ 新しい 書体なし")
    func typography() {
        guard let zero = Stage45Source.text("Today/V172/ZeroFriendsHomeV172.swift") else { return }
        #expect(zero.contains("Text(name.isEmpty ? String(localized: \"じぶん\") : name).font(LTFont.fixed(Self.nameSize(k), weight: .bold))"))   // 名前(ユーザーの 決定 2026-12-08)
        #expect(!zero.contains("LTFont.mincho("))
        #expect(zero.contains("Text(\"9:00\").font(LTFont.serif("))                         // 封蝋
        #expect(!zero.contains("Text(key).font(LTFont.stamp"))                             // FROM / TO の 等幅を やめた
        #expect(!zero.contains("Text(\"9:00\").font(LTFont.stamp"))
        for bad in [".custom(\"", "Font.custom(", "LTFont.face("] { #expect(!zero.contains(bad), "\(bad)") }
    }

    @Test("ライムは 切手 1つ ・ くり返しの 動きなし ・ 封蝋と ミシン目は 決まった 形")
    func decorations() {
        guard let zero = Stage45Source.text("Today/V172/ZeroFriendsHomeV172.swift") else { return }
        #expect(zero.components(separatedBy: "LTColor.lime)").count - 1 == 1)
        for bad in ["repeatForever", "TimelineView", "PhaseAnimator", "keyframeAnimator", "Double.random", "CGFloat.random"] { #expect(!zero.contains(bad), "\(bad)") }
        // ミシン目:ふちに 穴が ならび、四角より 面積が 小さい
        let r = CGRect(x: 0, y: 0, width: 36, height: 44)
        let p = ZeroPerforationV172(hole: 1.6, pitch: 4.6).path(in: r)
        #expect(!p.contains(CGPoint(x: 0, y: 0)) && p.contains(CGPoint(x: 18, y: 22)))
        #expect(p.boundingRect.width <= 36.01)
        // 封蝋の ふち:円に 近い(ずれ 10% 以内)
        let wax = ZeroWaxShapeV172().path(in: CGRect(x: 0, y: 0, width: 100, height: 100)).boundingRect
        #expect(abs(wax.width - 100) < 10 && abs(wax.height - 100) < 10)
    }
}
