import SwiftUI
import AVFoundation

// v143:Trip の Recap を 動画(1080×1920 ・ 30fps ・ H.264)に 書き出す。場面ごとに 1枚の 絵を 場面の 長さだけ 見せる(落ちる 動きや 0.07秒ずつの 出方は 入らない)。音楽は つけない。
// 場面の 長さは `RecapSceneV143.seconds`(タイトル 2.2 ・ DAY 1.3 ・ 写真 1.1 ・ みんなの1日 2.3)。おわりの 場面は 動画に 入れない。

enum RecapVideoRulesV143 {
    static let fps = 30
    static let size = CGSize(width: 1080, height: 1920)

    /// 場面ごとの コマ数
    static func frameCounts(_ scenes: [RecapSceneV143]) -> [Int] {
        scenes.map { s in if case .end = s { return 0 }; return max(1, Int((s.seconds * Double(fps)).rounded())) }
    }

    static func totalFrames(_ scenes: [RecapSceneV143]) -> Int { frameCounts(scenes).reduce(0, +) }
}

struct RecapStillV143: View {
    let scene: RecapSceneV143
    let destCode: String
    let name: String
    let range: String
    let people: Int
    let allPhotos: [UIImage]

    var body: some View {
        ZStack {
            switch scene {
            case .title:
                Color.black
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
                    ForEach(Array(allPhotos.prefix(9).enumerated()), id: \.offset) { _, img in Image(uiImage: img).resizable().scaledToFill().frame(height: 213).clipped() }
                }.blur(radius: 14).opacity(0.5)
                VStack(spacing: 8) {
                    Text("LATTAG TRIP RECAP").font(LTFont.ui(13, weight: .heavy)).tracking(2).foregroundStyle(.white.opacity(0.8))
                    Text(destCode).font(LTFont.display(110)).foregroundStyle(.white)
                    Text(name).font(LTFont.ui(28, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(range) · \(people)人").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white.opacity(0.8))
                }.padding(.horizontal, 24)
            case .day(let n, let d):
                LTColor.paper
                VStack(spacing: 10) {
                    Text("DAY").font(LTFont.ui(18, weight: .heavy)).tracking(4).foregroundStyle(LTColor.paperLabel)
                    Text("\(n)").font(LTFont.display(180)).foregroundStyle(LTColor.paperInk)
                    Text({ let f = DateFormatter(); f.dateFormat = "yyyy.MM.dd"; return f.string(from: d) }()).font(LTFont.stamp(20)).foregroundStyle(LTColor.paperInk2)
                }
            case .photo(let p, _):
                Color.black
                VStack(spacing: 0) {
                    Group { if let img = p.image { Image(uiImage: img).resizable().scaledToFill() } else { Color(hex6: 0x2A2A2E) } }
                        .frame(width: 300, height: 400).clipped().clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous)).padding(.top, 14)
                    Text(" ").frame(height: 54)
                }
                .padding(.horizontal, 14).background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous))
                .overlay(alignment: .bottom) {
                    HStack(spacing: 6) { Text(p.takenBy).font(LTFont.ui(14, weight: .heavy)); if !p.place.isEmpty { Text("·"); Text(p.place) } }
                        .font(LTFont.ui(14, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 32).background(Color.black.opacity(0.55), in: Capsule()).padding(.bottom, 10)
                }
            case .grid(let ps, let n):
                Color.black
                VStack(spacing: 14) {
                    Text(n.map { "みんなの\($0)日目" } ?? "みんなの旅").font(LTFont.ui(26, weight: .heavy)).foregroundStyle(.white)
                    RecapGridV143(photos: ps, instant: true).padding(.horizontal, 16)
                }
            case .end:
                Color.black
            }
        }
        .frame(width: 360, height: 640)
        .environment(\.colorScheme, .dark)
    }
}

@MainActor
enum RecapVideoExporterV143 {
    static func export(scenes: [RecapSceneV143], destCode: String, name: String, range: String, people: Int) async -> URL? {
        let size = RecapVideoRulesV143.size
        let counts = RecapVideoRulesV143.frameCounts(scenes)
        let all = scenes.compactMap { s -> UIImage? in if case .photo(let p, _) = s { return p.image } else { return nil } }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lattag-recap-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)
        var frame = 0
        for (i, scene) in scenes.enumerated() where counts[i] > 0 {
            let image = LTExportImage.uiImage(scale: size.width / 360) {     // 段階26:字は 標準の 大きさ(360pt の 枠から はみ出さない)
                RecapStillV143(scene: scene, destCode: destCode, name: name, range: range, people: people, allPhotos: all)
            }
            guard let image, let buffer = pixelBuffer(from: image, size: size) else { writer.cancelWriting(); return nil }
            for _ in 0..<counts[i] {
                while !input.isReadyForMoreMediaData { try? await Task.sleep(nanoseconds: 5_000_000) }
                guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(RecapVideoRulesV143.fps))) else { writer.cancelWriting(); return nil }
                frame += 1
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        return writer.status == .completed ? url : nil
    }

    private static func pixelBuffer(from image: UIImage, size: CGSize) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &buffer)
        guard let buffer, let cg = image.cgImage else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.setFillColor(UIColor.black.cgColor); ctx.fill(CGRect(origin: .zero, size: size))
        ctx.draw(cg, in: CGRect(origin: .zero, size: size))
        return buffer
    }
}
