import SwiftUI

// F-Z-16(段階18):アプリの 中の # の 印は アプリアイコンの 平らな 絵 1つ(Assets の `AppIconShare`・角丸 size × 0.224 continuous)。
// 前の つやの ある 3D の ライムの 玉(HashLensView)は 消した。v164 の カードの 印 ・ v169 の［撮って招待］の 絞りは べつ(変えない)。

struct LTAppMark: View {
    var size: CGFloat = 64
    /// 撮れない 時(撮りきった など):同じ 角丸の 形に 鍵(平ら)
    var locked = false

    static func cornerRadius(_ size: CGFloat) -> CGFloat { size * 0.224 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius(size), style: .continuous)
        ZStack {
            if locked {
                shape.fill(Color.white.opacity(0.06))
                shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1.2)
                Image(systemName: "lock.fill").font(LTFont.fixed(size * 0.3, weight: .semibold)).foregroundStyle(LTColor.ink2)
            } else {
                Image("AppIconShare").resizable().scaledToFit().clipShape(shape)
            }
        }
        .frame(width: size, height: size)
        .contentShape(shape)
        .accessibilityHidden(true)          // 名前は 押せる 物(ボタン)の 方で つける
    }
}

/// F-Z-16:押せる 大きな 印(GOOD MORNING の「撮るとひらく」)。下に ライムの 影の 段が あり、押すと 段の 高さ だけ しずむ
/// 段階83:action が 何も 鳴らさなかった 時 だけ 小さな tick(LTPressRules.fire)
struct LTAppMarkSinkStyle: PrimitiveButtonStyle {
    var size: CGFloat
    var depth: CGFloat = 5
    var haptic: LTHaptics.Moment? = .tap

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: LTAppMark.cornerRadius(size), style: .continuous)
        return configuration.ltTap(haptic) { label, pressed in
            label
                .offset(y: pressed ? depth : 0)
                .background(alignment: .top) { shape.fill(LTColor.limeLo).frame(width: size, height: size).offset(y: depth) }
                .padding(.bottom, depth)
                .animation(.easeOut(duration: 0.1), value: pressed)
        }
    }
}
