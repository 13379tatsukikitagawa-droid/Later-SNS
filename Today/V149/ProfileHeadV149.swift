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
    /// v161:頭は「カバー + 文字ブロック + A 文字の輪」(ProfileCoverHeadV161)。前の ななめの チェキ・テープ・タグの シール・SHOTS / KEPT の 箱は 置きかえた
    /// (段階57:前の ProfileIdentityV152 ・ TagStickerV149 は 消した)。編集 ・ 送る ・ QR ・ 読む の タイルは カバーの 下
    let model: ProfileCoverModelV161
    var scrollY: CGFloat = 0
    var developToken = 0
    var onPhoto: () -> Void, onQR: () -> Void, onEdit: () -> Void, onShare: () -> Void, onScan: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ProfileCoverHeadV161(model: model, scrollY: scrollY, developToken: developToken, onAvatar: onPhoto)   // F-E-04:「カバー」は 上の バーの 歯車の 列(ProfileV143View)

            HStack(spacing: 8) {                                                   // 4つの四角(80pt)。段階57:v132 の 順(編集 ・ 送る = ライム ・ QR ・ 読む)
                TileV149(LTCopy.s54ProfileEdit, "pencil", action: onEdit)
                TileV149(LTCopy.s54ProfileShare, "square.and.arrow.up", lime: true, action: onShare)   // 友だちを ふやす 動きが 主役(ライムは これ 1つ)
                TileV149("QR", "qrcode", action: onQR)
                TileV149(LTCopy.s54ProfileScan, "viewfinder", action: onScan)                         // v148 の QR の読み取り
            }
            .padding(.horizontal, 20).padding(.top, 22)
        }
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
                Image(systemName: icon).font(LTFont.fixed(22, weight: .semibold))
                Text(title).font(LTFont.ui(14, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(lime ? LTColor.limeInk : .white)
            .frame(maxWidth: .infinity).frame(height: 80)
            .background(lime ? LTColor.lime : LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(lime ? Color.clear : LTColor.hairline))
        }
        .buttonStyle(.lt(.card))      // 振動は 呼ぶ 側(前と 同じ)。段階83:呼ぶ 側が 鳴らさなければ tick
        .accessibilityLabel(["QR": String(localized: "QRを見せる"), LTCopy.s54ProfileEdit: String(localized: "プロフィールを編集"), LTCopy.s54ProfileShare: String(localized: "プロフィールを送る"), LTCopy.s54ProfileScan: String(localized: "QRを読む")][title] ?? title)      // 段階54:四角の 字が 日本語に なった ので 引く 名前も 合わせる
    }
}
