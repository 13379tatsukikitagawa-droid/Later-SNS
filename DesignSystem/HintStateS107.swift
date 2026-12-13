import SwiftUI

/// S107:案内 ・ 空 ・ 許可が ない 時の かたまり(BeReal の 静かな 案内の 形を 参考)。アプリ中で これ 1つ。
/// まん中に そろえた SF Symbol(灰 40pt ・ S116E)→ 太い 題(20pt)→ 灰の 説明(15pt)→ 灰の 小さな カプセルの ボタン(なくて よい)。
/// 枠 ・ 点線 ・ ライムは 使わない(ライムは 画面の 主役の 1つ だけ)。押す 物は 44pt 以上。
struct HintStateS107: View {
    var symbol: String
    var title: String
    var message: String? = nil
    var buttonTitle: String? = nil
    var buttonSymbol: String? = nil
    var action: (() -> Void)? = nil
    /// ボタンの accessibilityIdentifier(UI テスト)
    var buttonID: String? = nil
    /// まわりの 余白(シートの 中など せまい 所は .compact)
    var density: Density = .regular

    enum Density { case regular, compact }

    var body: some View {
        VStack(spacing: 0) {
            // S116E:Apple の ContentUnavailableView と 同じ:大きな 灰の 印(白く しない)
            Image(systemName: symbol)
                .font(LTFont.fixed(HintStateRulesS107.symbolSize, weight: .regular))
                .foregroundStyle(LTColor.ink2)
                .frame(height: 48)
                .accessibilityHidden(true)
            Text(title)
                .font(LTFont.ui(HintStateRulesS107.titleSize, weight: .bold))
                .foregroundStyle(LTColor.ink)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
            if let message, !message.isEmpty {
                Text(message)
                    .font(LTFont.ui(HintStateRulesS107.messageSize, weight: .regular))
                    .foregroundStyle(LTColor.ink2)
                    .lineSpacing(2)
                    .padding(.top, 6)
            }
            if let buttonTitle, let action {
                Button(action: action) {
                    HStack(spacing: 6) {
                        if let buttonSymbol { Image(systemName: buttonSymbol).font(LTFont.fixed(13, weight: .bold)).accessibilityHidden(true) }
                        Text(buttonTitle).font(LTFont.ui(HintStateRulesS107.buttonSize, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 18)
                    .frame(height: HintStateRulesS107.buttonHeight)
                    .background(LTColor.surface4, in: Capsule())
                    .frame(minHeight: LTSpacing.minTap)
                    .contentShape(Capsule())
                }
                .buttonStyle(.lt(.button, haptic: .tap))
                .accessibilityIdentifier(buttonID ?? "hint.button")
                .padding(.top, 16)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: HintStateRulesS107.maxWidth)
        .padding(.horizontal, LTSpacing.l)
        .padding(.vertical, density == .regular ? 36 : 18)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// S107:案内の 大きさ(BeReal の 落ちついた 大きさ ・ テストが 見る)
enum HintStateRulesS107 {
    static let symbolSize: CGFloat = 40
    static let titleSize: CGFloat = 20
    static let messageSize: CGFloat = 15
    static let buttonSize: CGFloat = 15
    static let buttonHeight: CGFloat = 38
    /// 説明の 行が 長く なりすぎない 幅
    static let maxWidth: CGFloat = 320

    /// 1つの 文(「見つかりませんでした。招待リンクを送りましょう」)を 題 + 説明 に わける。わけられない 時は 題 だけ
    static func split(_ text: String) -> (title: String, message: String?) {
        for mark in ["。", ". "] {
            if let r = text.range(of: mark), r.upperBound < text.endIndex {
                let head = String(text[..<r.lowerBound]) + (mark == ". " ? "." : "")
                let tail = String(text[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !head.isEmpty, !tail.isEmpty { return (head, tail) }
            }
        }
        return (text, nil)
    }
}

extension HintStateS107 {
    /// 1つの 文から(「。」の 前 = 題 ・ あと = 説明)
    init(symbol: String, sentence: String, buttonTitle: String? = nil, buttonSymbol: String? = nil, action: (() -> Void)? = nil, buttonID: String? = nil) {
        let p = HintStateRulesS107.split(sentence)
        self.init(symbol: symbol, title: p.title, message: p.message, buttonTitle: buttonTitle, buttonSymbol: buttonSymbol, action: action, buttonID: buttonID)
    }
}
