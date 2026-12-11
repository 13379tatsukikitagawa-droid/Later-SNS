import SwiftUI
import UIKit
import CoreImage

// v161:プロフィールの 頭 =「カバー + A 文字の輪」。正解:Reference/v161/DESIGN_SPEC_v161_profile_A.md
// ここは 式と きまりだけ(画面に 出す 部品は ProfileCoverV161.swift)。テストは LaterTests/CoverRulesV161Tests.swift

enum CoverRulesV161 {
    // 大きさ(pt)
    static let coverHeight: CGFloat = 540
    static let blockOverlap: CGFloat = 204            // 文字ブロックは カバーの 下はしから 204pt 上から
    static let avatarSize: CGFloat = 100
    static let ringSize: CGFloat = 160                 // ガラスの 輪(写真の まわり 30pt)
    static let ringRadius: CGFloat = 62
    static let ringPeriod: Double = 26                 // 1周 26秒
    static let ringTrailing: CGFloat = 38              // 輪は 右から 38pt
    /// 段階100:名前の 大きさ(セリフ)
    static let nameSize: CGFloat = 46
    /// F-E-04:輪の 大きさは 置かれた 幅から(390pt 以上は 160 の まま・せまい 画面は 小さく・最小 128)。0 = まだ 測って いない
    static func ringDiameter(width: CGFloat) -> CGFloat {
        guard width > 0 else { return ringSize }
        return min(ringSize, max(128, (width * ringSize / 390).rounded()))
    }
    /// F-E-04:名前と @ID の 列の 右に あける 幅。写真は 右から 38pt(v161)で、ガラスの 輪は 写真の まわりに (輪 − 写真) / 2 × k はみ出す。
    /// = 右の 38 + 写真 × k + はみ出し × k − 文字の 余白 20 + すきま 8(字が ガラスの 輪の 下に 入らない)
    static func textReserve(ringDiameter d: CGFloat) -> CGFloat {
        let k = d / ringSize
        return ringTrailing + avatarSize * k + (ringSize - avatarSize) / 2 * k - 20 + 8
    }
    /// ガラスの 輪の 左はし(置かれた 幅 w の 中)
    static func ringOuterLeft(width w: CGFloat, ringDiameter d: CGFloat) -> CGFloat {
        let k = d / ringSize
        return w - ringTrailing - avatarSize * k - (ringSize - avatarSize) / 2 * k
    }
    /// ガラスの 輪の 上はし(頭の 中の 座標)。写真は ブロックの 上から 24pt 上に 置き、輪は そのまわりに (輪 − 写真) / 2 × k はみ出す
    static func ringTop(ringDiameter d: CGFloat) -> CGFloat {
        let k = d / ringSize
        return coverHeight - blockOverlap - 24 - (ringSize - avatarSize) / 2 * k
    }
    /// 段階67(C10):ガラスの 輪の 下はし(頭の 中の 座標)
    static func ringBottom(ringDiameter d: CGFloat) -> CGFloat {
        let k = d / ringSize
        return coverHeight - blockOverlap - 24 + avatarSize * k + (ringSize - avatarSize) / 2 * k
    }
    /// 段階67(C10):輪の 下はしと 頭の 下はしの すきま(次の 行が 輪に ふれない)
    static let blockRingGap: CGFloat = 16
    /// 段階67(C10):文字ブロックの 最低の 高さ = 輪の 下はし + すきま まで。中身(名前 ・ 記録 ・ タグ)が 多ければ その 高さ。
    /// 前は 204 決めうちで、記録や タグの ない 時(友だち前の 相手 ・ タグの ない 自分)に 輪の 下に 大きな 空きが のこった
    static func blockMinHeight(ringDiameter d: CGFloat) -> CGFloat {
        ringBottom(ringDiameter: d) + blockRingGap - (coverHeight - blockOverlap)
    }


    static let pullDivisor: CGFloat = 380              // 上に 引くと 1 + 引いた 量 / 380
    static let parallax: CGFloat = 0.42                // 下へ スクロールすると 指の 0.42 倍だけ 遅れて 動く
    /// 段階100:名前の 列が 消えきる 所(230pt)で @ID と 黒い 帯(カバーの 下はしの 310pt 手前)。すきまに うすい 名前を のこさない
    static let barRevealBefore: CGFloat = 310

    /// 名前の となりに 出せる 絵文字(この 6つと「なし」だけ)
    static let emojis = ["🌙", "🫧", "🍋", "📷", "🎧", "🌷"]
    static func isValidEmoji(_ s: String) -> Bool { s.isEmpty || emojis.contains(s) }

    /// 写真を 下で 透明に する マスク(0〜56% 不透明 → 76% で 60% → 90% で 18% → 100% で 0)。黒は ぬらない
    static let maskStops: [(opacity: Double, at: Double)] = [(1, 0), (1, 0.56), (0.6, 0.76), (0.18, 0.90), (0, 1)]
    /// 写真の 上の 黒の かげ(0% で 55% → 22% で 0 → 44% で 0 → 74% で 40% → 100% で 0)
    static let shadeStops: [(opacity: Double, at: Double)] = [(0.55, 0), (0, 0.22), (0, 0.44), (0.40, 0.74), (0, 1)]

    /// スクロール量 y(下へ + / 上に 引くと −)→ カバーの ずれと 大きさ(上を 軸に)
    static func cover(scrollY y: CGFloat, reduceMotion: Bool = false) -> (offsetY: CGFloat, scale: CGFloat) {
        if reduceMotion { return (0, 1) }
        return y < 0 ? (0, 1 - y / pullDivisor) : (y * parallax, 1)
    }

    /// 段階100:上の ボタンの 下に もぐる 前に うすく 消す(輪 ・ 名前の 列が 上の ガラスの ボタンと 重ならない)。不透明度 だけ
    static let ringFadeFrom: CGFloat = 120
    static let textFadeFrom: CGFloat = 140
    static let fadeLength: CGFloat = 90
    static func fade(scrollY y: CGFloat, from: CGFloat, length: CGFloat = fadeLength) -> Double {
        Double(min(1, max(0, 1 - (y - from) / length)))
    }

    /// カバーを すぎた:上の @ID と 黒い 帯を 出す(カバーの 下はしから 150pt 手前)
    static func isPast(scrollY y: CGFloat) -> Bool { y > coverHeight - barRevealBefore }

    // MARK: 輪の 字

    /// 段階57:輪の 字は `LATTAG • 9:00 • ` だけ(56字を こえない 回数)。@ID は 名前の 下に 1回 だけ(くりかえさない)。SINCE は 段階54 で 消した
    static func ringText() -> String {
        let unit = "LATTAG • 9:00 • "
        return String(repeating: unit, count: max(1, 56 / unit.count))
    }

    /// 1文字ずつの 角度(度)。左はし(9時)から 時計まわりに、1周に 均等。上(12時)が 0°
    static func ringAngles(count: Int) -> [Double] { (0..<count).map { -90 + Double($0) / Double(max(1, count)) * 360 } }

    /// 輪の 回転(度)。ずっと 一定の 速さ・26秒で 1周。動きを 減らす 設定では 0
    static func ringRotation(time: Double, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : (time.truncatingRemainder(dividingBy: ringPeriod)) / ringPeriod * 360
    }

    // MARK: 表示の 文字

    /// 日付スタンプ('26 11 01)。アイコンの 写真を のせた 日
    static func stamp(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "'%02d %02d %02d", (c.year ?? 2026) % 100, c.month ?? 1, c.day ?? 1)
    }
    /// 例「2026年9月から」(段階54:SINCE を 消して 日本語に)
    static func sinceLabel(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month], from: d)
        return LTCopy.s54ProfileSince(year: "\(c.year ?? 2026)", month: "\(c.month ?? 1)")
    }
    static func year(_ d: Date?, calendar: Calendar = .current) -> Int { calendar.component(.year, from: d ?? Date()) }

    /// 記録の 1つ分(数字・ラベル・単位)
    struct Stat: Equatable { var value: String; var label: String; var unit: String? = nil }
    /// 自分:撮った ・ のこした ・ 待った(時間)/ 相手:Friend の 時だけ 撮った ・ のこした(わかる 数だけ。Trip は サーバーに 数が ないので 出さない)。
    /// 段階57:小さな 字は 日本語(きまり⑤)
    static func myStats(shots: Int, kept: Int, waitedHours: Int) -> [Stat] {
        [Stat(value: "\(shots)", label: LTCopy.s57StatShots), Stat(value: "\(kept)", label: LTCopy.s57StatKept), Stat(value: "\(waitedHours)", label: LTCopy.s57StatWaited, unit: LTCopy.s54UnitH)]
    }
    static func friendStats(isFriend: Bool, shots: Int?, kept: Int?, trips: Int?) -> [Stat] {
        guard isFriend else { return [] }
        var out: [Stat] = []
        if let shots { out.append(Stat(value: "\(shots)", label: LTCopy.s57StatShots)) }
        if let kept { out.append(Stat(value: "\(kept)", label: LTCopy.s57StatKept)) }
        if let trips { out.append(Stat(value: "\(trips)", label: "Trip")) }
        return out
    }
}

// MARK: カバー写真の 色(チェキ寄り)

/// コントラスト 0.92・彩度 0.9・セピア 0.08・明るさ 1.02。1回だけ 作って 使いまわす(毎コマ フィルターを かけない)。
/// `hazy` = 現像の はじめの「ぼけて 白っぽい」絵(不透明度だけで 元の 絵に もどす)
@MainActor
enum CoverToneV161 {
    private static let ctx = CIContext()
    private static var tone: [ObjectIdentifier: UIImage] = [:]
    private static var hazy: [ObjectIdentifier: UIImage] = [:]

    private static func base(_ src: UIImage) -> CIImage? {
        let m = max(src.size.width, src.size.height) * src.scale
        let s = min(1, 1400 / max(1, m))                                         // 大きすぎる 写真は 縮める
        guard var i = CIImage(image: src) else { return nil }
        if s < 1 { i = i.transformed(by: CGAffineTransform(scaleX: s, y: s)) }
        return i
    }
    static func apply(_ src: UIImage) -> UIImage {
        let k = ObjectIdentifier(src)
        if let c = tone[k] { return c }
        guard let i = base(src) else { return src }
        let c = i.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 0.92, kCIInputSaturationKey: 0.9, kCIInputBrightnessKey: 0.02])
            .applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: 0.08])
        guard let cg = ctx.createCGImage(c, from: i.extent) else { return src }
        let out = UIImage(cgImage: cg); tone[k] = out; return out
    }
    static func hazyVersion(_ src: UIImage) -> UIImage {
        let k = ObjectIdentifier(src)
        if let c = hazy[k] { return c }
        guard let i = base(src) else { return src }
        let b = i.clampedToExtent().applyingGaussianBlur(sigma: 18 * Double(i.extent.width) / 390).cropped(to: i.extent)
            .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 0.7, kCIInputSaturationKey: 0.15, kCIInputBrightnessKey: 0.25])
        guard let cg = ctx.createCGImage(b, from: i.extent) else { return src }
        let out = UIImage(cgImage: cg); hazy[k] = out; return out
    }
}
