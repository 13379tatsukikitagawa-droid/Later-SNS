import Foundation
import UIKit
import ImageIO

// 段階82:1対1 の 写真。
//  - 送る 前に 縮める(長い 辺 1440px ・ JPEG 0.8)・ 向きを ピクセルに 入れる ・ Exif ・ XMP ・ IPTC を 取る(位置情報を 出さない)
//    ※ UIImage.jpegData / ImageIO は 何も わたさなくても 小さな Exif を 入れる(段階79 AvatarSyncS79)→ ShotImagePrep.stripMetadata で 取る
//  - 送る:POST /v1/dm/:uid/image(本文 = JPEG ・ X-Client-Msg-Id = 送る 1通の 印 ・ 送れなかったら 同じ 印で もう一度 = 2枚に ならない)
//  - 見る:サーバーが 2人 だけに 出す 10分の 署名つき URL。とった 写真は FeedImageCache(Caches ・ 7日で 消す)に「p-dm-<id>」で 置く

/// 送る 写真の 形(画面を 持たない ・ テストする)
nonisolated enum DirectMessageImagePrep {
    /// 長い 辺(px)と 品質を 順に ためす(上限 `maxBytes` に 入る まで)
    static let steps: [(px: Int, q: Double)] = [(1440, 0.8), (1440, 0.68), (1080, 0.68), (960, 0.6)]
    /// サーバーの 上限(DM_IMAGE_MAX_BYTES = 3MB)より 小さく
    static let maxBytes = 2_500_000

    struct Prepared: Equatable {
        let jpeg: Data
        let w: Int
        let h: Int
    }

    /// えらんだ 写真(HEIC ・ JPEG ・ PNG …)→ 送る JPEG。作れなければ nil
    static func prepare(_ data: Data, maxBytes: Int = DirectMessageImagePrep.maxBytes) -> Prepared? {
        guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(src) > 0 else { return nil }
        for s in steps {
            let opts = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: s.px] as CFDictionary
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts) else { return nil }
            let out = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: s.q] as CFDictionary)
            guard CGImageDestinationFinalize(dest) else { return nil }
            let jpeg = ShotImagePrep.stripMetadata(out as Data)
            if jpeg.count <= maxBytes, !ShotImagePrep.hasExif(jpeg) { return Prepared(jpeg: jpeg, w: cg.width, h: cg.height) }
        }
        return nil
    }

    /// 手元の 写真の 置き場の キー(FeedImageCache の 写真 = p-)
    static func cacheKey(_ messageID: String) -> String { "p-dm-" + messageID.filter { $0.isLetter || $0.isNumber || $0 == "-" } }
}

extension DirectMessages {
    /// 写真の 1通(サーバーの 形 ・ 端末の 形)
    struct WireImage: Decodable, Equatable { let url: String?; let w: Int?; let h: Int? }
    struct Photo: Equatable {
        /// 署名つき URL(10分)。送って いる 間の 手元の 1枚は nil
        var url: URL?
        var w: Int
        var h: Int
    }

    static func photo(_ w: WireImage?) -> Photo? {
        guard let w else { return nil }
        return Photo(url: w.url.flatMap(URL.init(string:)), w: w.w ?? 0, h: w.h ?? 0)
    }

    /// 送って いる 間の 手元の 1通の id(サーバーの id と まざらない)
    static func localID(_ clientID: String) -> String { "local-" + clientID }
    static func isLocal(_ id: String) -> Bool { id.hasPrefix("local-") }

    /// 段階82:写真を 送る(進み具合 0〜1 を 知らせる)。404 = 友だち でない ・ 429 = 送りすぎ ・ 400 / 413 = この 写真は 送れない
    @MainActor static func sendImage(_ p: DirectMessageImagePrep.Prepared, to other: String, clientID: String,
                                     progress: @escaping @MainActor (Double) -> Void = { _ in }) async -> Sent {
        guard isEnabled, !other.isEmpty else { return .failed }
        struct R: Decodable { let id: String?; let createdAt: String?; let image: WireImage? }
        do {
            var req = try await LattagAPI.request("POST", path(other) + "/image", contentType: "image/jpeg", timeout: 60)
            req.setValue(clientID, forHTTPHeaderField: "X-Client-Msg-Id")
            let (data, resp): (Data, URLResponse)
            do { (data, resp) = try await URLSession.shared.upload(for: req, from: p.jpeg, delegate: UploadProgress(progress)) }
            catch { throw LattagAPI.Failure.offline }
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { return imageSent(status: status) }
            guard let r = try? JSONDecoder().decode(R.self, from: data), let id = r.id, let at = r.createdAt else { return .failed }
            progress(1)
            // 送った 写真は ダウンロード しない(送った JPEG を そのまま 手元に 置く)
            _ = await FeedImageCache.store(p.jpeg, key: DirectMessageImagePrep.cacheKey(id))
            return .sent(Message(id: id, senderID: selfID, text: "", createdAt: date(at) ?? Date(), stamp: at,
                                 photo: photo(r.image) ?? Photo(url: nil, w: p.w, h: p.h)))
        } catch { return sent(error: error) }
    }

    /// 写真の 返事の 分け方
    static func imageSent(status: Int) -> Sent {
        switch status {
        case 404: return .gone
        case 429: return .limited
        case 400, 413: return .rejected
        default: return .failed
        }
    }

    /// 写真を 読む(手元 → ダウンロード)。読めなければ nil
    static func loadImage(_ m: Message) async -> UIImage? {
        let key = DirectMessageImagePrep.cacheKey(m.id)
        if let c = FeedImageCache.memory(key) { return c }
        if let c = await FeedImageCache.cached(key) { return c }
        guard let url = m.photo?.url else { return nil }
        return await FeedImageCache.fetch(key: key, url: url)
    }
}

/// 写真を 送る 進み具合(URLSession の 裏の 列 → メイン)
private final class UploadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let report: @MainActor (Double) -> Void
    init(_ report: @escaping @MainActor (Double) -> Void) { self.report = report }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        let p = min(0.95, Double(totalBytesSent) / Double(totalBytesExpectedToSend))      // のこり 5% は サーバーの 返事
        let report = self.report
        Task { @MainActor in report(p) }
    }
}
