import Testing
import SwiftUI
import CoreImage
@testable import Later_再度

/// 段階36:Trip の QR(と 自分の QR)の 板は かならず 1:1。画面に 入らない 時は 板だけ 小さく。どの 大きさでも 読める
@MainActor
struct Stage36TripQRRatioTests {
    typealias R = QRChekiLayoutRules
    static let tripLink = "https://later-social.later-social.workers.dev/t/abcdEFGH1234"

    /// まんなかの 高さ(画面 − セーフエリア − 上の ボタン 56 − 下の 5つ 約 97)
    static let middleIPhone16: CGFloat = 852 - 59 - 34 - 56 - 97
    static let middleSE: CGFloat = 667 - 20 - 56 - 97

    @Test func Tripの板の左右は字と同じ20pt() {
        #expect(R.tripInset == 20)
        #expect(R.maxBoard(trip: true) == R.cardWidth - 40)
        #expect(R.maxBoard(trip: false) == 274)
        #expect(R.cardHeight(trip: false, board: R.maxBoard(trip: false)) == 452)      // 自分の QR は 前と 同じ 大きさ
        #expect(R.boardSide(trip: true, available: Self.middleIPhone16) == R.maxBoard(trip: true))   // 幅 390 前後の iPhone では 字と そろう
    }

    @Test(arguments: [true, false])
    func 画面に入る大きさになる(trip: Bool) {
        for middle in [Self.middleIPhone16, Self.middleSE] {
            let board = R.boardSide(trip: trip, available: middle)
            #expect(board >= R.minBoard)
            #expect(board <= R.maxBoard(trip: trip))
            #expect(R.overhang(trip: trip) + R.cardHeight(trip: trip, board: board) + R.belowCard <= middle)   // はみ出さない ・ 重ねない
        }
        #expect(R.boardSide(trip: trip, available: Self.middleSE) < R.boardSide(trip: trip, available: Self.middleIPhone16))
        #expect(R.boardSide(trip: trip, available: 2000) == R.maxBoard(trip: trip))
        #expect(R.boardSide(trip: trip, available: 100) == R.minBoard)
    }

    @Test func QRは板より小さく静かなゾーンがある() {
        for board in [R.minBoard, 200, R.maxBoard(trip: true), R.maxBoard(trip: false)] {
            let q = R.qrSide(board: board)
            #expect(q < board)
            #expect((board - q) / 2 >= board * 0.07)
        }
    }

    /// 描いた QR の 点の 外わく(黒い 点の 範囲)が 正方形
    @Test(arguments: [140.0, 160.0, 200.0, 270.0])
    func 描いたQRは1対1で読める(board: CGFloat) throws {
        let m = try #require(QRMatrix.make(Self.tripLink))
        let side = R.qrSide(board: board)
        let view = StyledQRView(matrix: m, progress: 1, side: side)
            .padding((board - side) / 2).background(Color(hex: "FBFAF6"))
        let r = ImageRenderer(content: view); r.scale = 3
        let cg = try #require(r.uiImage?.cgImage)
        #expect(cg.width == cg.height)
        let box = try #require(Self.darkBox(cg))
        #expect(abs(box.width - box.height) <= 3 * 1.5)       // 1.5pt まで(角の 目の 丸め)
        #expect(StyledQRTests.read(cg) == Self.tripLink)
    }

    /// 横長の 枠に 入れても 点は のびない(まんなかに 正方形で 描く)
    @Test func 横長の枠でも点は正方形() throws {
        let m = try #require(QRMatrix.make(Self.tripLink))
        let view = StyledQRView(matrix: m, progress: 1, side: 200).frame(width: 274, height: 226).background(Color(hex: "FBFAF6"))
        let r = ImageRenderer(content: view); r.scale = 3
        let cg = try #require(r.uiImage?.cgImage)
        let box = try #require(Self.darkBox(cg))
        #expect(abs(box.width - box.height) <= 3 * 1.5)
        #expect(abs(box.midX - CGFloat(cg.width) / 2) <= 3 * 1.5)
    }

    @Test func うらの面は入るまで人と日をへらす() {
        let l = R.backListLimits
        #expect(l.first?.members == 6)
        #expect(zip(l, l.dropFirst()).allSatisfy { $0.members >= $1.members && $0.days >= $1.days })
    }

    /// 暗い 画素(輝度 < 128)の 外わく(px)
    static func darkBox(_ cg: CGImage) -> CGRect? {
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 255, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.setFillColor(gray: 1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h { for x in 0..<w where px[y * w + x] < 128 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) } }
        guard maxX >= minX else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
