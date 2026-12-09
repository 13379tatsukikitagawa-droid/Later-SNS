internal import Combine
import SwiftUI
import CoreImage.CIFilterBuiltins

// v144 F4:Trip の「半券」と、点の 角が 丸い QR。見本 78・90。
// QR:誤り訂正 H(長い リンクの 時だけ M)。点は 角丸(点の 30%)・3つの 目は 外 0.4 / 中 0.2 だけ 丸める(これ以上は 読めない カメラが ある)
// まんなかに #(QR の 幅の 20%)。iPhone の カメラ ・ LINE の QR 読み取り ・ 紙に 印刷 の 3つで 読めるか 確かめる こと。

/// CIQRCodeGenerator の 出力を 点の 表(true = 黒)に する
struct TripQRMatrix {
    let size: Int
    private let bits: [Bool]

    init?(_ text: String, correction: LattagQR.Correction = .h) {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = correction.rawValue
        guard let ci = f.outputImage, let cg = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minR = h, minC = w, maxR = -1, maxC = -1
        for r in 0..<h { for c in 0..<w where px[r * w + c] < 128 { minR = min(minR, r); maxR = max(maxR, r); minC = min(minC, c); maxC = max(maxC, c) } }
        guard maxR >= minR, maxR - minR == maxC - minC else { return nil }
        let n = maxR - minR + 1
        size = n
        var b = [Bool](repeating: false, count: n * n)
        for r in 0..<n { for c in 0..<n { b[r * n + c] = px[(r + minR) * w + (c + minC)] < 128 } }
        bits = b
    }

    func isDark(_ r: Int, _ c: Int) -> Bool { bits[r * size + c] }
    func isEye(_ r: Int, _ c: Int) -> Bool { (r < 7 && c < 7) || (r < 7 && c >= size - 7) || (r >= size - 7 && c < 7) }
}

/// 点の 角が 丸い QR。読み上げは「QRコード」+ 何が できるか
struct TripStyledQR: View {
    private let matrix: TripQRMatrix?          // 作るのは 1回だけ(描く たびに CoreImage を 回さない)
    var ink = LTColor.limeInk
    var a11yValue: String

    init(text: String, correction: LattagQR.Correction = .h, a11yValue: String = String(localized: "読みこむと、このTripに参加できる")) {
        matrix = TripQRMatrix(text, correction: correction)
        self.a11yValue = a11yValue
    }

    var body: some View {
        Canvas { ctx, size in
            guard let m = matrix else { return }
            let quiet = 3.0
            let s = min(size.width, size.height) / (Double(m.size) + quiet * 2)
            let o = quiet * s
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            var dots = Path()
            for r in 0..<m.size {
                for c in 0..<m.size where m.isDark(r, c) && !m.isEye(r, c) {
                    dots.addRoundedRect(in: CGRect(x: o + Double(c) * s, y: o + Double(r) * s, width: s, height: s), cornerSize: CGSize(width: s * 0.3, height: s * 0.3))
                }
            }
            ctx.fill(dots, with: .color(ink))
            for (r, c) in [(0, 0), (0, m.size - 7), (m.size - 7, 0)] {
                let outer = CGRect(x: o + (Double(c) + 0.5) * s, y: o + (Double(r) + 0.5) * s, width: 6 * s, height: 6 * s)
                ctx.stroke(Path(roundedRect: outer, cornerRadius: 0.4 * s), with: .color(ink), lineWidth: s)
                let inner = CGRect(x: o + Double(c + 2) * s, y: o + Double(r + 2) * s, width: 3 * s, height: 3 * s)
                ctx.fill(Path(roundedRect: inner, cornerRadius: 0.2 * s), with: .color(ink))
            }
            // まんなかの #(白い ふち 0.8点ぶん + ライムの 角丸 + 黒い #)
            let L = (Double(m.size) * 0.2).rounded() * s
            let cx = size.width / 2, cy = size.height / 2
            ctx.fill(Path(roundedRect: CGRect(x: cx - L / 2 - 0.8 * s, y: cy - L / 2 - 0.8 * s, width: L + 1.6 * s, height: L + 1.6 * s), cornerRadius: (L + 1.6 * s) * 0.26), with: .color(.white))
            ctx.fill(Path(roundedRect: CGRect(x: cx - L / 2, y: cy - L / 2, width: L, height: L), cornerRadius: L * 0.24), with: .color(LTColor.lime))
        }
        .overlay {
            // まんなかの # の 黒い 記号(Canvas の 中では 色が つかない ので 重ねる)
            GeometryReader { g in
                if let m = matrix {
                    let s = min(g.size.width, g.size.height) / (Double(m.size) + 6)
                    let L = (Double(m.size) * 0.2).rounded() * s
                    Image("HashGlyph").renderingMode(.template).resizable().scaledToFit().foregroundStyle(LTColor.limeInk)
                        .frame(width: L * 0.62, height: L * 0.68).position(x: g.size.width / 2, y: g.size.height / 2)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement().accessibilityLabel("QRコード").accessibilityValue(a11yValue).accessibilityAddTraits(.isImage)
    }
}

/// 上が ミシン目(半円が 12pt おきに ふくらむ)・下の 角だけ 丸い 紙
struct TripStubShape: Shape {
    var bump: CGFloat = 4.6
    var pitch: CGFloat = 12
    var radius: CGFloat = 24

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        var x = r.minX
        while x + pitch <= r.maxX + 0.5 {
            p.addArc(center: CGPoint(x: x + pitch / 2, y: r.minY), radius: bump, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: x + pitch, y: r.minY))
            x += pitch
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        p.addArc(center: CGPoint(x: r.maxX - radius, y: r.maxY - radius), radius: radius, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + radius, y: r.maxY - radius), radius: radius, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct FakeBarcodeV144: View {
    private let pattern: [CGFloat] = [2, 2, 1, 3, 3, 2, 1, 3, 2, 1, 1, 2, 3, 2, 1, 3]
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0, i = 0
            while y < size.height {
                let h = pattern[i % pattern.count]
                if i % 2 == 0 { ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: h)), with: .color(LTColor.paperInk)) }
                y += h; i += 1
            }
        }
    }
}

enum TripStubRulesV144 {
    /// 「11.26 → 11.28」(月日は 2けた)
    static func dates(start: Date?, end: Date?) -> String {
        guard let start else { return "" }
        let f = DateFormatter(); f.dateFormat = "MM.dd"
        return end.map { "\(f.string(from: start)) → \(f.string(from: $0))" } ?? f.string(from: start)
    }
}

/// 半券。発券の あと(中央・幅 314)と、Trip の QR シート(幅 292)で 同じ 物を 使う
struct TripStubView: View {
    enum Style: Equatable { case issued(stamp: String), sheet(members: Int) }

    let code3: String
    let destination: String
    let dates: String
    let shortCode: String
    let joinLink: String
    var correction: LattagQR.Correction = .h
    var style: Style
    var stampVisible = true
    var width: CGFloat = 314

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("LATTAG TRIP").font(.system(size: 9.5, weight: .heavy)).tracking(1.5).foregroundStyle(LTColor.paperLabel)
                Spacer()
                switch style {
                case .issued(let stamp):
                    Text(stamp).font(LTFont.stamp(10)).foregroundStyle(LTColor.stamp).rotationEffect(.degrees(-7))
                        .opacity(stampVisible ? 1 : 0).scaleEffect(stampVisible ? 1 : 1.6).accessibilityHidden(true)
                case .sheet:
                    Text(shortCode).font(LTFont.stamp(13)).foregroundStyle(LTColor.paperInk)
                }
            }.frame(height: 22)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(code3).font(LTFont.display(50))
                Text(destination).font(LTFont.ui(16, weight: .heavy)).lineLimit(1)
                Spacer(minLength: 4)
                Text(dates).font(LTFont.stamp(12)).foregroundStyle(LTColor.paperInk2).lineLimit(1)
            }.padding(.top, 4)
            TripStyledQR(text: joinLink, correction: correction)
                .frame(width: width - 56 - 12 - (style.isIssued ? 0 : 0), height: width - 56 - 12)
                .padding(6).background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(.top, 14)
            switch style {
            case .issued:
                Text(shortCode).font(LTFont.stamp(15)).tracking(1.8).padding(.top, 12)
                Text("読みこむと、このTripに参加できる").font(LTFont.ui(11.5, weight: .bold)).foregroundStyle(LTColor.paperInk2).padding(.top, 4)
            case .sheet(let n):
                Text("\(n)人が参加中").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(Color(hex6: 0x6E6A61)).padding(.top, 12)
            }
        }
        .foregroundStyle(LTColor.paperInk)
        .padding(EdgeInsets(top: 14, leading: 28, bottom: 20, trailing: 28))
        .frame(width: width)
        .background(LTColor.paper, in: TripStubShape())
        .overlay(alignment: .trailing) { FakeBarcodeV144().frame(width: 12, height: 150).padding(.trailing, 11).opacity(0.85).accessibilityHidden(true) }
        .shadow(color: .black.opacity(0.6), radius: 30, y: 20)
        .accessibilityElement(children: .contain).accessibilityLabel("「\(destination)」のTripの半券。コード\(shortCode)")
    }
}

private extension TripStubView.Style { var isIssued: Bool { if case .issued = self { return true } else { return false } } }

// MARK: - 発券の 流れ(長押しが 終わった 瞬間が 0 秒)
//  0.00 説明と 下の ボタンが 消える(0.25) ・ 搭乗券が 上へ 36pt ・ 0.84倍(0.32)
//  0.30 半券が 搭乗券の 下から 印刷されて 出る(上から 下へ 12段・0.78秒) ジジジ(.printTicket)
//  1.12 ISSUED の スタンプ(半券だけ・1.6 → 1倍・0.2秒)
//  1.45 ちぎれる:搭乗券は 上へ 飛んで 消える ・ 半券は 中央へ 上がって ゆれる   ビリッ(.tear)
//  2.05 「WELCOME ABOARD」「「京都」の Tripが できました」が 下から ・ ボタン
//  「視差効果を 減らす」:印刷と ちぎれる 動きなし。0.35秒で 最後の 画面(振動は .tear だけ)

@MainActor
final class IssueSequenceV144: ObservableObject {
    enum Phase: Int, Comparable {
        case rules, lifting, printing, stamped, torn, done
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }
    @Published private(set) var phase: Phase = .rules
    /// 半券の 見えて いる 割合(0 → 1、12段)
    @Published private(set) var printed: Double = 0

    static let liftSeconds = 0.30
    static let printSteps = 12
    static let stepSeconds = 0.065

    /// 長押しが 終わった 瞬間(つくって いる 間も 動く)
    func lift() { if phase == .rules { phase = .lifting } }

    /// 半券が できた:印刷 → スタンプ → ちぎれる → 最後の 画面。`elapsed` = 長押しが 終わって から 今まで
    func run(reduceMotion: Bool, elapsed: Double = 0, onDone: @escaping () -> Void) async {
        if reduceMotion {
            LTHaptics.play(.tear)
            printed = 1; phase = .torn
            try? await Task.sleep(for: .seconds(0.35))
            phase = .done; onDone(); return
        }
        phase = .lifting
        let wait = max(0, Self.liftSeconds - elapsed)
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        phase = .printing
        LTHaptics.play(.printTicket)
        for step in 1...Self.printSteps {
            printed = Double(step) / Double(Self.printSteps)
            try? await Task.sleep(for: .seconds(Self.stepSeconds))
        }
        phase = .stamped
        try? await Task.sleep(for: .seconds(0.37))
        LTHaptics.play(.tear)
        phase = .torn
        try? await Task.sleep(for: .seconds(0.60))
        phase = .done
        onDone()
    }

    func reset() { phase = .rules; printed = 0 }
}
