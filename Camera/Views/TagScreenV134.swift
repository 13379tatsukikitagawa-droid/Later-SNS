import SwiftUI

// v143 Phase 3:#設定(撮る前)。見本 screens/40〜44。
// 開いたら キーボードが 出ている。左上 ×、右上に ガラスの かたまり「♪ 曲 | 📍 場所」。
// 日付 + フィルム + のこり、大きい お題、#を 書く 欄(えらんだ タグは 白い チップ・3つまで)、流れる 候補 3段。
// 段階49:白黒(見本 userfb/12)。撮る ボタンは 書く 箱の 右下(つけずに撮る → タグで［Shoot］)。ルール(TagRules / TagWords / TagDraft / MusicDraft)は 今までの まま。
// 段階42:日付 ・ お題 ・ 書く欄 ・ 候補を 下に よせて［Shoot］の すぐ 上に(間の 大きな 空きを なくす)。候補の 段数は 見積もりで なく
// 実際の 高さで 決める。［Shoot］は 光らない(段 + しずむ)。キーボードの すぐ 上(6pt)。

struct TagScreenV134: View {
    let left: Int
    @Binding var tags: [String]
    @ObservedObject var placeProvider: CapturePlaceProvider
    var onClose: () -> Void = {}
    /// 「撮る」(true:タグあり / false:タグなし)
    var onStart: (_ withTags: Bool) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var input = ""
    @State private var focused = false          // v147 S1:書く欄は UITextField(IMESafeTagField)。外から 開く/閉じる を 切りかえる
    @State private var rows: [[String]] = []
    @State private var phases: [Double] = [Double.random(in: 0..<1), Double.random(in: 0..<1), Double.random(in: 0..<1)]
    @State private var shakeCounts: [String: Int] = [:]
    @State private var fieldShake = 0
    @State private var message: String?
    @State private var music: MusicPick?          // 段階42:読みこみは onAppear で 1回(@State の 初期値に 書くと 親が 描きなおす たびに 読む)
    @State private var musicLoaded = false
    /// 段階42:日付 ・ お題 ・ 書く欄 の かたまりの 実際の 高さ(候補の 段数を 決める)
    @State private var headerHeight: CGFloat = 0
    /// 段階47:公開垢 だけ「友だちだけ」(初期 = オフ = 公開。撮ったら 空に もどる)
    @State private var friendsOnly = AudienceDraftS47.load()
    @State private var myVisibility = MyVisibilityS47.shared
    @State private var showsMusic = false
    @State private var showsPlace = false
    @State private var closing = false
    /// v144 F1-1:キーボードの 上の ふち(画面の 座標)。親が 画面の 下を 無視して いる(キーボードが よけられない)時だけ 自分で 持ち上げる
    @State private var kbTop: CGFloat?
    private static let space = "tagScreenV134"
    /// DEBUG:`-debugTagWrap YES` で 流さない 時(VoiceOver ・ 視差効果を減らす)の 折り返しを 見る
    private static var debugWrap: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "debugTagWrap")
        #else
        false
        #endif
    }

    private var trimmed: String { TagRules.clean(input) }
    private var isFull: Bool { tags.count >= TagRules.maxCount }
    private var canShoot: Bool { left > 0 }
    private var place: String? { placeProvider.placeName }

    var body: some View {
        GeometryReader { proxy in
            // F-C-06:キーボードの 高さは この 画面の 下の ふち(+ 下の 安全域)と キーボードの 上の ふちの 差(UIScreen は 使わない)。
            // 親が キーボードを よけて くれる 時は 差が 安全域 以下 → 自分では よけない
            let windowBottom = proxy.frame(in: .global).maxY + proxy.safeAreaInsets.bottom
            let kbHeight: CGFloat = kbTop.map { max(0, windowBottom - $0) } ?? 0
            // 段階42:中身は もう 下の 安全域(ホームバー)の 上に いる → 持ち上げるのは その 差 だけ(前は 安全域の ぶん［撮る］が 浮いて いた)
            let lift: CGFloat = proxy.safeAreaInsets.bottom + 2 < kbHeight ? kbHeight - proxy.safeAreaInsets.bottom : 0
            screen
                .padding(.bottom, lift)
                .animation(.easeOut(duration: 0.22), value: lift)
        }
        .background(LTColor.bg.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
            kbTop = end.minY
        }
    }

    private var screen: some View {
        ZStack(alignment: .top) {
            // v144 F1-1:高さが 足りない 時は 流れる 候補を 下の 段から 減らす(3段 → 2段 → 1段)。「撮る」は 隠さない
            // 注意:ここを ViewThatFits(中身が ちがう 4つの 画面から えらぶ 形)に しない。キーボードの 高さが かわる たびに 別の 画面が えらばれ、
            // 書く 欄(UITextField)が つくりなおされて、日本語の 変換中の 字が きえる・キーボードが 閉じる。
            // 高さから 流れる 候補の 段数だけを 決め、同じ 画面の まま 段だけ 減らす(欄は つくりなおされない)
            GeometryReader { g in
                let plan = TagLayoutRules.plan(forHeight: g.size.height, hasTags: !tags.isEmpty)
                mainColumn(plan, rows: TagLayoutRules.fitRows(height: g.size.height, header: headerHeight, fallback: plan.rows))
                    .frame(width: g.size.width, height: g.size.height)
            }
            .coordinateSpace(name: Self.space)
            .padding(.bottom, focused ? TagLayoutRules.keyboardGap : 10)
            if let message {
                Text(message).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38)
                    .lgGlass(radius: 19).padding(.top, 70).transition(.opacity)
            }
        }
        .sheet(isPresented: $showsMusic) {
            MusicSheet(current: music) { pick in MusicDraft.save(pick); music = pick }
        }
        .sheet(isPresented: $showsPlace) {
            PlaceSheetV143(provider: placeProvider) { showsPlace = false }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)   // F-Z-19:場所の 一覧は 画面の 高さ
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if rows.isEmpty { rows = TagWords.threeRows() }
            if !musicLoaded { musicLoaded = true; music = MusicDraft.load() }
            MusicPlayback.shared.setVolume(0.9)
            placeProvider.request()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "debugNoFocus") { return }
            #endif
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { focused = true }
        }
    }

    /// 段階49(白黒 ・ 見本 userfb/12):上から ×と ♪ → お題 → 大きな 書く 箱(右下に 撮る)→ いま人気 + 追加 → 流れる 候補。
    /// 撮る ボタンは 箱の 中 なので、キーボードの 上に 別の ボタンは 置かない。候補の 段数は 実際の 高さで 決める(段階42)
    private func mainColumn(_ plan: TagLayoutRules.Plan, rows count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topRow(showsDate: plan.showsDate).padding(.horizontal, 16).padding(.top, 8)
            // F-C-06:せまい 時(SE + キーボード)は お題を 1行 ・ 箱を 1行(# ・ 欄 ・ 撮る)に、それでも 足りなければ 日付を かくして、候補を 1段は 出す
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: DailyQuestion.text(offset: questionOffset))
                    .font(LTFont.ui(32, weight: .heavy)).tracking(-0.8).foregroundStyle(LTColor.ink)
                    .lineLimit(plan.compactQuestion ? 1 : 2).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 22).padding(.top, 6).accessibilityAddTraits(.isHeader)
                    .onTapGesture { LTHaptics.play(.select); questionOffset += 1 }    // タップで 次の お題
                    .accessibilityHint("タップで次のお題")
                field(compact: plan.compactQuestion)
                    .padding(.horizontal, 16).padding(.top, TagLayoutRules.fieldGap)
                popularHead.padding(.leading, 22).padding(.trailing, 16).padding(.top, TagLayoutRules.popularTop)
            }
            .padding(.top, TagLayoutRules.minTopGap)
            .onGeometryChange(for: CGFloat.self) { $0.size.height - TagLayoutRules.minTopGap } action: { headerHeight = $0 }
            TagMarqueeStack(rows: rows, count: count, phases: phases, selected: tags, shakeCounts: shakeCounts,
                            flows: TagCandidateRules.flows(voiceOver: voiceOver, reduceMotion: reduceMotion || Self.debugWrap),
                            space: Self.space, onTap: { add($0) })
                .equatable()
                .containerRelativeFrame(.horizontal).clipped().padding(.top, TagLayoutRules.marqueeGap)
            Spacer(minLength: 0)
        }
    }

    @State private var questionOffset = 0
    /// 段階49:変換中の 字も ふくめて 欄が 空か(撮る ボタンの 字だけ に 使う)
    @State private var rawEmpty = true

    // MARK: 上

    private func topRow(showsDate: Bool) -> some View {
        HStack(spacing: 8) {
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(LTColor.ink)
                    .frame(width: 44, height: 44).background(LTColor.surface2, in: Circle())
                    .overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 1))
            }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("とじる")
            // 段階49:日付 ・ のこりは 見本に ない ので 上の 行に 小さく(入らなければ のこり だけ → 出さない)
            if showsDate {
                ViewThatFits(in: .horizontal) {
                    dateInfo(full: true)
                    dateInfo(full: false)
                    Color.clear.frame(width: 0, height: 0)
                }
                .frame(maxWidth: .infinity).layoutPriority(-1)
            } else {
                Spacer(minLength: 8)
            }
            if PublicRulesS47.showsFriendsOnlyChip(visibility: myVisibility.value) {
                // 段階47:× と 曲 | 場所 の 間(同じ 列 ・ 重ねない)。せまい 時は 鍵の 絵 だけ
                ViewThatFits(in: .horizontal) {
                    FriendsOnlyChipS47(isOn: $friendsOnly)
                    FriendsOnlyChipS47(isOn: $friendsOnly, iconOnly: true)
                }
            }
            // 右上:♪ 曲 | 📍 場所(段階49:白黒の まる。えらぶ 前は 絵 だけ ・ えらんだら 名前も)。シートを 出す ボタンは トンを 鳴らさない
            HStack(spacing: 0) {
                Button { LTHaptics.play(.sheet); focused = false; showsMusic = true } label: {
                    topItem(icon: "music.note", text: music.map { $0.shortTitle })
                }.accessibilityLabel(music.map { "曲。\($0.shortTitle)" } ?? "曲をつける")
                Rectangle().fill(LTColor.hairline2).frame(width: 1, height: 20)
                Button { LTHaptics.play(.sheet); focused = false; showsPlace = true } label: {
                    topItem(icon: "mappin", text: place)
                }.accessibilityLabel(place.map { "場所。\($0)" } ?? "場所をつける")
            }
            .buttonStyle(.plain)
            .background(LTColor.surface2, in: Capsule())
            .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
        }
    }

    private func topItem(icon: String, text: String?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(LTFont.fixed(15, weight: .bold)).foregroundStyle(text == nil ? LTColor.ink2 : LTColor.ink)
            if let text { Text(text).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).frame(maxWidth: 88) }
        }
        .padding(.horizontal, text == nil ? 0 : 14).frame(minWidth: 44).frame(height: 44)
        .contentShape(Rectangle())
    }

    /// 日付 ・ のこり(段階49:小さく ・ 灰色 ・ 上の 行の まんなか)
    private func dateInfo(full: Bool) -> some View {
        HStack(spacing: 6) {
            if full {
                Text(HomeV134Rules.dayLabel(Date())).tracking(0.5)
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        let used = i < FilmRoll.shotsPerDay - left
                        RoundedRectangle(cornerRadius: 2, style: .continuous).fill(used ? LTColor.ink : LTColor.surface4)
                            .frame(width: 7, height: 11)
                    }
                }.accessibilityHidden(true)
            }
            Text("のこり\(max(0, left))枚")
        }
        .font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).fixedSize()
        .accessibilityElement(children: .combine)
    }

    // MARK: #を 書く 箱(見本:黒い 角丸の 箱 ・ 上に 白い 光 ・ 大きな 灰色の # ・ 左下 0 / 3 ・ 右下に 撮る)

    /// compact(SE + キーボード)は 1行:# ・ 欄 ・ 撮る(0 / 3 は 出さない ・ えらんだ 札で わかる)
    private func field(compact: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(tags, id: \.self) { t in
                            Button { remove(t) } label: {
                                HStack(spacing: 6) {
                                    Text("#").foregroundStyle(LTColor.ink3); Text(t).foregroundStyle(LTColor.bg)   // 白い 札に 黒い 字(# は 飾りの字)
                                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(LTColor.ink3)
                                }
                                .font(LTFont.ui(15, weight: .heavy)).padding(.horizontal, 12).frame(height: 34)
                                .background(LTColor.ink, in: Capsule())
                                .modifier(SealShake(count: shakeCounts[t, default: 0]))
                                .frame(minHeight: 44).contentShape(Rectangle())                   // 押せる 範囲は 44pt
                            }.buttonStyle(.plain).accessibilityLabel("\(t)をはずす")
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)
            }
            // 見本:# は 箱の なかほど(光の 下)。タグの 札が ある 時と せまい 時は つめる
            if !compact && tags.isEmpty { Spacer(minLength: 0) }
            HStack(spacing: 8) {
                Text("#").font(LTFont.ui(compact ? 30 : 40, weight: .heavy)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)   // 飾りの字(見本の 灰色の #)
                IMESafeTagField(text: $input, focused: $focused, placeholder: isFull ? "3つまで" : "", fontSize: 24,
                                onRawEmpty: { empty in if rawEmpty != empty { rawEmpty = empty } }) { commitInput() }
                    .frame(height: 48)
                if compact { shootButton }
            }
            if !compact {
                Spacer(minLength: 6)
                HStack(alignment: .bottom, spacing: 8) {
                    counter.padding(.bottom, 12)
                    Spacer(minLength: 8)
                    shootButton
                }
            }
        }
        .padding(.leading, 20).padding(.trailing, 12).padding(.top, tags.isEmpty ? 12 : 10).padding(.bottom, compact ? 8 : 12)
        .frame(maxWidth: .infinity, minHeight: (compact ? 0 : TagLayoutRules.field) + (tags.isEmpty ? 0 : TagLayoutRules.chipsRow), alignment: .topLeading)
        .background {
            // 上の 白い 光(色は 足さない ・ 動かさない ・ 1回 描く だけ)。タグの 白い 札が 出たら 消す(札が 読める ように)
            shape.fill(LTColor.surface1)
                .overlay(
                    EllipticalGradient(colors: [LTColor.ink.opacity(0.8), LTColor.ink.opacity(0.18), .clear], center: .top, startRadiusFraction: 0, endRadiusFraction: 0.55)
                        .opacity(tags.isEmpty ? 1 : 0)
                )
                .clipShape(shape)
        }
        .overlay(shape.strokeBorder(focused ? LTColor.hairline2 : LTColor.hairline, lineWidth: 1))
        .contentShape(shape)
        .onTapGesture { if !isFull { focused = true } }
        .fixedSize(horizontal: false, vertical: true)
        .modifier(FieldShake(count: fieldShake))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: tags.isEmpty)
        .accessibilityElement(children: .contain)
    }

    private var counter: some View {
        Text("\(tags.count) / \(TagRules.maxCount)").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).monospacedDigit()
            .contentTransition(.numericText())
            .accessibilityLabel("\(tags.count)個。\(TagRules.maxCount)個まで")
    }

    /// いま人気 + 追加(見本:左に 灰色の 小見出し ・ 右に 灰色の まる。書いた ことばが ある 時だけ 白く)
    private var popularHead: some View {
        HStack {
            Text(LTCopy.tagPopular).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button { commitInput() } label: {
                Text("追加").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.bg)
                    .padding(.horizontal, 18).frame(height: 34)
                    .background(trimmed.isEmpty ? LTColor.ink2 : LTColor.ink, in: Capsule())
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressShrinkStyle())
            .disabled(trimmed.isEmpty)
            .accessibilityHint("書いたことばをタグにする")
        }
        .frame(height: TagLayoutRules.popularHead)
    }

    private var shootButton: some View {
        // 段階49:タグ(書きかけ も)が ない 時 = 灰色の「つけずに撮る」・ ある 時 = 白い［Shoot］(読み上げは「撮る」)。撮影と 同じ 振動は ボタンの 中
        let words = !tags.isEmpty || !trimmed.isEmpty || !rawEmpty
        return ShotButton(title: canShoot ? (words ? LTCopy.tagShoot : LTCopy.tagShootBare) : "今日は、ここまで",
                          bare: !words || !canShoot, dim: !canShoot, haptic: canShoot) { start() }
            .accessibilityLabel(canShoot ? (words ? LTCopy.tagShootA11y : LTCopy.tagShootBareA11y) : "今日は、ここまで")
            .accessibilityIdentifier("tag.shoot")
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: words)
    }

    // MARK: 動き

    private func add(_ word: String) {
        var next = tags
        switch TagRules.add(word, to: &next) {
        case .added:
            LTHaptics.play(.select)
            withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) { tags = next }
        case .alreadyThere:
            LTHaptics.play(.select); shakeCounts[word, default: 0] += 1          // 同じ タグは その シールが ゆれる だけ
        case .full: refuse(word)
        case .empty: break
        }
    }

    private func remove(_ word: String) {
        LTHaptics.play(.select)                                                    // シールを はがす:コツ
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeIn(duration: 0.22)) { tags.removeAll { $0 == word } }
    }

    private func refuse(_ word: String?) {
        LTHaptics.play(.warning)
        flash("タグは \(TagRules.maxCount)つまで")
        if let word { shakeCounts[word, default: 0] += 1 }
        fieldShake += 1                                                            // 欄が 横に ゆれる
    }

    private func commitInput() {
        let raw = input
        guard !TagRules.clean(raw).isEmpty else { if !raw.isEmpty { input = ""; rawEmpty = true }; return }
        var next = tags
        switch TagRules.add(raw, to: &next) {
        case .added:
            withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) { tags = next; input = ""; rawEmpty = true }
            LTHaptics.play(.select)
            DispatchQueue.main.async { focused = true }                                    // 続けて 打てる ように フォーカスを 残す
        case .alreadyThere:
            LTHaptics.play(.select); shakeCounts[TagRules.clean(raw), default: 0] += 1; input = ""; rawEmpty = true
        case .full: refuse(nil)
        case .empty: input = ""; rawEmpty = true
        }
    }

    private func flash(_ t: String) {
        message = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if message == t { message = nil } }
    }

    private func start() {
        guard canShoot else { NotYetV171.touch(); fieldShake += 1; flash("今日は、ここまで"); return }     // F-Z-15:撮りきった 日は 叱らない(knock)
        focused = false
        // 書きかけの まま「撮る」を 押したら、そのタグも つけて 撮る
        var next = tags
        if TagRules.add(input, to: &next) == .added { tags = next }
        input = ""; rawEmpty = true
        onStart(!tags.isEmpty)                                       // 振動は ShotButton(撮影と 同じ)
    }

    private func close() {
        guard !closing else { return }
        closing = true
        LTHaptics.play(.tap)
        guard focused else { onClose(); return }
        focused = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { onClose() }
    }
}

/// 高さから 流れる 候補の 段数(3 → 2 → 1。F-C-06:0段には しない)を 決める。数字は mainColumn の 中身の 高さの 見積もり(お題は 2行まで)。
/// 欄の 画面は かえず、候補の 段だけ 減らす(UITextField を つくりなおさない ため)
enum TagLayoutRules {
    static let top: CGFloat = 52          // 上の ボタンの 行(8 + 44)
    /// 段階49:日付 ・ のこりは 上の ボタンの 行の 中(高さを 使わない)
    static let dateRow: CGFloat = 0
    static let question: CGFloat = 6 + 80 // お題(2行ぶん)
    static let fieldGap: CGFloat = 14
    /// 段階49:大きな 書く 箱(見本 userfb/12。右下に 撮る)。せまい 時は 低く
    static let field: CGFloat = 148
    static let fieldCompact: CGFloat = 76      // 1行(# ・ 欄 ・ 撮る)
    static let chipsRow: CGFloat = 44 + 4     // えらんだ タグの 行が 出た とき 箱が のびる ぶん
    /// いま人気 + 追加 の 行(上の あき + 44)
    static let popularTop: CGFloat = 10
    static let popularHead: CGFloat = 44
    static let marqueeGap: CGFloat = 0
    static let marqueeRow: CGFloat = 52
    static let rowSpacing: CGFloat = 8
    static let margin: CGFloat = 8

    static let questionLine: CGFloat = 40 // お題を 1行に した 時に へる ぶん

    // 段階42:実際の 高さで 段数を 決める(見積もりの お題 2行ぶんで 1段 へらし、ボタンの 上に 大きな 空きが 出ていた)
    /// 上の ボタンの 行と かたまりの 間(いちばん せまい 時)
    static let minTopGap: CGFloat = 8
    /// 候補と キーボードの 間
    static let keyboardGap: CGFloat = 6
    /// キーボードが ない 時の 下の 息つぎ(これより のばさない)
    static let restGap: CGFloat = 32

    /// header = 日付 ・ お題 ・ 書く欄 の 実際の 高さ(まだ はかって いない 時は 0 → fallback)。1〜3段
    static func fitRows(height: CGFloat, header: CGFloat, fallback: Int) -> Int {
        guard header > 0 else { return fallback }
        let room = height - top - minTopGap - header - marqueeGap
        for n in stride(from: 3, through: 1, by: -1) where marqueeHeight(rows: n) <= room { return n }
        return 1
    }

    /// F-C-06:段数と、せまい 時の つめ方(お題 1行 → 日付の 行を かくす)。候補は いつも 1段 以上
    struct Plan: Equatable {
        var rows: Int
        var compactQuestion = false
        var showsDate = true
    }

    static func needed(rows: Int, hasTags: Bool, compactQuestion: Bool = false, showsDate: Bool = true) -> CGFloat {
        var h = top + minTopGap + (showsDate ? dateRow : 0) + question - (compactQuestion ? questionLine : 0)
            + fieldGap + (compactQuestion ? fieldCompact : field) + (hasTags ? chipsRow : 0) + popularTop + popularHead + margin
        if rows > 0 { h += marqueeGap + marqueeHeight(rows: rows) }
        return h
    }
    /// 候補の 段の 高さ(流さない 時の 折り返しも 同じ 高さ)
    static func marqueeHeight(rows: Int) -> CGFloat {
        rows > 0 ? CGFloat(rows) * marqueeRow + CGFloat(rows - 1) * rowSpacing : 0
    }
    static func plan(forHeight height: CGFloat, hasTags: Bool) -> Plan {
        for n in stride(from: 3, through: 1, by: -1) where needed(rows: n, hasTags: hasTags) <= height { return Plan(rows: n) }
        if needed(rows: 1, hasTags: hasTags, compactQuestion: true) <= height { return Plan(rows: 1, compactQuestion: true) }
        return Plan(rows: 1, compactQuestion: true, showsDate: false)
    }
    static func rows(forHeight height: CGFloat, hasTags: Bool) -> Int { plan(forHeight: height, hasTags: hasTags).rows }
}

/// 欄が 横に ゆれる(4つ目 ・ 今日は ここまで)
private struct FieldShake: ViewModifier {
    var count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: count) { view, x in view.offset(x: reduceMotion ? 0 : x) } keyframes: { _ in
            KeyframeTrack { LinearKeyframe(0, duration: 0.01); LinearKeyframe(-8, duration: 0.05); LinearKeyframe(8, duration: 0.07); LinearKeyframe(-5, duration: 0.07); LinearKeyframe(0, duration: 0.06) }
        }
    }
}

/// 同じ タグの シールが ゆれる
private struct SealShake: ViewModifier {
    var count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: count) { view, r in view.rotationEffect(.degrees(reduceMotion ? 0 : r)) } keyframes: { _ in
            KeyframeTrack { LinearKeyframe(0, duration: 0.01); LinearKeyframe(-5, duration: 0.06); LinearKeyframe(5, duration: 0.08); LinearKeyframe(-3, duration: 0.07); LinearKeyframe(0, duration: 0.06) }
        }
    }
}

/// 段階42:流れる 候補(3段:感情 38秒 / 場面 46秒(逆向き)/ 時間や 場所 52秒)。
/// 中身が 同じ なら 描きなおさない(字を 打つ たびに 候補 ぜんぶを つくりなおして いた)。onTap は くらべない
private struct TagMarqueeStack: View, Equatable {
    let rows: [[String]]
    let count: Int
    let phases: [Double]
    let selected: [String]
    let shakeCounts: [String: Int]
    let flows: Bool
    let space: String
    var onTap: (String) -> Void

    static func == (a: Self, b: Self) -> Bool {
        a.rows == b.rows && a.count == b.count && a.phases == b.phases && a.selected == b.selected
            && a.shakeCounts == b.shakeCounts && a.flows == b.flows && a.space == b.space
    }

    var body: some View {
        if flows {
            VStack(spacing: TagLayoutRules.rowSpacing) {
                ForEach(Array(rows.prefix(count).enumerated()), id: \.offset) { i, words in
                    MarqueeRow(words: words, secondsPerLoop: MarqueeMath.rowSeconds[min(i, 2)],
                               reversed: MarqueeMath.rowReversed[min(i, 2)], phase: phases[min(i, 2)], selected: selected, shakeCounts: shakeCounts,
                               coordinateSpaceName: space, glass: true, onTap: { w, _ in onTap(w) }, onHold: { LTHaptics.play(.select) },
                               rowHeight: TagLayoutRules.marqueeRow)
                }
            }
        } else {
            // F-C-06:VoiceOver ・ 視差効果を減らす:流さずに 折り返す(1語 1回だけ 読む)。高さは 流す 時の 段の ぶん
            TagCandidateWrap(words: rows.flatMap { $0 }, selected: selected, shakeCounts: shakeCounts,
                             height: TagLayoutRules.marqueeHeight(rows: count)) { onTap($0) }
        }
    }
}
