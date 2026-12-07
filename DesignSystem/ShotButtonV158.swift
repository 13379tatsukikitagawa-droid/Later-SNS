import SwiftUI

// 「撮る」系の ボタン(撮影前の タグ画面の［Shoot］)。
// 段階42:光る 影(グロー)・ 呼吸する 光 ・ 流れる 光の 帯 を やめた(30fps で 描きなおし つづけて 重かった)。
// v136 以降の 押せる 物の 形:ライムの 面 + 下に 濃い ライムの 段。押すと 段の ぶん しずむ(HVLedgePress)。動きは 押した 時 だけ。

enum ShotButtonSpecV158 {
    static let height: CGFloat = 56
    /// 下の 段(押すと 2pt まで しずむ)
    static let depth: CGFloat = 5
    /// 押す 物の 字は SF Pro の 太字
    static let titleSize: CGFloat = 19
}

struct ShotButton: View {
    var title: String
    var dim = false                  // 「今日は ここまで」など(30% の うすさ)
    var haptic = true                // 撮影と 同じ 振動(.rigid(1.0)→ 0.07秒後 .light(0.6))
    var action: () -> Void

    var body: some View {
        Button { fire() } label: {
            HStack(spacing: 10) {
                // シャッターの しるし(ライムの 上の 黒 1つ だけ)
                Circle().strokeBorder(LTColor.limeInk, lineWidth: 2.5).frame(width: 22, height: 22)
                    .overlay(Circle().fill(LTColor.limeInk).frame(width: 9, height: 9))
                    .accessibilityHidden(true)
                Text(title).font(.system(size: ShotButtonSpecV158.titleSize, weight: .heavy)).tracking(0.2)
                    .foregroundStyle(LTColor.limeInk).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity).frame(height: ShotButtonSpecV158.height)
            .contentShape(Capsule())
        }
        .buttonStyle(HVLedgePress(face: LTColor.lime, ledge: LTColor.limeLo, radius: ShotButtonSpecV158.height / 2, depth: ShotButtonSpecV158.depth))
        .opacity(dim ? 0.3 : 1)
    }

    private func fire() {
        if haptic { Haptics.play(.shotFire) }   // F-Z-08:rigid 1.0 → 0.07秒 あと light 0.6(形は 今の まま。入口は 1つ)
        action()
    }
}
