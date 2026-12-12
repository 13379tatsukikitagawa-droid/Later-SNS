import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// 「# じぶんで書く」:日本語の変換中は text に さわらない・英語・絵文字で 打てる・キーボードで 高さが かわっても 欄が つくりなおされない。
/// 本物の キーボードで 日本語を 打つ 確認は LaterUITests/TagInputUITests(ソフトウェア キーボードが 出る 時だけ)
@MainActor @Suite(.serialized)
struct TagInputIMETests {
    private func findField(_ v: UIView) -> UITextField? {
        if let f = v as? UITextField { return f }
        for s in v.subviews { if let f = findField(s) { return f } }
        return nil
    }
    private func makeWindow(size: CGSize, _ root: some View) -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let w = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        w.frame = CGRect(origin: .zero, size: size)
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: root)
        w.makeKeyAndVisible()
        return w
    }
    private func settle(_ s: Double = 0.5) async { try? await Task.sleep(for: .seconds(s)) }

    // MARK: 欄ひとつ(IMESafeTagField)

    final class Box { var text = ""; var commits = 0 }
    /// 欄が 出るまで 0.1秒ごとに 見る(重い 時でも 0.5秒 1回で 決めない ・ 見つからなければ 落とさず 失敗に する)
    private func hostField(_ box: Box) async throws -> (UIWindow, UITextField) {
        let w = makeWindow(size: CGSize(width: 390, height: 300), IMESafeTagField(text: Binding(get: { box.text }, set: { box.text = $0 }), focused: .constant(false)) { box.commits += 1 })
        await settle()
        var f = findField(w)
        for _ in 0..<30 where f == nil { await settle(0.1); f = findField(w) }
        return (w, try #require(f))
    }
    private func type(_ f: UITextField, _ s: String) { f.insertText(s); f.sendActions(for: .editingChanged) }

    @Test func 変換中は_text_にさわらない_確定したら_入る() async throws {
        let box = Box(); let (w, f) = try await hostField(box); defer { w.isHidden = true }
        f.setMarkedText("にほん", selectedRange: NSRange(location: 3, length: 0))
        let composing = f.markedTextRange != nil
        f.sendActions(for: .editingChanged)                               // 変換中の 通知
        if composing { #expect(box.text == "", "変換中に text を かきかえた"); #expect(f.markedTextRange != nil, "変換中に こわした") }
        f.unmarkText(); f.sendActions(for: .editingChanged)                 // 確定
        #expect(f.text == "にほん"); #expect(box.text == "にほん")
    }

    @Test func 日本語_英語_絵文字で打てる() async throws {
        let box = Box(); let (w, f) = try await hostField(box); defer { w.isHidden = true }
        type(f, "あさ"); #expect(box.text == "あさ")
        type(f, "ひ"); #expect(box.text == "あさひ")
        f.text = ""; type(f, "hello"); #expect(box.text == "hello")
        f.text = ""; type(f, "😀🎉"); #expect(box.text == "😀🎉"); #expect(f.text == "😀🎉")
        f.text = ""; type(f, "👨‍👩‍👧と"); #expect(box.text == "👨‍👩‍👧と", "つなぎ字の 絵文字が こわれた")
    }

    @Test func シャープと空白は_確定したあとで消す_全角は半角に_10文字まで() async throws {
        let box = Box(); let (w, f) = try await hostField(box); defer { w.isHidden = true }
        type(f, "#あ い　う"); #expect(box.text == "あいう"); #expect(f.text == "あいう")
        f.text = ""; type(f, "ＡＢＣ１２３"); #expect(box.text == "ABC123")
        f.text = ""; type(f, "あいうえおかきくけこさしす"); #expect(box.text == "あいうえおかきくけこ")
        f.text = ""; type(f, String(repeating: "😀", count: 14)); #expect(box.text == String(repeating: "😀", count: 10), "絵文字を 10こで 切れない")
    }

    @Test func 改行_は_変換中なら_通し_そうでなければ_追加() async throws {
        let box = Box(); let (w, f) = try await hostField(box); defer { w.isHidden = true }
        type(f, "あ")
        #expect(f.delegate?.textFieldShouldReturn?(f) == false)            // 追加(キーボードは 閉じない)
        #expect(box.commits == 1)
    }

    // MARK: 画面ぜんたい(TagScreenV134)

    private struct Host: View {
        @State var tags: [String] = []
        var body: some View { TagScreenV134(left: 3, tags: $tags, placeProvider: CapturePlaceProvider()) }
    }
    private func postKeyboard(height: CGFloat, screen: CGFloat) {
        let end = CGRect(x: 0, y: screen - height, width: 390, height: height)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: end)])
    }

    @Test func キーボードの高さが_かわっても_欄は_つくりなおされない() async throws {
        let w = makeWindow(size: CGSize(width: 390, height: 844), Host())
        defer { w.isHidden = true }
        await settle(0.8)
        let f0 = try #require(findField(w))
        f0.becomeFirstResponder()
        // キーボードが 出る(336pt)→ 予測変換の 帯で 高く(+44pt)→ もどる → 小さい 画面(SE)ぐらいまで せまく なる
        for h in [336.0, 380.0, 336.0, 520.0, 300.0] {
            postKeyboard(height: h, screen: 844)
            w.frame = CGRect(x: 0, y: 0, width: 390, height: 844 - h)
            w.rootViewController?.view.setNeedsLayout(); w.layoutIfNeeded()
            await settle(0.3)
            let f = try #require(findField(w))
            #expect(f === f0, "高さ \(h) で 欄が つくりなおされた(変換中の 字が きえる)")
            #expect(f.isFirstResponder, "高さ \(h) で フォーカスが はずれた")
        }
    }

    @Test func 流れる候補の段数は_高さで_へる_欄の画面は_かえない() {
        #expect(TagLayoutRules.rows(forHeight: 700, hasTags: false) == 3)
        #expect(TagLayoutRules.rows(forHeight: 700, hasTags: true) == 3)
        // 段階49:書く 箱が 大きく なった(撮る ボタンは 箱の 中 ・ 下の ボタンは なし)。箱 156(字 30)
        #expect(TagLayoutRules.rows(forHeight: 560, hasTags: false) == 3)
        #expect(TagLayoutRules.rows(forHeight: 560, hasTags: true) == 2)       // タグを えらぶと 箱が のびる → 1段 へる
        #expect(TagLayoutRules.rows(forHeight: 500, hasTags: false) == 2)
        #expect(TagLayoutRules.rows(forHeight: 380, hasTags: false) == 1)
        #expect(TagLayoutRules.rows(forHeight: 250, hasTags: false) == 1)      // F-C-06:0段には しない(お題 1行 ・ 日付を かくして 1段)
        var last = 4
        for h in stride(from: 800.0, through: 200.0, by: -20.0) {             // 高さが へる ほど 段は へる(ふえない)
            let n = TagLayoutRules.rows(forHeight: h, hasTags: false); #expect(n <= last); last = n
        }
    }

    @Test func タグは_3つまで_のルールは_そのまま() {
        var tags: [String] = []
        #expect(TagRules.maxCount == 3)
        for w in ["あ", "い", "う"] { #expect(TagRules.add(w, to: &tags) == .added) }
        #expect(TagRules.add("え", to: &tags) == .full)
        #expect(tags.count == 3)
        #expect(TagRules.add("あ", to: &tags) == .alreadyThere)
    }
}
