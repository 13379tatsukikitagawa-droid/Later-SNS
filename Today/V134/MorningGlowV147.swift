import SwiftUI

// v147 S2:9:00 の 光(上の まん中の うすい 黄緑だけ)。ヘッダーの 字と ボタンの 後ろを 白っぽくしない。
// 見本:design/v147/reference/HomeAfterNine.swift ・ モックの .aura。アプリは 一日中 黒(11/26 に 決めた「基本は 黒」)。

struct MorningGlowV147: View {
    var level: Double
    var body: some View {
        Color.clear.overlay(alignment: .top) { glow }
            .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    // 絵の 大きさ(700pt)が 親の 幅を 広げない ように、overlay に 入れる
    private var glow: some View {
        RadialGradient(stops: [
            .init(color: Color(red: 244/255, green: 1, blue: 214/255).opacity(0.30), location: 0),
            .init(color: Color(red: 230/255, green: 252/255, blue: 170/255).opacity(0.17), location: 0.22),
            .init(color: Color(red: 200/255, green: 242/255, blue: 90/255).opacity(0.08), location: 0.42),
            .init(color: .clear, location: 0.78)],
            center: .center, startRadius: 0, endRadius: 350)
            .frame(width: 700, height: 560)
            .offset(y: -300)
            .blendMode(.screen)
            .opacity(min(max(level, 0), 0.8))
    }
}

/// 下の ふちを 硬く(iOS 26)。ドックの うしろに 字が 透けない(それより 前の OS は 黒の フェードが 受け持つ)
struct BottomHardEdgeV147: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.scrollEdgeEffectStyle(.hard, for: .bottom) } else { content }
    }
}
