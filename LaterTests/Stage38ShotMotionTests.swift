import Foundation
import ImageIO
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// 段階38:ふつうの 写真を 撮った あとの 動き(ブリンク → ミルク色の チェキ → ホームへ とぶ → とまる)が 重い。
/// 見た目の 流れは 変えずに、動きの 間に 重い 処理を しない:
/// ・焼く(LUT ・ JPEG)と SwiftData への 保存は、物干しに とまってから(ShotMotionGate)
/// ・mosaicTiny は メインの 外で 先に 作る ・ 撮った 写真の 画面用 縮小(使って いなかった)は 作らない
/// ・ミルク色の チェキの 影は 紙だけに(毎コマ 全体を 画面の 外で 描きなおさない)
/// ・保存の 前後の 帳面は @State に しない
@MainActor
@Suite(.serialized)
struct Stage38ShotMotionTests {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }

    /// 関数の 本体(次の `    private func` / `    func` まで)
    static func body(of name: String, in text: String) -> String {
        guard let r = text.range(of: name) else { return "" }
        let rest = text[r.upperBound...]
        let ends = ["\n    private func ", "\n    func ", "\n    static func ", "\n    @ViewBuilder"].compactMap { rest.range(of: $0)?.lowerBound }
        return String(rest[..<(ends.min() ?? rest.endIndex)])
    }

    // MARK: 動きの 門

    @Test("門:begin の あとは 待つ → end で 進む。動いて いない 時は すぐ 返る")
    func gateWaitsUntilEnd() async {
        let gate = ShotMotionGate()
        await gate.waitUntilStill()          // 動いて いない:すぐ
        gate.begin(maxHold: 10)
        #expect(gate.isMoving)
        var passed = false
        let waiter = Task { @MainActor in await gate.waitUntilStill(); passed = true }
        try? await Task.sleep(for: .milliseconds(150))
        #expect(!passed)
        gate.end()
        await waiter.value
        #expect(passed)
        #expect(!gate.isMoving)
    }

    @Test("門:とまらなかった 時も maxHold で かならず ひらく(保存は 止まらない)")
    func gateOpensByItself() async {
        let gate = ShotMotionGate()
        gate.begin(maxHold: 0.2)
        let t0 = Date()
        await gate.waitUntilStill()
        let waited = Date().timeIntervalSince(t0)
        #expect(waited >= 0.15 && waited < 2)
        #expect(ShotMotionGate.maxHold > ShotTiming.flyStart + ShotTiming.flyDuration)   // とまる 前には ひらかない
        #expect(ShotMotionGate.maxHold < 3)                                              // 現像の 待ち(3秒)より 前に ひらく
    }

    @Test("門:前の 1枚の end(after:) は 次の 1枚の 動きを ひらかない")
    func staleEndIsIgnored() async {
        let gate = ShotMotionGate()
        gate.begin(maxHold: 10)
        gate.end(after: 0.1)
        gate.begin(maxHold: 10)                  // つぎの 1枚(token が かわる)
        try? await Task.sleep(for: .milliseconds(250))
        #expect(gate.isMoving)
        gate.end()
        #expect(!gate.isMoving)
    }

    @Test("焼くのは 動きが おわってから(ShotEncoder.prepare は 門を 待つ)")
    func encoderWaitsForTheMotion() async throws {
        let gate = ShotMotionGate.shared
        gate.begin(maxHold: 10)
        defer { gate.end() }
        let data = try #require(Self.photoJPEG(width: 400, height: 300))
        let image = try #require(UIImage(data: data))
        var done = false
        let task = ShotEncoder.prepare(image, sourceData: data)
        let watcher = Task { @MainActor in _ = await task.value; done = true }
        try? await Task.sleep(for: .milliseconds(400))
        #expect(!done)                           // 動きの 間は 焼かない
        gate.end()
        await watcher.value
        #expect(done)
        let encoded = await ShotEncoder.encoded(for: image)
        #expect(encoded?.imageData.isEmpty == false)
    }

    // MARK: 焼いた 結果は 前と 同じ

    @Test("焼いた JPEG は FilmLook の チェキと 画素まで 同じ ・ mosaicTiny は makeTiny と 同じ")
    func bakedPixelsAreUnchanged() throws {
        let data = try #require(Self.photoJPEG(width: 1600, height: 1200))
        let image = try #require(UIImage(data: data))
        let encoded = try #require(ShotEncoder.encode(image, sourceData: data))
        let direct = try #require(FilmLook.shared.chekiJPEG(from: data, seed: FilmLook.seed(for: data)))
        #expect(encoded.filmVersion == FilmLook.version)
        let a = try #require(Self.pixels(encoded.imageData)), b = try #require(Self.pixels(direct))
        #expect(a.width == b.width && a.height == b.height)
        #expect(a.bytes == b.bytes)
        #expect(encoded.mosaicTiny != nil)
        #expect(encoded.mosaicTiny == MosaicRenderer.makeTiny(from: encoded.imageData))
        #expect(encoded.thumbnailData != nil && !encoded.toneHexes.isEmpty)
    }

    @Test("mosaicTiny は メインの 外で 作れる(nonisolated)")
    func mosaicIsMadeOffMain() async throws {
        let data = try #require(Self.photoJPEG(width: 600, height: 800))
        let tiny = await Task.detached { MosaicRenderer.makeTiny(from: data) }.value
        #expect(tiny == MosaicRenderer.makeTiny(from: data))
    }

    @Test("保存は 先に 作った mosaicTiny を 使う(無い 時 だけ 作る)")
    func saveUsesPrebuiltMosaic() {
        let text = Self.source("Camera/Services/DailyExposure.swift")
        #expect(text.contains("let mosaicTiny = dayExtras?.mosaicTiny ?? MosaicRenderer.makeTiny(from: imageData)"))
        #expect(!text.contains("let mosaicTiny = MosaicRenderer.makeTiny(from: imageData)"))
        let extras = ExposureDayStore.Extras(colorHex: nil, thumbnailData: nil, toneHexes: [], mosaicTiny: Data([1]))
        #expect(extras.mosaicTiny == Data([1]))
    }

    // MARK: ソースの 形(重い 処理が メインに もどらない)

    @Test("ShotEncoder は nonisolated ・ prepare は 門を 待ってから encode")
    func encoderShape() {
        let s = Self.source("Camera/Services/ShotSaving.swift")
        #expect(s.contains("nonisolated enum ShotEncoder"))
        let prep = Self.body(of: "static func prepare(", in: s)
        let wait = prep.range(of: "await ShotMotionGate.shared.waitUntilStill()")
        let enc = prep.range(of: "encode(box.image")
        #expect(prep.contains("Task.detached"))
        #expect(wait != nil && enc != nil)
        if let wait, let enc { #expect(wait.lowerBound < enc.lowerBound) }
        // 撮った 写真の 画面用の 縮小(どこも 使って いなかった)は もう 作らない
        #expect(!s.contains("let display: UIImage"))
        #expect(!s.contains("displayImage(fromData"))
        #expect(s.contains("mosaicTiny: MosaicRenderer.makeTiny(from: imageData)"))
    }

    @Test("保存(SwiftData)は 動きの あと:saveCapturedShot は 門を 待ってから saveExposure")
    func saveWaitsForTheMotion() {
        let s = Self.source("Today/TodayView.swift")
        let save = Self.body(of: "private func saveCapturedShot(", in: s)
        let wait = save.range(of: "await ShotMotionGate.shared.waitUntilStill()")
        let call = save.range(of: "saveExposure(")
        #expect(wait != nil && call != nil)
        if let wait, let call { #expect(wait.lowerBound < call.lowerBound) }
        #expect(save.contains("mosaicTiny: encoded.mosaicTiny"))
        let video = Self.body(of: "private func saveCapturedVideo(", in: s)
        let vWait = video.range(of: "await ShotMotionGate.shared.waitUntilStill()")
        let vSave = video.range(of: "DailyExposureStore.save(")
        #expect(vWait != nil && vSave != nil)
        if let vWait, let vSave { #expect(vWait.lowerBound < vSave.lowerBound) }
        // 門を ひらく 所:とまった ・ 現像の 画面へ ・ 撮れなかった
        #expect(Self.body(of: "private func shotLanded(", in: s).contains("ShotMotionGate.shared.end(after: ShotMotionGate.settle)"))
        #expect(Self.body(of: "private func landShot(", in: s).contains("ShotMotionGate.shared.end()"))
        #expect(s.contains("onCaptureFailed: {\n                        ShotMotionGate.shared.end()"))
        // 画面に 出さない 帳面は @State に しない
        #expect(!s.contains("@State private var lastSaveOK"))
        #expect(!s.contains("@State private var revealBaseline"))
        #expect(!s.contains("shotSaveTask"))
    }

    @Test("シャッター ・ 録画の 止めで 門を しめる(写真を たのむ 前)")
    func shutterClosesTheGate() {
        let s = Self.source("Camera/Views/CaptureFlow.swift")
        let shutter = Self.body(of: "private func shutter(", in: s)
        let begin = shutter.range(of: "ShotMotionGate.shared.begin()")
        let take = shutter.range(of: "camera.takePhoto")
        #expect(begin != nil && take != nil)
        if let begin, let take { #expect(begin.lowerBound < take.lowerBound) }
        let rec = Self.body(of: "private func recorded(", in: s)
        let rBegin = rec.range(of: "ShotMotionGate.shared.begin()"), rFinish = rec.range(of: "onFinishVideo(")
        #expect(rBegin != nil && rFinish != nil)
        if let rBegin, let rFinish { #expect(rBegin.lowerBound < rFinish.lowerBound) }
    }

    @Test("ミルク色の チェキ:影は 紙の 板 だけ(全体には かけない)")
    func milkShadowOnlyOnThePaper() {
        let s = Self.source("Camera/Services/ShotLanding.swift")
        guard let start = s.range(of: "struct MilkCheki: View"), let end = s.range(of: "private func sprockets", range: start.upperBound..<s.endIndex) else {
            Issue.record("MilkCheki が 見つからない"); return
        }
        let milk = String(s[start.upperBound..<end.lowerBound])
        #expect(milk.components(separatedBy: ".shadow(").count == 2)          // 1つ だけ
        #expect(milk.contains(".fill(Color(hex: \"F7F4EE\"))\n                    .shadow(color: .black.opacity(0.35), radius: 14, y: 12)"))
    }

    // MARK: 計測(数字は ログに 出す。シミュレーターの 値)

    @Test("計測:動きの 間に メインで して いた 処理と、写真が 返る までの 処理")
    func benchmark() throws {
        let data = try #require(Self.photoJPEG(width: 4032, height: 3024))
        func ms(_ n: Int = 3, _ f: () -> Void) -> Double {
            f()   // 1回目(読みこみ)は 数えない
            let t0 = CFAbsoluteTimeGetCurrent()
            for _ in 0..<n { f() }
            return (CFAbsoluteTimeGetCurrent() - t0) * 1000 / Double(n)
        }
        // ① 写真が 返る まで(デリゲートの 中):前 = 画面用の 縮小 + デコード も していた
        let makeNew = ms { _ = CapturedShot.make(from: data) }
        let makeOld = ms {
            _ = CapturedShot.make(from: data)
            if let src = CGImageSourceCreateWithData(data as CFData, nil),
               let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                   kCGImageSourceThumbnailMaxPixelSize: Int(CapturedShot.displayMaxPixel * 1.34)] as CFDictionary) {
                let img = UIImage(cgImage: CapturedShot.cropToAspect(cg, aspect: CapturedShot.displayAspect) ?? cg)
                _ = img.preparingForDisplay()
            }
        }
        // ② 焼く(前は 写真が 返った 瞬間 = 動きの 間に 走って いた。今は とまった あと)
        let image = try #require(UIImage(data: data))
        let bake = ms(2) { _ = ShotEncoder.encode(image, sourceData: data) }
        // ③ メインで して いた mosaicTiny(今は ②の 中 = メインの 外)
        let baked = try #require(ShotEncoder.encode(image, sourceData: data)?.imageData)
        let tiny = ms(5) { _ = MosaicRenderer.makeTiny(from: baked) }
        // ④ ミルク色の チェキ 1コマ(大きさが 毎コマ 変わる):影を 全体に かけた 前の 形 と 紙だけの 今の 形
        let sizes = (0..<30).map { i -> CGSize in
            let k = CGFloat(i) / 29
            return CGSize(width: 358 + (200 - 358) * k, height: 477 + (250 - 477) * k)
        }
        func frames(_ make: (CGSize) -> AnyView) -> Double {
            let t0 = CFAbsoluteTimeGetCurrent()
            for size in sizes {
                let r = ImageRenderer(content: make(size).frame(width: size.width + 60, height: size.height + 60))
                r.scale = 3
                _ = r.cgImage
            }
            return (CFAbsoluteTimeGetCurrent() - t0) * 1000 / Double(sizes.count)
        }
        _ = frames { AnyView(MilkReplica(groupShadow: false).frame(width: $0.width, height: $0.height)) }
        let frameNew = frames { AnyView(MilkReplica(groupShadow: false).frame(width: $0.width, height: $0.height)) }
        let frameOld = frames { AnyView(MilkReplica(groupShadow: true).frame(width: $0.width, height: $0.height)) }
        let line = String(format: "[Stage38Bench] photoReturn old=%.1fms new=%.1fms | bake(off-main, was during motion)=%.1fms | mosaicTiny(main→off)=%.1fms | milkFrame groupShadow≈%.2fms shapeShadow=%.2fms",
                          makeOld, makeNew, bake, tiny, frameOld, frameNew)
        print(line)
        #expect(makeNew <= makeOld)
    }

    // MARK: 部品

    /// MilkCheki と 同じ 組み立て(影の かけ方 だけ えらべる)。計測用
    struct MilkReplica: View {
        let groupShadow: Bool
        var body: some View {
            let core = GeometryReader { proxy in
                let w = proxy.size.width
                ZStack(alignment: .top) {
                    if groupShadow {
                        RoundedRectangle(cornerRadius: w * 0.02, style: .continuous).fill(Color(hex: "F7F4EE"))
                    } else {
                        RoundedRectangle(cornerRadius: w * 0.02, style: .continuous).fill(Color(hex: "F7F4EE"))
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 12)
                    }
                    VStack(spacing: 0) {
                        V17Milk(density: 0).background(LinearGradient(colors: [Color(hex: "DDE6E2"), Color(hex: "C9D3E0")], startPoint: .top, endPoint: .bottom))
                            .clipShape(RoundedRectangle(cornerRadius: 2)).frame(height: proxy.size.height * 0.74)
                        HStack { Spacer(minLength: 0); Text("12.07").font(LTFont.face(.caveatBold, max(10, w * 0.09))) }
                        Spacer(minLength: 0)
                    }.padding(w * 0.06)
                }
            }
            if groupShadow { core.shadow(color: .black.opacity(0.35), radius: 14, y: 12) } else { core }
        }
    }

    /// 写真らしい JPEG(グラデーション + 細かい 模様)
    static func photoJPEG(width: Int, height: Int) -> Data? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let colors = [UIColor(red: 0.95, green: 0.55, blue: 0.3, alpha: 1).cgColor, UIColor(red: 0.2, green: 0.35, blue: 0.7, alpha: 1).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            var rng = SeededRandom(seed: 38)
            for _ in 0..<400 {
                let x = CGFloat(rng.next() % UInt64(width)), y = CGFloat(rng.next() % UInt64(height))
                UIColor(white: CGFloat(rng.next() % 100) / 100, alpha: 0.5).setFill()
                ctx.fill(CGRect(x: x, y: y, width: CGFloat(10 + rng.next() % 120), height: CGFloat(10 + rng.next() % 120)))
            }
        }
        return img.jpegData(compressionQuality: 0.9)
    }

    /// JPEG を RGBA8 に ひらく
    static func pixels(_ data: Data) -> (width: Int, height: Int, bytes: [UInt8])? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (w, h, bytes)
    }
}
