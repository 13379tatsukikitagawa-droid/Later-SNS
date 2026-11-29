import SwiftUI

// v143 Phase 3:#設定(撮る前)。見本 screens/40〜44。
// 開いたら キーボードが 出ている。左上 ×、右上に ガラスの かたまり「♪ 曲 | 📍 場所」。
// 日付 + フィルム + のこり、大きい お題、#を 書く 欄(えらんだ タグは 白い チップ・3つまで)、流れる 候補 3段。
// 下に 白い 横長の「撮る」。ルール(TagRules / TagWords / TagDraft / MusicDraft)は 今までの まま。

struct TagScreenV134: View {
    let left: Int
    @Binding var tags: [String]
    @ObservedObject var placeProvider: CapturePlaceProvider
    var onClose: () -> Void = {}
    /// 「撮る」(true:タグあり / false:タグなし)
    var onStart: (_ withTags: Bool) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var input = ""
    @FocusState private var focused: Bool
    @State private var rows: [[String]] = []
    @State private var phases: [Double] = [Double.random(in: 0..<1), Double.random(in: 0..<1), Double.random(in: 0..<1)]
    @State private var shakeCounts: [String: Int] = [:]
    @State private var fieldShake = 0
    @State private var message: String?
    @State private var music: MusicPick? = MusicDraft.load()
    @State private var showsMusic = false
    @State private var showsPlace = false
    @State private var closing = false
    /// v144 F1-1:キーボードの 高さ。親が 画面の 下を 無視して いる(キーボードが よけられない)時だけ 自分で 持ち上げる
    @State private var kbHeight: CGFloat = 0
    private static let space = "tagScreenV134"

    private var trimmed: String { TagRules.clean(input) }
    private var isFull: Bool { tags.count >= TagRules.maxCount }
    private var canShoot: Bool { left > 0 }
    private var place: String? { placeProvider.placeName }

    var body: some View {
        GeometryReader { proxy in
            // 親が キーボードを よけて くれる 時は safeAreaInsets.bottom が キーボードの 高さ ぶん ある。ない 時だけ 自分で よける
            let lift: CGFloat = proxy.safeAreaInsets.bottom + 2 < kbHeight ? kbHeight : 0
            screen
                .padding(.bottom, lift)
                .animation(.easeOut(duration: 0.22), value: lift)
        }
        .background(LTColor.bg.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
            let h = UIScreen.main.bounds.height - end.minY
            kbHeight = h > 1 ? h : 0
        }
    }

    private var screen: some View {
        ZStack(alignment: .top) {
            // v144 F1-1:高さが 足りない 時は 流れる 候補を 下の 段から 減らす(3段 → 2段 → 1段)。「撮る」は 隠さない
            ViewThatFits(in: .vertical) {
                mainColumn(rows: 3)
                mainColumn(rows: 2)
                mainColumn(rows: 1)
                mainColumn(rows: 0)
            }
            .coordinateSpace(name: Self.space)
            if let message {
                Text(message).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38)
                    .lgGlass(radius: 19).padding(.top, 70).transition(.opacity)
            }
        }
        // 「撮る」は いつも キーボードの すぐ 上(10pt)。一番 外側の safeAreaInset に 置く
        .safeAreaInset(edge: .bottom, spacing: 0) { shootButton.padding(.horizontal, 12).padding(.bottom, 10).padding(.top, 6) }
        .sheet(isPresented: $showsMusic) {
            MusicSheet(current: music) { pick in MusicDraft.save(pick); music = pick }
        }
        .sheet(isPresented: $showsPlace) {
            PlaceSheetV143(provider: placeProvider) { showsPlace = false }
                .presentationDetents([.height(640)]).presentationCornerRadius(LTRadius.sheet).presentationBackground(Color(hex6: 0x0B0B0D))
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if rows.isEmpty { rows = TagWords.threeRows(world: WorldWordsStore.words(now: Date())) }
            MusicPlayback.shared.setVolume(0.9)
            placeProvider.request()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "debugNoFocus") { return }
            #endif
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { focused = true }
        }
    }

    private func mainColumn(rows count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topRow.padding(.horizontal, 16).padding(.top, 8)
            dateRow.padding(.horizontal, 22).padding(.top, 22)
            Text(verbatim: DailyQuestion.text(offset: questionOffset))
                .font(LTFont.ui(32, weight: .heavy)).tracking(-0.8).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 22).padding(.top, 6).accessibilityAddTraits(.isHeader)
                .onTapGesture { LTHaptics.play(.select); questionOffset += 1 }    // タップで 次の お題
                .accessibilityHint("タップで次のお題")
            field.padding(.horizontal, 16).padding(.top, 20)
            if count > 0 { marquees(count: count).containerRelativeFrame(.horizontal).clipped().padding(.top, 18) }
            Spacer(minLength: 0)
        }
    }

    @State private var questionOffset = 0

    // MARK: 上

    private var topRow: some View {
        HStack {
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
            }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("とじる")
            Spacer()
            // 右上の ガラスの かたまり:♪ 曲 | 📍 場所(シートを 出す ボタンは トンを 鳴らさない)
            HStack(spacing: 0) {
                Button { LTHaptics.play(.sheet); focused = false; showsMusic = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "music.note").foregroundStyle(music == nil ? LTColor.ink2 : LTColor.lime)
                        Text(music.map { $0.shortTitle } ?? "曲").lineLimit(1).frame(maxWidth: 96)
                    }.font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 44)
                }.accessibilityLabel(music.map { "曲。\($0.shortTitle)" } ?? "曲をつける")
                Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 20)
                Button { LTHaptics.play(.sheet); focused = false; showsPlace = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "mappin.and.ellipse").foregroundStyle(place == nil ? LTColor.ink2 : LTColor.lime)
                        Text(place ?? "場所").lineLimit(1).frame(maxWidth: 96)
                    }.font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 44)
                }.accessibilityLabel(place.map { "場所。\($0)" } ?? "場所をつける")
            }
            .buttonStyle(.plain).ltGlass(in: Capsule(), interactive: true)
        }
    }

    private var dateRow: some View {
        HStack(spacing: 10) {
            Text(HomeV134Rules.dayLabel(Date())).font(LTFont.display(19)).tracking(0.5).foregroundStyle(LTColor.ink2)
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    let used = i < FilmRoll.shotsPerDay - left
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(used ? Color.white : Color.clear)
                        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color.white.opacity(used ? 0 : 0.4), lineWidth: 1.2))
                        .frame(width: 11, height: 16)
                }
            }.accessibilityHidden(true)
            Text("のこり\(max(0, left))枚").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
            Spacer(minLength: 0)
        }.accessibilityElement(children: .combine)
    }

    // MARK: #を 書く 欄

    private var field: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(tags, id: \.self) { t in
                            Button { remove(t) } label: {
                                HStack(spacing: 6) {
                                    Text("#").foregroundStyle(LTColor.ink3); Text(t).foregroundStyle(LTColor.limeInk)
                                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(LTColor.paperLabel)
                                }
                                .font(LTFont.ui(14, weight: .bold)).padding(.horizontal, 10).frame(height: 32).background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .modifier(SealShake(count: shakeCounts[t, default: 0]))
                                .frame(minHeight: 44).contentShape(Rectangle())                   // 押せる 範囲は 44pt
                            }.buttonStyle(.plain).accessibilityLabel("\(t)をはずす")
                        }
                    }
                }.fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Text("#").font(LTFont.ui(26, weight: .heavy)).foregroundStyle(LTColor.lime)
                TextField("", text: $input, prompt: Text(isFull ? "3つまで" : "じぶんで書く").foregroundColor(LTColor.ink3))
                    .font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white).tint(LTColor.lime)
                    .focused($focused).submitLabel(.done)
                    .frame(minHeight: 44)
                    .onSubmit { commitInput(); DispatchQueue.main.async { focused = true } }   // 完了キーの あとも 欄に フォーカスを 残す
                    .onChange(of: input) { _, v in
                        if v.contains("\n") { input = v.replacingOccurrences(of: "\n", with: ""); commitInput(); return }
                        // 打った そばから 直す(全角→半角・#と空白を 消す・10文字まで)
                        let fixed = TagRules.clean(v)
                        if fixed != v { input = fixed }
                    }
                    .accessibilityLabel("タグを入れる")
                if trimmed.isEmpty {
                    Text("\(tags.count)/\(TagRules.maxCount)").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.lime).monospacedDigit()
                        .accessibilityLabel("\(tags.count)個。\(TagRules.maxCount)個まで")
                } else {
                    Button { commitInput() } label: {
                        Text("追加").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.limeInk).padding(.horizontal, 16).frame(height: 36)
                            .background(LTColor.lime, in: Capsule()).frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(PressShrinkStyle())
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(focused || !tags.isEmpty ? LTColor.lime.opacity(0.7) : LTColor.hairline2, lineWidth: 1.5))
        .modifier(FieldShake(count: fieldShake))
    }

    // MARK: 流れる 候補(3段:感情 38秒 / 場面 46秒(逆向き)/ 時間や 場所 52秒)

    private func marquees(count: Int) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(rows.prefix(count).enumerated()), id: \.offset) { i, words in
                MarqueeRow(words: words, secondsPerLoop: reduceMotion ? MarqueeMath.reducedSeconds : MarqueeMath.rowSeconds[min(i, 2)],
                           reversed: MarqueeMath.rowReversed[min(i, 2)], phase: phases[min(i, 2)], selected: tags, shakeCounts: shakeCounts,
                           coordinateSpaceName: Self.space, glass: true, onTap: { w, _ in add(w) }, onHold: { LTHaptics.play(.select) }, rowHeight: 48)
            }
        }
    }

    private var shootButton: some View {
        Button { start() } label: {
            Text("撮る").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.black)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(canShoot ? Color(hex6: 0xF5F5F7) : Color(hex6: 0xF5F5F7).opacity(0.3), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }.buttonStyle(PressShrinkStyle()).accessibilityLabel(canShoot ? "撮る" : "今日は、ここまで")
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
        guard !TagRules.clean(raw).isEmpty else { if !raw.isEmpty { input = "" }; return }
        var next = tags
        switch TagRules.add(raw, to: &next) {
        case .added:
            withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) { tags = next; input = "" }
            LTHaptics.play(.select)
            DispatchQueue.main.async { focused = true }                                    // 続けて 打てる ように フォーカスを 残す
        case .alreadyThere:
            LTHaptics.play(.select); shakeCounts[TagRules.clean(raw), default: 0] += 1; input = ""
        case .full: refuse(nil)
        case .empty: input = ""
        }
    }

    private func flash(_ t: String) {
        message = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if message == t { message = nil } }
    }

    private func start() {
        guard canShoot else { LTHaptics.play(.warning); fieldShake += 1; flash("今日は、ここまで"); return }
        focused = false
        // 書きかけの まま「撮る」を 押したら、そのタグも つけて 撮る
        var next = tags
        if TagRules.add(input, to: &next) == .added { tags = next }
        input = ""
        LTHaptics.play(.tap)
        onStart(!tags.isEmpty)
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
