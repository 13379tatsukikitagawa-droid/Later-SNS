import SwiftUI
import UIKit

// S110:0人の Home の 封筒の 下に「知り合いかも」の カード(BeReal の「友達の友達」を 手本に)。
// ・カード 1枚(地 surface1 ・ 角丸 32)。上は 1人目の アイコンを 1回 だけ ぼかして 引きのばした 帯 → 暗く 消える
// ・見出しは ゴシック 太字(セリフに しない)・ 行 = 顔 56 ・ 名前 ・「〇〇と友だち」(なければ @ID)・ 白い［＋ 追加］→［リクエスト済み］・ ×
// ・人数 ・ 残りの 人数は 出さない(友だちの 数を 出さない)。ライムは 使わない(この 画面の ライムは 封筒の 切手 1つ)
// ・知り合いかもが いない(友だち 0人 = 友だちの 友だちも いない)時は 同じ 形の「友だちを見つけよう」(リンクを送る ・ @IDでさがす)

/// 決まり(テストできる 形)
enum ZeroSuggestRulesS110 {
    /// カードに 出す 行(4人目からは「Friendsでもっと見る」)
    static let maxRows = 3
    static let corner: CGFloat = 32
    static let avatar: CGFloat = 56
    /// 上の ぼかしの 帯の 高さ
    static let heroHeight: CGFloat = 96

    enum Kind: Equatable { case suggest, invite }
    static func kind(_ items: [FriendSuggestionS73]) -> Kind { items.isEmpty ? .invite : .suggest }
    /// 行(サーバーの 順 ・ 3人 まで ・ リクエスト済みの 人も 行に のこす)
    static func rows(_ items: [FriendSuggestionS73]) -> [FriendSuggestionS73] { Array(items.prefix(maxRows)) }
    static func hasMore(_ items: [FriendSuggestionS73]) -> Bool { items.count > maxRows }
    /// 名前の 下の 1行:「〇〇と友だち」→ @ID → 共通の友だちがいます(数は 出さない)
    static func sub(_ s: FriendSuggestionS73) -> String? {
        if let m = FriendSuggestRulesS73.mutualLine(s) { return m }
        if !s.handle.isEmpty { return "@" + s.handle }
        return s.mutualCount > 0 ? LTCopy.s74FriendsMutual : nil
    }
    /// 出てくる 動き(1回 ・ 不透明度 と 位置 だけ)
    static func appear(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5) }
}

struct ZeroSuggestCardS110: View {
    var people: [FriendSuggestionS73]
    var images: [String: UIImage] = [:]
    var sent: Set<String> = []
    var busy: Set<String> = []
    var myName: String = ""
    var myImage: UIImage? = nil
    var onRequest: (FriendSuggestionS73) -> Void = { _ in }
    var onDismiss: (FriendSuggestionS73) -> Void = { _ in }
    var onOpenFriends: () -> Void = {}
    var onShareLink: () -> Void = {}
    var onSearch: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private typealias R = ZeroSuggestRulesS110
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: R.corner, style: .continuous) }

    var body: some View {
        let kind = R.kind(people)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                hero(kind)
                Group {
                    switch kind {
                    case .suggest: suggestBody
                    case .invite: inviteBody
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .background(LTColor.surface1, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(LTColor.hairline, lineWidth: 1))
            if kind == .suggest {
                Text(LTCopy.s110SuggestFootnote).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .lineLimit(2).padding(.horizontal, 12)
            }
        }
        .animation(R.appear(reduceMotion: reduceMotion), value: people.map(\.uid))
        .animation(R.appear(reduceMotion: reduceMotion), value: sent)
        .accessibilityIdentifier(kind == .suggest ? "home.suggest" : "home.suggest.invite")
    }

    // MARK: 上の 帯

    /// 知り合いかも:1人目の アイコンを 1回 だけ ぼかして 引きのばす(ない 時は 顔の 重なり だけ)。招待:自分 + 空きの 丸 2つ
    private func hero(_ kind: R.Kind) -> some View {
        ZStack(alignment: .bottomLeading) {
            if kind == .suggest, let p = people.first(where: { images[$0.uid] != nil }), let img = images[p.uid] {
                Image(uiImage: V64Images.blurred(key: "s110.hero.\(p.uid)", source: img, maxPixel: 48, radius: 10, saturation: 0.9, brightness: 0.7))
                    .resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: R.heroHeight).clipped()
                    .overlay { LinearGradient(colors: [LTColor.surface1.opacity(0.1), LTColor.surface1], startPoint: .top, endPoint: .bottom) }
                    .accessibilityHidden(true)
            } else {
                Color.clear.frame(maxWidth: .infinity).frame(height: R.heroHeight)
            }
            faces(kind).padding(.horizontal, 20).padding(.bottom, 4)
        }
        .frame(height: R.heroHeight)
    }

    private func faces(_ kind: R.Kind) -> some View {
        HStack(spacing: -14) {
            switch kind {
            case .suggest:
                ForEach(Array(people.prefix(R.maxRows))) { p in
                    LTAvatar(name: p.name, id: p.uid, image: images[p.uid], size: 44)
                        .overlay(Circle().strokeBorder(LTColor.surface1, lineWidth: 3))
                }
            case .invite:
                LTAvatar(name: myName.isEmpty ? LTCopy.wordFriend : myName, id: "me", image: myImage, size: 44)
                    .overlay(Circle().strokeBorder(LTColor.surface1, lineWidth: 3))
                ForEach(0..<2, id: \.self) { _ in
                    Circle().fill(LTColor.surface1).frame(width: 44, height: 44)
                        .overlay(Circle().strokeBorder(LTColor.ink3, style: StrokeStyle(lineWidth: 1.5, dash: [3.5, 3.5])).padding(3))
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: 知り合いかも

    private var suggestBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(LTCopy.s110SuggestHeading).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(LTColor.ink)
                .lineLimit(2).minimumScaleFactor(0.8).padding(.top, 12).padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            ForEach(R.rows(people)) { p in
                row(p).transition(.opacity.combined(with: .offset(y: 8)))
            }
            if R.hasMore(people) {
                Button(action: onOpenFriends) {
                    Text(LTCopy.s110SuggestSeeAll).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(LTColor.surface3, in: Capsule())
                        .overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.lt(.button))
                .padding(.top, 12)
                .accessibilityIdentifier("home.suggest.more")
            }
        }
    }

    private func row(_ p: FriendSuggestionS73) -> some View {
        let isSent = sent.contains(p.uid), isBusy = busy.contains(p.uid)
        return HStack(spacing: 12) {
            HStack(spacing: 12) {
                LTAvatar(name: p.name, id: p.uid, image: images[p.uid], size: R.avatar)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name.isEmpty ? LTCopy.wordFriend : p.name).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if let sub = R.sub(p) {
                        Text(sub).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                Button { onRequest(p) } label: {
                    PersonRowActionLabel(title: isSent ? LTCopy.actionRequested : LTCopy.actionRequest, kind: isSent ? .outline : .white,
                                         systemImage: isSent ? nil : "plus", busy: isBusy)
                }
                .buttonStyle(.lt(.button, haptic: nil)).disabled(isBusy || isSent)
                .accessibilityLabel(isSent ? LTCopy.actionRequested : LTCopy.actionRequest)
                .accessibilityIdentifier("home.suggest.request")
                if isSent {
                    Color.clear.frame(width: LTSpacing.minTap, height: 1).accessibilityHidden(true)      // × の 席(ボタンを 動かさない)
                } else {
                    PersonRowDismissButton(label: LTCopy.s73SuggestDismissA11y(name: p.name)) { onDismiss(p) }
                        .accessibilityIdentifier("home.suggest.dismiss")
                }
            }
        }
        .frame(minHeight: 72)
    }

    // MARK: 招待(知り合いかもが いない 時)

    private var inviteBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(LTCopy.s110InviteHeading).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(LTColor.ink)
                .lineLimit(2).minimumScaleFactor(0.8).padding(.top, 12)
                .accessibilityAddTraits(.isHeader)
            Text(LTCopy.s110InviteSub).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2)
                .lineLimit(3).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            Button(action: onShareLink) {
                Label(LTCopy.s57FriendsSendLink, systemImage: "link").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.bg)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(LTColor.ink, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.lt(.button))
            .padding(.top, 18)
            .accessibilityIdentifier("home.suggest.link")
            Button(action: onSearch) {
                Text(LTCopy.s110InviteSearch).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).frame(maxWidth: .infinity).frame(minHeight: LTSpacing.minTap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.lt(.button))
            .padding(.top, 6)
            .accessibilityIdentifier("home.suggest.search")
        }
    }
}
