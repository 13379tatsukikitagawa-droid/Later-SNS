// e2e_video.mp4 ・ e2e_video_location.mp4 を 作りなおす 道具(Mac の AVFoundation ・ ffmpeg なし)。
// 720×960 ・ H.264 ・ 15コマ(0.5秒)。2つめは 位置(loci)を 入れた 物(サーバーが 断る ことを 確かめる)
//   cd lattag-server/test/fixtures && swift make_e2e_video.swift e2e_video.mp4 e2e_video_location.mp4
import AVFoundation
import CoreVideo
import Foundation

func make(_ path: String, location: Bool) async throws {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.removeItem(at: url)
    let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
    if location {
        let m = AVMutableMetadataItem()
        m.keySpace = .common; m.key = AVMetadataKey.commonKeyLocation as NSString
        m.value = "+35.6586+139.7454/" as NSString
        w.metadata = [m]
    }
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 720, AVVideoHeightKey: 960,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 200_000, AVVideoMaxKeyFrameIntervalKey: 30, AVVideoAllowFrameReorderingKey: false]])
    input.expectsMediaDataInRealTime = false
    let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 720, kCVPixelBufferHeightKey as String: 960])
    w.add(input)
    w.startWriting(); w.startSession(atSourceTime: .zero)
    for i in 0..<15 {
        while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, ad.pixelBufferPool!, &pb)
        CVPixelBufferLockBaseAddress(pb!, [])
        let base = CVPixelBufferGetBaseAddress(pb!)!.assumingMemoryBound(to: UInt8.self)
        let bpr = CVPixelBufferGetBytesPerRow(pb!)
        for y in 0..<960 { for x in 0..<720 { let p = base + y * bpr + x * 4; p[0] = UInt8((x + i * 8) % 256); p[1] = UInt8(y % 256); p[2] = 200; p[3] = 255 } }
        CVPixelBufferUnlockBaseAddress(pb!, [])
        ad.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
    }
    input.markAsFinished()
    await w.finishWriting()
    if w.status != .completed { throw w.error ?? NSError(domain: "w", code: 1) }
}
try await make(CommandLine.arguments[1], location: false)
try await make(CommandLine.arguments[2], location: true)
