import SwiftUI

// v99 → S116C:はじめての 説明の 8場面(Friends 4 ・ Trip 4)。ぜんぶ「時間 t(場面の はじめ から の 秒)の 関数」で 描く(一時停止 = 時計を 止める だけ)。
// Apple の 機能紹介の ように 3つの 層:うしろ(輪 ・ 空 ・ 星 ・ 航路)→ まん中(写真の 枠 ・ パス ・ 席)→ 手前(SF Symbols の 丸 ・ 数)。
// 層ごとに 場面の 間 ゆっくり 横に ずれる(視差 ・ IntroLayer.drift)。動きは offset / scaleEffect / opacity だけ(かたむけない ・ ぼかさない)。
// 写真は 説明用の 色の 絵(山と 丘の 平らな 絵 ・ 本番の 写真は 使わない)・ 人は 頭文字 + 色の 丸。

private let lime = LTColor.lime
private typealias M = IntroMath

/// 視差(層ごとの 横の ずれ)
enum IntroLayer {
    /// 場面の 間に -amp/2 → +amp/2 へ ずれる(うしろの 層 ほど 大きく)
    static func drift(_ t: Double, _ amp: CGFloat) -> CGFloat { amp * CGFloat(M.clamp(t / 3.6) - 0.5) }
}

/// 説明用の 写真(色の 絵 6枚)
private enum IntroPhoto {
    static let pairs: [(String, String)] = [("F2A65A", "7A3E5A"), ("8FB8D8", "2A3A5A"), ("E8C39A", "5A3A2A"), ("B7D9A0", "2A4A3A"), ("D98A9A", "3A2A4A"), ("F0D87A", "6A4A2A")]
    static func fill(_ i: Int) -> LinearGradient {
        let p = pairs[((i % 6) + 6) % 6]
        return LinearGradient(colors: [Color(hex: p.0), Color(hex: p.1)], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - 部品

/// 丘の 形(写真の 中の 平らな 絵)
private struct IHill: Shape {
    var peak: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.55))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.4), control: CGPoint(x: r.minX + r.width * peak, y: r.minY - r.height * 0.3))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// 説明用の 写真(空の 色 + 太陽 + 遠い 山 + 近い 丘)
private struct IPhoto: View {
    var i: Int
    var w: CGFloat
    var h: CGFloat
    var r: CGFloat = 16
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        ZStack(alignment: .bottom) {
            IntroPhoto.fill(i)
            Circle().fill(.white.opacity(0.7)).frame(width: w * 0.17, height: w * 0.17)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, h * 0.2).padding(.trailing, w * 0.2)
            IHill(peak: 0.3 + 0.12 * Double(i % 3)).fill(.black.opacity(0.16)).frame(height: h * 0.44)
            IHill(peak: 0.72 - 0.14 * Double(i % 2)).fill(.black.opacity(0.26)).frame(height: h * 0.27)
        }
        .frame(width: w, height: h)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }
}

/// 人の 丸(頭文字 + 色)。ring = 地の 色の ふち(重なった 時に 切りはなす)
private struct IAvatar: View {
    var name: String = ""
    var symbol: String? = nil
    let i: Int
    var d: CGFloat = 58
    var ring = false
    var body: some View {
        ZStack {
            Circle().fill(IntroPhoto.fill(i + 2))
            if let symbol {
                Image(systemName: symbol).font(LTFont.fixed(d * 0.42, weight: .bold)).foregroundStyle(.white.opacity(0.95))
            } else {
                Text(String(name.prefix(1))).font(LTFont.fixed(d * 0.4, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.95))
            }
        }
        .frame(width: d, height: d)
        .overlay { if ring { Circle().strokeBorder(LTColor.sheet, lineWidth: max(2.5, d * 0.07)).padding(-max(2.5, d * 0.07)) } }
    }
}

/// 空いた 枠(点線 ・ うすい カメラ)
private struct ISlot: View {
    var w: CGFloat
    var h: CGFloat
    var r: CGFloat = 16
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        shape.fill(LTColor.surface2)
            .overlay(shape.strokeBorder(LTColor.hairline2, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])))
            .overlay(Image(systemName: "camera.fill").font(LTFont.fixed(w * 0.2, weight: .semibold)).foregroundStyle(LTColor.ink3))
            .frame(width: w, height: h)
    }
}

/// 夜の 膜(写真を かくす ・ うすい # だけ 見える)
private struct IVeil: View {
    var w: CGFloat
    var h: CGFloat
    var r: CGFloat = 16
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        shape.fill(LTColor.surface3)
            .overlay(HV72HashShape().fill(lime.opacity(0.22)).frame(width: w * 0.36, height: w * 0.36))
            .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 1))
            .frame(width: w, height: h)
    }
}

/// 手前の 丸い しるし(SF Symbols)
private struct IBadge: View {
    let symbol: String
    var d: CGFloat = 40
    var fill: Color = LTColor.surface4
    var ink: Color = LTColor.ink
    var body: some View {
        Image(systemName: symbol).font(LTFont.fixed(d * 0.42, weight: .bold)).foregroundStyle(ink)
            .frame(width: d, height: d)
            .background(fill, in: Circle())
            .overlay(Circle().strokeBorder(LTColor.sheet, lineWidth: 3).padding(-3))
    }
}

/// 小さな 札(時計 ・ 数)。左に SF Symbol
private struct IPill<Content: View>: View {
    var symbol: String
    var tint: Color = LTColor.ink2
    @ViewBuilder var label: Content
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(LTFont.fixed(14, weight: .bold)).foregroundStyle(tint)
            label.font(LTFont.fixed(17, weight: .heavy)).monospacedDigit().foregroundStyle(LTColor.ink)
        }
        .padding(.horizontal, 14).frame(height: 36)
        .background(LTColor.surface2, in: Capsule())
        .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
    }
}

/// 数字が 下から 入れかわる(TimelineView の 中なので 自分で 動かす)
private struct IRoll: View {
    let from: String
    let to: String
    let p: Double
    var body: some View {
        ZStack {
            Text(verbatim: from).offset(y: -18 * CGFloat(p)).opacity(1 - p)
            Text(verbatim: to).offset(y: 18 * CGFloat(1 - p)).opacity(p)
        }
        .clipped()
    }
}

/// うしろの 層:しぼりの 輪(ゆっくり ずれる)
private struct IRings: View {
    var t: Double
    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { n in
                Circle().strokeBorder(.white.opacity(0.05 + 0.015 * Double(2 - n)), lineWidth: 1)
                    .frame(width: 200 + CGFloat(n) * 110, height: 200 + CGFloat(n) * 110)
                    .scaleEffect(0.96 + 0.04 * M.ease(t, 0.05 * Double(n), 0.9))
            }
        }
        .offset(x: IntroLayer.drift(t, 22))
    }
}

/// うしろの 層:朝の 光(ライムの 丸が 下から のぼる ・ うすく)
private struct ISunrise: View {
    var t: Double
    var start: Double = 0.2
    var body: some View {
        Circle().fill(RadialGradient(colors: [lime.opacity(0.32), lime.opacity(0.08), .clear], center: .center, startRadius: 10, endRadius: 210))
            .frame(width: 420, height: 420)
            .offset(x: IntroLayer.drift(t, 20), y: 230 - 120 * CGFloat(M.ease(t, start, 1.4)))
            .opacity(M.ease(t, start, 0.8))
    }
}

/// 3つの 写真の 枠(Friends の 1〜3場面で 同じ 位置 = 場面を またいで 続いて 見える)
private enum IFrames {
    static let w: CGFloat = 100
    static var h: CGFloat { w * 4 / 3 }
    static let gap: CGFloat = 14
    static let names = [String(localized: "れな"), String(localized: "そら"), String(localized: "みお")]
    static func x(_ i: Int) -> CGFloat { CGFloat(i - 1) * (w + gap) }
}

private let friendNames = [String(localized: "ゆい"), String(localized: "れな"), String(localized: "そら"), String(localized: "みお"), String(localized: "ここ"), String(localized: "りく")]

struct IntroSceneView: View {
    let kind: IntroKind
    let index: Int
    let t: Double
    let reduce: Bool

    var body: some View {
        ZStack {
            switch (kind, index) {
            case (.friends, 0): FShoot(t: t)
            case (.friends, 1): FSleep(t: t)
            case (.friends, 2): FOpen(t: t)
            case (.friends, 3): FConnect(t: t)
            case (.trip, 0): TPrint(t: t)
            case (.trip, 1): TBoard(t: t)
            case (.trip, 2): TShare(t: t)
            case (.trip, _): TDevelop(t: t)
            default: EmptyView()
            }
        }
        .frame(width: 390, height: 440)
    }
}

// MARK: - Friends

/// 1:友だちも、1日3枚。空いた 3つの 枠に 1枚ずつ 写る(白い 光 → 写真 → 撮った 人の 丸)
private struct FShoot: View {
    let t: Double
    static let shots = [0.7, 1.4, 2.1]
    var body: some View {
        let n = Self.shots.filter { t >= $0 }.count
        ZStack {
            IRings(t: t)
            ForEach(0..<3, id: \.self) { i in
                frame(i).offset(x: IFrames.x(i) + IntroLayer.drift(t, 8), y: 34)
            }
            IPill(symbol: "camera.fill") {
                IRoll(from: "\(max(0, n - 1))/3", to: "\(n)/3", p: n == 0 ? 1 : M.ease(t, Self.shots[n - 1], 0.3))
                    .frame(width: 34, height: 22)
            }
            .offset(y: -116)
            .opacity(M.ease(t, 0.1, 0.4))
        }
    }

    private func frame(_ i: Int) -> some View {
        let at = Self.shots[i]
        let w = IFrames.w, h = IFrames.h
        let p = M.ease(t, at, 0.45)
        let flash = t >= at ? max(0, 1 - (t - at) / 0.35) : 0
        return ZStack(alignment: .bottomTrailing) {
            ISlot(w: w, h: h)
            IPhoto(i: i, w: w, h: h).opacity(p).scaleEffect(0.94 + 0.06 * p)
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white).frame(width: w, height: h).opacity(flash * 0.85)
            IAvatar(name: IFrames.names[i], i: i + 1, d: 32, ring: true)
                .offset(x: 9, y: 9)
                .scaleEffect(M.pop(t, at + 0.15, 0.4))
        }
        .frame(width: w, height: h)
        .opacity(M.ease(t, 0.05 * Double(i), 0.4))
        .scaleEffect(0.92 + 0.08 * M.ease(t, 0.05 * Double(i), 0.5))
    }
}

/// 2:夜は、ひみつ。空が 夜に なり、3枚に 膜が かかって 鍵が かかる。時計は 23:59 → 0:00
private struct FSleep: View {
    let t: Double
    static let locks = [1.2, 1.4, 1.6]
    private static let stars: [(CGFloat, CGFloat, CGFloat)] = [(-150, -170, 2), (-96, -138, 1.5), (-40, -188, 2.5), (34, -160, 1.5), (88, -196, 2), (148, -150, 1.5),
                                                               (-168, -92, 1.5), (166, -96, 2.5), (-122, -60, 2), (120, -50, 1.5), (-60, -112, 1.5), (60, -118, 2)]
    var body: some View {
        ZStack {
            // 空(夜に なる)と 星
            LinearGradient(colors: [LTColor.surface1, .clear], startPoint: .top, endPoint: .bottom)
                .frame(width: 390, height: 440).opacity(M.ease(t, 0.1, 0.8))
            ForEach(Self.stars.indices, id: \.self) { j in
                let s = Self.stars[j]
                Circle().fill(.white).frame(width: s.2, height: s.2)
                    .offset(x: s.0 + IntroLayer.drift(t, 26), y: s.1)
                    .opacity(0.7 * M.ease(t, 0.25 + 0.05 * Double(j), 0.5))
            }
            Image(systemName: "moon.fill").font(LTFont.fixed(34, weight: .semibold)).foregroundStyle(LTColor.ink)
                .offset(x: 136 + IntroLayer.drift(t, 14), y: -150 + 16 * CGFloat(1 - M.ease(t, 0.2, 0.9)))
                .opacity(M.ease(t, 0.2, 0.6))
            ForEach(0..<3, id: \.self) { i in
                frame(i).offset(x: IFrames.x(i) + IntroLayer.drift(t, 8), y: 34)
            }
            IPill(symbol: "moon.stars.fill") {
                IRoll(from: "23:59", to: "0:00", p: M.ease(t, 0.8, 0.4)).frame(width: 52, height: 22)
            }
            .offset(y: -116)
        }
    }

    private func frame(_ i: Int) -> some View {
        let at = Self.locks[i]
        let w = IFrames.w, h = IFrames.h
        let v = M.ease(t, at, 0.35)
        return ZStack {
            IPhoto(i: i, w: w, h: h)
            IVeil(w: w, h: h).opacity(v)
            IBadge(symbol: "lock.fill", d: 38).scaleEffect(M.pop(t, at + 0.1, 0.4)).opacity(t >= at + 0.1 ? 1 : 0)
        }
        .frame(width: w, height: h)
    }
}

/// 3:9:00に、みんなでひらく。朝の 光が のぼり、膜が 1枚ずつ とけて 鍵が あく → ハート
private struct FOpen: View {
    let t: Double
    static let opens = [0.9, 1.1, 1.3]
    var body: some View {
        ZStack {
            ISunrise(t: t, start: 0.1)
            ForEach(0..<3, id: \.self) { i in
                frame(i).offset(x: IFrames.x(i) + IntroLayer.drift(t, 8), y: 34)
            }
            IPill(symbol: "sun.max.fill", tint: lime) { Text(verbatim: "9:00") }
                .scaleEffect(0.9 + 0.1 * M.pop(t, 0, 0.45))
                .offset(y: -116)
        }
    }

    private func frame(_ i: Int) -> some View {
        let at = Self.opens[i]
        let w = IFrames.w, h = IFrames.h
        let v = 1 - M.ease(t, at, 0.6)
        let heart = 2.2 + 0.15 * Double(i)
        return ZStack(alignment: .topTrailing) {
            IPhoto(i: i, w: w, h: h).scaleEffect(1.04 - 0.04 * M.ease(t, at, 0.8))
            IVeil(w: w, h: h).opacity(v)
            IBadge(symbol: t >= at ? "lock.open.fill" : "lock.fill", d: 38)
                .frame(width: w, height: h)
                .opacity(1 - M.ease(t, at + 0.15, 0.3))
            IBadge(symbol: "heart.fill", d: 34, fill: PopColor.pink, ink: LTColor.paperInk)
                .offset(x: 10, y: -10)
                .scaleEffect(M.pop(t, heart, 0.4)).opacity(t >= heart ? 1 : 0)
        }
        .frame(width: w, height: h)
    }
}

/// 4:@IDでつながる。さがす 欄に @ID → 結果の 行 → ＋ を 押す → 2人が よって 線で つながる
private struct FConnect: View {
    let t: Double
    private let text = Array("@yui_k")
    var body: some View {
        let n = min(text.count, max(0, Int((t - 0.1) / 0.15)))
        let added = t >= 2.0
        let meet = M.ease(t, 2.1, 0.6)
        ZStack {
            IRings(t: t).offset(y: 110).opacity(0.8)
            // さがす 欄
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(LTFont.fixed(16, weight: .semibold)).foregroundStyle(LTColor.ink2)
                Text(String(text.prefix(n))).font(LTFont.fixed(17, weight: .semibold)).foregroundStyle(LTColor.ink)
                Capsule().fill(lime).frame(width: 2, height: 20).opacity(Int(t * 2.4) % 2 == 0 && t < 1.1 ? 1 : 0)
                Spacer()
            }
            .padding(.horizontal, 16).frame(width: 310, height: 48)
            .background(LTColor.surface2, in: Capsule())
            .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
            .offset(y: -168)
            .opacity(M.ease(t, 0, 0.3))
            // 結果の 行
            let c = M.pop(t, 1.05, 0.4)
            HStack(spacing: 12) {
                IAvatar(name: friendNames[0], i: 1, d: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ゆい").font(LTFont.fixed(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                    Text(verbatim: "@yui_k").font(LTFont.fixed(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                }
                Spacer()
                ZStack {
                    Circle().fill(added ? LTColor.surface4 : lime)
                    Image(systemName: added ? "checkmark" : "plus").font(LTFont.fixed(15, weight: .heavy)).foregroundStyle(added ? LTColor.ink : LTColor.limeInk)
                }
                .frame(width: 36, height: 36).scaleEffect(t > 1.95 && t < 2.1 ? 0.86 : 1)
            }
            .padding(.horizontal, 14).frame(width: 310, height: 70)
            .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
            .scaleEffect(0.9 + 0.1 * c).opacity(M.clamp(c * 3)).offset(y: -84)
            // 2人(ゆい ・ 自分)が よって 線で つながる
            Capsule().fill(lime).frame(width: 96 * CGFloat(M.ease(t, 2.35, 0.4)), height: 3).offset(y: 92)
            IAvatar(name: friendNames[0], i: 1, d: 84, ring: true)
                .offset(x: -132 + 72 * CGFloat(meet), y: 92)
                .opacity(M.ease(t, 1.9, 0.3))
            IAvatar(symbol: "person.fill", i: 0, d: 84, ring: true)
                .offset(x: 132 - 72 * CGFloat(meet), y: 92)
                .opacity(M.ease(t, 1.9, 0.3))
            IBadge(symbol: "checkmark", d: 36, fill: lime, ink: LTColor.limeInk)
                .scaleEffect(M.pop(t, 2.6, 0.4)).opacity(t >= 2.6 ? 1 : 0)
                .offset(y: 92)
        }
    }
}

// MARK: - Trip

/// 1:旅のパスをつくる。航路の 上を 飛行機が すすみ、パスが 下から 出て QR が 描かれ、ライムの しるし
private struct TPrint: View {
    let t: Double
    /// F-F-11:見本の QR も 今の Trip の リンクと 同じ 形。毎コマ 作らない(1回 だけ)
    private static let matrix = QRMatrix.make(TripKeyLink.url(forKey: "meadow95"))
    var body: some View {
        let rise = M.ease(t, 0.05, 0.8)
        ZStack {
            route
            pass
                .scaleEffect(0.95 + 0.05 * rise)
                .offset(x: IntroLayer.drift(t, 8), y: 10 + 60 * CGFloat(1 - rise))
                .opacity(M.clamp(rise * 2))
        }
    }

    /// うしろ:点線の 航路と 飛行機(パスの 上の 空を 場面の 間 ずっと 少しずつ すすむ ・ しるしに 重ならない)
    private var route: some View {
        let p = M.clamp(t / 3.6)
        let a = CGPoint(x: -210, y: -120), c = CGPoint(x: 0, y: -250), b = CGPoint(x: 210, y: -170)
        func at(_ u: Double) -> CGPoint {
            let v = 1 - u
            return CGPoint(x: v * v * a.x + 2 * v * u * c.x + u * u * b.x, y: v * v * a.y + 2 * v * u * c.y + u * u * b.y)
        }
        let q = at(0.1 + 0.8 * p), q2 = at(0.1 + 0.8 * p + 0.01)
        let angle = atan2(q2.y - q.y, q2.x - q.x)
        return ZStack {
            Path { path in path.move(to: a); path.addQuadCurve(to: b, control: c) }
                .stroke(.white.opacity(0.12), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 7]))
                .frame(width: 0, height: 0)
            Image(systemName: "airplane").font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(LTColor.ink2)
                .rotationEffect(.radians(Double(angle)))
                .offset(x: q.x, y: q.y)
        }
        .offset(x: IntroLayer.drift(t, 24))
        .opacity(M.ease(t, 0, 0.6))
    }

    private var pass: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                IPhoto(i: 0, w: 268, h: 150, r: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text("京都2泊3日").font(LTFont.fixed(22, weight: .heavy)).foregroundStyle(.white)
                    Text(verbatim: "11.18 → 11.20").font(LTFont.fixed(12, weight: .bold)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
                }
                .padding(14)
            }
            .frame(width: 268, height: 150)
            // ミシン目(左右の 切りかけ + 点線)
            ZStack {
                Rectangle().fill(LTColor.paper)
                Line().stroke(LTColor.paperInk2.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 5])).frame(height: 1).padding(.horizontal, 18)
                HStack { Circle().fill(LTColor.sheet).frame(width: 18, height: 18).offset(x: -9); Spacer(); Circle().fill(LTColor.sheet).frame(width: 18, height: 18).offset(x: 9) }
            }
            .frame(height: 18)
            HStack(spacing: 12) {
                Group {
                    if let m = Self.matrix { StyledQRView(matrix: m, progress: M.clamp((t - 0.9) / 0.9), side: 74) } else { Color.clear }
                }
                .frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "KEY").font(LTFont.fixed(10, weight: .heavy)).tracking(1.5).foregroundStyle(LTColor.paperLabel)
                    (Text(verbatim: "#meadow").foregroundColor(LTColor.paperInk) + Text(verbatim: "95").foregroundColor(LTColor.limeLo)).font(LTFont.fixed(18, weight: .heavy))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).frame(height: 104).background(LTColor.paper)
        }
        .frame(width: 268)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
        .overlay(alignment: .topTrailing) {
            IBadge(symbol: "checkmark", d: 44, fill: lime, ink: LTColor.limeInk)
                .offset(x: 12, y: -12)
                .scaleEffect(M.pop(t, 2.2, 0.4)).opacity(t >= 2.2 ? 1 : 0)
        }
    }
}

private struct Line: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

/// 2:リンクで、友だちを招待する。上に 招待の 知らせ → 友だちが 弧を 描いて 席へ(4列 × 2段)
private struct TBoard: View {
    let t: Double
    static func landAt(_ i: Int) -> Double { 0.9 + 0.3 * Double(i) + 0.32 }
    private func seat(_ i: Int) -> CGPoint {
        let col = i % 4, row = i / 4
        let xs: [CGFloat] = [-126, -54, 54, 126]
        return CGPoint(x: xs[col], y: 40 + CGFloat(row) * 84)
    }
    var body: some View {
        let landed = 1 + (1..<6).filter { t >= Self.landAt($0) }.count
        let from = CGPoint(x: 0, y: -112)          // 知らせの すぐ 下 から(知らせの 字に 重ねない)
        ZStack {
            // 招待の 知らせ
            HStack(spacing: 12) {
                IAvatar(name: friendNames[1], i: 1, d: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tripの招待").font(LTFont.fixed(15, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                    Text("れなから").font(LTFont.fixed(13, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "airplane").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink2)
            }
            .padding(.horizontal, 14).frame(width: 318, height: 66)
            .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
            .offset(y: -150 - 24 * CGFloat(1 - M.ease(t, 0, 0.5)))
            .opacity(M.ease(t, 0, 0.35))
            // 席
            ForEach(0..<8, id: \.self) { i in
                let on = i == 0 || (i < 6 && t >= Self.landAt(i))
                let p = seat(i)
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(on ? lime.opacity(0.12) : LTColor.surface1)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? lime.opacity(0.5) : LTColor.hairline2, lineWidth: 1.5))
                    .frame(width: 62, height: 68)
                    .offset(x: p.x + IntroLayer.drift(t, 6), y: p.y)
                    .opacity(M.ease(t, 0.15 + 0.03 * Double(i), 0.35))
                if i < 6 && on {
                    IAvatar(name: friendNames[i], i: i, d: 40)
                        .scaleEffect(i == 0 ? 1 : 0.9 + 0.1 * M.pop(t, Self.landAt(i), 0.3))
                        .offset(x: p.x + IntroLayer.drift(t, 6), y: p.y)
                } else if !on {
                    Circle().strokeBorder(LTColor.hairline2, style: StrokeStyle(lineWidth: 1.5, dash: [3, 4])).frame(width: 40, height: 40)
                        .offset(x: p.x + IntroLayer.drift(t, 6), y: p.y)
                        .opacity(M.ease(t, 0.2, 0.3))
                }
            }
            // 知らせから 席へ 飛ぶ 人(弧)
            ForEach(1..<6, id: \.self) { i in
                let a = Self.landAt(i) - 0.32, p = M.clamp((t - a) / 0.32)
                let to = seat(i)
                let x = from.x + (to.x - from.x) * CGFloat(p), y = from.y + (to.y - from.y) * CGFloat(p) - CGFloat(sin(p * .pi)) * 70
                IAvatar(name: friendNames[i], i: i, d: 40)
                    .scaleEffect(0.6 + 0.4 * CGFloat(min(1, p * 3)))
                    .offset(x: x, y: y).opacity(p > 0 && p < 1 ? min(1, p * 5) : 0)
            }
            IPill(symbol: "person.2.fill") { Text(verbatim: "\(landed) / 8") }
                .offset(y: 196)
                .opacity(M.ease(t, 0.3, 0.4))
        }
    }
}

/// 3:1日23枚を、みんなで。上の 5人が 順に 1枚ずつ 撮ると(丸が 少し 浮く)、下の アルバムに 1枚 入り、大きな 数が へる。
/// 写真は 数の 上を 横切らない(撮った 人の 丸と アルバムの 席を 同じ 時に 動かして つなげる)
private struct TShare: View {
    let t: Double
    static func dropAt(_ i: Int) -> Double { 0.5 + 0.4 * Double(i) }
    private static let tile: CGFloat = 84
    private func slot(_ i: Int) -> CGPoint { CGPoint(x: CGFloat(i % 3 - 1) * 96, y: 46 + CGFloat(i / 3) * 96) }
    var body: some View {
        let drops = (0..<6).filter { t >= Self.dropAt($0) }.count
        let last = drops == 0 ? 0 : M.clamp((t - Self.dropAt(drops - 1)) / 0.25)
        ZStack {
            HStack(spacing: -10) {
                ForEach(0..<5, id: \.self) { i in
                    // 撮った 人の 丸は 少し 浮いて もどる
                    let lift = (0..<6).filter { $0 % 5 == i }.map { M.clamp(1 - abs(t - Self.dropAt($0) - 0.1) / 0.22) }.max() ?? 0
                    IAvatar(name: friendNames[i], i: i, d: 44, ring: true)
                        .scaleEffect(CGFloat(M.pop(t, 0.05 * Double(i))) * (1 + 0.1 * CGFloat(lift)))
                        .offset(y: -8 * CGFloat(lift))
                        .zIndex(lift)
                }
            }
            .offset(x: IntroLayer.drift(t, 10), y: -176)
            Text(verbatim: "\(23 - drops)").font(LTFont.fixed(96, weight: .black)).tracking(-3).monospacedDigit().foregroundStyle(LTColor.ink)
                .scaleEffect(drops > 0 ? 1 + 0.05 * CGFloat(1 - last) : 1)
                .offset(y: -86)
            ForEach(0..<6, id: \.self) { i in
                let p = slot(i)
                let a = Self.dropAt(i), u = M.ease(t, a, 0.35)
                ZStack {
                    ISlot(w: Self.tile, h: Self.tile, r: 14)
                    IPhoto(i: i, w: Self.tile, h: Self.tile, r: 14)
                        .scaleEffect(0.86 + 0.14 * u).offset(y: -14 * CGFloat(1 - u)).opacity(u)
                }
                .offset(x: p.x + IntroLayer.drift(t, 6), y: p.y)
                .opacity(M.ease(t, 0.1 + 0.04 * Double(i), 0.35))
            }
        }
    }
}

/// 4:あしたの9:00に、まとめてひらく。3 × 3 の 膜が まんなか から 外へ とけて、DAY 1
private struct TDevelop: View {
    let t: Double
    var body: some View {
        ZStack {
            ISunrise(t: t, start: 0.4)
            IPill(symbol: "sun.max.fill", tint: lime) { IRoll(from: "8:59", to: "9:00", p: M.ease(t, 0.8, 0.35)).frame(width: 44, height: 22) }
                .offset(y: -176)
                .opacity(M.ease(t, 0, 0.4))
            ForEach(0..<9, id: \.self) { i in
                let r = i / 3, c = i % 3
                let d = hypot(Double(r - 1), Double(c - 1))
                let dev = M.ease(t, 1.0 + 0.18 * d, 0.5)
                ZStack {
                    IPhoto(i: i, w: 92, h: 92, r: 16)
                    IVeil(w: 92, h: 92).opacity(1 - dev)
                }
                .scaleEffect(0.96 + 0.04 * dev)
                .offset(x: CGFloat(c - 1) * 100 + IntroLayer.drift(t, 8), y: 10 + CGFloat(r - 1) * 100)
                .opacity(M.ease(t, 0.1 + 0.03 * Double(i), 0.3))
            }
            Text(verbatim: "DAY 1").font(LTFont.fixed(15, weight: .heavy)).tracking(1.5).foregroundStyle(LTColor.limeInk)
                .padding(.horizontal, 16).frame(height: 34)
                .background(lime, in: Capsule())
                .scaleEffect(M.pop(t, 2.45, 0.35)).opacity(t >= 2.45 ? 1 : 0)
                .offset(y: 186)
        }
    }
}
