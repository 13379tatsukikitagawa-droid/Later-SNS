import SwiftUI

// 段階53(2-A):押した 時の 動きは これ 1つ(DESIGN_SPEC 5.3)。
//  .button = ふつうの ボタン ・ 行(0.97)/ .card = カード ・ タイル ・ 写真(0.95)/ .icon = 丸い アイコン(0.92)/
//  .ledge = 下に 色の 段が あり、押すと しずむ(CLAUDE.md「押せる 物は 下に 色の 段」・ 前の HVLedgePress と 同じ 形)。
//  振動は ボタンが 本当に 押された 時(action が 動く 時)に 1回。段階83:action が 何も 鳴らさなかった 時 だけ 既定の .tap(= tick)を 足す
//  (action が 成功 ・ シート などを 鳴らした 時は それ だけ ・ 2重に しない)。
//  指が さわった 瞬間(isPressed が true に なった 時)には 鳴らさない:指が 外へ ずれた ・ スクロールに なった 時も
//  isPressed は 1度 true に なるので、そこで 鳴らすと 動作の ない 振動に なる(DESIGN_SPEC 6.2 スクロール ・ 振動だけの 合図)。
//  そのため 形は PrimitiveButtonStyle にして、中で ふつうの Button(システムの 押し方 ・ スクロールとの 切りわけ)を 作り、
//  その action で configuration.trigger() → (鳴らなかった 時 だけ)振動 の 順に 呼ぶ。見た目(縮む ・ しずむ)は 中の ButtonStyle が isPressed で 動かす。
//  haptic: nil は「何も 足さない」(振動を あとで 鳴らす ボタン:返事を 待って 成功 ・ 出た 画面が 鳴らす ・ 撮る など)。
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

    /// 押された 時(action が 動く 時)だけ 呼ぶ。
    /// 取り消した 押し(指が ずれた ・ スクロールに なった)では Button が action を 呼ばない ので、振動も 鳴らない。
    /// 段階83(ほぼ すべての ボタンに 小さな 振動):先に 本当の action → action が 振動を 1つも 呼ばなかった 時 だけ haptic(既定 tick)を 1回。
    /// action が 成功 ・ 失敗 ・ シャッター ・ シート などを 鳴らした ボタンには 足さない(1つの 操作に 1つ ・ 2重に しない ・ F-Z-08)。
    /// 「呼んだ か」は Haptics.requestSerial(鳴らなかった 呼び出しも 数える)で 見る。haptic: nil = 何も 足さない
    @MainActor
    static func fire(haptic: LTHaptics.Moment?,
                     serial: (() -> Int)? = nil,
                     play: ((LTHaptics.Moment) -> Void)? = nil,
                     trigger: () -> Void) {
        let serial = serial ?? { Haptics.requestSerial }
        let before = serial()
        trigger()
        guard let haptic, serial() == before else { return }
        if let play { play(haptic) } else { LTHaptics.playFallback(haptic) }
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

// MARK: - 段階83:ほかの 押す 形 ・ .plain ・ onTapGesture にも 同じ 小さな 振動(見た目は そのまま)

/// 見た目 だけの 形(押して いる 間の 形を 閉包で わたす)。古い 押す 形が 中身を ここへ 通す
struct LTLook<V: View>: ButtonStyle {
    let make: (ButtonStyleConfiguration.Label, Bool) -> V
    func makeBody(configuration: Configuration) -> V { make(configuration.label, configuration.isPressed) }
}

/// 外の 形(PrimitiveButtonStyle)の 中に ふつうの Button を 作り、action で LTPressRules.fire を 通す。
/// 押した 瞬間には 鳴らさない(取り消した 押し ・ スクロールで 鳴らない)・ 見た目は look の まま
struct LTTapHapticButton<Look: ButtonStyle>: View {
    let configuration: PrimitiveButtonStyleConfiguration
    let haptic: LTHaptics.Moment?
    let look: Look
    var body: some View {
        Button(role: configuration.role) {
            LTPressRules.fire(haptic: haptic) { configuration.trigger() }
        } label: {
            configuration.label
        }
        .buttonStyle(look)
    }
}

extension PrimitiveButtonStyleConfiguration {
    /// 古い 押す 形(PressShrinkStyle ・ HVPress ・ PressScaleV147 など)の makeBody:
    /// `configuration.ltTap(haptic) { label, pressed in label.scaleEffect(pressed ? 0.97 : 1) }`
    func ltTap<V: View>(_ haptic: LTHaptics.Moment?, @ViewBuilder look: @escaping (ButtonStyleConfiguration.Label, Bool) -> V) -> some View {
        LTTapHapticButton(configuration: self, haptic: haptic, look: LTLook(make: look))
    }
}

/// `.buttonStyle(.plain)` と 同じ 見た目 + 段階83 の 小さな 振動。`.buttonStyle(.ltPlain)` ・ えらぶ 物は `.ltPlain(haptic: .select)`
struct LTPlainStyle: PrimitiveButtonStyle {
    var haptic: LTHaptics.Moment? = .tap
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            LTPressRules.fire(haptic: haptic) { configuration.trigger() }
        } label: {
            configuration.label
        }
        .buttonStyle(.plain)
    }
}

extension PrimitiveButtonStyle where Self == LTPlainStyle {
    static var ltPlain: LTPlainStyle { LTPlainStyle() }
    static func ltPlain(haptic: LTHaptics.Moment?) -> LTPlainStyle { LTPlainStyle(haptic: haptic) }
}

extension View {
    /// 段階83:Button の かわりに onTapGesture で 押す 所(写真 ・ 行 ・ カード)も 同じ 決まり:
    /// action が 何も 鳴らさなかった 時 だけ haptic(既定 tick)を 1回
    func ltOnTap(count: Int = 1, haptic: LTHaptics.Moment? = .tap, perform action: @escaping () -> Void) -> some View {
        onTapGesture(count: count) { LTPressRules.fire(haptic: haptic, trigger: action) }
    }
}
