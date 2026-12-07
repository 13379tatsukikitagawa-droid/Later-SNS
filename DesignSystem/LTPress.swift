import SwiftUI

// 段階53(2-A):押した 時の 動きは これ 1つ(DESIGN_SPEC 5.3)。
//  .button = ふつうの ボタン ・ 行(0.97)/ .card = カード ・ タイル ・ 写真(0.95)/ .icon = 丸い アイコン(0.92)/
//  .ledge = 下に 色の 段が あり、押すと しずむ(CLAUDE.md「押せる 物は 下に 色の 段」・ 前の HVLedgePress と 同じ 形)。
//  振動は ボタンが 本当に 押された 時(action が 動く 時)に 1回(既定は .tap = tick)。action の 中で もう一度 鳴らさない(2重に しない)。
//  指が さわった 瞬間(isPressed が true に なった 時)には 鳴らさない:指が 外へ ずれた ・ スクロールに なった 時も
//  isPressed は 1度 true に なるので、そこで 鳴らすと 動作の ない 振動に なる(DESIGN_SPEC 6.2 スクロール ・ 振動だけの 合図)。
//  そのため 形は PrimitiveButtonStyle にして、中で ふつうの Button(システムの 押し方 ・ スクロールとの 切りわけ)を 作り、
//  その action で 振動 → configuration.trigger() の 順に 呼ぶ。見た目(縮む ・ しずむ)は 中の ButtonStyle が isPressed で 動かす。
//  action で 別の 意味の 振動(成功 ・ 失敗 など)を 鳴らす ボタンは haptic: nil に する。
//  視差効果を減らす では 縮まず ・ しずまず、0.3秒の 不透明度 だけ(DESIGN_SPEC 5.1)。
//  古い ButtonStyle(HVPress ・ PressScaleStyle ・ PressScaleV147 ・ PressShrinkStyle など)は 波2の 各組が これへ 置きかえる。

/// 押した 時の 形の 決まり(テストで 見る)
enum LTPressRules {
    /// 押して いる 間の 大きさ(視差効果を減らす では 1)
    static func scale(_ kind: LTPressStyle.Kind, pressed: Bool, reduceMotion: Bool) -> CGFloat {
        guard pressed, !reduceMotion else { return 1 }
        switch kind {
        case .button: return 0.97
        case .card: return 0.95
        case .icon: return 0.92
        case .ledge: return 1
        }
    }

    /// 段の ある ボタンが 下へ しずむ 量(段 depth の うち 2pt を のこす)
    static func sink(_ kind: LTPressStyle.Kind, pressed: Bool, reduceMotion: Bool) -> CGFloat {
        guard pressed, !reduceMotion, case let .ledge(_, _, _, depth) = kind else { return 0 }
        return max(0, depth - 2)
    }

    /// 視差効果を減らす 時だけ 押して いる 間 うすく する(拡大 ・ はね ・ フラッシュの かわり)
    static func opacity(pressed: Bool, reduceMotion: Bool) -> Double { pressed && reduceMotion ? 0.72 : 1 }

    /// 押された 時(action が 動く 時)だけ 呼ぶ:振動を 1回 → 本当の action。
    /// 取り消した 押し(指が ずれた ・ スクロールに なった)では Button が action を 呼ばない ので、振動も 鳴らない
    static func fire(haptic: LTHaptics.Moment?, play: (LTHaptics.Moment) -> Void = LTHaptics.play, trigger: () -> Void) {
        if let haptic { play(haptic) }
        trigger()
    }

    /// 動き:ふつうは LTMotion.tap、視差効果を減らす では LTMotion.reduced
    static func animation(reduceMotion: Bool) -> Animation { LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion) }
}

/// 押すと しずむ ・ 縮む ボタンの 形(1つ)。`.buttonStyle(LTPressStyle(.card))` か `.buttonStyle(.lt(.card))`
struct LTPressStyle: PrimitiveButtonStyle {
    enum Kind: Equatable {
        /// ふつうの ボタン ・ 行:0.97
        case button
        /// カード ・ タイル ・ 写真:0.95
        case card
        /// 丸い アイコンの ボタン:0.92
        case icon
        /// 下に 色の 段(depth)が あり、押すと depth − 2 しずむ。面(face)と 段(ledge)の 色は トークンで わたす
        case ledge(face: Color, ledge: Color, radius: CGFloat = LTRadius.button, depth: CGFloat = 6)
    }

    var kind: Kind
    /// 押された 時の 振動(nil = 鳴らさない。action で 別の 振動を 鳴らす 時)
    var haptic: LTHaptics.Moment?

    init(_ kind: Kind = .button, haptic: LTHaptics.Moment? = .tap) {
        self.kind = kind
        self.haptic = haptic
    }

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            LTPressRules.fire(haptic: haptic) { configuration.trigger() }
        } label: {
            configuration.label
        }
        .buttonStyle(LTPressLook(kind: kind))
    }
}

/// 見た目 だけ(縮む ・ しずむ ・ 視差効果を減らす では うすく)。振動は 鳴らさない(LTPressStyle の action で 鳴らす)
private struct LTPressLook: ButtonStyle {
    let kind: LTPressStyle.Kind
    func makeBody(configuration: Configuration) -> some View {
        LTPressBody(label: configuration.label, pressed: configuration.isPressed, kind: kind)
    }
}

private struct LTPressBody<Label: View>: View {
    let label: Label
    let pressed: Bool
    let kind: LTPressStyle.Kind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        shaped
            .opacity(LTPressRules.opacity(pressed: pressed, reduceMotion: reduceMotion))
            .animation(LTPressRules.animation(reduceMotion: reduceMotion), value: pressed)
    }

    @ViewBuilder private var shaped: some View {
        switch kind {
        case let .ledge(face, ledge, radius, depth):
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            label
                .background(face, in: shape)
                .offset(y: LTPressRules.sink(kind, pressed: pressed, reduceMotion: reduceMotion))
                .background { shape.fill(ledge).offset(y: depth) }
                .padding(.bottom, depth)
        default:
            label.scaleEffect(LTPressRules.scale(kind, pressed: pressed, reduceMotion: reduceMotion))
        }
    }
}

extension PrimitiveButtonStyle where Self == LTPressStyle {
    /// `.buttonStyle(.lt(.card))` ・ `.buttonStyle(.lt(.button, haptic: nil))`
    static func lt(_ kind: LTPressStyle.Kind = .button, haptic: LTHaptics.Moment? = .tap) -> LTPressStyle {
        LTPressStyle(kind, haptic: haptic)
    }
}
