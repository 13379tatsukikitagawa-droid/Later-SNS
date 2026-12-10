import SwiftUI

// v134 Phase 2:あなたのきのう(カード)と 投稿(写真 + タグ + 返信)。

/// あなたのきのう:ぼかした サムネ 3枚の 重なり + 鍵 / 文言 / 右に ライムの「撮る」。ひらいた 写真は はっきり + ライムの 細い 輪。
struct YesterdayCardV134: View {
    var input: YesterdayV64Input
    var onShoot: () -> Void
    /// v143:ひらいた 後は カードを タップして 自分の きのうを 大きく 見られる
    var onOpen: () -> Void = {}
    @State private var nudge = 0

    private var opened: Int { input.mine.filter(\.opened).count }
    private var card: HomeV134Rules.YesterdayCard {
        HomeV134Rules.yesterdayCard(opened: opened, total: input.mine.count, shots: input.shotsUsed, night: HomeV134Rules.isNight(input.now))
    }

    var body: some View {
        HStack(spacing: 14) {
            thumbs.notYetLift(trigger: nudge)                       // F-Z-15:ベールが 4pt 浮いて 戻る
            VStack(alignment: .leading, spacing: 4) {
                Text("あなたのきのう").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                // 段階55:句で 折る(「1枚」と「ひらく」の 間で 切れない ように、入らない 時は 字を 少し 小さく)
                ViewThatFits(in: .horizontal) {
                    Text(card.line1).lineLimit(1)
                    Text(HomeV134Rules.yesterdayLineShort(card.line1)).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                }
                .font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
                if let l2 = card.line2 { Text(l2).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(2) }
            }
            Spacer(minLength: 4)
            button
        }
        .padding(LTSpacing.m).frame(minHeight: 100)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        // F-Z-15:まだ 1枚も ひらいて いない 時は 叱らない(knock + ベールが 浮く)。ひらく 条件は カードの 1行(line1)
        .ltOnTap { if opened > 0 { onOpen() } else { NotYetV171.touch(condition: card.line1); nudge += 1 } }   // 段階83:onOpen が 鳴らさなければ tick
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "自分のきのうを見る") { if opened > 0 { onOpen() } }
    }

    private var thumbs: some View {
        let items = Array(input.mine.prefix(3))
        return ZStack(alignment: .bottomTrailing) {
            ZStack(alignment: .leading) {
                if items.isEmpty {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06)).frame(width: 56, height: 74)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { i, p in
                    thumb(p).offset(x: CGFloat(i) * 15).zIndex(Double(i))
                }
            }.frame(width: 56 + CGFloat(max(0, items.count - 1)) * 15, height: 76, alignment: .leading)
            if opened < max(1, input.mine.count) {
                Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 24, height: 24).background(.black, in: Circle()).overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                    .offset(x: 4, y: 4)
            }
        }.accessibilityHidden(true)
    }

    private func thumb(_ p: YesterdayV64Input.Photo) -> some View {
        Group {
            if let img = p.image { Image(uiImage: img).resizable().scaledToFill().blur(radius: p.opened ? 0 : 7).saturation(p.opened ? 1 : 0.7) }
            else { Color(hex6: 0x2A2A2E) }
        }
        .frame(width: 56, height: 74).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.opened ? LTColor.lime : Color.black, lineWidth: p.opened ? 1.2 : 2))
    }

    @ViewBuilder private var button: some View {
        switch card.button {
        case .shoot:
            // 段階55:主ボタンの 形(PrimaryButtonStyle ・ ライムは この カードで 1つ)。振動は onShoot の 中で 1回
            Button(action: onShoot) { Text("撮る") }
                .buttonStyle(PrimaryButtonStyle(kind: .lime, size: .regular, haptic: nil))
                .frame(width: 84)
        case .tomorrow: grayButton(String(localized: "また明日"))
        case .from9: grayButton(String(localized: "9:00から"))
        }
    }

    private func grayButton(_ t: String) -> some View {
        Text(t).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 14).frame(minHeight: 44)
            .background(Color.white.opacity(0.08), in: Capsule()).accessibilityAddTraits(.isStaticText)
    }
}

/// 投稿 1つ:アバター + 名前 + 「16:42に撮った」/ 写真(3:4 ・ 角丸 24)/ タグ。
/// 段階91:写真の 右下に 縦の 列(チャットで送る ・ コメント ・ シール)・ 右上に レコード(曲)・ 貼られた シール ・ 長押しで 大きく ひらく。
/// 前の 下の「◯◯に返信」の 帯は なくした(こっそりの 返信 = 紙ひこうきで 投稿した 人に 送る ・ みんなに = コメント)
struct PostV134: View {
    var post: YesterdayV64Input.Post
    /// 段階91:使わない(返信の 帯は なくした ・ 呼ぶ 側の 形は のこす)
    var onReply: () -> Void
    /// v143:「…」(ミュート / 報告 / ブロック)
    var onMute: () -> Void = {}
    var onReport: () -> Void = {}
    var onBlock: () -> Void = {}
    /// 段階47:フォロー中の 公開垢の 投稿で「フォローをやめる」(nil = 友だちの 投稿)
    var onUnfollow: (() -> Void)? = nil
    @State private var index = 0
    @State private var pressed = false
    /// F-B-10:左右の 判定は カードの 幅(画面の 幅では ない)
    @State private var mediaSize: CGSize = .zero
    /// 段階91:シールの 箱 ・ ドラッグ中の シール ・ シート ・ 大きく ひらく
    @State private var trayOpen = false
    @State private var dragging: (kind: PostStickerKindV91, at: CGPoint)?
    @State private var sheet: SheetKind?
    @State private var zoomed = false
    @State private var zoomSound: String?
    @State private var suppressTap = false
    @Namespace private var zoomNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum SheetKind: String, Identifiable { case comments, share; var id: String { rawValue } }

    private var photo: YesterdayV64Input.Photo { post.photos[min(index, post.photos.count - 1)] }
    /// 段階91:縦の 列を 出す(友だちの のせた 1枚 だけ ・ フォロー中の 公開垢 には 出さない)
    private var social: Bool {
        if DirectMessages.canChat(with: post.friendID, isFriend: !post.followed) { return true }
        return PostSocialStoreV91.shared.sample && !post.followed
    }
    private var store: PostSocialStoreV91 { PostSocialStoreV91.shared }
    private var seed: PostSocialStoreV91.Entry { .init(comments: photo.commentCount, stickers: photo.stickers) }
    private var entry: PostSocialStoreV91.Entry { store.entry(photo.id, seed: seed) }
    private var space: String { "postMedia-\(post.id)" }
    /// 段階70:「14:05に撮った · 渋谷」(どちらか 無ければ ある 方 だけ ・ 両方 無ければ nil)
    private var shotLine: String? {
        let place = photo.place ?? (post.place.isEmpty ? nil : post.place)
        let parts = [photo.captured.map { String(localized: "\(HomeV134Rules.clock($0))に撮った") }, place].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                LTAvatar(name: post.name, id: post.friendID, image: post.avatar, size: 36)    // 段階55:人の 丸は 1つの 部品
                    .frame(width: 44, height: 44).opensProfile(post.friendID)           // v147 S5:アイコンを 押すと その 人の プロフィール
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(post.name).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                        if post.followed { FollowingTagS47() }                           // 段階47:友だちでは ない(フォロー中)
                    }
                    // 段階70:撮った 時刻の 横に 場所(写真ごと ・ 無ければ 投稿の 場所)
                    if let line = shotLine {
                        Text(line).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(1)
                    }
                }.opensProfile(post.friendID)
                Spacer()
                PostMenuV143(name: post.name, onMute: post.followed ? nil : onMute, onReport: onReport, onBlock: onBlock, onUnfollow: onUnfollow)
            }.padding(.leading, LTSpacing.gutter - 4).padding(.trailing, 2)      // 段階55:丸の 見た目の 端が 16(44 の 枠の 中に 36)
            // 段階47:フォロー中の 投稿は 名前の 行の 長押しでも 通報 ・ ブロック ・ フォローをやめる(写真の 長押しは 大きく ひらく)
            .contextMenu { if post.followed { PostMenuItemsS47(onReport: onReport, onBlock: onBlock, onUnfollow: onUnfollow) } }
            photoView.padding(.horizontal, LTSpacing.feedPhotoInset).padding(.top, 10)
            chips.padding(.horizontal, LTSpacing.gutter).padding(.top, LTSpacing.m)
        }
        .id("post-\(post.id)")
        .padding(.bottom, 8)
        .sheet(item: $sheet) { k in
            switch k {
            case .comments:
                PostCommentsSheetV91(shotID: photo.id, ownerName: post.name, seed: seed)
                    .presentationDetents([.medium, .large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
            case .share:
                PostShareSheetV91(shotID: photo.id, ownerID: post.friendID, ownerName: post.name, thumb: shownImage(photo))
                    .presentationDetents([.medium, .large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
            }
        }
        .fullScreenCover(isPresented: $zoomed) {
            Group {
                if reduceMotion {
                    PostMediaViewerV91(photos: post.photos, index: index, soundSourceID: zoomSound) { closeViewer() }
                } else {
                    PostMediaViewerV91(photos: post.photos, index: index, soundSourceID: zoomSound) { closeViewer() }
                        .navigationTransition(.zoom(sourceID: "media-\(post.id)", in: zoomNS))
                }
            }
            .presentationBackground(.clear)
        }
        #if DEBUG
        .task { await debugOpen() }
        #endif
    }

    private var photoView: some View {
        let p = photo
        return FeedPhotoReaderV25(photo: p) { shownImage in       // 段階25:友だちの 写真は 出て いる 間 だけ にぎる
            ZStack {
                LTColor.surface2
                if let img = shownImage {
                    // F-B-10:まだの 写真は 1回 だけ 作った 小さい ぼかしの 絵(表示の たびに blur を かけない)
                    if p.opened { Image(uiImage: img).resizable().scaledToFill() }
                    else { Image(uiImage: p.lockedPlate ?? Self.lockedImage(id: p.id, img)).resizable().scaledToFill() }   // ふつうは 受けとった 時に 作った 絵(lockedPlate)
                } else {
                    // 段階55:写真が まだ 来て いない 間は 読みこみの 形(5秒で「読みこめませんでした」［もう一度］)。待った 時間 ・ 日付は 写真が 出てから
                    // 動画は ポスターが なくても 下の ShotVideoView が 流す(読みこみの 形は その 下に かくれる)
                    FeedPhotoPendingV55(locked: !p.opened, key: p.id, imageKey: p.imageKey)
                        .id(p.id)       // めくった 写真は 新しく 待つ(前の 写真の 失敗を 引きつがない)
                }
                if !p.opened, shownImage != nil { Image(systemName: "lock.fill").font(LTFont.fixed(22, weight: .semibold)).foregroundStyle(.white.opacity(0.85)) }
                // 段階40:動画は ポスターの 上で 流す(見えて いる 間 だけ 消音 ・ 右下の スピーカーで 音)。ひらく 前は 流さない
                // 段階91:スピーカーは 右下の 列の 下(列と 重ねない)
                if p.opened, let v = p.video { ShotVideoView(source: v, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 8)) }
            }
            .overlay(alignment: .topLeading) {
                if p.opened, shownImage != nil || p.video != nil, let c = p.captured {
                    WaitedBadgeV171(captured: c)
                        .padding(.leading, LTSpacing.m).padding(.top, post.photos.count > 1 ? 26 : 14)
                }
            }
            .overlay(alignment: .bottomLeading) {
                // 段階91:右下は 列 なので 日付は 左下へ
                if p.opened, shownImage != nil || p.video != nil, let c = p.captured { DateStamp(text: HomeV134Rules.stamp(c)).padding(.leading, 16).padding(.bottom, 14) }
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .overlay(alignment: .top) {
            if post.photos.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<post.photos.count, id: \.self) { i in Capsule().fill(i <= index ? Color.white : Color.white.opacity(0.35)).frame(height: 3) }
                }.padding(.horizontal, 12).padding(.top, 10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { mediaSize = $0 }
        .matchedTransitionSource(id: "media-\(post.id)", in: zoomNS)
        .onTapGesture { location in
            if suppressTap { suppressTap = false; return }          // 長押しで ひらいた あとの はなしは めくらない
            if trayOpen { withAnimation { trayOpen = false }; return }
            // 押すと 少し ちぢむ(振動は なし)
            pressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { pressed = false }
            // 左 40% ・ 右 60% の タップで 前後の 写真(カードの 幅で 分ける ・ F-Z-10:UIScreen は 読まない)
            step(location.x < mediaSize.width * 0.4 ? -1 : 1)
        }
        // 段階91:長押し(0.35秒)で 大きく ひらく。UIKit の 長押し(10pt 動いたら やめる)なので たての スクロールを とめない
        .gesture(MediaLongPressV91 { openViewer() })
        // F-B-10:読み上げは 1つの「調整できる」要素。名前 = 見えて いる 名前・値「16時間20分待った。3枚中2枚」。上下スワイプで 前後に めくる
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("post.photo")
        .accessibilityLabel(post.name)
        .accessibilityValue(HomeV134Rules.cardSpokenValue(index: min(index, post.photos.count - 1), count: post.photos.count, captured: p.captured, opened: p.opened))
        .accessibilityAction(named: LTCopy.s91PostZoomA11y) { openViewer() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
        // 段階91:写真の 上の 部品(読み上げでは 写真と 別の 要素 ・ 写真の タップ ・ 長押しの 外)
        .overlay {
            // 貼られた シール(自分の 1枚 だけ 長押しで はがせる ・ ほかは 押せない)
            if photo.opened, mediaSize.width > 0 {
                PostStickerLayerV91(stickers: entry.stickers, size: mediaSize) { peel() }
                    .animation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion), value: entry.stickers)
                    .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
            }
        }
        .overlay(alignment: .topTrailing) {
            if photo.opened, let m = photo.music {
                VinylButtonV91(music: m, key: "post-\(photo.id)").padding(.trailing, 6).padding(.top, post.photos.count > 1 ? 18 : 6)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if photo.opened, social {
                PostRailV91(commentCount: entry.comments, trayOpen: trayOpen,
                            onShare: { LTHaptics.play(.sheet); trayOpen = false; sheet = .share },
                            onComments: { LTHaptics.play(.sheet); trayOpen = false; sheet = .comments },
                            onSticker: { Haptics.play(.pop); withAnimation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion)) { trayOpen.toggle() } })
                    .padding(.trailing, 4).padding(.bottom, photo.video != nil ? 54 : 8)
            }
        }
        .overlay(alignment: .bottom) {
            if trayOpen {
                StickerTrayV91(space: space,
                               onPick: { k, at in place(k, at: at) },
                               onDrag: { k, at in dragging = at.map { (k, $0) } },
                               onClose: { withAnimation { trayOpen = false } })
                    .padding(.leading, 8).padding(.trailing, 52).padding(.bottom, 10)        // 右の 列と 重ねない
                    .transition(.opacity.combined(with: .offset(y: 16)))
            }
        }
        .overlay(alignment: .topLeading) {
            if let d = dragging {
                PostStickerFaceV91(kind: d.kind).scaleEffect(1.15).position(d.at).allowsHitTesting(false)
            }
        }
        .coordinateSpace(.named(space))
        .scaleEffect(pressed ? 0.97 : 1)
        .animation(.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.16), value: pressed)
        .onChange(of: index) { _, _ in trayOpen = false }
    }

    private func shownImage(_ p: YesterdayV64Input.Photo) -> UIImage? { p.image ?? p.imageKey.flatMap { FeedImageCache.memory($0) } }

    /// 段階91:大きく ひらく(まだの 写真 ・ ぼかしは ひらかない)
    private func openViewer() {
        guard photo.opened, !zoomed else { return }
        suppressTap = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { suppressTap = false }
        Haptics.play(.pop)
        trayOpen = false
        zoomSound = ShotVideoCenter.shared.soundSourceID
        if reduceMotion { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { zoomed = true } }   // 拡大の 代わりに 中で ふわっと 出す
        else { zoomed = true }
    }

    private func closeViewer() {
        if reduceMotion { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { zoomed = false } }
        else { zoomed = false }
    }

    /// 段階91:シールを 貼る(at = 写真の 中の 位置 ・ nil = まんなか 寄りの どこか)。1人 1枚(前の 1枚は 貼りかえ)
    private func place(_ k: PostStickerKindV91, at: CGPoint?) {
        var spot = PostSocialRulesV91.randomSpot()
        if let at {
            guard let s = PostSocialRulesV91.spot(at, in: mediaSize) else { Haptics.play(.tick); return }      // 写真の 外で はなした
            spot.x = s.x; spot.y = s.y
        }
        withAnimation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion)) { trayOpen = false }
        Haptics.play(.land)
        let id = photo.id, sd = seed
        let me = UserDefaults.standard.string(forKey: "userName") ?? LTCopy.wordFriend
        Task { @MainActor in
            let r = await store.stick(id, kind: k, x: spot.x, y: spot.y, rot: spot.rot, seed: sd, myName: me)
            if r != .ok { Haptics.play(.warn) }
        }
    }

    private func peel() {
        let id = photo.id, sd = seed
        Task { @MainActor in if await store.peel(id, seed: sd) != .ok { Haptics.play(.warn) } }
    }

    /// 前後に めくる(はしでは 止まる)
    private func step(_ d: Int) {
        guard post.photos.count > 1 else { return }
        let next = min(post.photos.count - 1, max(0, index + d))
        if next != index { LTHaptics.play(.select); index = next }
    }

    #if DEBUG
    /// 見本どり:`-debugPostSheet comments|share|tray|zoom`(`-debugPostID` の 投稿 ・ 省略 = れな)
    private func debugOpen() async {
        guard store.sample, post.id == (UserDefaults.standard.string(forKey: "debugPostID") ?? "rena"), let k = UserDefaults.standard.string(forKey: "debugPostSheet") else { return }
        try? await Task.sleep(for: .seconds(1.2))
        switch k {
        case "comments": sheet = .comments
        case "share": sheet = .share
        case "tray": trayOpen = true
        case "zoom": openViewer()
        default: break
        }
    }
    #endif

    /// まだの 写真の ぼかし:受けとった 写真ごとに 1回 だけ 作る 小さい 絵(V64Images の キャッシュ)。見た目は 前の blur(24)+ 彩度 0.6 に あわせる
    /// (写真の 長い辺 ≒ 490pt に 24pt の ぼかし = 長い辺の 約 4.9%)。
    /// V64Images.blurred は 小さい 絵を 画面の 倍率(3x など)で 描き、CIGaussianBlur は ピクセルで ぼかすので、半径に その 倍率を かける
    static func lockedImage(id: String, _ img: UIImage) -> UIImage {
        let side = max(1, max(img.size.width, img.size.height))
        let pixelScale = UIGraphicsImageRendererFormat.preferred().scale
        return V64Images.blurred(key: "postLocked-\(id)", source: img, maxPixel: 96, radius: side * 0.049 * pixelScale, saturation: 0.6)
    }

    private var chips: some View { PostChipsV134(tags: photo.tag.map { [$0] } ?? [], music: photo.music) }
}

/// 写真の 下の タグ ・ 曲(のせた 投稿 と 段階86 の かくした カード で 同じ 形)
struct PostChipsV134: View {
    var tags: [String]
    var music: MusicPick?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(tags.enumerated()), id: \.offset) { _, t in TagChip(text: t) }
                if let m = music {
                    HStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(LinearGradient(colors: [LTColor.tagPink, Color(hex6: 0x7F5BFF)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 22, height: 22)
                        Text(Self.musicLine(m)).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(1)
                    }.padding(.horizontal, 8).frame(minHeight: 32).background(Color.white.opacity(0.07), in: Capsule())
                }
            }
        }
    }

    static func musicLine(_ m: MusicPick) -> String { m.artist.isEmpty ? m.title : "\(m.title) — \(m.artist)" }
}

/// 段階86:まだ ひらいて いない 友だちの 1枚(BeReal の ように 写真だけ かくす)。
/// 形は のせた 投稿(PostV134)と 同じ:アイコン + 名前 + 「14:05に撮った · 目黒区」/ 3:4 の 写真の 枠 / タグ ・ 曲。
/// 写真は サーバーの 32px の ぼかしを 1回 だけ もっと ぼかして 引きのばす(毎コマ ぼかさない ・ 半径を 動かさない)。
/// ぼかしが 無い 1枚は 人の 色の グラデーション。写真の 上に 鍵 +「◯◯が撮るとひらく」。返信 ・ #で返す は 出さない
struct LockedPostV86: View {
    var post: YesterdayV64Input.Post
    /// 写真を 押した(めくれない 時):ひらく 条件を 知らせる
    var onLockedTap: () -> Void
    var onMute: () -> Void = {}
    var onReport: () -> Void = {}
    var onBlock: () -> Void = {}
    @State private var index = 0
    @State private var cardWidth: CGFloat = 0
    @State private var lift = 0

    private var photo: YesterdayV64Input.Photo? { post.locked.isEmpty ? nil : post.locked[min(index, post.locked.count - 1)] }

    /// 「14:05に撮った · 目黒区」(どちらか 無ければ ある 方 だけ)
    static func shotLine(_ p: YesterdayV64Input.Photo?, postPlace: String) -> String? {
        let place = p?.place ?? (postPlace.isEmpty ? nil : postPlace)
        let parts = [p?.captured.map { String(localized: "\(HomeV134Rules.clock($0))に撮った") }, place].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 読み上げの 値:時刻 ・ 場所 、タグ 、曲 、ひらく 条件
    static func spokenValue(_ p: YesterdayV64Input.Photo?, post: YesterdayV64Input.Post) -> String {
        var parts: [String] = []
        if let l = shotLine(p, postPlace: post.place) { parts.append(l) }
        if let p, !p.tags.isEmpty { parts.append(p.tags.map { "#\($0)" }.joined(separator: " ")) }
        if let m = p?.music { parts.append(PostChipsV134.musicLine(m)) }
        parts.append(LTCopy.s86LockedBadge(name: post.name))
        return parts.joined(separator: "。")
    }

    /// 32px の ぼかしを 1回 だけ 強く ぼかした 絵(キャッシュ)。長い辺の 12% の 半径 + 彩度 0.7(顔 ・ 字が 読めない)
    static func plate(id: String, _ img: UIImage) -> UIImage {
        let side = max(1, max(img.size.width, img.size.height))
        let pixelScale = UIGraphicsImageRendererFormat.preferred().scale
        return V64Images.blurred(key: "lockedCard-\(id)", source: img, maxPixel: 96, radius: side * 0.12 * pixelScale, saturation: 0.7)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                LTAvatar(name: post.name, id: post.friendID, image: post.avatar, size: 36)
                    .frame(width: 44, height: 44).opensProfile(post.friendID)
                VStack(alignment: .leading, spacing: 1) {
                    Text(post.name).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                    if let line = Self.shotLine(photo, postPlace: post.place) {
                        Text(line).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(1)
                    }
                }.opensProfile(post.friendID)
                Spacer()
                PostMenuV143(name: post.name, onMute: onMute, onReport: onReport, onBlock: onBlock)
            }.padding(.leading, LTSpacing.gutter - 4).padding(.trailing, 2)
            photoView.padding(.horizontal, LTSpacing.feedPhotoInset).padding(.top, 10)
            if let p = photo, !p.tags.isEmpty || p.music != nil {
                PostChipsV134(tags: p.tags, music: p.music).padding(.horizontal, LTSpacing.gutter).padding(.top, LTSpacing.m)
            }
        }
        .id("locked-\(post.id)")
        .padding(.bottom, 8)
    }

    private var photoView: some View {
        ZStack {
            LTColor.surface2
            if let p = photo, let img = p.image {
                Image(uiImage: Self.plate(id: p.id, img)).resizable().scaledToFill()
            } else {
                // ぼかしが まだ 無い 1枚:人の 色の グラデーション(写真の 中身は 何も 出さない)
                LinearGradient(colors: [LTAvatarRules.color(for: LTAvatarRules.key(name: post.name, id: post.friendID)).opacity(0.55), LTColor.surface2],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            Color.black.opacity(0.22)
            VStack(spacing: 10) {
                Image(systemName: "lock.fill").font(LTFont.fixed(24, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                Text(LTCopy.s86LockedBadge(name: post.name)).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.horizontal, 14).frame(minHeight: 32).background(Color.black.opacity(0.35), in: Capsule())
            }
            .padding(.horizontal, LTSpacing.m)
            .notYetLift(trigger: lift)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .overlay(alignment: .top) {
            if post.locked.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<post.locked.count, id: \.self) { i in Capsule().fill(i <= index ? Color.white : Color.white.opacity(0.35)).frame(height: 3) }
                }.padding(.horizontal, 12).padding(.top, 10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
        .onTapGesture { location in
            // 2枚 以上は 左 40% ・ 右 60% で めくる(PostV134 と 同じ)。めくれない 時は ひらく 条件を 知らせる
            if !step(location.x < cardWidth * 0.4 ? -1 : 1) { lift += 1; onLockedTap() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("post.locked")
        .accessibilityLabel(LTCopy.s86LockedA11y(name: post.name))
        .accessibilityValue(Self.spokenValue(photo, post: post))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { lift += 1; onLockedTap() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: _ = step(1)
            case .decrement: _ = step(-1)
            @unknown default: break
            }
        }
    }

    /// 前後に めくる(はしでは 止まる)。めくれたら true
    private func step(_ d: Int) -> Bool {
        guard post.locked.count > 1 else { return false }
        let next = min(post.locked.count - 1, max(0, index + d))
        guard next != index else { return false }
        LTHaptics.play(.select); index = next
        return true
    }
}

/// 今日の フィルム(シート)。0枚の 日 だけ ひらく(段階13 F-B-16:1枚 以上の 日は バーから 現像中へ。この シートに 1枚 以上の 形は ない)。
/// 段階7(F-B-04):文は filmStatus から。数字の すぐ 上に 何までの 時間かを 書く。
/// 空の コマは 点線の 枠 + 番号の 丸 ・ ライムの「撮る」は 1つ だけ
struct TodaysFilmSheetV134: View {
    var status: HomeV134Rules.FilmStatus
    var onShoot: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    /// F-G-01:この シートで 見せた 送れなかった 写真(見た ので 共有の 知らせは 消す。閉じるまでは 出しておく)
    @State private var seenDrops: [ShotUploadRules.DropReason] = []

    private var shootSlot: Int? { HomeV134Rules.shootSlot(shots: 0, status: status) }

    var body: some View {
        // 段階55:Spacer で のばさない(中身の 高さ ・ .ltSheet)。間は 決まった 余白:コマ → 24 → 札 + 数字 → 6 → 1行
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                DisplayTitle(text: "Today's Film", size: 46)
                Spacer(minLength: LTSpacing.m)
                LTCloseButton { dismiss() }
            }.padding(.top, LTSpacing.l)
            HStack(spacing: 14) {
                ForEach(Array(EmptySlotRulesV171.slots(total: 3, filled: 0, canAct: shootSlot != nil).enumerated()), id: \.offset) { _, slot in emptyFrame(slot) }
            }.padding(.top, 22)
            // F-G-01:送れずに 列に のこって いる 写真(いつ 送るか)と、送れなかった 写真(見るまで のこる 1行)
            if let pending = ShotUploadRules.pendingLine(LattagUploadStatus.shared.waiting, cause: LattagUploadStatus.shared.cause) {
                statusRow("arrow.up.circle", pending)
            }
            if let reveal = LattagRevealStatus.shared.line { statusRow(LattagRevealStatus.shared.offline ? "wifi.slash" : "clock.arrow.circlepath", reveal) }     // F-G-08 ・ F-C-04:ひらく 準備中(本当の 枚数)
            if let drop = ShotUploadRules.dropLine(seenDrops + LattagUploadStatus.shared.unseenDrops) {
                statusRow("exclamationmark.circle", drop)
            }
            FilmCountdownBlockV170(lead: status.lead, target: status.target, font: LTFont.display(72), style: LTColor.ink, unitFont: LTFont.ui(22, weight: .heavy))
                .padding(.top, 24)
            Text(status.sub).font(LTFont.ui(15)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).padding(.top, 6)
        }
        .padding(.horizontal, LTSpacing.l).padding(.bottom, LTSpacing.l)
        // F-G-01:ひらいた 時に 出て いた 送れなかった 写真は「見た」(バーの 1行は 消える)。開いて いる 間に 来た 分も 見た ことに
        .onAppear { seeDrops() }
        .onChange(of: LattagUploadStatus.shared.unseenDrops.count) { _, _ in seeDrops() }
    }

    /// 空の コマ:点線の 枠 + 番号の 丸。撮れる 日は 最初の 空きに ライムの「撮る」を 1つ(段階20 F-G-11:共通の 空の 部品)
    @ViewBuilder private func emptyFrame(_ slot: EmptySlotRulesV171.Slot) -> some View {
        switch slot {
        case .action:
            EmptySlotFrameV171(number: nil) {
                // 段階55:主ボタンの 形(ライムは この シートで 1つ)。押した 時に 1回 鳴る(撮影を はじめる 時の 振動は onShoot の 側)
                Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onShoot() } } label: { Text(LTCopy.filmEmptyShoot) }
                    .buttonStyle(PrimaryButtonStyle(kind: .lime, size: .regular))
                    .padding(.horizontal, LTSpacing.s)
                    .accessibilityLabel(LTCopy.filmEmptyShoot)
            }
        case .number(let n):
            EmptySlotFrameV171(number: n, numberLabel: LTCopy.filmEmptyA11y(n: "\(n)"))
        case .filled:
            EmptyView()          // この シートは 0枚の 日 だけ(段階13 F-B-16)
        }
    }

    private func seeDrops() { seenDrops += LattagUploadStatus.shared.markDropsSeen() }

    private func statusRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(LTFont.fixed(15, weight: .semibold)).accessibilityHidden(true)
            Text(text).font(LTFont.ui(13, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(LTColor.ink2)
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
    }
}

/// 段階55:友だちの 写真が まだ 来て いない 間。形は 本当の 読みこみの 状態(FriendFeedStore)から 決める(FeedPhotoLoadRulesV55)。
/// 読みこみ中は 小さな ぐるぐる(まだの 写真は 鍵)・ この 写真の 取得が 失敗 = 「読みこめませんでした」［もう一度］(LTErrorRow)。
/// 電波なし ・ フィードごと 読めない 時は 上の 帯 / 行が 知らせる ので、写真ごとに エラーを 並べない(静かな 絵 だけ)。
/// 何も 読みこんで いない のに 5秒 来ない 時(ディスクの 絵が 読めない など)だけ 時間で 失敗に する。
/// 呼ぶ 側で `.id(写真の id)` を つける(めくった 時に 前の 写真の 失敗を 引きつがない)
struct FeedPhotoPendingV55: View {
    var locked: Bool
    /// 写真の id(かわったら 待ちなおす)
    var key: String
    /// 写真の 置き場の キー(nil = 取りに 行けない 写真。ぐるぐるも ［もう一度］も 出さない)
    var imageKey: String?
    @ObservedObject private var store = FriendFeedStore.shared
    @ObservedObject private var net = OfflineStateV170.shared
    /// 何も 読みこんで いない まま 5秒 たった 写真(key|attempt)。key が かわれば 自然に 外れる
    @State private var idleTimedOut: String?
    @State private var attempt = 0

    private var token: String { "\(key)|\(attempt)" }
    private var loadingNow: Bool { store.loading || imageKey.map { store.photoLoading.contains($0) } == true }
    private var state: FeedPhotoLoadRulesV55.State {
        FeedPhotoLoadRulesV55.state(hasKey: imageKey != nil, offline: net.offline, feedFailed: store.failed, loading: loadingNow,
                                    photoFailed: imageKey.map { store.photoFailed.contains($0) } == true, idleTimedOut: idleTimedOut == token)
    }

    var body: some View {
        ZStack {
            switch state {
            case .failed:
                LTErrorRow {
                    attempt += 1
                    if let imageKey { Task { await store.retryPhoto(imageKey) } }
                }
                .padding(.horizontal, LTSpacing.m)
            case .loading:
                if locked { lockIcon } else { LTSpinner() }
            case .quiet:
                if locked { lockIcon }
                else {
                    Image(systemName: net.offline ? "wifi.slash" : "photo").font(LTFont.fixed(22, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        .accessibilityHidden(true)      // 電波なし ・ 読めないは 上の 帯 / 行が 言う
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 読みこみ中は 時間を 数えない(遅い 回線で うその「読みこめませんでした」を 出さない)
        .task(id: "\(token)|\(loadingNow)") {
            guard !loadingNow, imageKey != nil else { return }
            let t = token
            try? await Task.sleep(for: .seconds(LoadingRulesV171.timeout))
            guard !Task.isCancelled else { return }
            idleTimedOut = t
        }
    }

    private var lockIcon: some View {
        Image(systemName: "lock.fill").font(LTFont.fixed(22, weight: .semibold)).foregroundStyle(LTColor.ink2)
    }
}

/// 段階55:友だちの 写真が まだ 無い 時の 形(テストは ここ)
enum FeedPhotoLoadRulesV55 {
    enum State: Equatable { case loading, failed, quiet }
    /// - hasKey:取りに 行ける 写真か ・ loading:フィードか この 写真を いま 取って いる ・ photoFailed:この 写真の 取得が 失敗した ・
    ///   idleTimedOut:何も 取って いない まま 5秒 来ない
    static func state(hasKey: Bool, offline: Bool, feedFailed: Bool, loading: Bool, photoFailed: Bool, idleTimedOut: Bool) -> State {
        if !hasKey || offline { return .quiet }           // 取りに 行けない ・ 電波なし(上の 帯が 知らせる ・ もどれば 自動で 取りなおす)
        if loading { return .loading }                    // 取って いる 間は 失敗と 言わない
        if feedFailed { return .quiet }                   // フィードごと 読めない(上の［もう一度］1つ。写真ごとに 並べない)
        if photoFailed || idleTimedOut { return .failed }
        return .loading
    }
}

/// F-Z-12:待った 時間の 部品(写真の 左上の 札)。字も 読み上げも「16時間20分待った」(HomeV134Rules.waitedLabel の 1つ)
struct WaitedBadgeV171: View {
    let captured: Date

    var body: some View {
        let text = HomeV134Rules.waitedLabel(captured: captured)
        Label(text, systemImage: "clock").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
            .padding(.horizontal, 12).frame(height: 30).background(Color.black.opacity(0.5), in: Capsule())   // v144 F2:投稿ごとの ガラスは やめる(重なる ガラスを 減らす)
            .accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

// MARK: - 知り合いかも(2026-12-09 の 決定 ・ Home の 小さな 入口)

/// 顔 3つまで + 「知り合いかも」+ 名前の 1行 + 右に 丸い →。カード 全体を 押すと Friends の 画面(知り合いかもの 段)。
/// 0人なら 何も 出さない。ライムは 使わない(Home の ライムは 撮る / 切手)。人の 数は 出さない
struct FriendSuggestCardS73: View {
    var people: [FriendSuggestionS73]
    var images: [String: UIImage] = [:]
    var onOpen: () -> Void

    var body: some View {
        if let line = FriendSuggestRulesS73.homeLine(names: people.map(\.name)) {
            Button(action: onOpen) {
                HStack(spacing: 14) {
                    HStack(spacing: -12) {
                        ForEach(people.prefix(FriendSuggestRulesS73.homeMax)) { p in
                            LTAvatar(name: p.name, id: p.uid, image: images[p.uid], size: 40)
                                .overlay(Circle().strokeBorder(LTColor.surface1, lineWidth: 2.5))
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(LTCopy.s73SuggestTitle).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                        Text(line).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.right").font(LTFont.fixed(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
                        .overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 1))
                }
                .padding(.horizontal, LTSpacing.m).padding(.vertical, 14).frame(minHeight: 76)
                .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
            }
            .buttonStyle(.lt(.card))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LTCopy.s73SuggestHomeA11y(names: line))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("home.suggest")
        }
    }
}
