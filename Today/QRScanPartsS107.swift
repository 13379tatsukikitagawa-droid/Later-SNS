import SwiftUI

// S107:QR を 読む 画面の 共通の 部品(友だちの「QRを読む」と Trip の「TripのQRを読む」で 同じ 物)。
// 上 = ✕ ・ 題 ・ ライト / まん中 = ライムの 光る 角 + 走る 線 + うすい # / 下 = 状態の 1行 ・ 手がかり ・ 丸い ボタン(左 ・ まん中の チェキ ・ 右)。

enum QRScanLookS107 {
    /// わくの 角丸
    static let radius: CGFloat = 40
    /// 上の 丸い ガラスの ボタン
    static let topButton: CGFloat = 46
    /// 下の 丸い ボタン
    static let roundButton: CGFloat = 56
    /// 手がかりの 1行(画面でも 紙でも 読める ・ 暗い 時は ライト)
    static var hint: String { String(localized: "画面でも紙でも読めます・暗い時はライト") }
}

/// 上の バー:左 ✕ ・ まん中 題 ・ 右 ライト(ない 端末は 同じ 幅の 空き)
struct QRScanTopBarS107: View {
    let title: String
    var hasTorch: Bool
    var torchOn: Bool
    /// 暗い 所で ライトに 気づかせる 光(0〜1 ・ 自動では 点けない)
    var torchGlow: Double = 0
    var onClose: () -> Void
    var onTorch: () -> Void

    var body: some View {
        HStack {
            QRScanGlassButtonS107(icon: "xmark", action: onClose).accessibilityLabel("とじる")
            Spacer()
            Text(title).font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if hasTorch {
                QRScanGlassButtonS107(icon: torchOn ? "flashlight.on.fill" : "flashlight.off.fill", tint: torchOn, glow: torchGlow, action: onTorch)
                    .accessibilityLabel("ライト").accessibilityValue(torchOn ? "オン" : "オフ")
            } else {
                Color.clear.frame(width: QRScanLookS107.topButton, height: QRScanLookS107.topButton)
            }
        }
    }
}

/// 丸い ガラスの ボタン(46pt ・ オンの 時は ライム)
struct QRScanGlassButtonS107: View {
    let icon: String
    var tint = false
    var glow: Double = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(LTFont.fixed(16, weight: .bold)).foregroundStyle(tint ? LTColor.limeInk : LTColor.ink)
                .frame(width: QRScanLookS107.topButton, height: QRScanLookS107.topButton)
                .background { if tint { Circle().fill(LTColor.lime) } else { Circle().fill(.clear).ltGlass(in: Circle()) } }
                .overlay(Circle().fill(LTColor.ink.opacity(0.22 * glow)))
                .shadow(color: LTColor.ink.opacity(0.5 * glow), radius: 10)
                .contentShape(Circle())
        }
        .buttonStyle(HVPress(scale: 0.92))
    }
}

/// まん中の わく:ライムの 光る 角 + うすい # + 上下に 走る 線(視差効果を減らす では 止める)。見つけたら 角が 縮んで ✓
struct QRScanLensS107: View {
    let side: CGFloat
    var locked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let inset: CGFloat = locked ? 42 : 0
        ZStack {
            QRLensCornersS107().stroke(LTColor.lime, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)).shadow(color: LTColor.lime.opacity(0.7), radius: 8)
                .frame(width: side - inset * 2, height: side - inset * 2)
            if !locked {
                HashOutlineShape().stroke(LTColor.lime.opacity(0.16), lineWidth: 6).blur(radius: 1.5).frame(width: side * 0.62, height: side * 0.62)
                PausableTimeline(minimumInterval: nil, paused: reduceMotion, stopsForReduceMotion: true) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.6) / 3.6
                    let k = reduceMotion ? 0.5 : (t < 0.5 ? t * 2 : (1 - t) * 2)
                    LinearGradient(colors: [.clear, LTColor.lime.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(width: side - 36, height: 46).offset(y: (k - 0.5) * (side - 46 - 20))
                }
                .frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: QRScanLookS107.radius, style: .continuous))
            } else {
                Image(systemName: "checkmark").font(LTFont.fixed(26, weight: .black)).foregroundStyle(LTColor.limeInk)
                    .frame(width: 64, height: 64).background(LTColor.lime, in: Circle())
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .frame(width: side, height: side)
        .animation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion), value: locked)
        .allowsHitTesting(false)
        .accessibilityElement().accessibilityLabel("QRコードの読みとり範囲")
    }
}

/// わくの 外を 黒 55%(わくの 中は カメラの 絵の まま)
struct QRScanDimS107: View {
    let side: CGFloat
    let center: CGPoint
    var radius: CGFloat = QRScanLookS107.radius
    var amount: Double = 0.55

    var body: some View {
        Color.black.opacity(amount).ignoresSafeArea()
            .mask {
                Rectangle().ignoresSafeArea()
                    .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).frame(width: side, height: side).position(center).blendMode(.destinationOut) }
                    .compositingGroup()
            }
            .allowsHitTesting(false)
    }
}

/// わくの 下の 状態の 1行(● + 字)。読めない QR の 時は 赤い 字(点 なし)
struct QRScanStatusS107: View {
    let text: String
    var isError = false

    var body: some View {
        HStack(spacing: 8) {
            if !isError { QRScanPulseDotS107() }
            Text(text).font(LTFont.ui(14, weight: .bold)).foregroundStyle(isError ? LTColor.danger : LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }
}

/// ライムの 点(ゆっくり 息を する ・ 裏 / 画面の 外 / 視差効果を減らす で 止まる)
struct QRScanPulseDotS107: View {
    @State private var on = false
    var body: some View {
        Circle().fill(LTColor.lime).frame(width: 8, height: 8).scaleEffect(on ? 1 : 0.7).opacity(on ? 1 : 0.5)
            .loopWhileVisible(.easeInOut(duration: 0.9), value: $on)
            .accessibilityHidden(true)
    }
}

/// 下の 丸い ボタンの 形(56pt の ガラス + 下に 小さな 字)
struct QRScanRoundLabelS107: View {
    let icon: String
    let title: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(LTColor.ink)
                .frame(width: QRScanLookS107.roundButton, height: QRScanLookS107.roundButton)
                .background { Circle().fill(.clear).ltGlass(in: Circle()) }
            Text(title).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1)      // 段階66:12pt 以上 ・ 写真の 上の ink2
        }
        .frame(minWidth: 64)
        .contentShape(Rectangle())
    }
}

/// 下の まん中の 小さな チェキ(84 × 96 ・ まっすぐ)。中身は 自分の QR か Trip の 表紙
struct QRScanChekiS107<Content: View>: View {
    let caption: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 4) {
            content().frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            Text(caption).font(LTFont.ui(9.5, weight: .semibold)).foregroundStyle(LTColor.chekiInkV169).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(10).frame(width: 84, height: 96)
        .background(LTColor.paper, in: RoundedRectangle(cornerRadius: 4))
        .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
        .rotationEffect(.degrees(-4))
    }
}

/// カメラが 使えない 時(友だち / Trip 共通):左上 ✕ + 案内の かたまり(設定を ひらく)+ ほかの 道(なくて よい)
struct QRScanDeniedS107<Extra: View>: View {
    let message: String
    var showsSettings = true
    let onClose: () -> Void
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        VStack(spacing: 0) {
            HStack { LTCloseButton(style: .glass) { onClose() }; Spacer() }.padding(.horizontal, 12).padding(.top, 54)
            Spacer()
            HintStateS107(symbol: "video.slash.fill", title: String(localized: "カメラがつかえません"), message: message,
                          buttonTitle: showsSettings ? String(localized: "設定をひらく") : nil,
                          action: showsSettings ? { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } : nil)
            Spacer()
            extra().padding(.horizontal, 24).padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LTColor.bg.ignoresSafeArea())
    }
}

/// Trip の QR を 読む 画面の まん中の チェキに 出す 中身(いまの Trip。無ければ 出さない)
struct QRTripSlotS107: Equatable {
    var groupID: UUID?
    var name: String
    var cover: UIImage?
}

/// レンズの 角(4すみ ・ 長さ 56)
struct QRLensCornersS107: Shape {
    func path(in r: CGRect) -> Path {
        let l: CGFloat = 56, c: CGFloat = 28
        var p = Path()
        for (sx, sy) in [(CGFloat(0), CGFloat(0)), (1, 0), (0, 1), (1, 1)] {
            let x = r.minX + sx * r.width, y = r.minY + sy * r.height
            let dx: CGFloat = sx == 0 ? 1 : -1, dy: CGFloat = sy == 0 ? 1 : -1
            p.move(to: CGPoint(x: x + dx * l, y: y))
            p.addLine(to: CGPoint(x: x + dx * c, y: y))
            p.addQuadCurve(to: CGPoint(x: x, y: y + dy * c), control: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x, y: y + dy * l))
        }
        return p
    }
}
