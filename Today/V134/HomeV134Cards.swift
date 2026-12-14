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

    /// S118P:まだ ひらいて いない 自分の きのうの 1枚(先頭)。ある 時は BeReal の「投稿して表示」と 同じ 大きな 形
    private var firstLocked: YesterdayV64Input.Photo? { input.mine.first { !$0.opened } }

    var body: some View {
        if let locked = firstLocked { lockedPost(locked) } else { row.padding(.horizontal, LTSpacing.gutter) }
    }

    /// S118P:BeReal の 形(名前の 行 → 画面の 端までの ぼかした 写真 + 目の 印 + 太字 + 1行 + 白い ボタン)。
    /// 写真を 押すと 自分の きのう(ひらいた 1枚 ・ まだの 1枚)。白い ボタン = 撮影(夜 ・ 3枚 撮った 日は 出さない)
    private func lockedPost(_ p: YesterdayV64Input.Photo) -> some View {
        let night = card.button == .from9
        let content = LockedPhotoContentS118(
            title: night ? LTCopy.s118pLockNightTitle : LTCopy.s118pLockOwnTitle,
            message: night ? LTCopy.s118pLockNightBody : LTCopy.s118pLockOwnBody,
            button: card.button == .shoot ? .init(title: LTCopy.s118pLockOwnButton, identifier: "home.yesterday.shoot", action: onShoot) : nil)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                LTAvatar(name: input.avatarName.isEmpty ? LTCopy.s118pLockOwnName : input.avatarName, image: input.avatar, size: FeedPostLayoutS118.avatar)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LTCopy.s118pLockOwnName).ltText(.name).foregroundStyle(.white).lineLimit(1)
                    Text(card.line1).ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 4)
            }
            .padding(.leading, LTSpacing.gutter - 4).padding(.trailing, LTSpacing.gutter)
            .accessibilityElement(children: .combine)
            LockedPhotoS118(plate: p.lockedPlate ?? p.image.map { LockedVeilV97.plate(key: "mine-\(p.id)", $0) }, content: content, lift: nudge)
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay(alignment: .top) {
                    if input.mine.count > 1 {
                        HStack(spacing: 5) {
                            ForEach(input.mine) { m in Capsule().fill(m.opened ? Color.white : Color.white.opacity(0.35)).frame(height: 3) }
                        }.padding(.horizontal, 12).padding(.top, 10).accessibilityHidden(true)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: FeedPostLayoutS118.photoRadius, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { onOpen() }
                .padding(.horizontal, FeedPostLayoutS118.photoInset).padding(.top, FeedPostLayoutS118.headerToPhoto)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(LTCopy.s118pLockOwnA11y)
                .accessibilityAction(named: "自分の昨日を見る") { onOpen() }
                .accessibilityIdentifier("home.yesterday.locked")
        }
    }

    private var row: some View {
        HStack(spacing: 14) {
            thumbs.notYetLift(trigger: nudge)                       // F-Z-15:ベールが 4pt 浮いて 戻る
            VStack(alignment: .leading, spacing: 4) {
                Text("あなたの昨日").ltText(.title).foregroundStyle(.white)
                // 段階55:句で 折る(「1枚」と「ひらく」の 間で 切れない ように、入らない 時は 字を 少し 小さく)
                ViewThatFits(in: .horizontal) {
                    Text(card.line1).lineLimit(1)
                    Text(HomeV134Rules.yesterdayLineShort(card.line1)).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                }
                .ltText(.caption).foregroundStyle(LTText.secondaryInk)
                if let l2 = card.line2 { Text(l2).ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(2) }
            }
            Spacer(minLength: 4)
            button
        }
        .padding(LTSpacing.m).frame(minHeight: 100)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        // F-Z-15:まだ 1枚も ひらいて いない 時は 叱らない(knock + ベールが 浮く)。ひらく 条件は カードの 1行(line1)
        // S106:まだ 1枚も ひらいて いなくても、きのうの 写真が あれば ひらく(まだの 1枚は ぼかし + 鍵 + 撮る)
        .ltOnTap { if !input.mine.isEmpty { onOpen() } else { NotYetV171.touch(condition: card.line1); nudge += 1 } }   // 段階83:onOpen が 鳴らさなければ tick
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "自分の昨日を見る") { if !input.mine.isEmpty { onOpen() } }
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
            // S106:まだの 1枚は 1回 だけ ぼかした 板(lockedPlate)。表示の たびに ぼかさない
            if !p.opened { LockedPhotoS118(plate: p.lockedPlate ?? p.image.map { LockedVeilV97.plate(key: "mine-\(p.id)", $0) }, style: .compact) }
            else if let img = p.image { Image(uiImage: img).resizable().scaledToFill() }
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
        Text(t).ltText(.button).foregroundStyle(LTColor.ink2).padding(.horizontal, 14).frame(minHeight: 44)
            .background(Color.white.opacity(0.08), in: Capsule()).accessibilityAddTraits(.isStaticText)
    }
}

/// 投稿 1つ:アバター + 名前 + 「16:42に撮った」/ 写真(3:4 ・ 角丸 24)/ タグ。
/// 段階91:写真の 右下に 縦の 列(チャットで送る ・ コメント)・ 右上に レコード(曲)・ 長押しで 大きく ひらく。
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
    /// 段階91:シート ・ 大きく ひらく
    @State private var sheet: SheetKind?
    @State private var zoomed = false
    @State private var zoomSound: String?
    @State private var suppressTap = false
    /// 段階109:長押しの 間(デコを かくして のぞき見)・ デコる 画面 ・ だれの デコかの 札
    @State private var peeking = false
    @State private var deco: DecoSessionS109?
    @State private var chip: PostDecoS109?
    @State private var chipTask: Task<Void, Never>?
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
    private var seed: PostSocialStoreV91.Entry { .init(comments: photo.commentCount) }
    private var entry: PostSocialStoreV91.Entry { store.entry(photo.id, seed: seed) }
    /// 段階109:この 1枚の デコ(フィードの 値 + 自分が 貼った / はがした 分)
    private var decos: [PostDecoS109] { PostDecoStoreS109.shared.list(photo.id, seed: photo.decos) }
    private var canDeco: Bool { DecoRulesS109.canDecorate(opened: photo.opened, social: social && !post.followed, isOwner: false) }
    /// S118P:名前の 下の 灰色の 1行(BeReal の「12 時間前」):「鎌倉市 • 16時間18分待った」(写真の 上の 札は やめた)
    private var shotLine: String? { FeedPostLayoutS118.headerLine(photo, postPlace: post.place) }

    var body: some View {
        // S118P:BeReal の 順(FeedPostLayoutS118.order):名前の 行 → 写真(画面の 端まで)→ ボタンの 列 → ひとこと → タグ ・ 曲 → コメント
        VStack(alignment: .leading, spacing: 0) {
            ForEach(FeedPostLayoutS118.order, id: \.self) { section($0) }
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

    @ViewBuilder private func section(_ s: FeedPostLayoutS118.Section) -> some View {
        switch s {
        case .header:
            FeedPostHeaderV97(name: post.name, friendID: post.friendID, avatar: post.avatar, line: shotLine, followed: post.followed) {
                PostMenuV143(name: post.name, onMute: post.followed ? nil : onMute, onReport: onReport, onBlock: onBlock, onUnfollow: onUnfollow)
            }
            // 段階47:フォロー中の 投稿は 名前の 行の 長押しでも 通報 ・ ブロック ・ フォローをやめる(写真の 長押しは 大きく ひらく)
            .contextMenu { if post.followed { PostMenuItemsS47(onReport: onReport, onBlock: onBlock, onUnfollow: onUnfollow) } }
        case .photo:
            photoView.padding(.horizontal, FeedPostLayoutS118.photoInset).padding(.top, FeedPostLayoutS118.headerToPhoto)
        case .actions:
            // 段階91 → S118P:写真の 上の 縦の 列 ・ レコードを 写真の 下の 1列へ(紙ひこうき ・ コメント ・ デコ + 右に 曲)
            if photo.opened, social || photo.music != nil {
                HStack(spacing: 8) {
                    if social {
                        PostRailV91(commentCount: entry.comments,
                                    onDeco: canDeco ? { openDeco() } : nil,
                                    onShare: { LTHaptics.play(.sheet); sheet = .share },
                                    onComments: { LTHaptics.play(.sheet); sheet = .comments })
                    }
                    Spacer(minLength: 8)
                    if let m = photo.music { VinylButtonV91(music: m, key: "post-\(photo.id)") }
                }
                .padding(.horizontal, FeedPostLayoutS118.actionInset).padding(.top, 8)
            }
        case .caption:
            FeedCaptionV97(text: FeedCaptionV97.text(photo, post: post))
        case .tags:
            chips.padding(.horizontal, LTSpacing.gutter).padding(.top, 6)
        case .comments:
            if photo.opened, social, entry.comments > 0 { commentPreview.padding(.horizontal, LTSpacing.gutter).padding(.top, 8) }
        }
    }

    /// S118P:BeReal の コメントの のぞき(読んだ ことが ある 時 だけ 2件)+ 灰色の「コメントを見る」(数は 出さない)
    private var commentPreview: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach((store.comments[photo.id] ?? []).prefix(2)) { c in
                (Text(c.authorName).fontWeight(.semibold) + Text(verbatim: "  ") + Text(c.text))
                    .ltText(.caption).foregroundStyle(LTColor.ink).lineLimit(2)
            }
            Button { LTHaptics.play(.sheet); sheet = .comments } label: {
                Text(LTCopy.s118pPostComments).ltText(.caption).foregroundStyle(LTText.secondaryInk)
                    .frame(minHeight: LTSpacing.minTap, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.button, haptic: nil))
            .accessibilityIdentifier("post.comments.link")
        }
    }

    private var photoView: some View {
        let p = photo
        return FeedPhotoReaderV25(photo: p) { shownImage in       // 段階25:友だちの 写真は 出て いる 間 だけ にぎる
            ZStack {
                LTColor.surface2
                if let img = shownImage {
                    // F-B-10:まだの 写真は 1回 だけ 作った 小さい ぼかしの 絵(表示の たびに blur を かけない)
                    if p.opened { Image(uiImage: img).resizable().scaledToFill() }
                    else { LockedPhotoS118(plate: p.lockedPlate ?? Self.lockedImage(id: p.id, img)) }   // S118P:BeReal の ぼかし + 目の 印(ふつうは 受けとった 時に 作った 絵)
                } else {
                    // 段階55:写真が まだ 来て いない 間は 読みこみの 形(5秒で「読みこめませんでした」［もう一度］)。待った 時間 ・ 日付は 写真が 出てから
                    // 動画は ポスターが なくても 下の ShotVideoView が 流す(読みこみの 形は その 下に かくれる)
                    FeedPhotoPendingV55(locked: !p.opened, key: p.id, imageKey: p.imageKey)
                        .id(p.id)       // めくった 写真は 新しく 待つ(前の 写真の 失敗を 引きつがない)
                }
                // 段階40:動画は ポスターの 上で 流す(見えて いる 間 だけ 消音 ・ 右下の スピーカーで 音)。ひらく 前は 流さない
                if p.opened, let v = p.video { ShotVideoView(source: v, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 8)) }
                // 段階109:友だちの デコ(押すと だれの デコか)。長押しの 間は かくす(下の 写真を しっかり 見せる)
                if p.opened, !decos.isEmpty {
                    DecoLayerS109(decos: decos, date: p.captured) { showChip($0) }
                        .opacity(DecoRulesS109.decosVisible(peeking: peeking) ? 1 : 0)
                }
            }
            // S118P:写真の 上の 札(待った 時間 ・ 日付)は やめた(待った 時間は 名前の 下の 灰色の 行 ・ 写真の 上は 何も 重ねない)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .overlay(alignment: .top) {
            if post.photos.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<post.photos.count, id: \.self) { i in Capsule().fill(i <= index ? Color.white : Color.white.opacity(0.35)).frame(height: 3) }
                }.padding(.horizontal, 12).padding(.top, 10)
            }
        }
        .overlay {
            // 段階109:だれの デコか(顔 + 名前 ・ 消せる 人には「はがす」)
            if let chip, !peeking {
                GeometryReader { g in
                    DecoChipS109(deco: chip, onRemove: chip.canDelete ? { removeDeco(chip) } : nil)
                        .position(DecoChipS109.position(for: chip, in: g.size))
                }
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: FeedPostLayoutS118.photoRadius, style: .continuous))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { mediaSize = $0 }
        .matchedTransitionSource(id: "media-\(post.id)", in: zoomNS)
        .onTapGesture { location in
            if suppressTap { suppressTap = false; return }          // 長押しで ひらいた あとの はなしは めくらない
            // 押すと 少し ちぢむ(振動は なし)
            pressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { pressed = false }
            // 左 40% ・ 右 60% の タップで 前後の 写真(カードの 幅で 分ける ・ F-Z-10:UIScreen は 読まない)
            step(location.x < mediaSize.width * 0.4 ? -1 : 1)
        }
        // 段階91:長押し(0.35秒)。UIKit の 長押し(10pt 動いたら やめる)なので たての スクロールを とめない。
        // 段階109:おさえて いる 間 だけ デコを かくして 大きく のぞく(タグ ・ ひとこと ・ 場所 ・ 時刻 ・ 曲)。はなすと もどる
        .gesture(MediaLongPressV91(onEnded: { endPeek() }) { beginPeek() })
        // F-B-10:読み上げは 1つの「調整できる」要素。名前 = 見えて いる 名前・値「16時間20分待った。3枚中2枚」。上下スワイプで 前後に めくる
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("post.photo")
        .accessibilityLabel(post.name)
        .accessibilityValue(HomeV134Rules.cardSpokenValue(index: min(index, post.photos.count - 1), count: post.photos.count, captured: p.captured, opened: p.opened)
                            + (decos.isEmpty || !p.opened ? "" : "、" + LTCopy.s109DecoPiecesA11y(count: "\(decos.count)")))
        .accessibilityAction(named: LTCopy.s91PostZoomA11y) { openViewer() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
        .scaleEffect(pressed ? 0.97 : 1)
        .animation(.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.16), value: pressed)
        .animation(.easeOut(duration: 0.15), value: peeking)
        .onDisappear { endPeek() }
        .fullScreenCover(item: $deco) { s in
            PostDecoEditorS109(shotID: s.shotID, image: shownImage(photo), date: photo.captured, existing: decos,
                               onClose: { _ in deco = nil }, initialMode: s.mode, initialPieces: s.drafts)
        }
    }

    // MARK: 段階109 デコ

    private func openDeco() {
        guard canDeco else { return }
        LTHaptics.play(.sheet)
        chip = nil
        deco = DecoSessionS109(shotID: photo.id)
    }

    /// 長押しが はじまった:デコを かくして のぞき見(押せない 上の 窓 ・ 指は この 長押しの まま)
    private func beginPeek() {
        guard photo.opened, !peeking else { return }
        suppressTap = true
        Haptics.play(.pop)
        chip = nil
        peeking = true
        DecoPeekS109.shared.show(peekContent, reduceMotion: reduceMotion)
    }

    /// はなした:デコを もどす(はなした 指の タップで めくらない)
    private func endPeek() {
        guard peeking else { return }
        peeking = false
        DecoPeekS109.shared.hide(reduceMotion: reduceMotion)
        suppressTap = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { suppressTap = false }
    }

    private var peekContent: DecoPeekContentS109 {
        let p = photo
        return DecoPeekContentS109(id: p.id, image: shownImage(p), name: post.name, friendID: post.friendID, avatar: post.avatar, shotLine: shotLine,
                                   caption: FeedCaptionV97.text(p, post: post), tags: p.tags.isEmpty ? (p.tag.map { [$0] } ?? []) : p.tags,
                                   music: p.music.map(PostChipsV134.musicLine), date: p.captured)
    }

    private func showChip(_ d: PostDecoS109, hold: Double = 2.6) {
        Haptics.play(.tick)
        withAnimation(.easeOut(duration: 0.15)) { chip = d }
        chipTask?.cancel()
        chipTask = Task { try? await Task.sleep(for: .seconds(hold)); if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { chip = nil } } }
    }

    private func removeDeco(_ d: PostDecoS109) {
        chipTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { chip = nil }
        let id = photo.id, seed = photo.decos
        Task { @MainActor in
            if await PostDecoStoreS109.shared.remove(id, d, seed: seed) == .ok { Haptics.play(.soft) } else { Haptics.play(.warn) }
        }
    }

    private func shownImage(_ p: YesterdayV64Input.Photo) -> UIImage? { p.image ?? p.imageKey.flatMap { FeedImageCache.memory($0) } }

    /// 段階91:大きく ひらく(まだの 写真 ・ ぼかしは ひらかない)
    private func openViewer() {
        guard photo.opened, !zoomed else { return }
        suppressTap = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { suppressTap = false }
        Haptics.play(.pop)
        zoomSound = ShotVideoCenter.shared.soundSourceID
        if reduceMotion { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { zoomed = true } }   // 拡大の 代わりに 中で ふわっと 出す
        else { zoomed = true }
    }

    private func closeViewer() {
        if reduceMotion { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { zoomed = false } }
        else { zoomed = false }
    }

    /// 前後に めくる(はしでは 止まる)
    private func step(_ d: Int) {
        guard post.photos.count > 1 else { return }
        let next = min(post.photos.count - 1, max(0, index + d))
        if next != index { LTHaptics.play(.select); index = next }
    }

    #if DEBUG
    static func debugDrafts(_ k: String) -> [PostDecoS109] {
        switch k {
        case "decotext": [PostDecoS109(id: "t1", kind: .text("天気よすぎ!", .sticker, .sun), x: 0.36, y: 0.3, scale: 1.1, rot: -5)]
        case "decopen": [PostDecoS109(id: "p1", kind: .pen([CGPoint(x: -0.18, y: 0.06), CGPoint(x: -0.1, y: -0.07), CGPoint(x: 0, y: -0.09), CGPoint(x: 0.1, y: -0.04), CGPoint(x: 0.16, y: 0.06), CGPoint(x: 0.1, y: 0.1)], width: 2, .pink),
                                      x: 0.5, y: 0.35, scale: 1, rot: 0)]
        default: [PostDecoS109(id: "s1", kind: .stamp(.matteta, .sun), x: 0.34, y: 0.3, scale: 1, rot: -6),
                  PostDecoS109(id: "s2", kind: .stamp(.arrow, .sky), x: 0.62, y: 0.46, scale: 0.9, rot: 12)]
        }
    }

    /// 見本どり:`-debugPostSheet comments|share|zoom`(`-debugPostID` の 投稿 ・ 省略 = れな)
    private func debugOpen() async {
        guard store.sample, post.id == (UserDefaults.standard.string(forKey: "debugPostID") ?? "rena"), let k = UserDefaults.standard.string(forKey: "debugPostSheet") else { return }
        try? await Task.sleep(for: .seconds(1.2))
        switch k {
        case "comments": sheet = .comments
        case "share": sheet = .share
        case "zoom": openViewer()
        // 段階109:`deco`(スタンプ)・ `decotext` ・ `decopen` = デコる 画面 ・ `peek` = 長押しの のぞき見 ・ `chip` = だれの デコか
        case "deco", "decotext", "decopen":
            deco = DecoSessionS109(shotID: photo.id, mode: k == "decotext" ? .text : k == "decopen" ? .pen : .stamps, drafts: Self.debugDrafts(k))
        case "peek": beginPeek()
        case "chip": if let d = decos.first { showChip(d, hold: 60) }
        default: break
        }
    }
    #endif

    /// まだの 写真の ぼかし:受けとった 写真ごとに 1回 だけ 作る 小さい 絵(段階97:LockedVeilV97 の 1つの 作り方)
    static func lockedImage(id: String, _ img: UIImage) -> UIImage { LockedVeilV97.plate(key: "post-\(id)", img) }

    /// S118P:ひらいた 1枚の 曲は 写真の 下の 列(押すと 試聴)。ここは タグ だけ ・ まだの 1枚は 曲も ここ
    private var chips: some View { PostChipsV134(tags: photo.tags.isEmpty ? (photo.tag.map { [$0] } ?? []) : photo.tags, music: photo.opened ? nil : photo.music) }
}

/// 写真の 下の タグ ・ 曲(のせた 投稿 と 段階86 の かくした カード で 同じ 形)。
/// S118P:BeReal の ように ひとことの 下の 灰色の 小さな 1行(「#夕焼け  #海  ♪ 夜に駆ける — YOASOBI」・ 箱 なし ・ 2行まで)。
/// 何も 無ければ 何も 出さない
struct PostChipsV134: View {
    var tags: [String]
    var music: MusicPick?

    var body: some View {
        if let line = Self.line(tags: tags, music: music) {
            Text(line).ltText(.caption).foregroundStyle(LTText.secondaryInk)
                .lineLimit(2).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Self.spoken(tags: tags, music: music))
        }
    }

    /// 見える 1行(タグは 「#」つき ・ 間は 空白 2つ ・ 曲は ♪)。何も 無ければ nil
    static func line(tags: [String], music: MusicPick?) -> AttributedString? {
        let t = tags.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !t.isEmpty || music != nil else { return nil }
        var parts = t.map { "#\($0)" }
        if let m = music { parts.append("♪ " + musicLine(m)) }
        return AttributedString(parts.joined(separator: "  "))
    }

    static func spoken(tags: [String], music: MusicPick?) -> String {
        (tags.map { "#\($0)" } + (music.map { [musicLine($0)] } ?? [])).joined(separator: "、")
    }

    static func musicLine(_ m: MusicPick) -> String { m.artist.isEmpty ? m.title : "\(m.title) — \(m.artist)" }
}

/// 段階97:フィードの タグ 1つ(白 ・ 箱 なし)。「#」は 細く うすく、字は 15 の セミボールド
struct FeedTagV97: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(verbatim: "#").ltText(.body).foregroundStyle(.white.opacity(0.5))
            Text(text).ltText(.name).foregroundStyle(.white.opacity(0.92))
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore).accessibilityLabel("#\(text)")
    }
}

/// 段階97:フィードの 曲(小さな 音符の 角 + 曲名 — 歌手 ・ 白 0.85)
struct FeedSongV97: View {
    let line: String
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "music.note").font(LTFont.fixed(10, weight: .bold)).foregroundStyle(.white.opacity(0.85))
                .frame(width: 20, height: 20)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
            Text(line).ltText(.caption).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 段階97:投稿の 上の 行(BeReal の 形):アイコン 40 + 名前 16 + 灰色の「場所 • 16:42に撮った」+ 右に …。
/// のせた 投稿(PostV134)と まだの カード(LockedPostV86)で 同じ 部品
struct FeedPostHeaderV97<Menu: View>: View {
    var name: String
    var friendID: String
    var avatar: UIImage?
    var line: String?
    var followed = false
    @ViewBuilder var menu: () -> Menu

    var body: some View {
        HStack(spacing: 10) {
            LTAvatar(name: name, id: friendID, image: avatar, size: FeedPostLayoutS118.avatar)          // 段階55:人の 丸は 1つの 部品(S118P:BeReal の 36)
                .frame(width: 44, height: 44).opensProfile(friendID)            // v147 S5:アイコンを 押すと その 人の プロフィール
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).ltText(.name).foregroundStyle(.white).lineLimit(1)      // S118H:BeReal の フィードの 名前(14 semibold)
                    if followed { FollowingTagS47() }                            // 段階47:友だちでは ない(フォロー中)
                }
                if let line { Text(line).ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(1) }       // BeReal「12 時間前」
            }.opensProfile(friendID)
            Spacer(minLength: 4)
            menu()
        }
        .padding(.leading, LTSpacing.gutter - 4).padding(.trailing, 2)           // 丸の 見た目の 端が 16(44 の 枠の 中に 36)
    }
}

/// S118P:ひとこと(BeReal と 同じ 写真の 下 ・ 白の 15 ふつう ・ 左 ・ 3行まで)。無ければ 何も 出さない
/// 段階98:サーバーの ひとこと(1枚ごと)。見えて いる 1枚の ことば(めくると かわる ・ 無ければ 投稿の ことば)
struct FeedCaptionV97: View {
    let text: String?
    static func text(_ photo: YesterdayV64Input.Photo?, post: YesterdayV64Input.Post) -> String? { photo?.caption ?? post.caption }
    /// サーバーから 来た ことばを 1行に(古い サーバー ・ 変な 字でも 画面を くずさない)
    nonisolated static func clean(_ s: String?) -> String? { CaptionRulesS98.clean(s) }
    var body: some View {
        if let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            Text(t).ltText(.body).foregroundStyle(.white).lineLimit(3).multilineTextAlignment(.leading)      // S118H:BeReal の 本文(15 ふつう)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, LTSpacing.gutter).padding(.top, 8)
        }
    }
}

/// 段階97 → S118P:まだの 写真の ぼかし。作り方は BeReal と 同じ 1つ(LockedBlurS118:長い辺 32px まで 縮めて 1回 だけ ぼかす)。
/// フィードの カード ・ グリッド ・ プロフィールの 今日の カード ・ 予告 ・ 自分の きのうで 同じ 作り方(呼ぶ 名前は 前の まま)
enum LockedVeilV97 {
    static func plate(key: String, _ img: UIImage) -> UIImage { LockedBlurS118.plate(key: "veil97-\(key)", img) }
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

    /// 段階97:「目黒区 • 14:05に撮った」(BeReal の 順 ・ どちらか 無ければ ある 方 だけ)
    static func shotLine(_ p: YesterdayV64Input.Photo?, postPlace: String) -> String? {
        let place = p?.place ?? (postPlace.isEmpty ? nil : postPlace)
        let parts = [place, p?.captured.map { String(localized: "\(HomeV134Rules.clock($0))に撮った") }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " • ")
    }

    /// 読み上げの 値:時刻 ・ 場所 、タグ 、曲 、ひらく 条件
    static func spokenValue(_ p: YesterdayV64Input.Photo?, post: YesterdayV64Input.Post) -> String {
        var parts: [String] = []
        if let l = shotLine(p, postPlace: post.place) { parts.append(l) }
        if let c = FeedCaptionV97.text(p, post: post) { parts.append(c) }                  // 段階98:ひとこと(見える 順:上の 行 → ひとこと)
        if let p, !p.tags.isEmpty { parts.append(p.tags.map { "#\($0)" }.joined(separator: " ")) }
        if let m = p?.music { parts.append(PostChipsV134.musicLine(m)) }
        parts.append(LTCopy.s86LockedBadge(name: post.name))
        return parts.joined(separator: "。")
    }

    /// 32px の ぼかしを 1回 だけ ぼかした 絵(キャッシュ ・ 段階97:LockedVeilV97 の 1つの 作り方)
    static func plate(id: String, _ img: UIImage) -> UIImage { LockedVeilV97.plate(key: "card-\(id)", img) }

    var body: some View {
        // S118P:BeReal の 順(名前の 行 → 写真 → ひとこと → タグ ・ 曲)。ボタンの 列 ・ コメントは ひらいて から
        VStack(alignment: .leading, spacing: 0) {
            ForEach(FeedPostLayoutS118.lockedOrder, id: \.self) { section($0) }
        }
        .id("locked-\(post.id)")
        .padding(.bottom, 8)
    }

    @ViewBuilder private func section(_ s: FeedPostLayoutS118.Section) -> some View {
        switch s {
        case .header:
            FeedPostHeaderV97(name: post.name, friendID: post.friendID, avatar: post.avatar, line: Self.shotLine(photo, postPlace: post.place)) {
                PostMenuV143(name: post.name, onMute: onMute, onReport: onReport, onBlock: onBlock)
            }
        case .photo: photoView.padding(.horizontal, FeedPostLayoutS118.photoInset).padding(.top, FeedPostLayoutS118.headerToPhoto)
        case .caption: FeedCaptionV97(text: FeedCaptionV97.text(photo, post: post))
        case .tags:
            if let p = photo { PostChipsV134(tags: p.tags, music: p.music).padding(.horizontal, LTSpacing.gutter).padding(.top, 6) }
        case .actions, .comments: EmptyView()
        }
    }

    private var photoView: some View {
        // S118P:BeReal と 同じ ぼかし(サーバーの 24×32 だけ ・ 1回 だけ)+ 目の 印 + 太字 + ふつうの 1行。
        // ボタンは なし(ひらくのは 相手が 撮って のせた 時 ・ 自分が 押して できる ことが ない)
        LockedPhotoS118(plate: photo.flatMap { p in p.image.map { Self.plate(id: p.id, $0) } },
                        tint: LTAvatarRules.color(for: LTAvatarRules.key(name: post.name, id: post.friendID)),
                        content: .init(title: LTCopy.s86LockedBadge(name: post.name), message: LTCopy.s97LockedSub), lift: lift)
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .overlay(alignment: .top) {
            if post.locked.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<post.locked.count, id: \.self) { i in Capsule().fill(i <= index ? Color.white : Color.white.opacity(0.35)).frame(height: 3) }
                }.padding(.horizontal, 12).padding(.top, 10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: FeedPostLayoutS118.photoRadius, style: .continuous))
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
            FilmCountdownBlockV170(lead: status.lead, target: status.target, font: LTFont.fixed(64, weight: .bold), style: LTColor.ink, unitFont: LTFont.ui(22, weight: .bold))      // S118T2:大きな 数字は 太い SF(細い 字は 小さな 字 だけ)
                .padding(.top, 24)
            Text(status.sub).ltText(.body).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).padding(.top, 6)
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
            Text(text).ltText(.caption).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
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
        Image(systemName: LockedPhotoRulesS118.symbol).font(LTFont.fixed(22, weight: .semibold)).foregroundStyle(LTColor.ink2)      // S118P:まだの 印は 目に 斜線(BeReal)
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
        Label(text, systemImage: "clock").ltText(.caption).foregroundStyle(.white).lineLimit(1)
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
                        Text(LTCopy.s73SuggestTitle).ltText(.title).foregroundStyle(LTColor.ink).lineLimit(1)
                        Text(line).ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(1).minimumScaleFactor(0.8)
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
