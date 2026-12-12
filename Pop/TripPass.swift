import SwiftUI

// 段階58(4-B):Trip の 券は これ 1つ。0件 ・ 一覧 ・ 部屋 ・ 設定 ・ おわる ・ 搭乗ゲート で 同じ 部品を 使う。
// 言葉は 0件の 紙の 搭乗券(ユーザーが 決めた 形)に そろえる:
//   紙(TripPassPaper ・ v173 で 封筒と 同じ 紙に)・ 左右の 切りこみ ・ 点線の 切り取り線 ・「LATTAG TRIP」の スタンプ字 ・
//   Barlow の 大きな コード(OSA / WHERE TO?)・ SF の 名前 ・ 黒い 札(いま の Trip は ライムの 点)。
// 大きさは large / medium / small の 3つ だけ。傾けるのは 0件の 紙 だけ(呼ぶ 側で `TripPassRules.tilt`)。

enum TripPassSize: CaseIterable { case large, medium, small }

enum TripPassRules {
    /// 券の 頭の ラベル(ブランド名から 作る ・ 古い「LATER」は 出さない)
    static var label: String { Brand.caps + " TRIP" }
    static let labelSize: CGFloat = 12
    static let radius = LTRadius.pass
    /// 0件の 紙だけ 少し 傾ける(紙は 傾けて よい)
    static let tilt: Double = -1

    static func codeSize(_ s: TripPassSize) -> CGFloat { switch s { case .large: 64; case .medium: 46; case .small: 30 } }
    static func nameSize(_ s: TripPassSize) -> CGFloat { switch s { case .large: 19; case .medium: 22; case .small: 16 } }
    static func padding(_ s: TripPassSize) -> CGFloat { switch s { case .large: 22; case .medium: 18; case .small: 14 } }
    static func notch(_ s: TripPassSize) -> CGFloat { switch s { case .large: 10; case .medium: 9; case .small: 7 } }
    /// 内側の 細い 点線(大きい 紙 だけ ・ 0件と 同じ)
    static func innerLine(_ s: TripPassSize) -> Bool { s == .large }
    static func shadowRadius(_ s: TripPassSize) -> CGFloat { switch s { case .large: 18; case .medium: 16; case .small: 10 } }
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
            Text(text).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7)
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
    var valueFont: Font = LTFont.display(26)

    var body: some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(label).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel).lineLimit(1)
            Text(value).font(valueFont).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// v173:券の 紙(0件の 主役 ・ 一覧 ・ 部屋 ・ ゲート で 同じ)。0人 Home の 封筒と 同じ 紙:
/// クリームの 階調 + 1回 だけ 描いた 粒子と 繊維の 絵(並べて 敷く ・ 毎コマ 計算しない)+ 紙の ゆるい 反りに 当たる 光の 帯
struct TripPassPaper: View {
    var body: some View {
        ZStack {
            ZeroPaperV172(sheen: true)
            Image(uiImage: ZeroPaperTextureV172.grain).resizable(resizingMode: .tile)
            LinearGradient(stops: ZeroEnvelopeLayerV172.curlSheen, startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 券の ふち:上は 光、下は 少し 沈む(紙の 厚み)
struct TripPassEdge: View {
    var shape: TripPassShape
    var body: some View {
        shape.stroke(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.15), LTColor.chekiInkV169.opacity(0.18)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 切り取り線(点線)。左右の 切りこみは 券の 形(TripPassShape)が 同じ 高さで 抜く
struct TripPassPerforation: View {
    var body: some View {
        Line().stroke(LTColor.paperInk2.opacity(0.35), style: StrokeStyle(lineWidth: 1.4, dash: [5, 4]))
            .frame(height: 1.4).frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
}

/// Trip の 券。頭(ラベル + 札 / コード + 名前)→ 切り取り線 → 半券(呼ぶ 側の 中身)。
/// 半券が ない(EmptyView)時は 切りこみを まんなかに。`perforated: false` は 0件の 紙(線 なし ・ 下の 文を 頭に 続ける)
struct TripPass<Stub: View>: View {
    var size: TripPassSize = .large
    /// 大きな 字(Barlow):行き先の コード「OSA」か「WHERE TO?」
    var code: String
    /// 名前(SF heavy)。nil = 出さない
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
        .overlay {
            if TripPassRules.innerLine(size) {
                RoundedRectangle(cornerRadius: TripPassRules.radius - 9, style: .continuous).inset(by: 9)
                    .strokeBorder(LTColor.paperInk2.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .accessibilityHidden(true)
            }
        }
        .overlay { TripPassEdge(shape: shape) }
        .clipShape(shape)
        .contentShape(shape)
        .compositingGroup()
        .shadow(color: .black.opacity(0.45), radius: 1.2, y: 1)                                       // v173:近い 影(紙の ふち)
        .shadow(color: .black.opacity(0.55), radius: TripPassRules.shadowRadius(size), y: TripPassRules.shadowRadius(size) * 0.75)
    }

    @ViewBuilder private var head: some View {
        VStack(alignment: alignment, spacing: size == .small ? 4 : 8) {
            if showsLabel || status != nil {
                HStack(spacing: 8) {
                    if showsLabel {
                        Text(verbatim: TripPassRules.label).font(LTFont.stamp(TripPassRules.labelSize)).tracking(2.2).foregroundStyle(LTColor.paperLabel)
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
        Text(verbatim: code).font(LTFont.display(TripPassRules.codeSize(size))).tracking(0.6).foregroundStyle(LTColor.paperInk)
            .lineLimit(1).minimumScaleFactor(0.6)
    }

    private func nameText(_ n: String) -> some View {
        Text(n).font(LTFont.ui(TripPassRules.nameSize(size), weight: .heavy)).foregroundStyle(LTColor.paperInk)
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
    }
}

extension TripPass where Stub == EmptyView {
    init(size: TripPassSize = .large, code: String, name: String? = nil, status: String? = nil, live: Bool = false, showsLabel: Bool = true, alignment: HorizontalAlignment = .leading) {
        self.init(size: size, code: code, name: name, status: status, live: live, showsLabel: showsLabel, alignment: alignment, perforated: true) { EmptyView() }
    }
}
