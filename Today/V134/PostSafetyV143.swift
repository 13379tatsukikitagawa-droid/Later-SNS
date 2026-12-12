import SwiftUI

// v143 Phase 2:投稿の「…」(ミュート / この投稿を報告 / ブロック / やめる)と、見出し・最後の 文言の きまり。
// ミュートは 端末の 中だけ(CloudKit も Worker も 変えない)。ブロック・報告は 今の `ModerationService` を 使う。

/// ミュートした Friend(端末の 中だけ)。ミュートすると Home の 投稿と 丸から 外れる。「もどす」で 戻せる
enum MutedFriendsStore {
    private static let key = "later.mutedFriends.v143"

    static var ids: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }

    static func mute(_ id: String) {
        guard !id.isEmpty else { return }
        var s = ids; s.insert(id)
        UserDefaults.standard.set(Array(s), forKey: key)
    }

    static func unmute(_ id: String) {
        var s = ids; s.remove(id)
        UserDefaults.standard.set(Array(s), forKey: key)
    }

    static func unmuteAll() { UserDefaults.standard.removeObject(forKey: key) }
}

extension HomeV134Rules {
    /// 「きのう」の 右の 一言。F-B-01(決まり3):人数も「まだ」の 人も 出さない。のせた 人の 名前を 2人まで、3人目からは「など」(数なし)。
    /// 段階55:「あやほか」が 名前に 読めた ので「など」に(「れな、あやなどがのせた」)。だれも のせて いない 時は 空
    static func feedCaption(postedNames: [String]) -> String {
        let names = postedNames.map { $0.isEmpty ? String(localized: "友だち") : $0 }
        guard !names.isEmpty else { return "" }
        return names.prefix(2).joined(separator: "、") + (names.count > 2 ? LTCopy.s55FeedCaptionMore : "") + String(localized: "が投稿した")
    }

    /// 投稿の 一番 下の 文
    static let endTitle = String(localized: "きのうの投稿はここまで")
    static let endSub = String(localized: "次は、あしたの9:00")

    /// 丸の 並び:のせた 人(のせた 順)→ まだの 人。同じ グループの 中では 元の 順を 保つ
    static func orderedCircles<T>(_ items: [T], posted: (T) -> Bool) -> [T] {
        items.filter(posted) + items.filter { !posted($0) }
    }
}

/// 投稿の「…」。使える 操作は 4つ(やめる は メニューの 外を タップ)
struct PostMenuV143: View {
    var name: String
    /// nil = ミュートを 出さない(段階47:フォロー中の 投稿)
    var onMute: (() -> Void)?
    var onReport: () -> Void
    var onBlock: () -> Void
    /// 段階47:フォロー中の 投稿だけ「フォローをやめる」
    var onUnfollow: (() -> Void)? = nil

    var body: some View {
        Menu {
            if let onMute { Button { onMute() } label: { Label("ミュート", systemImage: "speaker.slash") } }
            PostMenuItemsS47(onReport: onReport, onBlock: onBlock, onUnfollow: onUnfollow)
            Button("やめる", role: .cancel) {}
        } label: {
            Image(systemName: "ellipsis").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink2)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .simultaneousGesture(TapGesture().onEnded { LTHaptics.play(.sheet) })
        .accessibilityLabel("\(name)の投稿のメニュー")
    }
}

// 段階55:まだ のせて いない 人の 大きな ぼかしの 板(PendingPostV143)は Home の 顔の 1列(HomeV134View.pendingRow)に かえて 消した
