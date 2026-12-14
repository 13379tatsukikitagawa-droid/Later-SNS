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
                .ltText(.buttonSmall)            // S118H:13 太字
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
            Text(text).ltText(.buttonSmall).lineLimit(1)
        }
        .foregroundStyle(ink)
    }
}

// MARK: - 人の 行(段階57)

/// 人の 行の 決まり(大きさ ・ 経った 時間の 言い方)。Friends ・ 検索 ・ お知らせ ・ フォロワーで 同じ
enum PersonRowRules {
    static let minHeight: CGFloat = 64
    static let avatarSize: CGFloat = 44
    /// S118H:BeReal の 名前(`LTText.name` 14 semibold)と 補足(`caption` 13 ふつう)
    static let nameSize: CGFloat = LTText.name.size
    static let subSize: CGFloat = LTText.caption.size
    /// 右の 動きの ボタン:見た目の 高さ(押せる 所は 44)
    static let actionHeight: CGFloat = 40

    /// 経った 時間(日本語):1分 未満 =「たった今」・「3分前」・「2時間前」・「3日前」。先の 時刻(時計の ずれ)も「たった今」
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let s = Int(now.timeIntervalSince(date))
        if s < 60 { return LTCopy.s57AgoNow }
        if s < 3600 { return LTCopy.s57AgoM(n: "\(s / 60)") }
        if s < 86_400 { return LTCopy.s57AgoH(n: "\(s / 3600)") }
        return LTCopy.s57AgoD(n: "\(s / 86_400)")
    }

    /// 段階57 の レビュー(きまり③ ライムの 面は 1かたまりに 1つ):行が 何本 あっても、ライムは かたまりの いちばん 上の 行の 動き だけ。
    /// のこりの 行は 同じ 形の 2番目(gray)。上の 行が 済むと 次の 行が ライムに なる
    static func actionKind(isFirst: Bool) -> PersonRowActionLabel.Kind { isFirst ? .lime : .gray }
    /// ライムに する 行(並びの いちばん 上。無ければ nil)
    static func limeID<ID>(_ ids: [ID]) -> ID? { ids.first }
}

/// 段階82:人の 行の 字の 大きさ(S118H:ふつう = 名前 14 / 補足 13 ・ お知らせ = 名前 14 / 本文 15)。並べる 側が `.environment(\.personRowMetrics, .inbox)` で 変える
struct PersonRowMetrics: Equatable {
    var nameSize: CGFloat
    var subSize: CGFloat
    var minHeight: CGFloat
    static let standard = PersonRowMetrics(nameSize: PersonRowRules.nameSize, subSize: PersonRowRules.subSize, minHeight: PersonRowRules.minHeight)
    static let inbox = PersonRowMetrics(nameSize: LTText.name.size, subSize: LTText.body.size, minHeight: 72)
}

private struct PersonRowMetricsKey: EnvironmentKey { static let defaultValue = PersonRowMetrics.standard }
extension EnvironmentValues {
    var personRowMetrics: PersonRowMetrics {
        get { self[PersonRowMetricsKey.self] }
        set { self[PersonRowMetricsKey.self] = newValue }
    }
}

/// 人の 行(1つ):顔(LTAvatar 44)・ 名前(16 heavy ink)・ 下の 1行(12.5 ink2)・ 共通の 友だちの 顔 ・ 右に 動き 1つ。
/// 地は ぬらない(並べる 側が 線で 区切る)。onTap が あれば 左の かたまりを 押せる(.lt(.button))
struct PersonRow<Trailing: View>: View {
    let name: String
    var id: String = ""
    var image: UIImage? = nil
    /// 名前の 字を 呼ぶ 側で 作る 時(検索の 一致を 強める など)。nil = name
    var nameText: Text? = nil
    var sub: String? = nil
    /// 3行目(Friends の おすすめ:「申請・2時間前」「共通の友だちがいます」)。数は 入れない
    var note: String? = nil
    var mutual: [MutualFriendsV152.Face] = []
    var ring: LTAvatar.Ring = .none
    var avatarSize: CGFloat = PersonRowRules.avatarSize
    /// 行を 押した 時(プロフィール)。nil = 押せない
    var onTap: (() -> Void)? = nil
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.personRowMetrics) private var metrics

    var body: some View {
        HStack(spacing: LTSpacing.m) {
            if let onTap {
                Button(action: onTap) { identity }
                    .buttonStyle(.lt(.button))
                    .accessibilityHint(LTCopy.s57FriendsMenuProfile)
            } else {
                identity
            }
            trailing()
        }
        .frame(minHeight: metrics.minHeight)
    }

    private var identity: some View {
        HStack(spacing: LTSpacing.m) {
            LTAvatar(name: name, id: id, image: image, size: avatarSize, ring: ring)
            VStack(alignment: .leading, spacing: 2) {
                (nameText ?? Text(name)).font(LTFont.ui(metrics.nameSize, weight: LTText.name.weight)).foregroundStyle(LTColor.ink)      // S118H:BeReal の 名前(semibold)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if let sub, !sub.isEmpty {
                    Text(sub).font(LTFont.ui(metrics.subSize, weight: .regular)).foregroundStyle(LTText.secondaryInk).lineLimit(1).minimumScaleFactor(0.85)
                }
                if let note, !note.isEmpty {
                    Text(note).font(LTFont.ui(metrics.subSize, weight: .regular)).foregroundStyle(LTText.secondaryInk).lineLimit(1).minimumScaleFactor(0.85)
                }
                if !mutual.isEmpty { MutualFriendsV152(faces: mutual, facesOnly: true).padding(.top, 2) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension PersonRow where Trailing == EmptyView {
    init(name: String, id: String = "", image: UIImage? = nil, sub: String? = nil, ring: LTAvatar.Ring = .none, onTap: (() -> Void)? = nil) {
        self.init(name: name, id: id, image: image, sub: sub, ring: ring, onTap: onTap) { EmptyView() }
    }
}

/// 人の 行の 右の ボタンの 見た目(カプセル ・ 高さ 40 ・ 押せる 所 44)。lime = この 行の ライム 1つ ・ gray = 2番目 ・ outline = 線 だけ。
/// busy = 返事を 待つ 間(字を 消して ぐるぐる)。押した 時の 形は 呼ぶ 側の `.buttonStyle(.lt(.button))`
struct PersonRowActionLabel: View {
    /// white = Friends の おすすめ(BeReal の 白い カプセル ・ 行に 1つ ・ ライムを 使わない)
    enum Kind: Equatable { case lime, gray, outline, white }
    let title: String
    var kind: Kind = .lime
    /// 字の 左の 小さな 印(white の ✓ ・ ＋)
    var systemImage: String? = nil
    var busy = false
    /// busy の 時の ぐるぐるを ここで 出すか(FriendActionButtonV165 の 中は あちらが 出すので false)
    var spinner = true

    private var ink: Color { kind == .lime ? LTColor.limeInk : (kind == .white ? LTColor.bg : LTColor.ink) }
    private var fill: Color {
        // S116E:灰は 白 12%(板の 上でも 黒の 上でも 見える ・ ふちの 線 なし)
        switch kind { case .lime: LTColor.lime; case .white: LTColor.ink; case .gray: Color.white.opacity(0.12); case .outline: Color.clear }
    }

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).font(LTFont.fixed(13, weight: .bold)).accessibilityHidden(true) }
            Text(title).ltText(.buttonSmall).lineLimit(1).fixedSize()      // S118H:BeReal の 小さな ボタン(「オンにする」13 太字)
        }
            .opacity(busy ? 0 : 1)
            .foregroundStyle(ink)
            .padding(.horizontal, kind == .white ? 14 : 16).frame(minWidth: 64, minHeight: kind == .white ? 36 : PersonRowRules.actionHeight)
            .background(fill, in: Capsule())
            .overlay { if kind == .outline { Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1) } }      // S116E:灰は 塗り だけ(ふちの 線 なし)
            .overlay { if busy && spinner { ProgressView().controlSize(.small).tint(ink) } }
            .frame(minHeight: LTSpacing.minTap).contentShape(Rectangle())
    }
}

/// 人の 行の 右はしの ×(字の ない 細い × ・ 押せる 所は 44)。Friends の おすすめで 外す / 断る
struct PersonRowDismissButton: View {
    let label: String
    var haptic: LTHaptics.Moment? = .tap
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(LTFont.fixed(14, weight: .semibold)).foregroundStyle(LTColor.ink3)
                .frame(width: LTSpacing.minTap, height: LTSpacing.minTap).contentShape(Rectangle())
        }
        .buttonStyle(LTPressStyle(.icon, haptic: haptic))
        .accessibilityLabel(label)
    }
}

/// v152:共通の 友だち(顔 3つまで + 名前「ようこ・れな」)。人数は 出さない(F-D-15)。いない 時は 何も 出さない
/// 段階57:facesOnly = 顔 だけ(行の 中で 名前が とちゅうで 切れない)。読み上げは どちらも 名前
/// TODO(api):共通の Friend は サーバーから 来る まで 空(空なら 行ごと 出ない)
struct MutualFriendsV152: View {
    struct Face: Identifiable { let id: String; var name: String; var avatar: UIImage? }
    let faces: [Face]
    var facesOnly = false
    var body: some View {
        if !faces.isEmpty {
            HStack(spacing: 6) {
                HStack(spacing: -6) {
                    ForEach(faces.prefix(3)) { f in
                        LTAvatar(name: f.name, id: f.id, image: f.avatar, size: 18)
                            .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 1.5))
                    }
                }
                if !facesOnly {
                    Text(String(localized: "\(faces.prefix(3).map(\.name).joined(separator: LTLang.isEnglish ? ", " : "・"))も友達"))      // 質問11 の 答えまで「友だち」
                        .ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(faces.prefix(3).map(\.name).joined(separator: LTLang.isEnglish ? ", " : "、"))も友達"))
        }
    }
}

/// 申請の 行の アイコン:写真(なければ 頭文字 + 人の 色)。段階57:ライムの 輪を やめた(ライムは［承認する］1つ)
struct RequestAvatarV152: View {
    let name: String
    let id: String
    var image: UIImage?
    var size: CGFloat = 48
    var body: some View {
        LTAvatar(name: name, id: id, image: image, size: size)
    }
}

/// チェキ:白いふちに 写真(v149 の 質感)+ 名前。ななめに しない。S117G:名前は 手書きを やめ SF の semibold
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
            Text(name).font(LTFont.fixed(width >= 240 ? 20 : 17, weight: .semibold)).foregroundStyle(LTColor.handInk)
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
                HStack { LTChip("すべて", style: .filter(selected: true)); LTChip("友達", style: .filter(selected: false)); LTChip("公開", style: .status, systemImage: "globe") }
                PrimaryButton(title: "撮る", systemImage: "camera") {}
                PrimaryButton(title: "撮る", kind: .white, size: .hero) {}
                PrimaryButton(title: "あとで", kind: .gray) {}
                HStack { LTCloseButton {}; LTBackButton {}; LTCircleButton(systemImage: "ellipsis", label: "メニュー", style: .glass) {} }
                LTSheetHeader(title: "友達を招待", subtitle: "リンクを送ると、すぐ友達になれます") {}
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
