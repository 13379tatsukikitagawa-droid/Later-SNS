import CoreImage
import Testing
import UIKit
@testable import Later_再度

/// v107 §7-1:色見本(chart_in.png)に LUT だけ かけた 結果が 答え(chart_*_lut_only.png)と 1画素 ±3/255 以内
struct FilmLookTests {
    private final class Anchor {}
    private func fixture(_ name: String) -> CIImage? {
        let b = Bundle(for: Anchor.self)
        guard let url = b.url(forResource: name, withExtension: "png") ?? b.url(forResource: name, withExtension: "png", subdirectory: "FilmFixtures") else { return nil }
        return CIImage(contentsOf: url)
    }
    private func rgba(_ img: CIImage) -> [UInt8] {
        let w = Int(img.extent.width), h = Int(img.extent.height)
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        FilmLook.shared.context.render(img, toBitmap: &buf, rowBytes: w * 4, bounds: img.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return buf
    }
    private func maxDiff(cheki: Bool, answer: String) throws -> Int {
        let input = try #require(fixture("chart_in"))
        let want = try #require(fixture(answer))
        let got = FilmLook.shared.lutOnly(input, cheki: cheki).cropped(to: input.extent)
        let a = rgba(got), b = rgba(want)
        #expect(a.count == b.count)
        var worst = 0
        for i in stride(from: 0, to: min(a.count, b.count), by: 4) { for c in 0..<3 { worst = max(worst, abs(Int(a[i + c]) - Int(b[i + c]))) } }
        return worst
    }
    @Test func chekiLUTMatchesAnswer() throws { #expect(try maxDiff(cheki: true, answer: "chart_cheki_lut_only") <= 3) }
    @Test func retro8LUTMatchesAnswer() throws { #expect(try maxDiff(cheki: false, answer: "chart_retro8_lut_only") <= 3) }

    @Test func chekiJPEGShapeAndNoMetadata() throws {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 3000)).image { c in
            UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: 2000, height: 3000))
        }
        let data = try #require(FilmLook.shared.chekiJPEG(from: img, seed: 7))
        let out = try #require(UIImage(data: data))
        #expect(max(out.size.width, out.size.height) <= 1441)
        #expect(abs(out.size.width / out.size.height - 0.75) < 0.01)
        let again = try #require(FilmLook.shared.chekiJPEG(from: img, seed: 7))
        #expect(again == data)   // 同じ seed なら 同じ 粒子
        let src = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        #expect(props?[kCGImagePropertyGPSDictionary] == nil)
    }

    // MARK: cheki_v3(本物の Instax の プリントに 合わせた 色)

    @Test func chekiV3LUTIsBundledAndV2IsGone() {
        #expect(FilmLook.Cheki.lutName == "cheki_v3_lut33")
        let url = Bundle.main.url(forResource: "cheki_v3_lut33", withExtension: "bin")
        #expect(url != nil)
        if let url, let d = try? Data(contentsOf: url) { #expect(d.count == 33 * 33 * 33 * 4 * 4) }   // float32 RGBA
        #expect(Bundle.main.url(forResource: "cheki_v2_lut33", withExtension: "bin") == nil)   // 古い LUT は 入れない
    }

    /// 1色 だけの 画像に LUT を かけた 色(0〜255)
    private func lutColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> (r: Int, g: Int, b: Int) {
        let img = CIImage(color: CIColor(red: r, green: g, blue: b, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
        let px = rgba(FilmLook.shared.lutOnly(img, cheki: true).cropped(to: img.extent))
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }

    @Test func chekiV3ToneLiftedCoolBlackCreamWhite() {
        let k = lutColor(0, 0, 0)
        #expect(k.r >= 22 && k.r <= 40)          // 黒は 0 に しない(浮く)
        #expect(k.b > k.r && k.g > k.r)          // 影は 青緑
        let w = lutColor(1, 1, 1)
        #expect(w.r >= 245)
        #expect(w.b < w.r - 15)                  // 白は クリーム(青が 少ない)
        let mid = lutColor(0.5, 0.5, 0.5)
        #expect(mid.g >= 128)                    // まん中は 少し 明るい(ややオーバー)
    }

    @Test func chekiV3MutesGreensAndKeepsSkinWarm() {
        func sat(_ c: (r: Int, g: Int, b: Int)) -> Double { let mx = Double(max(c.r, c.g, c.b)), mn = Double(min(c.r, c.g, c.b)); return mx > 0 ? (mx - mn) / mx : 0 }
        let green = lutColor(0.3, 0.7, 0.3)
        #expect(sat(green) < 0.40)               // 元は 0.57 ・ 緑は ひかえめ
        #expect(green.b > green.r)               // 黄緑に 寄らない(少し 青みの 緑)
        let skin = lutColor(0.85, 0.68, 0.58)
        #expect(skin.r > skin.g && skin.g > skin.b)   // 肌は 暖かい まま
        #expect(skin.r >= 235)                   // 明るく
    }

    /// 粒子は こまかく うすい(灰色の 面で 1画素の ばらつき が 小さい)・ 暗く ならない
    @Test func chekiV3GrainIsFine() throws {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 1080, height: 1440)).image { c in
            UIColor(white: 0.5, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1080, height: 1440))
        }
        let data = try #require(FilmLook.shared.chekiJPEG(from: img, seed: 3))
        let out = try #require(CIImage(data: data))
        let box = CGRect(x: out.extent.midX - 64, y: out.extent.midY - 64, width: 128, height: 128)
        let px = rgba(out.cropped(to: box).transformed(by: CGAffineTransform(translationX: -box.minX, y: -box.minY)))
        var sum = 0.0, sq = 0.0, n = 0.0
        for i in stride(from: 0, to: px.count, by: 4) { let v = Double(px[i + 1]); sum += v; sq += v * v; n += 1 }
        let mean = sum / n, sd = (sq / n - mean * mean).squareRoot()
        #expect(sd < 5)                          // v2 は 約 11 ・ v3 は 約 2.5
        #expect(mean > 120)                      // 暗く ならない
    }

    /// 撮った 時に 焼いた 写真(filmVersion == FilmLook.version)は、ひらく 時に もう 焼かない(二重に かけない)
    @MainActor @Test func bakedPhotoIsNotBakedAgain() async {
        let photo = LaterPhoto(imageData: Data([1, 2, 3, 4]), captureDate: Date(), unlockDate: Date(), owner: nil)
        photo.filmVersion = FilmLook.version
        await ChekiColorGrade.bakeIntoImageData(photo)
        #expect(photo.imageData == Data([1, 2, 3, 4]))
        #expect(photo.isColorGraded)
    }
}
