import SwiftUI
import WidgetKit

// v96 → S116D:ウィジェットと ライブ アクティビティの 共通の 部品。
// Apple の ウィジェット(天気 ・ 写真 ・ フィットネス ・ バッテリー)と 同じ 作り:
// 字は SF Pro だけ(大きさと 太さで 段を つける)・ 地は 黒 1色 ・ ライムは 1つの 物 だけ ・ 角は 連続曲線 ・ かたむけない ・ 影なし。
// tinted / clear の ホーム画面(accented)では 塗りの 地を 出さない(黒い 塗りは 白く 光って しまう)。

// MARK: - 字の 色(黒い 地の 上)

enum WInk {
    static let primary = Color.white
    /// Apple の secondaryLabel(黒地)と 同じ くらい
    static let secondary = Color.white.opacity(0.62)
    static let tertiary = Color.white.opacity(0.38)
    /// 空きの 枠 ・ 進みの 下地
    static let fill = Color.white.opacity(0.16)
}

// MARK: - Lattag の しるし(アプリアイコンと 同じ 形)

/// 4本の 丸い 棒の #(アイコンの 比率:棒の 太さ 16% ・ 棒の 中心 28% / 72%)
struct WHashShape: Shape {
    func path(in r: CGRect) -> Path {
        let side = min(r.width, r.height)
        let t = side * 0.1644
        var p = Path()
        for c in [0.278, 0.722] {
            p.addRoundedRect(in: CGRect(x: r.minX + side * c - t / 2, y: r.minY, width: t, height: side), cornerSize: CGSize(width: t / 2, height: t / 2))
            p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY + side * c - t / 2, width: side, height: t), cornerSize: CGSize(width: t / 2, height: t / 2))
        }
        return p
    }
}

/// # + まんなかの レンズ。レンズの まわりは すきま(下の 地が 見える)
struct WHashGlyph: View {
    var ink: Color
    /// レンズを 輪に する(黒い 地の 上の ライムなど)。塗りの レンズは アイコンと 同じ(ライムの 上の 黒)
    var hollowLens = false
    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            ZStack {
                WHashShape().fill(ink)
                Circle().frame(width: d * 0.367, height: d * 0.367).blendMode(.destinationOut)
                if hollowLens {
                    Circle().strokeBorder(ink, lineWidth: max(1.2, d * 0.07)).frame(width: d * 0.328, height: d * 0.328)
                } else {
                    Circle().fill(ink).frame(width: d * 0.328, height: d * 0.328)
                }
            }
            .frame(width: d, height: d)
            .compositingGroup()
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Lattag の しるし。`.tile` = ライムの 角丸(22.4%)に 黒い #(アプリアイコン)。`.glyph` = 地なしの #(色 1つ)。
/// accented(tinted / clear の ホーム画面)では 地を 出さず、# だけを アクセントの 色に する。
struct WMark: View {
    enum Style: Equatable { case tile, glyph(Color) }
    var style: Style = .tile
    var size: CGFloat = 20
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Group {
            if mode != .fullColor {
                WHashGlyph(ink: .white, hollowLens: true).frame(width: size * 0.8, height: size * 0.8).widgetAccentable()
            } else {
                switch style {
                case .tile:
                    ZStack {
                        RoundedRectangle(cornerRadius: size * 0.224, style: .continuous).fill(WColor.lime)
                        WHashGlyph(ink: WColor.ground).padding(size * 0.191)
                    }
                case .glyph(let c):
                    WHashGlyph(ink: c, hollowLens: true)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - 時計(秒まで 自動で 動く)

/// のこり時間。`Text(timerInterval:)` は 1秒ごとに 自動で かわる(エントリーを ふやさない)。数字の 幅は そろえる
struct WTimer: View {
    let from: Date
    let to: Date
    var showsHours = true
    var body: some View {
        Text(timerInterval: from...max(to, from.addingTimeInterval(1)), pauseTime: nil, countsDown: true, showsHours: showsHours)
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// 進みの 線(4pt ・ 丸い 端)。`fill` = 進んだ 所の 色
struct WProgressBar: View {
    var value: Double
    var fill: Color = .white
    var track: Color = WInk.fill
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(4, g.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

// MARK: - 今日の 3枚(撮った = 白 / まだ = うすい 枠)

struct WFrames: View {
    var taken: Int
    var limit = 3
    var ink: Color = .white
    var w: CGFloat = 9
    var h: CGFloat = 13
    /// 自分の 撮った こまの ぼかし(App Group)。あれば 中に 入れる
    var thumbs: [String] = []
    var body: some View {
        HStack(spacing: max(3, w * 0.22)) {
            ForEach(0..<limit, id: \.self) { i in
                let shape = RoundedRectangle(cornerRadius: max(2.5, w * 0.24), style: .continuous)
                ZStack {
                    if i < taken {
                        shape.fill(ink)
                        if let img = WImage.load(thumbs[safeW: i]) {
                            Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill()
                                .frame(width: w, height: h).clipShape(shape)
                        }
                    } else {
                        shape.strokeBorder(ink.opacity(0.4), lineWidth: 1.2)
                    }
                }
                .frame(width: w, height: h)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 写真(App Group の 小さな 画像)

/// 写真を 地いっぱいに。tinted / clear では 白黒(写真 ウィジェットと 同じ)
struct WPhotoFill: View {
    var name: String?
    /// 1回 ぼかした 画像を さらに ぼかす(ロック中)
    var blur: CGFloat = 0
    var body: some View {
        // 大きさは 外から 決める(Color.clear が 受けた 大きさ)。写真は その 中に 敷いて 切る(はみ出して 字を 押し出さない)
        Color(white: 0.16)
            .overlay {
                if let img = WImage.load(name) {
                    Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill()
                        .blur(radius: blur, opaque: true)
                }
            }
            .clipped()
    }
}

/// 写真の 下の 字が 読める ための 暗がり(下 55%)
struct WScrim: View {
    var strength = 0.6
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .black.opacity(strength), location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - 鍵(ロック中の しるし。ライムは ここ 1つ)

struct WLockBadge: View {
    var size: CGFloat = 36
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        Group {
            if mode == .fullColor {
                Image(systemName: "lock.fill")
                    .font(WFont.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(WColor.ground)
                    .frame(width: size, height: size)
                    .background(WColor.lime, in: Circle())
            } else {
                // tinted / clear:塗りの 丸は 1色に つぶれる ので、鍵の 形 だけ
                Image(systemName: "lock.fill").font(WFont.system(size: size * 0.5, weight: .bold)).frame(width: size, height: size).widgetAccentable()
            }
        }
        .accessibilityHidden(true)
    }
}

/// F-F-05:撮った 友だちの 顔の 丸。人数に よらず いつも 3つ 重ねた 同じ 形(前 = 1人目の 顔 ・ うしろ 2つ = 影)。
/// 数は 出さない ・ 読まない(読み上げは ウィジェット 全体の 1つの ラベルで)
struct WFaceStack: View {
    var front: FriendRing?
    /// 前の 顔の 地(写真が ない 人の 色)
    var tint: Color = .white.opacity(0.36)
    var size: CGFloat = 24
    var edge: Color = WColor.ground
    var body: some View {
        HStack(spacing: -size * 0.42) {
            ghost(0.14)
            ghost(0.24)
            face
        }
        .accessibilityHidden(true)
    }

    private func ghost(_ o: Double) -> some View {
        Circle().fill(Color.white.opacity(o)).frame(width: size, height: size).overlay(Circle().strokeBorder(edge, lineWidth: max(1.5, size * 0.06)))
    }

    private var face: some View {
        ZStack {
            Circle().fill(tint)
            if let f = front {
                if let img = WImage.load(f.avatar) { Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill() }
                else { Text(f.initial).font(WFont.system(size: max(11, size * 0.44), weight: .bold, design: .rounded)).foregroundStyle(.white) }
            }
        }
        .frame(width: size, height: size).clipShape(Circle()).overlay(Circle().strokeBorder(edge, lineWidth: max(1.5, size * 0.06)))
        .privacySensitive()
    }
}

// MARK: - 余白(写真を 地いっぱいに した ウィジェットの 字は システムの 余白に そろえる)

struct WMargins: ViewModifier {
    @Environment(\.widgetContentMargins) private var margins
    func body(content: Content) -> some View {
        // アプリの 中(案内 ・ DEBUG)では 0 が 来る ので、iPhone の 小 ・ 中の 余白(16)に する
        let m = margins.leading > 0 ? margins : EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        content.padding(m)
    }
}

extension View {
    /// `contentMarginsDisabled()` の ウィジェットで、字の 所だけ システムの 余白を つける
    func wMargins() -> some View { modifier(WMargins()) }
}

extension Array {
    subscript(safeW i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

extension WidgetModel {
    /// 押した 時の 行き先(撮って いない 時は 撮る。9:00 まえは 待つ 画面)
    var openTarget: URL {
        if beforeNine { return LattagShared.Link.develop }
        return shots == 0 ? LattagShared.Link.shoot : LattagShared.Link.yesterday()
    }
    /// 「つぎ」の 行き先(Lattag の 中の リンク だけ)
    var nextURL: URL {
        if let s = next?.url, let u = URL(string: s), u.scheme == LattagShared.Link.shoot.scheme { return u }
        return LattagShared.Link.shoot
    }
}
