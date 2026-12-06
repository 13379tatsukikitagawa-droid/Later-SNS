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
                Text(card.line1).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(2).minimumScaleFactor(0.85)
                if let l2 = card.line2 { Text(l2).font(LTFont.ui(12)).foregroundStyle(LTColor.ink2).lineLimit(2) }
            }
            Spacer(minLength: 4)
            button
        }
        .padding(12).frame(minHeight: 100)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        // F-Z-15:まだ 1枚も ひらいて いない 時は 叱らない(knock + ベールが 浮く)。ひらく 条件は カードの 1行(line1)
        .onTapGesture { if opened > 0 { onOpen() } else { NotYetV171.touch(condition: card.line1); nudge += 1 } }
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
                Image(systemName: "lock.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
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
            Button(action: onShoot) {
                Text("撮る").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(width: 78, height: 48)
                    .background(LTColor.lime, in: Capsule()).shadow(color: LTColor.lime.opacity(0.4), radius: 10, y: 5)
            }.buttonStyle(HVPress(scale: 0.95))
        case .tomorrow: grayButton("また明日")
        case .from9: grayButton("9:00から")
        }
    }

    private func grayButton(_ t: String) -> some View {
        Text(t).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 14).frame(height: 44)
            .background(Color.white.opacity(0.08), in: Capsule()).accessibilityAddTraits(.isStaticText)
    }
}

/// 投稿 1つ:アバター + 名前 + 「16:42に撮った」/ 写真(3:4 ・ 角丸 24)/ タグ / 返信
struct PostV134: View {
    var post: YesterdayV64Input.Post
    var onReply: () -> Void
    /// v143:「…」(ミュート / 報告 / ブロック)
    var onMute: () -> Void = {}
    var onReport: () -> Void = {}
    var onBlock: () -> Void = {}
    @State private var index = 0
    @State private var pressed = false
    /// v143:長押しの 間は 時間や 日付が 消えて 写真だけ。F-B-10:指が はなれたら(とちゅうで 消えても)かならず もどる
    @GestureState private var peeking = false
    /// F-B-10:左右の 判定は カードの 幅(画面の 幅では ない)
    @State private var cardWidth: CGFloat = 0

    private var photo: YesterdayV64Input.Photo { post.photos[min(index, post.photos.count - 1)] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Group { if let a = post.avatar { Image(uiImage: a).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(post.name)).overlay(Text(String(post.name.prefix(1))).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)) } }
                    .frame(width: 36, height: 36).clipShape(Circle())
                    .frame(width: 44, height: 44).opensProfile(post.friendID)           // v147 S5:アイコンを 押すと その 人の プロフィール
                VStack(alignment: .leading, spacing: 1) {
                    Text(post.name).font(LTFont.ui(15.5, weight: .heavy)).foregroundStyle(.white)
                    if let c = photo.captured { Text("\(HomeV134Rules.clock(c))に撮った").font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2) }
                }.opensProfile(post.friendID)
                Spacer()
                PostMenuV143(name: post.name, onMute: onMute, onReport: onReport, onBlock: onBlock)
            }.padding(.leading, 14).padding(.trailing, 2)
            photoView.padding(.horizontal, 10).padding(.top, 10)
            chips.padding(.horizontal, 14).padding(.top, 12)
            if !post.friendID.isEmpty {
                Button { LTHaptics.play(.tap); onReply() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bubble.left").font(.system(size: 13, weight: .semibold))
                        Text("\(post.name)に返信").font(LTFont.ui(15))
                        Spacer()
                    }.foregroundStyle(LTColor.ink2).padding(.horizontal, 16).frame(height: 48)
                    .background(LTColor.surface2, in: Capsule())
                }.buttonStyle(HVPress(scale: 0.98)).padding(.horizontal, 14).padding(.top, 10)
                    .accessibilityLabel("\(post.name)に返信")
            }
        }
        .id("post-\(post.id)")
        .padding(.bottom, 8)
    }

    private var photoView: some View {
        let p = photo
        return ZStack {
            Color(hex6: 0x1A1A1D)
            if let img = p.image {
                // F-B-10:まだの 写真は 1回 だけ 作った 小さい ぼかしの 絵(表示の たびに blur を かけない)
                if p.opened { Image(uiImage: img).resizable().scaledToFill() }
                else { Image(uiImage: p.lockedPlate ?? Self.lockedImage(id: p.id, img)).resizable().scaledToFill() }   // ふつうは 受けとった 時に 作った 絵(lockedPlate)
            }
            if !p.opened { Image(systemName: "lock.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white.opacity(0.85)) }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .overlay(alignment: .top) {
            if post.photos.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<post.photos.count, id: \.self) { i in Capsule().fill(i <= index ? Color.white : Color.white.opacity(0.35)).frame(height: 3) }
                }.padding(.horizontal, 12).padding(.top, 10)
            }
        }
        .overlay(alignment: .topLeading) {
            if p.opened, !peeking, let c = p.captured {
                WaitedBadgeV171(captured: c)
                    .padding(.leading, 12).padding(.top, post.photos.count > 1 ? 26 : 14)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if p.opened, !peeking, let c = p.captured { DateStamp(text: HomeV134Rules.stamp(c)).padding(.trailing, 16).padding(.bottom, 14) }
        }
        .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
        .scaleEffect(pressed ? 0.97 : 1)
        .animation(.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.16), value: pressed)
        .onTapGesture { location in
            // 押すと 少し ちぢむ(振動は なし)
            pressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { pressed = false }
            // 左 40% ・ 右 60% の タップで 前後の 写真(カードの 幅で 分ける ・ F-Z-10:UIScreen は 読まない)
            step(location.x < cardWidth * 0.4 ? -1 : 1)
        }
        // v143:長押しの 間は 時間や 日付を 消して 写真だけ(ふっ)。指を はなすと 戻る(@GestureState なので 取り消しでも もどる)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.25)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .updating($peeking) { value, state, _ in
                    if case .second(true, _) = value, !state { state = true; LTHaptics.play(.peek) }
                }
        )
        // F-B-10:読み上げは 1つの「調整できる」要素。名前 = 見えて いる 名前・値「16時間20分待った。3枚中2枚」。上下スワイプで 前後に めくる
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("post.photo")
        .accessibilityLabel(post.name)
        .accessibilityValue(HomeV134Rules.cardSpokenValue(index: min(index, post.photos.count - 1), count: post.photos.count, captured: p.captured, opened: p.opened))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }

    /// 前後に めくる(はしでは 止まる)
    private func step(_ d: Int) {
        guard post.photos.count > 1 else { return }
        let next = min(post.photos.count - 1, max(0, index + d))
        if next != index { LTHaptics.play(.select); index = next }
    }

    /// まだの 写真の ぼかし:受けとった 写真ごとに 1回 だけ 作る 小さい 絵(V64Images の キャッシュ)。見た目は 前の blur(24)+ 彩度 0.6 に あわせる
    /// (写真の 長い辺 ≒ 490pt に 24pt の ぼかし = 長い辺の 約 4.9%)。
    /// V64Images.blurred は 小さい 絵を 画面の 倍率(3x など)で 描き、CIGaussianBlur は ピクセルで ぼかすので、半径に その 倍率を かける
    static func lockedImage(id: String, _ img: UIImage) -> UIImage {
        let side = max(1, max(img.size.width, img.size.height))
        let pixelScale = UIGraphicsImageRendererFormat.preferred().scale
        return V64Images.blurred(key: "postLocked-\(id)", source: img, maxPixel: 96, radius: side * 0.049 * pixelScale, saturation: 0.6)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let t = photo.tag { TagChip(text: t, hashColor: HomeV134Parts.hashColor(t)) }
                if let m = photo.music {
                    HStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(LinearGradient(colors: [LTColor.tagPink, Color(hex6: 0x7F5BFF)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 22, height: 22)
                        Text(m.artist.isEmpty ? m.title : "\(m.title) — \(m.artist)").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(1)
                    }.padding(.horizontal, 8).frame(height: 32).background(Color.white.opacity(0.07), in: Capsule())
                }
            }
        }
    }
}

/// 今日の フィルム(シート)。段階7(F-B-04):文は filmStatus から。数字の すぐ 上に 何までの 時間かを 書く。
/// 空の コマは 点線の 枠 + 番号の 丸 ・ ライムの「撮る」は 1つ だけ。撮って いない 日は 線に 点を 出さない
struct TodaysFilmSheetV134: View {
    var shotTimes: [Date]
    var status: HomeV134Rules.FilmStatus
    var now: Date
    var onShoot: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    /// F-G-01:この シートで 見せた 送れなかった 写真(見た ので 共有の 知らせは 消す。閉じるまでは 出しておく)
    @State private var seenDrops: [ShotUploadRules.DropReason] = []

    private var progress: Double { HomeV134Rules.filmProgress(shotTimes: shotTimes, target: status.target, now: now) }
    private var shootSlot: Int? { HomeV134Rules.shootSlot(shots: shotTimes.count, status: status) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                DisplayTitle(text: "Today's Film", size: 46)
                Spacer()
                Button { LTHaptics.play(.tap); dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                }.accessibilityLabel("閉じる")
            }.padding(.top, 20)
            HStack(spacing: 14) {
                let sorted = shotTimes.sorted()
                ForEach(0..<3, id: \.self) { i in
                    if i < sorted.count { shotFrame(sorted[i]) } else { emptyFrame(i) }
                }
            }.padding(.top, 22).padding(.horizontal, 6)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    // ライムは 1かたまりに 1つ:「撮る」が ある 間は 線を 白に
                    if progress > 0 { Capsule().fill(shootSlot == nil ? LTColor.lime : Color.white.opacity(0.85)).frame(width: max(6, g.size.width * progress)) }
                }
            }.frame(height: 6).padding(.top, 26).accessibilityHidden(true)
            HStack {
                Text(shotTimes.min().map { "撮った \(HomeV134Rules.clock($0))" } ?? " ").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
                Spacer()
                Text(status.endLabel).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
            }.padding(.top, 8)
            // F-G-01:送れずに 列に のこって いる 写真(いつ 送るか)と、送れなかった 写真(見るまで のこる 1行)
            if let pending = ShotUploadRules.pendingLine(LattagUploadStatus.shared.waiting, cause: LattagUploadStatus.shared.cause) {
                statusRow("arrow.up.circle", pending)
            }
            if let reveal = LattagRevealStatus.shared.line { statusRow(LattagRevealStatus.shared.offline ? "wifi.slash" : "clock.arrow.circlepath", reveal) }     // F-G-08 ・ F-C-04:ひらく 準備中(本当の 枚数)
            if let drop = ShotUploadRules.dropLine(seenDrops + LattagUploadStatus.shared.unseenDrops) {
                statusRow("exclamationmark.circle", drop)
            }
            Spacer(minLength: 0)
            FilmCountdownBlockV170(lead: status.lead, target: status.target, font: LTFont.display(84), style: LinearGradient(colors: [.white, LTColor.tagGray], startPoint: .top, endPoint: .bottom))
            Text(status.sub).font(LTFont.ui(15)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).padding(.top, 6)
            Spacer(minLength: 0)
        }.padding(.horizontal, 18).padding(.bottom, 24)
        // F-G-01:ひらいた 時に 出て いた 送れなかった 写真は「見た」(バーの 1行は 消える)。開いて いる 間に 来た 分も 見た ことに
        .onAppear { seeDrops() }
        .onChange(of: LattagUploadStatus.shared.unseenDrops.count) { _, _ in seeDrops() }
    }

    private func shotFrame(_ t: Date) -> some View {
        VStack {
            Spacer(minLength: 0)
            Text(HomeV134Rules.clock(t)).font(LTFont.stamp(12)).foregroundStyle(LTColor.paperLabel).padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LTColor.chekiFrame)
                .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(8).padding(.bottom, 26) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(HomeV134Rules.clock(t))に撮った1枚")
    }

    /// 空の コマ:点線の 枠 + 番号の 丸。撮れる 日は 最初の 空きに ライムの「撮る」を 1つ
    private func emptyFrame(_ i: Int) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
            .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                if shootSlot == i {
                    Button { LTHaptics.play(.tap); dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onShoot() } } label: {
                        Text(LTCopy.filmEmptyShoot).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                            .frame(minWidth: 64, minHeight: 44).padding(.horizontal, 4).background(LTColor.lime, in: Capsule())
                    }
                    .buttonStyle(HVPress(scale: 0.94)).accessibilityLabel(LTCopy.filmEmptyShoot)
                } else {
                    Text("\(i + 1)").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .frame(width: 28, height: 28).overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1.5))
                        .accessibilityLabel(LTCopy.filmEmptyA11y(n: "\(i + 1)"))
                }
            }
    }

    private func seeDrops() { seenDrops += LattagUploadStatus.shared.markDropsSeen() }

    private func statusRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
            Text(text).font(LTFont.ui(13, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(LTColor.ink2)
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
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
