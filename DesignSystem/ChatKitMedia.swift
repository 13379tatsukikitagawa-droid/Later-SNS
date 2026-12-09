import SwiftUI
import UIKit
import PhotosUI

// 段階82:チャットの 部品(ChatKit の つづき)。1対1 で 使い、グループ ・ Trip の チャットも 同じ 物を 使える 形:
//  - ChatIME:日本語入力の 変換中(下線)の 字を 送る 前に 確定し、送った あとは 欄を かならず 空に する
//  - ChatPhotoPickerButton:入力の 左の 写真の 丸(PhotosPicker ・ 許可は いらない)→ 画像の Data を 返す
//  - ChatImageBubble:写真の 吹き出し(角は 吹き出しと 同じ ・ 送って いる 間は 輪 ・ 送れなければ もう一度)
//  - ChatImageViewer:押すと 全画面で 見る(つまんで 大きく ・ × で 閉じる)
// 色は トークン だけ(新しい 色 ・ ライムは 使わない)・ 押せる 所は 44pt 以上。

// MARK: - 日本語入力(変換中の 字)

/// 段階82:送った あとも 入力に 字が のこる 不具合の 直し。
/// 原因:日本語入力で 変換中(下線)の まま 送ると、送る 字は 変換前(例「おわこん」)。送って いる 間に キーボードが 変換を
/// 確定すると 値が 別の 字(例「終わコン」)に 変わり、送れた 後の `draftAfterSend` は「送って いる 間に 足した 字」と みなして
/// 下書きを のこす。値を "" に しても、キーボードが 変換の 字を にぎって いれば 欄に もどる 事も ある。
/// 直し:送る 前に 変換中の 字を 確定(`unmarkText`)して 値に 入れる(送る 字 = 欄の 字)・ 値が 空に なったのに 欄に 字が のこって いたら 欄も 空に する。
@MainActor
enum ChatIME {
    fileprivate static weak var captured: UIResponder?

    /// いま 字を 打って いる 欄(first responder)
    static func activeField() -> (UIResponder & UITextInput)? {
        captured = nil
        UIApplication.shared.sendAction(#selector(UIResponder.chatIMECaptureFirstResponder(_:)), to: nil, from: nil, for: nil)
        return captured as? (UIResponder & UITextInput)
    }

    /// 欄の 字(変換中の 字も ふくむ)
    static func text(of field: UITextInput) -> String? {
        if let f = field as? UITextField { return f.text ?? "" }
        if let v = field as? UITextView { return v.text ?? "" }
        guard let all = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument) else { return nil }
        return field.text(in: all)
    }

    /// 変換中の 字を 確定する。確定した あとの 欄の 字を 返す(欄が 無い = nil)
    @discardableResult
    static func commit(_ given: (UIResponder & UITextInput)? = nil) -> String? {
        guard let field = given ?? activeField() else { return nil }
        let before = text(of: field)
        guard field.markedTextRange != nil else { return before }
        field.unmarkText()
        // キーボードの 入力が つながって いない 時、unmarkText は 変換中の 字を すてる 事が ある → 前の 字に もどす
        if let before, text(of: field) != before {
            if let f = field as? UITextField { f.text = before; f.sendActions(for: .editingChanged) }
            else if let v = field as? UITextView { v.text = before; v.delegate?.textViewDidChange?(v) }
        }
        return before
    }

    /// 欄を 空に する(変換中の 字も すてる)。空に した 時 true
    @discardableResult
    static func clear(_ given: (UIResponder & UITextInput)? = nil) -> Bool {
        guard let field = given ?? activeField(), let t = text(of: field), !t.isEmpty || field.markedTextRange != nil else { return false }
        if field.markedTextRange != nil { field.unmarkText() }
        if let f = field as? UITextField {
            f.text = ""
            f.sendActions(for: .editingChanged)                     // SwiftUI の 値にも 知らせる
        } else if let v = field as? UITextView {
            v.text = ""
            v.delegate?.textViewDidChange?(v)
        } else if let all = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument) {
            field.replace(all, withText: "")
        }
        return true
    }

    /// 送る 前:変換中の 字を 確定して、値と ちがえば 値に 入れる(入力の 欄に 字を 打って いる 時 だけ)
    static func commitBeforeSend(text binding: Binding<String>, focused: Bool) {
        guard focused, let committed = commit() else { return }
        if committed != binding.wrappedValue { binding.wrappedValue = committed }
    }

    /// 値が 空に なった(送れた ・ 呼ぶ 側が 消した):欄に 字が のこって いれば 欄も 空に
    static func syncCleared(_ newValue: String, focused: Bool) {
        guard focused, newValue.isEmpty, let field = activeField(), let t = text(of: field), !t.isEmpty else { return }
        clear(field)
    }

    #if DEBUG
    /// DEBUG(UI テスト):日本語入力の 変換中(下線)の 字を 作る。キーボードと 同じ `setMarkedText` + 字が 変わった 知らせ
    /// (シミュレータの UI テストは 日本語キーボードを 通らない ため)
    static func debugMark(_ s: String) {
        guard let field = activeField() else { return }
        field.setMarkedText(s, selectedRange: NSRange(location: (s as NSString).length, length: 0))
        if let f = field as? UITextField {
            f.sendActions(for: .editingChanged)
            NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: f)
        }
    }
    #endif
}

extension UIResponder {
    @objc fileprivate func chatIMECaptureFirstResponder(_ sender: Any?) { ChatIME.captured = self }
}

// MARK: - 写真を えらぶ 丸

/// 入力の 左の 写真の 丸(PhotosPicker)。えらんだ 写真の 元の Data を 返す(縮める ・ Exif を 取るのは 呼ぶ 側)。
/// 見た目 44 ・ 押せる 所 48。`solid` = 暗い 地(1対1)・ それ 以外は ガラス
struct ChatPhotoPickerButton: View {
    var solid = false
    var size: CGFloat = 44
    let onPick: (Data) -> Void
    @State private var item: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .compatible) {
            Image(systemName: "photo").font(LTFont.fixed(LTCircleButton.iconSize(size), weight: .bold)).foregroundStyle(LTColor.ink)
                .frame(width: size, height: size)
                .modifier(ChatRoundFace(solid: solid))
                .frame(width: max(LTCircleButton.hitSize, size), height: max(LTCircleButton.hitSize, size))
                .contentShape(Circle())
        }
        .buttonStyle(.lt(.icon))
        .accessibilityLabel(LTCopy.s82ChatPhotoA11y)
        .accessibilityIdentifier("chat.photo")
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task { @MainActor in
                if let data = try? await picked.loadTransferable(type: Data.self) { onPick(data) }
                item = nil
            }
        }
    }
}

/// 丸の 地(1対1 = 白 10% + 細い ふち ・ ふつう = ガラス)
private struct ChatRoundFace: ViewModifier {
    let solid: Bool
    func body(content: Content) -> some View {
        if solid {
            content.background(Color.white.opacity(0.1), in: Circle()).overlay(Circle().strokeBorder(LTColor.hairline, lineWidth: 1))
        } else {
            content.ltGlass(in: Circle(), interactive: true)
        }
    }
}

// MARK: - 写真の 吹き出し

/// 写真の 吹き出しの 状態
enum ChatImageState: Equatable {
    case shown
    /// 送って いる 間(0〜1)
    case uploading(Double)
    /// 送れなかった(押すと もう一度)
    case failed
}

/// 写真の 吹き出しの 決まり(画面を 持たない ・ テストする)
enum ChatImageRules {
    static let maxWidth: CGFloat = 220
    static let maxHeight: CGFloat = 280
    /// 細すぎ ・ 横長すぎの 写真は この 比で 止める(写真は 中で 切る)
    static let minAspect: CGFloat = 9.0 / 16.0
    static let maxAspect: CGFloat = 16.0 / 9.0

    /// 吹き出しの 大きさ(写真の 縦横から。わからない 時は 4:5)
    static func size(w: Int, h: Int) -> CGSize {
        let raw: CGFloat = (w > 0 && h > 0) ? CGFloat(w) / CGFloat(h) : 4.0 / 5.0
        let a = min(max(raw, minAspect), maxAspect)
        let width = min(maxWidth, maxHeight * a)
        return CGSize(width: width.rounded(), height: (width / a).rounded())
    }
}

/// 写真の 吹き出し:角は 字の 吹き出しと 同じ 形(つながる 側だけ 小さく)。image が nil の 間は 地の 色(読みこみ中)。
/// 押すと onOpen(全画面)。送って いる 間は 暗く して 輪 ・ 送れなかったら まんなかに もう一度(44pt)
struct ChatImageBubble: View {
    let image: UIImage?
    var w: Int = 0
    var h: Int = 0
    let mine: Bool
    var first = true
    var last = true
    var state: ChatImageState = .shown
    var onOpen: () -> Void = {}
    var onRetry: () -> Void = {}

    var body: some View {
        let s = ChatImageRules.size(w: w, h: h)
        let shape = ChatKit.shape(mine: mine, first: first, last: last)
        ZStack {
            LTColor.surface3
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { ProgressView().controlSize(.small).tint(LTColor.ink2) }
            overlay
        }
        .frame(width: s.width, height: s.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LTColor.hairline, lineWidth: 1))
        .contentShape(shape)
        .onTapGesture { if state == .shown, image != nil { onOpen() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s82ChatPhoto)
        .accessibilityValue(state == .failed ? LTCopy.s61ChatFailed : (state == .shown ? "" : LTCopy.s61ChatSending))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(state == .failed ? LTCopy.s82ChatPhotoRetryA11y : LTCopy.s82ChatPhotoOpenA11y)
        .accessibilityAction { state == .failed ? onRetry() : (image != nil ? onOpen() : ()) }
        .accessibilityIdentifier(state == .failed ? "chat.imageFailed" : (state == .shown ? "chat.image" : "chat.imageSending"))
    }

    @ViewBuilder private var overlay: some View {
        switch state {
        case .shown: EmptyView()
        case .uploading(let p):
            Color.black.opacity(0.35)
            ZStack {
                Circle().stroke(Color.white.opacity(0.3), lineWidth: 3)
                Circle().trim(from: 0, to: max(0.04, min(1, p))).stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            .frame(width: 30, height: 30)
            .animation(.linear(duration: 0.2), value: p)
        case .failed:
            Color.black.opacity(0.45)
            Button(action: onRetry) {
                Image(systemName: "arrow.clockwise").font(LTFont.fixed(18, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .frame(width: 44, height: 44)
                    .background(Color.black.opacity(0.4), in: Circle())
                    .overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(.lt(.icon))
            .accessibilityLabel(LTCopy.s82ChatPhotoRetryA11y)
            .accessibilityIdentifier("chat.imageRetry")
        }
    }
}

// MARK: - 全画面で 見る

/// 写真を 全画面で 見る(黒 ・ つまんで 2〜4倍 ・ 2回 押すと もどす ・ 左上の × で 閉じる)
struct ChatImageViewer: View {
    let image: UIImage
    let onClose: () -> Void
    @State private var scale: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            Image(uiImage: image).resizable().scaledToFit()
                .scaleEffect(min(4, max(1, scale * pinch)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .gesture(MagnifyGesture().updating($pinch) { v, s, _ in s = v.magnification }
                    .onEnded { v in scale = min(4, max(1, scale * v.magnification)) })
                .onTapGesture(count: 2) { withAnimation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion)) { scale = scale > 1 ? 1 : 2 } }
                .accessibilityLabel(LTCopy.s82ChatPhoto)
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("chat.viewer.image")
            LTCloseButton(style: .glass, action: onClose)
                .padding(.leading, 8).padding(.top, 4)
                .accessibilityIdentifier("chat.viewer.close")
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
    }
}
