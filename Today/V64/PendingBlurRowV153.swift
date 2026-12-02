import SwiftUI

/// 「まだ」の Friend の 行:ぼかした 小さな 写真(24×32 を さらに 20pt ぼかす)+ 白い くもり(3.6秒で 息を する)。
/// 撮った 時刻は 出さない。FriendsTabV110 の「まだ」の 行に 差しこむ 部品(差しこみは B2。今は Mac の 確認画面だけで 使う)
struct PendingBlurRowV153<Trailing: View>: View {
    let name: String
    let avatar: UIImage?
    let blur: UIImage?
    var place: String = ""
    /// 右の ボタン(チャット など。なければ 何も 出さない)
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if let blur {
                    Image(uiImage: blur).resizable().scaledToFill().blur(radius: 20, opaque: true)
                } else {
                    Color(hex: "1B1C1F")
                }
                Color.white.opacity(breathe ? 0.30 : 0.14)             // 白い くもり
            }
            .frame(width: 54, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(Typo.ui(700, 14)).foregroundStyle(.white).lineLimit(1)
                Text(place.isEmpty ? "まだ ひらいていない" : "\(place) ・ まだ ひらいていない").font(Typo.ui(500, 11.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name)、まだひらいていない")
        .onAppear { guard !reduceMotion else { return }; withAnimation(.easeInOut(duration: 3.6).repeatForever(autoreverses: true)) { breathe = true } }
    }
}

extension PendingBlurRowV153 where Trailing == EmptyView {
    init(name: String, avatar: UIImage?, blur: UIImage?, place: String = "") {
        self.init(name: name, avatar: avatar, blur: blur, place: place, trailing: { EmptyView() })
    }
}
