import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

// 段階6(F-Z-01 ・ F-Z-02 ・ F-Z-19 ・ F-A-03 ・ F-E-08 ・ F-F-18):書体と 文字サイズ

@MainActor
private func render(_ view: some View, size: DynamicTypeSize = .large) -> (size: CGSize, png: Data) {
    let r = ImageRenderer(content: view.fixedSize().environment(\.dynamicTypeSize, size))
    r.scale = 2
    guard let img = r.uiImage, let png = img.pngData() else { return (.zero, Data()) }
    return (img.size, png)
}

@MainActor
@Suite struct Stage06TypeTests {
    static let sample = "Lattag 撮って招待 0123 @tatsuki_1130"

    @Test("本文の 入口(LTFont.ui)は ふつうの 大きさで 前の .system(size:weight:) と 画素まで 同じ", arguments: [
        (CGFloat(11), Font.Weight.semibold), (12.5, .bold), (14, .heavy), (15, .semibold), (17, .bold), (17.5, .heavy), (22, .black), (30, .black),
        (7.5, .heavy), (8.5, .bold), (9.5, .heavy), (10.5, .heavy), (11.5, .heavy), (12.5, .semibold), (13.5, .heavy), (14.5, .bold), (15.5, .heavy), (16.5, .heavy), (17.5, .bold),
    ])
    func uiMatchesSystemAtDefault(size: CGFloat, weight: Font.Weight) {
        LTTypeScale.$override.withValue(.large) { uiMatches(size: size, weight: weight) }
    }
    private func uiMatches(size: CGFloat, weight: Font.Weight) {
        let old = render(Text(Self.sample).font(.system(size: size, weight: weight)))
        let new = render(Text(Self.sample).font(LTFont.ui(size, weight: weight)))
        #expect(old.size == new.size, "\(size)pt の 大きさが ちがう \(old.size) / \(new.size)")
        #expect(old.png == new.png, "\(size)pt の 見た目が ちがう")
    }

    @Test("ラベル(数字の 幅を そろえる)と SF Mono も ふつうの 大きさで 前と 同じ")
    func labelAndMonoMatch() { LTTypeScale.$override.withValue(.large) { labelAndMono() } }
    private func labelAndMono() {
        #expect(render(Text("09:41 ・ 3/3").font(.system(size: 12, weight: .heavy).monospacedDigit())).png
                == render(Text("09:41 ・ 3/3").font(LTFont.label(12))).png)
        #expect(render(Text("OSA-7K2Q").font(.system(size: 13, weight: .bold, design: .monospaced))).png
                == render(Text("OSA-7K2Q").font(LTFont.ui(13, weight: .bold, design: .monospaced))).png)
        #expect(render(Text(Self.sample).font(.system(size: 15, weight: .bold))).png == render(Text(Self.sample).font(Typo.ui(700, 15))).png)
    }

    @Test("本文 ・ ボタン ・ ラベルは 文字サイズ AX2 で 大きく なり、上限は AX2(AX5 でも AX2 の 大きさ)")
    func uiGrowsAtAX2() {
        let (normal, label) = LTTypeScale.$override.withValue(.large) {
            #expect(LTTypeScale.scaled(17.5) == 17.5)
            return (render(Text(Self.sample).font(LTFont.ui(12))).size, render(Text("9:41").font(Typo.label(11))).size)
        }
        let ax2 = LTTypeScale.$override.withValue(.accessibilityLarge) {
            for s in [CGFloat(11), 12, 15, 17.5, 22] { #expect(LTTypeScale.scaled(s) > s * 1.4, "\(s)pt が 大きく ならない \(LTTypeScale.scaled(s))") }
            #expect(render(Text(Self.sample).font(LTFont.ui(12))).size.height > normal.height * 1.4)
            #expect(render(Text("9:41").font(Typo.label(11))).size.height > label.height * 1.4)
            return LTTypeScale.scaled(15)
        }
        LTTypeScale.$override.withValue(.accessibilityExtraExtraExtraLarge) { #expect(LTTypeScale.scaled(15) == ax2, "AX2 より 大きく なる") }
        LTTypeScale.$override.withValue(.small) { #expect(LTTypeScale.scaled(15) < 15) }
    }

    @Test("写真の 上の 飾り(スタンプ ・ 手書き ・ 大見出し ・ fixed)は 文字サイズで 大きく しない")
    func decorationStaysFixed() {
        let fonts: [Font] = [LTFont.stamp(10), LTFont.hand(14), LTFont.display(40), LTFont.fixed(13, weight: .bold), LTFont.serif(30), LTFont.mincho(20), Typo.title(28)]
        for f in fonts {
            let normal = LTTypeScale.$override.withValue(.large) { render(Text("'26 12 07 Lattag").font(f)).size }
            let big = LTTypeScale.$override.withValue(.accessibilityLarge) { render(Text("'26 12 07 Lattag").font(f), size: .accessibility2).size }
            #expect(normal == big)
        }
    }

    @Test("v169 の キャプションと テープの 字は 今の まま(文字サイズで 大きく なる ・ 質問4 の ⑥ 待ち)")
    func v169CaptionAndTapeKeepScaling() {
        #expect(render(Text("9:00").font(LTFont.stampV169(11.5)), size: .accessibility2).size.height > render(Text("9:00").font(LTFont.stampV169(11.5))).size.height)
        #expect(render(Text("あしたの9:00").font(LTFont.handV169(13)), size: .accessibility2).size.height > render(Text("あしたの9:00").font(LTFont.handV169(13))).size.height)
    }

    @Test("文字サイズの 上限は accessibility2(ルートと 字の 入口で 同じ)")
    func capIsAX2() { #expect(LTTypeScale.maxSize == .accessibility2 && LTTypeScale.maxCategory == .accessibilityLarge) }

    @Test("入れて いる 書体は 名前で 見つかる(書体は 今の まま)")
    func bundledFacesResolve() {
        for f in [LTFont.Face.barlow, .spaceMono, .yusei, .serif, .serifItalic, .mincho, .caveat, .caveatBold, .klee] {
            #expect(LTFont.has(f), "\(f.rawValue) が ない")
        }
    }
}

// MARK: - ソースを 見張る(F-Z-01 字の 入口 ・ F-Z-19 シートの 高さ)

@Suite struct Stage06TypeSourceTests {
    /// 書体の 名前を 書いて よい ファイル(アプリ = LTTheme、ウィジェット = WFont、v164 の カードは 変えない)
    static let faceFiles: Set<String> = ["DesignSystem/LTTheme.swift", "Shared/LattagWidgetSnapshot.swift", "Today/V164/ShareCardViewsV164.swift"]

    private func code(_ files: [(path: String, lines: [String])]) -> [(path: String, line: String)] {
        files.flatMap { f in f.lines.filter { !Stage03aSource.isCommentLine($0) }.map { (f.path, Stage03aSource.codePart($0)) } }
    }

    @Test("書体の 名前(.custom ・ UIFont(name:))は LTFont と WFont の 1か所だけ")
    func faceNamesOnlyInEntries() {
        guard Stage03aSource.available else { return }
        let files = Stage03aSource.swiftFiles()
        #expect(files.count > 100)
        let bad = code(files).filter { !Self.faceFiles.contains($0.path) && ($0.line.contains(".custom(") || $0.line.contains("UIFont(name:")) }
        #expect(bad.isEmpty, "書体を 直接 書いて いる: \(bad.prefix(8).map { "\($0.path): \($0.line.trimmingCharacters(in: .whitespaces).prefix(80))" })")
    }

    @Test("Typo と LF は LTFont を 指す だけ(字の 中身を 2か所に 書かない)")
    func typoForwardsToLTFont() throws {
        guard Stage03aSource.available else { return }
        let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Theme/LaterFont.swift"), encoding: .utf8)
        let lines = text.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart)
        #expect(!lines.contains { $0.contains(".system(") || $0.contains(".custom(") || $0.contains("UIFont(") })
    }

    @Test("ウィジェットの 字は WFont から(.system(size:) を 直接 書かない)")
    func widgetsUseWFont() {
        guard Stage03aSource.available else { return }
        let widget = Stage03aSource.swiftFiles().filter { $0.path.hasPrefix("LaterWidget/") }
        #expect(!widget.isEmpty)
        let bad = code(widget).filter { !Stage03aSource.matches(#"(?<!WFont)\.system\(size:"#, in: $0.line).isEmpty || $0.line.contains(".custom(") }
        #expect(bad.isEmpty, "\(bad.prefix(5).map(\.path))")
    }

    @Test("字の 入口を 通らない .system(size:) は ふやさない(のこりは RawFontBaseline.txt の 数まで)")
    func rawSystemFontsOnlyShrink() throws {
        guard Stage03aSource.available else { return }
        let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent("LaterTests/RawFontBaseline.txt"), encoding: .utf8)
        var baseline: [String: Int] = [:]
        for line in text.components(separatedBy: "\n") where !line.hasPrefix("#") && !line.isEmpty {
            let p = line.components(separatedBy: "\t")
            if p.count == 2, let n = Int(p[1]) { baseline[p[0]] = n }
        }
        var over: [String] = []
        for f in Stage03aSource.swiftFiles() where f.path != "DesignSystem/LTTheme.swift" && f.path != "Shared/LattagWidgetSnapshot.swift" {
            var n = 0
            for line in f.lines where !Stage03aSource.isCommentLine(line) { n += Stage03aSource.matches(#"(?<!WFont)\.system\(size:"#, in: Stage03aSource.codePart(line)).count }
            if n > (baseline[f.path] ?? 0) { over.append("\(f.path): \(n) > \(baseline[f.path] ?? 0)") }
        }
        #expect(over.isEmpty, "LTFont.ui(本文 ・ ボタン)か LTFont.fixed(飾り ・ アイコン)を 使う: \(over.prefix(10))")
    }

    @Test("主な 画面(0人 Home ・ 初回設定 ・ プロフィール ・ Trip の 一覧)は 字を ぜんぶ 入口から 出す")
    func mainScreensUseEntries() {
        guard Stage03aSource.available else { return }
        let main = ["Today/V159/ZeroFriendsHomeV159.swift", "Today/V159/PileStageV159.swift", "Today/V169/HeroAndCTAV169.swift", "Today/V134/HomeV134View.swift",
                    "Onboarding/V64/OnboardingV64View.swift", "Onboarding/V64/OnboardingV64Parts.swift", "Today/V134/ProfileV143.swift", "Today/V161/ProfileCoverV161.swift",
                    "Today/V147/FriendProfileV147.swift", "Today/V64/TripHubView.swift", "Today/V64/TripSettingsV106.swift"]
        let files = Stage03aSource.swiftFiles().filter { main.contains($0.path) }
        #expect(files.count == main.count)
        let bad = code(files).filter { $0.line.contains(".system(size:") }
        #expect(bad.isEmpty, "\(bad.prefix(5).map(\.path))")
    }

    @Test("シートの 高さを 決めうちに しない(.presentationDetents([.height(…)]) は 共通の 部品 SheetFitsContent だけ)")
    func noFixedSheetHeights() {
        guard Stage03aSource.available else { return }
        let bad = code(Stage03aSource.swiftFiles()).filter { $0.path != "Today/V64/SheetFitV104.swift" && $0.line.contains("presentationDetents(") && $0.line.contains(".height(") }
        #expect(bad.isEmpty, "決めうちの シートの 高さ: \(bad.map { "\($0.path): \($0.line.trimmingCharacters(in: .whitespaces).prefix(90))" })")
    }

    @Test("中身を はかる シート:はかる 前は .medium、はかったら 中身 + 下の あき")
    func sheetFitDetents() {
        #expect(SheetFitsContent.detents(measured: 0, extra: 34, allowsLarge: false) == [.medium])
        #expect(SheetFitsContent.detents(measured: 300, extra: 34, allowsLarge: false) == [.height(334)])
        #expect(SheetFitsContent.detents(measured: 300, extra: 34, allowsLarge: true) == [.height(334), .large])
    }
}

// MARK: - F-A-03 ・ F-E-08 ・ F-F-18

@MainActor
@Suite struct Stage06ColorTests {
    private func hex(_ c: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    @Test("F-A-03:初回設定の 色は LTColor(強調 = ライム ・ 日付 = スタンプの オレンジ)")
    func onboardingColorsAreTokens() {
        #expect(hex(OB.accent) == hex(LTColor.lime))
        #expect(hex(OB.date) == hex(LTColor.stamp))
        #expect(hex(OB.bg) == hex(LTColor.bg))
        #expect(hex(OB.sub) == hex(LTColor.ink2))
    }

    @Test("F-A-03:色の 候補に 禁止の 緑が ない")
    func onboardingPaletteHasNoGreen() {
        let all = OB.palette.flatMap { [$0.0, $0.1] }.map(hex)
        #expect(!all.contains { Stage03aColorTests.isBannedGreen($0) }, "\(all)")
        for g in ["61D278", "18FA45", "63DC7B", "239E3C", "24A73E"] { #expect(!all.contains(g)) }
        #expect(OB.palette.count == 6)
    }

    @Test("F-E-08:輪の @ID は 小文字の まま(大文字に しない)")
    func ringIDLowercase() {
        let t = CoverRulesV161.ringText(isMe: true, handle: "tatsuki_1130", sinceYear: 2026)
        #expect(t.contains("@tatsuki_1130") && !t.contains("@TATSUKI"))
    }
}
