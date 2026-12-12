#if DEBUG
import SwiftUI
import AVFoundation
import UIKit

/// 段階40:DEBUG だけ。動画の 部品(ShotVideoView ・ VideoBadge)を 見る 道(`-debugRoute videoshot`)。
/// 見本の 動画は その場で 作る 短い mp4(3.2秒 ・ 色が 流れる 絵)。本番には 入らない。
/// `-debugVideoStory YES` = ストーリーで 見る(1枚の 間 動画が 終わるまで)
struct VideoShotDebugV40: View {
    @State private var sample: (url: URL, poster: UIImage?)?

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            if let sample {
                if UserDefaults.standard.bool(forKey: "debugVideoStory") {
                    StoryV134View(people: [post(sample, id: "a", name: "れな")], onClose: {}, onReply: { _, _ in })
                } else {
                    feed(sample)
                }
            } else {
                ProgressView().tint(.white)
            }
        }
        .preferredColorScheme(.dark)
        .task { if sample == nil { sample = await Self.makeSample() } }
    }

    private func post(_ s: (url: URL, poster: UIImage?), id: String, name: String) -> YesterdayV64Input.Post {
        let captured = Calendar.current.date(byAdding: .hour, value: -17, to: Date())
        var p = YesterdayV64Input.Photo(id: "v\(id)", image: s.poster, time: "16:42", tag: "帰り道", captured: captured, opened: true)
        p.video = .local(s.url, id: "debug-\(id)", durationMs: 3200)
        return .init(id: id, name: name, avatar: nil, photos: [p], published: true, friendID: id)
    }

    private func feed(_ s: (url: URL, poster: UIImage?)) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 小さな 表示の 印
                HStack(spacing: 14) {
                    MilkFilmV134(time: "16:42", width: 96, videoMs: 7000)
                    MilkFilmV134(time: "18:05", width: 62, videoMs: 4400)
                    ZStack(alignment: .bottomTrailing) {
                        Group { if let p = s.poster { Image(uiImage: p).resizable().scaledToFill() } else { LTColor.surface3 } }
                            .frame(width: 86, height: 112).clipped()
                        VideoBadge(durationMs: 9600).padding(6)
                    }.clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }.padding(.horizontal, 16)
                PostV134(post: post(s, id: "a", name: "れな"), onReply: {})
                PostV134(post: post(s, id: "b", name: "あや"), onReply: {})
            }.padding(.top, 60).padding(.bottom, 40)
        }
    }

    /// 3.2秒 ・ 360×480 ・ H.264 の 見本(色が 横に 流れる)。1回 作ったら Caches に のこす
    static func makeSample() async -> (url: URL, poster: UIImage?)? {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("debug-videoshot-v40.mp4")
        if !FileManager.default.fileExists(atPath: url.path) {
            guard await Task.detached(priority: .userInitiated, operation: { write(to: url) }).value else { return nil }
        }
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = true
        let poster = try? await gen.image(at: .zero).image
        return (url, poster.map { UIImage(cgImage: $0) })
    }

    nonisolated private static func write(to url: URL) -> Bool {
        try? FileManager.default.removeItem(at: url)
        let w = 360, h = 480, fps: Int32 = 30, frames = 96
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        for i in 0..<frames {
            while !input.isReadyForMoreMediaData { usleep(2000) }
            guard let pool = adaptor.pixelBufferPool else { return false }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
            guard let pb else { return false }
            CVPixelBufferLockBaseAddress(pb, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                let t = CGFloat(i) / CGFloat(frames)
                ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                ctx.setFillColor(CGColor(red: 1.0, green: 0.48, blue: 0.71, alpha: 1))
                ctx.fill(CGRect(x: -120 + t * CGFloat(w + 120), y: 120, width: 120, height: 240))
                ctx.setFillColor(CGColor(red: 0.43, green: 0.78, blue: 1.0, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: CGFloat(w) - 60 - t * CGFloat(w - 60), y: 300, width: 90, height: 90))
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        return writer.status == .completed
    }
}
#endif
