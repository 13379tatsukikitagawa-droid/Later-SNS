// ProfileHeadV149.swift — Lattag v149
// プロフィールの頭を「前の形」にもどす（スクショ 000_ref_old_profile_you_liked.png が見本。170〜173 が v149 のモック）
//   ななめのチェキ＋ライムのテープ＋まわりにタグのシール → 大きな名前 → SINCE → 記録（SHOTS・KEPT）→ QR・EDIT・SHARE・SCAN
//   その下は v148 のまま：Friends → Pinned（3枚の列）→ Memories（この14日）→ ぜんぶ見る
// ・DAY STREAK（連続記録）は出さない（「毎日撮らないと」の疲れになるので）
// ・@ID はページに出さず、上のバーにいつも出す（v148 の「ページの @ID がバーに入ってから」はやめる）
// ・「ななめにしない」のルールは、プロフィールの頭だけ外す（チェキ・テープ・シール）。ほかの画面はまっすぐのまま
// ・チェキの写真には「チェキの質感」（ChekiTexture.swift）。写真を変えた時だけ現像（v145 の DevelopEngine）
// 名前（Person・ProfileTag・LTColor など）は今のアプリの物に合わせる。数字と順番と動きはモックにそろえる

import SwiftUI

struct ProfileHeadV149: View {
    let name: String
    let initial: String
    let hue: AvatarHueV147
    let photo: UIImage?                 // 元の写真（質感は表示の時にかける）
    let tags: [String]                  // 3つまで（# なし）
    let since: Date
    let shots: Int, kept: Int           // 自分の記録だけ。フォロー・Friend・ピンの数は出さない
    var developing: Bool                // 写真を変えて保存した直後だけ true
    var onPhoto: () -> Void, onQR: () -> Void, onEdit: () -> Void, onShare: () -> Void, onScan: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ProfileIdentityV152(name: name, initial: initial, hue: hue, photo: photo, tags: tags, since: since, tape: LTColor.lime, developing: developing,
                                showPhotoChip: true, onPhoto: onPhoto)

            HStack(spacing: 0) {                                                   // 記録：2つだけ
                stat(shots, "SHOTS")
                Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
                stat(kept, "KEPT")
            }
            .frame(height: 78)
            .background(Color(white: 0.043), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.08)))
            .padding(.horizontal, 20).padding(.top, 18)

            HStack(spacing: 8) {                                                   // 4つの四角（80pt）
                TileV149("QR", "qrcode", lime: true, action: onQR)
                TileV149("EDIT", "pencil", action: onEdit)
                TileV149("SHARE", "square.and.arrow.up", action: onShare)
                TileV149("SCAN", "viewfinder", action: onScan)                         // v148 の QR の読み取り
            }
            .padding(.horizontal, 20).padding(.top, 12)
        }
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(spacing: 6) {
            Text("\(n)").font(LTFont.display(36)).foregroundStyle(LTColor.ink).contentTransition(.numericText())
            Text(label).font(.system(size: 11, weight: .heavy)).tracking(1.3).foregroundStyle(LTColor.ink2)
        }
        .frame(maxWidth: .infinity)
    }
}

/// v152:自分と 相手で 同じ 頭(ななめの チェキ・テープ・タグの シール・大きな 名前・SINCE)。テープの 色だけが 関係で かわる
/// (自分 = ライム ・ Friend = ライム ・ 申請中 / まだ = 白)。@ID は 呼ぶ 側が 下に 足す
struct ProfileIdentityV152: View {
    let name: String
    let initial: String
    let hue: AvatarHueV147
    let photo: UIImage?
    let tags: [String]
    let since: Date?
    var tape: Color = LTColor.lime
    var developing = false
    var showPhotoChip = false
    var ring: ProfileHeroCardV147.Ring = .none
    var onPhoto: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                ProfileHeroCardV147(name: name, initial: initial, hue: hue, photo: photo.map(ChekiTexture.apply),
                                photoDate: nil, ring: ring, width: 240, develop: developing, action: onPhoto)
                    .overlay(alignment: .bottomTrailing) { if showPhotoChip { photoChip.padding(.trailing, 22).padding(.bottom, 70) } }
                    .rotationEffect(.degrees(-2.4))
                    .shadow(color: .black.opacity(0.95), radius: 25, y: 26)
                // テープ(104×26・+3°・82%)。色は 関係で かわる(白 → ライム を アニメ)
                Rectangle().fill(tape.opacity(0.82))
                    .frame(width: 104, height: 26).rotationEffect(.degrees(3))
                    .offset(x: 12, y: -13).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                    .animation(.easeInOut(duration: 0.5), value: tape)
                    .accessibilityHidden(true)
                ForEach(Array(tags.prefix(3).enumerated()), id: \.offset) { i, t in
                    TagStickerV149(text: t, style: TagStickerV149.styles[i]).offset(TagStickerV149.offsets[i])
                }
                .accessibilityHidden(true)
            }
            .frame(width: 240, height: 354)
            .padding(.top, 22)

            Text(name)
                .font(.system(size: 50, weight: .black))
                .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.61)], startPoint: UnitPoint(x: 0.5, y: 0.3), endPoint: .bottom))
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 30).padding(.horizontal, 20)
            if let since {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("SINCE").font(.system(size: 11, weight: .heavy)).tracking(1.8).foregroundStyle(LTColor.ink2)
                    Text(since.formatted(.dateTime.month(.abbreviated).year().locale(Locale(identifier: "en_US")))).font(.system(size: 20, weight: .semibold)).foregroundStyle(LTColor.lime)
                }
                .padding(.top, 8)
            }
        }
    }

    private var photoChip: some View {
        Label("写真", systemImage: "camera").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
            .padding(.horizontal, 10).frame(height: 28)
            .background(.ultraThinMaterial.opacity(0.9), in: Capsule()).environment(\.colorScheme, .dark)
            .allowsHitTesting(false)
    }
}

struct TagStickerV149: View {
    struct Style { let bg: Color; let fg: Color; let angle: Double }
    static let styles: [Style] = [
        .init(bg: Color(hex6: 0xC8F25A), fg: Color(hex6: 0x111111), angle: -6),   // 左上
        .init(bg: Color(hex6: 0xEE5E9C), fg: .white, angle: 5),                   // 右
        .init(bg: Color(hex6: 0x9ED8FF), fg: Color(hex6: 0x111111), angle: -3),    // 左下
    ]
    // チェキ（240×354）の左上を基準にした位置。モック：left -46/top 20、right -50/top 86、left -54/top 252
    static let offsets: [CGSize] = [CGSize(width: -120 + 2, height: 20), CGSize(width: 116, height: 86), CGSize(width: -122, height: 252)]
    let text: String
    let style: Style
    var body: some View {
        Text("#" + text)
            .font(.system(size: 17, weight: .black)).foregroundStyle(style.fg).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 112)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(style.bg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 0, y: 4)                 // 下に 4pt のかげ（シールの厚み）
            .shadow(color: .black.opacity(0.6), radius: 9, y: 8)
            .rotationEffect(.degrees(style.angle))
    }
}

private struct TileV149: View {
    let title: String, icon: String
    var lime = false
    var action: () -> Void
    init(_ title: String, _ icon: String, lime: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.lime = lime; self.action = action
    }
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 22, weight: .semibold))
                Text(title).font(LTFont.display(15)).tracking(0.9)
            }
            .foregroundStyle(lime ? LTColor.limeInk : .white)
            .frame(maxWidth: .infinity).frame(height: 80)
            .background(lime ? LTColor.lime : Color(white: 0.043), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(lime ? 0 : 0.08)))
        }
        .buttonStyle(PressScaleV147(scale: 0.95))
        .accessibilityLabel(["QR": "QRを見せる", "EDIT": "プロフィールを編集", "SHARE": "プロフィールを送る", "SCAN": "QRを読む"][title] ?? title)
    }
}
