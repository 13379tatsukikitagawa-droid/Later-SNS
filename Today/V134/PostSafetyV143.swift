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
    /// 「きのう」の 右の 一言。F-B-01(決まり3):人数も「まだ」の 人も 出さない。のせた 人の 名前を 2人まで、3人目からは「ほか」(数なし)。
    /// だれも のせて いない 時は 空(見出しの 横に 何も 出さない)
    static func feedCaption(postedNames: [String]) -> String {
        let names = postedNames.map { $0.isEmpty ? "友だち" : $0 }
        guard !names.isEmpty else { return "" }
        return names.prefix(2).joined(separator: "、") + (names.count > 2 ? "ほか" : "") + "がのせた"
    }

    /// 投稿の 一番 下の 文
    static let endTitle = "きのうの投稿はここまで"
    static let endSub = "次は、あしたの9:00"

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
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).foregroundStyle(LTColor.ink2)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .simultaneousGesture(TapGesture().onEnded { LTHaptics.play(.sheet) })
        .accessibilityLabel("\(name)の投稿のメニュー")
    }
}

/// v140〜:まだ のせて いない Friend。大きな ぼかしの 板(3:4)+ 場所。撮った 時刻は 出さない。
/// めくる・ダブルタップ・返信は できない。「…」は 使える。
/// 元の 写真は 届いて いない(のせる 前の 写真は 送らない)ので、板は Friendの 色から 作った 淡い ぼかしを 使う。
struct PendingPostV143: View {
    var post: YesterdayV64Input.Post
    var onMute: () -> Void
    var onReport: () -> Void
    var onBlock: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Group { if let a = post.avatar { Image(uiImage: a).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(post.name)) } }
                    .frame(width: 36, height: 36).clipShape(Circle()).saturation(0.6).opacity(0.8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(post.name).font(LTFont.ui(15.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
                    Text("まだひらいていない").font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2)
                }
                Spacer()
                PostMenuV143(name: post.name, onMute: onMute, onReport: onReport, onBlock: onBlock)
            }.padding(.leading, 14).padding(.trailing, 2)
            NotPostedYetPhoto(thumbnail: Image(uiImage: Self.blurredPlate(for: post.name)))
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
                .padding(.horizontal, 10).padding(.top, 10)
                .accessibilityLabel("\(post.name)の写真。まだひらいていません")
            if !post.place.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "mappin").font(.system(size: 12, weight: .semibold))
                    Text(post.place).font(LTFont.ui(13, weight: .semibold))
                }
                .foregroundStyle(LTColor.ink2).padding(.horizontal, 12).frame(height: 32)
                .background(Color.white.opacity(0.07), in: Capsule())
                .padding(.horizontal, 14).padding(.top, 12)
            }
        }.padding(.bottom, 8)
    }

    /// 小さな 板を 1回だけ ぼかして キャッシュ(V64Images)。大きく 引きのばして 使う
    static func blurredPlate(for name: String) -> UIImage {
        V64Images.blurred(key: "np-\(name)", source: plate(for: name), maxPixel: 48, radius: 5, saturation: 0.9)
    }

    /// 24×32 の 小さな 板(Friendの 色 → ミルク色)。ぼかしは 表示側で かける
    static func plate(for name: String) -> UIImage {
        let size = CGSize(width: 24, height: 32)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let base = UIColor(HomeV134Parts.color(name))
            let colors = [base.withAlphaComponent(0.85).cgColor, UIColor(red: 0.92, green: 0.91, blue: 0.89, alpha: 1).cgColor, UIColor(red: 0.5, green: 0.47, blue: 0.45, alpha: 1).cgColor]
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.5, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
        }
    }
}
