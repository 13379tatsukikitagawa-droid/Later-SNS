import SwiftUI
import UIKit
import CoreImage

// v159:Friend 0人の Home の「舞台」(高さ 520pt)。16枚の チェキが 奥から 手前へ 飛んで くる。
// 正解:Reference/v159/DESIGN_SPEC_v159_zero_friends_C.md(式は PileMathV159)。3D の View は 使わず、式だけで 奥行きに 見せる。
// ・まんなかに「だれ？」の 空の チェキ(押すと［撮って招待］と 同じ)・上に 通知の 見本・(v162 で 見出しは なくした)
// ・動きを 減らす 設定では 飛ぶ・光が 息を する・「だれ？」の 光を 止め、チェキは 止まった 形で 見せる

// MARK: サンプル写真(同梱・顔なし)

@MainActor
enum PileImagesV159 {
    private static var open: [String: UIImage] = [:]
    private static var sealed: [String: UIImage] = [:]
    private static let ci = CIContext()

    static func photo(_ name: String) -> UIImage? {
        if let c = open[name] { return c }
        guard let i = UIImage(named: name) else { return nil }
        open[name] = i; return i
    }
    /// 封を した チェキ:ぼかし 9pt(表示の 大きさで)+ 彩度 0.6(1回だけ 作って 使いまわす)
    static func sealedPhoto(_ name: String) -> UIImage? {
        if let c = sealed[name] { return c }
        guard let src = photo(name), let cg = src.cgImage else { return nil }
        let scale = Double(src.size.width) / 110.0                  // 表示は 幅 110pt
        let input = CIImage(cgImage: cg)
        let blur = input.clampedToExtent().applyingGaussianBlur(sigma: 9 * scale).cropped(to: input.extent)
        let tone = blur.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.6])
        guard let out = ci.createCGImage(tone, from: input.extent) else { return nil }
        let i = UIImage(cgImage: out); sealed[name] = i; return i
    }
}

// MARK: 段階12(F-B-13):チェキの 影を 1回だけ 焼く

/// 影は 紙の 形(封を した チェキは テープも)だけで 決まる ので、焼くのは 封なし・封ありの 2枚(端末の 倍率ごと)。
/// 焼き方:紙 + 影(前と 同じ SwiftUI の 影)と 紙だけを 同じ 大きさで 描き、紙を 上に 重ねると 前の 絵に なる「影だけの 黒い 絵」を 求める
@MainActor
enum PileShadowV159 {
    /// 影が はみ出す 分(ぼかし 18・y18 が 入る 大きさ)。上下左右 同じ なので 中心は 紙と 同じ
    static let pad: CGFloat = 64
    private static var cache: [String: UIImage] = [:]

    /// 段階26:描く 所(ImageRenderer 2回)だけ メイン。影を 取りだす 画素の ループ(約68万画素)は 裏で
    static func image(sealed: Bool, scale: CGFloat) async -> UIImage? {
        let key = "\(sealed)-\(scale)"
        if let c = cache[key] { return c }
        let card = ChekiCardV159(index: sealed ? 1 : 0)
        guard let full = render(card.shadowed, scale: scale) else { return nil }
        await Task.yield()                                        // 2枚の 間で 1度 ゆずる(1コマに まとめて 描かない)
        guard let face = render(card.face, scale: scale) else { return nil }
        let pair = PileShadowPairV159(full: full, face: face)
        guard let out = await Task.detached(priority: .userInitiated, operation: { shadowOnly(full: pair.full, face: pair.face, scale: scale) }).value else { return nil }
        cache[key] = out
        return out
    }

    static func render(_ view: some View, scale: CGFloat) -> CGImage? {
        LTExportImage.cgImage(scale: scale) { view.padding(pad) }
    }

    /// 影だけの 黒い 絵:a = (A紙+影 − A紙) / (1 − A紙)。紙が 不透明な 所は 0(紙の 下で 見えない)
    nonisolated static func shadowOnly(full: CGImage, face: CGImage, scale: CGFloat) -> UIImage? {
        guard full.width == face.width, full.height == face.height, full.width > 0, full.height > 0 else { return nil }
        let w = full.width, h = full.height
        func alpha(_ img: CGImage) -> [UInt8]? {
            var buf = [UInt8](repeating: 0, count: w * h * 4)
            let ok = buf.withUnsafeMutableBytes { p -> Bool in
                guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                      let ctx = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            return ok ? stride(from: 3, to: buf.count, by: 4).map { buf[$0] } : nil
        }
        guard let a = alpha(full), let f = alpha(face) else { return nil }
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            let fa = Double(f[i]) / 255
            guard fa < 254.5 / 255 else { continue }
            let s = (Double(a[i]) / 255 - fa) / (1 - fa)
            rgba[i * 4 + 3] = UInt8(max(0, min(255, (s * 255).rounded())))
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: cg, scale: scale, orientation: .up)
    }
}

/// 裏へ 渡す 2枚(CGImage は 書きかえ できない 絵)
struct PileShadowPairV159: @unchecked Sendable {
    let full: CGImage
    let face: CGImage
}

// MARK: チェキ 1枚

struct ChekiCardV159: View {
    let index: Int
    /// F-B-13:影(2つ)を 焼いた 絵(PileShadowV159)。nil = 前の とおり 毎回 影を 描く(焼けなかった 時・見本どり)
    var bakedShadow: UIImage? = nil
    /// 段階26:右下の 日付(舞台が 1回 作って 渡す。nil = ここで 作る)
    var stampText: String? = nil
    private var sealed: Bool { PileMathV159.isSealed(index) }
    private var photoName: String { PileSamplesV159.photoName(index) }
    private let shade = Color(hex6: 0xF3F1EA)

    var body: some View {
        if let s = bakedShadow {
            // 影の 絵を 下に しいて、紙は 前と 同じ drawingGroup(影を 毎コマ 計算しない。重ねた 結果は 前と 同じ)
            face.drawingGroup()
                .background { Image(uiImage: s).resizable().frame(width: s.size.width, height: s.size.height).allowsHitTesting(false) }
        } else {
            shadowed.drawingGroup()
        }
    }

    /// v159 の 影(黒 95%・ぼかし 18・y18 → 黒 40%・ぼかし 3・y2)
    var shadowed: some View {
        face
            .shadow(color: .black.opacity(0.95), radius: 18, y: 18)
            .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
    }

    /// 紙と 中身(影なし)
    var face: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(hex6: 0x141414)
                if sealed {
                    if let i = PileImagesV159.sealedPhoto(photoName) { Image(uiImage: i).resizable().scaledToFill().scaleEffect(1.25) }
                    LinearGradient(colors: [Color(hex6: 0xEDEAE2).opacity(0.92), Color(hex6: 0xCFCABD).opacity(0.88)], startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1))
                    Image(systemName: "lock").font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(Color.black.opacity(0.38))
                } else if let i = PileImagesV159.photo(photoName) {
                    Image(uiImage: i).resizable().scaledToFill().saturation(1.1).contrast(1.05)
                }
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 1.5, style: .continuous))
            .overlay(alignment: .bottomTrailing) { stamp }
            Text(sealed ? "" : PileSamplesV159.caption(index)).font(LTFont.hand(13)).foregroundStyle(Color(hex6: 0x2A2A2A)).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 24).padding(.horizontal, 4)
        }
        .padding(.horizontal, 5).padding(.top, 5)
        .frame(width: PileMathV159.cardWidth)
        .background(shade, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(alignment: .top) { if sealed { tape } }
    }

    private var stamp: some View {
        Text(stampText ?? PileSamplesV159.stamp(index)).font(LTFont.stamp(8.5)).tracking(8.5 * 0.04).foregroundStyle(LTColor.stamp)
            .shadow(color: Color(red: 1, green: 0.47, blue: 0.12).opacity(0.7), radius: 2).padding(.trailing, 6).padding(.bottom, 5)
    }
    private var tape: some View {
        Text("9:00").font(LTFont.stamp(10)).tracking(10 * 0.06).foregroundStyle(LTColor.limeInk)
            .frame(width: 62, height: 19).background(LTColor.lime.opacity(0.93)).shadow(color: .black.opacity(0.25), radius: 2.5, y: 2)
            .rotationEffect(.degrees(-5)).offset(y: -8)
    }
}

// MARK: まんなかの「だれ？」

struct HeroChekiV159: View {
    var glow: Double          // 0〜1(2.6秒で 強まって もどる)
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                ZStack {
                    RadialGradient(colors: [Color(hex6: 0x26310D), LTColor.limeInk], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 100)
                    Figure().stroke(LTColor.lime, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [4, 5])).opacity(0.9)
                        .aspectRatio(1, contentMode: .fit).frame(width: 140 * 0.62).offset(y: 6)
                }
                .aspectRatio(3.0 / 4.0, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 1.5, style: .continuous))
                .overlay(alignment: .bottomTrailing) { tomorrowStamp }
                // v162:下の 欄は 手書きで「9:00、だれと見る？」(Yusei Magic 12.5pt・字間 -0.02em・1行。はみ出す 端末では 11pt まで)
                Text(PileScrimV162.caption).font(LTFont.hand(12.5)).tracking(-12.5 * 0.02).foregroundStyle(LTColor.paperInk)
                    .lineLimit(1).minimumScaleFactor(11.0 / 12.5).frame(maxWidth: .infinity).frame(height: 24).padding(.horizontal, 4)
            }
            .padding(.horizontal, 5).padding(.top, 5).frame(width: PileMathV159.heroWidth)
            .background(Color(hex6: 0xF3F1EA), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(LTColor.lime, lineWidth: 2))
            .overlay(alignment: .top) { tape.offset(y: -11) }                                  // v162:上の はしの 中央・上に 11pt はみ出す・チェキより 手前
            .background {                                                                  // ライムの 光(ぼかし 48→70・36%→50%)
                RoundedRectangle(cornerRadius: 3).fill(LTColor.lime.opacity(0.36 + 0.14 * glow)).padding(-(8 + 6 * glow)).blur(radius: 24 + 11 * glow)
            }
            .shadow(color: .black, radius: 22, y: 28)
        }
        .buttonStyle(HeroPressV159())
        .accessibilityLabel("撮って招待")
    }

    /// v162:ライムの 9:00 テープ(72×22pt・-5°・ライム 93%・字は 濃い 緑・影 y2 ぼかし5 黒25%)
    private var tape: some View {
        Text("9:00").font(LTFont.stamp(11.5)).tracking(11.5 * 0.06).foregroundStyle(LTColor.limeInk)
            .frame(width: 72, height: 22).background(LTColor.lime.opacity(0.93))
            .shadow(color: .black.opacity(0.25), radius: 2.5, y: 2).rotationEffect(.degrees(-5)).accessibilityHidden(true)
    }

    /// v162:写真の 右下(右 8pt・下 7pt)に あしたの 日付。チェキの 日付と 同じ 見た目(Space Mono Bold 10pt・オレンジ・光)。日を またいだら 次の 日(1分ごとに 見なおす)
    private var tomorrowStamp: some View {
        TimelineView(.everyMinute) { ctx in
            Text(CoverRulesV161.stamp(PileScrimV162.tomorrow(ctx.date))).font(LTFont.stamp(10)).foregroundStyle(LTColor.stamp)
                .shadow(color: LTColor.stamp.opacity(0.7), radius: 2).padding(.trailing, 8).padding(.bottom, 7)
        }.accessibilityHidden(true)
    }

    /// 点線の 人の 形(頭の 円 + かた)
    private struct Figure: Shape {
        func path(in r: CGRect) -> Path {
            let s = r.width / 80
            var p = Path()
            p.addEllipse(in: CGRect(x: r.minX + 26 * s, y: r.minY + 14 * s, width: 28 * s, height: 28 * s))
            p.move(to: CGPoint(x: r.minX + 14 * s, y: r.minY + 74 * s))
            p.addCurve(to: CGPoint(x: r.minX + 40 * s, y: r.minY + 50 * s), control1: CGPoint(x: r.minX + 16 * s, y: r.minY + 59 * s), control2: CGPoint(x: r.minX + 26.5 * s, y: r.minY + 50 * s))
            p.addCurve(to: CGPoint(x: r.minX + 66 * s, y: r.minY + 74 * s), control1: CGPoint(x: r.minX + 53.5 * s, y: r.minY + 50 * s), control2: CGPoint(x: r.minX + 64 * s, y: r.minY + 59 * s))
            return p
        }
    }
}

struct HeroPressV159: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: 舞台

struct PileStageV159: View {
    var myName: String
    var isActive: Bool
    var snapped: Bool                      // ［撮って招待］を 押した:ぜんたいが 1.5倍に ひろがって きえる / 「だれ？」は ふくらむ
    /// F-B-03:舞台の 高さと 見本の 位置は 呼ぶ 側が 置かれた 大きさから 決める(PileMathV159.zeroLayout)
    var stageHeight: CGFloat = PileMathV159.stageHeight
    var noticeTop: CGFloat = 114
    /// 上に 足した 高さ(zeroLayout.delta)。チェキの 飛んで くる 中心と 黒の グラデーションは 470 の 枠の まま この 分 下へ
    var delta: CGFloat = 0
    /// まんなかの チェキの 中心(nil = 舞台の 54%)
    var heroCenterY: CGFloat? = nil
    var onHero: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var finger: CGPoint?
    @State private var flash = 0.0
    /// F-B-13:焼いた 影(封なし / 封あり)。焼ける まで は 前の とおり 毎回 描く
    @State private var shadows: [Bool: UIImage] = [:]
    /// 段階26:16枚の 日付の 字(毎コマ 作らない。出た 時に 1回)
    @State private var stamps: [String] = PileSamplesV159.stamps()

    var body: some View {
        GeometryReader { g in
            let size = CGSize(width: g.size.width, height: stageHeight)
            let pile = CGSize(width: size.width, height: stageHeight - delta)            // v169 の 470 の 枠(上に delta だけ 足した 下に ある)
            let origin = PileMathV159.origin(finger: reduceMotion ? nil : finger)
            let shift = CGSize(width: size.width * (origin.x - 0.5), height: pile.height * (origin.y - 0.52))
            ZStack {
                PausableTimeline(minimumInterval: 1 / 60, paused: !isActive || reduceMotion, stopsForReduceMotion: true) { ctx in
                    let time = ctx.date.timeIntervalSinceReferenceDate
                    let c0 = PileMathV159.center(origin: CGPoint(x: 0.5, y: 0.52), stage: pile)
                    let center = CGPoint(x: c0.x, y: c0.y + delta)
                    ZStack {
                    ZStack {
                        aura(time: time, center: center)
                        ForEach(0..<PileMathV159.count, id: \.self) { i in
                            let f = reduceMotion ? PileMathV159.still(i) : PileMathV159.flight(i, time: time)
                            let p = PileMathV159.position(i, flight: f, center: center)
                            ChekiCardV159(index: i, bakedShadow: shadows[PileMathV159.isSealed(i)], stampText: stamps.indices.contains(i) ? stamps[i] : nil)
                                .scaleEffect(f.scale).rotationEffect(.degrees(f.rotation)).opacity(f.opacity)
                                .position(x: p.x, y: p.y - 2)
                                .zIndex(f.z)
                        }
                    }
                    .offset(shift).animation(.easeOut(duration: 0.6), value: shift)             // 指で 奥行きの 中心が 少し ずれる
                    .scaleEffect(StageSnapRulesV169.stageScale(snapped: snapped, reduceMotion: reduceMotion)).opacity(snapped ? 0 : 1)       // F-B-12:視差効果を 減らす 時は 拡大 なし・0.3秒の 不透明度 だけ
                    .animation(StageSnapRulesV169.stageAnimation(snapped: snapped, reduceMotion: reduceMotion), value: snapped)
                    }
                    .frame(width: size.width, height: size.height)
                }
                // v169:まんなかの「だれ？」は 毎フレームの 再描画(TimelineView)の 外に 出した(光は opacity だけ・影は 止まっている)。位置は 今の まま(54%)
                Color.clear.frame(width: size.width, height: size.height).overlay {
                    HeroChekiV169(live: isActive, onTap: onHero)
                        .scaleEffect(StageSnapRulesV169.heroScale(snapped: snapped, reduceMotion: reduceMotion)).animation(StageSnapRulesV169.heroAnimation(reduceMotion: reduceMotion), value: snapped)
                        .position(x: size.width / 2, y: heroCenterY ?? size.height * PileMathV159.heroCenterRatio)
                }
                // 見た目を しめる 黒の グラデーション(v162 で 弱めた)と フィルムの 粒
                VStack(spacing: 0) {                                                       // 上に 足した 分は グラデーションの いちばん 上の 色
                    Color.black.opacity(PileScrimV162.stops[0].opacity).frame(height: delta)
                    LinearGradient(stops: PileScrimV162.stops.map { .init(color: .black.opacity($0.opacity), location: $0.at) }, startPoint: .top, endPoint: .bottom)
                }
                .allowsHitTesting(false)
                Image("FilmGrain").resizable(resizingMode: .tile).blendMode(.overlay).opacity(0.13).allowsHitTesting(false)
                notice(size: size)
                Color.white.opacity(flash).allowsHitTesting(false)                                  // 白い フラッシュ(0.5秒)
            }
            .frame(width: size.width, height: size.height).clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard !reduceMotion else { return }
                finger = CGPoint(x: v.location.x / size.width, y: v.location.y / size.height)
            }.onEnded { _ in finger = nil })
            .onChange(of: snapped) { _, on in
                let peak = StageSnapRulesV169.flashPeak(reduceMotion: reduceMotion)        // F-B-12:視差効果を 減らす 時は フラッシュを 出さない
                guard on, peak > 0 else { return }
                flash = peak; withAnimation(.easeOut(duration: 0.5)) { flash = 0 }
            }
        }
        .frame(height: stageHeight)
        .task(id: displayScale) {                                                  // F-B-13:影は 1回だけ 焼いて 使いまわす
            await Task.yield()                                                     // 段階26:最初の コマを 先に 出す(焼ける まで は 前の とおり 毎回 描く)
            var out: [Bool: UIImage] = [:]
            for sealed in [false, true] { out[sealed] = await PileShadowV159.image(sealed: sealed, scale: displayScale) }
            shadows = out
        }
        .onAppear { let s = PileSamplesV159.stamps(); if s != stamps { stamps = s } }                             // 段階26:日を またいで もどった 時だけ 作りなおす
        .accessibilityElement(children: .contain)
    }

    /// 奥の 中心の ライムの 光(直径 320pt・5秒で 息を する)
    private func aura(time: Double, center: CGPoint) -> some View {
        let a = reduceMotion ? (opacity: 1.0, scale: 1.0) : PileMathV159.aura(time: time)
        return Circle().fill(RadialGradient(stops: [.init(color: LTColor.lime.opacity(0.34), location: 0), .init(color: LTColor.lime.opacity(0.08), location: 0.45), .init(color: .clear, location: 0.68)], center: .center, startRadius: 0, endRadius: 160))
            .frame(width: 320, height: 320).scaleEffect(a.scale).opacity(a.opacity).position(center).allowsHitTesting(false)
    }

    /// 段階6:見本の 字は 舞台の 飾り(大きく しない。字と 印は 質問4 の あと)
    /// 通知の 見本(上から noticeTop・左右 14pt・6秒ごとに ふわっと)。F-B-03:チェキの テープより 上(zeroLayout)
    private func notice(size: CGSize) -> some View {
        PausableTimeline(minimumInterval: 1 / 30, paused: !isActive || reduceMotion, stopsForReduceMotion: true) { ctx in
            let n = reduceMotion ? (opacity: 1.0, dy: 0.0) : PileMathV159.notice(time: ctx.date.timeIntervalSinceReferenceDate)
            HStack(spacing: 10) {
                Image("AppIconShare").resizable().scaledToFit().frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 34 * 0.224, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Lattag").font(LTFont.fixed(11, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        Spacer(minLength: 4)
                        Text("いま").font(LTFont.fixed(10.5, weight: .semibold)).foregroundStyle(LTColor.ink3)   // 飾りの字:v169 の 舞台の 見本(依頼の 4章の 4。字と 印は 質問4 の あと)
                    }
                    Text("\(myName.isEmpty ? "あなた" : myName)の1枚に、あなたが写ってる").font(LTFont.fixed(12.5, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 9)
            .background(Color(red: 24 / 255, green: 24 / 255, blue: 27 / 255).opacity(0.8), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .background(.ultraThinMaterial.opacity(0.5), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hair2))
            .shadow(color: .black.opacity(0.9), radius: 15, y: 14)
            .opacity(n.opacity).offset(y: n.dy)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, noticeTop)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
