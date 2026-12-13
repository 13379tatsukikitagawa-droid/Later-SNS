import SwiftUI

// v105 F05 → 段階57:友だちの カード = Friends の 行を 長押しした 時の 早見(contextMenu の preview)。
// 押す 物は 置かない(押す 物は 早見の 下の メニュー:プロフィール ・ Trip に 誘う ・ ブロック ・ 通報)。とじる ・ 振動 ・ 点めつも なし(出し入れは システム)。
// 地は 1色(LTColor.surface1)・ チェキは カードの 中(負の offset を 使わない)・ ライムは チェキの テープ 1つ ・ 字は 日本語。
// @ID と「〜から」は プロフィールに 1回 だけ(ここには 出さない ・ くりかえさない)。

struct FriendCardV82Sheet: View {
    let name: String
    /// 頭文字の 色を 決める もと(uid)。空なら 名前
    var id: String = ""
    var avatar: UIImage?
    var tag: String?
    var city: String?
    /// 共通の 友だち(顔 + 名前「りこ・れなも友だち」・ 人数は 出さない ・ いなければ 出さない)
    var mutual: [MutualFriendsV152.Face] = []
    var times: [String]
    var mosaics: [UIImage?]

    private var shot: Bool { !times.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: LTSpacing.l) {
            HStack(alignment: .center, spacing: LTSpacing.l) {
                cheki
                VStack(alignment: .leading, spacing: LTSpacing.s) {
                    Text(name).font(LTFont.ui(30, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)
                    LTChip(shot ? LTCopy.s57CardCount(n: "\(times.count)") : LTCopy.s57FriendsNotYet, style: .status, systemImage: shot ? "camera.fill" : nil)
                    if tag != nil || city != nil {
                        HStack(spacing: 6) {
                            if let tag { sticker("#\(tag)", LTColor.tagPink) }
                            if let city { sticker(city, LTColor.tagSky) }
                        }
                    }
                    if !mutual.isEmpty { MutualFriendsV152(faces: mutual) }
                }
                Spacer(minLength: 0)
            }
            today
        }
        .padding(LTSpacing.l)
        .frame(width: 340)
        .background(LTColor.surface1)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    // MARK: チェキ(幅 120 ・ まっすぐ(S116A:写真は 傾けない)・ テープ = ライム 1つ)

    private var cheki: some View {
        VStack(spacing: 0) {
            ZStack {
                if let a = avatar { Image(uiImage: a).resizable().scaledToFill() }
                else { LTAvatarRules.color(for: LTAvatarRules.key(name: name, id: id)).overlay(Text(LTAvatarRules.initial(name)).font(LTFont.fixed(44, weight: .heavy)).foregroundStyle(LTColor.ink)) }
            }
            .frame(width: 104, height: 104).clipped().padding(.top, 8)
            Text(name).font(LTFont.fixed(14, weight: .semibold)).foregroundStyle(LTColor.handInk).lineLimit(1).minimumScaleFactor(0.6)   // S117G:手書きを やめ SF
                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 8).frame(height: 32)
        }
        .frame(width: 120)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: LTRadius.cheki / 2, style: .continuous))
        .overlay(alignment: .top) {
            Rectangle().fill(LTColor.lime.opacity(0.85)).frame(width: 48, height: 16)
                .alignmentGuide(.top) { $0[VerticalAlignment.center] }            // テープは 上の ふちに かかる(offset を 使わない)
        }
        .padding(.vertical, 10)
        .accessibilityHidden(true)
    }

    private func sticker(_ t: String, _ c: Color) -> some View {
        Text(t).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.limeInk).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 28)
            .background(c, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    // MARK: 今日(3つの 枠 ・ のって いれば 鍵の ぼかし ・ 空きは 点線 + 番号)

    private var today: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LTCopy.s57CardToday).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
            HStack(spacing: LTSpacing.s) {
                ForEach(0..<3, id: \.self) { i in
                    if times.indices.contains(i) { lockedSlot(i) } else { LTEmptySlot(number: i + 1) }
                }
            }
            Text(LTCopy.s54RuleOpen).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
    }

    private func lockedSlot(_ i: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Color.clear.aspectRatio(3.0 / 4.0, contentMode: .fit).frame(maxWidth: .infinity)
            .overlay {
                ZStack(alignment: .bottomLeading) {
                    if let m = mosaics[safe: i] ?? nil { Image(uiImage: m).resizable().scaledToFill().blur(radius: 10) } else { LTColor.surface3 }
                    if !times[i].isEmpty { Text(times[i]).font(LTFont.stamp(12)).foregroundStyle(LTColor.stamp).padding(6) }
                    Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 24, height: 24).background(LTColor.bg.opacity(0.5), in: Circle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .clipShape(shape)
    }
}
