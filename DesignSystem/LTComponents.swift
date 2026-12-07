import SwiftUI

// v152 Phase 1:共通の 部品(足すだけ)。色・字・形は LTTheme の トークンだけを 使う。
// 今ある 部品:DisplayTitle / DateStamp / TagChip(LTTheme)・AvatarViewV147(PeopleV147)・ProfileHeroCardV147。ここは 仕様の 名前の 入口。

// 段階53:人の 丸(LTAvatar)・ チップ(LTChip)を ここに。主ボタン ・ 丸い ボタン ・ シートは LTButtons.swift、空 ・ 読みこみ ・ エラーは LTStates.swift。

// MARK: - 人の 丸

/// 人の 丸の 決まり(1つ):写真 か、名前の 1文字 + frameInitials の 色(DESIGN_SPEC 8.2)。色は uid から 毎回 同じ(端末が ちがっても 同じ)
enum LTAvatarRules {
    /// 頭文字の 地の 色(トークンの 6色 だけ)
    static let palette: [Color] = LTColor.frameInitials

    /// uid(なければ 名前)から 色の 番号。FNV-1a(AvatarHueV147.of と 同じ 計算)
    static func colorIndex(for key: String) -> Int {
        var h: UInt32 = 2_166_136_261
        for b in key.utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }
        return Int(h % UInt32(palette.count))
    }
    static func color(for key: String) -> Color { palette[colorIndex(for: key)] }

    /// 色を 決める もと:id が あれば id、なければ 名前
    static func key(name: String, id: String) -> String { id.isEmpty ? name : id }

    /// 頭文字:前後の 空白と「@」を 外した 1文字目(英字は 大文字)。名前が 空なら 空
    static func initial(_ name: String) -> String {
        var t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasPrefix("@") { t.removeFirst() }
        guard let c = t.first else { return "" }
        return String(c).uppercased()
    }
}

/// 人の 丸(小さい 所は ぜんぶ これ)。輪:new = ライム(新しい)・ pending = 点線(まだ)
struct LTAvatar: View {
    enum Ring { case none, new, pending }

    let image: UIImage?
    let initial: String
    let color: Color
    var size: CGFloat = 36
    var ring: Ring = .none

    init(name: String, id: String = "", image: UIImage? = nil, size: CGFloat = 36, ring: Ring = .none) {
        self.image = image
        initial = LTAvatarRules.initial(name)
        color = LTAvatarRules.color(for: LTAvatarRules.key(name: name, id: id))
        self.size = size
        self.ring = ring
    }
    init(_ p: PersonV147, size: CGFloat = 36, ring: Ring = .none) {
        self.init(name: p.name, id: p.id, image: p.avatar, size: size, ring: ring)
    }

    var body: some View {
        face
            .padding(ring == .none ? 0 : 3)
            .overlay {
                switch ring {
                case .new:     Circle().strokeBorder(LTColor.lime, lineWidth: 2.5)
                case .pending: Circle().strokeBorder(LTColor.hairline2, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                case .none:    EmptyView()
                }
            }
            .accessibilityHidden(true)      // 名前は となりの 字で 読む
    }

    private var face: some View {
        ZStack {
            Circle().fill(color)
            if !initial.isEmpty {
                Text(initial).font(LTFont.fixed(size * 0.42, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.5)
            }
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .frame(width: size, height: size).clipShape(Circle())
    }
}

// MARK: - チップ

/// チップ(1つ):tag = 「#」+ 字(見るだけ ・ 高さ 28)/ filter = えらぶ(押せる 所 44 ・ 見た目 36)/ status = 小さな 札(高さ 28)
struct LTChip: View {
    enum Style: Equatable {
        /// タグ。# の 色は 見るだけ = stamp ・ 押せる / えらんだ = lime(TagHashColor)
        case tag(hash: Color)
        /// えらぶ チップ。えらんだ = 白い 面 + 黒い 字
        case filter(selected: Bool)
        /// 状態の 札(「公開」など)
        case status
    }

    let text: String
    var style: Style = .tag(hash: TagHashColor.display)
    var systemImage: String? = nil

    init(_ text: String, style: Style = .tag(hash: TagHashColor.display), systemImage: String? = nil) {
        self.text = text
        self.style = style
        self.systemImage = systemImage
    }

    /// 見た目の 高さ(テストで 見る)
    static func height(_ style: Style) -> CGFloat {
        if case .filter = style { return 36 }
        return 28
    }
    /// 押せる 所の 高さ(filter だけ 44)
    static func hitHeight(_ style: Style) -> CGFloat {
        if case .filter = style { return LTSpacing.minTap }
        return height(style)
    }

    var body: some View {
        switch style {
        case .tag(let hash):
            (Text("#").foregroundColor(hash) + Text(text).foregroundColor(LTColor.ink))
                .font(LTFont.ui(13))
                .padding(.horizontal, 11)
                .frame(height: Self.height(style))
                .background(Color.white.opacity(0.07), in: Capsule())
        case .filter(let selected):
            content(ink: selected ? LTColor.bg : LTColor.ink)
                .padding(.horizontal, 14)
                .frame(height: Self.height(style))
                .background(selected ? LTColor.ink : Color.white.opacity(0.07), in: Capsule())
                .overlay { if !selected { Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1) } }
                .frame(minHeight: Self.hitHeight(style))
                .contentShape(Rectangle())
                .accessibilityAddTraits(selected ? .isSelected : [])
        case .status:
            content(ink: LTColor.ink2)
                .padding(.horizontal, 10)
                .frame(height: Self.height(style))
                .background(LTColor.surface3, in: Capsule())
        }
    }

    private func content(ink: Color) -> some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).font(LTFont.fixed(12, weight: .bold)).accessibilityHidden(true) }
            Text(text).font(LTFont.ui(13, weight: .heavy)).lineLimit(1)
        }
        .foregroundStyle(ink)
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
                HStack { ForEach(0..<6, id: \.self) { i in LTAvatar(name: "あ", id: "u\(i)", size: 36, ring: i == 0 ? .new : (i == 1 ? .pending : .none)) } }
                HStack { TagChip(text: "朝型", hashColor: LTColor.tagPink); TagChip(text: "散歩", hashColor: LTColor.tagSky); TagChip(text: "カフェ", hashColor: LTColor.tagYellow) }
                DateStamp(text: "'26 11 25")
                HStack { LTChip("すべて", style: .filter(selected: true)); LTChip("友だち", style: .filter(selected: false)); LTChip("公開", style: .status, systemImage: "globe") }
                PrimaryButton(title: "撮る", systemImage: "camera") {}
                PrimaryButton(title: "撮る", kind: .white, size: .hero) {}
                PrimaryButton(title: "あとで", kind: .gray) {}
                HStack { LTCloseButton {}; LTBackButton {}; LTCircleButton(systemImage: "ellipsis", label: "メニュー", style: .glass) {} }
                LTSheetHeader(title: "友だちをよぶ", subtitle: "リンクを送ると、すぐ友だちになれます") {}
                Button {} label: { Text("段のあるボタン").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.limeInk).padding(.horizontal, 20).frame(height: 50) }
                    .buttonStyle(.lt(.ledge(face: LTColor.lime, ledge: LTColor.limeLo)))
                LTEmpty(text: "まだありません") { PrimaryButton(title: "撮る") {} }
                LTErrorRow {}
                PolaroidCard(image: nil, name: "たつき", stamp: "'26 11 25")
                HStack { ForEach(Array(LTColor.sticker.enumerated()), id: \.offset) { _, c in RoundedRectangle(cornerRadius: 11).fill(c).frame(width: 44, height: 28) } }
            }.padding(LTSpacing.gutter)
        }
        .background(LTColor.bg).preferredColorScheme(.dark)
    }
}
#Preview { DesignSystemPreviewV152() }
#endif
