import SwiftUI
import UIKit

// S116(ユーザーの 決定 2026-12-13):友だち 0人の Home。封筒(v172 C2 ・ S110 ・ S112)を やめ、今 Lattag を 使って いる 人を 出す。
// 手本:Apple の 連絡先 ・ Invites の 人の リスト(まとまった カード ・ 細い 区切り)+ Instagram ・ BeReal の おすすめ。
// 上から:題(英語)+ 1行 → さがす 欄(押すと Friends の さがす 画面 ・ 右に QR を 読む)→ 届いた リクエスト(ある 時)・ 招待 の カード →
//        知り合いかも(友だちの 友だちが いる 時 だけ)→ Lattagにいる人(最近 来た 順 ・ 20人ずつ ・「もっと見る」)→ 小さな 注。
// ・行 = 顔 44 ・ 名前 ・ @ID(知り合いかもは「〇〇と友だち」)・ 右に 白い［＋ 追加］→［リクエスト済み］。長押しで「表示しない」
// ・人数 ・ 合計は どこにも 出さない。ライムは 招待の 丸 1つ。かたむけない ・ 紙の 絵 ・ 飾りの 影は 使わない ・ くり返しの 動きは 無い
// ・中身は スクロールの 中で 上から 詰める(引きのばさない)。下の バーの 下へ ふつうに 流れて 切れない

/// 決まり(テストできる 形)
enum ZeroFriendsRulesS116 {
    /// 画面の 左右(Apple の 標準 16)・ カードの 角丸(iOS 26 の まとまった リスト)・ 行の 顔
    static let margin: CGFloat = LTSpacing.gutter
    static let corner: CGFloat = 26
    static let avatar: CGFloat = 44
    static let rowHeight: CGFloat = 64
    /// 行の 左の 余白 と 区切り線の 始まり(顔の 右から)
    static let rowInset: CGFloat = 16
    static var separatorInset: CGFloat { rowInset + avatar + 12 }
    /// 上の バーの 下 → 題 ・ かたまりの 間
    static let titleGap: CGFloat = 4
    static let sectionGap: CGFloat = 32
    /// 知り合いかもの 行(4人目からは「Friendsでもっと見る」)
    static let suggestMax = 3

    static func suggestRows(_ items: [FriendSuggestionS73]) -> [FriendSuggestionS73] { Array(items.prefix(suggestMax)) }
    static func suggestHasMore(_ items: [FriendSuggestionS73]) -> Bool { items.count > suggestMax }
    /// 知り合いかもの 下の 1行:「〇〇と友だち」→ @ID(数は 出さない)
    static func suggestSub(_ s: FriendSuggestionS73) -> String? { FriendSuggestRulesS73.mutualLine(s) ?? handleLine(s) }
    /// Lattagにいる人の 下の 1行:@ID
    static func handleLine(_ s: FriendSuggestionS73) -> String? { s.handle.isEmpty ? nil : "@" + s.handle }

    /// Lattagにいる人の カードの 中身
    enum Body: Equatable { case loading, failed, empty, people }
    static func body(phase: DiscoverStoreS116.Phase, visible: Int) -> Body {
        if visible > 0 { return .people }
        switch phase {
        case .idle, .loading: return .loading
        case .failed: return .failed
        case .loaded: return .empty
        }
    }

    /// 行が 出る / 消える 動き(1回 ・ 不透明度 だけ)。視差効果を 減らす では 切りかえ だけ
    static func appear(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : .smooth(duration: 0.35) }
}

struct ZeroFriendsHomeS116: View {
    /// 届いて いる 友だちリクエスト ・ Trip の 招待(数は 出さない ・ ある 時 だけ 行を 出す)
    var inboxCount: Int
    var onSearch: () -> Void
    var onScanQR: () -> Void
    var onInvite: () -> Void
    var onInbox: () -> Void
    var onOpenFriends: () -> Void
    var onRequestSuggested: (FriendSuggestionS73) -> Void
    var onRequestPerson: (FriendSuggestionS73) -> Void

    @ObservedObject private var suggest = FriendSuggestStoreS73.shared
    @ObservedObject private var people = DiscoverStoreS116.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private typealias R = ZeroFriendsRulesS116
    private var card: RoundedRectangle { RoundedRectangle(cornerRadius: R.corner, style: .continuous) }

    var body: some View {
        let suggested = R.suggestRows(suggest.items)
        let everyone = DiscoverRulesS116.visible(people.items, hidden: people.hidden, suggested: Set(suggested.map(\.uid)))
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.top, R.titleGap)
            searchField.padding(.top, 20)
            actions.padding(.top, 12)
            if !suggested.isEmpty {
                sectionTitle(LTCopy.s73SuggestTitle).padding(.top, R.sectionGap)
                suggestCard(suggested)
            }
            sectionTitle(LTCopy.s116ZeroEveryone).padding(.top, R.sectionGap)
            everyoneCard(everyone)
            Text(LTCopy.s116ZeroFootnote).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, R.rowInset).padding(.top, 10)
        }
        .padding(.horizontal, R.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(R.appear(reduceMotion: reduceMotion), value: everyone.map(\.uid))
        .animation(R.appear(reduceMotion: reduceMotion), value: suggested.map(\.uid))
        .animation(R.appear(reduceMotion: reduceMotion), value: people.phase)
        .task {
            await people.refresh()
            await suggest.refresh()
        }
        .accessibilityElement(children: .contain)       // 囲いの 名前が 中の ボタン(home.zero.invite など)を 上書き しない
        .accessibilityIdentifier("home.zero")
    }

    // MARK: 題

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LTCopy.s116ZeroTitle).font(LTFont.ui(34, weight: .bold)).foregroundStyle(LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Text(LTCopy.s116ZeroSub).font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    // MARK: さがす 欄(押すと Friends の さがす 画面 ・ 右の 印で QR を 読む)

    private var searchField: some View {
        HStack(spacing: 0) {
            Button(action: onSearch) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(LTFont.ui(16, weight: .medium))
                    Text(LTCopy.friendSearchPlaceholder).font(LTFont.ui(16, weight: .regular)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(LTColor.ink2)
                .padding(.leading, 14)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.lt(.button))
            .accessibilityLabel(LTCopy.friendSearchPlaceholder)
            .accessibilityIdentifier("home.zero.search")
            Button(action: onScanQR) {
                Image(systemName: "qrcode.viewfinder").font(LTFont.ui(17, weight: .medium)).foregroundStyle(LTColor.ink2)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.icon))
            .accessibilityLabel(String(localized: "QRを読む"))
            .accessibilityIdentifier("home.zero.scan")
            .padding(.trailing, 4)
        }
        .background(LTColor.surface3, in: Capsule())
    }

    // MARK: 届いた リクエスト ・ 招待

    private var actions: some View {
        VStack(spacing: 0) {
            if inboxCount > 0 {
                actionRow(icon: "person.crop.circle.badge.plus", lime: false, title: LTCopy.friendRequestReceived, sub: nil, dot: true, action: onInbox)
                    .accessibilityIdentifier("home.zero.inbox")
                separator
            }
            actionRow(icon: "paperplane.fill", lime: true, title: LTCopy.s74FriendsInvite, sub: LTCopy.s116ZeroInviteSub, dot: false, action: onInvite)
                .accessibilityIdentifier("home.zero.invite")
        }
        .background(LTColor.surface3, in: card)
    }

    private func actionRow(icon: String, lime: Bool, title: String, sub: String?, dot: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(LTFont.ui(17, weight: .semibold))
                    .foregroundStyle(lime ? LTColor.limeInk : LTColor.ink)
                    .frame(width: R.avatar, height: R.avatar)
                    .background(lime ? LTColor.lime : LTColor.surface1, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    // 大きな 字では 2行に 折る(「友だちリクエスト…」で 切れて 意味が 消えない)
                    Text(title).font(LTFont.ui(16, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1...2).minimumScaleFactor(0.8)
                    if let sub { Text(sub).font(LTFont.ui(14, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1...2).minimumScaleFactor(0.8) }
                }
                Spacer(minLength: 0)
                if dot { Circle().fill(LTColor.badge).frame(width: 9, height: 9).accessibilityHidden(true) }
                Image(systemName: "chevron.right").font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
            }
            .padding(.horizontal, R.rowInset)
            .frame(minHeight: R.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.lt(.button))
        .accessibilityElement(children: .combine)
    }

    // MARK: 知り合いかも

    private func suggestCard(_ rows: [FriendSuggestionS73]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, p in
                if i > 0 { separator }
                personRow(p, sub: R.suggestSub(p), image: suggest.images[p.uid], sent: suggest.sent.contains(p.uid), busy: suggest.busy.contains(p.uid),
                          onAdd: { onRequestSuggested(p) }, onHide: { suggest.dismiss(p) })
                    .transition(.opacity)
            }
            if R.suggestHasMore(suggest.items) {
                separator
                footerButton(LTCopy.s110SuggestSeeAll, busy: false, action: onOpenFriends).accessibilityIdentifier("home.suggest.more")
            }
        }
        .background(LTColor.surface3, in: card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.suggest")
    }

    // MARK: Lattagにいる人

    private func everyoneCard(_ rows: [FriendSuggestionS73]) -> some View {
        VStack(spacing: 0) {
            switch R.body(phase: people.phase, visible: rows.count) {
            case .people:
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, p in
                    if i > 0 { separator }
                    personRow(p, sub: R.handleLine(p), image: people.images[p.uid], sent: people.sent.contains(p.uid), busy: people.busy.contains(p.uid),
                              onAdd: { onRequestPerson(p) }, onHide: { people.hide(p) })
                        .transition(.opacity)
                }
                if people.next != nil {
                    separator
                    footerButton(LTCopy.s74FriendsMore, busy: people.loadingMore) { Task { await people.loadMore() } }
                        .accessibilityIdentifier("home.zero.more")
                }
            case .loading:
                ForEach(0..<3, id: \.self) { i in
                    if i > 0 { separator }
                    placeholderRow
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "読み込み中"))
            case .failed:
                VStack(spacing: 12) {
                    Text(LTCopy.s50BlockedLoadFailed).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2)
                    Button { Task { await people.refresh(force: true) } } label: {
                        Text(LTCopy.actionRetry).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink)
                            .padding(.horizontal, 18).frame(minHeight: 44)
                            .background(LTColor.surface1, in: Capsule())
                    }
                    .buttonStyle(.lt(.button))
                }
                .frame(maxWidth: .infinity).padding(.vertical, 24)
            case .empty:
                VStack(spacing: 6) {
                    Image(systemName: "person.2").font(LTFont.ui(26, weight: .regular)).foregroundStyle(LTColor.ink3).padding(.bottom, 6)
                        .accessibilityHidden(true)
                    Text(LTCopy.s116ZeroEmpty).font(LTFont.ui(16, weight: .semibold)).foregroundStyle(LTColor.ink)
                    Text(LTCopy.s116ZeroEmptySub).font(LTFont.ui(14, weight: .regular)).foregroundStyle(LTColor.ink2)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.vertical, 28).padding(.horizontal, R.rowInset)
                .accessibilityElement(children: .combine)
            }
        }
        .background(LTColor.surface3, in: card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.zero.everyone")
    }

    // MARK: 部品

    private func sectionTitle(_ t: String) -> some View {
        Text(t).font(LTFont.ui(20, weight: .bold)).foregroundStyle(LTColor.ink)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 4).padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }

    private var separator: some View {
        Rectangle().fill(LTColor.hairline2).frame(height: 0.5).padding(.leading, R.separatorInset).accessibilityHidden(true)
    }

    private func personRow(_ p: FriendSuggestionS73, sub: String?, image: UIImage?, sent: Bool, busy: Bool,
                           onAdd: @escaping () -> Void, onHide: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                LTAvatar(name: p.name, id: p.uid, image: image, size: R.avatar)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name.isEmpty ? LTCopy.wordFriend : p.name).font(LTFont.ui(16, weight: .semibold)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if let sub { Text(sub).font(LTFont.ui(14, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8) }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            Button(action: onAdd) {
                PersonRowActionLabel(title: sent ? LTCopy.actionRequested : LTCopy.actionRequest, kind: sent ? .outline : .white,
                                     systemImage: sent ? nil : "plus", busy: busy)
            }
            .buttonStyle(.lt(.button, haptic: nil)).disabled(busy || sent)
            .accessibilityLabel(sent ? LTCopy.actionRequested : LTCopy.actionRequest)
            .accessibilityIdentifier("home.zero.add")
        }
        .padding(.horizontal, R.rowInset)
        .frame(minHeight: R.rowHeight)
        .contentShape(Rectangle())
        .contextMenu {
            Button(LTCopy.s116ZeroHide, systemImage: "eye.slash", action: onHide)
        }
    }

    private var placeholderRow: some View {
        HStack(spacing: 12) {
            Circle().fill(LTColor.surface1).frame(width: R.avatar, height: R.avatar)
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(LTColor.surface1).frame(width: 110, height: 12)
                Capsule().fill(LTColor.surface1).frame(width: 74, height: 10)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, R.rowInset)
        .frame(minHeight: R.rowHeight)
    }

    private func footerButton(_ title: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Text(title).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink).opacity(busy ? 0 : 1)
                if busy { ProgressView().controlSize(.small).tint(LTColor.ink) }
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.lt(.button))
        .disabled(busy)
    }
}
