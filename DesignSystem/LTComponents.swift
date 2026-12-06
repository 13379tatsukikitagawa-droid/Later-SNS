import SwiftUI

// v152 Phase 1:共通の 部品(足すだけ)。色・字・形は LTTheme の トークンだけを 使う。
// 今ある 部品:DisplayTitle / DateStamp / TagChip(LTTheme)・AvatarViewV147(PeopleV147)・ProfileHeroCardV147。ここは 仕様の 名前の 入口。

/// 人の アイコン(写真 or 頭文字 + 人の 色)。輪:ライム = 新しい ・ 点線 = まだ
typealias AvatarView = AvatarViewV147

struct LTAvatarRing: View {
    enum Kind { case none, new, pending }
    let person: PersonV147
    var size: CGFloat = 52
    var ring: Kind = .none
    var body: some View {
        AvatarViewV147(person, size: size)
            .padding(3)
            .overlay {
                switch ring {
                case .new:     Circle().strokeBorder(LTColor.lime, lineWidth: 2.5)
                case .pending: Circle().strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                case .none:    EmptyView()
                }
            }
            .accessibilityHidden(true)
    }
}

/// v152:共通の 友だち(顔 3つまで + 名前「ようこ・れな」)。人数は 出さない(F-D-15)。いない 時は 何も 出さない
/// TODO(api):共通の Friend は サーバーから 来る まで 空(空なら 行ごと 出ない)
struct MutualFriendsV152: View {
    struct Face: Identifiable { let id: String; var name: String; var avatar: UIImage? }
    let faces: [Face]
    var body: some View {
        if !faces.isEmpty {
            HStack(spacing: 6) {
                HStack(spacing: -6) {
                    ForEach(faces.prefix(3)) { f in
                        AvatarViewV147(name: f.name, id: f.id, image: f.avatar, size: 18)
                            .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 1.5))
                    }
                }
                Text(faces.prefix(3).map(\.name).joined(separator: "・") + "も" + LTCopy.wordFriend)      // 質問11 の 答えまで「友だち」
                    .font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(faces.prefix(3).map(\.name).joined(separator: "、") + "も" + LTCopy.wordFriend)
        }
    }
}

/// 申請の 行の アイコン:写真(なければ 頭文字 + 人の 色)+ ライムの 輪
struct RequestAvatarV152: View {
    let name: String
    let id: String
    var image: UIImage?
    var size: CGFloat = 48
    var body: some View {
        AvatarViewV147(name: name, id: id, image: image, size: size)
            .padding(3)
            .overlay(Circle().strokeBorder(LTColor.lime, lineWidth: 2.5))
            .accessibilityHidden(true)
    }
}

/// 主ボタン:ライム ・ 高さ 56 ・ 角 18。字は 動詞で 終える
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
        }
        .buttonStyle(LimeButtonStyle())
    }
}

/// 写真の 上・バーの 上に 浮く 丸い ガラスの ボタン(64pt が 基本 ・ 小さい 時は 44pt 以上)
struct LTGlassCircleButton: View {
    let systemImage: String
    let label: String
    var size: CGFloat = 44
    var action: () -> Void
    var body: some View {
        Button(action: { LTHaptics.tap(); action() }) {
            Image(systemName: systemImage).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white)
                .frame(width: size, height: size).lgGlass(radius: size / 2, interactive: true)
                .frame(minWidth: LTSpacing.minTap, minHeight: LTSpacing.minTap).contentShape(Circle())
        }
        .buttonStyle(PressShrinkStyle())
        .accessibilityLabel(label)
    }
}

/// チェキ:白いふちに 写真(v149 の 質感)+ 手書きの 名前。ななめに しない(傾けるのは 呼ぶ 側)
struct PolaroidCard: View {
    var image: UIImage?
    var name: String = ""
    var stamp: String? = nil
    var width: CGFloat = 240
    var textured = true                    // false = すでに 質感が かかっている 画像
    var body: some View {
        let photoW = width - 24
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let image { Image(uiImage: textured ? ChekiTexture.apply(image) : image).resizable().scaledToFill() }
                    else { Color(hex6: 0x1D1D20) }
                }
                .frame(width: photoW, height: (photoW * 4 / 3).rounded()).clipped()
                if let stamp { DateStamp(text: stamp).padding(.trailing, 12).padding(.bottom, 10) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            Text(name).font(LTFont.hand(width >= 240 ? 30 : 26)).foregroundStyle(LTColor.handInk)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).frame(height: width >= 240 ? 54 : 50)
        }
        .padding([.top, .horizontal], 12)
        .frame(width: width)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .ignore).accessibilityLabel(name.isEmpty ? "写真" : "\(name)の写真")
    }
}

#if DEBUG
/// 確認用:全部品を 並べる(Xcode の プレビュー)
struct DesignSystemPreviewV152: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                DisplayTitle(text: "Good morning")
                HStack { ForEach(AvatarHueV147.allCases, id: \.self) { h in AvatarViewV147(name: "あ", id: String(h.rawValue), image: nil, size: 36) } }
                HStack { TagChip(text: "朝型", hashColor: LTColor.tagPink); TagChip(text: "散歩", hashColor: LTColor.tagSky); TagChip(text: "カフェ", hashColor: LTColor.tagYellow) }
                DateStamp(text: "'26 11 25")
                PrimaryButton(title: "撮る", systemImage: "camera") {}
                HStack { LTGlassCircleButton(systemImage: "xmark", label: "とじる") {}; LTGlassCircleButton(systemImage: "ellipsis", label: "メニュー", size: 64) {} }
                PolaroidCard(image: nil, name: "たつき", stamp: "'26 11 25")
                HStack { ForEach(Array(LTColor.sticker.enumerated()), id: \.offset) { _, c in RoundedRectangle(cornerRadius: 11).fill(c).frame(width: 44, height: 28) } }
            }.padding(LTSpacing.gutter)
        }
        .background(LTColor.bg).preferredColorScheme(.dark)
    }
}
#Preview { DesignSystemPreviewV152() }
#endif
