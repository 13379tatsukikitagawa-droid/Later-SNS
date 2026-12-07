import SwiftUI

// v145 D4:現像の しくみを 置きかえ(現像液 → 真っ白な 膜 → 暗い 所から 色 → 後追い)。ぼかしは 使わない。長押しは「あたためる」(時計 ・ 振動が 8倍)。
// v134 Phase 3:ひらく(撮った あと = きのうの 写真が ひらく)。見本 screens/34〜36。
// 上から 光(弱め)。「YESTERDAY ・ 11.25 ・ 17:12」+「17時間20分待った」(段階20 F-B-18。「1 / 3」は 写真の 下の 小さな 字)。チェキ(白い 枠 ・ 下が 広い ・ 角丸 6)の 中で、
// 写真が ミルク色から 現像される(`filmDevelop`)。何もしなくても 9秒で ひらき、写真を おさえている 間は 1.4秒の 速さ。
// ひらいたら 触感「トトトン」→ 下から「あと2枚は、今日撮るたびにひらきます」+ ライム「のせる」/ グレー「自分だけ」。
// どの 写真が ひらくか ・ いくつ ひらくかは 今までの まま(呼ぶ 側が 決める)。結果は .posted(のせる)/ .skipped(自分だけ)/ .later(下へ 払う)。

struct ReleaseRevealV89View: View {
    let image: UIImage?
    let ordinal: Int
    let count: Int
    var tag: String?
    var time: String
    var place: String?
    var playsReveal: Bool
    /// F-B-07:友だちが 0人。「のせる」の 下に「見せたい人を招待する」(Home の 招待の シート ・ 写真は 出さない)と、見られる 期間の 1行
    var noFriends = false
    /// 段階20(F-B-18):撮った 時刻。ある 時は 上に「17時間20分待った」(Home の 札と 同じ 部品 WaitedBadgeV171)
    var captured: Date? = nil
    /// 段階40:動画なら ひらいた あと ポスターの 上で 流す(消音 ・ 右下で 音)
    var video: ShotVideoSource? = nil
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
    @State private var confirmDelete = false
    /// F-B-07:上 ・ ヒント ・ 下の 段の 高さ(はかった 値)。チェキは のこりの 高さに 入る 大きさに する(下の 段や 上の 字を 画面の 外へ 押さない)
    @State private var headerH: CGFloat = 0
    @State private var hintH: CGFloat = 0
    @State private var bottomH: CGFloat = 0
    /// 段階20(F-B-19):はじめて ひらく 時だけ「どの1枚がひらくかは、ひらくまでわからない」(この 画面の 間は 出しておく)
    @State private var showsRandomHint = false
    @AppStorage(ReleaseRevealV89View.randomHintSeenKey) private var randomHintSeen = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LTColor.bg.ignoresSafeArea()
                RadialGradient(colors: [Color.white.opacity(0.22 * (opened ? 0.6 : 0.85)), .clear], center: UnitPoint(x: 0.5, y: 0.0), startRadius: 0, endRadius: proxy.size.height * 0.42)
                    .ignoresSafeArea().allowsHitTesting(false)
                VStack(spacing: 0) {
                    // 段階20(F-B-18):主役は 写真。上は 日付と「待った」1行(大きな 数字は 写真の 下の 小さな 字へ)
                    VStack(spacing: 10) {
                        Text("きのう・\(Self.dateLabel)・\(time)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        if let captured { WaitedBadgeV171(captured: captured) }
                        if showsRandomHint {
                            Text(LTCopy.revealRandomFirst).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).padding(.horizontal, 24)
                        }
                    }.padding(.top, max(56, proxy.safeAreaInsets.top + 24))
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerH = $0 }
                    cheki(width: chekiWidth(proxy.size))
                        .padding(.top, 22)
                        .opacity(flying == nil ? 1 : 0)
                        .offset(y: flying == true ? -proxy.size.height : (flying == false ? 160 : 0))
                        .animation(.easeIn(duration: 0.62), value: flying)
                    VStack(spacing: 10) {
                        // 段階20(F-B-18):何枚目かは 写真の 下の 小さな 字(読み上げは「2枚中1枚」)
                        Text(Self.ordinalText(ordinal: ordinal, count: count)).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).monospacedDigit()
                            .accessibilityLabel(HomeV134Rules.spokenProgress(max(1, ordinal) - 1, of: max(1, count)))
                        Text(opened ? " " : "長押しで、あたためる").font(LTFont.ui(13.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
                            .opacity(warming ? 0.35 : 1).animation(.easeOut(duration: 0.3), value: warming)
                    }.padding(.top, 14)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hintH = $0 }
                    Spacer(minLength: 0)
                    bottom.padding(.horizontal, 16).padding(.bottom, max(proxy.safeAreaInsets.bottom, 12) + 6)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomH = $0 }
                        .opacity(opened ? 1 : 0).offset(y: opened ? 0 : 30)
                        .allowsHitTesting(opened && flying == nil && !finished)
                }
            }
            .offset(y: max(0, dragY))
            .gesture(DragGesture(minimumDistance: 14).onChanged { if !warming && $0.translation.height > 0 { dragY = $0.translation.height } }
                .onEnded { v in if v.translation.height > 140 { finish(.later) } else { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dragY = 0 } } })
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onAppear(perform: begin)
        .onDisappear { task?.cancel(); settleTask?.cancel(); haptics.stop(); LTHaptics.endHold() }
        .accessibilityAction(.escape) { finish(.later) }
    }

    /// F-B-07:チェキの 幅。ふだんは 300(はば − 56 まで)。高さが 足りない 時(友だち 0人の 招待が 入る ・ 390pt の 画面)は、
    /// 上 ・ ヒント ・ 下の 段を はかった のこりに 入る 幅まで 小さく する(チェキの 高さ = (幅 − 28) × 4/3 + 62)
    private func chekiWidth(_ size: CGSize) -> CGFloat {
        let header = headerH > 0 ? headerH : 150
        let hint = hintH > 0 ? hintH : 56
        let bottomPart = bottomH > 0 ? bottomH : (noFriends ? 300 : 220)
        let room = size.height - header - 22 - hint - bottomPart
        return Self.chekiWidth(room: room, screenWidth: size.width)
    }

    /// のこりの 高さ room に 入る チェキの 幅(最大 300 ・ 画面の はば − 56 ・ 最小 160)
    static func chekiWidth(room: CGFloat, screenWidth: CGFloat) -> CGFloat {
        let byHeight = (room - 62) * 3 / 4 + 28
        return max(160, min(300, screenWidth - 56, byHeight))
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
            .overlay { if opened, let video { ShotVideoView(source: video).transition(.opacity) } }
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 60, maximumDistance: 400, perform: {}, onPressingChanged: { pressing in setWarming(pressing) })
            .accessibilityLabel(opened ? "きのうの写真" : "きのうの写真。" + LTCopy.a11yPhotoLocked)
            .accessibilityAction(named: "あたためる") { setWarming(true) }
            HStack {
                if let tag, !tag.isEmpty { Text("#\(tag)").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(Color(hex6: 0x2A2A2E)).lineLimit(1) }
                Spacer(minLength: 8)
                DateStamp(text: Self.stamp, size: 13).opacity(opened ? 1 : 0.35)
            }.frame(width: photoW, height: 46)
        }
        .padding(.top, 14).padding(.horizontal, 14).padding(.bottom, 2)
        // あたためている 間:紙が ほんの 少し あたたかい 色に
        .background { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(warming ? Color(red: 0.973, green: 0.933, blue: 0.882) : LTColor.chekiFrame).shadow(color: .black.opacity(0.6), radius: 24, y: 14) }
        .shadow(color: Color(red: 1, green: 0.63, blue: 0.31).opacity(warming ? 0.16 : 0), radius: 30, y: 18)
        .scaleEffect(warming ? 0.985 : 1)
        .animation(LTMotion.spring, value: warming)
    }

    private var bottom: some View {
        VStack(spacing: 12) {
            Text(count - ordinal > 0 ? LTCopy.s54RevealRest(n: "\(count - ordinal)") : LTCopy.s54RevealAllDone).font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)      // 段階54:言いきりの 形
            HStack(spacing: 10) {
                Button { publish(true) } label: {
                    Text("のせる").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 56)
                        .background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
                        .shadow(color: LTColor.lime.opacity(0.4), radius: 12, y: 7)
                }.buttonStyle(HVPress(scale: 0.97))
                Button { publish(false) } label: {
                    Text("自分だけ").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white).frame(width: 130, height: 56)
                        .background(LTColor.surface3, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
                }.buttonStyle(HVPress(scale: 0.97))
            }
            if noFriends {
                // F-B-07:Home の フィードは その 日の 分 だけ なので、文は 見られる 期間に 合わせる
                Text(LTCopy.revealNoFriendsLine).font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                Button { LTHaptics.play(.tap); NotificationCenter.default.post(name: .openInviteCardV171, object: nil) } label: {
                    Text(LTCopy.revealNoFriendsInvite).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(minHeight: 48)
                        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
                }.buttonStyle(HVPress(scale: 0.97))
            } else {
                Text("のせると、\(LTCopy.wordFriend)のHomeに出ます").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
            }
            // 段階7(F-Z-06):消える 決まりは ここで 1回 はっきり 書く(ふだんの 画面は「撮るとひらく・24:00まで」)
            Text(LTCopy.revealPostRule).font(LTFont.ui(12)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
            // v143:この 写真を 消す(確認は 1回だけ・警告の 振動)
            Button { LTHaptics.play(.tap); confirmDelete = true } label: {
                Text("この写真を消す").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.danger).frame(minWidth: 160, minHeight: 44)
            }.buttonStyle(PressShrinkStyle())
        }
        .confirmationDialog("この写真を消しますか?", isPresented: $confirmDelete, titleVisibility: .visible) {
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

    private func begin() {
        if Self.showsRandomHint(seen: randomHintSeen, playsReveal: playsReveal, count: count) { showsRandomHint = true; randomHintSeen = true }
        latentImage = Self.latent(of: image)
        guard playsReveal else { opened = true; frozen = true; return }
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
        let r = on ? RevealTiming.warmRate : 1
        clock.setRate(r)
        haptics.setRate(Float(r) * (reduceMotion ? RevealHapticsV145.reducedRate : 1))
        if on { LTHaptics.beginHold() } else { LTHaptics.endHold() }
        scheduleDone()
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
        warming = false; clock.setRate(1); haptics.setRate(1); LTHaptics.endHold()
        LTHaptics.play(.opened)                                   // ひらいた:トトトン
        withAnimation(.easeOut(duration: 0.4)) { opened = true }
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
        finished = true; task?.cancel(); settleTask?.cancel(); haptics.stop(); LTHaptics.endHold()
        onFinish(o)
    }
}
