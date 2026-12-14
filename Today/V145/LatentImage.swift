// LatentImage.swift — Lattag v145
// 撮った時に1回だけ作る「気配」（6×8 の色）。
// ・9:00 にひらくまで、現像中の画面はこれしか使わない（本物の写真は読みこまない＝形が出ない・軽い・のぞき見できない）
// ・端末の中だけに保存。サーバー・CloudKit には送らない（スキーマも変えない）
// モックの dvGrid（6×8 の平均）と dvPrep(latent)（3次Bスプラインでのばす）と同じ。

import UIKit
import SwiftUI
import CoreGraphics

struct LatentGrid: Codable, Equatable {
    static let cols = 6, rows = 8
    /// 48 マス × RGB（0〜1・sRGB）
    var rgb: [Float]

    init(rgb: [Float]) { self.rgb = rgb }

    /// 撮った直後に、端末の中で作る。photo は向きを直した CGImage（UIImage.imageOrientation を反映してから）
    init?(photo: CGImage) {
        let w = 60, h = 80
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(photo, in: Self.coverRect(imageW: photo.width, imageH: photo.height, w: w, h: h))
        guard let data = ctx.data else { return nil }
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var out = [Float](repeating: 0, count: Self.cols * Self.rows * 3)
        for gy in 0..<Self.rows {
            for gx in 0..<Self.cols {
                var r = 0, g = 0, b = 0
                for yy in 0..<10 {
                    for xx in 0..<10 {
                        let o = ((gy * 10 + yy) * w + gx * 10 + xx) * 4
                        r += Int(px[o]); g += Int(px[o + 1]); b += Int(px[o + 2])
                    }
                }
                let o = (gy * Self.cols + gx) * 3
                out[o] = Float(r) / 25500; out[o + 1] = Float(g) / 25500; out[o + 2] = Float(b) / 25500
            }
        }
        rgb = out
    }

    /// 写真を枠いっぱいに（はみ出しは切る）
    static func coverRect(imageW: Int, imageH: Int, w: Int, h: Int) -> CGRect {
        let s = max(CGFloat(w) / CGFloat(imageW), CGFloat(h) / CGFloat(imageH))
        let dw = CGFloat(imageW) * s, dh = CGFloat(imageH) * s
        return CGRect(x: (CGFloat(w) - dw) / 2, y: (CGFloat(h) - dh) / 2, width: dw, height: dh)
    }

    /// 6×8 を 3次Bスプラインで 60×80 にのばした画像（角も線も出ない）。表示は .interpolation(.high)
    func smoothImage(width: Int = 60, height: Int = 80) -> CGImage? {
        func bs(_ t: Float) -> SIMD4<Float> {
            let t2 = t * t, t3 = t2 * t
            return SIMD4((1 - 3 * t + 3 * t2 - t3) / 6, (4 - 6 * t2 + 3 * t3) / 6, (1 + 3 * t + 3 * t2 - 3 * t3) / 6, t3 / 6)
        }
        var buf = [UInt8](repeating: 255, count: width * height * 4)
        for j in 0..<height {
            let fy = (Float(j) + 0.5) / Float(height) * Float(Self.rows) - 0.5, iy = Int(fy.rounded(.down)), wy = bs(fy - Float(iy))
            for i in 0..<width {
                let fx = (Float(i) + 0.5) / Float(width) * Float(Self.cols) - 0.5, ix = Int(fx.rounded(.down)), wx = bs(fx - Float(ix))
                var c = SIMD3<Float>(repeating: 0)
                for m in 0..<4 {
                    let yy = min(max(iy - 1 + m, 0), Self.rows - 1)
                    for q in 0..<4 {
                        let xx = min(max(ix - 1 + q, 0), Self.cols - 1), o = (yy * Self.cols + xx) * 3
                        c += SIMD3(rgb[o], rgb[o + 1], rgb[o + 2]) * (wy[m] * wx[q])
                    }
                }
                let o = (j * width + i) * 4
                buf[o] = UInt8(clamping: Int((c.x * 255).rounded()))
                buf[o + 1] = UInt8(clamping: Int((c.y * 255).rounded()))
                buf[o + 2] = UInt8(clamping: Int((c.z * 255).rounded()))
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(buf) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// ステップウェッジの最後の色（この写真ができあがった時の平均）
    var finalMean: SIMD3<Float> {
        var m = SIMD3<Float>(repeating: 0)
        for i in 0..<(Self.cols * Self.rows) {
            m += Develop.develop(SIMD3(rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]), t: 1)
        }
        return m / Float(Self.cols * Self.rows)
    }

    /// ウェッジの i 段目（0 始まり）の色：膜 → 最後の色 へ少しずつ
    func wedgeColor(step i: Int, of total: Int) -> Color {
        let f = Float(i + 1) / Float(max(1, total)), c = Develop.veil + (finalMean - Develop.veil) * f
        return Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }
}

/// 端末の中だけに保存（Application Support/latent/<写真のID>.json）。バックアップにも入れない
enum LatentStore {
    private static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("latent", isDirectory: true)
    }
    static func save(_ grid: LatentGrid, id: String) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var url = dir.appendingPathComponent("\(id).json")
        try JSONEncoder().encode(grid).write(to: url, options: [.atomic, .completeFileProtection])
        var v = URLResourceValues(); v.isExcludedFromBackup = true; try? url.setResourceValues(v)
    }
    static func load(id: String) -> LatentGrid? {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent("\(id).json")) else { return nil }
        return try? JSONDecoder().decode(LatentGrid.self, from: d)
    }
    /// 写真が消えた時（24:00 にひらかなかった写真・消した写真）は一緒に消す
    static func remove(id: String) { try? FileManager.default.removeItem(at: dir.appendingPathComponent("\(id).json")) }
}
