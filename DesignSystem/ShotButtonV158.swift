import SwiftUI

// 「撮る」系の ボタン(撮影前の タグ画面の 書く 箱の 右下)。
// 段階42:光る 影(グロー)・ 呼吸する 光 ・ 流れる 光の 帯 を やめた(30fps で 描きなおし つづけて 重かった)。
// 段階49(白黒):色を 足さない。タグが ない 時 =「つけずに撮る」(灰色の 面 + 白い 字)・
// タグが ある 時 =［Shoot］(白い 面 + 黒い 字 + シャッターの しるし)。どちらも 下に 段が あり 押すと しずむ(HVLedgePress)。動きは 押した 時 だけ。

enum ShotButtonSpecV158 {
    static let height: CGFloat = 48
    /// 下の 段(押すと 2pt まで しずむ)
    static let depth: CGFloat = 4
    /// 押す 物の 字は SF Pro の 太字
    static let titleSize: CGFloat = 16
    static let radius: CGFloat = 18
}

struct ShotButton: View {
    var title: String
    /// タグが ない 時の 灰色の 形(「つけずに撮る」)
    var bare = false
    var dim = false                  // 「今日は ここまで」など(30% の うすさ)
    var haptic = true                // 撮影と 同じ 振動(.rigid(1.0)→ 0.07秒後 .light(0.6))
    var action: () -> Void

    var body: some View {
        Button { fire() } label: {
            HStack(spacing: 8) {
                if !bare {
                    // シャッターの しるし(白い 面の 上の 黒 1つ だけ)
                    Circle().strokeBorder(LTColor.bg, lineWidth: 2).frame(width: 18, height: 18)
                        .overlay(Circle().fill(LTColor.bg).frame(width: 7, height: 7))
                        .accessibilityHidden(true)
                }
                Text(title).font(.system(size: ShotButtonSpecV158.titleSize, weight: .heavy)).tracking(0.2)
                    .foregroundStyle(bare ? LTColor.ink : LTColor.bg).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, bare ? 18 : 22)
            .frame(minWidth: 44).frame(height: ShotButtonSpecV158.height)
            .contentShape(RoundedRectangle(cornerRadius: ShotButtonSpecV158.radius, style: .continuous))
        }
        .buttonStyle(HVLedgePress(face: bare ? LTColor.surface4 : LTColor.ink, ledge: bare ? LTColor.bg : LTColor.ink3,
                                  radius: ShotButtonSpecV158.radius, depth: ShotButtonSpecV158.depth,
                                  haptic: haptic ? .tap : nil))   // 段階83:haptic = false(振動は 撮れた 時)では 何も 足さない
        .opacity(dim ? 0.3 : 1)
    }

    private func fire() {
        if haptic { Haptics.play(.shotFire) }   // F-Z-08:rigid 1.0 → 0.07秒 あと light 0.6(形は 今の まま。入口は 1つ)
        action()
    }
}
