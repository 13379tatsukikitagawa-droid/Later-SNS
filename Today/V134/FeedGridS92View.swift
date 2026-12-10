import SwiftUI

// 段階92:みんなの 投稿(BeReal の 上に 引っぱる 一覧)。
// Home の Friends を いちばん 上で 80pt 引っぱって はなす(または「きのう」の 横の 格子)→ 全画面の 3列。
// ひらいた 投稿は 写真(動画は ポスター)・ まだの 人は LockedPostV86 と 同じ 小さな ぼかし + 鍵(本物の 写真は 出さない)。
// 引っぱる 動きは Home の 読みなおしと かさなる ので、Home の 引っぱって 読みなおすは やめ、ひらく 時に 読みなおす(一覧の 中は 引っぱって 読みなおせる)。

enum FeedGridRulesS92 {
    /// はなすと ひらく 引っぱりの 長さ(pt)
    static let threshold: CGFloat = 80
    static let columns = 3
    static let spacing: CGFloat = 6
    static let tileRadius: CGFloat = 14

    /// スクロールの 位置(上の 余白を 足した 値 ・ 0 = いちばん 上)から 引っぱった 長さ。1pt ずつ(同じ 値は 書かない)
    static func pull(offsetY: CGFloat) -> CGFloat { max(0, -offsetY).rounded() }
    static func progress(_ pull: CGFloat) -> CGFloat { min(1, max(0, pull / threshold)) }
    static func armed(_ pull: CGFloat) -> Bool { pull >= threshold }
    /// 引っぱりの 印の 見え方(12pt までは 出さない)
    static func hintOpacity(_ pull: CGFloat) -> Double { Double(min(1, max(0, (pull - 12) / 40))) }
    /// 夜(9:00 まえ)と 友だち 0人は 一覧を 出さない(見る 物が ない ・ 夜は スクロールも 止まる)
    static func enabled(night: Bool, noFriends: Bool) -> Bool { !night && !noFriends }

    /// 1マスの 中身。ひらいて いない 1枚は 本物の 写真を 読まない
    enum Media {
        case photo(YesterdayV64Input.Photo)
        /// image = 小さな ぼかしの 元(LockedPostV86.plate で ぼかす)・ plate = すでに ぼかした 絵
        case locked(image: UIImage?, plate: UIImage?)
    }
    static func media(_ p: YesterdayV64Input.Post) -> Media {
        if p.published, let first = p.photos.first {
            return first.opened ? .photo(first) : .locked(image: nil, plate: first.lockedPlate)
        }
        return .locked(image: p.locked.first?.image, plate: nil)
    }
    static func isLocked(_ p: YesterdayV64Input.Post) -> Bool { if case .locked = media(p) { return true }; return false }
    /// 枚数(2枚 以上で 重ねの 印)
    static func shots(_ p: YesterdayV64Input.Post) -> Int { p.published && !p.photos.isEmpty ? p.photos.count : p.locked.count }

    /// 名前の 下の 1行:ひらいた 写真は「16時間20分待った」(撮った 時刻が 無ければ 投稿の 日)・ まだは 撮った 時刻
    static func subtitle(_ p: YesterdayV64Input.Post) -> String {
        switch media(p) {
        case .photo(let ph): return ph.captured.map { HomeV134Rules.waitedLabel(captured: $0) } ?? p.when
        case .locked: return p.locked.first?.time ?? ""
        }
    }

    /// 名前 か @ID で しぼる(大文字 小文字 ・ 先頭の @ を 気に しない)。空なら 全部
    static func filter(_ posts: [YesterdayV64Input.Post], query: String, handle: (String) -> String?) -> [YesterdayV64Input.Post] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let bare = q.hasPrefix("@") ? String(q.dropFirst()) : q
        guard !bare.isEmpty else { return posts }
        return posts.filter { p in
            p.name.lowercased().contains(bare) || (handle(p.friendID)?.lowercased().contains(bare) ?? false)
        }
    }
}

/// 引っぱった 長さ(Home の 本体を 1コマごとに 組みなおさない ため、印 だけが 読む)
@Observable final class FeedPullS92 {
    var distance: CGFloat = 0
    private(set) var armed = false
    #if DEBUG
    /// 見本どり 用:引っぱった 長さを 止めて 見せる(`-debugPullHint`)
    var debugPinned: CGFloat?
    #endif

    /// 長さを 書く。こえた 時に 1回 notch
    func update(_ d: CGFloat, enabled: Bool) {
        var d = enabled ? d : 0
        #if DEBUG
        if let p = debugPinned { d = p }
        #endif
        if d != distance { distance = d }
        let a = FeedGridRulesS92.armed(d)
        if a != armed {
            armed = a
            if a { Haptics.play(.notch) }
        }
    }
    /// はなした:こえて いたら true(1回 だけ)
    func release() -> Bool {
        guard armed else { return false }
        armed = false
        return true
    }
}

/// 引っぱった 間の 印:格子 + 「引っぱってみんなの投稿」。こえると 白く 満ちて「はなすとひらく」
struct FeedPullHintS92: View {
    var pull: FeedPullS92
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let d = pull.distance, p = FeedGridRulesS92.progress(d), armed = FeedGridRulesS92.armed(d)
        HStack(spacing: 7) {
            Image(systemName: armed ? "square.grid.3x3.fill" : "square.grid.3x3").font(LTFont.fixed(13, weight: .bold))
            Text(armed ? LTCopy.s92GridRelease : LTCopy.s92GridPull).font(LTFont.ui(13, weight: .heavy)).lineLimit(1)
        }
        .foregroundStyle(armed ? LTColor.bg : LTColor.ink)
        .padding(.horizontal, 14).frame(height: 34)
        .background {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(LTColor.ink).scaleEffect(x: max(0.001, p), anchor: .leading).opacity(armed ? 1 : 0.22)
            }
        }
        .clipShape(Capsule())
        .scaleEffect(reduceMotion ? 1 : 0.82 + 0.18 * p)
        .opacity(FeedGridRulesS92.hintOpacity(d))
        .offset(y: max(0, d / 2 - 17))
        .animation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion), value: armed)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 全画面の 一覧(上に さがす ・ 3列)
struct FeedGridS92View: View {
    let posts: [YesterdayV64Input.Post]
    var onOpen: (YesterdayV64Input.Post) -> Void
    var onLocked: (YesterdayV64Input.Post) -> Void
    var onRefresh: (() async -> Void)?
    var onClose: () -> Void

    @State private var query = ""
    @FocusState private var searching: Bool

    private var shown: [YesterdayV64Input.Post] {
        FeedGridRulesS92.filter(posts, query: query) { PeopleStoreV147.shared.person($0)?.handle }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(LTCopy.s92GridTitle).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Spacer()
                    LTCircleButton(systemImage: "xmark", label: LTCopy.s92GridClose, style: .solid, haptic: .sheet) { onClose() }
                        .accessibilityIdentifier("grid.close")
                }
            }
            .padding(.horizontal, LTSpacing.gutter).padding(.top, 6)
            searchField.padding(.horizontal, LTSpacing.gutter).padding(.top, 10).padding(.bottom, 12)
            ScrollView {
                if posts.isEmpty || shown.isEmpty {
                    Text(posts.isEmpty ? LTCopy.s92GridEmpty : LTCopy.s92GridNomatch)
                        .font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .frame(maxWidth: .infinity).padding(.top, 80)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: FeedGridRulesS92.spacing), count: FeedGridRulesS92.columns),
                              spacing: FeedGridRulesS92.spacing) {
                        ForEach(shown) { p in
                            Button { if FeedGridRulesS92.isLocked(p) { onLocked(p) } else { onOpen(p) } } label: { FeedGridTileS92(post: p) }
                                .buttonStyle(.lt(.card, haptic: FeedGridRulesS92.isLocked(p) ? nil : .tap))
                        }
                    }
                    .padding(.horizontal, LTSpacing.gutter - 6)
                    .padding(.bottom, 40)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .ltRefreshable(onRefresh)
        }
        .background(LTColor.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("feed.grid")
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(LTFont.fixed(15, weight: .semibold)).foregroundStyle(LTColor.ink2)
            TextField(LTCopy.s92GridSearch, text: $query)
                .font(LTFont.ui(16)).foregroundStyle(LTColor.ink)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search).focused($searching)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(LTFont.fixed(16)).foregroundStyle(LTColor.ink2).frame(width: 44, height: 44)
                }.buttonStyle(.lt(.icon, haptic: .select)).accessibilityLabel(LTCopy.s92GridClose)
            }
        }
        .padding(.leading, 14).padding(.trailing, query.isEmpty ? 14 : 0)
        .frame(height: 44)
        .background(Color.white.opacity(0.08), in: Capsule())
        .overlay(Capsule().strokeBorder(LTColor.hairline))
    }
}

/// 1マス:3:4 ・ 角丸 14 ・ 左下に 名前 + 待った 時間 ・ 右上に 枚数(2枚 以上)
struct FeedGridTileS92: View {
    let post: YesterdayV64Input.Post

    var body: some View {
        let media = FeedGridRulesS92.media(post), locked = FeedGridRulesS92.isLocked(post), shots = FeedGridRulesS92.shots(post)
        Color.clear
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay { mediaView(media) }
            .overlay {
                if locked {
                    Color.black.opacity(0.22)
                    Image(systemName: "lock.fill").font(LTFont.fixed(18, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(post.name).font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                    let sub = FeedGridRulesS92.subtitle(post)
                    if !sub.isEmpty {
                        Text(sub).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .bottom) {
                    LinearGradient(colors: [.black.opacity(0), .black.opacity(0.62)], startPoint: .top, endPoint: .bottom).frame(height: 64)
                }
            }
            .overlay(alignment: .topTrailing) {
                if shots > 1 {
                    HStack(spacing: 3) {
                        Image(systemName: "square.stack.fill").font(LTFont.fixed(10, weight: .bold))
                        Text("\(shots)").font(LTFont.ui(11, weight: .heavy)).monospacedDigit()
                    }
                    .foregroundStyle(.white).padding(.horizontal, 7).frame(height: 22)
                    .background(Color.black.opacity(0.45), in: Capsule())
                    .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: FeedGridRulesS92.tileRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: FeedGridRulesS92.tileRadius, style: .continuous).strokeBorder(LTColor.hairline))
            .contentShape(RoundedRectangle(cornerRadius: FeedGridRulesS92.tileRadius, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(locked ? LTCopy.s86LockedA11y(name: post.name) : String(localized: "\(post.name)の投稿"))
            .accessibilityValue([FeedGridRulesS92.subtitle(post), shots > 1 ? LTCopy.s92GridShotsA11y(count: "\(shots)") : ""].filter { !$0.isEmpty }.joined(separator: "。"))
            .accessibilityIdentifier(locked ? "grid.tile.locked" : "grid.tile")
    }

    @ViewBuilder private func mediaView(_ media: FeedGridRulesS92.Media) -> some View {
        switch media {
        case .photo(let ph):
            FeedPhotoReaderV25(photo: ph) { img in
                ZStack {
                    LTColor.surface2
                    if let img { Image(uiImage: img).resizable().scaledToFill() }
                    if ph.video != nil {
                        Image(systemName: "play.fill").font(LTFont.fixed(12, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 26, height: 26).background(Color.black.opacity(0.45), in: Circle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(6)
                    }
                }
            }
        case .locked(let image, let plate):
            ZStack {
                LTColor.surface2
                if let plate { Image(uiImage: plate).resizable().scaledToFill() }
                else if let image, let p = post.locked.first { Image(uiImage: LockedPostV86.plate(id: p.id, image)).resizable().scaledToFill() }
                else {
                    LinearGradient(colors: [LTAvatarRules.color(for: LTAvatarRules.key(name: post.name, id: post.friendID)).opacity(0.55), LTColor.surface2],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
        }
    }
}
