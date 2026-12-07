// v147 S1:タグの「じぶんで書く」欄(UITextField)。日本語の変換中は text にさわらない(下線つきの字が消えて、ひらがなが入らない不具合の直し方)。
// 原因:SwiftUI の TextField + .onChange で、変換中(marked text)の text を TagRules.clean(NFKC・# と空白を消す・10文字で切る)で書きかえていた。
// 直し方:変換が終わる(markedTextRange == nil)まで、text にさわらない。見本:design/v147/reference/IMESafeTagField.swift

import SwiftUI
import UIKit

struct IMESafeTagField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    var placeholder: String = "じぶんで書く"
    /// 段階49:字の 大きさ(タグ画面の 大きな 箱では 大きく)
    var fontSize: CGFloat = 20
    /// 段階49:変換中の 字も ふくめて 欄が 空か(撮る ボタンの 字を かえる だけ。text には さわらない)
    var onRawEmpty: ((Bool) -> Void)? = nil
    var onCommit: () -> Void                         // 改行（完了）／［追加］

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let f = UITextField()
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(white: 1, alpha: 0.4)])
        f.font = .systemFont(ofSize: fontSize, weight: .heavy)
        f.textColor = .white
        f.tintColor = .white                                                // 段階49:白い カーソル(白黒の 画面)
        f.returnKeyType = .done
        f.keyboardAppearance = .dark                                     // 暗い 画面なので 暗い キーボード(この 欄だけ。UIAppearance は 使わない)
        f.autocorrectionType = .no
        f.spellCheckingType = .no
        f.setContentHuggingPriority(.required, for: .vertical)          // v148 S1:縦に のびて 大きな 箱に ならない(1行)
        f.setContentCompressionResistancePriority(.required, for: .vertical)
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        f.accessibilityLabel = "ハッシュタグを書く"
        return f
    }

    func updateUIView(_ f: UITextField, context: Context) {
        context.coordinator.parent = self
        // 変換中は、外から text を入れない（入れると、変換中の字が消える）
        if f.markedTextRange == nil, f.text != text { f.text = text }
        if f.placeholder != placeholder {
            f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(white: 1, alpha: 0.4)])
        }
        if focused, !f.isFirstResponder { DispatchQueue.main.async { f.becomeFirstResponder() } }
        if !focused, f.isFirstResponder { DispatchQueue.main.async { f.resignFirstResponder() } }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: IMESafeTagField
        init(_ p: IMESafeTagField) { parent = p }

        @objc func changed(_ f: UITextField) {
            parent.onRawEmpty?((f.text ?? "").isEmpty)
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

