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

    @Test("縦の あき:まんなか(説明 → 封筒)は 24k〜64k ・ 上と 下は のこりを 半分ずつ ・ 入らない 時は 最小")
    func midGap() {
        for (h, w) in [(440.0, 375.0), (600.0, 390.0), (700.0, 440.0), (900.0, 440.0)] as [(CGFloat, CGFloat)] {
            let m = L.metrics(available: h, width: w)
            for open in [true, false] {
                let g = L.midGap(available: h, m, open: open)
                #expect(g >= m.gap - 0.001 && g <= L.midMax * m.k + 0.001, "H \(h) open \(open): \(g)")
                // 上 ・ 下の あき(のこり ÷ 2)は まんなか より 小さく なりすぎない(封筒の 下だけ 空く ことが ない)
                let free = h - L.content(m, open: open) - g
                if g < L.midMax * m.k - 0.001 && g > m.gap + 0.001 { #expect(free / 2 + 0.5 >= g, "H \(h) open \(open)") }
            }
        }
        #expect(L.midGap(available: 0, L.metrics(available: 0), open: true) == L.metrics(available: 0).gap)   // まだ 測って いない
        // 閉じた 封筒(iPhone 16 ・ H 約 600)は 前(24)より 封筒が 見出しに 近すぎず、上下の 空きが 減る
        let m = L.metrics(available: 600, width: 390)
        #expect(L.midGap(available: 600, m, open: false) > m.gap)
    }
}

struct Stage45ZeroEnvelopeTypeTests {
    @Test("字組み:FROM / TO は 小さな ゴシック(等幅を 使わない)・ 名前は ふつうの ゴシック 太字(明朝に しない)・ 封蝋の 9:00 は セリフ ・ 新しい 書体なし")
    func typography() {
        guard let zero = Stage45Source.text("Today/V172/ZeroFriendsHomeV172.swift") else { return }
        #expect(zero.contains("Text(name.isEmpty ? \"じぶん\" : name).font(LTFont.fixed(max(15, 17.5 * k), weight: .bold))"))   // 名前(ユーザーの 決定 2026-12-08)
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
