// v147 S1:タグの「じぶんで書く」欄(UITextField)。日本語の変換中は text にさわらない(下線つきの字が消えて、ひらがなが入らない不具合の直し方)。
// 原因:SwiftUI の TextField + .onChange で、変換中(marked text)の text を TagRules.clean(NFKC・# と空白を消す・10文字で切る)で書きかえていた。
// 直し方:変換が終わる(markedTextRange == nil)まで、text にさわらない。見本:design/v147/reference/IMESafeTagField.swift
// 段階64:開いた 瞬間に キーボード(欄が 画面に 入った 時に フォーカス ・ 待たない)。
// 「追加」と［Shoot］は 変換中の 字を 確定してから 読む(IMESafeTagFieldHandle)。改行は 今の まま(変換の 確定に 使われた 改行は 通す ・
// 確定した あとの 改行で onCommit)。空の 時は 改行キーを 押せない(何も 起きない 改行を なくす)。

import SwiftUI
import UIKit

struct IMESafeTagField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    var placeholder: String = String(localized: "じぶんで書く")
    /// 段階68:空の 欄に うすい 字で 書いて 見せる 見本(1字ずつ 出て 消える)。placeholder が 空の 時 だけ
    var ghostWords: [String] = []
    /// 段階49:字の 大きさ(タグ画面の 大きな 箱では 大きく)
    var fontSize: CGFloat = 20
    /// 段階49:変換中の 字も ふくめて 欄が 空か(撮る ボタンの 字を かえる だけ。text には さわらない)
    var onRawEmpty: ((Bool) -> Void)? = nil
    /// 段階64:変換中の 字を 確定する 入口(画面の ボタンから)
    var handle: IMESafeTagFieldHandle? = nil
    /// 読み上げの 補足(タグ画面:いま 何個 ・ 3個まで。数の 字は 画面に 出さない)
    var a11yHint: String? = nil
    var onCommit: () -> Void                         // 改行(変換が 確定した あと)/「追加」

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> FocusingField {
        let f = FocusingField()
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        f.attributedPlaceholder = Self.placeholderText(placeholder)
        f.font = .systemFont(ofSize: fontSize, weight: .heavy)
        f.textColor = .white
        f.tintColor = .white                                                // 段階49:白い カーソル(白黒の 画面)
        f.returnKeyType = .done
        f.enablesReturnKeyAutomatically = true                              // 段階64:空の 時は 改行を 押せない(何も 起きない 改行を なくす)
        f.keyboardAppearance = .dark                                     // 暗い 画面なので 暗い キーボード(この 欄だけ。UIAppearance は 使わない)
        f.autocorrectionType = .no
        f.spellCheckingType = .no
        f.setContentHuggingPriority(.required, for: .vertical)          // v148 S1:縦に のびて 大きな 箱に ならない(1行)
        f.setContentCompressionResistancePriority(.required, for: .vertical)
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        f.accessibilityLabel = String(localized: "ハッシュタグを書く")
        f.accessibilityHint = a11yHint
        f.wantsFocus = focused
        f.ghostWords = placeholder.isEmpty ? ghostWords : []
        handle?.field = f
        return f
    }

    func updateUIView(_ f: FocusingField, context: Context) {
        context.coordinator.parent = self
        handle?.field = f
        if f.accessibilityHint != a11yHint { f.accessibilityHint = a11yHint }
        f.wantsFocus = focused
        // 変換中は、外から text を入れない（入れると、変換中の字が消える）
        if f.markedTextRange == nil, f.text != text { f.text = text }
        let ghosts = placeholder.isEmpty ? ghostWords : []
        if f.ghostWords != ghosts { f.ghostWords = ghosts }
        if ghosts.isEmpty, f.placeholder != placeholder { f.attributedPlaceholder = Self.placeholderText(placeholder) }
        if focused, !f.isFirstResponder, f.window != nil { DispatchQueue.main.async { f.becomeFirstResponder() } }
        if !focused, f.isFirstResponder { DispatchQueue.main.async { f.resignFirstResponder() } }
    }

    fileprivate static func placeholderText(_ s: String, alpha: CGFloat = 0.4) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.foregroundColor: UIColor(white: 1, alpha: alpha)])
    }

    /// 段階64:画面に 入った 時に フォーカスを とる(開いて すぐ キーボード。前は 0.25秒 待って いた)
    /// 段階68:空の 間は 見本の ことばを うすい 字で 1字ずつ 書いて 消す(placeholder を 直接 かえる ・ SwiftUI の 画面は 描きなおさない)。
    /// 画面の 外 ・ 字が ある 間は 止める。視差効果を減らす ・ VoiceOver では 1語を 止めて 出す
    final class FocusingField: UITextField {
        var wantsFocus = false
        var ghostWords: [String] = [] { didSet { if ghostWords != oldValue { ghostStep = 0; ghostWord = 0; runGhost() } } }
        private var ghostTimer: Timer?
        private var ghostWord = 0
        private var ghostStep = 0

        private func runGhost() {
            ghostTimer?.invalidate(); ghostTimer = nil
            guard !ghostWords.isEmpty else { return }
            if UIAccessibility.isReduceMotionEnabled || UIAccessibility.isVoiceOverRunning {
                attributedPlaceholder = IMESafeTagField.placeholderText(ghostWords[0], alpha: TagGhostRules.alpha)
                return
            }
            let word = Array(ghostWords[ghostWord % ghostWords.count])
            let f = TagGhostRules.frame(word: word, step: ghostStep)
            attributedPlaceholder = IMESafeTagField.placeholderText(f.text, alpha: TagGhostRules.alpha)
            guard window != nil, (text ?? "").isEmpty else { return }        // 見えない 間は 動かさない
            ghostTimer = Timer.scheduledTimer(withTimeInterval: f.wait, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.ghostStep += 1
                    if self.ghostStep >= TagGhostRules.steps(count: word.count) { self.ghostStep = 0; self.ghostWord += 1 }
                    self.ghostTimer = nil
                    self.runGhost()
                }
            }
        }

        /// 字が 入ったら 止め、空に もどったら 見本を はじめから
        func textDidChangeForGhost() {
            guard !ghostWords.isEmpty else { return }
            let empty = (text ?? "").isEmpty && markedTextRange == nil
            if empty, ghostTimer == nil { ghostStep = 0; runGhost() }
            if !empty { ghostTimer?.invalidate(); ghostTimer = nil }
        }

        override var text: String? { didSet { textDidChangeForGhost() } }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { ghostTimer?.invalidate(); ghostTimer = nil } else if ghostTimer == nil { runGhost() }
            guard wantsFocus, window != nil else { return }
            // 画面を 作って いる 最中に フォーカスを とらない(キーボードの 通知で 画面の 状態が かわる)→ すぐ 次の 回で
            DispatchQueue.main.async { [weak self] in
                guard let self, self.wantsFocus, self.window != nil, !self.isFirstResponder else { return }
                self.becomeFirstResponder()
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: IMESafeTagField
        init(_ p: IMESafeTagField) { parent = p }

        @objc func changed(_ f: UITextField) {
            parent.onRawEmpty?((f.text ?? "").isEmpty)
            (f as? FocusingField)?.textDidChangeForGhost()               // 段階68:打った 時(打鍵では text の didSet が 呼ばれない)
            guard f.markedTextRange == nil else { return }       // 変換中は、なにもしない
            let clean = TagRules.clean(f.text ?? "")
            if clean != f.text { f.text = clean }                // 変換が終わってから、# や空白をけす
            if parent.text != clean { parent.text = clean }
        }
        func textFieldShouldReturn(_ f: UITextField) -> Bool {
            if f.markedTextRange != nil { return true }          // 変換の確定に使われた改行は、そのまま通す
            parent.onCommit(); return false                       // キーボードは閉じない（続けて書ける）
        }
        func textFieldDidBeginEditing(_ f: UITextField) { if !parent.focused { parent.focused = true } }
        func textFieldDidEndEditing(_ f: UITextField) { if parent.focused { parent.focused = false } }
    }
}

/// 段階64:欄の 今の 字を 読む 入口(「追加」・［Shoot］・ 改行)。欄の UITextField を 弱く 持つ だけ
final class IMESafeTagFieldHandle {
    weak var field: UITextField?

    /// 変換中なら 確定してから、欄に 見えて いる 字(# ・ 空白を 消した 形)を 返す。欄が まだ ない 時は nil。
    /// 画面の text は「確定」の 知らせが 来なかった 時に 古い まま の ことが ある → いつも 欄から 読む
    func commitComposing() -> String? {
        guard let f = field else { return nil }
        if f.markedTextRange != nil { f.unmarkText() }
        let clean = TagRules.clean(f.text ?? "")
        if f.text != clean { f.text = clean }
        return clean
    }
}

/// 段階68:タグの 欄の うすい 見本(ユーザーの 決定 2026-12-08「元々 薄い 文字で 何か 書かれて いて、記入する アニメーションが わかる 形」)。
/// 1字ずつ 書く(0.13秒)→ 1.6秒 止まる → はやく 消す(0.05秒)→ 0.5秒 空 → 次の ことば。ことばは タグの 候補から
enum TagGhostRules {
    static let words = [String(localized: "帰り道"), String(localized: "エモい"), String(localized: "放課後"), String(localized: "雨上がり"), String(localized: "推し活"), String(localized: "ねむい")]
    static let alpha: CGFloat = 0.3
    static let typeStep: TimeInterval = 0.13
    static let hold: TimeInterval = 1.6
    static let eraseStep: TimeInterval = 0.05
    static let gap: TimeInterval = 0.5

    /// 1語の コマ数(書く n + 消す n)
    static func steps(count n: Int) -> Int { max(1, 2 * n) }

    /// step 番目の コマ:見せる 字 と 次までの 秒
    static func frame(word: [Character], step: Int) -> (text: String, wait: TimeInterval) {
        let n = word.count
        guard n > 0 else { return ("", gap) }
        let s = min(max(0, step), 2 * n - 1)
        if s < n { return (String(word.prefix(s + 1)), s == n - 1 ? hold : typeStep) }
        let left = 2 * n - 1 - s
        return (String(word.prefix(left)), left == 0 ? gap : eraseStep)
    }
}
