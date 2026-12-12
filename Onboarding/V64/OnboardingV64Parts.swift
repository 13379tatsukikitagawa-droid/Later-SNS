import SwiftUI

// P01:はじめての設定(モック v64 の `.ob`)の 部品。値は spec/screens/O03〜O11.json と mock/src/style.css(1461〜1650)の 最終値。
// 色は TOKENS.md の ものだけ。見本の写真(PH)は 実機に 作らない ので、壁の 写真は 色の 面に している。

enum OB {
    // F-A-03(段階6):色は LTColor を 指す だけ。禁止の 緑は 使わない。強調は ライム(1かたまりに 1つ)、チェキの 日付は スタンプの オレンジ
    static let bg = LTColor.bg
    static let sub = LTColor.ink2
    static let line = LTColor.hairline
    /// 強調(見出しの 1語 ・ 入力中の 下線と カーソル ・ アイコンの 輪)
    static let accent = LTColor.lime
    /// チェキの 日付
    static let date = LTColor.stamp
    static let paper = LTColor.chekiFrame

    /// 名前の ハッシュで 決まる 色(OBP)。緑は 外した
    static let palette: [(Color, Color)] = LTColor.avatarPairs
    /// タグの 候補(OBT)
    static let tags = [String(localized: "#ねむい"), String(localized: "#推し活"), String(localized: "#カフェ"), String(localized: "#部活"), String(localized: "#音楽"), String(localized: "#さんぽ"), String(localized: "#甘党"), String(localized: "#夜型"), String(localized: "#ゲーム"), String(localized: "#映画"), String(localized: "#ダンス")]
    /// チェキに はる タグの 色・字・かたむき(OBTC)
    static let tagStyle: [(bg: Color, fg: Color, rot: Double)] = [
        (LTColor.sticker[1], .white, -8), (LTColor.lime, LTColor.paperInk, 7), (LTColor.sticker[2], LTColor.paperInk, 5),
    ]
    /// ミルク色の 膜の 濃さ(OBMK)
    static func milk(_ s: OBStep) -> Double {
        switch s { case .signin, .mail, .sent: return 1; case .q, .why: return 0; case .name, .id: return 0.8; case .tag: return 0.5; case .fr: return 0.26; case .nt: return 0.1; case .go: return 0 }
    }
    /// えらんだ アイコンが 写って いる 時の 膜(自分の 顔が 見える くらい まで うすく。あとの 段の 方が うすい 時は そちら)
    static let developedMilk = 0.22
    static func milk(_ s: OBStep, developed: Bool) -> Double { developed ? min(milk(s), developedMilk) : milk(s) }
    /// Friendの 丸が ういている 位置(OBDOT)
    static let dots: [CGPoint] = [CGPoint(x: -148, y: 50), CGPoint(x: 148, y: 34), CGPoint(x: -150, y: 138), CGPoint(x: 150, y: 128), CGPoint(x: -140, y: 222), CGPoint(x: 142, y: 218)]

    /// モックの `hash`(名前 → 色の 番号)
    static func colorIndex(for name: String) -> Int {
        var h = 0
        for u in name.unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0x7fffffff }
        return h % palette.count
    }
}

enum OBStep: String, CaseIterable {
    case signin = "in", mail, sent, q, why, name, id, tag, fr, nt, go

    var back: OBStep? {
        switch self { case .id: return .name; case .tag: return .id; case .fr: return .tag; case .nt: return .fr; case .go: return .nt; case .why: return .q; case .mail: return .signin; case .sent: return .mail; default: return nil }
    }
    /// 段の 番号(なければ nil)。段階59:見せるのは 上の 進みバー だけ(OBProgressRulesS59)・ 英語の 札は 消した
    var page: Int? {
        switch self { case .name: return 1; case .id: return 2; case .tag: return 3; case .fr: return 4; case .nt: return 5; default: return nil }
    }
    /// チェキの かたむき・大きさ(`.obc`)。上からの 位置は OBLayout(F-A-01)
    var chekiRotation: Double { self == .nt ? 2 : (self == .go ? -2 : -3) }
    var chekiScale: CGFloat { self == .nt ? 0.92 : (self == .go ? 1.22 : 1) }
    var showsBrand: Bool { self == .signin || self == .mail || self == .sent }
    var wallOpacity: Double { self == .signin ? 0.26 : ((self == .mail || self == .sent) ? 0.12 : 0) }
}

// MARK: - 背景(色の にじみ 2つ + 写真の 壁)

struct OBGlow: View {
    let c1: Color, c2: Color, opacity: Double
    /// S113:ただよう のは サインインの 時 だけ(段の 中は 止めて おく)
    var drifting = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PausableTimeline(minimumInterval: 1.0 / 24, paused: reduceMotion || !drifting, stopsForReduceMotion: true) { ctx in
            let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
            // gbd:15 秒・19 秒で ゆっくり ただよう(alternate)
            let a = (sin(t / 15 * .pi) + 1) / 2, b = (sin(t / 19 * .pi + 1) + 1) / 2
            GeometryReader { g in
                ZStack(alignment: .topLeading) {
                    Circle().fill(c1).frame(width: 340, height: 340).blur(radius: 80).opacity(opacity)
                        .offset(x: -110 + 40 * a, y: 40 - 30 * a)
                    Circle().fill(c2).frame(width: 340, height: 340).blur(radius: 80).opacity(opacity)
                        .offset(x: g.size.width + 130 - 340 - 40 * b, y: 240 + 30 * b)
                }
            }
        }
        .animation(.easeInOut(duration: 1.2), value: c1)
        .animation(.easeInOut(duration: 1.2), value: opacity)
        .allowsHitTesting(false)
    }
}

/// サインインの うしろで ゆっくり 流れる チェキの 壁(`.obwall`)。写真は 色の 面。
struct OBWall: View {
    let opacity: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // F-A-01:大きさは 置かれた 大きさ(中の 壁は 450×924 で 画面より 大きいので、Color.clear の 上に かさねて 外へ はみ出させない)
        Color.clear.overlay {
        PausableTimeline(minimumInterval: 1.0 / 30, paused: reduceMotion || opacity == 0, stopsForReduceMotion: true) { ctx in
            let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .top, spacing: 12) {
                ForEach(0..<4, id: \.self) { c in
                    let dur = [38.0, 46, 38, 52][c], reverse = c == 1 || c == 3
                    let p = (t.truncatingRemainder(dividingBy: dur)) / dur
                    column(c).offset(y: CGFloat(reverse ? (p - 1) : -p) * columnHeight)
                        .padding(.top, c == 1 ? -60 : 0)
                        .opacity(c == 0 || c == 3 ? 0.62 : 1)          // 2026-12-09:外の 列は うすく(おくゆき)
                }
            }
            .frame(width: 390 + 60, height: 844 + 80, alignment: .top)
            .clipped()
        }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)       // F-A-01:置かれた 大きさ いっぱい(390×844 に 決めうちしない。マスクも 画面の 高さの 割合)
        .clipped()
        // 2026-12-09:まわりを 暗く(チェキの うしろは 明るい まま ・ 動かない 1枚の グラデーション)
        .overlay(RadialGradient(colors: [.clear, OB.bg.opacity(0.55), OB.bg.opacity(0.92)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 90, endRadius: 360))
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0.03), .init(color: .black, location: 0.18), .init(color: .black, location: 0.44), .init(color: .clear, location: 0.66)], startPoint: .top, endPoint: .bottom))
        .opacity(opacity)
        .animation(.easeInOut(duration: 1.2), value: opacity)
        .allowsHitTesting(false)
    }

    private var columnHeight: CGFloat { 7 * (108 + 12) }

    private func column(_ c: Int) -> some View {
        VStack(spacing: 12) {
            ForEach(0..<14, id: \.self) { i in
                let k = i % 7
                let milk = (c + k) % 3 == 0
                VStack(spacing: 0) {
                    // F-A-17(段階19):焼いた フィルムの 板(粒子 ・ ビネット ・ 色かぶり ・ 白っぽい 板は 彩度を 落として にじませた 物)。毎コマ ぼかさない
                    Image(uiImage: OBFilmPanel.panel(index: (c * 3 + k * 5) % 6, milk: milk))
                        .resizable().frame(width: OBFilmPanel.pointSize.width, height: OBFilmPanel.pointSize.height)
                    Spacer(minLength: 0)
                }
                .padding(5)
                .frame(width: 86, height: 108)
                .background(Color(hex: "EDEAE2"), in: RoundedRectangle(cornerRadius: 2))
                .rotationEffect(.degrees(Double((c * 7 + k * 11) % 9 - 4) * 0.8))
            }
        }
    }
}

// MARK: - 壁の 板(F-A-17 ・ 段階19)

/// サインインの 壁の 板。色の 面に フィルムの 質感(粒子 ・ ビネット ・ 色かぶり ・ 黒の 浮き)を 焼いた 絵を、
/// 起動して はじめて 使う 時に 1回だけ 作って 使いまわす(人の 顔 ・ 見本の 写真は 使わない ・ 表示の 時の フィルターは 0)。
enum OBFilmPanel {
    struct RGB: Equatable { var r: Double; var g: Double; var b: Double }

    nonisolated static let pointSize = CGSize(width: 76, height: 84)
    nonisolated static let pixelScale = 2
    /// 板の 色(上 → 下)。前の 壁と 同じ 6色
    nonisolated static let tints: [RGB] = [0x3D5A48, 0x5A4A3D, 0x3D4A5A, 0x5A3D4F, 0x4E5A3D, 0x3D5558].map(rgb)
    /// あたたかい 色かぶり(フィルムの 黄み)と その 強さ
    nonisolated static let cast = RGB(r: 1.0, g: 0.9, b: 0.72)
    nonisolated static let castAmount = 0.16
    nonisolated static let grainAmount = 0.07
    nonisolated static let vignetteAmount = 0.55
    /// 黒の 浮き(いちばん 暗くても この 明るさ)
    nonisolated static let fadeFloor = 0.05

    nonisolated static func rgb(_ hex: Int) -> RGB {
        RGB(r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255)
    }

    /// 焼く(RGBA 8bit ・ 上の 行から)。同じ seed なら 同じ 絵
    nonisolated static func bake(top: RGB, bottom: RGB, width w: Int, height h: Int, saturation: Double, seed: UInt64, blurRadius: Int = 0, vignette: Double = vignetteAmount, grain: Double = grainAmount) -> [UInt8] {
        var rng = seed == 0 ? 0x9E3779B97F4A7C15 : seed
        func noise() -> Double {               // xorshift64 → -1〜1
            rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17
            return Double(rng % 20001) / 10000 - 1
        }
        var rgb = [Double](repeating: 0, count: w * h * 3)
        for y in 0..<h {
            let t = h > 1 ? Double(y) / Double(h - 1) : 0
            for x in 0..<w {
                var r = top.r + (bottom.r - top.r) * t, gg = top.g + (bottom.g - top.g) * t, bb = top.b + (bottom.b - top.b) * t
                let l = 0.299 * r + 0.587 * gg + 0.114 * bb                       // 彩度
                r = l + (r - l) * saturation; gg = l + (gg - l) * saturation; bb = l + (bb - l) * saturation
                let k = 1 - castAmount                                             // 色かぶり
                let o = (y * w + x) * 3
                rgb[o] = r * (k + castAmount * cast.r); rgb[o + 1] = gg * (k + castAmount * cast.g); rgb[o + 2] = bb * (k + castAmount * cast.b)
            }
        }
        if blurRadius > 0 { rgb = boxBlur(rgb, w: w, h: h, r: blurRadius) }
        var out = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                // ビネット(まんなか 0 → 角 1)
                let dx = (Double(x) + 0.5) / Double(w) * 2 - 1, dy = (Double(y) + 0.5) / Double(h) * 2 - 1
                let d = min(1, (dx * dx + dy * dy) / 2)
                let vig = 1 - vignette * d
                let g = grain * noise()
                let o = (y * w + x) * 3, q = (y * w + x) * 4
                for i in 0..<3 {
                    let v = fadeFloor + (rgb[o + i] * vig + g) * (1 - fadeFloor)
                    out[q + i] = UInt8(max(0, min(255, (v * 255).rounded())))
                }
            }
        }
        return out
    }

    nonisolated private static func boxBlur(_ src: [Double], w: Int, h: Int, r: Int) -> [Double] {
        var a = src, b = src
        for y in 0..<h { for x in 0..<w { for i in 0..<3 {
            var sum = 0.0, n = 0.0
            for k in max(0, x - r)...min(w - 1, x + r) { sum += a[(y * w + k) * 3 + i]; n += 1 }
            b[(y * w + x) * 3 + i] = sum / n
        } } }
        for y in 0..<h { for x in 0..<w { for i in 0..<3 {
            var sum = 0.0, n = 0.0
            for k in max(0, y - r)...min(h - 1, y + r) { sum += b[(k * w + x) * 3 + i]; n += 1 }
            a[(y * w + x) * 3 + i] = sum / n
        } } }
        return a
    }

    nonisolated static func image(pixels: [UInt8], width w: Int, height h: Int) -> UIImage {
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return UIImage() }
        return UIImage(cgImage: cg, scale: CGFloat(pixelScale), orientation: .up)
    }

    /// 6色 × (ふつう ・ 白っぽい)= 12枚。はじめて 使う 時に 1回だけ 焼く(段階26:起動の 時に 裏で 先に 焼く ・ `prewarm()`)
    nonisolated private static let baked: [UIImage] = {
        let w = Int(pointSize.width) * pixelScale, h = Int(pointSize.height) * pixelScale
        var out: [UIImage] = []
        for milk in [false, true] {
            for (i, top) in tints.enumerated() {
                let bottom = tints[(i + 2) % tints.count]
                let px = bake(top: top, bottom: bottom, width: w, height: h, saturation: milk ? 0.2 : 0.7, seed: UInt64(i * 2 + (milk ? 1 : 0) + 1) &* 0x2545F4914F6CDD1D, blurRadius: milk ? 6 : 0)
                out.append(image(pixels: px, width: w, height: h))
            }
        }
        return out
    }()

    /// チェキの 窓の ミルク色の 膜(現像前)。うすい 粒子と ビネットを 焼いた 1枚(160×160)
    nonisolated static let milkWindow: UIImage = {
        let n = 160 * pixelScale
        let px = bake(top: rgb(0xEEF3EE), bottom: rgb(0xDDE6E6), width: n, height: n, saturation: 1, seed: 0x5EED, vignette: 0.16, grain: 0.045)
        return image(pixels: px, width: n, height: n)
    }()

    /// 2026-12-09:サインインの チェキに うっすら 浮かぶ「きのうの 光」(現像の とちゅう)。人 ・ 顔 ・ 見本の 写真は 使わない。
    /// 空(上)→ 地平の あたたかい 光 → 暗い 地面(下)+ 右の ふちの 光もれ。色は 壁の 板と スタンプの 色から 作る。1回だけ 焼く
    nonisolated static let latent: UIImage = {
        let n = 160 * pixelScale
        let sky = mix(tints[2], RGB(r: 1, g: 1, b: 1), 0.5), dusk = mix(rgb(0xFF9A3C), RGB(r: 1, g: 0.96, b: 0.9), 0.45)
        let ground = mix(tints[2], tints[1], 0.5), leak = rgb(0xFF9A3C)
        var rgbs = [Double](repeating: 0, count: n * n * 3)
        for y in 0..<n {
            let v = Double(y) / Double(n - 1)
            for x in 0..<n {
                let u = Double(x) / Double(n - 1)
                let horizon = 0.66 + 0.03 * sin(u * 5.2)                                   // ゆるい 地平
                var c: RGB
                if v < horizon {
                    let k = pow(v / horizon, 1.6); c = mix(sky, dusk, k)
                } else {
                    c = mix(ground, mix(ground, RGB(r: 0, g: 0, b: 0), 0.4), min(1, (v - horizon) / (1 - horizon)))
                }
                let dx = u - 0.64, dy = (v - horizon + 0.04) * 1.3                       // 地平の 上の 光(太陽 では なく ぼんやり)
                let glow = exp(-(dx * dx + dy * dy) / 0.02)
                c = mix(c, RGB(r: 1, g: 0.97, b: 0.9), 0.85 * glow)
                let l = max(0, (u - 0.8) / 0.2); c = mix(c, leak, 0.55 * l * l)            // 右の ふちの 光もれ
                let o = (y * n + x) * 3
                rgbs[o] = c.r; rgbs[o + 1] = c.g; rgbs[o + 2] = c.b
            }
        }
        rgbs = boxBlur(rgbs, w: n, h: n, r: 4)
        var rng: UInt64 = 0x1A7E57
        var out = [UInt8](repeating: 255, count: n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17
                let g = 0.05 * (Double(rng % 20001) / 10000 - 1)
                let dx = (Double(x) + 0.5) / Double(n) * 2 - 1, dy = (Double(y) + 0.5) / Double(n) * 2 - 1
                let vig = 1 - 0.35 * min(1, (dx * dx + dy * dy) / 2)
                let o = (y * n + x) * 3, q = (y * n + x) * 4
                for i in 0..<3 { out[q + i] = UInt8(max(0, min(255, ((rgbs[o + i] * vig + g) * 255).rounded()))) }
            }
        }
        return image(pixels: out, width: n, height: n)
    }()

    nonisolated static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
        RGB(r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t)
    }

    /// 段階26:はじめての 設定に 入る 起動では 裏で 先に 焼いて おく(最初の 表示で メインを 止めない)。
    /// 焼けて いない うちに 画面が 使うと、今の 形(その 場で 1回)で 焼き おわりを 待つ(2回は 焼かない)
    @discardableResult
    static func prewarm() -> Task<Void, Never> {
        Task.detached(priority: .utility) {
            _ = OBFilmPanel.baked
            _ = OBFilmPanel.milkWindow
            _ = OBFilmPanel.latent
        }
    }

    static func panel(index: Int, milk: Bool) -> UIImage {
        let i = ((index % tints.count) + tints.count) % tints.count
        return baked[(milk ? tints.count : 0) + i]
    }
}

// MARK: - チェキ(`.obc`)

struct OBCheki: View {
    let step: OBStep
    let initial: String
    let colors: (Color, Color)
    let photo: UIImage?
    let tags: [String]
    /// v144 F5:プリントの 名前の 下に 小さく 印字する @ID(ID の 段から)
    var handle: String = ""
    let friendInitials: [(String, Color)]
    /// 2026-12-08:名前の 段は チェキ = アイコンの 写真を えらぶ ボタン。写真の 右下の 角に 小さな 丸(nil = 出さない)
    var pick: OBChekiPick? = nil
    /// えらんだ アイコンを 写して いる(膜を うすく して「現像」した 見た目に する)
    var developed = false
    /// S113:@ID が とれた 回数(かわると はんこが 押される)
    var stampTrigger = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// S113:前の ずっと ふわふわ(5秒の くり返し)は やめた。段が かわった 時に 1回 はねる(OBChekiHopS113)
    var body: some View { card }

    private var card: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 5).fill(OB.paper)
                .shadow(color: .black.opacity(0.9), radius: 30, x: 0, y: 30)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.06), lineWidth: 1))
            // 写真の 面(色 → 名前の 頭文字 / えらんだ 写真)
            ZStack {
                LinearGradient(colors: [colors.0, colors.1], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
                if photo == nil {
                    Text(initial).font(LTFont.fixed(76, weight: .black)).foregroundStyle(.white).shadow(color: .black.opacity(0.18), radius: 7, y: 2)
                        .transition(.opacity)
                }
                if let photo {
                    // 写真が 入る / かわる 時は 色の 面の 上に ふわっと 浮かぶ(不透明度 だけ)
                    Image(uiImage: photo).resizable().scaledToFill().frame(width: 160, height: 160)
                        .id(ObjectIdentifier(photo)).transition(.opacity)
                }
                // ミルク色の 膜(現像前)+ さっと 光が 走る
                ZStack {
                    Image(uiImage: OBFilmPanel.milkWindow).resizable()          // F-A-17:無地で なく 焼いた 膜(粒子 ・ うすい ビネット)
                    if !reduceMotion { OBShine(trigger: step) }
                }
                .opacity(OB.milk(step, developed: developed))
                .animation(.timingCurve(0.3, 0.1, 0.3, 1, duration: 1.1), value: step)
                .animation(.timingCurve(0.3, 0.1, 0.3, 1, duration: reduceMotion ? 0.3 : 1.4), value: developed)
                // 2026-12-09:サインインでは 膜の 下から「きのうの 光」が うっすら 浮かぶ(現像の とちゅう ・ 不透明度 だけ)
                if step == .signin && photo == nil {
                    OBLatentPrint().transition(.opacity.animation(.easeOut(duration: 0.6)))
                }
            }
            .frame(width: 160, height: 160)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .animation(.easeOut(duration: reduceMotion ? 0.2 : 0.7), value: photo)
            .offset(x: 10, y: 10)
            if let pick {
                OBChekiPickBadge(filled: pick.filled)
                    .scaleEffect(OBChekiPick.counterScale(pick.outerScale), anchor: .center)
                    .position(x: 166, y: 166)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                    .accessibilityHidden(true)
            }
            Text(OpeningStyle.shortDate(Date(), apostrophe: true)).font(Typo.label(10)).tracking(0.6)
                .foregroundStyle(OB.date).shadow(color: LTColor.stampGlow.opacity(0.7), radius: 6)
                .fixedSize()
                .frame(width: 180 - 12, height: 12, alignment: .trailing)
                .offset(y: 216 - 13 - 12)
            if !handle.isEmpty {
                Text("@\(handle)").font(LTFont.stamp(13)).foregroundStyle(LTColor.paperInk2).lineLimit(1).minimumScaleFactor(0.6)
                    .modifier(OBStampS113(trigger: stampTrigger))                // S113:とれた 時に はんこで 押す(1回)
                    .frame(width: 92, alignment: .leading).offset(x: 12, y: 216 - 13 - 12)
            }
            // 貼った タグ(最大 3)
            ForEach(Array(tags.prefix(3).enumerated()), id: \.offset) { i, tag in
                let s = OB.tagStyle[i]
                // v95-2: 頭文字に かからない 3つの 席(左上の 角 / 右の ふち / 左下)
                Text("#" + tag).font(LTFont.fixed(12.5, weight: .black)).foregroundStyle(s.fg).lineLimit(1).fixedSize()
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(s.bg, in: RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.6), radius: 6, y: 6)
                    .rotationEffect(.degrees([-8, 7, 5][i]))
                    .frame(width: 180, alignment: i == 1 ? .trailing : .leading)
                    .offset(x: [-26, 30, -20][i], y: [-12, 70, 168][i])
                    .transition(.scale(scale: 2.4).combined(with: .opacity))
            }
            // ういている Friendの 丸(申請した 人)
            ForEach(Array(friendInitials.prefix(6).enumerated()), id: \.offset) { i, f in
                Text(f.0).font(LTFont.fixed(13, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(f.1, in: Circle())
                    .overlay(Circle().stroke(OB.bg, lineWidth: 2.5).padding(-2.5))
                    .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1.5).padding(-4))
                    .position(x: 90 + OB.dots[i].x, y: OB.dots[i].y)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 180, height: 216)
        .animation(.timingCurve(0.3, 1.4, 0.4, 1, duration: 0.42), value: tags)
        .animation(.timingCurve(0.3, 1.4, 0.4, 1, duration: 0.42), value: friendInitials.count)
    }
}

/// 2026-12-08:名前の 段の チェキ = アイコンの 写真を えらぶ ボタン(下の アイコンの 行は 消した)
struct OBChekiPick: Equatable {
    /// もう 写真が ある(丸は「かえる」の 形)
    var filled: Bool
    /// チェキに かかって いる 大きさ(打って いる 間は 0.4)。丸は いっしょに 小さく なりすぎない
    var outerScale: CGFloat

    /// 丸の 見える 大きさ = 30pt × outerScale × これ。ふつうの 大きさでは そのまま、小さな チェキでは 約 18pt で 止める
    static func counterScale(_ outer: CGFloat) -> CGFloat { outer <= 0 ? 1 : max(1, 0.6 / outer) }
}

/// チェキを 押すと 何が 起きるか(段ごと。nil = 押せない かざり)
enum OBChekiPress: Equatable {
    /// 名前の 段:アイコンの 写真の シート(IconPickerV81Sheet)
    case icon
    /// タグの 段:写真を えらぶ(これまで どおり)
    case photo

    static func of(_ s: OBStep) -> OBChekiPress? {
        switch s { case .name: return .icon; case .tag: return .photo; default: return nil }
    }
    var label: String { self == .icon ? LTCopy.onboardingNameIconPick : String(localized: "写真をえらぶ") }
}

/// チェキの 写真の 右下の 小さな 丸。まだ = ライムの ＋(主ボタンと ならぶ ライムは 前の 行と 同じ)・ある = 白の カメラ(えらびなおせる)
struct OBChekiPickBadge: View {
    let filled: Bool
    var body: some View {
        ZStack {
            Circle().fill(filled ? Color.white : OB.accent)
            Image(systemName: filled ? "camera.fill" : "plus")
                .font(LTFont.fixed(filled ? 12 : 14, weight: .black)).foregroundStyle(LTColor.paperInk)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: 30, height: 30)
        .overlay(Circle().strokeBorder(.black, lineWidth: 2))
        .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
        .animation(.timingCurve(0.3, 1.4, 0.4, 1, duration: 0.42), value: filled)
    }
}

/// S113:光の 帯は 出た 時と 段が かわった 時に 1回 だけ 走る(前は 3.2秒ごとに くり返した)
private struct OBShine: View {
    var trigger: OBStep
    @State private var runs = 0

    var body: some View {
        GeometryReader { g in
            // 110deg の 帯が 左から 右へ(位置 だけ ・ 休みは 右の 外)
            LinearGradient(colors: [.clear, .white.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: g.size.width * 0.5, height: g.size.height * 2)
                .rotationEffect(.degrees(20))
                .keyframeAnimator(initialValue: CGFloat(1), trigger: runs) { v, k in
                    v.position(x: -g.size.width * 0.3 + k * g.size.width * 1.6, y: g.size.height / 2)
                } keyframes: { _ in
                    KeyframeTrack {
                        LinearKeyframe(0, duration: 0.001)
                        LinearKeyframe(0, duration: 0.25)
                        CubicKeyframe(1, duration: 1.1)
                    }
                }
        }
        .onAppear { runs += 1 }
        .onChange(of: trigger) { _, _ in runs += 1 }
    }
}

/// 2026-12-09:サインインの チェキの「現像の とちゅう」。焼いた 絵(OBFilmPanel.latent)を 膜の 上に かけ、
/// 見て いる 間に 3秒 かけて うっすら 浮かび、そのあと ゆっくり 息を する(不透明度 だけ ・ 毎コマ ぼかさない ・ 視差効果を 減らす では 止める)
struct OBLatentPrint: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    /// 見えて いる 濃さ(t = 出てからの 秒)。0 → 0.46 に 浮かび、そのあと 0.40〜0.52 で ゆれる
    static func opacity(at t: Double) -> Double {
        let p = min(1, max(0, t / 3)), rise = 1 - pow(1 - p, 3)
        return rise * (0.46 + 0.06 * sin(max(0, t - 3) / 7 * 2 * .pi))
    }

    var body: some View {
        PausableTimeline(minimumInterval: 1.0 / 30, paused: reduceMotion, stopsForReduceMotion: true) { ctx in
            Image(uiImage: OBFilmPanel.latent).resizable()
                .blendMode(.multiply)
                .opacity(Self.opacity(at: reduceMotion ? 3 : ctx.date.timeIntervalSince(start)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - ボタン

struct OBButtonStyle: ButtonStyle {
    /// lime = やって ほしい 1つ(F-A-04:友だちの 段の［LINEで送る］)
    enum Kind { case primary, lime, secondary, plain }
    var kind: Kind = .primary
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
        Group {
            switch kind {
            case .primary:
                label.font(Typo.ui(800, 16.5)).tracking(0.165)
                    .foregroundStyle(enabled ? LTColor.paperInk : OB.sub)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).frame(minHeight: 60)                         // 段階6:大きな 文字でも 字が 切れない
                    .background(enabled ? Color.white : OB.line, in: Capsule())
            case .lime:
                label.font(Typo.ui(800, 16.5)).tracking(0.165)
                    .foregroundStyle(enabled ? LTColor.limeInk : OB.sub)
                    .frame(maxWidth: .infinity).frame(height: 60)
                    .background(enabled ? LTColor.lime : OB.line, in: Capsule())
            case .secondary:
                label.font(Typo.ui(800, 16)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).frame(minHeight: 56)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 1))
            case .plain:
                label.font(Typo.ui(700, 13.5)).foregroundStyle(OB.sub)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).frame(minHeight: 36)
                    .contentShape(Rectangle().inset(by: -4))   // 押せる 広さは 44pt
            }
        }
        .scaleEffect(configuration.isPressed && kind != .plain ? 0.96 : 1)
        .animation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.25), value: configuration.isPressed)
    }
}

/// ようこその 見出し・ふつうの 見出し(Later Mincho 29pt / 行の 高さ 1.42)
struct OBHeading: View {
    let parts: [(String, Bool)]   // (字, 強調か)
    var size: CGFloat = 29

    var body: some View {
        parts.reduce(Text("")) { acc, p in
            acc + Text(p.0).foregroundColor(.white)          // 段階59:字の ライムは やめた(ライムは 押せる 物 だけ)
        }
        .font(LGFont.mincho(size))
        .lineSpacing(size * 1.42 - (LTFont.lineHeight(.mincho, size) ?? size * 1.45))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// F-A-18(段階19):前の つやの ある 3D の 玉の ながおし(OBHoldButton)は 消した。はじめるは OBDialGoV143(平らな 印)だけ。

// MARK: - 通知の 見本(`.obn`)

struct OBNoticeCard: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("9:00").font(LTFont.fixed(12, weight: .heavy).monospacedDigit()).foregroundStyle(OB.accent).shadow(color: OB.accent, radius: 4)
                .frame(width: 42, height: 42).background(Color(hex: "0B0B0D"), in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.12), lineWidth: 1))
                .padding(.top, 14)
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text(Brand.name).font(LTFont.fixed(13.5, weight: .bold)); Spacer(); Text("9:00").font(LTFont.fixed(12, weight: .semibold)).foregroundStyle(.white.opacity(0.55)) }
                    .frame(height: 16)
                // 通知の 見本(決めうちの 枠の 飾り)
                Text("きのうが、ひらきました").font(LTFont.fixed(14.5, weight: .semibold)).frame(height: 21, alignment: .leading)
            }
            .foregroundStyle(.white)
            .padding(.top, 8.3)
        }
        .padding(.horizontal, 14)
        .frame(height: 70, alignment: .top)
        .background(Color(red: 60 / 255, green: 60 / 255, blue: 66 / 255).opacity(0.72), in: RoundedRectangle(cornerRadius: 24))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.8), radius: 20, y: 20)
        .padding(.horizontal, 16)
    }
}

// MARK: - F-A-01:はじめての 設定の 縦の 並び(置かれた 高さから 決める。844pt の 位置を 決めうちしない)

enum OBLayout {
    enum ChekiMode: Equatable { case full, small, hidden }

    /// 段階68:キーボードが 出て いる 間の、中身の 下はし 〜［つぎへ］の あき(あまりは 上に 回す)
    static let editingButtonGap: CGFloat = 28

    /// もどる ・ ロゴ ・ ページの 札の 列(画面の 上から 52pt・高さ 46)
    static let headerTop: CGFloat = 52
    static let compactHeaderTop: CGFloat = 24
    static let headerHeight: CGFloat = 46
    static let chekiHeight: CGFloat = 216
    /// 通知の 段の 9:00 の 見本(チェキに 重ねて 出す 見本。上から)
    static let lockNoticeTop: CGFloat = 120
    /// 見本の 高さ(この 高さの 時に モックの 位置に なる)
    static let referenceHeight: CGFloat = 844
    /// これより 低い 画面(SE など)は チェキと 見出しを 1段 小さく
    static let compactHeight: CGFloat = 700

    struct Metrics: Equatable {
        var headerTop: CGFloat
        var top: CGFloat, minTop: CGFloat
        var mid: CGFloat, minMid: CGFloat
        var chekiSlot: CGFloat
        /// チェキの 大きさ(場面の 大きさ × 画面の 大きさ)
        var chekiScale: CGFloat
        var headingScale: CGFloat
    }

    /// 場面ごとの 見本の あき(844pt の 時):列の 上 → チェキ、チェキ → 中身
    static func ideal(_ s: OBStep) -> (top: CGFloat, mid: CGFloat) {
        switch s {
        case .nt: return (108, 70)
        case .go: return (52, 121)
        case .signin: return (30, 30)          // 2026-12-09:チェキ + 見出しは 1つの かたまり(間は 30 ・ 上と 下の あまりは centersHero で 同じに 分ける)
        case .mail, .sent: return (30, 28)
        case .name: return (30, 60)
        case .id: return (30, 80)
        case .tag: return (30, 56)             // S113:見出しが 大きな 英語の 1語(64)に なった ぶん つめる
        case .fr: return (30, 60)
        case .q, .why: return (30, 80)
        }
    }

    /// 2026-12-09:サインインは チェキ + 見出しを 1つの かたまりに して、ロゴと 下の Apple の かたまりの まんなかに 置く
    /// (チェキの 上の あきと 見出しの 下の あきが 同じ ・ どの 高さの 画面でも 見出しの 下だけ 空かない)
    static func centersHero(_ s: OBStep) -> Bool { s == .signin }

    /// height = 列の 高さ(キーボードが 出て いれば その 上まで)。のびた 分は 上 5 : まんなか 3(のこりは 下の ボタンの 上)
    /// largeText(段階6):文字サイズが 大きい(アクセシビリティの 大きさ)時は 字の 場所を あける。
    /// 低い 画面(SE)では チェキを 小さく、ほかは 低い 画面と 同じ 1段 小さい 形に
    static func metrics(step: OBStep, height: CGFloat, mode: ChekiMode, largeText: Bool = false) -> Metrics {
        if largeText, mode == .full {
            if height > 0 && height < compactHeight { return metrics(step: step, height: height, mode: .small) }
            var m = metrics(step: step, height: min(height, compactHeight - 1), mode: .full)
            m.top = max(8, ideal(step).top + (height - referenceHeight) * 0.5)
            m.mid = max(12, ideal(step).mid + (height - referenceHeight) * 0.3)
            return m
        }
        switch mode {
        case .small:
            return Metrics(headerTop: headerTop, top: 4, minTop: 2, mid: 34, minMid: 12, chekiSlot: chekiHeight * 0.4, chekiScale: 0.4, headingScale: 1)
        case .hidden:
            return Metrics(headerTop: headerTop, top: 8, minTop: 4, mid: 8, minMid: 4, chekiSlot: 0, chekiScale: 0.4, headingScale: 1)
        case .full:
            let compact = height > 0 && height < compactHeight
            let k: CGFloat = compact ? 0.78 : 1
            let i = ideal(step), extra = height - referenceHeight
            return Metrics(headerTop: compact ? compactHeaderTop : headerTop,
                           top: max(8, i.top + extra * 0.5), minTop: 8,
                           mid: max(12, i.mid + extra * (centersHero(step) ? 0.08 : 0.3)), minMid: 12,
                           chekiSlot: chekiHeight * k, chekiScale: step.chekiScale * k, headingScale: compact ? 0.83 : 1)
        }
    }
}

// MARK: - 段階8:友だちの 段の 招待(F-A-02 ・ F-A-04 ・ F-A-05)

/// 画面から 切りはなした 決まり(LaterTests/Stage08InviteTests)
enum OnboardingInviteRulesV170 {
    /// ［LINEで送る］で LINE に わたす 文:v164 の「{名前}が Lattag で待ってる」+ direct(すぐ友だち)の リンク。
    /// 共有シートで LINE を えらんだ 時(LattagShareItem.text(for: LINE))と 同じ 文
    static func lineText(name: String, direct: URL) -> String { ShareCardRulesV164.friendText(name: name, link: direct) }

    /// /i/<コード> で 来た 人の 招待(サインインの 直後に 名前で 出し、友だちの 段で 1タップ で つながる)
    struct CodeInvite: Equatable {
        enum State: Equatable { case ready, busy, friends, requested }
        let code: String
        let name: String
        let handle: String
        /// story = ストーリーの リンク ・ direct = LINE ・ QR(段階79:どちらも 申請 → 承認)
        let story: Bool
        var state: State = .ready
        var done: Bool { state == .friends || state == .requested }
        /// 行の ボタンの 字:受ける 前 = 申請する ・ 受けた あと = 友だちになりました / 申請中
        var buttonTitle: String {
            switch state {
            case .ready, .busy: return InviteLinkRulesV170.button(story: story)
            case .friends: return LTCopy.friendBecameShort
            case .requested: return LTCopy.actionRequested
            }
        }
    }
    static func codeInvite(code: String, preview: LattagInvite.PreviewResult) -> CodeInvite? {
        // LOCKED 5:種類は 同じ 返事から。わからない 時は 行を 出さない(設定の あとの 招待の シートが［もう一度］を 出す)
        guard case .found(let name, let handle, let kind?) = preview else { return nil }
        return CodeInvite(code: code, name: name, handle: handle, story: kind == .story)
    }
    /// 受けた 結果 → 行の 状態(nil = 行を けす:使えない リンク)。受けられなかった 時は もとに もどす
    static func state(after r: LattagInvite.AcceptResult) -> CodeInvite.State? {
        switch r {
        case .friends: return .friends
        case .requested: return .requested
        case .notFound: return nil
        case .rateLimited, .failed: return .ready
        }
    }
    /// 下の 字だけの ボタン:だれかと つながった(申請した)なら「つぎへ」、まだ なら「あとで」
    static func skipTitle(connected: Bool) -> String { connected ? String(localized: "つぎへ") : String(localized: "あとで") }
}
