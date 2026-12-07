import SwiftUI
import UIKit

// 最初の1枚の光(撮った瞬間)と、0 グループのときの GROUP 画面(若い人向けの空の画面)。

// MARK: - 最初の1枚の光

/// 月の中心から画面いっぱいに広がる光(白 → ピンク)。progress 0〜1。
/// 円のふちは、最後の色を .clear にして、四角いふちが出ないようにしている。
struct FirstShotLight: View {
    let progress: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let reach = hypot(proxy.size.width, proxy.size.height) * 2.4
            let centerY = proxy.size.height - MoonLayout.visibleHeight / 2
            let pink = Color(hex: "FF5FA2")
            ZStack {
                Circle().fill(RadialGradient(
                    stops: [
                        .init(color: .white, location: 0),
                        .init(color: .white, location: 0.72),
                        .init(color: .white.opacity(0), location: 1),
                    ],
                    center: .center, startRadius: 0, endRadius: 50
                ))
                Circle().fill(RadialGradient(
                    stops: [
                        .init(color: pink, location: 0),
                        .init(color: pink, location: 0.72),
                        .init(color: pink.opacity(0), location: 1),
                    ],
                    center: .center, startRadius: 0, endRadius: 50
                ))
                .opacity(Double(progress))
            }
            .frame(width: 100, height: 100)
            .scaleEffect(max(0.001, progress) * reach / 100)
            .position(x: proxy.size.width / 2, y: centerY)
        }
    }
}

// MARK: - 0 グループの GROUP 画面
