import SwiftUI

// v164:リンクカード(og:image)の 絵。1200×630 の 板の上で pt = モックの px(1:1)。
// ImageRenderer で JPEG に する ので、ぼかし(.blur・Material)・UIKit の 部品は 使わない。
// ぼやけた 背景は ふちが やわらかい RadialGradient を 重ねて 作る。

/// F-Z-07:v164 の 値は 変えない(依頼の 4章の 7)。名前は LTColor に 置いた
private enum CardInkV164 {
    static let lime = LTColor.lime
    static let limeInk = LTColor.cardLimeInkV164
    static let black = LTColor.cardBlackV164
}

/// 書体(新しい 字は 入れない)。Dynamic Type で 大きさが かわらないよう 固定。
private enum CardFontV164 {
    /// S118T3(ユーザー:大きな 字は SF の 太字 ・ 飾り 以外の 書体は システム):等幅の 英字 書体を やめ SF の 太字(数字の 幅は そろえる)
    static func mono(_ size: CGFloat) -> Font { LTFont.fixed(size, weight: .bold).monospacedDigit() }
    /// S118T3:細長い 英字 書体を やめ SF の 太字(数字の 幅は そろえる)
    static func disp(_ size: CGFloat) -> Font { LTFont.fixed(size, weight: .bold).monospacedDigit() }
    static func hand(_ size: CGFloat) -> Font { .custom("YuseiMagic-Regular", fixedSize: size) }
    static func ui(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
}

/// 楕円の やわらかい 光(CSS の radial-gradient(rx ry at cx cy, color, transparent 70%) と 同じ)
private struct SoftGlowV164: View {
    var color: Color; var cx: CGFloat; var cy: CGFloat; var rx: CGFloat; var ry: CGFloat
    var stop: CGFloat = 0.7
    var body: some View {
        RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 0, endRadius: rx * stop)
            .frame(width: rx * 2, height: rx * 2)
            .scaleEffect(x: 1, y: ry / rx)
            .position(x: cx, y: cy)
    }
}

/// 左下の ロゴ(左 48・上 560)
private struct CardBrandV164: View {
    var body: some View {
        HStack(spacing: 12) {
            Text("#").font(CardFontV164.mono(26)).foregroundStyle(CardInkV164.limeInk)
                .frame(width: 40, height: 40).background(CardInkV164.lime, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text("Lattag").font(CardFontV164.mono(26)).foregroundStyle(.white)
        }
        .fixedSize()
        .padding(.leading, 48)
        .frame(width: 1200, height: 40, alignment: .leading)
        .offset(y: 560)
    }
}

/// フィルムの 粒(Home で 使っている ノイズ画像)を 一番 上に(normal・不透明度は `opacity`)
private struct CardGrainV164: View {
    /// ImageRenderer では overlay が 効かない ので、ふつうの 重ね方(normal)の 6%
    /// 粒の 絵(FilmGrain)は もともと 不透明度 16%(alpha 40/255)。「6%」は 重ねた あとの 濃さ なので 絵の alpha を 割って 合わせる(読みにくければ 0.04)
    static let effective: Double = 0.06
    static var opacity: Double { effective / (40.0 / 255.0) }
    var body: some View {
        Image("FilmGrain").resizable(resizingMode: .tile)
            .frame(width: 1200, height: 630).clipped()
            .opacity(CardGrainV164.opacity).allowsHitTesting(false)
    }
}

// MARK: - 友だち:C ロック画面

/// 「あしたの朝、ロック画面に こう 届く」の 絵。`name` が nil なら 名前なし版(固定の 絵・日付の 行も 出さない)
struct LockCardV164: View {
    var name: String?
    /// シェアした 日(日付の 行は この 次の 日)。名前なし版では 使わない
    var shared: Date = Date()

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 背景:地 + 3つの 光(上から オレンジ・空色・ライム)+ 白 18%
            Color(red: 0x5B / 255, green: 0x5A / 255, blue: 0x55 / 255)
            SoftGlowV164(color: Color(red: 0xC8 / 255, green: 0xF2 / 255, blue: 0x5A / 255), cx: 664, cy: 563.5, rx: 640, ry: 426)
            SoftGlowV164(color: Color(red: 0x9C / 255, green: 0xC7 / 255, blue: 0xE6 / 255), cx: 920, cy: 173, rx: 576, ry: 390.5)
            SoftGlowV164(color: Color(red: 0xF2 / 255, green: 0xB9 / 255, blue: 0x8A / 255), cx: 280, cy: 208.5, rx: 512, ry: 355)
            Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xEA / 255).opacity(0.18)

            if name != nil {
                Text(ShareCardRulesV164.lockDateLine(shared: shared))
                    .font(CardFontV164.ui(30)).foregroundStyle(.white.opacity(0.92))
                    .frame(width: 1200, height: 36).position(x: 600, y: 58 + 18)
            }
            Text("9:00")
                .font(CardFontV164.disp(300)).tracking(-3).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.18), radius: 20, x: 0, y: 6)
                .frame(width: 1200, height: 300).position(x: 600, y: 92 + 150)
            notification
            CardBrandV164()
            CardGrainV164()
        }
        .frame(width: 1200, height: 630)
        .clipped()
        .environment(\.dynamicTypeSize, .large)
    }

    private var line: String {
        if let name { return String(localized: "\(ShareCardRulesV164.notificationName(name))との写真が開きました") }
        return String(localized: "昨日の写真が開きました")
    }

    private var notification: some View {
        HStack(spacing: 22) {
            Text("#").font(CardFontV164.mono(36)).foregroundStyle(CardInkV164.limeInk)
                .frame(width: 62, height: 62).background(CardInkV164.lime, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                Text("LATTAG · 今").font(CardFontV164.ui(18)).foregroundStyle(.white.opacity(0.75))
                Text(line).font(CardFontV164.ui(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .frame(width: 760, height: 112)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color(red: 20 / 255, green: 20 / 255, blue: 18 / 255).opacity(0.42))
            .shadow(color: .black.opacity(0.15), radius: 15, x: 0, y: 10))
        .position(x: 600, y: 430 + 56)
    }
}

// MARK: - Trip:A 搭乗券

/// 切り込み(上下のふちに 半径 28 の 半円)つきの 券
private struct TicketShapeV164: Shape {
    var notchX: CGFloat
    func path(in r: CGRect) -> Path {
        // 券から 上下の 半円を くりぬく(subtracting で ふちの 外側は 塗らない)
        var holes = Path()
        holes.addEllipse(in: CGRect(x: r.minX + notchX - 28, y: r.minY - 28, width: 56, height: 56))
        holes.addEllipse(in: CGRect(x: r.minX + notchX - 28, y: r.maxY - 28, width: 56, height: 56))
        return Path(roundedRect: r, cornerRadius: 28, style: .continuous).subtracting(holes)
    }
}
private struct TicketFillV164: View {
    var notchX: CGFloat; var color: Color
    var body: some View { TicketShapeV164(notchX: notchX).fill(color) }
}

private struct HLineV164: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

/// バーコード風の しま(4・2・5・6・3pt の 線の くり返し。意味は ない)
private struct StripeShapeV164: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        // 周期 23pt:線 4 / 空き 3 / 線 2 / 空き 5 / 線 6 / 空き 3
        var x = r.minX
        while x < r.maxX {
            for (off, w) in [(0.0, 4.0), (7.0, 2.0), (14.0, 6.0)] {
                let a = x + off, b = min(a + w, r.maxX)
                if a < r.maxX { p.addRect(CGRect(x: a, y: r.minY, width: b - a, height: r.height)) }
            }
            x += 23
        }
        return p
    }
}

/// Trip の 期間を 飛行機の 便の ように 見せる 搭乗券
struct TicketCardV164: View {
    var tripName: String
    var start: Date
    var end: Date
    var members: Int
    var fromName: String

    private var n: Int { ShareCardRulesV164.days(start: start, end: end) }
    private var one: Bool { n <= 1 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            CardInkV164.black
            // まんなかが ほんのり 緑
            RadialGradient(colors: [Color(red: 0x1B / 255, green: 0x21 / 255, blue: 0x10 / 255), CardInkV164.black], center: .center, startRadius: 0, endRadius: 720 * 0.74)
                .frame(width: 1440, height: 1440).scaleEffect(x: 1, y: 441 / 720).position(x: 600, y: 315)

            // うしろの 券(+4°)
            TicketFillV164(notchX: 712, color: Color(red: 0x7E / 255, green: 0x9A / 255, blue: 0x35 / 255)).opacity(0.55)
                .frame(width: 960, height: 420).rotationEffect(.degrees(4)).position(x: 150 + 480, y: 96 + 210)

            // 前の 券(−2.5°)
            front.frame(width: 1000, height: 420)
                .background(TicketFillV164(notchX: 742, color: CardInkV164.lime).shadow(color: .black.opacity(0.85), radius: 40, x: 0, y: 40))
                .rotationEffect(.degrees(-2.5)).position(x: 100 + 500, y: 104 + 210)

            CardBrandV164()
            CardGrainV164()
        }
        .frame(width: 1200, height: 630)
        .clipped()
        .environment(\.dynamicTypeSize, .large)
    }

    private var front: some View {
        let fit = ShareCardRulesV164.tripNameFit(tripName)
        return ZStack(alignment: .topLeading) {
            // 切り取り線
            Path { p in p.move(to: CGPoint(x: 742, y: 36)); p.addLine(to: CGPoint(x: 742, y: 420 - 36)) }
                .stroke(CardInkV164.limeInk.opacity(0.35), style: StrokeStyle(lineWidth: 4, dash: [8, 6]))
            Text("LATTAG · TRIP PASS").font(CardFontV164.mono(18)).tracking(18 * 0.14).fixedSize().offset(x: 52, y: 42)
            Text(fit.text).font(CardFontV164.hand(fit.size)).lineLimit(1).fixedSize().frame(height: fit.size * 1.15, alignment: .topLeading).offset(x: 48, y: 76)
            period.frame(width: 640, alignment: .leading).offset(x: 52, y: 196)
            bottom.padding(.leading, 52).padding(.bottom, 40).frame(width: 1000, height: 420, alignment: .bottomLeading)
            // 右の 半券
            Text("#").font(CardFontV164.mono(100)).foregroundStyle(CardInkV164.lime)
                .frame(width: 164, height: 164).background(CardInkV164.limeInk, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
                .offset(x: 790, y: 46)
            Text(ShareCardRulesV164.year(start)).font(CardFontV164.mono(15)).tracking(15 * 0.14).fixedSize().offset(x: 790, y: 232)
            StripeShapeV164().fill(CardInkV164.limeInk).frame(width: 164, height: 118).offset(x: 790, y: 420 - 44 - 118)
        }
        .foregroundStyle(CardInkV164.limeInk)
        .frame(width: 1000, height: 420, alignment: .topLeading)
    }

    private func dateBlock(_ d: Date, tail: String = "", trailing: Bool = false) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 4) {
            Text(ShareCardRulesV164.md(d)).font(CardFontV164.disp(78)).tracking(-0.78).fixedSize().frame(height: 78)
            Text(ShareCardRulesV164.weekday(d) + tail).font(CardFontV164.mono(16)).tracking(16 * 0.14).fixedSize().frame(height: 25.6)
        }
    }

    @ViewBuilder private var period: some View {
        if one {
            dateBlock(start, tail: " · 1 DAY")
        } else {
            HStack(alignment: .bottom, spacing: 18) {
                dateBlock(start)
                ZStack {
                    HLineV164().stroke(CardInkV164.limeInk.opacity(0.55), style: StrokeStyle(lineWidth: 4, dash: [8, 6])).frame(height: 4)
                    Text("\(n) DAYS").font(CardFontV164.disp(28)).tracking(28 * 0.04).foregroundStyle(CardInkV164.lime).fixedSize()
                        .padding(.horizontal, 18).padding(.vertical, 9)
                        .background(CardInkV164.limeInk, in: Capsule())
                }
                .frame(maxWidth: .infinity).frame(height: 60).padding(.bottom, 26)
                dateBlock(end, trailing: true)
            }
        }
    }

    private var bottom: some View {
        HStack(alignment: .top, spacing: 44) {
            if !fromName.isEmpty {
                labeled("FROM") { Text(ShareCardRulesV164.fromName(fromName)).font(CardFontV164.hand(32)).fixedSize().frame(height: 38.4) }
            }
            labeled("MEMBERS") { Text("\(members)").font(CardFontV164.disp(36)).fixedSize().frame(height: 39.6) }
            labeled("OPENS") { Text(one ? "9:00 NEXT DAY" : "9:00 DAILY").font(CardFontV164.disp(36)).fixedSize().frame(height: 39.6) }
        }
    }
    private func labeled<C: View>(_ title: String, @ViewBuilder _ value: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(CardFontV164.mono(15)).tracking(1.5).fixedSize().frame(height: 22)
            value()
        }
    }
}
