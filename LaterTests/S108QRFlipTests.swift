import Foundation
import CoreGraphics
import Testing
@testable import Later_再度

/// S108:自分の QR の チェキが タップで うらがえらなかった(距離 0 の DragGesture が タッチを 先に とり、onTapGesture が 呼ばれない)。
/// ドラッグの 終わりで「ほぼ 動いて いない」を タップと みなして うらがえす。
@Suite struct S108QRFlipTests {
    @Test("ほぼ 動かずに 離したら タップ ・ 動かしたら 傾き だけ")
    func tapSlop() {
        #expect(QRChekiLayoutRules.isTap(.zero))
        #expect(QRChekiLayoutRules.isTap(CGSize(width: 6, height: -5)))
        #expect(!QRChekiLayoutRules.isTap(CGSize(width: 30, height: 0)))
        #expect(!QRChekiLayoutRules.isTap(CGSize(width: 0, height: -24)))
    }

    @Test("ソース:チェキに onTapGesture を 付けない(距離 0 の ドラッグに 負ける)・ ドラッグの 終わりで うらがえす")
    func source() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Today/V64/SelfQRChekiV92View.swift")
        let s = try String(contentsOf: url, encoding: .utf8)
        #expect(!s.contains("onTapGesture { Haptics.play(flipped"))
        #expect(s.contains("if QRChekiLayoutRules.isTap(v.translation) { toggleFlip() }"))
        #expect(s.contains(".accessibilityAction { toggleFlip() }"))
    }
}
