import SwiftUI

// v145 D4:現像の しくみを 置きかえ(現像液 → 真っ白な 膜 → 暗い 所から 色 → 後追い)。ぼかしは 使わない。長押しは「あたためる」(時計 ・ 振動が 8倍)。
// v134 Phase 3:ひらく(撮った あと = きのうの 写真が ひらく)。見本 screens/34〜36。
// 上から 光(弱め)。「YESTERDAY ・ 11.25 ・ 17:12」+「17時間20分待った」(段階20 F-B-18。「1 / 3」は 写真の 下の 小さな 字)。チェキ(白い 枠 ・ 下が 広い ・ 角丸 6)の 中で、
// 写真が ミルク色から 現像される(`filmDevelop`)。何もしなくても 9秒で ひらき、写真を おさえている 間は 1.4秒の 速さ。
// ひらいたら 触感「トトトン」→ 下から「あと2枚は、今日撮るたびにひらきます」+ ライム「投稿する」/ しずかな「自分だけにする」(段階96)。
// 段階56:下の 段は「のせる / 自分だけ」+ 1行 だけ(消す は 右上の「…」・ 24:00 の きまりは はじめての 1回 ・ のこりの 枚数は 写真の 下)。紙の 上の 日付は paperInk2。
// S118J:写真を 指で こすると 速く 現像(おさえる だけ = 8倍 ・ こする = 指の 速さで 8〜16倍)。こする 間は ザラザラの 続く 振動 + 24pt ごとの 粒 ・ 指の 下に 光る 点 1つ。
// はじめての 1回 だけ 写真の 下に「写真をこすると、はやく現像できます」。VoiceOver は 今の まま(あたためる の 動作)。
// どの 写真が ひらくか ・ いくつ ひらくかは 今までの まま(呼ぶ 側が 決める)。結果は .posted(のせる)/ .skipped(自分だけ)/ .later(下へ 払う)。

struct ReleaseRevealV89View: View {
    let image: UIImage?
    let ordinal: Int
    let count: Int
    var tag: String?
    var time: String
    var place: String?
    var playsReveal: Bool
    /// F-B-07:友だちが 0人。「投稿する」の 上に「見せたい人を招待する」(Home の 招待の シート ・ 写真は 出さない)と、見られる 期間の 1行
    var noFriends = false
    /// 段階20(F-B-18):撮った 時刻。ある 時は 上に「17時間20分待った」(Home の 札と 同じ 部品 WaitedBadgeV171)
    var captured: Date? = nil
    /// 段階40:動画なら ひらいた あと ポスターの 上で 流す(消音 ・ 右下で 音)
    var video: ShotVideoSource? = nil
    /// S118J:DEBUG の 見本どり(はじめての 1行 / こすって いる 所)。時計を 止めて 撮る
    var debugRub: RubDebugS118? = nil
    var onFinish: (YesterdayRevealView.Outcome) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock = RevealClock()
    @State private var haptics = RevealHapticsV145()
    @State private var warming = false
    @State private var latentImage: Image?
    @State private var frozen = false
    @State private var finished = false
    @State private var opened = false
    @State private var dragY: CGFloat = 0
    @State private var flying: Bool?    // true = のせる(上へ) / false = 自分だけ(下へ)
    @State private var task: Task<Void, Never>?       // 「ひらいた」を 出す 時刻
    @State private var settleTask: Task<Void, Never>?
    @State private var confirmDelete = false            // 段階56:右上の「…」(消す)
    @State private var confirmDeleteFinal = false       // 消す 前の 確認(1回)
    /// 段階56:24:00 の きまりは はじめて ひらいた 時 だけ 下の 1行に 出す
    @State private var showsPostRule = false
    @AppStorage(ReleaseRevealV89View.postRuleSeenKey) private var postRuleSeen = false
    /// F-B-07:上 ・ ヒント ・ 下の 段の 高さ(はかった 値)。チェキは のこりの 高さに 入る 大きさに する(下の 段や 上の 字を 画面の 外へ 押さない)
    @State private var headerH: CGFloat = 0
    @State private var hintH: CGFloat = 0
    @State private var bottomH: CGFloat = 0
    /// 段階20(F-B-19):はじめて ひらく 時だけ「どの1枚がひらくかは、ひらくまでわからない」(この 画面の 間は 出しておく)
    @State private var showsRandomHint = false
    @AppStorage(ReleaseRevealV89View.randomHintSeenKey) private var randomHintSeen = false
    /// S118J:こすって 現像(指の 動き ・ 続く 振動 ・ 光る 点)。点 だけが 読む(体 全体を 毎回 描きなおさない)
    @State private var rub = RubSessionS118()
    @State private var showsRubHint = false
    @AppStorage(RubDevelopRules.hintSeenKey) private var rubHintSeen = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LTColor.bg.ignoresSafeArea()
                RadialGradient(colors: [Color.white.opacity(0.22 * (opened ? 0.6 : 0.85)), .clear], center: UnitPoint(x: 0.5, y: 0.0), startRadius: 0, endRadius: proxy.size.height * 0.42)
                    .ignoresSafeArea().allowsHitTesting(false)
                VStack(spacing: 0) {
                    // S106:上は ストーリーの 形(何枚目かの 線 → 日付 ・「待った」→ 右に「…」)。左に よせて 写真の 上の 空きを 小さく
                    VStack(alignment: .leading, spacing: 12) {
                        progressBar
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("きのう・\(Self.dateLabel)・\(time)").font(LTFont.ui(15, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.85)
                                if let captured { WaitedBadgeV171(captured: captured) }
                            }
                            Spacer(minLength: 0)
                            LTCircleButton(systemImage: "ellipsis", label: LTCopy.s56More, haptic: .sheet) { confirmDelete = true }
                                .opacity(opened && flying == nil ? 1 : 0)
                                .allowsHitTesting(opened && flying == nil && !finished)
                                .accessibilityHidden(!opened)
                                .accessibilityIdentifier("reveal.menu")
                        }
                        if showsRandomHint {
                            Text(LTCopy.revealRandomFirst).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                                .lineLimit(2).minimumScaleFactor(0.85)
                        }
                    }
                    .padding(.horizontal, LTSpacing.gutter)
                    .padding(.top, max(56, proxy.safeAreaInsets.top + 8))      // 外側で ignoresSafeArea して いる ので 0 の 時が ある(時計に かさねない)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerH = $0 }
                    Spacer(minLength: 12)
                    cheki(width: chekiWidth(proxy.size))
                        .opacity(flying == nil ? 1 : 0)
                        .offset(y: flying == true ? -proxy.size.height : (flying == false ? 160 : 0))
                        .animation(.easeIn(duration: 0.62), value: flying)
                    // 段階56:ひらいた あとは 写真の 下に「あと1枚は、今日撮るたびにひらく」(高さは はじめから とって おく ・ チェキが ずれない)
                    // S118J:ひらく 前 + はじめての 1回 だけ、同じ 場所に こする ヒント
                    Text(opened ? restLine : (showsRubHint ? Self.rubHint : " ")).font(LTFont.ui(13, weight: .medium)).foregroundStyle(LTColor.ink2)
                        .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 16).padding(.top, 14)
                        .opacity(opened || showsRubHint ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: showsRubHint)
                        .accessibilityHidden(!opened)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hintH = $0 }
                    Spacer(minLength: 12)
                    // S106:下の 段は いつも 画面の 下(ひらく 前 = 長押しの つまみ ・ ひらいた あと = 投稿する / 自分だけ)。下に 空きを のこさない
                    ZStack(alignment: .bottom) {
                        bottom
                            .opacity(opened ? 1 : 0).offset(y: opened || reduceMotion ? 0 : 30)
                            .allowsHitTesting(opened && flying == nil && !finished)
                            .accessibilityHidden(!opened)
                        if !opened { warmControl.transition(.opacity) }
                    }
                    .padding(.horizontal, 16).padding(.bottom, max(proxy.safeAreaInsets.bottom, 12) + 6)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomH = $0 }
                }
            }
            .offset(y: max(0, dragY))
            .gesture(DragGesture(minimumDistance: 14).onChanged { if !warming && $0.translation.height > 0 { dragY = $0.translation.height } }
                .onEnded { v in if v.translation.height > 140 { finish(.later) } else { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dragY = 0 } } })
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onAppear(perform: begin)
        .onDisappear { task?.cancel(); settleTask?.cancel(); haptics.stop(); stopRub(); LTHaptics.endHold() }
        .accessibilityAction(.escape) { finish(.later) }
    }

    /// S106:上の 線(何枚目か)。前の 1枚は いっぱい ・ 今の 1枚は 現像の すすみ ・ あとの 1枚は 空。動きは scaleEffect だけ
    private var progressBar: some View {
        let n = max(1, count), cur = max(1, min(ordinal, n)) - 1
        return PausableTimeline(minimumInterval: 1.0 / 30, paused: frozen || opened || !playsReveal, stopsForReduceMotion: false) { ctx in
            let p = opened || !playsReveal ? 1 : Self.warmProgress(clock.value(at: ctx.date), reduceMotion: reduceMotion)
            HStack(spacing: 4) {
                ForEach(0..<n, id: \.self) { i in
                    Capsule().fill(Color.white.opacity(0.28))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(Color.white).scaleEffect(x: i < cur ? 1 : (i == cur ? p : 0), anchor: .leading)
                        }
                        .clipShape(Capsule())
                        .frame(height: 3)
                }
            }
        }
        .frame(height: 3)
        .accessibilityElement()
        .accessibilityLabel(HomeV134Rules.spokenProgress(max(1, ordinal) - 1, of: max(1, count)))
        .accessibilityIdentifier("reveal.progress")
    }

    /// 現像の すすみ(0〜1)。ひらく 時刻(doneAt)で 1
    static func warmProgress(_ clockValue: TimeInterval, reduceMotion: Bool) -> CGFloat {
        CGFloat(max(0, min(1, clockValue / RevealTiming.doneAt(reduceMotion: reduceMotion))))
    }

    /// あたためて いる 間の 紙の 色(チェキの 紙と 同じ)
    static let warmPaper = Color(red: 0.973, green: 0.933, blue: 0.882)

    /// S106:長押しの つまみ(字 だけの ヒントを 押せる 物に)。押して いる 間は 時計 ・ 振動が 8倍。中の 帯は 現像の すすみ(scaleEffect)
    private var warmControl: some View {
        HStack(spacing: 10) {
            Image(systemName: warming ? "flame.fill" : "hand.tap.fill").font(LTFont.fixed(17, weight: .bold))
                .contentTransition(.symbolEffect(.replace)).accessibilityHidden(true)
            Text("長押しで、あたためる").font(LTFont.ui(17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
        }
        .foregroundStyle(warming ? LTColor.paperInk : .white)
        .frame(maxWidth: .infinity).frame(height: PostChoiceRulesS96.height)
        .background {
            PausableTimeline(minimumInterval: 1.0 / 30, paused: frozen || opened || !playsReveal, stopsForReduceMotion: false) { ctx in
                let p = Self.warmProgress(clock.value(at: ctx.date), reduceMotion: reduceMotion)
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.08)
                    Rectangle().fill(Self.warmPaper.opacity(warming ? 1 : 0.22)).scaleEffect(x: p, anchor: .leading)
                }
            }
            .clipShape(Capsule())
        }
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .scaleEffect(warming && !reduceMotion ? 0.97 : 1)
        .animation(reduceMotion ? nil : LTMotion.spring, value: warming)
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: 60, maximumDistance: 400, perform: {}, onPressingChanged: { pressing in setWarming(pressing) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "長押しで、あたためる"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { setWarming(true) }
        .accessibilityIdentifier("reveal.warm")
    }

    /// F-B-07:チェキの 幅。上 ・ 写真の 下の 1行 ・ 下の 段を はかった のこりに 入る 幅(S106:300 で 止めず、高さが あれば 大きく)
    private func chekiWidth(_ size: CGSize) -> CGFloat {
        let header = headerH > 0 ? headerH : 120
        let hint = hintH > 0 ? hintH : 34
        let bottomPart = bottomH > 0 ? bottomH : (noFriends ? 300 : 220)
        let room = size.height - header - hint - bottomPart - 24
        return Self.chekiWidth(room: room, screenWidth: size.width)
    }

    /// のこりの 高さ room に 入る チェキの 幅(画面の はば − 48 まで ・ 最小 160)。S106:大きい 画面で 300 に 止めない
    static func chekiWidth(room: CGFloat, screenWidth: CGFloat) -> CGFloat {
        let byHeight = (room - 62) * 3 / 4 + 28
        return max(160, min(screenWidth - 48, byHeight))
    }

    // MARK: チェキ

    private func cheki(width: CGFloat) -> some View {
        let photoW = width - 28
        let photoH = photoW * 4 / 3
        return VStack(spacing: 0) {
            PausableTimeline(minimumInterval: nil, paused: frozen, stopsForReduceMotion: false) { ctx in
                let st = RevealTiming.state(at: playsReveal ? clock.value(at: ctx.date) : 1_000, reduceMotion: reduceMotion)
                ZStack {
                    if st.phase == .wave, let latentImage {
                        // 気配の 上を、ぬれた 膜が 下から 上へ おおう
                        latentImage.resizable().interpolation(.high).frame(width: photoW, height: photoH)
                            .modifier(DevelopEffect(t: st.t, eCap: Develop.latentECap, satK: Develop.latentSatK, front: st.front))
                    } else if st.phase == .milky {
                        Develop.veilColor                                     // 真っ白な 膜(この 間に 気配 → 本物に 入れかえる。見えない)
                    } else if let image {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: photoW, height: photoH).clipped()
                            .modifier(DevelopEffect(t: st.t))
                    } else { Develop.veilColor }
                    FilmGrain(opacity: 0.55 - 0.35 * min(st.t, 1))
                    Gloss(x: 0, y: 0)
                }
            }
            .frame(width: photoW, height: photoH).clipped()
            .overlay(alignment: .topLeading) { RubGlowS118(session: rub) }          // S118J:指の 下の 光る 点(位置 = offset ・ 出る = opacity)
            .overlay { if opened, let video { ShotVideoView(source: video).transition(.opacity) } }
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .contentShape(Rectangle())
            // S118J:おさえる(= あたためる 8倍)+ こする(指の 速さで 8〜16倍)。ひらいた あとは 外して 下へ 払う を 通す
            .gesture(rubGesture, including: canRub ? .all : .subviews)
            .accessibilityLabel(opened ? String(localized: "きのうの写真") : String(localized: "きのうの写真。") + LTCopy.a11yPhotoLocked)
            .accessibilityAction(named: "あたためる") { setWarming(true) }
            HStack {
                if let tag, !tag.isEmpty { Text("#\(tag)").font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.paperInk).lineLimit(1) }
                Spacer(minLength: 8)
                DateStamp(text: Self.stamp, size: 13, onPaper: true).opacity(opened ? 1 : 0.5)      // 段階56:紙の 上は オレンジに しない
            }.frame(width: photoW, height: 46)
        }
        .padding(.top, 14).padding(.horizontal, 14).padding(.bottom, 2)
        // あたためている 間:紙が ほんの 少し あたたかい 色に
        .background { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(warming ? Color(red: 0.973, green: 0.933, blue: 0.882) : LTColor.chekiFrame).shadow(color: .black.opacity(0.45), radius: 16, y: 10) }      // S116E:影は 小さく やわらかく
        .shadow(color: Color(red: 1, green: 0.63, blue: 0.31).opacity(warming ? 0.16 : 0), radius: 30, y: 18)
        .scaleEffect(warming ? 0.985 : 1)
        .animation(LTMotion.spring, value: warming)
    }

    /// 段階56:上の 字の 上の あき(「…」の 押せる 48 の まんなか − 12pt の 字の 行の 半分)
    static let headerTextInset: CGFloat = 16

    /// 段階56:ひらいた あとの 1行(のこりの 枚数)。ヒントと 同じ 場所
    private var restLine: String { count - ordinal > 0 ? LTCopy.s54RevealRest(n: "\(count - ordinal)") : LTCopy.s54RevealAllDone }

    /// 段階96:下の 段 = 上に 1行(投稿すると… / 友だち 0人は「見せたい人を招待する」の 行)→ ライムの「投稿する」→ しずかな「自分だけにする」。
    /// 2つを 横に 2:1 で ならべず、たてに 主 → 2番目(PostChoiceS96 の 部品)。消す は 右上の「…」・ 24:00 の きまりは はじめて ひらいた 時 だけ
    private var bottom: some View {
        VStack(spacing: 10) {
            if noFriends {
                // F-B-07:Home の 招待の シート(写真は 出さない)。1行の 説明は 読み上げの ヒント
                Button { NotificationCenter.default.post(name: .openInviteCardV171, object: nil) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "person.badge.plus").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink).accessibilityHidden(true)
                        Text(LTCopy.revealNoFriendsInvite).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.button))
                .accessibilityHint(LTCopy.revealNoFriendsLine)
                .accessibilityIdentifier("reveal.invite")
            } else {
                PostStatusLineS96(text: LTCopy.s96PostHint(friend: LTCopy.wordFriend), systemImage: "person.2.fill")
            }
            if showsPostRule {
                Text(LTCopy.s56RevealPostRule).font(LTFont.ui(12)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reveal.postRule")
            }
            VStack(spacing: 4) {
                PostButtonS96 { publish(true) }                                    // 振動は publish の 中で 1回(.posted)
                PostQuietButtonS96(title: LTCopy.s96PostPrivate, systemImage: PostChoiceRulesS96.privateIcon) { publish(false) }
                    .accessibilityIdentifier("reveal.private")
            }
            .padding(.top, 2)
        }
        .confirmationDialog(LTCopy.s56More, isPresented: $confirmDelete, titleVisibility: .hidden) {
            Button(LTCopy.s56RevealDelete, role: .destructive) { DispatchQueue.main.async { confirmDeleteFinal = true } }
            Button("やめる", role: .cancel) {}
        }
        .confirmationDialog("この写真を消しますか?", isPresented: $confirmDeleteFinal, titleVisibility: .visible) {
            Button("消す", role: .destructive) { LTHaptics.play(.warning); finish(.deleted) }     // 段階20(F-B-18):警告は「消す」を えらんだ 時
            Button("やめる", role: .cancel) {}
        } message: { Text("\(LTCopy.wordFriend)のHomeからも消えます。もとにもどせません。") }
    }

    // MARK: 動き

    private static var yesterday: Date { Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date() }
    private static var dateLabel: String { let f = DateFormatter(); f.dateFormat = "MM.dd"; return f.string(from: yesterday) }
    private static var stamp: String { HomeV134Rules.stamp(yesterday) }

    /// 写真の 下の 小さな 字「1 / 2」(v152 の 形)
    static func ordinalText(ordinal: Int, count: Int) -> String { "\(max(1, ordinal)) / \(max(1, count))" }

    /// 段階20(F-B-19):「どの1枚がひらくか」の 1行を 出すか。はじめて ひらく 時 だけ(1枚 しか ない 日は えらぶ 物が ないので 出さず、見た ことにも しない)
    static let randomHintSeenKey = "reveal.randomHintSeen"
    static func showsRandomHint(seen: Bool, playsReveal: Bool, count: Int) -> Bool { !seen && playsReveal && count > 1 }

    /// 段階56:24:00 の きまり(のせない ・ ひらかない 写真の ゆくえ)は はじめて ひらいた 時 だけ。
    /// 「見た」に するのは 写真が ひらいて 下の 段が 出た 時(ひらく 前に 下へ 払って 出ても、次に また 出す)
    static let postRuleSeenKey = "reveal.postRuleSeen.s56"
    static func showsPostRule(seen: Bool) -> Bool { !seen }
    /// ひらいた 時に「見た」に する か(この 画面で きまりを 出して いる 時 だけ)
    static func marksPostRuleSeen(showing: Bool, opened: Bool) -> Bool { showing && opened }

    /// 下の 段が 出た(= ひらいた)。24:00 の きまりを 出して いれば、ここで はじめて「見た」に する
    private func didOpen() {
        if Self.marksPostRuleSeen(showing: showsPostRule, opened: opened) { postRuleSeen = true }
    }

    private func begin() {
        if Self.showsRandomHint(seen: randomHintSeen, playsReveal: playsReveal, count: count) { showsRandomHint = true; randomHintSeen = true }
        if Self.showsPostRule(seen: postRuleSeen) { showsPostRule = true }       // 「見た」は ひらいた 時(didOpen)
        latentImage = Self.latent(of: image)
        guard playsReveal else { opened = true; frozen = true; didOpen(); return }
        if RubDevelopRules.showsHint(seen: rubHintSeen, playsReveal: playsReveal) { showsRubHint = true; rubHintSeen = true }
        if let debugRub {
            // DEBUG の 見本:時計を 止めて(現像の とちゅう)、ヒント / こすって いる 所を 出す
            showsRubHint = debugRub == .hint
            clock.start(at: Date().addingTimeInterval(-debugRub.clockValue)); clock.setRate(0)
            if debugRub == .rubbing { warming = true; rub.point = CGPoint(x: 150, y: 210) }
            return
        }
        clock.start(); haptics.start(reduceMotion: reduceMotion); scheduleDone()
    }

    /// 本物の 写真から 6×8 の 気配を 作る(ひらく 時だけ・9:00 より あと)
    private static func latent(of image: UIImage?) -> Image? {
        guard let image else { return nil }
        let r = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 80), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
        let small = r.image { _ in
            let s = max(60 / image.size.width, 80 / image.size.height)
            image.draw(in: CGRect(x: (60 - image.size.width * s) / 2, y: (80 - image.size.height * s) / 2, width: image.size.width * s, height: image.size.height * s))
        }
        guard let cg = small.cgImage, let g = LatentGrid(photo: cg), let sm = g.smoothImage() else { return nil }
        return Image(decorative: sm, scale: 1)
    }

    /// あたためる:時計と 振動を 同じ 速さに する(絵と 振動が ずれない)。長押しの 振動(ramp)も そのまま
    private func setWarming(_ on: Bool) {
        guard !opened, !finished, playsReveal, on != warming else { return }
        warming = on
        applyRate(on ? RevealTiming.warmRate : 1)
        if on { LTHaptics.beginHold() } else { LTHaptics.endHold() }
    }

    /// 時計 ・ ひらく 振動(AHAP)を 同じ 倍率に して、「ひらいた」の 時刻を 計算しなおす
    private func applyRate(_ r: Double) {
        clock.setRate(r)
        haptics.setRate(Float(r) * (reduceMotion ? RevealHapticsV145.reducedRate : 1))
        scheduleDone()
    }

    // MARK: S118J こすって 現像

    static let rubHint = String(localized: "写真をこすると、はやく現像できます")

    private var canRub: Bool { playsReveal && !opened && !finished && debugRub == nil }

    private var rubGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in rubChanged(v.location, time: v.time.timeIntervalSinceReferenceDate) }
            .onEnded { _ in stopRub(); setWarming(false) }
    }

    /// 指が ふれた = あたためる(今の まま)。8pt 動いたら こする:長押しの ramp を ザラザラに 替え、速さで 時計を 速く する
    private func rubChanged(_ p: CGPoint, time t: TimeInterval) {
        guard canRub else { return }
        guard rub.active else {
            rub.active = true; rub.tracker.begin(at: p, time: t)
            setWarming(true)
            return
        }
        let grains = rub.tracker.move(to: p, time: t)
        guard rub.tracker.isRubbing else { return }
        if !rub.rubbing { beginRubbing() }
        rub.point = p
        if grains > 0 { rub.texture.grain() }
    }

    private func beginRubbing() {
        rub.rubbing = true
        LTHaptics.endHold()
        rub.texture.start()
        rubHintSeen = true
        rub.loop?.cancel()
        // 40ms ごとに 速さを 見て、続く 振動の 強さと 時計の 倍率を 合わせる(指が 止まれば 8倍 に もどる)
        rub.loop = Task { @MainActor in
            while !Task.isCancelled {
                let now = Date().timeIntervalSinceReferenceDate
                let v = rub.tracker.speed(at: now)
                rub.texture.update(speed: v, now: now)
                let r = RubDevelopRules.rate(speed: v)
                if warming, !opened, abs(r - clock.rate) >= RubDevelopRules.rateStep { applyRate(r) }
                try? await Task.sleep(for: .seconds(RubDevelopRules.updateInterval))
            }
        }
    }

    private func stopRub() {
        rub.loop?.cancel(); rub.loop = nil
        rub.texture.stop()
        rub.active = false; rub.rubbing = false
        if rub.point != nil { rub.point = nil }
    }

    /// 「ひらいた」を 出す 時刻を、今の 速さで 計算しなおす
    private func scheduleDone() {
        task?.cancel()
        let left = max(0, RevealTiming.doneAt(reduceMotion: reduceMotion) - clock.value(at: .now)) / clock.rate
        task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled, !opened else { return }
            complete()
        }
    }

    private func complete() {
        stopRub()
        warming = false; clock.setRate(1); haptics.setRate(1); LTHaptics.endHold()
        LTHaptics.play(.opened)                                   // ひらいた:トトトン
        withAnimation(.easeOut(duration: 0.4)) { opened = true }
        didOpen()
        // 後追い(60秒)が おわったら 描くのを 止める
        settleTask = Task { @MainActor in try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled { frozen = true } }
    }

    private func publish(_ friends: Bool) {
        guard flying == nil, !finished else { return }
        flying = friends
        LTHaptics.play(friends ? .posted : .tap)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { finish(friends ? .posted : .skipped) }
    }

    private func finish(_ o: YesterdayRevealView.Outcome) {
        guard !finished else { return }
        finished = true; task?.cancel(); settleTask?.cancel(); haptics.stop(); stopRub(); LTHaptics.endHold()
        onFinish(o)
    }
}

// MARK: - S118J こすって 現像の 部品

/// こする 間の 状態。`point` だけ 見える(光る 点が 読む)・ のこりは 描きなおしに 関わらない
@Observable @MainActor
final class RubSessionS118 {
    var point: CGPoint?
    @ObservationIgnored var tracker = RubTracker()
    @ObservationIgnored let texture = RubTexture()
    @ObservationIgnored var loop: Task<Void, Never>?
    @ObservationIgnored var active = false
    @ObservationIgnored var rubbing = false
    nonisolated init() {}
}

/// DEBUG の 見本どり(`-debugRoute revealRub` / `revealRubbing`)
enum RubDebugS118 {
    case hint, rubbing
    /// 止める 時計の 位置(秒):ヒント = 膜の 上 ・ こする = 現像の とちゅう
    var clockValue: TimeInterval { self == .hint ? 1.2 : 5.5 }
}

/// 指の 下の 光る 点(大きさは 変えない ・ 位置は offset ・ 出る / 消えるは opacity)
struct RubGlowS118: View {
    let session: RubSessionS118
    static let size: CGFloat = 64

    var body: some View {
        let p = session.point ?? .zero
        Circle()
            .fill(RadialGradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0)], center: .center, startRadius: 0, endRadius: Self.size / 2))
            .frame(width: Self.size, height: Self.size)
            .offset(x: p.x - Self.size / 2, y: p.y - Self.size / 2)
            .opacity(session.point == nil ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
