import SwiftUI
import UIKit

// 段階109:デコの 見た目(フィードの カード ・ 大きく ひらく ・ 編集で 同じ 部品)。
// 軽い SwiftUI の 形 だけ(絵に して 毎コマ 作らない)。かげは 層ごとに 1回(compositingGroup)。
// 長押しの のぞき見(DecoPeekS109):デコを かくして 写真を 大きく + タグ ・ ひとこと ・ 場所 ・ 時刻 ・ 曲。
// のぞき見は 押せない 上の 窓(isUserInteractionEnabled = false)なので、指は 下の カードの 長押しの まま(はなすと とじる ・ スクロールも とめない)。

// MARK: - 形

/// ばくはつ(12の とがり)
struct DecoBurstShapeS109: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        for i in 0..<24 {
            let a = -Double.pi / 2 + Double(i) * .pi / 12, rad = i % 2 == 0 ? R : R * 0.68
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rad, y: c.y + CGFloat(sin(a)) * rad)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath(); return p
    }
}

/// 手がきの 矢印(ゆるい カーブ + 先)
struct DecoArrowShapeS109: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let w = r.width, h = r.height
        let tip = CGPoint(x: r.minX + w * 0.94, y: r.minY + h * 0.62)
        p.move(to: CGPoint(x: r.minX + w * 0.06, y: r.minY + h * 0.3))
        p.addQuadCurve(to: tip, control: CGPoint(x: r.minX + w * 0.5, y: r.minY + h * 0.95))
        p.move(to: CGPoint(x: tip.x - w * 0.2, y: tip.y - h * 0.08))
        p.addLine(to: tip)
        p.addLine(to: CGPoint(x: tip.x - w * 0.1, y: tip.y - h * 0.42))
        return p
    }
}

/// 手がきの まる(すこし ずれて 重なる 線)
struct DecoLoopShapeS109: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let c = CGPoint(x: r.midX, y: r.midY), rx = r.width / 2, ry = r.height / 2
        for i in 0...40 {
            let t = Double(i) / 40 * (2 * .pi + 0.55) - 2.2
            let k = 1 - 0.07 * Double(i) / 40
            let pt = CGPoint(x: c.x + CGFloat(cos(t) * k) * rx, y: c.y + CGFloat(sin(t) * k) * ry)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        return p
    }
}

/// マスキングテープ(はしが ぎざぎざ)
struct DecoTapeShapeS109: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let n = 5, step = r.height / CGFloat(n), j = r.height * 0.09
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        for i in 0..<n { p.addLine(to: CGPoint(x: r.maxX - (i % 2 == 0 ? j : 0), y: r.minY + step * (CGFloat(i) + 0.5))); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + step * CGFloat(i + 1))) }
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        for i in (0..<n).reversed() { p.addLine(to: CGPoint(x: r.minX + (i % 2 == 0 ? j : 0), y: r.minY + step * (CGFloat(i) + 0.5))); p.addLine(to: CGPoint(x: r.minX, y: r.minY + step * CGFloat(i))) }
        p.closeSubpath(); return p
    }
}

/// ペンの 線(点は まん中からの ずれ ・ 写真の 幅 = unit)
struct DecoPenShapeS109: Shape {
    let points: [CGPoint]
    let unit: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let pts = points.map { CGPoint(x: r.midX + $0.x * unit, y: r.midY + $0.y * unit) }
        guard let first = pts.first else { return p }
        p.move(to: first)
        if pts.count == 2 { p.addLine(to: pts[1]); return p }
        for i in 1..<pts.count {
            let mid = CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2)
            i == 1 ? p.addLine(to: mid) : p.addQuadCurve(to: mid, control: pts[i - 1])
        }
        p.addLine(to: pts[pts.count - 1])
        return p
    }
    /// 線が 入る 枠(まん中 基準)
    static func extent(_ points: [CGPoint], unit: CGFloat, pad: CGFloat) -> CGSize {
        let ex = points.map { abs($0.x) }.max() ?? 0, ey = points.map { abs($0.y) }.max() ?? 0
        return CGSize(width: ex * unit * 2 + pad * 2, height: ey * unit * 2 + pad * 2)
    }
}

// MARK: - 1つの デコ

/// 1つの デコ(scale 1 ・ まっすぐ)。大きさは 写真の 幅(unit)に 合わせる ので どの 画面でも 同じ 見え方
struct DecoPieceViewS109: View {
    let kind: DecoKindS109
    let unit: CGFloat
    var date: Date? = nil
    private static let ink = LTColor.limeInk

    var body: some View {
        content.accessibilityHidden(true)
    }

    private var w: CGFloat { unit * DecoRulesS109.stampWidth }

    @ViewBuilder private var content: some View {
        switch kind {
        case .stamp(let s, let c): stamp(s, c.color)
        case .text(let t, let style, let c): text(t, style, c)
        case .pen(let pts, let width, let c):
            let lw = unit * (0.006 + 0.004 * CGFloat(width))
            let size = DecoPenShapeS109.extent(pts, unit: unit, pad: lw * 2)
            ZStack {
                DecoPenShapeS109(points: pts, unit: unit).stroke(Color.black.opacity(0.22), style: StrokeStyle(lineWidth: lw + 2.5, lineCap: .round, lineJoin: .round))
                DecoPenShapeS109(points: pts, unit: unit).stroke(c.color, style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
            }
            .frame(width: size.width, height: size.height)
        }
    }

    @ViewBuilder private func stamp(_ s: DecoStampS109, _ c: Color) -> some View {
        let edge = max(2, w * 0.045)
        switch s {
        case .heart:
            ZStack {
                HeartShape().stroke(.white, style: StrokeStyle(lineWidth: w * 0.13, lineJoin: .round))
                HeartShape().stroke(c, style: StrokeStyle(lineWidth: w * 0.075, lineJoin: .round))
            }.frame(width: w * 0.8, height: w * 0.74)
        case .burst:
            DecoBurstShapeS109().fill(c).background { DecoBurstShapeS109().stroke(.white, style: StrokeStyle(lineWidth: edge * 2, lineJoin: .round)) }
                .frame(width: w * 0.78, height: w * 0.78)
        case .saiko, .emo, .wakaru, .matteta:
            Text(s.label).font(LTFont.fixed(w * (s == .matteta ? 0.17 : 0.2), weight: .black)).foregroundStyle(Self.ink).lineLimit(1).fixedSize()
                .padding(.horizontal, w * 0.09).padding(.vertical, w * 0.05)
                .background(c, in: RoundedRectangle(cornerRadius: w * 0.08, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: w * 0.08, style: .continuous).strokeBorder(.white, lineWidth: edge))
        case .tape:
            DecoTapeShapeS109().fill(c.opacity(0.86)).frame(width: w * 1.05, height: w * 0.27)
        case .date:
            DateStamp(text: HomeV134Rules.stamp(date ?? Date()), size: w * 0.17).lineLimit(1).fixedSize()
        case .sparkle:
            ZStack {
                SparkShape().fill(c).background { SparkShape().stroke(.white.opacity(c == .white ? 0 : 1), style: StrokeStyle(lineWidth: edge * 1.6, lineJoin: .round)) }
                    .frame(width: w * 0.5, height: w * 0.5)
                SparkShape().fill(c).frame(width: w * 0.2, height: w * 0.2).offset(x: w * 0.3, y: -w * 0.22)
            }.frame(width: w * 0.8, height: w * 0.7)
        case .arrow:
            ZStack {
                DecoArrowShapeS109().stroke(.white, style: StrokeStyle(lineWidth: w * 0.1, lineCap: .round, lineJoin: .round))
                DecoArrowShapeS109().stroke(c, style: StrokeStyle(lineWidth: w * 0.055, lineCap: .round, lineJoin: .round))
            }.frame(width: w * 0.95, height: w * 0.5)
        case .circle:
            DecoLoopShapeS109().stroke(c, style: StrokeStyle(lineWidth: w * 0.05, lineCap: .round, lineJoin: .round))
                .frame(width: w * 1.15, height: w * 0.82)
        case .star:
            StarShape().fill(c).background { StarShape().stroke(.white, style: StrokeStyle(lineWidth: edge * 2, lineJoin: .round)) }
                .frame(width: w * 0.62, height: w * 0.62)
        }
    }

    @ViewBuilder private func text(_ t: String, _ style: DecoTextStyleS109, _ c: DecoColorS109) -> some View {
        let size = unit * DecoRulesS109.textSize
        switch style {
        case .pen:
            Text(t).font(LTFont.hand(size * 1.1)).foregroundStyle(c.color).lineLimit(1).fixedSize()
                .shadow(color: .black.opacity(0.55), radius: 1.2, y: 0.5)
        case .sticker:
            Text(t).font(LTFont.fixed(size * 0.9, weight: .black)).foregroundStyle(Self.ink).lineLimit(1).fixedSize()
                .padding(.horizontal, size * 0.45).padding(.vertical, size * 0.22)
                .background(c.color, in: Capsule())
                .overlay(Capsule().strokeBorder(.white, lineWidth: max(2, size * 0.12)))
        }
    }
}

// MARK: - 写真の 上の 層

/// 写真の 上の デコ(位置は 0〜1 ・ 大きさ ・ 角度)。かげは 層ごとに 1回
struct DecoLayerS109: View {
    let decos: [PostDecoS109]
    var date: Date? = nil
    /// 押すと だれの デコか(nil = 押せない)
    var onTap: ((PostDecoS109) -> Void)? = nil

    var body: some View {
        GeometryReader { g in
            ZStack {
                ForEach(decos) { d in
                    DecoPieceViewS109(kind: d.kind, unit: g.size.width, date: date)
                        .scaleEffect(d.scale)
                        .rotationEffect(.degrees(d.rot))
                        .contentShape(Rectangle())
                        .position(DecoRulesS109.point(d, in: g.size))
                        .onTapGesture { onTap?(d) }
                        .allowsHitTesting(onTap != nil)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 3, y: 2)
        .accessibilityHidden(true)
    }
}

// MARK: - だれの デコか

/// デコを 押すと 出る 小さな 札(顔 + 「〇〇のデコ」・ 消せる 人には「はがす」)
struct DecoChipS109: View {
    let deco: PostDecoS109
    var onRemove: (() -> Void)? = nil
    private var store: PostDecoStoreS109 { PostDecoStoreS109.shared }

    var body: some View {
        HStack(spacing: 8) {
            LTAvatar(name: deco.authorName, id: deco.authorID, image: store.faces[deco.authorID], size: 24)
            Text(LTCopy.s109DecoBy(name: deco.mine ? String(localized: "あなた") : deco.authorName))
                .font(LTFont.ui(13, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            if let onRemove {
                Button(action: onRemove) {
                    Text(LTCopy.s109DecoRemove).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.button))
                .accessibilityIdentifier("deco.chip.remove")
            }
        }
        .padding(.leading, 8).padding(.trailing, onRemove == nil ? 14 : 2)
        .frame(minHeight: 40)
        .background(Color.black.opacity(0.72), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        .fixedSize()
        .task(id: deco.authorID) { await store.face(deco.authorID, url: deco.avatarUrl) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("deco.chip")
    }

    /// 札の 置き場所:デコの 上(上に はみ出す 時は 下)。写真の 中に おさめる
    static func position(for d: PostDecoS109, in size: CGSize) -> CGPoint {
        let p = DecoRulesS109.point(d, in: size)
        let dy = size.width * 0.16 * CGFloat(d.scale) + 30
        let y = p.y - dy > 28 ? p.y - dy : min(size.height - 28, p.y + dy)
        return CGPoint(x: min(size.width - 90, max(90, p.x)), y: y)
    }
}

// MARK: - 長押しの のぞき見

/// のぞき見に 出す 中身(投稿の 詳しい こと)
struct DecoPeekContentS109: Equatable {
    var id: String
    var image: UIImage?
    var name: String
    var friendID: String
    var avatar: UIImage?
    var shotLine: String?
    var caption: String?
    var tags: [String]
    var music: String?
    var date: Date?
    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.image === b.image }
}

/// 長押しの 間 だけ 出る 上の 窓。押せない(指は 下の カードの まま)・ はなすと とじる
@MainActor
final class DecoPeekS109 {
    static let shared = DecoPeekS109()
    @MainActor @Observable final class Model {
        var content: DecoPeekContentS109?
        var shown = false
    }
    let model = Model()
    private var window: UIWindow?
    private var hideToken = 0

    var isShown: Bool { model.shown }

    func show(_ c: DecoPeekContentS109, reduceMotion: Bool) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        if window == nil || window?.windowScene !== scene {
            let w = UIWindow(windowScene: scene)
            w.windowLevel = .statusBar + 1
            w.backgroundColor = .clear
            w.isUserInteractionEnabled = false               // 押せない:指は 下の 長押しの まま
            let host = UIHostingController(rootView: DecoPeekViewS109(model: model))
            host.view.backgroundColor = .clear
            w.rootViewController = host
            window = w
        }
        hideToken += 1
        model.content = c
        window?.isHidden = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : LTMotion.sheet) { model.shown = true }
    }

    func hide(reduceMotion: Bool) {
        guard model.shown else { return }
        hideToken += 1
        let token = hideToken
        withAnimation(.easeOut(duration: reduceMotion ? 0.12 : 0.18)) { model.shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
            guard let self, self.hideToken == token else { return }
            self.window?.isHidden = true
            self.model.content = nil
        }
    }
}

/// のぞき見の 画面:黒の 上に きれいな 写真(デコ なし)+ 下に 投稿の こと(写真に 重ねない)
struct DecoPeekViewS109: View {
    let model: DecoPeekS109.Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.black.opacity(model.shown ? 0.94 : 0).ignoresSafeArea()
                if let c = model.content { card(c, in: g.size, safe: g.safeAreaInsets) }
            }
        }
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
    }

    /// 写真の 高さ:下の 詳しい ことが 入る だけ のこす(短い 画面では 写真を 少し 小さく)
    static func photoSize(screen: CGSize, details: CGFloat) -> CGSize {
        let h = min(screen.width * 4 / 3, max(200, screen.height - details))
        return CGSize(width: h * 3 / 4, height: h)
    }

    private func card(_ c: DecoPeekContentS109, in size: CGSize, safe: EdgeInsets) -> some View {
        let photo = Self.photoSize(screen: CGSize(width: size.width, height: size.height), details: 210)
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                LTAvatar(name: c.name, id: c.friendID, image: c.avatar, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.name).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    if let l = c.shotLine { Text(l).font(LTFont.ui(12, weight: .medium)).foregroundStyle(LTColor.ink2).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, LTSpacing.gutter).padding(.bottom, 10)
            ZStack {
                LTColor.surface2
                if let img = c.image { Image(uiImage: img).resizable().scaledToFill() }
            }
            .frame(width: photo.width, height: photo.height)
            .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                if let d = c.date { DateStamp(text: HomeV134Rules.stamp(d)).padding(.leading, 16).padding(.bottom, 14) }
            }
            .frame(maxWidth: .infinity)
            .scaleEffect(model.shown || reduceMotion ? 1 : 0.94)
            details(c)
                .padding(.horizontal, LTSpacing.gutter).padding(.top, 14)
                .offset(y: model.shown || reduceMotion ? 0 : 10)
            Spacer(minLength: 0)
        }
        .opacity(model.shown ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("deco.peek")
    }

    private func details(_ c: DecoPeekContentS109) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let t = c.caption { Text(t).font(LTFont.ui(17, weight: .bold)).foregroundStyle(.white).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
            if !c.tags.isEmpty || c.music != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { tagRow(c.tags); if let m = c.music { FeedSongV97(line: m) } }
                    VStack(alignment: .leading, spacing: 8) { tagRow(c.tags); if let m = c.music { FeedSongV97(line: m) } }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tagRow(_ tags: [String]) -> some View {
        HStack(spacing: 12) { ForEach(Array(tags.enumerated()), id: \.offset) { _, t in FeedTagV97(text: t) } }
    }
}
