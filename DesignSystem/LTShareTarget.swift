import SwiftUI

// 段階59(3-E):共有先の 印は これ 1つ(QR の 下の 列 ・ よぶシートの 行 ・ はじめての 友だちの 段)。
//  緑は LINE だけ(LTColor.lineV172 の 1か所)。ほかは 白 10% の 丸に 白い 絵(メッセージも 緑に しない)。
//  押した 時の 形は LTPressStyle(.icon)・ 読み上げの 名前は かならず(字の ラベルと 同じ)。

/// 共有先(印 ・ 名前 ・ 色)
enum ShareTarget: String, CaseIterable, Identifiable {
    case line, message, copy, save, more, qr, link, story, contacts

    var id: String { rawValue }

    /// SF Symbols の 名前
    var systemImage: String {
        switch self {
        case .line: "bubble.left.fill"
        case .message: "message"
        case .copy: "doc.on.doc"
        case .save: "arrow.down.to.line"
        case .more: "ellipsis"
        case .qr: "qrcode"
        case .link: "link"
        case .story: "plus.rectangle.portrait"
        case .contacts: "person.badge.plus"
        }
    }

    /// 字の ラベル(短い 形。行の 題は 呼ぶ 側が 決めて よい)
    var title: String {
        switch self {
        case .line: "LINE"
        case .message: LTCopy.s59QrMessage
        case .copy: LTCopy.s54ActionCopy
        case .save: LTCopy.s54ActionSave
        case .more: LTCopy.s59QrMore
        case .qr: LTCopy.inviteSheetQr
        case .link: LTCopy.inviteSheetLink
        case .story: LTCopy.inviteSheetStory
        case .contacts: LTCopy.s59OnbContacts
        }
    }

    /// 丸の 色。緑は LINE だけ
    var tint: Color { self == .line ? LTColor.lineV172 : Color.white.opacity(0.1) }
    /// 丸に ふちを つけるか(LINE は 色の 面 だけ)
    var hasRim: Bool { self != .line }
}

/// 共有先の 丸い 印(押せない 飾り。押せる 物は ShareTargetButton / ShareTargetRow)
struct ShareTargetMark: View {
    let target: ShareTarget
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: target.systemImage)
            .font(LTFont.fixed((size * 0.42).rounded(), weight: .semibold))
            .foregroundStyle(LTColor.ink)
            .frame(width: size, height: size)
            .background(target.tint, in: Circle())
            .overlay { if target.hasRim { Circle().strokeBorder(LTColor.hairline, lineWidth: 1) } }
            .accessibilityHidden(true)
    }
}

/// 丸 + 下に 字(QR の 下の 列)。押せる 所は 丸 58 + 字
struct ShareTargetButton: View {
    let target: ShareTarget
    var size: CGFloat = 58
    /// 押した 時の 振動(nil = action で 鳴らす。コピーの 成功の ように 結果で 鳴らす 物)
    var haptic: LTHaptics.Moment? = .tap
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ShareTargetMark(target: target, size: size)
                Text(target.title).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(LTPressStyle(.icon, haptic: haptic))
        .accessibilityLabel(target.title)
    }
}

/// 1行(左に 印 ・ 題 ・ 右に →)。よぶシートと はじめての 友だちの 段で 同じ 形
struct ShareTargetRow: View {
    let target: ShareTarget
    /// 行の 題(nil = target.title)
    var title: String? = nil
    /// 読み上げの 値(「すぐ友だち」など)
    var note: String? = nil
    var showsDivider = true
    var haptic: LTHaptics.Moment? = .tap
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ShareTargetMark(target: target, size: 32)
                Text(title ?? target.title).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(2).minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
                Spacer(minLength: 8)
                Image(systemName: "arrow.right").font(LTFont.fixed(15, weight: .regular)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .bottom) { if showsDivider { Rectangle().fill(LTColor.hairline).frame(height: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(LTPressStyle(.button, haptic: haptic))
        .accessibilityLabel(title ?? target.title)              // ボタンが 中の 字を まとめる(要素を 2つに しない)
        .accessibilityValue(note ?? "")
    }
}
