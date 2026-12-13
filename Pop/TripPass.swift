import SwiftUI

// 段階58(4-B):Trip の 券は これ 1つ。0件 ・ 一覧 ・ 部屋 ・ 設定 ・ おわる ・ 搭乗ゲート で 同じ 部品を 使う。
// 言葉は 0件の 紙の 搭乗券(ユーザーが 決めた 形)に そろえる:
//   面(TripPassPaper ・ S116B で 平らな 1色に)・ 左右の 切りこみ ・ 細い 切り取り線 ・「LATTAG TRIP」の 小さな ラベル ・
//   大きな コード(OSA / WHERE TO?)・ 名前 ・ 黒い 札(いま の Trip は ライムの 点)。
//   S117G:Wallet の パスと 同じ 字の 段(SF Pro だけ:ラベル 12 semibold ・ コード bold ・ 名前 semibold ・ 値 semibold)。
//   Barlow ・ Space Mono ・ 内側の 点線の 枠 ・ ふちの 光 ・ 重い 影は やめた(平らな 面 + やわらかい 影 1つ)。
// 大きさは large / medium / small の 3つ だけ。傾けない(S117G:`TripPassRules.tilt` = 0)。

enum TripPassSize: CaseIterable { case large, medium, small }

enum TripPassRules {
    /// 券の 頭の ラベル(ブランド名から 作る ・ 古い「LATER」は 出さない)
    static var label: String { Brand.caps + " TRIP" }
    static let labelSize: CGFloat = 12
    /// S117G:ラベルの 字間(Wallet の ヘッダーの ラベルと 同じ くらい ・ スタンプの 2.2 は やめた)
    static let labelTracking: CGFloat = 0.6
    static let radius = LTRadius.pass
    /// S117G:パスは 傾けない(Wallet と 同じ ・ ゲートの 券も まっすぐ)。呼び方は のこす
    static let tilt: Double = 0

    static func codeSize(_ s: TripPassSize) -> CGFloat { switch s { case .large: 52; case .medium: 40; case .small: 28 } }
    static func nameSize(_ s: TripPassSize) -> CGFloat { switch s { case .large: 19; case .medium: 20; case .small: 16 } }
    /// S117G:コードの 字(SF Pro Bold ・ 大きく しない ・ 少し つめる)
    static func codeFont(_ s: TripPassSize) -> Font { LTFont.fixed(codeSize(s), weight: .bold) }
    static func codeTracking(_ s: TripPassSize) -> CGFloat { -codeSize(s) * 0.01 }
    static func padding(_ s: TripPassSize) -> CGFloat { switch s { case .large: 22; case .medium: 18; case .small: 14 } }
    static func notch(_ s: TripPassSize) -> CGFloat { switch s { case .large: 10; case .medium: 9; case .small: 7 } }
    /// 内側の 細い 点線の 枠。S117G:Wallet の パスに ない 飾り なので どの 大きさも 出さない
    static func innerLine(_ s: TripPassSize) -> Bool { false }
    /// S117G:やわらかい 影 1つ(前の 黒 0.55 ・ 近い 影 0.45 は 重かった)
    static func shadowRadius(_ s: TripPassSize) -> CGFloat { switch s { case .large: 16; case .medium: 14; case .small: 8 } }
    static let shadowOpacity: Double = 0.22
}

/// 券の 形:角丸 + 左右の 切りこみ。`notchY` は 切り取り線の 高さ(nil = まんなか)
struct TripPassShape: Shape {
    var radius: CGFloat = TripPassRules.radius
    var notch: CGFloat = 9
    var notchY: CGFloat? = nil

    func path(in r: CGRect) -> Path {
        let base = Path(roundedRect: r, cornerRadius: min(radius, r.height / 2), style: .continuous)
        let y = min(max(notchY ?? r.midY, r.minY + notch), r.maxY - notch)
        let cut = Path { p in
            p.addEllipse(in: CGRect(x: r.minX - notch, y: y - notch, width: notch * 2, height: notch * 2))
            p.addEllipse(in: CGRect(x: r.maxX - notch, y: y - notch, width: notch * 2, height: notch * 2))
        }
        return base.subtracting(cut)
    }
}

/// 黒い 札(「2日目 / 3日間」「あと4日」など)。いま の Trip は ライムの 点
struct TripPassStatus: View {
    let text: String
    var live = false

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(live ? LTColor.lime : LTColor.ink2).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(text).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.leading, 10).padding(.trailing, 12).frame(minHeight: 30)
        .background(LTColor.paperInk, in: Capsule())
    }
}

/// 紙の 上の 小さな ラベル(日本語 ・ 12pt ・ paperLabel)と 下の 値
struct TripPassField: View {
    let label: String
    let value: String
    var alignment: HorizontalAlignment = .leading
    var valueFont: Font = LTFont.fixed(22, weight: .semibold)

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.paperLabel).lineLimit(1)
            Text(value).font(valueFont).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 券の 面(一覧 ・ 部屋 ・ ゲート で 同じ)。S116B(ユーザー「紙の 質感の ような 飾りを なくす」):
/// Wallet の パスと 同じ 平らな 1色(粒子 ・ 繊維 ・ 反りの 光は 出さない ・ 0人 Home の 封筒は 消した)
struct TripPassPaper: View {
    var body: some View {
        LTColor.paper
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 券の ふち。S117G:紙の 厚みの 光 ・ 沈みは やめ、髪の毛 ほどの 線 1本(暗い 地でも 明るい 地でも 形が わかる だけ)
struct TripPassEdge: View {
    var shape: TripPassShape
    var body: some View {
        shape.stroke(Color.black.opacity(0.06), lineWidth: 0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 切り取り線(細い 点線)。左右の 切りこみは 券の 形(TripPassShape)が 同じ 高さで 抜く。S117G:Wallet の パスの 区切りと 同じ くらい 細く うすく
struct TripPassPerforation: View {
    var body: some View {
        Line().stroke(LTColor.paperInk2.opacity(0.22), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [3, 4]))
            .frame(height: 1).frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
}

/// Trip の 券。頭(ラベル + 札 / コード + 名前)→ 切り取り線 → 半券(呼ぶ 側の 中身)。
/// 半券が ない(EmptyView)時は 切りこみを まんなかに。`perforated: false` は 0件の 紙(線 なし ・ 下の 文を 頭に 続ける)
struct TripPass<Stub: View>: View {
    var size: TripPassSize = .large
    /// 大きな 字(SF Pro Bold):行き先の コード「OSA」か「WHERE TO?」
    var code: String
    /// 名前(SF semibold)。nil = 出さない
    var name: String? = nil
    var status: String? = nil
    var live = false
    var showsLabel = true
    var alignment: HorizontalAlignment = .leading
    var perforated = true
    @ViewBuilder var stub: () -> Stub

    @State private var perfY: CGFloat?
    private static var space: String { "tripPass" }
    private var hasStub: Bool { Stub.self != EmptyView.self }
    private var frameAlignment: Alignment { alignment == .center ? .center : (alignment == .trailing ? .trailing : .leading) }

    var body: some View {
        let pad = TripPassRules.padding(size)
        let shape = TripPassShape(radius: TripPassRules.radius, notch: TripPassRules.notch(size), notchY: hasStub && perforated ? perfY : nil)
        VStack(alignment: alignment, spacing: 0) {
            head.padding(.horizontal, pad).padding(.top, pad).padding(.bottom, hasStub ? (perforated ? pad * 0.7 : 0) : pad)
            if hasStub {
                if perforated {
                    TripPassPerforation()
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midY } action: { perfY = $0 }
                    stub().padding(.horizontal, pad).padding(.top, pad * 0.7).padding(.bottom, pad)
                } else {
                    stub().padding(.horizontal, pad).padding(.bottom, pad)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .coordinateSpace(name: Self.space)
        .background { TripPassPaper() }
        .overlay { TripPassEdge(shape: shape) }
        .clipShape(shape)
        .contentShape(shape)
        .compositingGroup()
        .shadow(color: .black.opacity(TripPassRules.shadowOpacity), radius: TripPassRules.shadowRadius(size), y: TripPassRules.shadowRadius(size) * 0.4)   // S117G:やわらかい 影 1つ
    }

    @ViewBuilder private var head: some View {
        VStack(alignment: alignment, spacing: size == .small ? 4 : 8) {
            if showsLabel || status != nil {
                HStack(spacing: 8) {
                    if showsLabel {
                        Text(verbatim: TripPassRules.label).font(LTFont.fixed(TripPassRules.labelSize, weight: .semibold)).tracking(TripPassRules.labelTracking).foregroundStyle(LTColor.paperLabel)
                            .lineLimit(1).minimumScaleFactor(0.8).accessibilityHidden(true)
                    }
                    if alignment != .center { Spacer(minLength: 4) }
                    if let status { TripPassStatus(text: status, live: live) }
                }
            }
            if alignment == .center {
                titleText
                if let name { nameText(name) }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    titleText
                    if let name { nameText(name) }
                }
            }
        }
    }

    private var titleText: some View {
        Text(verbatim: code).font(TripPassRules.codeFont(size)).tracking(TripPassRules.codeTracking(size)).foregroundStyle(LTColor.paperInk)
            .lineLimit(1).minimumScaleFactor(0.6)
    }

    private func nameText(_ n: String) -> some View {
        Text(n).font(LTFont.ui(TripPassRules.nameSize(size), weight: .semibold)).foregroundStyle(LTColor.paperInk)
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
    }
}

extension TripPass where Stub == EmptyView {
    init(size: TripPassSize = .large, code: String, name: String? = nil, status: String? = nil, live: Bool = false, showsLabel: Bool = true, alignment: HorizontalAlignment = .leading) {
        self.init(size: size, code: code, name: name, status: status, live: live, showsLabel: showsLabel, alignment: alignment, perforated: true) { EmptyView() }
    }
}
