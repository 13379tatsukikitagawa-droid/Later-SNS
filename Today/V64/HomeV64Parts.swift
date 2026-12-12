import SwiftUI

// P02:Home(モック v64〜v66)の 部品。値は spec/screens/H01〜H10.json と PROMPT_v64 / v65 / v66 の 最終値。
// 座標は 幅 390pt の モックの まま(`HV.Frame` が 幅・高さの ちがいを 吸収)。

enum HV {
    // F-Z-07:色の 正は LTColor。ここは 名前の 付けかえ だけ。禁止の 緑(#24A03C)と 使われて いない 昼の 地は 消した
    static let ink = LTColor.paperInk
    static let lime = LTColor.lime
    static let red = Color(hex: "D8262C")   // 危険の 赤は F-G-13 で LTColor に 入れる
    static let gray = LTColor.ink2
    static let cardBase = LTColor.surface1

    /// 画面の 大きさ。左右の はしに 合わせる 物は `left`/`right`、まんなかの 物は `mid` で 上下に ずらす
    struct Frame {
        let w: CGFloat, h: CGFloat
        var mid: CGFloat { (h - 844) / 2 }
        var cx: CGFloat { w / 2 }
        /// モックの x(390 基準)→ この 画面の x(中心から の 距離を 保つ)
        func x(_ mx: CGFloat) -> CGFloat { mx + (w - 390) / 2 }
        /// 右はしからの 距離を 保つ x
        func xr(_ mx: CGFloat) -> CGFloat { w - (390 - mx) }
    }
}

// MARK: - カメラの 絵(線画)

/// 写真が 重なった 絵(Yesterday)
struct HVStackGlyph: View {
    var size: CGFloat = 26
    var color: Color = .white
    var line: CGFloat = 2.2
    var body: some View {
        let u = size / 26
        ZStack {
            RoundedRectangle(cornerRadius: 5 * u).stroke(color, lineWidth: line).frame(width: 15 * u, height: 17 * u).offset(x: 3.5 * u, y: -3 * u)
            ZStack {
                RoundedRectangle(cornerRadius: 5 * u).fill(Color.black.opacity(0.0))
                RoundedRectangle(cornerRadius: 5 * u).stroke(color, lineWidth: line)
                Circle().stroke(color, lineWidth: line).frame(width: 6 * u, height: 6 * u)
            }.frame(width: 15 * u, height: 17 * u).offset(x: -2.5 * u, y: 2.5 * u)
        }.frame(width: size, height: size)
    }
}

/// 四すみ・目次の アイコン(線画)。`HVIcon.kind` で えらぶ
enum HVIconKind { case yesterday, trip, friends, camera }

struct HVIcon: View {
    let kind: HVIconKind
    var size: CGFloat = 26
    var color: Color = .white

    var body: some View {
        Group {
            switch kind {
            case .yesterday: HVStackGlyph(size: size * 0.9, color: color, line: size / 13)
            case .trip: PopTicketIcon().frame(width: size * 1.05, height: size * 0.76)   // v110:チケット(地球 ・ かばんは 使わない)
            case .friends: Image(systemName: "person.2").font(.system(size: size * 0.85, weight: .semibold))
            case .camera: Image(systemName: "record.circle").font(.system(size: size * 0.95, weight: .medium))
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
    }
}

// MARK: - ガラスの ふち(光の 向きで 動く)

/// 段階83:action が 何も 鳴らさなかった 時 だけ 小さな tick(LTPressRules.fire)
struct HVPress: PrimitiveButtonStyle {
    var scale: CGFloat = 0.9
    var onPress: ((Bool) -> Void)? = nil
    var haptic: LTHaptics.Moment? = .tap
    func makeBody(configuration: Configuration) -> some View {
        configuration.ltTap(haptic) { label, pressed in
            label
                .scaleEffect(pressed ? scale : 1)
                .animation(.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.16), value: pressed)
                .onChange(of: pressed) { _, v in onPress?(v) }
        }
    }
}

// MARK: - ステッカー(星・波線・花)
