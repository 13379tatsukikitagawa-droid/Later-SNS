import SwiftUI

// 段階92:人の プロフィールの 主ボタン(BeReal の［メッセージ］の 形)。
// 横いっぱいの カプセル ・ 高さ 56 ・ 太字 17。友だち =［メッセージ］白(紙ひこうき)・ 申請 / 承認 = ライム ・ 申請中 / 断る = 線。
// 押すと しずむ(共通の .lt(.button) = 0.97)・ 振動は 1回。

enum ProfileCTARulesS92 {
    enum Kind: Equatable { case white, lime, outline }
    static let height: CGFloat = 56
    static let fontSize: CGFloat = 17
    static let messageSymbol = "paperplane.fill"

    static func face(_ k: Kind) -> Color {
        switch k {
        case .white: return LTColor.ink
        case .lime: return LTColor.lime
        case .outline: return .clear
        }
    }
    static func ink(_ k: Kind) -> Color {
        switch k {
        case .white: return LTColor.bg
        case .lime: return LTColor.limeInk
        case .outline: return LTColor.ink
        }
    }
}

/// カプセルの 顔(押した 形は 共通の `.lt(.button, haptic:)` ・ 新しい ButtonStyle は 作らない)
struct ProfileCTAFaceS92: ViewModifier {
    var kind: ProfileCTARulesS92.Kind
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View {
        content
            .font(LTFont.ui(ProfileCTARulesS92.fontSize, weight: .heavy))
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(ProfileCTARulesS92.ink(kind))
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: ProfileCTARulesS92.height)
            .background(ProfileCTARulesS92.face(kind), in: Capsule())
            .overlay { if kind == .outline { Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1.5) } }
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.5)
    }
}

extension View {
    /// 段階92:プロフィールの 主ボタンの カプセル(呼ぶ 側は `.buttonStyle(.lt(.button, haptic: nil))`)
    func profileCTA(_ kind: ProfileCTARulesS92.Kind) -> some View { modifier(ProfileCTAFaceS92(kind: kind)) }
}

/// ［メッセージ］の 中身:紙ひこうき + 字(未読は 右上に 小さな 点)
struct ProfileMessageLabelS92: View {
    var unread: Bool
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: ProfileCTARulesS92.messageSymbol).font(LTFont.fixed(16, weight: .bold))
            Text(LTCopy.s81DmEntry)
            if unread { Circle().fill(LTColor.badge).frame(width: 8, height: 8).accessibilityHidden(true) }
        }
    }
}

/// 2026-12-12(BeReal 型):［＋ 追加］の 中身(友だち前 ・ 来た リクエストへの 追加)
struct ProfileAddLabelS102: View {
    let title: String
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "plus").font(LTFont.fixed(15, weight: .black)).accessibilityHidden(true)
            Text(title)
        }
    }
}
