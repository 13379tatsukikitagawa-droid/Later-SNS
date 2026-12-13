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
}

// MARK: - フィルムの 板(F-A-17 ・ 段階19 ・ S114 は サインインの 帯の コマ ・ レンズの 膜)

/// サインインの 帯の コマ。色の 面に フィルムの 質感(粒子 ・ ビネット ・ 色かぶり ・ 黒の 浮き)を 焼いた 絵を、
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
    /// 焼けて いない うちに 画面が 使うと、今の 形(その 場で 1回)で 焼き おわりを 待つ(2回は 焼かない)。
    /// S117G:画面が 使うのは ミルクの 膜 だけ(壁の 板 12枚 ・ きのうの 光は S116C の サインインで 使わなく なった)。
    /// 起動の 動き(オープニング → サインイン)の 間に 使わない 絵を 焼いて CPU を とりあわない(Debug では 約 0.3〜1秒 ぶん)。
    /// 板 ・ 光は 呼ばれた 時に 1回 だけ 焼く(今は テストだけ)
    @discardableResult
    static func prewarm() -> Task<Void, Never> {
        Task.detached(priority: .utility) {
            _ = OBFilmPanel.milkWindow
        }
    }

    static func panel(index: Int, milk: Bool) -> UIImage {
        let i = ((index % tints.count) + tints.count) % tints.count
        return baked[(milk ? tints.count : 0) + i]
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
