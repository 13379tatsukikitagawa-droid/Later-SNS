import Testing
import Foundation
import SwiftUI
import UIKit
@testable import Later_再度

// 段階53(2-A):部品の 土台。LTPressStyle ・ PrimaryButton ・ LTCircleButton / LTCloseButton / LTBackButton ・ LTSheetHeader ・ LTNavBar ・
// .ltSheet ・ LTAvatar ・ LTChip ・ LTLoading / LTEmpty / LTErrorRow ・ LTMotion の 5つ ・ .ltGlass。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage03aSource と 同じ やり方)。

enum Stage53Source {
    static func text(_ rel: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(rel), encoding: .utf8)
    }

    /// 「ファイル<TAB>数」の 一覧(# は コメント)
    static func baseline(_ rel: String) throws -> [String: Int] {
        let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent(rel), encoding: .utf8)
        var out: [String: Int] = [:]
        for line in text.components(separatedBy: "\n") where !line.hasPrefix("#") && !line.isEmpty {
            let p = line.components(separatedBy: "\t")
            if p.count == 2, let n = Int(p[1]) { out[p[0]] = n }
        }
        return out
    }

    /// DesignSystem の 外で、ある 書き方が 何回 あるか(ファイルごと ・ コメントを のぞく)
    static func counts(_ pattern: String) -> [String: Int] {
        var out: [String: Int] = [:]
        for (path, lines) in Stage03aSource.swiftFiles() where !path.hasPrefix("DesignSystem/") {
            var n = 0
            for line in lines where !Stage03aSource.isCommentLine(line) { n += Stage03aSource.matches(pattern, in: Stage03aSource.codePart(line)).count }
            if n > 0 { out[path] = n }
        }
        return out
    }

    /// 画像の (x, y) の 色(0〜255)
    static func pixel(_ image: UIImage, _ x: Int, _ y: Int) -> (Int, Int, Int)? {
        guard let cg = image.cgImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: CGFloat(-x), y: CGFloat(y - cg.height + 1))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }

    static func rgb(_ c: Color) -> (Int, Int, Int) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    static func near(_ a: (Int, Int, Int)?, _ b: (Int, Int, Int), _ tol: Int = 6) -> Bool {
        guard let a else { return false }
        return abs(a.0 - b.0) <= tol && abs(a.1 - b.1) <= tol && abs(a.2 - b.2) <= tol
    }
}

@MainActor
@Suite("段階53 部品の 土台")
struct Stage53DesignSystemTests {

    // MARK: 押した 時

    @Test("押した 時の 大きさ:button 0.97 ・ card 0.95 ・ icon 0.92 ・ ledge は 縮まず しずむ")
    func pressScales() {
        typealias R = LTPressRules
        #expect(R.scale(.button, pressed: true, reduceMotion: false) == 0.97)
        #expect(R.scale(.card, pressed: true, reduceMotion: false) == 0.95)
        #expect(R.scale(.icon, pressed: true, reduceMotion: false) == 0.92)
        let ledge = LTPressStyle.Kind.ledge(face: LTColor.lime, ledge: LTColor.limeLo)
        #expect(R.scale(ledge, pressed: true, reduceMotion: false) == 1)
        #expect(R.sink(ledge, pressed: true, reduceMotion: false) == 4)            // 段 6 の うち 2 を のこす
        #expect(R.sink(.ledge(face: LTColor.ink, ledge: LTColor.ink3, depth: 4), pressed: true, reduceMotion: false) == 2)
        #expect(R.sink(ledge, pressed: false, reduceMotion: false) == 0)
        #expect(R.sink(.card, pressed: true, reduceMotion: false) == 0)
        for k in [LTPressStyle.Kind.button, .card, .icon, ledge] {
            #expect(R.scale(k, pressed: false, reduceMotion: false) == 1)
        }
    }

    @Test("視差効果を減らす:縮まず ・ しずまず、不透明度 だけ(0.3秒)")
    func pressReduceMotion() {
        typealias R = LTPressRules
        let ledge = LTPressStyle.Kind.ledge(face: LTColor.lime, ledge: LTColor.limeLo)
        for k in [LTPressStyle.Kind.button, .card, .icon, ledge] {
            #expect(R.scale(k, pressed: true, reduceMotion: true) == 1)
            #expect(R.sink(k, pressed: true, reduceMotion: true) == 0)
        }
        #expect(R.opacity(pressed: true, reduceMotion: true) < 1)
        #expect(R.opacity(pressed: true, reduceMotion: false) == 1)
        #expect(R.opacity(pressed: false, reduceMotion: true) == 1)
        #expect(R.animation(reduceMotion: true) == LTMotion.reduced)
        #expect(R.animation(reduceMotion: false) == LTMotion.tap)
    }

    @Test("振動は 押された 時(action)に 1回:段階83 で action → 何も 鳴らさなかった 時 だけ tap ・ nil なら action だけ ・ 既定は tap")
    func pressHapticOnce() {
        var log: [String] = []
        var serial = 0
        LTPressRules.fire(haptic: .tap, serial: { serial }, play: { log.append("haptic:\($0)") }) { log.append("action") }
        #expect(log == ["action", "haptic:\(LTHaptics.Moment.tap)"])
        log = []
        LTPressRules.fire(haptic: .tap, serial: { serial }, play: { log.append("haptic:\($0)") }) { serial += 1; log.append("action") }
        #expect(log == ["action"])
        log = []
        LTPressRules.fire(haptic: nil, serial: { serial }, play: { log.append("haptic:\($0)") }) { log.append("action") }
        #expect(log == ["action"])
        #expect(LTPressStyle().haptic == .tap)
        #expect(LTPressStyle(.card, haptic: nil).haptic == nil)
        #expect(LTPressStyle.lt(.icon).kind == .icon)
        #expect(PrimaryButtonStyle().haptic == .tap)
    }

    @Test("指が さわった 瞬間には 鳴らさない(取り消した 押し ・ スクロールで 鳴らない):isPressed では なく action で 鳴らす")
    func pressHapticNotOnTouchDown() {
        // 形は PrimitiveButtonStyle(action を 包める 形)。ButtonStyle の isPressed は 取り消した 押しでも true に なる
        let styles: [any PrimitiveButtonStyle] = [LTPressStyle(), LTPressStyle.lt(.card), PrimaryButtonStyle()]
        #expect(styles.count == 3)
        for rel in ["DesignSystem/LTPress.swift", "DesignSystem/LTButtons.swift"] {
            guard let src = Stage53Source.text(rel) else { continue }
            let code = src.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
            #expect(!code.contains("onChange(of: pressed"), "\(rel):isPressed の 変化で 鳴らして いる")
            #expect(!code.contains("onChange(of: configuration.isPressed"), "\(rel):isPressed の 変化で 鳴らして いる")
            #expect(code.contains("LTPressRules.fire(haptic: haptic) { configuration.trigger() }"), "\(rel):action で 鳴らして いない")
        }
    }

    // MARK: 主ボタン

    @Test("主ボタン:regular 56 ・ 角丸 18 / hero 62 ・ カプセル ・ どちらも BeReal の ボタンの 字(15 太字)・ 字間 0(S118H)")
    func primarySizes() {
        #expect(PrimaryButtonSize.regular.height == 56)
        #expect(PrimaryButtonSize.regular.cornerRadius == LTRadius.button)
        #expect(PrimaryButtonSize.regular.fontSize == LTText.button.size)
        #expect(PrimaryButtonSize.regular.tracking == 0)
        #expect(PrimaryButtonSize.hero.height == 62)
        #expect(PrimaryButtonSize.hero.cornerRadius == PrimaryButtonSize.hero.height / 2)
        #expect(PrimaryButtonSize.hero.fontSize == LTText.button.size)
        #expect(PrimaryButtonSize.hero.tracking == 0)
        for s in PrimaryButtonSize.allCases { #expect(s.height >= LTSpacing.minTap) }
    }

    @Test("主ボタンの 色は トークン だけ:ライム = lime + limeInk ・ 白 = ink + bg ・ 灰 = surface3 + ink")
    func primaryColors() {
        #expect(PrimaryButtonStyle.face(.lime) == LTColor.lime)
        #expect(PrimaryButtonStyle.ink(.lime) == LTColor.limeInk)
        #expect(PrimaryButtonStyle.face(.white) == LTColor.ink)
        #expect(PrimaryButtonStyle.ink(.white) == LTColor.bg)
        #expect(PrimaryButtonStyle.face(.gray) == LTColor.surface3)
        #expect(PrimaryButtonStyle.ink(.gray) == LTColor.ink)
        // 字と 面の コントラスト 4.5:1 以上
        for k in PrimaryButtonKind.allCases {
            #expect(Stage03aInkTests.contrast(PrimaryButtonStyle.ink(k), PrimaryButtonStyle.face(k)) >= 4.5, "\(k)")
        }
    }

    @Test("主ボタン(スナップショット):幅 いっぱい ・ 高さ 56 ・ 面は ライム")
    func primarySnapshot() throws {
        let view = PrimaryButton(title: "載せる") {}.frame(width: 300).padding(20).background(LTColor.bg).environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: view)
        r.scale = 1
        let img = try #require(r.uiImage)
        #expect(abs(img.size.width - 340) < 1)
        #expect(abs(img.size.height - 96) < 1)                       // 56 + 上下 20
        #expect(Stage53Source.near(Stage53Source.pixel(img, 40, 30), Stage53Source.rgb(LTColor.lime)))
        let gray = PrimaryButton(title: "あとで", kind: .gray) {}.frame(width: 300).padding(20).background(LTColor.bg)
        let rg = ImageRenderer(content: gray)
        rg.scale = 1
        let gimg = try #require(rg.uiImage)
        #expect(Stage53Source.near(Stage53Source.pixel(gimg, 40, 30), Stage53Source.rgb(LTColor.surface3)))
    }

    // MARK: 丸い ボタン ・ シート

    @Test("丸い ボタン:見た目 40 ・ 押せる 所 48 ・ アイコンは 大きさ × 0.39")
    func circleButton() throws {
        #expect(LTCircleButton.defaultSize == 40)
        #expect(LTCircleButton.hitSize == 48)
        #expect(LTCircleButton.iconSize(40) == 16)
        #expect(LTCircleButton.iconSize(44) == 17)
        #expect(LTCopy.actionClose == "閉じる")
        let r = ImageRenderer(content: LTCloseButton {}.background(LTColor.bg))
        r.scale = 1
        let img = try #require(r.uiImage)
        #expect(abs(img.size.width - 48) < 1 && abs(img.size.height - 48) < 1)
        let big = ImageRenderer(content: LTCircleButton(systemImage: "ellipsis", label: "メニュー", size: 64) {})
        big.scale = 1
        let bimg = try #require(big.uiImage)
        #expect(abs(bimg.size.width - 64) < 1)                        // 48 より 大きい 時は その 大きさ
    }

    @Test("シートの 形:地は LTColor.sheet(material に しない)・ 角丸 34 ・ 題は BeReal の 見出し(17 太字 ・ S118H)")
    func sheetRules() {
        #expect(LTSheetRules.background == LTColor.sheet)
        #expect(LTSheetRules.cornerRadius == 34)
        #expect(LTSheetHeader.titleSize == LTText.title.size)
        #expect(LTSheetHeader.subtitleSize >= 12)
        #expect(LTNavBar<EmptyView>.height >= LTCircleButton.hitSize)
    }

    @Test("シートの 頭(スナップショット):とじる が あっても 題が 重ならない")
    func sheetHeaderSnapshot() throws {
        let header = LTSheetHeader(title: "友達を招待", subtitle: "リンクを送ると、すぐ友だちになれます") {}.frame(width: 390).background(LTColor.sheet)
        let r = ImageRenderer(content: header)
        r.scale = 1
        let img = try #require(r.uiImage)
        #expect(abs(img.size.width - 390) < 1)
        #expect(img.size.height >= LTCircleButton.hitSize + LTSpacing.m)
    }

    // MARK: 人の 丸

    @Test("人の 丸の 色:frameInitials の 6色 だけ ・ uid から 毎回 同じ ・ いろいろな 色に 分かれる")
    func avatarColors() {
        #expect(LTAvatarRules.palette.count == LTColor.frameInitials.count)
        for (a, b) in zip(LTAvatarRules.palette, LTColor.frameInitials) { #expect(a == b) }
        let ids = (0..<120).map { "uid-\($0)" }
        for id in ids {
            let i = LTAvatarRules.colorIndex(for: id)
            #expect(i >= 0 && i < LTAvatarRules.palette.count)
            #expect(i == LTAvatarRules.colorIndex(for: id))
        }
        #expect(Set(ids.map(LTAvatarRules.colorIndex(for:))).count == LTAvatarRules.palette.count)
        // AvatarHueV147.of と 同じ 計算(FNV-1a)
        var h: UInt32 = 2_166_136_261
        for b in "abc".utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }
        #expect(LTAvatarRules.colorIndex(for: "abc") == Int(h % 6))
        #expect(LTAvatarRules.key(name: "ゆい", id: "") == "ゆい")
        #expect(LTAvatarRules.key(name: "ゆい", id: "u1") == "u1")
    }

    @Test("人の 丸の 頭文字:空白と @ を 外した 1文字目 ・ 英字は 大文字 ・ 空なら 空")
    func avatarInitials() {
        #expect(LTAvatarRules.initial("ゆい") == "ゆ")
        #expect(LTAvatarRules.initial("  tatsuki") == "T")
        #expect(LTAvatarRules.initial("@@kai") == "K")
        #expect(LTAvatarRules.initial("") == "")
        #expect(LTAvatarRules.initial("   ") == "")
        #expect(LTAvatarRules.initial("👍🏽ok") == "👍🏽")
    }

    @Test("頭文字の 地は 白い 字(ink)と 4.5:1 以上")
    func avatarContrast() {
        for c in LTAvatarRules.palette { #expect(Stage03aInkTests.contrast(LTColor.ink, c) >= 4.5) }
    }

    @Test("人の 丸(スナップショット):写真が ない 時は その 人の 色で ぬる ・ 輪の ぶん 大きく なる")
    func avatarSnapshot() throws {
        let r = ImageRenderer(content: LTAvatar(name: "", id: "u7", size: 40))
        r.scale = 1
        let img = try #require(r.uiImage)
        #expect(abs(img.size.width - 40) < 1)
        #expect(Stage53Source.near(Stage53Source.pixel(img, 20, 20), Stage53Source.rgb(LTAvatarRules.color(for: "u7"))))
        let ringed = ImageRenderer(content: LTAvatar(name: "あ", id: "u7", size: 40, ring: .new))
        ringed.scale = 1
        let rimg = try #require(ringed.uiImage)
        #expect(abs(rimg.size.width - 46) < 1)
    }

    // MARK: チップ

    @Test("チップ:tag と status は 高さ 28 ・ filter は 見た目 36 ・ 押せる 所 44")
    func chips() throws {
        #expect(LTChip.height(.tag(hash: TagHashColor.display)) == 28)
        #expect(LTChip.height(.status) == 28)
        #expect(LTChip.height(.filter(selected: true)) == 36)
        #expect(LTChip.hitHeight(.filter(selected: false)) == LTSpacing.minTap)
        #expect(TagChip(text: "朝").hashColor == LTColor.stamp)        // 前の 名前は そのまま 使える
        let r = ImageRenderer(content: TagChip(text: "朝型"))
        r.scale = 1
        let img = try #require(r.uiImage)
        #expect(abs(img.size.height - 28) < 1)
        let f = ImageRenderer(content: LTChip("すべて", style: .filter(selected: true)))
        f.scale = 1
        let fimg = try #require(f.uiImage)
        #expect(abs(fimg.size.height - 44) < 1)
    }

    // MARK: 空 ・ 読みこみ ・ エラー

    @Test("前の 名前は 新しい 部品の 別名(見た目は 同じ)")
    func oldNamesAreAliases() {
        #expect(ObjectIdentifier(LoadFailedBarV170.self) == ObjectIdentifier(LTErrorRow.self))
        #expect(ObjectIdentifier(LoadingSkeletonV171.self) == ObjectIdentifier(LTLoading.self))
        #expect(ObjectIdentifier(EmptyStateLineV171.self) == ObjectIdentifier(LTEmptyLine.self))
        #expect(ObjectIdentifier(EmptySlotFrameV171<EmptyView>.self) == ObjectIdentifier(LTEmptySlot<EmptyView>.self))
        #expect(LTErrorRow(onRetry: {}).title == "読み込めませんでした")
        #expect(LoadStateRulesV170.retry == LTCopy.actionRetry)
    }

    @Test("空(スナップショット):点線の 枠 ・ コマは 3:4")
    func emptySnapshot() throws {
        let slot = ImageRenderer(content: LTEmptySlot(number: 1).frame(width: 90).background(LTColor.bg))
        slot.scale = 1
        let s = try #require(slot.uiImage)
        #expect(abs(s.size.height - 120) < 1)
        let box = ImageRenderer(content: LTEmpty(text: "まだありません") { PrimaryButton(title: "撮る") {} }.frame(width: 358).background(LTColor.bg))
        box.scale = 1
        let b = try #require(box.uiImage)
        #expect(b.size.height >= 56 + 56)                              // 1行 + ボタン + 上下の あき
        let err = ImageRenderer(content: LTErrorRow {}.frame(width: 358))
        err.scale = 1
        let e = try #require(err.uiImage)
        #expect(e.size.height >= LTSpacing.minTap)                     // ［もう一度］は 44pt
    }

    // MARK: 動き

    @Test("LTMotion の 5つ:tap ・ sheet ・ card ・ reveal ・ list。視差効果を減らす では reduced 1つ")
    func motions() {
        #expect(LTMotion.roles.map(\.name) == ["tap", "sheet", "card", "reveal", "list"])
        #expect(LTMotion.card == LTMotion.spring)
        for role in LTMotion.roles {
            #expect(LTMotion.motion(role.animation, reduceMotion: true) == LTMotion.reduced)
            #expect(LTMotion.motion(role.animation, reduceMotion: false) == role.animation)
        }
    }

    // MARK: 見張り(ふやさない)

    /// DesignSystem の 外に 今 ある ButtonStyle(へらす だけ。新しく 作らない → LTPressStyle を 使う)
    static let legacyButtonStyles: Set<String> = [
        "OnboardingPressStyle", "OBButtonStyle", "OBChipPress", "OBApplePress", "PopPressStyle",
        "PressScaleStyle", "SquishButtonStyle", "PressScaleV147", "HVLedgePress", "HVPress", "TripLedgeButtonStyleV44",
    ]

    @Test("DesignSystem の 外で 新しい ButtonStyle を 作らない(LTPressStyle を 使う)")
    func noNewButtonStyles() {
        guard Stage03aSource.available else { return }
        let pattern = #"\bstruct\s+(\w+)\s*(?:<[^>]*>)?\s*:\s*[^{]*\b(?:Primitive)?ButtonStyle\b"#
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where !path.hasPrefix("DesignSystem/") {
            for line in lines where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                for m in Stage03aSource.matches(pattern, in: code) {
                    let name = (code as NSString).substring(with: m.range(at: 1))
                    if !Self.legacyButtonStyles.contains(name) { found.append("\(path): \(name)") }
                }
            }
        }
        #expect(found.isEmpty, "新しい ButtonStyle: \(found)")
    }

    @Test("生の ばね(.spring()は RawSpringBaseline.txt の 数まで(LTMotion の 名前で 書く)")
    func rawSpringsOnlyShrink() throws {
        guard Stage03aSource.available else { return }
        let base = try Stage53Source.baseline("LaterTests/RawSpringBaseline.txt")
        #expect(!base.isEmpty)
        let now = Stage53Source.counts(#"\.(?:interpolating)?[sS]pring\("#)
        let over = now.filter { $0.value > (base[$0.key] ?? 0) }.map { "\($0.key): \($0.value) > \(base[$0.key] ?? 0)" }.sorted()
        #expect(over.isEmpty, "生の ばねが ふえた: \(over.prefix(10))")
    }

    @Test("生の material は RawMaterialBaseline.txt の 数まで(ガラスは .ltGlass ・ 地は 1色)")
    func rawMaterialsOnlyShrink() throws {
        guard Stage03aSource.available else { return }
        let base = try Stage53Source.baseline("LaterTests/RawMaterialBaseline.txt")
        #expect(!base.isEmpty)
        let now = Stage53Source.counts(#"\.(?:ultraThin|thin|regular|thick|ultraThick)Material\b"#)
        let over = now.filter { $0.value > (base[$0.key] ?? 0) }.map { "\($0.key): \($0.value) > \(base[$0.key] ?? 0)" }.sorted()
        #expect(over.isEmpty, "生の material が ふえた: \(over.prefix(10))")
    }

    @Test(".glassEffect( は DesignSystem の 外で ふやさない(入口は .ltGlass)")
    func glassEntryIsOne() {
        guard Stage03aSource.available else { return }
        let allowed = ["Today/V145/DevelopingView.swift": 2, "Today/V147/PinViewerV147.swift": 1]
        let now = Stage53Source.counts(#"\.glassEffect\("#)
        let over = now.filter { $0.value > (allowed[$0.key] ?? 0) }.map(\.key)
        #expect(over.isEmpty, "生の glassEffect: \(over)")
        if let glass = Stage53Source.text("DesignSystem/LGGlass.swift") {
            // 前の 名前も 同じ 入口(LTGlassModifier)を 通る
            #expect(glass.contains("func lgGlass(radius: CGFloat = 18, interactive: Bool = false, edge: CGFloat = 1.2) -> some View {\n        modifier(LTGlassModifier("))
        }
    }

    @Test(".ltGlass の ふちは 止めた まま(iOS 26 より 前でも Core Motion ・ 30Hz の Timer を 動かさない)・ 傾きで 動くのは .lgGlass だけ")
    func ltGlassEdgeIsStatic() {
        #expect(LGGlassStaticEdge<Capsule>.angle == 210)
        #expect(!LTGlassModifier(shape: Capsule(), interactive: false, edge: 1.2).followsTilt)
        guard let glass = Stage53Source.text("DesignSystem/LGGlass.swift") else { return }
        #expect(glass.contains("func ltGlass<S: InsettableShape>(in shape: S, interactive: Bool = false, edge: CGFloat = 1.2) -> some View {\n        modifier(LTGlassModifier(shape: shape, interactive: interactive, edge: edge, followsTilt: false))"))
        #expect(glass.contains("if followsTilt { LGGlassEdge(shape: shape, width: edge) }\n                    else { LGGlassStaticEdge(shape: shape, width: edge) }"))
        // 止めた ふちは 光の 向き(LGLightDirection)を 見ない
        if let s = glass.range(of: "struct LGGlassStaticEdge"), let e = glass.range(of: "extension LGGlassEdge where", range: s.upperBound..<glass.endIndex) {
            let body = glass[s.lowerBound..<e.lowerBound]
            #expect(!body.contains("LGLightDirection.shared"))
            #expect(!body.contains("light.start()"))
        } else {
            Issue.record("LGGlassStaticEdge が 見つからない")
        }
    }

    @Test("README に 全部の 部品の 名前が ある(波2の 人が 読む 表)")
    func readmeListsEveryPart() throws {
        guard let readme = Stage53Source.text("DesignSystem/README.md") else { return }
        for name in ["LTPressStyle", ".lt(.button)", ".lt(.card)", ".lt(.icon)", ".lt(.ledge", "PrimaryButton", "PrimaryButtonStyle", "LTCircleButton", "LTCloseButton",
                     "LTBackButton", "LTSheetHeader", "LTNavBar", ".ltSheet()", "LTAvatar", "LTAvatarRules", "LTChip", "LTLoading", "LTSpinner", "LTErrorRow",
                     "LTEmpty", "LTEmptySlot", "LTEmptyLine", ".ltGlass", "LTMotion.tap", ".sheet", ".card", ".reveal", ".list", "RawSpringBaseline.txt", "RawMaterialBaseline.txt"] {
            #expect(readme.contains(name), "README に ない: \(name)")
        }
    }
}
