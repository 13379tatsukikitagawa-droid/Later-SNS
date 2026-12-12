import Testing
import SwiftUI
@testable import Later_再度

@MainActor
struct S1V147Tests {
    private final class Box { var text = ""; var focused = false }

    private func make() -> (IMESafeTagField.Coordinator, UITextField, Box, UIWindow) {
        let box = Box()
        let field = IMESafeTagField(text: Binding(get: { box.text }, set: { box.text = $0 }), focused: Binding(get: { box.focused }, set: { box.focused = $0 })) {}
        let c = IMESafeTagField.Coordinator(field)
        let f = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        f.delegate = c
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300)); w.addSubview(f); w.makeKeyAndVisible()
        return (c, f, box, w)
    }

    @Test func markedTextIsNeverRewritten() {
        let (c, f, box, w) = make(); _ = w
        f.becomeFirstResponder()
        f.setMarkedText("こん #に", selectedRange: NSRange(location: 4, length: 0))        // 変換中(空白と # を ふくむ)
        #expect(f.markedTextRange != nil)
        c.changed(f)
        #expect(f.text == "こん #に" && box.text == "")                                    // 変換中は さわらない
        f.unmarkText()
        c.changed(f)
        #expect(f.text == "こんに" && box.text == "こんに")                                 // 変換が おわってから 直る
    }

    @Test func tenCharsAndFullWidth() {
        let (c, f, box, w) = make(); _ = w
        f.text = "ＡＢＣ１２３あいうえおかきくけこ"
        c.changed(f)
        #expect(box.text.count == 10 && box.text.hasPrefix("ABC123"))
    }

    @Test func shootCommitsDraftWord() {
        var tags: [String] = []
        #expect(TagRules.add("夜の散歩", to: &tags) == .added && tags == ["夜の散歩"])
    }
}
