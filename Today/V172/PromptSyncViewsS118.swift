import SwiftUI
import UIKit

// S118L:お題で撮る の チップ(撮る 画面)・ きのうの かたまり(Sync ・ お題 ・ Home の 友だちの 丸の 下)。
// 決まりは PromptSyncS118.swift。動きは opacity ・ offset だけ ・ くり返しの 動きなし ・ 視差効果を へらす 時は フェード だけ。
// ライムは 使わない(押す 主役は 今までどおり 撮る)。人数は 出さない(名前は 2人まで)・ 写真は 傾けない。

// MARK: - お題で撮る(撮る 画面の 上の 行)

struct PromptChipS118: View {
    let isOn: Bool
    /// せまい 時:絵 だけの 丸(44pt ・ 名前は VoiceOver で 読む)
    var iconOnly = false
    var action: () -> Void

    var body: some View {
        Button {
            LTHaptics.play(.select)
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: isOn ? "text.bubble.fill" : "text.bubble").font(LTFont.fixed(iconOnly ? 15 : 12, weight: .bold))
                if !iconOnly { Text(LTCopy.s118PromptChip).ltText(.buttonSmall).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(isOn ? LTColor.bg : LTColor.ink2)
            .padding(.horizontal, iconOnly ? 0 : 12).frame(width: iconOnly ? 44 : nil, height: iconOnly ? 44 : 32)
            .background(isOn ? LTColor.ink : Color.white.opacity(0.1), in: Capsule())
            .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1).opacity(isOn ? 0 : 1))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147())
        .accessibilityIdentifier("tag.prompt")
        .accessibilityLabel(LTCopy.s118PromptChip)
        .accessibilityValue(isOn ? String(localized: "オン") : String(localized: "オフ"))
        .accessibilityHint(isOn ? LTCopy.s118PromptChipOnA11y : "")
        .accessibilityAddTraits(.isToggle)
    }
}

// MARK: - きのうの かたまり(Home)

/// 友だちの 丸の 下:Sync(2人まで)・ きのうの お題。どれも 無ければ 何も 出さない(間も あけない)
struct PromptSyncSectionsS118: View {
    var posts: [YesterdayV64Input.Post]
    var mine: [YesterdayV64Input.Photo]
    var now: Date
    /// 友だちの 投稿を ひらく(ストーリー)
    var onOpen: (String) -> Void
    /// 自分の きのうを ひらく
    var onOpenMine: () -> Void

    private var yday: String { PromptSyncDayS118.key(now.addingTimeInterval(-86_400)) }

    var body: some View {
        let s = PromptSyncFeedS118.syncPairs(posts: posts, mine: mine), p = PromptSyncFeedS118.promptTiles(posts: posts, mine: mine, key: yday)
        if !s.isEmpty || !p.isEmpty {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(s) { pair in SyncCardS118(pair: pair, mine: photo(mine: pair.minePhoto), friend: photo(post: pair.postID, id: pair.friendPhoto), day: yday) { onOpen(pair.postID) } }
                if !p.isEmpty, let q = PromptSyncFeedS118.promptText(forKey: yday) {
                    strip(title: q, sub: [LTCopy.s118PromptSection, PromptSyncFeedS118.names(p.filter { !$0.isMine }.map(\.name))].filter { !$0.isEmpty }.joined(separator: " · "), tiles: p)
                }
            }
            .padding(.top, 28)                          // 中身が ある 時 だけ 間を あける
        }
    }

    private func photo(mine id: String) -> YesterdayV64Input.Photo? { mine.first { $0.id == id } }
    private func photo(post: String, id: String) -> YesterdayV64Input.Photo? { posts.first { $0.id == post }?.photos.first { $0.id == id } }

    /// 見出し(お題の 文)+ 1行 + 横に ならぶ 写真
    private func strip(title: String, sub: String, tiles: [PromptSyncFeedS118.Tile]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).ltText(.heading(20)).foregroundStyle(LTColor.ink).lineLimit(2).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: sub).ltText(.caption).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, LTSpacing.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(tiles) { t in
                        let ph = t.isMine ? photo(mine: t.photo) : photo(post: t.postID, id: t.photo)
                        Button { if t.isMine { onOpenMine() } else { onOpen(t.postID) } } label: { PromptSyncTileS118(photo: ph, name: t.name) }
                            .buttonStyle(.lt(.card, haptic: .tap))
                            .accessibilityLabel(t.isMine ? LTCopy.s118SyncYou : String(localized: "\(t.name)の投稿"))
                    }
                }
                .padding(.horizontal, LTSpacing.gutter)
            }
        }
        .accessibilityIdentifier("home.prompt.section")
    }
}

struct PromptSyncTileS118: View {
    var photo: YesterdayV64Input.Photo?
    var name: String
    var width: CGFloat = 112
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PromptSyncPhotoS118(photo: photo).frame(width: width, height: width * 4 / 3)
            Text(verbatim: name).ltText(.caption).foregroundStyle(LTColor.ink).lineLimit(1).frame(width: width, alignment: .leading)
        }
    }
}

struct PromptSyncPhotoS118: View {
    var photo: YesterdayV64Input.Photo?
    var radius: CGFloat = 18
    var body: some View {
        FeedPhotoReaderV25(photo: photo) { img in
            ZStack {
                LTColor.surface2
                if let img { Image(uiImage: img).resizable().scaledToFill() }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// Sync:自分の 1枚と 友だちの 1枚が 左右に(左右から まっすぐ 寄る ・ 1回 だけ)。札は「Sync」と 時刻。1日 1回 どくん どくん
struct SyncCardS118: View {
    let pair: PromptSyncFeedS118.SyncPair
    var mine: YesterdayV64Input.Photo?
    var friend: YesterdayV64Input.Photo?
    var day: String
    var onOpen: () -> Void
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(verbatim: LTCopy.s118SyncLabel).ltText(.buttonSmall).foregroundStyle(LTColor.bg)
                    .padding(.horizontal, 10).frame(height: 24).background(LTColor.ink, in: Capsule())
                Text(verbatim: LTCopy.clock(pair.at, timeZone: PromptSyncDayS118.calendar().timeZone)).ltText(.caption).monospacedDigit().foregroundStyle(LTColor.ink2)
                Spacer(minLength: 0)
            }
            Text(LTCopy.s118SyncLine(name: pair.name)).ltText(.title).foregroundStyle(LTColor.ink).lineLimit(2).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onOpen) {
                HStack(spacing: 8) {
                    side(mine, name: LTCopy.s118SyncYou, from: -1)
                    side(friend, name: pair.name, from: 1)
                }
            }
            .buttonStyle(.lt(.card, haptic: .tap))
        }
        .padding(.horizontal, LTSpacing.gutter)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.sync")
        .onAppear {
            guard !shown else { return }
            withAnimation(reduceMotion ? LTMotion.list : LTMotion.spring) { shown = true }
            if PromptSyncFeedS118.shouldFeelSync(day: day) { PromptSyncFeedS118.markSyncFelt(day: day); LTHaptics.play(.sync) }
        }
    }

    private func side(_ p: YesterdayV64Input.Photo?, name: String, from: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            PromptSyncPhotoS118(photo: p, radius: 20).aspectRatio(3 / 4, contentMode: .fit)
            Text(verbatim: name).ltText(.caption).foregroundStyle(LTColor.ink).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .opacity(shown ? 1 : 0)
        .offset(x: shown || reduceMotion ? 0 : 28 * from)
    }
}
