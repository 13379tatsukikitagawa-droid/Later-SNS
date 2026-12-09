import ImageIO
import SwiftData
import SwiftUI
import UIKit

/// F-Z-20 の のこり:古い Home(HomeV17Sections ・ HomeLayerViews ・ HomeGroupStrip ・ HomeV5Chrome など)と ProfileShelfView の 画面は 消し、今の 画面が 使う 部品 だけを ここへ 移した。

// MARK: - HomeV17Sections.swift から のこした 物
/// 乳白色のもや(見本の devFx の milk)。d = 現像の濃さ 0〜1
struct V17Milk: View {
    let density: Double

    var body: some View {
        LinearGradient(colors: [Color(hex: "D3E0D8"), Color(hex: "BFD0E0")], startPoint: UnitPoint(x: 0.33, y: 0), endPoint: UnitPoint(x: 0.67, y: 1))
            .opacity(pow(1 - min(1, max(0, density)), 0.8) * 0.94)
    }
}

// MARK: - HomeLayerViews.swift から のこした 物
/// 写真があれば写真、なければ名前の頭文字
struct LayerAvatar: View {
    let data: Data?
    let seed: UUID
    let name: String
    /// v52:プロフィール編集で えらんだ色(UserProfile.avatarColorIndex)。nil なら id から決める
    var colorOverride: Int? = nil

    var body: some View {
        if let image = LayerImageCache.avatar(data, key: seed.uuidString) {
            Image(uiImage: image).resizable().scaledToFill().clipShape(Circle())
        } else {
            Circle()
                .fill(LinearGradient(colors: Self.colors(seed, override: colorOverride), startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    Text(String(name.prefix(1)))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                )
        }
    }

    static let palettes: [[String]] = [
        ["FF9A4D", "FF5D73"], ["5DA9FF", "7A5CFF"], ["4CD6A8", "2E9BFF"],
        ["FFC93D", "FF7A3D"], ["C77DFF", "FF6FB5"], ["5FE0C8", "3DBF8A"],
    ]

    static func colors(_ seed: UUID, override: Int? = nil) -> [Color] {
        let index = override ?? (Int(seed.uuid.0) % palettes.count)
        return palettes[index % palettes.count].map { Color(hex: $0) }
    }
}

/// 層の画像の置き場(アイコン・写真を何度もデコードしない)
@MainActor
enum LayerImageCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func avatar(_ data: Data?, key: String) -> UIImage? {
        guard let data else { return nil }
        let k = "a-\(key)-\(data.count)" as NSString
        if let hit = cache.object(forKey: k) { return hit }
        guard let image = downsample(data, maxPixel: 180) else { return nil }
        cache.setObject(image, forKey: k)
        return image
    }

    static func photo(_ data: Data, key: String, maxPixel: CGFloat = 700) async -> UIImage? {
        let k = "p-\(key)-\(Int(maxPixel))" as NSString
        if let hit = cache.object(forKey: k) { return hit }
        let image = await Task.detached(priority: .userInitiated) { downsample(data, maxPixel: maxPixel) }.value
        if let image { cache.setObject(image, forKey: k) }
        return image
    }

    nonisolated static func downsample(_ data: Data, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - ProfileShelfView.swift から のこした 物

// MARK: - HomeGroupStrip.swift から のこした 物
/// 押している間、縮む。離すとバネでもどる(v14:spring 0.35 / 0.6)
struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    var duration: Double = 0.15

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(configuration.isPressed ? .easeOut(duration: duration) : .spring(response: 0.35, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// ぷにっと押す(v14 2-B ①・Bump 風):押すと縮んで soft。離した瞬間、横 1.07 / 縦 0.9 → 逆 → 元(0.55秒のバネ)。
/// 視差を減らすときは、弾まない(縮むだけ)。
struct SquishButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        SquishBody(configuration: configuration, pressedScale: pressedScale)
    }
}

/// ぷにっとの形(テストで確かめる):離してからの時刻 t(秒)→ 横・縦の倍率
enum SquishCurve {
    static let duration: Double = 0.55
    static let keys: [(t: Double, x: CGFloat, y: CGFloat)] = [(0, 1, 1), (0.16, 1.07, 0.9), (0.34, 0.97, 1.05), (0.55, 1, 1)]
}

private struct SquishBody: View {
    let configuration: ButtonStyleConfiguration
    let pressedScale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounce = 0

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.12) : .spring(response: 0.35, dampingFraction: 0.6), value: configuration.isPressed)
            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: bounce) { content, value in
                content.scaleEffect(x: value.width, y: value.height)
            } keyframes: { _ in
                KeyframeTrack(\.width) {
                    SpringKeyframe(SquishCurve.keys[1].x, duration: 0.16)
                    SpringKeyframe(SquishCurve.keys[2].x, duration: 0.18)
                    SpringKeyframe(1, duration: 0.21)
                }
                KeyframeTrack(\.height) {
                    SpringKeyframe(SquishCurve.keys[1].y, duration: 0.16)
                    SpringKeyframe(SquishCurve.keys[2].y, duration: 0.18)
                    SpringKeyframe(1, duration: 0.21)
                }
            }
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed {
                    Haptics.play(.soft)
                } else if !reduceMotion {
                    bounce += 1
                }
            }
    }
}

/// 「追加」から下に出るシート(v13 ①)。見出し + 2つのボタン + 注意書き1行。
/// 主役は「つくる」(黒い面、夜は白い面)、脇役は「参加する」(白い面 + ふち)。色は Palette.groupAdd だけを使う。
/// 10個のときは2つとも薄く(0.4)して押せない。
struct GroupAddSheet: View {
    let groupCount: Int
    let onJoin: () -> Void
    let onCreate: () -> Void

    @Environment(\.palette) private var palette

    private var colors: GroupAddColors { palette.groupAdd }
    private var isFull: Bool { groupCount >= GroupMembershipPolicy.maxGroupsPerUser }

    /// 「あと◯個、入れます」(10 − いまの数)
    static func remainingText(groupCount: Int) -> String {
        let max = GroupMembershipPolicy.maxGroupsPerUser
        return groupCount >= max
            ? String(localized: "\(max)個まで入れます。どれかを退出すると、追加できます。")
            : String(localized: "あと\(max - groupCount)個、入れます")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("グループを追加")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(colors.title)
                .padding(.horizontal, 24)
                .padding(.top, 26)
                .padding(.bottom, 16)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 10) {
                createButton
                joinButton
            }
            .padding(.horizontal, 16)

            Text(Self.remainingText(groupCount: groupCount))
                .font(.system(size: 12.5))
                .foregroundStyle(colors.note)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.sheet)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// つくる(主役・1番目):左に夕やけの丸と白い「+」
    private var createButton: some View {
        Button(action: onCreate) {
            row(title: String(localized: "つくる"), note: String(localized: "4〜8人のグループ"), titleColor: colors.primaryText, noteColor: colors.primaryNote, chevron: colors.primaryText) {
                Circle()
                    .fill(LinearGradient(colors: GroupAddColors.sunset, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Image(systemName: "plus").font(.system(size: 19, weight: .bold)).foregroundStyle(colors.plus))
            }
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(colors.primaryBg))
        }
        .buttonStyle(PressScaleStyle(scale: 0.97, duration: 0.12))
        .disabled(isFull)
        .opacity(isFull ? 0.4 : 1)
        .accessibilityHint("4〜8人のグループを、つくります")
    }

    /// 参加する(脇役・2番目):白い面に 1.5pt のふち。左の丸は うすい灰色に QR
    private var joinButton: some View {
        Button(action: onJoin) {
            row(title: String(localized: "参加する"), note: String(localized: "パスワード・QR・リンクで入る"), titleColor: colors.secondaryText, noteColor: colors.note, chevron: colors.note) {
                Circle()
                    .fill(colors.secondaryIconBg)
                    .overlay(Image(systemName: "qrcode").font(.system(size: 18, weight: .medium)).foregroundStyle(colors.secondaryIcon))
            }
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(colors.secondaryBg))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(colors.secondaryLine, lineWidth: 1.5))
        }
        .buttonStyle(PressScaleStyle(scale: 0.97, duration: 0.12))
        .disabled(isFull)
        .opacity(isFull ? 0.4 : 1)
        .accessibilityHint("パスワード・QR・リンクで入ります")
    }

    private func row<Icon: View>(title: String, note: String, titleColor: Color, noteColor: Color, chevron: Color, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 14) {
            icon().frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(titleColor)
                Text(note)
                    .font(.system(size: 12.5))
                    .foregroundStyle(noteColor)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(chevron)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - HomeV5Chrome.swift から のこした 物
enum V5 {
    /// 暖かい黒
    static let bg = Color(hex: "0A0806")
    /// アクセントの琥珀
    static let amber = Color(hex: "FF9E5E")
    /// 強調の橙
    static let orange = Color(hex: "FF8A1F")
    /// 左右の余白(ピル・ランキングカード・見出しは、すべてこの1つにそろえる)
    static let edge: CGFloat = 20

    /// 手書き風(ハッシュタグなど、写真の上の文字)
    static func hand(_ size: CGFloat) -> Font {
        LTFont.face(.hiraMaru, size)
    }

    /// 等幅(数字・日付)
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// 「10.25 14:15」
    static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM.dd HH:mm"
        return f.string(from: date)
    }

    /// 「10.25」(dayKey の yyyy-MM-dd から)
    static func monthDay(fromDayKey key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 3 else { return key }
        return "\(parts[1]).\(parts[2])"
    }
}

/// ボタン・タイル・カード・ヘッダー・下の表示・地球の上で押された操作を覚えておく。
/// 画面のダブルタップは、この間に押された操作があれば、切りかえに使わない(それぞれの操作を優先する)。
@MainActor
enum TapConsumption {
    static var lastConsumedAt: Date = .distantPast

    static func mark() { lastConsumedAt = Date() }
}

/// 暖かい黒。下から橙の光だまり、左上に光のもれ、ごく弱い粒子(ほこり)。
struct V5Backdrop: View {
    var isAnimating = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Dust {
        let x: Double
        let y: Double
        let r: Double
        let speed: Double
        let phase: Double
    }

    private static let dust: [Dust] = {
        var g = SeededGenerator(seed: "v5-dust")
        var result: [Dust] = []
        for _ in 0..<26 {
            let x = Double(g.next() % 1000) / 1000
            let y = Double(g.next() % 1000) / 1000
            let r = 0.6 + Double(g.next() % 12) / 10
            let speed = 0.4 + Double(g.next() % 10) / 10
            let phase = Double(g.next() % 628) / 100
            result.append(Dust(x: x, y: y, r: r, speed: speed, phase: phase))
        }
        return result
    }()

    var body: some View {
        let animate = isAnimating && HomeMotion.ambientAllowed(reduceMotion: reduceMotion)
        ZStack {
            V5.bg
            RadialGradient(colors: [V5.orange.opacity(0.34), V5.orange.opacity(0.08), .clear], center: .bottom, startRadius: 0, endRadius: 460)
            RadialGradient(colors: [V5.amber.opacity(0.16), .clear], center: .topLeading, startRadius: 0, endRadius: 280)
            PausableTimeline(minimumInterval: 1.0 / 20, paused: !animate, stopsForReduceMotion: false) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    for p in Self.dust {
                        let drift = animate ? sin(t * 0.15 * p.speed + p.phase) * 10 : 0
                        let rise = animate ? (t * 3 * p.speed).truncatingRemainder(dividingBy: size.height) : 0
                        let y = (p.y * size.height - rise).truncatingRemainder(dividingBy: size.height)
                        let point = CGPoint(x: p.x * size.width + drift, y: y < 0 ? y + size.height : y)
                        let twinkle = animate ? 0.5 + 0.5 * sin(t * 0.6 * p.speed + p.phase) : 0.6
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: point.x, y: point.y, width: p.r, height: p.r)),
                            with: .color(Color(hex: "FFE2C2").opacity(0.18 * twinkle))
                        )
                    }
                }
            }
            FilmGrainOverlay(opacity: 0.07, blendMode: .overlay)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

extension View {
    /// 暗いガラスの面(角丸つき)
    func v5Glass(cornerRadius: CGFloat, tint: Color? = nil, border: Double = 0.1) -> some View {
        background(
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.ultraThinMaterial.opacity(0.55))
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Color.white.opacity(0.04))
                if let tint {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(RadialGradient(colors: [tint.opacity(0.28), .clear], center: .topLeading, startRadius: 0, endRadius: 220))
                }
            }
        )
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.white.opacity(border), lineWidth: 1))
    }
}

// MARK: - HomeDevelopViewer.swift から のこした 物
/// チェキの 現像の 見え方(進み 0〜1 → 膜・ぼかし・彩度・明るさ・青緑)。現像ビューと Home の 今日の こまで 共通
struct DevelopLook: Equatable {
    /// ミルク色の 膜の 濃さ(0.97 → 0.47。9:00 まで 消えない)
    let film: Double
    /// ぼかし(pt):16 → 5
    let blur: Double
    /// 彩度:0.08 → 0.93
    let saturation: Double
    /// 明るさ(かけ算):1.55 → 1.10
    let brightness: Double
    /// 青緑(#8FD0C6・乗算)の 濃さ:0 → 途中で 0.6 → 0
    let tealTint: Double

    static let teal = Color(hex: "8FD0C6")

    static func values(progress: Double) -> DevelopLook {
        let p = min(1, max(0, progress))
        // 見本と 同じ:はじめは はやく、あとは ゆっくり
        let v = pow(p, 0.6)
        return DevelopLook(
            film: 0.97 - 0.5 * v,
            blur: 16 - 11 * v,
            saturation: 0.08 + 0.85 * v,
            brightness: 1.55 - 0.45 * v,
            tealTint: max(0, sin(Double.pi * min(1, v * 1.15)) * 0.6)
        )
    }
}

// MARK: - MEAndCalendar.swift から のこした 物
/// 円形に広がって出る(タップした位置から)。戻るときは薄くなりながら縮む
struct CircleReveal: ViewModifier {
    let isOpen: Bool
    let origin: CGPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let reach = hypot(max(origin.x, proxy.size.width - origin.x), max(origin.y, proxy.size.height - origin.y)) * 2.1
            content
                .mask {
                    Circle()
                        .frame(width: reach, height: reach)
                        .scaleEffect(isOpen || reduceMotion ? 1 : 0.001)
                        .position(origin)
                        .ignoresSafeArea()
                }
                .opacity(isOpen ? 1 : 0)
                .scaleEffect(isOpen || reduceMotion ? 1 : 0.96)
        }
        .animation(isOpen ? .timingCurve(0.2, 0.9, 0.25, 1, duration: reduceMotion ? 0.2 : 0.7) : .easeIn(duration: reduceMotion ? 0.2 : 0.4), value: isOpen)
    }
}

// MARK: - HomeDotRing.swift から のこした 物
enum HomePalette {
    static let background = Color.black
    static let subText = Color(hex: "BCBBC0")
    static let surface = Color(hex: "1C1C1E")
    static let disabledText = Color(hex: "8E8E93")
    /// v42:主役の色(もとは オレンジ #FF9E5E → フジの緑 #28A842)。F-Z-07:UI の 緑は 使わない(v93)→ ライム
    static let orange = LTColor.lime
    static let blue = Color(hex: "3FA8FF")
    static let yellow = Color(hex: "FFCF5E")

    private static let ringStops: [(r: Double, g: Double, b: Double)] = [
        (1.0, 0.620, 0.369),  // #FF9E5E
        (0.247, 0.659, 1.0),  // #3FA8FF
        (1.0, 0.812, 0.369),  // #FFCF5E
        (1.0, 0.620, 0.369),  // #FF9E5E(1周して戻る)
    ]

    /// 輪の角度(0〜1周)に沿って、オレンジ→青→黄→オレンジをなめらかにつなぐ。
    static func ringColor(atFraction fraction: Double) -> Color {
        let c = ringRGB(atFraction: fraction)
        return Color(red: c.r, green: c.g, blue: c.b)
    }

    static func ringRGB(atFraction fraction: Double) -> (r: Double, g: Double, b: Double) {
        var f = fraction.truncatingRemainder(dividingBy: 1)
        if f < 0 { f += 1 }
        let segments = Double(ringStops.count - 1)
        let position = f * segments
        let index = min(Int(position), ringStops.count - 2)
        let local = position - Double(index)
        let a = ringStops[index], b = ringStops[index + 1]
        return (a.r + (b.r - a.r) * local, a.g + (b.g - a.g) * local, a.b + (b.b - a.b) * local)
    }
}
