// DevelopingView.swift — Lattag v145
// 現像中の画面（Home の「今日のフィルム」から）。正解：lattag_v145.html の「現像中」・スクショ 49〜49e
// ・プリントは「気配」（LatentGrid）だけを InstaxDevelop.metal で濃くする。9:00 まで形は出ない
// ・濃くなるのは1時間に1段。開くたびに「ここまでの夜」を 1.4 秒で早送り（プリントとウェッジが一緒に）
// ・かたむきでプリントが少し傾き、ツヤの帯が動く（CoreMotion）。視差効果を減らす・低電力モードでは止める
// ・トークンは design/v143 の LattagTheme（LTColor / LTFont）

import SwiftUI
import CoreMotion
import Observation

struct DevelopingShot: Identifiable, Equatable {
    let id: String            // 写真の recordName（気配もこの ID で保存）
    let shotAt: Date
    let opensAt: Date         // 次の日の 9:00（今の作りの「ひらく時刻」をそのまま使う）
    let tags: [String]
    let place: String?
    let stamp: String         // '26 11 26
    let latent: LatentGrid?   // 端末に 写真が なく 気配が 作れない 時は nil(膜の 色だけ)
    /// S118M:その日の First Take(気配は 出さない ・ 紙に First Take の 札)
    var firstTake = false
}

struct DevelopingView: View {
    let shots: [DevelopingShot]          // 今日撮った写真。夜（0:00〜9:00）は、きのうの写真
    let remaining: Int                   // のこりの枚数（空いたページに「撮る」）
    var onShoot: () -> Void = {}
    var onClose: (() -> Void)? = nil
    var handle: String = ""             // v152 / F-C-07:予告カードに 小さく 出す @ID(行き先は ストーリー用の 招待リンク。lattag.app/@ID という ページは ない)
    var nowOverride: Date? = nil          // デバッグ・テスト用(いつもは 時計)

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var page: Int? = 0
    @State private var replay: Double = 0             // 0→1：開くたびの早送り
    @State private var tilt = TiltModel()
    @State private var showTeaser = false              // v152:予告(フィルムが 1枚 以上の 時だけ)
    @State private var notYet = false                 // 「まだ見られません」
    @State private var nudges: [Int: Int] = [:]         // F-Z-15:さわった プリントだけ 4pt 浮いて 戻る(ページごと)
    @State private var pullY: CGFloat = 0              // F-C-03:下に 引いて 閉じる(指に ついて くる 量)
    @State private var screenH: CGFloat = 844          // F-C-03:画面の 高さ(下の 字の あき に 使う)

    var body: some View {
        LTEveryMinute { minute in                                // 段階68:TimelineView を 使わない(iOS 27.3 の 起動 フリーズ)
            let now = nowOverride ?? minute
            let current = shots.indices.contains(page ?? 0) ? shots[page ?? 0] : nil
            // F-C-03:空いた ページでも 下の 行は 同じ 高さを とる(写真の 列の 高さを ページで かえない)
            let layoutShot = current ?? shots.last
            let compact = DevelopingLayoutV145.isCompact(screenHeight: screenH)
            // s105:見出し → プリント(のこった 高さの まんなか)→ 下の 1行。カウントダウンと ボタンは 下に 固定(下に 何も ない 黒を 作らない)
            VStack(spacing: 0) {
                header(compact: compact)
                Spacer(minLength: 0)
                GeometryReader { g in pager(now: now, rowHeight: g.size.height) }
                    .frame(minHeight: DevelopingLayoutV145.minRowHeight, maxHeight: DevelopingLayoutV145.rowHeight)     // いちばん 小さい プリントは かならず 入る
                    .layoutPriority(1)
                    .overlay {
                        if notYet {
                            Text(LTCopy.notYetDevelop).font(LTFont.ui(13)).padding(.horizontal, 14).frame(height: 34)
                                .foregroundStyle(.white).ltGlass(in: Capsule()).transition(.opacity.combined(with: .offset(y: 8)))
                        }
                    }
                info(current: current, layoutShot: layoutShot, now: now)
                    .padding(.top, compact ? 4 : 8)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { dock(current: current, layoutShot: layoutShot, now: now, compact: compact) }
        }
        .background(LTColor.bg.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { screenH = $0 }
        .offset(y: pullY)
        .simultaneousGesture(pullToClose)
        .accessibilityAction(.escape) { close() }
        .onAppear { startReplay(); tilt.start(enabled: !reduceMotion); Task { try? await Task.sleep(for: .seconds(0.28)); LTHaptics.play(.developingPeek) } }
        #if DEBUG
        // DEBUG:`-debugDevelopingPage N` で N ページ目を 撮る(空いた ページ = 撮った 枚数。列の 高さが ページで かわらない ことを 見る)
        .onAppear {
            guard UserDefaults.standard.object(forKey: "debugDevelopingPage") != nil else { return }
            let n = UserDefaults.standard.integer(forKey: "debugDevelopingPage")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { withAnimation { page = n } }
        }
        #endif
        .onDisappear { tilt.stop() }
        .onChange(of: page) { startReplay(); LTHaptics.play(.select) }
        .onChange(of: scenePhase) { _, p in
            if p == .active { LTMinuteClock.shared.refresh(); tilt.start(enabled: !reduceMotion) } else { tilt.stop() }      // 裏に 行ったら 止める ・ もどったら 時計を すぐ 読みなおす(段階95:濃さも)
        }
        .fullScreenCover(isPresented: $showTeaser) {
            if !shots.isEmpty {
                TeaserScreenV152(shot: shots.indices.contains(page ?? 0) ? shots[page ?? 0] : shots[0], handle: handle, onClose: { showTeaser = false })
            }
        }
        .background(Color.black.ignoresSafeArea()).environment(\.colorScheme, .dark).preferredColorScheme(.dark)
    }

    /// 見出し(DEVELOPING + 1行)。プリントの 列に おされて 縮まない ・ 下に 8 の 倍数の あき
    private func header(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            DisplayTitle(text: "Developing")             // S116E:Apple の Large Title(細長い 書体 ・ 銀の グラデを やめた)
            Text(shots.first.map { _ in LTCopy.filmSubShot } ?? LTCopy.s54DevelopingEmpty)      // 段階54:9:00 に なっても 撮らないと ひらかない
                .ltFont(13.5).foregroundStyle(LTColor.ink2)                // 段階26:下の 上限(xxLarge)を 読む
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)                  // 大きな 字の 設定でも 写真の 列を つぶさない(見出しと 1行)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22)
        .padding(.bottom, compact ? 8 : 16)
        .layoutPriority(2)
    }

    /// プリントの 下の 行。撮った ページ = 時刻 ・ ウェッジ ・ 9:12 → あしたの9:00 / 空いた ページ = ひらく 決まりの 1行。高さは どちらも 同じ
    private func info(current: DevelopingShot?, layoutShot: DevelopingShot?, now: Date) -> some View {
        ZStack(alignment: .top) {
            if let s = layoutShot {
                let step = DevelopStep(shotAt: s.shotAt, opensAt: s.opensAt, now: now)
                VStack(spacing: 0) {
                    Text(s.firstTake ? Self.firstTakeLine(s) : Self.shotLine(s))      // 段階54:H:mm ・ 区切りは「・」。段階56:場所が ない 時は「・場所なし」ごと 出さない。S118M:First Take は 札
                        .font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 22)
                    StepWedge(step: step, latent: s.latent, progress: replay)
                        .padding(.horizontal, 34).padding(.top, 12)
                    HStack {
                        Text(LTCopy.clock(s.shotAt))
                        Spacer()
                        Text(LTCopy.s54DevelopingEnd)
                    }
                    .font(LTFont.stamp(12)).foregroundStyle(LTColor.ink2).padding(.horizontal, 34).padding(.top, 8)      // 段階56:12pt 以上
                }
                .opacity(current == nil ? 0 : 1).accessibilityHidden(current == nil)
            }
            // いつ ひらくか(昼)/ いつ 撮れるか(夜)
            LTEmptyLine(text: DailyWindow.isNight(now) && remaining == 0 ? LTCopy.filmSubNight : LTCopy.s54RuleOpen)
                .padding(.horizontal, 34)
                .frame(maxWidth: .infinity, minHeight: DevelopingLayoutV145.infoHeight)
                .opacity(current == nil ? 1 : 0).accessibilityHidden(current != nil)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(minHeight: DevelopingLayoutV145.infoHeight, alignment: .top)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: current == nil)
    }

    /// 下の 台:カウントダウン + ボタン(主 = ライムの「撮る」1つ ・ 2番目 = 予告する)。safeArea の 内側に 置く
    private func dock(current: DevelopingShot?, layoutShot: DevelopingShot?, now: Date, compact: Bool) -> some View {
        // 撮った ページ = ひらくまで / 空いた ページ = 今日 撮れるのは あと(夜 = 9:00まで)
        let empty = HomeV134Rules.filmStatus(shots: 0, now: now)
        let showsShot = current != nil
        return VStack(spacing: compact ? 12 : 16) {
            if showsShot, let s = layoutShot {
                countdown(to: s.opensAt, now: now, compact: compact)
            } else {
                countdown(lead: empty.lead, to: empty.target, now: now, compact: compact)
            }
            if remaining > 0 || !shots.isEmpty {
                HStack(spacing: 12) {
                    if !shots.isEmpty { teaserButton.frame(maxWidth: remaining > 0 ? DevelopingLayoutV145.teaserWidth : .infinity) }
                    if remaining > 0 {
                        PrimaryButton(title: LTCopy.filmEmptyShoot, systemImage: "camera.fill", size: .hero, action: onShoot)
                            .accessibilityIdentifier("developing.shoot")
                    }
                }
            }
        }
        .padding(.horizontal, 22).padding(.top, compact ? 8 : 16)
        .padding(.bottom, DevelopingLayoutV145.bottomPadding(screenHeight: screenH))
    }

    /// 閉じる。振動は 押した ボタン(LTCircleButton の tap)だけ(引いて 閉じる ・ VoiceOver の エスケープは 鳴らさない)
    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    /// 段階56:プリントの 下の 1行「9:12に撮った・目黒区」。場所が ない 時は「9:12に撮った」だけ
    static func shotLine(time: String, place: String?) -> String {
        let p = place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return LTCopy.s54ShotAt(time: time) + (p.isEmpty ? "" : LTCopy.s54Sep + p)
    }
    private static func shotLine(_ s: DevelopingShot) -> String { shotLine(time: LTCopy.clock(s.shotAt), place: s.place) }
    /// S118M:「7:42のFirst Take・目黒区」
    static func firstTakeLine(_ s: DevelopingShot) -> String {
        let p = s.place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return FirstTakeRulesS118.label(takenAt: s.shotAt) + (p.isEmpty ? "" : LTCopy.s54Sep + p)
    }

    /// F-C-03:下に 引いて 閉じる(全画面の カバーは iOS の 引いて 閉じる が ない)。縦に 引いた 時だけ(写真の 列の 横送りと ぶつからない)
    private var pullToClose: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { v in
                guard DevelopingLayoutV145.isPullDown(dx: v.translation.width, dy: v.translation.height) else { return }
                pullY = max(0, v.translation.height) * 0.6
            }
            .onEnded { v in
                if DevelopingLayoutV145.closes(dx: v.translation.width, dy: v.translation.height, predictedDY: v.predictedEndTranslation.height) {
                    close()
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { pullY = 0 }
                }
            }
    }

    // MARK: 上のバー（ガラスはここだけ）
    private var topBar: some View {
        HStack {
            LTCircleButton(systemImage: "chevron.down", label: LTCopy.actionClose, style: .glass) { close() }     // 段階56:丸い ボタンは 1つの 部品
            Spacer()
            Text("今日のフィルム").font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink)
            Spacer()
            // s105:フィルムの 残り = 小さな コマ 3つ(撮った コマ = 紙 ・ 見て いる コマ = 濃く)。題を まんなかに 保つ 幅 44
            FilmCounterV145(shot: min(shots.count, 3), current: page ?? 0).frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 16).frame(height: 56)
    }

    /// 段階95:「予告する」。s105:下の 台の 2番目(ふちの カプセル ・ ライムに しない ・ 主ボタンと 同じ 高さ)
    private var teaserButton: some View {
        PostQuietButtonS96(title: String(localized: "予告する"), systemImage: "square.and.arrow.up", look: .capsule) {
            LTHaptics.play(.sheet); showTeaser = true                         // シートを 出す ボタンは sheet
        }
        .accessibilityHint("まだ見られない1枚を、ストーリーで予告します")
        .accessibilityIdentifier("developing.teaser")
    }

    // MARK: プリントのページ送り（となりは小さく・暗く）
    /// F-C-03:列の 高さ(392 まで)に 合わせて プリントの 幅を きめる(大きい 画面は 今の 264 のまま)
    private func pager(now: Date, rowHeight: CGFloat) -> some View {
        let w = DevelopingLayoutV145.printWidth(rowHeight: rowHeight)
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(shots.enumerated()), id: \.element.id) { i, s in
                    // 段階95:濃さ = 9:00 まで の 進み(分の 時計)。開いた 時の 早送りも 不透明度 だけ
                    let level = DevelopProgressV175.opacity(progress: DevelopProgressV175.progress(shotAt: s.shotAt, opensAt: s.opensAt, now: now))
                    DevelopingPrint(shot: s, opacity: level * (i == (page ?? 0) ? replay : 1), tilt: tilt, width: w)
                        .notYetLift(trigger: nudges[i, default: 0])
                        .onTapGesture { tapNotYet(i) }
                        .containerRelativeFrame(.horizontal)
                        .frame(maxHeight: .infinity)
                        .id(i)
                        .scrollTransition { c, phase in c.scaleEffect(phase.isIdentity ? 1 : 0.92).opacity(phase.isIdentity ? 1 : 0.5) }
                }
                // 空いた ページ:撮って いない 白い チェキ 1枚(0枚の 日も 同じ。夜は 押せない)
                if remaining > 0 || shots.isEmpty {
                    EmptyPrintV145(remaining: remaining, stamp: HomeV134Rules.stamp(now), tilt: tilt, width: w, onShoot: onShoot)
                        .containerRelativeFrame(.horizontal).frame(maxHeight: .infinity).id(shots.count)
                        .scrollTransition { c, phase in c.scaleEffect(phase.isIdentity ? 1 : 0.92).opacity(phase.isIdentity ? 1 : 0.5) }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
    }

    // MARK: カウントダウン(段階7 F-B-04:バー ・ シートと 同じ 部品。ふだんは「7時間5分」、1時間を 切ったら「59:12」。数字の 上に 何までか)
    private func countdown(lead: String = LTCopy.filmLeadShot, to opens: Date, now: Date, compact: Bool) -> some View {
        // S116E:時計(Apple の タイマー)と 同じ 細い SF の 大きな 数字 ・ 白 1色(グラデを やめた)
        FilmCountdownBlockV170(lead: lead, target: opens, font: LTFont.fixed(compact ? 40 : 48, weight: .light),
                               style: LTColor.ink, unitFont: LTFont.ui(compact ? 15 : 17, weight: .regular))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)                  // F-C-03:大きな 字でも 写真の 列を つぶさない
        .accessibilityElement(children: .combine)
    }

    private func startReplay() {
        replay = 0
        withAnimation(reduceMotion ? nil : .easeOut(duration: 1.4).delay(0.26)) { replay = 1 }
    }
    private func tapNotYet(_ i: Int) {
        // F-Z-15:叱らない。knock ・ プリントが 4pt 浮いて 戻る ・ ひらく 条件の 1行(「9:00にひらく」)
        NotYetV171.touch(condition: LTCopy.notYetDevelop); nudges[i, default: 0] += 1
        withAnimation(.snappy) { notYet = true }
        Task { try? await Task.sleep(for: .seconds(1.3)); withAnimation(.snappy) { notYet = false } }
    }
}

// MARK: - プリント（チェキの枠＋気配＋粒子＋ツヤ）

struct DevelopingPrint: View {
    let shot: DevelopingShot
    /// 段階95:像の 不透明度(0〜0.85)。膜の 上に 重ねる ぼやけた 絵は 1回 だけ 作る(ぼかしの 半径 ・ シェーダーは 毎コマ 変えない)
    let opacity: Double
    let tilt: TiltModel
    /// F-C-03:プリントの 幅(列の 高さから。ふつうは 264)
    var width: CGFloat = DevelopingLayoutV145.fullPrintWidth
    @State private var latent: Image?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Develop.veilColor
                if let latent { latent.resizable().interpolation(.high).opacity(opacity) }
                FilmGrain(opacity: 0.5)                                   // 粒子は別の層
                Gloss(x: tilt.x, y: tilt.y)                               // ツヤの帯（かたむきで動く）
                if shot.firstTake { FirstTakeLatentMarkS118() }          // S118M:見ずに 撮った 1枚(9:00 まで 何も 見えない)
            }
            .aspectRatio(3 / 4, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            HStack(alignment: .bottom) {
                Text(shot.tags.isEmpty ? String(localized: "タグなし") : shot.tags.map { "#" + $0 }.joined(separator: " "))
                    .font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.paperInk).lineLimit(1)
                Spacer(minLength: 8)
                DateStamp(text: shot.stamp, size: 12, onPaper: true)          // 段階56:紙の 上は オレンジに しない
            }
            .padding(.horizontal, 2).frame(height: 32, alignment: .bottom)
        }
        .padding(10)
        .frame(width: width)
        .background { RoundedRectangle(cornerRadius: 6).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.4), radius: 24, y: 12) }   // S117G:影は やわらかく
        // S116A:写真は 傾けない(端末の 傾きで 動くのは つやの 帯 だけ)
        .task(id: shot.id) {
            if let cg = shot.latent?.developedImage() { latent = Image(decorative: cg, scale: 1) }
        }
        .accessibilityElement()
        .accessibilityLabel(shot.firstTake ? LTCopy.s118FtLatentA11y(time: LTCopy.clock(shot.shotAt)) : LTCopy.s54DevelopingA11y(time: LTCopy.clock(shot.shotAt)))
        .accessibilityAddTraits(.isButton)
    }
}

/// S118M:First Take の プリントの 上の 札(まんなか ・ まっすぐ)。写真の 気配の かわりに「First Take」と 1行
struct FirstTakeLatentMarkS118: View {
    var body: some View {
        VStack(spacing: 6) {
            Text(LTCopy.s118FtFinderLabel).ltText(.title).foregroundStyle(.white.opacity(0.9))
            Text(LTCopy.s118FtLatentLine).ltText(.caption).foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .lineLimit(2).minimumScaleFactor(0.8)
        .padding(.horizontal, 14)
        .accessibilityHidden(true)
        .accessibilityIdentifier("developing.firstTake")
    }
}

/// ツヤの帯（うすい白・スクリーン合成）。かたむきで位置が動く
struct Gloss: View {
    var x: Double, y: Double
    var body: some View {
        GeometryReader { g in
            LinearGradient(stops: [.init(color: .clear, location: 0.34), .init(color: .white.opacity(0.07), location: 0.44),
                                   .init(color: .white.opacity(0.13), location: 0.49), .init(color: .white.opacity(0.04), location: 0.56),
                                   .init(color: .clear, location: 0.66)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: g.size.width * 2.2, height: g.size.height * 2.2)
                .offset(x: -g.size.width * 0.6 + x * g.size.width * 0.22, y: -g.size.height * 0.6 + y * g.size.height * 0.15)
                .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }
}

/// フィルムの粒（Assets の FilmGrain：180×180 のノイズ。モックの --grain と同じ）
struct FilmGrain: View {
    var opacity: Double
    var body: some View {
        Image("FilmGrain").resizable(resizingMode: .tile).blendMode(.multiply).opacity(opacity).allowsHitTesting(false)
    }
}

// MARK: - ステップウェッジ（1マス＝1時間）

struct StepWedge: View, Animatable {
    let step: DevelopStep
    let latent: LatentGrid?
    var progress: Double                                // 早送り 0→1（埋まったマスが1つずつ出る）
    var animatableData: Double { get { progress } set { progress = newValue } }

    var body: some View {
        let shown = Int((Double(step.done) * progress).rounded())
        HStack(spacing: 2) {
            ForEach(0..<step.total, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i < shown ? (latent?.wedgeColor(step: i, of: step.total) ?? Develop.veilColor) : .clear)
                    .overlay { if i >= shown { RoundedRectangle(cornerRadius: 2).strokeBorder(.white.opacity(0.14), lineWidth: 1) } }
                    .overlay(alignment: .bottom) {
                        if i == step.done - 1 && i < shown { Circle().fill(.white).frame(width: 4, height: 4).offset(y: 7) }
                    }
            }
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel(LTCopy.a11yStep(total: "\(step.total)", n: "\(step.done)"))      // 段階54:「現像」を 言わない
    }
}

// MARK: - かたむき（CoreMotion）

@Observable final class TiltModel {
    var x: Double = 0          // −1〜1
    var y: Double = 0
    private let motion = CMMotionManager()
    private var reference: CMAttitude?

    func start(enabled: Bool) {
        guard enabled, motion.isDeviceMotionAvailable, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        motion.deviceMotionUpdateInterval = 1 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            if self.reference == nil { self.reference = m.attitude.copy() as? CMAttitude }   // 開いた時の持ち方を 0 に
            if let r = self.reference { m.attitude.multiply(byInverseOf: r) }
            // 少ししか 動いて いない 時は 更新しない(画面を 無駄に 描きなおさない)
            let nx = max(-1, min(1, m.attitude.roll / 0.35)), ny = max(-1, min(1, m.attitude.pitch / 0.35))
            if abs(nx - self.x) > 0.01 { self.x = nx }
            if abs(ny - self.y) > 0.01 { self.y = ny }
        }
    }
    func stop() { motion.stopDeviceMotionUpdates(); reference = nil; x = 0; y = 0 }
}

// MARK: - 空いたページ(s105:撮って いない 白い チェキ 1枚)

/// 撮った プリントと 同じ 紙 ・ 同じ 大きさ。窓は まだ 何も 写って いない 暗い 面 + ツヤ。紙の 下に「のこりN枚」と 今日の 日付。
/// 少し 傾けて 置く(かたむけるのは 紙 だけ)。撮れる 時は 押すと 撮る(主ボタンは 下の ライム 1つ)。夜は 押せない
private struct EmptyPrintV145: View {
    let remaining: Int
    let stamp: String
    let tilt: TiltModel
    var width: CGFloat = DevelopingLayoutV145.fullPrintWidth
    var onShoot: () -> Void

    private var canShoot: Bool { remaining > 0 }

    var body: some View {
        Button(action: onShoot) { paper }
            .buttonStyle(.lt(.card))
            .disabled(!canShoot)
            .accessibilityLabel(canShoot ? LTCopy.filmEmptyShoot : LTCopy.filmSubNight)
            .accessibilityValue(canShoot ? String(localized: "残り\(remaining)枚") : "")
            .accessibilityIdentifier("developing.emptyPrint")
    }

    private var paper: some View {
        VStack(spacing: 0) {
            ZStack {
                LTColor.surface2
                Gloss(x: tilt.x, y: tilt.y)                               // ツヤの帯(かたむきで動く)
                if canShoot {
                    Image(systemName: "camera.fill").font(LTFont.fixed(22, weight: .bold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
                }
            }
            .aspectRatio(3 / 4, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            HStack(alignment: .bottom) {
                Text(canShoot ? String(localized: "残り\(remaining)枚") : "")      // 夜は 下の 1行(9:00から撮れる)だけ。同じ 字を 2回 出さない
                    .font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                DateStamp(text: stamp, size: 12, onPaper: true)          // 段階56:紙の 上は オレンジに しない
            }
            .padding(.horizontal, 2).frame(height: 32, alignment: .bottom)
        }
        .padding(10)
        .frame(width: width)
        .background { RoundedRectangle(cornerRadius: 6).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.4), radius: 24, y: 12) }   // S117G:影は やわらかく
        .contentShape(Rectangle())                                         // S116A:空いた チェキも まっすぐ
    }
}

// MARK: - フィルムの 残り(上の バーの 右 ・ 小さな コマ 3つ)

/// 撮った コマ = 紙の 色 ・ まだの コマ = ふちの 線。見て いる ページの コマは 濃く(ほかは 半分)。字を 出さない(読み上げは「3枚中1枚」)
struct FilmCounterV145: View {
    let shot: Int
    let current: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
                Group {
                    if i < shot { shape.fill(LTColor.paper) } else { shape.strokeBorder(LTColor.ink2, lineWidth: 1.2) }
                }
                .frame(width: 10, height: 13)
                .opacity(i == current ? 1 : 0.45)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(HomeV134Rules.spokenProgress(shot - 1, of: 3))      // 読み上げに「数字/数字」を 入れない(3枚中N枚)
    }
}

// MARK: - F-C-03 小さい 画面の ならべ方(テストできる 計算だけ)

enum DevelopingLayoutV145 {
    /// 写真の 列の 高さ(大きい 画面)
    static let rowHeight: CGFloat = 392
    /// プリントの 幅(大きい 画面)
    static let fullPrintWidth: CGFloat = 264
    /// 空いた ページの 高さ(幅 264 の 時)
    static let fullEmptyHeight: CGFloat = 383
    /// プリントの 写真 以外(まわりの 白 10 × 2 + 下の 字の 行 32)
    static let printChrome: CGFloat = 52
    /// 小さく しても これより 細く しない
    static let minPrintWidth: CGFloat = 160

    /// 列の 高さ h に 入る プリントの 幅。写真は 3:4、列の 上下に 9pt の あそび(392 − 383)
    static func printWidth(rowHeight h: CGFloat) -> CGFloat {
        let fit = (h - (rowHeight - fullEmptyHeight) - printChrome) * 3 / 4 + 20
        return max(minPrintWidth, min(fullPrintWidth, fit))
    }
    /// プリントの 高さ(幅 w の 時)
    static func printHeight(width w: CGFloat) -> CGFloat { (w - 20) * 4 / 3 + printChrome }
    /// 空いた ページの 高さ(プリントと 同じ 比)
    static func emptyHeight(width w: CGFloat) -> CGFloat { fullEmptyHeight * w / fullPrintWidth }
    /// 列の いちばん 低い 高さ(いちばん 小さい プリント + 上下の あそび)。これより 低く しない = プリントが 切れない
    static var minRowHeight: CGFloat { printHeight(width: minPrintWidth) + (rowHeight - fullEmptyHeight) }
    /// 下の「見られるまで」の 下の あき(ホームバーの ない 低い 画面は 小さく)
    /// s105:ボタンの 下の あき(ホームバーの ある 画面は safeArea の 上に 8 ・ ない 低い 画面は 16)
    static func bottomPadding(screenHeight h: CGFloat) -> CGFloat { h < 700 ? 16 : 8 }
    /// s105:低い 画面(SE)。見出し ・ カウントダウンを 1段 小さく、あきを 8 に
    static func isCompact(screenHeight h: CGFloat) -> Bool { h < 700 }
    /// s105:プリントの 下の 行の 高さ(撮った ページ = 時刻 ・ ウェッジ ・ 時刻 / 空いた ページ = 1行)。ページで 高さを かえない
    static let infoHeight: CGFloat = 76
    /// s105:「予告する」の 幅(となりの ライムの「撮る」が 主)
    static let teaserWidth: CGFloat = 136
    /// s105 → S116A:空いた チェキの かたむき。写真 ・ チェキは 傾けない(0°)
    static let emptyPrintTilt: Double = 0

    /// 下に 引いて いるか(縦が 横の 1.3倍 より 大きい ・ 下向き)
    static func isPullDown(dx: CGFloat, dy: CGFloat) -> Bool { dy > 0 && abs(dy) > abs(dx) * 1.3 }
    /// 指を はなした 時に 閉じるか(120pt 引いた か、はじいて 260pt 先まで 行く)
    static func closes(dx: CGFloat, dy: CGFloat, predictedDY: CGFloat) -> Bool {
        isPullDown(dx: dx, dy: dy) && (dy > 120 || predictedDY > 260)
    }
}
