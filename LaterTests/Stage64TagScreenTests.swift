import CoreLocation
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// 段階64:撮る前の キャプション(タグ)画面。ユーザーの スクショ(13:32)の 形の まま 4つ だけ 直す:
/// ① 右上に ♪ 曲 ・ 📍 場所(× と 同じ 丸 ・ 決まって いれば 白く ぬる ・ 場所は 位置が とれなくても 押せる)
/// ② 書く 箱の 上の 白い 光を 消す ③ ライムの 枠は 出さない(UI テスト TagInputUITests で ふちの 色を 見る)
/// ④ 改行(確定した あと)で 入る ・ 変換中は 入らない ・ 流れる 候補は 段の すきまも 押せる ・ 開いたら すぐ キーボード
@MainActor @Suite(.serialized)
struct Stage64TagScreenTests {
    // MARK: ① 右上の 丸

    @Test("右上の ♪ ・ 📍 は × と 同じ 丸(見た目 40 ・ 押せる 所 44 以上)・ 2つ 並べる ・ 白黒の まま")
    func topRightCircles() throws {
        #expect(TagAttachButtonS64.size == LTCircleButton.defaultSize)
        #expect(TagAttachButtonS64.hitSize >= 44)
        guard Stage03aSource.available else { return }
        let tag = try code("Camera/Views/TagScreenV134.swift")
        #expect(tag.contains("TagAttachButtonS64(systemImage: \"music.note\""))
        #expect(tag.contains("TagAttachButtonS64(systemImage: \"mappin\""))
        #expect(tag.contains("\"tag.music\"") && tag.contains("\"tag.place\""))
        #expect(tag.contains("isSet: music != nil") && tag.contains("isSet: place != nil"), "決まって いる 時に 白く ならない")
        // 場所は 位置が とれない 時も 押せる(押せない 形に しない)
        #expect(!tag.contains(".disabled(place == nil)") && !tag.contains(".disabled(placeProvider"))
        // 前の 字 つきの カプセル(曲 | 場所)は のこさない
        #expect(!tag.contains("topItem("))
    }

    @Test("決まって いる 時は 白く ぬった 丸に 黒い 絵 ・ まだ の 時は × と 同じ 暗い 丸")
    func filledWhenSet() throws {
        func ring(_ isSet: Bool) throws -> (r: Int, g: Int, b: Int) {
            let v = TagAttachButtonS64(systemImage: "music.note", isSet: isSet, label: "曲") {}
                .frame(width: 48, height: 48).background(Color.black)
            let renderer = ImageRenderer(content: v)
            renderer.scale = 1
            let cg = try #require(renderer.cgImage)
            var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            px.withUnsafeMutableBytes { buf in
                let ctx = CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            // 丸の 中(まんなかから 左へ 15pt)・ 絵の 外
            let x = cg.width / 2 - 15, y = cg.height / 2, i = (y * cg.width + x) * 4
            return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
        }
        let on = try ring(true), off = try ring(false)
        #expect(min(on.r, on.g, on.b) > 200, "決まって いる のに 白く ない:\(on)")
        #expect(max(off.r, off.g, off.b) < 60, "まだ なのに 明るい:\(off)")
    }

    @Test("場所の 許可:まだ = たのむ ・ ことわった = 設定へ ・ 許可 あり = もう一度 さがす")
    func placeAccess() {
        #expect(PlaceAccessS64(.notDetermined) == .notAsked)
        #expect(PlaceAccessS64(.denied) == .denied)
        #expect(PlaceAccessS64(.restricted) == .denied)
        #expect(PlaceAccessS64(.authorizedWhenInUse) == .allowed)
        #expect(PlaceAccessS64(.authorizedAlways) == .allowed)
        #expect(LTCopy.s64PlaceAllow == "位置情報をつかう")
        #expect(LTCopy.s64PlaceSettings == "設定で位置情報をオンにする")
        #expect(LTCopy.s64PlaceRetry == "もう一度さがす")
    }

    @Test("場所の シート:位置が とれない 時に 許可 / 設定 / もう一度 の ボタンを 出す")
    func placeSheetHasAccessButton() throws {
        guard Stage03aSource.available else { return }
        let sheet = try code("Camera/Views/PlaceSheetV143.swift")
        #expect(sheet.contains("accessButton"))
        #expect(sheet.contains("openSettingsURLString"))
        #expect(sheet.contains("provider.askAgain()"))
    }

    @Test("読み上げ:曲 ・ 場所(決まって いれば 名前も)")
    func attachLabels() {
        #expect(LTCopy.s64TagMusicA11y == "曲をつける")
        #expect(LTCopy.s64TagMusicOn(title: "夜") == "曲。夜")
        #expect(LTCopy.s64TagPlaceA11y == "場所をつける")
        #expect(LTCopy.s64TagPlaceOn(place: "目黒区") == "場所。目黒区")
    }

    // MARK: ② 白い 光

    @Test("書く 箱は 黒い 面 + うすい ふち だけ(白い 光 ・ ぼかし ・ グラデーション なし)")
    func noGlowInField() throws {
        guard Stage03aSource.available else { return }
        let tag = try code("Camera/Views/TagScreenV134.swift")
        for bad in ["EllipticalGradient", "RadialGradient", "LinearGradient", ".blur("] {
            #expect(!tag.contains(bad), "タグ画面に \(bad) が のこって いる")
        }
        #expect(tag.contains(".background(shape.fill(LTColor.surface1))"))
    }

    // MARK: ④ 使いやすさ

    @Test("開いたら すぐ キーボード(0.25秒 待たない ・ 欄が 画面に 入った 時に フォーカス)")
    func focusesRightAway() async throws {
        guard Stage03aSource.available else { return }
        let tag = try code("Camera/Views/TagScreenV134.swift")
        #expect(!tag.contains("asyncAfter(deadline: .now() + 0.25) { focused = true }"))
        #expect(tag.contains("@State private var focused = !TagScreenV134.debugNoFocus"))
        // 欄は 画面に 入った 時に 自分で フォーカスを とる
        let f = IMESafeTagField.FocusingField()
        f.wantsFocus = true
        let w = makeWindow(CGRect(x: 0, y: 0, width: 390, height: 120), Color.black)
        defer { f.resignFirstResponder(); w.isHidden = true }
        w.addSubview(f)
        f.frame = CGRect(x: 0, y: 0, width: 300, height: 48)
        for _ in 0..<20 where !f.isFirstResponder { await settle(0.05) }
        #expect(f.isFirstResponder, "画面に 入っても フォーカスを とらない")
    }

    final class Box { var text = ""; var commits = 0 }

    @Test("改行:変換中は 確定 だけ(タグに しない)・ 確定した あとの 改行で タグに なる ・ 空の 時は 改行キーを 押せない")
    func returnAddsAfterConversion() async throws {
        let box = Box(), handle = IMESafeTagFieldHandle()
        let w = makeWindow(CGRect(x: 0, y: 0, width: 390, height: 200),
                           IMESafeTagField(text: Binding(get: { box.text }, set: { box.text = $0 }), focused: .constant(false),
                                           handle: handle) { box.commits += 1 })
        defer { w.isHidden = true }
        var f: UITextField?
        for _ in 0..<30 where f == nil { await settle(0.1); f = findField(w) }
        let field = try #require(f)
        defer { field.resignFirstResponder() }                     // キーボードを つぎの テストに のこさない
        #expect(field.enablesReturnKeyAutomatically)
        #expect(handle.field === field)
        field.becomeFirstResponder()
        field.setMarkedText("ぶかつ", selectedRange: NSRange(location: 3, length: 0))
        field.sendActions(for: .editingChanged)
        if field.markedTextRange != nil {
            #expect(field.delegate?.textFieldShouldReturn?(field) == true, "変換中の 改行を 止めた(確定 できない)")
            #expect(box.commits == 0, "変換中に タグに した")
            #expect(box.text == "", "変換中に text を かきかえた")
        }
        field.unmarkText(); field.sendActions(for: .editingChanged)
        #expect(box.text == "ぶかつ")
        #expect(field.delegate?.textFieldShouldReturn?(field) == false)   // キーボードは 閉じない
        #expect(box.commits == 1)
    }

    @Test("「追加」・［Shoot］・ 改行は 欄に 見えて いる 字を 読む(変換中は 確定してから ・ 字が きえない)")
    func handleCommitsComposing() async throws {
        let box = Box(), handle = IMESafeTagFieldHandle()
        let w = makeWindow(CGRect(x: 0, y: 0, width: 390, height: 200),
                           IMESafeTagField(text: Binding(get: { box.text }, set: { box.text = $0 }), focused: .constant(false),
                                           handle: handle) { box.commits += 1 })
        defer { w.isHidden = true }
        var f: UITextField?
        for _ in 0..<30 where f == nil { await settle(0.1); f = findField(w) }
        let field = try #require(f)
        defer { field.resignFirstResponder() }
        #expect(IMESafeTagFieldHandle().commitComposing() == nil, "欄が ない のに 何か 返した")
        #expect(handle.commitComposing() == "")
        field.becomeFirstResponder()
        field.setMarkedText("よる ", selectedRange: NSRange(location: 3, length: 0))
        if field.markedTextRange != nil {
            #expect(handle.commitComposing() == "よる")
            #expect(field.markedTextRange == nil)
            #expect(field.text == "よる", "確定 した 字を 整えて いない")
        }
        // 確定の 知らせ(editingChanged)が 来ず 画面の text が 古い 時も、欄に 見えて いる 字を 読む
        field.text = "あさ"
        #expect(box.text != "あさ")
        #expect(handle.commitComposing() == "あさ")
    }

    @Test("流れる 候補:段と 段の すきまも 押せる(見た目は 前と 同じ:まる 44 ・ 上下の あき 16)")
    func marqueeRowsLeaveNoDeadGap() {
        #expect(TagLayoutRules.rowSpacing == 0)
        #expect(TagLayoutRules.marqueeRow - 44 == 16)
        #expect(TagLayoutRules.marqueeHeight(rows: 3) == 3 * TagLayoutRules.marqueeRow)
        // SE + キーボード:タグが あっても 候補は 1段 入る(F-C-06)・ iPhone 16 + キーボードは 2段
        #expect(TagLayoutRules.needed(rows: 1, hasTags: true, compactQuestion: true) <= 381)
        #expect(TagLayoutRules.fitRows(height: 443, header: 260, fallback: 1) == 2)
    }

    @Test("流れる 候補:さわって 止まった 時は 鳴らさない(入った 時の 1回 だけ)")
    func holdIsSilent() throws {
        guard Stage03aSource.available else { return }
        let tag = try code("Camera/Views/TagScreenV134.swift")
        #expect(tag.contains("onHold: {}"))
        #expect(!tag.contains("onHold: { LTHaptics.play(.select) }"))
    }

    @Test("さっきと 同じ(v98):今日の 前の 1枚が あって 何も 入れて いない 時 だけ ・ 3つまで もどす")
    func sameAsBefore() {
        let pick = MusicPick(title: "ねむれない夜に", artist: "a", artworkURL: nil, link: nil, service: .apple)
        let e = LastShotCaption.Entry(day: "x", tags: ["エモい", "帰り道"], music: pick)
        let item = SameAsBeforeS64.item(e, tags: [], music: nil, typing: false)
        #expect(item?.spoken == "さっきと同じ、エモい、帰り道、ねむれない夜に")
        #expect(SameAsBeforeS64.item(e, tags: ["空"], music: nil, typing: false) == nil)
        #expect(SameAsBeforeS64.item(e, tags: [], music: pick, typing: false) == nil)
        #expect(SameAsBeforeS64.item(e, tags: [], music: nil, typing: true) == nil, "書いて いる 時に 出した")
        #expect(SameAsBeforeS64.item(nil, tags: [], music: nil, typing: false) == nil)
        let many = LastShotCaption.Entry(day: "x", tags: ["a", "b", "c", "d"], music: nil)
        #expect(SameAsBeforeS64.tags(many) == ["a", "b", "c"])
        #expect(LTCopy.s64TagSame == "さっきと同じ")
    }

    @Test("ほかの 決まりは そのまま:白黒 ・ Shoot / つけずに撮る ・ タグ 3つまで ・ 撮る ボタンは 箱の 中")
    func otherRulesStay() throws {
        #expect(LTCopy.tagShoot == "撮る")       // 段階77:となりの「つけずに撮る」と そろえて 日本語(英語の 表は "Shoot")
        #expect(LTCopy.tagShootBare == "つけずに撮る")
        #expect(TagRules.maxCount == 3)
        guard Stage03aSource.available else { return }
        let tag = try code("Camera/Views/TagScreenV134.swift")
        for bad in ["LTColor.lime", "limeInk", "Color(red:"] { #expect(!tag.contains(bad)) }
        #expect(!tag.contains("safeAreaInset(edge: .bottom"))
        #expect(tag.components(separatedBy: "ShotButton(").count - 1 == 1)
    }

    @Test("書く 箱と 字は 大きく ・ 0 / 3 は タグ画面に 出さず 撮影画面の タグの 列に 出す")
    func biggerFieldAndCountOnCapture() throws {
        #expect(TagLayoutRules.field >= 156)
        #expect(TagLayoutRules.inputFont >= 30)
        #expect(TagLayoutRules.hash > TagLayoutRules.inputFont)
        #expect(TagLayoutRules.inputHeight >= 44 && TagLayoutRules.inputHeightCompact >= 44)
        // iPhone 16 + キーボード(443):お題 2行の 見積もりでも 箱は 1行に ならない ・ SE は 今の まま 1段 入る
        #expect(!TagLayoutRules.plan(forHeight: 443, hasTags: false).compactQuestion)
        #expect(TagLayoutRules.needed(rows: 1, hasTags: true, compactQuestion: true) <= 381)
        #expect(TagLayoutRules.fieldCompact >= TagLayoutRules.inputHeightCompact + 12 + 8)
        #expect(CaptureScreenV21.tagCountText(2) == "2 / 3")
        #expect(CaptureScreenV21.tagCountText(0) == "0 / 3")
        guard Stage03aSource.available else { return }
        let tag = try code("Camera/Views/TagScreenV134.swift")
        #expect(tag.contains("tagCounter.padding(.bottom, 12)"), "段階69:タグ画面の 左下に 3 / 3 が ない")
        #expect(TagLayoutRules.fullPlaceholder == "3つえらびました")
        #expect(tag.contains("a11yHint: countSpoken"), "数の 読み上げが ない")
        let cam = try code("Camera/Services/CaptureScreenV21.swift")
        #expect(cam.contains("if !tags.isEmpty {"), "撮影画面に タグの 数が ない")
        #expect(cam.contains(".contentTransition(.numericText(value:"))
        #expect(cam.contains("\"capture.tagCount\""))
        // 段階77:数は # ボタンの 右上の 札。ファインダーの カプセルの 列には 置かない(2つ目の タグと ぶつかって 切れた)
        let chips = cam.components(separatedBy: "private var finderChips").last?.components(separatedBy: "static func chipsFitBeside").first ?? ""
        #expect(!chips.contains("tagCount"), "数が カプセルの 列に もどった")
        let hash = cam.components(separatedBy: "private var hashButton").last?.components(separatedBy: "private var flipButton").first ?? ""
        #expect(hash.contains("tagCount") && hash.contains(".accessibilityValue("))
        // 日付の 左に 入らない 時は 1段 上げる(切らない)
        #expect(CaptureScreenV21.chipsFitBeside(contentWidth: 0, besideWidth: 176))
        #expect(CaptureScreenV21.chipsFitBeside(contentWidth: 162, besideWidth: 176))
        #expect(!CaptureScreenV21.chipsFitBeside(contentWidth: 230, besideWidth: 176))
        #expect(CaptureScreenV21.chipsRaise >= 44)
    }

    // MARK: 道具

    private func code(_ path: String) throws -> String {
        let lines = try #require(Stage03aSource.swiftFiles().first { $0.path == path }).lines
        return lines.filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }
    private func findField(_ v: UIView) -> UITextField? {
        if let f = v as? UITextField { return f }
        for s in v.subviews { if let f = findField(s) { return f } }
        return nil
    }
    private func makeWindow(_ frame: CGRect, _ root: some View) -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let w = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        w.frame = frame
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: root)
        w.makeKeyAndVisible()
        return w
    }
    private func settle(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
}

/// 段階69:夜の 封筒の 宛名が 封蝋に かからない ・ 時間の 単位は 英語
struct Stage69NightEnvelopeTests {
    @Test("宛名(2行 + 下の あき)は 封蝋の 下に 入る(k 0.72 〜 1.12 と 夜の k)")
    func addressBelowSeal() {
        for k in [ZeroFriendsLayoutV172.floorK, HomeV134Rules.nightEnvelopeK, 1, ZeroFriendsLayoutV172.maxK] {
            let h = ZeroFriendsLayoutV172.envH * k
            // 1行 = 字 × 1.25 + 罫線の 下の あき 5k。2行の 間 8k、下の あき 18k
            let address = ZeroEnvelopeLayerV172.nameSize(k) * 1.25 + 5 * k + 8 * k + ZeroEnvelopeLayerV172.toSize(k) * 1.25 + 5 * k + 18 * k
            #expect(h - address >= ZeroEnvelopeLayerV172.sealBottom(h: h, k: k), "k=\(k)")
        }
        #expect(HomeV134Rules.nightEnvelopeK >= 0.85)
    }

    @Test("カウントダウンの 単位は h ・ m")
    func englishUnits() {
        #expect(LTCopy.s54UnitH == "h" && LTCopy.s54UnitM == "m")
    }
}

/// 段階70:友だちの 写真に 撮った 場所と 曲が 出る(サーバーの place ・ song を 読む)
@MainActor struct Stage70FeedPlaceSongTests {
    @Test func placeAndSongReachThePost() throws {
        let json = """
        {"posted":[{"id":"s1","owner":{"uid":"u1","name":"Aoi"},"url":"https://x/a","takenAt":"2026-12-08T05:05:00.000Z","tags":["#海"],"place":"渋谷","song":{"id":"123","title":"Lemon","artist":"米津玄師"}},
                   {"id":"s2","owner":{"uid":"u1","name":"Aoi"},"url":"https://x/b","takenAt":"2026-12-08T04:00:00.000Z","place":"","song":null}]}
        """
        let dto = try JSONDecoder().decode(FeedDTO.self, from: Data(json.utf8))
        let posts = FeedBuilder.posts(from: dto, image: { _ in nil })
        let photos = try #require(posts.first).photos
        #expect(photos[0].place == "渋谷")
        #expect(photos[0].music?.title == "Lemon")
        #expect(photos[0].music?.artist == "米津玄師")
        #expect(photos[1].place == nil)
        #expect(photos[1].music == nil)
    }
}
