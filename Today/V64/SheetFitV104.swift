import SwiftUI

/// v104 ・ 段階6(F-Z-19):シートの 高さ = 中身の 高さ。決めうちの `.presentationDetents([.height(数)])` は 使わない(テストが 見張る)。
/// 中身の 高さ(`Spacer` は 0 に つぶれる)を `onGeometryChange` で はかり、`.presentationDetents([.height(h)])` に する。
/// 中身が かわる(行を ひらく ・ 知らせが 出る ・ 文字サイズを 大きく する)たびに はかりなおし、`.smooth` で のびる。
/// 画面に 入りきらない 時(SE × 大きな 文字)だけ 中で スクロール できる(`scrolls`)。キーボードで シートが 上がるのは システムに まかせる。
struct SheetFitsContent: ViewModifier {
    /// 中身の 下に 足す 高さ(ホームバーの ぶん)
    var extra: CGFloat = SheetFitsContent.bottomInset
    /// 上に 引いて 大きく できる(.large も 足す)
    var allowsLarge: Bool = true
    /// 入りきらない 時に 中で スクロール する(入る 時は うごかない)
    var scrolls: Bool = true
    /// シートの 地(スクロールで 包むと 中身の 地が シートの 下まで とどかない ため、シート 側に ぬる)
    var background: Color? = nil
    @State private var h: CGFloat = 0

    static var bottomInset: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.keyWindow?.safeAreaInsets.bottom ?? 34
    }

    /// 段階78:iOS 26 の シートは 下の はしから 浮いて 出る(ホームバーに かからない)ので、ホームバーの ぶんを 足さない。
    /// それより 前の OS は 下に くっつく ので bottomInset(足さないと 下の 行が 切れる)
    static var floatingBottomInset: CGFloat {
        if #available(iOS 26.0, *) { return 0 } else { return bottomInset }
    }

    /// はかった 高さ → シートの 止まる 所(はかる 前は .medium)
    static func detents(measured h: CGFloat, extra: CGFloat, allowsLarge: Bool) -> Set<PresentationDetent> {
        guard h > 0 else { return allowsLarge ? [.medium, .large] : [.medium] }
        return allowsLarge ? [.height(h + extra), .large] : [.height(h + extra)]
    }

    func body(content: Content) -> some View {
        let measured = content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
                guard new > 0, abs(new - h) > 0.5 else { return }
                if h == 0 { h = new } else { withAnimation(.smooth) { h = new } }
            }
        Group {
            if scrolls {
                ScrollView(.vertical) { measured }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
            } else {
                measured
            }
        }
        .presentationDetents(Self.detents(measured: h, extra: extra, allowsLarge: allowsLarge))
        .modifier(SheetBackgroundV104(color: background))
    }
}

private struct SheetBackgroundV104: ViewModifier {
    let color: Color?
    func body(content: Content) -> some View {
        if let color { content.presentationBackground(color) } else { content }
    }
}

extension View {
    /// F-Z-19:シートの 高さを 中身から 決める(共通の 部品)
    func sheetFitsContent(extra: CGFloat = SheetFitsContent.bottomInset, allowsLarge: Bool = true, scrolls: Bool = true, background: Color? = nil) -> some View {
        modifier(SheetFitsContent(extra: extra, allowsLarge: allowsLarge, scrolls: scrolls, background: background))
    }
}
