import SwiftUI
import ImageIO

// v164:カードを 描く → JPEG → サーバーに 上げる → シェアシート。上げるのに 3秒を こえたり 失敗したら 待たずに シェアを つづける。

/// SwiftUI の View を 1200×630 の JPEG に する(ImageRenderer・scale 1)
@MainActor enum ShareCardRendererV164 {
    static func jpeg<V: View>(_ view: V, maxBytes: Int = ShareCardRulesV164.maxBytes) -> Data? {
        let r = ImageRenderer(content: view)
        r.scale = 1
        r.isOpaque = true
        r.proposedSize = ProposedViewSize(width: ShareCardRulesV164.width, height: ShareCardRulesV164.height)
        guard let img = r.uiImage else { return nil }
        for q in stride(from: 0.85, through: 0.45, by: -0.1) {
            if let d = img.jpegData(compressionQuality: q), d.count <= maxBytes { return d }
        }
        return nil
    }
    /// F-F-10:描く 所(ImageRenderer)は メインの まま、JPEG に する 所だけ 外で(画面を 止めない)
    static func jpegOffMain<V: View>(_ view: V, maxBytes: Int = ShareCardRulesV164.maxBytes) async -> Data? {
        let r = ImageRenderer(content: view)
        r.scale = 1
        r.isOpaque = true
        r.proposedSize = ProposedViewSize(width: ShareCardRulesV164.width, height: ShareCardRulesV164.height)
        guard let img = r.uiImage else { return nil }
        return await Task.detached(priority: .utility) { encode(img, maxBytes: maxBytes) }.value
    }
    nonisolated static func encode(_ img: UIImage, maxBytes: Int) -> Data? {
        for q in stride(from: 0.85, through: 0.45, by: -0.1) {
            if let d = img.jpegData(compressionQuality: q), d.count <= maxBytes { return d }
        }
        return nil
    }
    /// JPEG の 幅・高さ(確かめ用)
    static func pixelSize(of jpeg: Data) -> CGSize? {
        guard let s = CGImageSourceCreateWithData(jpeg as CFData, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return CGSize(width: w, height: h)
    }
}

extension LattagInvite {
    /// 招待の カードを 上げる(本人だけ・JPEG・1200×630・400KB 以下)。上書き
    static func uploadCard(code: String, jpeg: Data) async -> Bool {
        guard isValid(code: code) else { return false }
        return (try? await LattagAPI.call("PUT", "/v1/invites/\(code)/card", raw: jpeg, contentType: "image/jpeg")) != nil
    }
}

@MainActor enum InviteCardShareV164 {
    /// 同じ 日・同じ 名前・同じ コードで 上げ ずみの もの(アプリを 閉じるまで)。日付が かわると 描きなおす
    private static var uploaded = Set<String>()

    /// 友だちの カード(名前入り)を 描いて 上げる。`budget` 秒を こえたり 失敗したら そのまま 戻る(サーバーは 固定の 絵を 出す)
    @discardableResult
    static func upload(name: String, link: URL, now: Date = Date(), budget: TimeInterval = ShareCardRulesV164.uploadBudget) async -> Bool {
        guard SocialBackend.isAPI, let code = ShareCardRulesV164.code(from: link) else { return false }
        let day = Calendar.current.startOfDay(for: now).timeIntervalSince1970
        let key = "\(code)|\(name)|\(Int(day))"
        if uploaded.contains(key) { return true }
        let ok = await withTaskGroup(of: Bool.self) { g in
            g.addTask { @MainActor in
                let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let data = await ShareCardRendererV164.jpegOffMain(LockCardV164(name: n.isEmpty ? nil : n, shared: now)) else { return false }
                return await LattagInvite.uploadCard(code: code, jpeg: data)
            }
            g.addTask { try? await Task.sleep(nanoseconds: UInt64(budget * 1_000_000_000)); return false }
            let first = await g.next() ?? false
            g.cancelAll()
            return first
        }
        if ok { uploaded.insert(key) }
        return ok
    }

    /// F-D-03:direct と story の 両方の コードに カードを 上げる(同時に・同じ 予算の 中で)。SNS に わたる story の リンクにも v164 の カード
    static func uploadBoth(name: String, direct: URL, story: URL) async {
        async let a = upload(name: name, link: direct)
        async let b = upload(name: name, link: story)
        _ = await (a, b)
    }
}

/// 押した ボタンに 小さく 読みこみ中を 出す(押せなく する)
struct ShareBusyV164: ViewModifier {
    var busy: Bool
    func body(content: Content) -> some View {
        content
            .opacity(busy ? 0.55 : 1)
            .overlay { if busy { ProgressView().controlSize(.small).tint(.white) } }
            .allowsHitTesting(!busy)
            .animation(.easeOut(duration: 0.15), value: busy)
            .accessibilityValue(busy ? "じゅんびしています" : "")
    }
}
extension View {
    func shareBusyV164(_ busy: Bool) -> some View { modifier(ShareBusyV164(busy: busy)) }
}
