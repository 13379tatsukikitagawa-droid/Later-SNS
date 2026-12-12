import SwiftUI
import CoreImage.CIFilterBuiltins

// v144：Trip の「半券」と、点の角が丸い QR — 参考実装（指示書 F4 / スクショ 78, 90）
//
// QR のきまり（モックで、OpenCV で読めることを確かめた範囲）
// ・誤り訂正は H（3割まで欠けても読める）
// ・点（モジュール）は角丸の四角。角の丸み＝点の大きさの 30%
// ・3つの目（左上・右上・左下の大きな四角）は、角を少しだけ丸める：外わく 0.4、中 0.2（点の大きさに対して）
//   これ以上丸めると読めないカメラがある（モックで 1.9 にしたら読めなかった）
// ・まんなかに # のマーク（QR の幅の 20%）。白いふち（0.8 点ぶん）＋ライムの角丸の四角＋黒い #
// ・本物の iPhone のカメラ、LINE の QR 読み取り、紙に印刷したもの、の3つで読めるか確かめること

/// CIQRCodeGenerator の出力を、点の有無の表（true=黒）にする
struct QRMatrix {
    let size: Int
    private let bits: [Bool]

    init?(_ text: String) {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "H"
        guard let ci = f.outputImage,
              let cg = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        // 白いふちの太さに頼らず、黒い点のある範囲を探してから表にする（1px＝1点）
        var minR = h, minC = w, maxR = -1, maxC = -1
        for r in 0..<h {
            for c in 0..<w where px[r * w + c] < 128 {
                minR = min(minR, r); maxR = max(maxR, r); minC = min(minC, c); maxC = max(maxC, c)
            }
        }
        guard maxR >= minR, maxR - minR == maxC - minC else { return nil }
        let n = maxR - minR + 1
        size = n
        var b = [Bool](repeating: false, count: n * n)
        for r in 0..<n {
            for c in 0..<n {
                b[r * n + c] = px[(r + minR) * w + (c + minC)] < 128
            }
        }
        bits = b
    }

    func isDark(_ r: Int, _ c: Int) -> Bool { bits[r * size + c] }

    /// 3つの目の中か
    func isEye(_ r: Int, _ c: Int) -> Bool {
        (r < 7 && c < 7) || (r < 7 && c >= size - 7) || (r >= size - 7 && c < 7)
    }
}

/// 点の角が丸い QR。読み上げは「QRコード」＋何ができるか
struct StyledQR: View {
    private let matrix: QRMatrix?          // 作るのは1回だけ（描くたびに CoreImage を回さない）
    var ink = LTColor.limeInk
    var a11yValue = "読みこむと、このTripに参加できる"

    init(text: String, a11yValue: String = "読みこむと、このTripに参加できる") {
        matrix = QRMatrix(text)
        self.a11yValue = a11yValue
    }

    var body: some View {
        Canvas { ctx, size in
            guard let m = matrix else { return }
            let quiet = 3.0                                     // まわりの白いふち（点 3 つぶん）
            let s = min(size.width, size.height) / (Double(m.size) + quiet * 2)
            let o = quiet * s
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            var dots = Path()
            for r in 0..<m.size {
                for c in 0..<m.size where m.isDark(r, c) && !m.isEye(r, c) {
                    dots.addRoundedRect(in: CGRect(x: o + Double(c) * s, y: o + Double(r) * s, width: s, height: s),
                                        cornerSize: CGSize(width: s * 0.3, height: s * 0.3))
                }
            }
            ctx.fill(dots, with: .color(ink))
            for (r, c) in [(0, 0), (0, m.size - 7), (m.size - 7, 0)] {
                let outer = CGRect(x: o + (Double(c) + 0.5) * s, y: o + (Double(r) + 0.5) * s, width: 6 * s, height: 6 * s)
                ctx.stroke(Path(roundedRect: outer, cornerRadius: 0.4 * s), with: .color(ink), lineWidth: s)
                let inner = CGRect(x: o + Double(c + 2) * s, y: o + Double(r + 2) * s, width: 3 * s, height: 3 * s)
                ctx.fill(Path(roundedRect: inner, cornerRadius: 0.2 * s), with: .color(ink))
            }
            // まんなかの #
            let L = (Double(m.size) * 0.2).rounded() * s
            let cx = size.width / 2, cy = size.height / 2
            ctx.fill(Path(roundedRect: CGRect(x: cx - L / 2 - 0.8 * s, y: cy - L / 2 - 0.8 * s, width: L + 1.6 * s, height: L + 1.6 * s),
                          cornerRadius: (L + 1.6 * s) * 0.26), with: .color(.white))
            ctx.fill(Path(roundedRect: CGRect(x: cx - L / 2, y: cy - L / 2, width: L, height: L), cornerRadius: L * 0.24),
                     with: .color(LTColor.lime))
            let hash = ctx.resolve(Image("HashGlyph").renderingMode(.template))
            var g = hash
            g.shading = .color(LTColor.limeInk)
            ctx.draw(g, in: CGRect(x: cx - L * 0.34, y: cy - L * 0.37, width: L * 0.68, height: L * 0.74))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("QRコード")
        .accessibilityValue(a11yValue)
        .accessibilityAddTraits(.isImage)
    }
}

/// 上がミシン目（半円が 12pt おきにふくらむ）・下の角だけ丸い紙
struct StubShape: Shape {
    var bump: CGFloat = 4.6
    var pitch: CGFloat = 12
    var radius: CGFloat = 24

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        var x = r.minX
        while x + pitch <= r.maxX + 0.5 {
            p.addArc(center: CGPoint(x: x + pitch / 2, y: r.minY), radius: bump,
                     startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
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

/// 半券。発券のあと（中央・幅 314）と、Trip の QR シート（幅 292）で同じものを使う
struct TripStub: View {
    let code3: String          // "KYO"
    let destination: String    // "京都"
    let dates: String          // "11.26 → 11.28"（月日は2けた）
    let shortCode: String      // "KYO-W2GP"
    let joinLink: String       // QR の中身（Phase 0 で決めたリンク：Worker の短いリンク／だめなら今の長いリンク）
    var issued: String? = nil  // "ISSUED 21:13"（発券のあとだけ）
    var stampVisible = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("LATTAG TRIP").font(.system(size: 9.5, weight: .heavy)).tracking(1.5).foregroundStyle(LTColor.paperLabel)
                Spacer()
                if let issued {
                    Text(issued).font(LTFont.stamp(10)).foregroundStyle(LTColor.stamp)
                        .rotationEffect(.degrees(-7))
                        .opacity(stampVisible ? 1 : 0)
                        .scaleEffect(stampVisible ? 1 : 1.6)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 22)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(code3).font(LTFont.display(50))
                Text(destination).font(LTFont.ui(16, weight: .heavy)).lineLimit(1)
                Spacer(minLength: 4)
                Text(dates).font(LTFont.stamp(12)).foregroundStyle(LTColor.paperInk2).lineLimit(1)
            }
            .padding(.top, 4)
            StyledQR(text: joinLink)
                .frame(width: 188, height: 188)
                .padding(6)
                .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.top, 14)
            Text(shortCode).font(LTFont.stamp(15)).tracking(1.8).padding(.top, 12)
            Text("読みこむと、このTripに参加できる").font(LTFont.ui(11.5, weight: .bold)).foregroundStyle(LTColor.paperInk2).padding(.top, 4)
        }
        .foregroundStyle(LTColor.paperInk)
        .padding(EdgeInsets(top: 14, leading: 28, bottom: 20, trailing: 28))
        .background(LTColor.paper, in: StubShape())
        .overlay(alignment: .trailing) {            // 右はしの飾りのバーコード（読めなくてよい）
            FakeBarcode().frame(width: 12, height: 150).padding(.trailing, 11).opacity(0.85).accessibilityHidden(true)
        }
        .shadow(color: .black.opacity(0.6), radius: 30, y: 20)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("「\(destination)」のTripの半券。コード \(shortCode)")
    }
}

struct FakeBarcode: View {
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

// MARK: - 発券の流れ（時間は長押しが終わった瞬間を 0 とする）
//
// | 秒   | 見た目                                                                | 振動 |
// | 0.00 | 説明と下のボタンが消える（0.25秒）。搭乗券が上へ 36pt・0.84倍（0.32秒 easeOut） | — |
// | 0.30 | 半券が搭乗券の下から「印刷」されて出てくる：上から下へ 12段で見えていく（0.78秒） | ジジジ（.printTicket） |
// | 1.12 | ISSUED のスタンプ（1.6→1倍・0.2秒・少しはねる）                         | — |
// | 1.45 | ちぎれる：搭乗券は上へ飛んで消える（0.55秒）。半券は上へ動いて中央へ（0.55秒・spring）＋ゆれる（0→-2.2°→0.7°→0・0.6秒） | ビリッ（.tear） |
// | 2.05 | 「WELCOME ABOARD」と「「京都」のTripができました」が下から（0.6秒）。ボタンが出る（0.5秒） | — （v143 の「トトン」はやめた） |
// 「視差効果を減らす」：印刷とちぎれる動きはなし。0.35秒で最後の画面へ（振動は .tear だけ）

@MainActor
final class IssueSequence: ObservableObject {
    enum Phase: Int, Comparable {
        case rules, lifting, printing, stamped, torn, done
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }
    @Published private(set) var phase: Phase = .rules
    /// 半券の見えている割合（0→1、12段）
    @Published private(set) var printed: Double = 0

    func run(reduceMotion: Bool, onDone: @escaping () -> Void) {
        Task { @MainActor in
            if reduceMotion {
                LattagHaptics.shared.play(.tear)
                printed = 1; phase = .torn
                try? await Task.sleep(for: .seconds(0.35))
                phase = .done; onDone(); return
            }
            phase = .lifting
            try? await Task.sleep(for: .seconds(0.30))
            phase = .printing
            LattagHaptics.shared.play(.printTicket)
            for step in 1...12 {                       // 0.065秒ごとに1段（振動の粒と合わせる）
                printed = Double(step) / 12
                try? await Task.sleep(for: .seconds(0.065))
            }
            phase = .stamped
            try? await Task.sleep(for: .seconds(0.37))
            LattagHaptics.shared.play(.tear)
            phase = .torn
            try? await Task.sleep(for: .seconds(0.60))
            phase = .done
            onDone()
        }
    }
}

// 半券の見え方：.mask で上から printed の割合だけ見せる
//   .mask(alignment: .top) { Rectangle().frame(height: stubHeight * seq.printed + 12) }
// 「QRを保存」：TripStub を ImageRenderer（scale 3）で画像にして、写真に保存
