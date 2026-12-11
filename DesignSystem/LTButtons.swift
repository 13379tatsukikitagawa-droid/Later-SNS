import SwiftUI

// 段階53(2-A):ボタン ・ 丸い ボタン ・ シートの 頭 ・ 上の バー ・ シートの 形。色 ・ 字 ・ 形は LTTheme の トークン だけ。
//  主ボタン(DESIGN_SPEC 8.1):1かたまりに 1つ。ライムは 押せる 物 だけ ・ 1かたまりに 1つ(CLAUDE.md v119 ③)。
//  丸い ボタン:見た目 40 ・ 押せる 所 48(8.1 ・ 8.6)。アイコン だけの ボタンには 読み上げの 名前を かならず つける。
//  シート(8.3):中身の 高さ ・ 地は LTColor.sheet の 1色(material に しない)・ 上の 角丸 34 ・ システムの つまみ。

// MARK: - 主ボタン

/// 主ボタンの 色。ライム = 1かたまりに 1つ ・ 白 = 白黒の 画面(撮る 流れ)・ 灰 = 2番目(主ボタンの となり)
enum PrimaryButtonKind: CaseIterable {
    case lime, white, gray

    /// 段階66:まだ 押せない 主ボタンは 灰(うすい ライムに しない)。押せる 時 だけ ライム(`.disabled` は 呼ぶ 側)
    static func lime(if enabled: Bool) -> PrimaryButtonKind { enabled ? .lime : .gray }
}

/// 主ボタンの 大きさ。regular = 高さ 56 ・ 角丸 18(のせる ・ つぎへ)/ hero = 高さ 62 ・ カプセル(画面に 1つの 大きな ボタン)
enum PrimaryButtonSize: CaseIterable {
    case regular, hero

    /// 最低の 高さ(字が 大きく なったら のびる)
    var height: CGFloat { self == .hero ? 62 : 56 }
    /// 角丸(hero は 高さの 半分 = カプセル)
    var cornerRadius: CGFloat { self == .hero ? 31 : LTRadius.button }
    var fontSize: CGFloat { self == .hero ? 17.5 : 16 }
    /// 字間(hero は 0.06em)
    var tracking: CGFloat { self == .hero ? 17.5 * 0.06 : 0 }
}

/// 主ボタンの 形(色 ・ 大きさ ・ 押すと 0.97 ・ 振動 1回)。
/// 振動は 押された 時(action)だけ ・ 取り消した 押しでは 鳴らさない(LTPressStyle と 同じ 作り:PrimitiveButtonStyle の 中に Button)
struct PrimaryButtonStyle: PrimitiveButtonStyle {
    var kind: PrimaryButtonKind = .lime
    var size: PrimaryButtonSize = .regular
    /// 押された 時の 振動(nil = action で 鳴らす)
    var haptic: LTHaptics.Moment? = .tap

    /// 面の 色 ・ 字の 色(テストで 見る)
    static func face(_ kind: PrimaryButtonKind) -> Color {
        switch kind {
        case .lime: return LTColor.lime
        case .white: return LTColor.ink
        case .gray: return LTColor.surface3
        }
    }
    static func ink(_ kind: PrimaryButtonKind) -> Color {
        switch kind {
        case .lime: return LTColor.limeInk
        case .white: return LTColor.bg
        case .gray: return LTColor.ink
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            LTPressRules.fire(haptic: haptic) { configuration.trigger() }
        } label: {
            configuration.label
        }
        .buttonStyle(PrimaryButtonLook(kind: kind, size: size))
    }
}

/// 主ボタンの 見た目 だけ(振動は PrimaryButtonStyle の action で 鳴らす)
private struct PrimaryButtonLook: ButtonStyle {
    let kind: PrimaryButtonKind
    let size: PrimaryButtonSize

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
        return configuration.label
            .font(LTFont.ui(size.fontSize, weight: .heavy))
            .tracking(size.tracking)
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(PrimaryButtonStyle.ink(kind))
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: size.height)
            .background(PrimaryButtonStyle.face(kind), in: shape)
            .overlay { if kind == .gray { shape.strokeBorder(LTColor.hairline2, lineWidth: 1) } }
            .shadow(color: kind == .lime ? LTColor.lime.opacity(0.45) : .clear, radius: 13, y: 8)
            .contentShape(shape)
            .modifier(LTPressLookBody(pressed: configuration.isPressed))
    }
}

/// 主ボタン:ライム ・ 高さ 56 ・ 角 18 が 基本。字は 動詞で 終える
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var kind: PrimaryButtonKind = .lime
    var size: PrimaryButtonSize = .regular
    /// 押した 瞬間の 振動(nil = action の 中で 鳴らす ボタン)
    var haptic: LTHaptics.Moment? = .tap
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
        }
        .buttonStyle(PrimaryButtonStyle(kind: kind, size: size, haptic: haptic))
    }
}

/// 主ボタンの 押した 時の 見た目(0.97 ・ 視差効果を減らす では 不透明度 だけ)。LTPressStyle(.button) と 同じ 決まり
private struct LTPressLookBody: ViewModifier {
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(LTPressRules.scale(.button, pressed: pressed, reduceMotion: reduceMotion))
            .opacity(LTPressRules.opacity(pressed: pressed, reduceMotion: reduceMotion))
            .animation(LTPressRules.animation(reduceMotion: reduceMotion), value: pressed)
    }
}

// MARK: - 投稿の 決める 所(段階96)

/// 段階96:ひらいた 画面 ・ 自分の きのうの ストーリーで 同じ 部品。
/// 主 = ライムの カプセル「投稿する」(紙ひこうき ・ 高さ 62)。2番目 = しずかな 字の ボタン か ふちの カプセル(ライムに しない)。
/// 上に 1行の 状態(✓ 出ています / 🔒 自分だけ / 投稿すると…)。ライムの 面は 主ボタン 1つ だけ(1かたまりに 1つ)
enum PostChoiceRulesS96 {
    /// 主ボタンの 高さ(hero と 同じ)・ 2番目の カプセルも 同じ 高さで ならべる
    static let height: CGFloat = PrimaryButtonSize.hero.height
    /// 字の ボタン(自分だけにする)の 押せる 高さ
    static let textButtonHeight: CGFloat = 48
    static let postIcon = "paperplane.fill"
    static let privateIcon = "lock.fill"
    static let stopIcon = "arrow.uturn.backward"
}

/// 主ボタン「投稿する」(ライムの カプセル ・ 紙ひこうき)。振動は 呼ぶ 側(投稿の 成功で 1回)
struct PostButtonS96: View {
    var title: String = LTCopy.s96PostCta
    var action: () -> Void
    var body: some View {
        PrimaryButton(title: title, systemImage: PostChoiceRulesS96.postIcon, size: .hero, haptic: nil, action: action)
            .accessibilityIdentifier("post.cta")
    }
}

/// 2番目の ボタン(ライムに しない)。.text = アイコン + 字 だけ(主ボタンの 下)・ .capsule = ふちの カプセル(となりに 丸い ボタン)
struct PostQuietButtonS96: View {
    enum Look { case text, capsule }
    let title: String
    let systemImage: String
    var look: Look = .text
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage).font(LTFont.fixed(13, weight: .bold)).accessibilityHidden(true)
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(LTFont.ui(look == .text ? 15 : 16, weight: .heavy))
            .foregroundStyle(look == .text ? LTColor.ink2 : LTColor.ink)
            .padding(.horizontal, 22)
            .frame(maxWidth: look == .capsule ? .infinity : nil, minHeight: look == .capsule ? PostChoiceRulesS96.height : PostChoiceRulesS96.textButtonHeight)
            .background { if look == .capsule { Capsule().fill(Color.white.opacity(0.08)) } }
            .overlay { if look == .capsule { Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button, haptic: nil))
    }
}

/// 状態の 1行(✓ 友だちのHomeに出ています ・ 🔒 自分だけ ・ 投稿すると…)。字は ink2 ・ アイコン だけ 色
struct PostStatusLineS96: View {
    let text: String
    let systemImage: String
    var tint: Color = LTColor.ink2
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage).font(LTFont.fixed(12, weight: .bold)).foregroundStyle(tint).accessibilityHidden(true)
            Text(text).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 丸い ボタン(とじる ・ もどる ・ メニュー)

/// 丸い アイコンの ボタン。見た目 size(既定 40)・ 押せる 所は 48 以上
struct LTCircleButton: View {
    enum Style {
        /// 写真 ・ バーの 上に 浮く(ガラス)
        case glass
        /// シート ・ 暗い 地の 上(白 10% の 丸。シートに ガラスを 置かない)
        case solid
    }
    /// 見た目 ・ 押せる 所の 大きさ(テストで 見る)
    static let defaultSize: CGFloat = 40
    static let hitSize: CGFloat = 48
    static func iconSize(_ size: CGFloat) -> CGFloat { (size * 0.39).rounded() }

    let systemImage: String
    /// 読み上げの 名前(かならず)
    let label: String
    var style: Style = .solid
    var size: CGFloat = LTCircleButton.defaultSize
    var haptic: LTHaptics.Moment? = .tap
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(LTFont.fixed(Self.iconSize(size), weight: .bold))
                .foregroundStyle(LTColor.ink)
                .frame(width: size, height: size)
                .modifier(LTCircleFace(style: style, size: size))
                .frame(minWidth: max(Self.hitSize, size), minHeight: max(Self.hitSize, size))
                .contentShape(Circle())
        }
        .buttonStyle(LTPressStyle(.icon, haptic: haptic))
        .accessibilityLabel(label)
    }
}

private struct LTCircleFace: ViewModifier {
    let style: LTCircleButton.Style
    let size: CGFloat
    func body(content: Content) -> some View {
        switch style {
        case .glass: content.ltGlass(in: Circle(), interactive: true)
        case .solid: content.background(Color.white.opacity(0.1), in: Circle()).overlay(Circle().strokeBorder(LTColor.hairline, lineWidth: 1))
        }
    }
}

/// とじる(×)。シートの 右上 ・ 全画面の 左上
struct LTCloseButton: View {
    var style: LTCircleButton.Style = .solid
    /// 段階82:見た目の 大きさ(お知らせは Home の バーと 同じ 46)
    var size: CGFloat = LTCircleButton.defaultSize
    var action: () -> Void
    var body: some View {
        LTCircleButton(systemImage: "xmark", label: LTCopy.actionClose, style: style, size: size, action: action)
    }
}

/// もどる(<)。押した 先の 画面の 左上
struct LTBackButton: View {
    var style: LTCircleButton.Style = .solid
    /// 見た目の 丸(押せる 所は 48 以上の まま)
    var size: CGFloat = LTCircleButton.defaultSize
    var action: () -> Void
    var body: some View {
        LTCircleButton(systemImage: "chevron.left", label: String(localized: "もどる"), style: style, size: size, action: action)
    }
}

// MARK: - シートの 頭 ・ 上の バー

/// シートの いちばん 上:題(SF Pro heavy 20 ・ 2行まで)+ 1行の 説明(ink2)+ 右に とじる
struct LTSheetHeader: View {
    let title: String
    var subtitle: String? = nil
    /// nil = とじる を 出さない(下に 引いて とじる だけの シート)
    var onClose: (() -> Void)? = nil

    static let titleSize: CGFloat = 20
    static let subtitleSize: CGFloat = 13

    var body: some View {
        HStack(alignment: .top, spacing: LTSpacing.m) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(LTFont.ui(Self.titleSize, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(LTFont.ui(Self.subtitleSize, weight: .bold)).foregroundStyle(LTColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, onClose == nil ? 0 : 10)
            if let onClose { LTCloseButton(action: onClose) }
        }
        .padding(.horizontal, LTSpacing.l)
        .padding(.top, LTSpacing.m)
    }
}

/// 全画面の 上の バー:左に もどる / とじる ・ まんなかに 題 ・ 右に 1つ(なくて よい)。
/// Home ・ Friends ・ Trip の 上の バー(ベル ・ ロゴ ・ アイコン)は HomeV134View の バーの まま(ここでは ない)
struct LTNavBar<Trailing: View>: View {
    enum Leading {
        case none
        case back(() -> Void)
        case close(() -> Void)
    }
    var title: String = ""
    var leading: Leading = .none
    var style: LTCircleButton.Style = .solid
    @ViewBuilder var trailing: () -> Trailing

    static var height: CGFloat { LTCircleButton.hitSize + 8 }

    var body: some View {
        HStack(spacing: LTSpacing.s) {
            Group {
                switch leading {
                case .none: Color.clear.frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).accessibilityHidden(true)
                case .back(let run): LTBackButton(style: style, action: run)
                case .close(let run): LTCloseButton(style: style, action: run)
                }
            }
            Text(title)
                .font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHidden(title.isEmpty)
            trailing().frame(minWidth: LTCircleButton.hitSize, minHeight: LTCircleButton.hitSize, alignment: .trailing)
        }
        .padding(.horizontal, LTSpacing.gutter - 4)
        .frame(minHeight: Self.height)
    }
}

extension LTNavBar where Trailing == EmptyView {
    init(title: String = "", leading: Leading = .none, style: LTCircleButton.Style = .solid) {
        self.init(title: title, leading: leading, style: style) { EmptyView() }
    }
}

// MARK: - シートの 形(1つ)

/// シートの 決まり(テストで 見る)
enum LTSheetRules {
    static let background = LTColor.sheet
    static let cornerRadius = LTRadius.sheet
}

private struct LTSheetModifier: ViewModifier {
    let fit: Bool
    let allowsLarge: Bool
    let extra: CGFloat
    func body(content: Content) -> some View {
        Group {
            if fit {
                content.sheetFitsContent(extra: extra, allowsLarge: allowsLarge, background: LTSheetRules.background)
            } else {
                content.presentationDetents([.large]).presentationBackground(LTSheetRules.background)
            }
        }
        .presentationCornerRadius(LTSheetRules.cornerRadius)
        .presentationDragIndicator(.visible)
    }
}

extension View {
    /// 段階53:シートの 形は これ 1つ(中身の 高さ ・ 地 LTColor.sheet ・ 角丸 34 ・ システムの つまみ)。
    /// fit: false = 中身が 長い 一覧(.large)。高さの 数を 書かない(`.presentationDetents([.height(数)])` は テストが 止める)
    func ltSheet(fit: Bool = true, allowsLarge: Bool = false, extra: CGFloat = SheetFitsContent.bottomInset) -> some View {
        modifier(LTSheetModifier(fit: fit, allowsLarge: allowsLarge, extra: extra))
    }
}

// MARK: - ガラスの カプセル(段階87 ・ BeReal / Apple の 右上の 形)

/// 段階87:右上の ガラスの カプセルに 入れた アイコンの ボタン(チャット ・ カレンダー など)。1つの 部品で どの 画面も 同じ 形。
/// iOS 26 = `.glassEffect(.regular.interactive(), in: Capsule())`、それ より 前 = マテリアル + 白 12% + ふちの 光(`ltGlass`)。
/// 1つぶんの 幅 ・ 高さ = size(44 以上)。カプセル 1つ = ガラス 1枚(1画面 8枚まで)。押すと LTPressStyle(.icon)の カチ 1回
struct LTGlassCapsuleIcons: View {
    struct Item: Identifiable {
        let id: String
        let systemImage: String
        /// 読み上げの 名前(かならず)
        let label: String
        /// 赤い 点(未読 など)
        var dot = false
        var action: () -> Void
    }

    let items: [Item]
    var size: CGFloat = LTGlassCapsuleRules.size

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { it in
                Button(action: it.action) {
                    Image(systemName: it.systemImage)
                        .font(LTFont.fixed(LTGlassCapsuleRules.icon(size), weight: .semibold))
                        .foregroundStyle(LTColor.ink)
                        .frame(width: max(size, LTSpacing.minTap), height: max(size, LTSpacing.minTap))
                        .overlay(alignment: .topTrailing) {
                            if it.dot {
                                Circle().fill(LTColor.badge).frame(width: 9, height: 9)
                                    .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 1.5))
                                    .padding(.top, size * 0.2).padding(.trailing, size * 0.17).accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.lt(.icon))
                .accessibilityLabel(it.label)
                .accessibilityValue(it.dot ? LTCopy.s87ChatUnread : "")
                .accessibilityIdentifier("capsule.\(it.id)")
            }
        }
        .padding(.horizontal, LTGlassCapsuleRules.inset)
        .ltGlass(in: Capsule(), interactive: true)
    }
}

enum LTGlassCapsuleRules {
    /// 1つぶん(Home の 上の バーの 丸と 同じ 46 ・ 押せる 所は 44 以上)
    static let size: CGFloat = 46
    /// カプセルの 左右の あき
    static let inset: CGFloat = 3
    static func icon(_ size: CGFloat) -> CGFloat { (size * 0.41).rounded() }
    /// カプセルの 幅(並べる 側が 字と 重ならない ように 見る)
    static func width(count: Int, size: CGFloat = size) -> CGFloat { CGFloat(count) * max(size, LTSpacing.minTap) + inset * 2 }
}


// MARK: - ひらく ガラスの メニュー(段階90)

/// 段階90:右上の ガラスの 丸 1つ。押すと 下へ 名前つきの ガラスの 帯(アイコン + 短い 名前)が ひらく。
/// iOS 26 = `GlassEffectContainer` + `.glassEffectID` で 丸から ガラスが 分かれて 出る(Liquid Glass の 形の 変化)。
/// それ より 前 = `.ltGlass` の 帯が 丸の 下から 1つずつ 出る(scale ・ offset ・ opacity だけ)。
/// 視差効果を減らす = うすく 出る だけ。ひらく / とじる = `select`(コツ)・ えらんだ 帯は ふつうの カチ(LTPressStyle)。
/// ひらいた 帯は 下の 一覧に 重なって 出る(一覧を 押し下げない)。外を 押す ための 幕は 置く 側(LTGlassExpandRules.scrim)
struct LTGlassExpandMenu: View {
    struct Item: Identifiable {
        let id: String
        let systemImage: String
        /// 帯の 字 ・ 読み上げの 名前(かならず)
        let label: String
        /// 赤い 点(未読 など)。とじて いる 時は 丸に 1つ 出す
        var dot = false
        var action: () -> Void
    }

    let items: [Item]
    @Binding var expanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glassSpace

    private typealias R = LTGlassExpandRules

    var body: some View {
        // 列の 中で 場所を とるのは 丸 1つ ぶん だけ。帯は その 下に はみ出して 重なる
        Color.clear
            .frame(width: R.hit, height: R.hit)
            .overlay(alignment: .topTrailing) { menu.fixedSize() }
            // 赤い 点は ガラスの 外に 置く(iOS 26 の ガラスの 下に かくれない ように)。丸の ふちに かかる 所
            .overlay(alignment: .topTrailing) {
                if R.showsToggleDot(items: items, expanded: expanded) {
                    dot.padding(.top, R.dotInset).padding(.trailing, R.dotInset).allowsHitTesting(false).transition(.opacity)
                }
            }
    }

    @ViewBuilder private var menu: some View {
        if #available(iOS 26.0, *), LGGlassMode.native {
            GlassEffectContainer(spacing: R.gap) {
                VStack(alignment: .trailing, spacing: R.gap) {
                    toggle { face in
                        face.glassEffect(.regular.interactive(), in: Circle()).glassEffectID("toggle", in: glassSpace)
                    }
                    if expanded {
                        ForEach(items) { it in
                            option(it) { pill in
                                pill.glassEffect(.regular.interactive(), in: Capsule())
                                    .glassEffectID(it.id, in: glassSpace)
                                    .glassEffectTransition(reduceMotion ? .materialize : .matchedGeometry)
                            }
                        }
                    }
                }
            }
            .accessibilityAction(.escape) { close() }
        } else {
            VStack(alignment: .trailing, spacing: R.gap) {
                toggle { face in face.ltGlass(in: Circle(), interactive: true) }
                if expanded {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                        option(it) { pill in pill.ltGlass(in: Capsule(), interactive: true) }
                            .transition(R.legacyTransition(index: i, reduceMotion: reduceMotion))
                    }
                }
            }
            .accessibilityAction(.escape) { close() }
        }
    }

    // MARK: 丸(ひらく / とじる)

    private func toggle<F: View>(@ViewBuilder glass: (AnyView) -> F) -> some View {
        Button {
            LTHaptics.play(.select)
            withAnimation(R.animation(reduceMotion: reduceMotion)) { expanded.toggle() }
        } label: {
            glass(AnyView(
                Image(systemName: "ellipsis")
                    .font(LTFont.fixed(LTGlassCapsuleRules.icon(R.size), weight: .bold))
                    .foregroundStyle(LTColor.ink)
                    .rotationEffect(.degrees(expanded && !reduceMotion ? 90 : 0))
                    .frame(width: R.size, height: R.size)
            ))
            .frame(width: R.hit, height: R.hit)
            .contentShape(Circle())
        }
        .buttonStyle(LTPressStyle(.icon, haptic: nil))
        .accessibilityLabel(LTCopy.s90MenuA11y)
        .accessibilityValue(expanded ? LTCopy.s90MenuOpen : LTCopy.s90MenuClosed)
        .accessibilityIdentifier("menu.toggle")
    }

    // MARK: 帯(アイコン + 名前)

    private func option<F: View>(_ it: Item, @ViewBuilder glass: (AnyView) -> F) -> some View {
        Button {
            close()
            it.action()
        } label: {
            glass(AnyView(
                HStack(spacing: 10) {
                    Text(it.label)
                        .font(LTFont.fixed(R.labelSize, weight: .bold))
                        .foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Image(systemName: it.systemImage)
                        .font(LTFont.fixed(R.iconSize, weight: .semibold))
                        .foregroundStyle(LTColor.ink)
                        .frame(width: R.iconBox, height: R.iconBox)
                        .overlay(alignment: .topTrailing) { if it.dot { dot } }
                }
                .padding(.leading, 18).padding(.trailing, R.pillTrailing)
                .frame(height: R.pillHeight)
            ))
            .contentShape(Capsule())
            .padding(.trailing, (R.hit - R.size) / 2)          // 帯の 右の ふち = 丸の 右の ふち(アイコンの まんなかも 丸と そろう)
        }
        .buttonStyle(.lt(.icon))
        .accessibilityLabel(it.label)
        .accessibilityValue(it.dot ? LTCopy.s87ChatUnread : "")
        .accessibilityIdentifier("menu.\(it.id)")
    }

    private var dot: some View {
        Circle().fill(LTColor.badge).frame(width: 9, height: 9)
            .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 1.5))
            .accessibilityHidden(true)
    }

    private func close() {
        guard expanded else { return }
        withAnimation(R.animation(reduceMotion: reduceMotion)) { expanded = false }
    }
}

/// 段階90:ひらく メニューの 大きさ ・ 動き(テストで 見る)
enum LTGlassExpandRules {
    /// 丸の 見た目(Home の 上の バーの 丸と 同じ 46)
    static let size: CGFloat = 46
    /// 丸の 押せる 所
    static let hit: CGFloat = 52
    /// 帯の 高さ(押せる 所 44 以上)
    static let pillHeight: CGFloat = 48
    static let gap: CGFloat = 8
    static let labelSize: CGFloat = 15
    static let iconSize: CGFloat = 17
    static let iconBox: CGFloat = 24
    /// 帯の 右の あき(アイコンの まんなか = 丸の まんなか:3 + 11 + 12 = 52 / 2)
    static let pillTrailing: CGFloat = 11
    /// 丸の 赤い 点の 位置(押せる 所の 角から)
    static let dotInset: CGFloat = 6
    /// 外の 幕(不透明度 だけ ・ ぼかさない)
    static let scrim: Double = 0.55
    /// 帯が 1つずつ 出る 間(iOS 26 より 前)
    static let stagger: Double = 0.035

    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.42, dampingFraction: 0.78)
    }

    /// とじて いる 時だけ 丸に 赤い 点(ひらいた 時は 帯の 方に 出す)
    static func showsToggleDot(items: [LTGlassExpandMenu.Item], expanded: Bool) -> Bool {
        !expanded && items.contains { $0.dot }
    }

    /// iOS 26 より 前:丸の 下から 小さく → 大きく(上の 帯から 順に)。視差効果を減らす = うすく 出る だけ
    static func legacyTransition(index: Int, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity.animation(animation(reduceMotion: true)) }
        return AnyTransition.scale(scale: 0.5, anchor: .topTrailing)
            .combined(with: .offset(y: -CGFloat(index + 1) * 14))
            .combined(with: .opacity)
            .animation(animation(reduceMotion: false).delay(stagger * Double(index)))
    }
}
