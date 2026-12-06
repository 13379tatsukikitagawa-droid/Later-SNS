import Testing
import Foundation
import UIKit
import SwiftUI
@testable import Later_再度

// 段階18:シェアカードと Trip の 印(F-F-12 ・ F-F-13 ・ F-Z-16)

private enum Stage18Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
    /// アプリと ウィジェットの Swift(参考の Design/ と テストは のぞく)
    static func appSources() -> [(String, String)] {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        var out: [(String, String)] = []
        for case let u as URL in e where u.pathExtension == "swift" {
            let rel = String(u.path.dropFirst(root.path.count + 1))
            if rel.hasPrefix("Design/") || rel.hasPrefix("LaterTests/") || rel.hasPrefix("LaterUITests/") || rel.contains("node_modules") || rel.hasPrefix("Reference") { continue }
            if let s = try? String(contentsOf: u, encoding: .utf8) { out.append((rel, s)) }
        }
        return out
    }
}

// MARK: F-Z-16 アプリの 中の 印

struct Stage18AppMarkTests {
    @Test("3D の ライムの 玉(HashLensView ・ LensDot ・ HV72Shutter)は のこって いない")
    func noGlossyBallLeft() {
        let files = Stage18Source.appSources()
        guard files.count > 100 else { return }                         // ソースが 手元に ない 時は 見ない
        let banned = ["HashLensView(", "struct HashLensView", "LensDot(", "HV72Shutter"]
        let hits = files.filter { _, s in banned.contains { s.contains($0) } }.map(\.0)
        #expect(hits.isEmpty, "\(hits)")
    }

    @Test("印は アプリアイコンの 平らな 絵(角丸 size × 0.224 ・ continuous)")
    func markIsTheFlatAppIcon() {
        #expect(abs(LTAppMark.cornerRadius(100) - 22.4) < 1e-9)
        #expect(LTAppMark.cornerRadius(34) == 34 * 0.224)
        #expect(UIImage(named: "AppIconShare") != nil)
        guard let src = Stage18Source.text("DesignSystem/LTAppMark.swift") else { return }
        #expect(src.contains("Image(\"AppIconShare\")"))
        #expect(src.contains("style: .continuous"))
    }

    @Test("GOOD MORNING の「撮るとひらく」は 大きな 押せる 印の まま、押すと しずむ")
    func morningButtonSinks() {
        guard let src = Stage18Source.text("Today/V134/MorningNightV134.swift") else { return }
        #expect(src.contains("LTAppMark(size: 84)"))
        #expect(src.contains("LTAppMarkSinkStyle(size: 84)"))
    }

    @Test("サインインの ロゴの 横に「today」を 置かない")
    func noTodayNextToLogo() {
        guard let src = Stage18Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        #expect(!src.contains("Text(\"today\")"))
    }
}

// MARK: F-F-13 Trip の 券

struct Stage18TripPassTests {
    @Test("使われない TripPassView は 消した(呼び先も)")
    func tripPassViewIsGone() {
        let files = Stage18Source.appSources()
        guard files.count > 100 else { return }
        let hits = files.filter { _, s in s.contains("TripPassView(") || s.contains("struct TripPassView") || s.contains("TripPassData") }.map(\.0)
        #expect(hits.isEmpty, "\(hits)")
        // 招待 URL の 決まりは のこす
        #expect(TripKeyLink.key(from: TripKeyLink.url(forKey: "meadow95")) == "meadow95")
    }

    @Test("Trip の QR の カード(InviteQROverlay)の 字は 12pt 以上")
    func inviteQRLabelsAreReadable() {
        guard let all = Stage18Source.text("Today/GroupInvite.swift"),
              let a = all.range(of: "struct InviteQROverlay"), let b = all.range(of: "private func savePassImage", range: a.upperBound..<all.endIndex) else { return }
        let src = String(all[a.lowerBound..<b.lowerBound])
        for small in ["mono(8.5)", "mono(10.5)", "size: 10.5", "mono(8)"] { #expect(!src.contains(small), "\(small)") }
        #expect(!src.contains(".foregroundStyle(.white.opacity(0.6))"))
    }

    @Test("送ると こう 見える(TripInvitePreview)の 字は 12pt 以上 ・ 紙の 上は paperInk2")
    func previewLabelsAreReadable() {
        guard let all = Stage18Source.text("Today/V64/TripSeatsV98.swift"),
              let a = all.range(of: "struct TripInvitePreview"), let b = all.range(of: "struct TripSendButton", range: a.upperBound..<all.endIndex) else { return }
        let src = String(all[a.lowerBound..<b.lowerBound])
        for small in ["label(8)", "label(8.5)", "label(9.5)", "ui(600, 10.5)", "ui(600, 11)"] { #expect(!src.contains(small), "\(small)") }
        #expect(src.contains("LTColor.paperInk2"))
    }

    @Test("Trip の QR は 読める(誤り訂正 H)")
    @MainActor func tripQRReads() throws {
        let link = TripKeyLink.url(forKey: "meadow95")
        let url = try #require(URL(string: link))
        let img = try #require(InviteQR.image(for: url))
        let padded = UIGraphicsImageRenderer(size: CGSize(width: img.size.width + 80, height: img.size.height + 80)).image { c in
            UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: CGSize(width: img.size.width + 80, height: img.size.height + 80)))
            img.draw(at: CGPoint(x: 40, y: 40))
        }
        #expect(StyledQRTests.read(try #require(padded.cgImage)) == link)
    }
}

// MARK: F-F-12 写真の シェアカード

struct Stage18ShareCardTests {
    @Test("写真の シェアカードの 札(ANSWER)は 12pt 以上")
    func answerLabelIsReadable() {
        guard let src = Stage18Source.text("Today/V134/ShareInviteV134.swift") else { return }
        #expect(!src.contains("LTFont.stamp(9)"))
        #expect(src.contains("Text(\"ANSWER\").font(LTFont.stamp(12))"))
    }
}
