import SwiftUI
import Photos

// v152 Phase 4:Recap(年は 日付から。7枚・ストーリー型)。12.31 9:00 に ひらく。中身は「ひらいた 写真」と「のこした 1枚」だけ。
// 順位・上位○%・連続記録は 出さない。モック:screens/s-yr.html、spec「Recap 2026(7枚)」。

// MARK: - 1年ぶんの 記録(撮った 時刻と タグだけを 端末に のこす ・ 写真を 消しても 数は のこる)

enum RecapTallyV152 {
    struct Entry: Codable, Equatable { var at: Double; var tags: [String] }
    private static let key = "recap.tally.v152"

    static var entries: [String: Entry] {
        get { (UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) }) ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    /// 今 ある 写真を 記録に 足す(同じ id は 上書き)。写真そのものは 保存しない。
    /// F-E-07:撮った 時(DailyExposureStore.save)・写真を 7日で 片づける 前・プロフィールを 開いた 時に 呼ぶ(開かなくても 抜けない)
    static func fold(_ photos: [(id: String, at: Date, tags: [String])]) {
        guard !photos.isEmpty else { return }
        let gone = forgotten
        var all = entries
        for p in photos where !gone.contains(second(p.at.timeIntervalSince1970)) {
            all[p.id] = Entry(at: p.at.timeIntervalSince1970, tags: Array(p.tags.prefix(3)))
        }
        entries = all
    }

    /// 自分で 消した 写真は Recap からも 消す(あとで fold されても 戻さない)
    private static let forgottenKey = "recap.tally.forgotten.v1"
    private static var forgotten: Set<Int> {
        get { Set((UserDefaults.standard.array(forKey: forgottenKey) as? [Int]) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: forgottenKey) }
    }
    static func forget(captureDates: [Date]) {
        guard !captureDates.isEmpty else { return }
        let secs = Set(captureDates.map { second($0.timeIntervalSince1970) })
        forgotten = forgotten.union(secs)
        entries = entries.filter { !secs.contains(second($0.value.at)) }
    }

    /// 同じ 1枚(グループごとの 写し・撮った 時の 記録)は 撮った 秒で 1つに まとめる
    static func second(_ at: Double) -> Int { Int(at.rounded(.down)) }
}

struct RecapStatsV152: Equatable {
    var hours = 0                       // 見ないで 待った 合計(時間)
    var days: Int { Int((Double(hours) / 24).rounded()) }
    var topTags: [String] = []          // 3つまで(使った 回数は 出さない)
    var longest: (h: Int, m: Int, stamp: String)? { _longest }
    var hist = [Int](repeating: 0, count: 24)
    var peakHour: Int? = nil
    var shots = 0
    fileprivate var _longest: (h: Int, m: Int, stamp: String)? = nil

    static func == (a: Self, b: Self) -> Bool { a.hours == b.hours && a.topTags == b.topTags && a.hist == b.hist && a.shots == b.shots }

    /// 撮った 時刻の 一覧から。その 年(なければ 今の 日付で きまる 年)の 分だけ。同じ 秒の 写しは 1枚
    static func make(entries: [RecapTallyV152.Entry], year: Int? = nil, now: Date = Date(), calendar: Calendar = .current) -> RecapStatsV152 {
        let year = year ?? RecapRulesV152.year(now: now, calendar: calendar)
        var seen = Set<Int>()
        let entries = entries.sorted { $0.at < $1.at }.filter { seen.insert(RecapTallyV152.second($0.at)).inserted }
        var s = RecapStatsV152()
        var total = 0.0
        var tagCount: [String: Int] = [:]
        var best: (secs: Double, at: Date)?
        for e in entries {
            let d = Date(timeIntervalSince1970: e.at)
            guard calendar.component(.year, from: d) == year else { continue }
            s.shots += 1
            let wait = max(0, HomeV134Rules.unlockTime(captured: d, calendar: calendar).timeIntervalSince(d))
            total += wait
            if wait > (best?.secs ?? -1) { best = (wait, d) }
            s.hist[calendar.component(.hour, from: d)] += 1
            for t in e.tags { tagCount[t, default: 0] += 1 }
        }
        s.hours = Int((total / 3600).rounded(.down))
        s.topTags = tagCount.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3).map(\.key)
        if let best {
            let mins = Int(best.secs / 60)
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "''yy MM dd"
            s._longest = (mins / 60, mins % 60, f.string(from: best.at))
        }
        if let peak = s.hist.enumerated().max(by: { $0.element < $1.element }), peak.element > 0 { s.peakHour = peak.offset }
        return s
    }

    /// いちばん 撮った 時間帯から きまる タイプ(2行)
    var type: (l1: String, l2: String?) {
        guard let h = peakHour else { return ("FIRST", "STEPS") }
        switch h {
        case 5..<11: return ("MORNING", nil)
        case 11..<15: return ("LUNCH", "BREAK")
        case 15..<19: return ("AFTER", "SCHOOL")
        case 19..<23: return ("AFTER", "DARK")
        default: return ("MIDNIGHT", nil)
        }
    }
    var typeLine: String { let t = type; return t.l2.map { "\(t.l1) \($0)" } ?? t.l1 }
}

// MARK: - S117G:Recap の 大きな 字(SF Pro ・ 白 1色。Barlow と 銀の グラデは やめた)

enum RecapTypeS117 {
    static let year = LTFont.fixed(112, weight: .bold)
    static let hero = LTFont.fixed(96, weight: .bold)
    static let big = LTFont.fixed(64, weight: .bold)
}

// MARK: - 数字が ふえる

private struct CountUpV152: ViewModifier, Animatable {
    var value: Double
    var animatableData: Double { get { value } set { value = newValue } }
    func body(content: Content) -> some View {
        Text(Int(value.rounded()).formatted(.number.grouping(.automatic)))
            .font(RecapTypeS117.hero).monospacedDigit().foregroundStyle(LTColor.ink)      // S117G:銀の グラデを やめ 白 1色(SF Pro)
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

// MARK: - 画面

struct RecapV152View: View {
    let stats: RecapStatsV152
    var year: Int = RecapRulesV152.year()
    var keptImages: [UIImage] = []
    /// カードの 3コマ(のこした 1枚 → 足りなければ ひらいた 写真)。空なら keptImages
    var coverImages: [UIImage] = []
    var handle: String = ""
    var onClose: () -> Void

    @State private var page = 0
    /// F-B-02(段階2の 部品):おさえて いる 間 だけ 止まる・VoiceOver / スイッチコントロールでは 自動で 進めない
    @State private var playback = StoryPlaybackV134()
    @State private var shown = false
    @State private var hours = 0.0
    @State private var shareImage: UIImage?
    @State private var toast: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let count = 7
    private let dwell = 5.0

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            Group {
                switch page {
                case 0: pageStart
                case 1: pageHours
                case 2: pageTags
                case 3: pageLongest
                case 4: pageType
                case 5: pageKept
                default: pageCard
                }
            }
            .id(page).transition(.opacity)
            // 左 40% = 前 ・ 右 60% = 次(カードの ページは 下の ボタンを 優先)。おさえて いる 間 だけ 止まる。
            // 読み上げでは 1つの 調整できる 要素(上下スワイプで めくる・値は「7枚中2枚」)
            StoryTapZonesV134(playback: $playback, label: "Recap \(String(year))", value: HomeV134Rules.spokenProgress(page, of: count),
                              onBack: { go(-1) }, onNext: { go(1) })
                .padding(.bottom, page == count - 1 ? 230 : 0)
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule().fill(.white.opacity(i <= page ? 0.9 : 0.25)).frame(height: 3)
                    }
                }.padding(.horizontal, 12).padding(.top, 8)
                HStack {
                    Label("Recap \(String(year))", systemImage: "number").labelStyle(RecapLabelStyle())
                    Spacer()
                    Button { LTHaptics.tap(); onClose() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle()) }
                        .accessibilityLabel("とじる")
                }.padding(.horizontal, 16).padding(.top, 6)
                Spacer()
            }
            if let toast {
                Text(toast).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.paperInk)   // S117G
                   .padding(.horizontal, 16).frame(height: 36).background(.white, in: Capsule()).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 120)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { LTHaptics.begin(); enter() }
        .task(id: page) {                      // 5秒で つぎへ(おさえて いる 間は 止まる・VoiceOver では 進めない)。最後の ページは 止まる
            guard page < count - 1 else { return }
            var t = 0.0
            while t < dwell {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
                if !playback.paused && StoryPlaybackV134.autoAdvancesNow { t += 0.1 }
            }
            go(1, auto: true)
        }
        .sheet(item: Binding(get: { shareImage.map { ImageBox(image: $0) } }, set: { if $0 == nil { shareImage = nil } })) { box in
            ShareSheet(activityItems: [box.image]) { _ in shareImage = nil }.presentationDetents([.medium, .large])
        }
    }

    private struct ImageBox: Identifiable { let id = UUID(); let image: UIImage }

    private func go(_ d: Int, auto: Bool = false) {
        let n = min(count - 1, max(0, page + d))
        guard n != page else { return }
        playback.turned()                      // めくったら 止まりを のこさない
        if !auto { LTHaptics.tick() }
        withAnimation(.easeOut(duration: 0.25)) { page = n }
        enter()
    }

    private func enter() {
        shown = false
        hours = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) { shown = true }
            if page == 1 {
                if reduceMotion { hours = Double(stats.hours) }
                else { withAnimation(.easeOut(duration: 1.7)) { hours = Double(stats.hours) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { Haptics.play(.oldSoft) } }       // 止まった 時 ふわっ
            }
            if page == 6 { Haptics.play(.oldSoft) }                                                        // カードが 出た
        }
    }

    // 0
    private var pageStart: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("LATTAG RECAP").font(LTFont.ui(13, weight: .semibold)).tracking(0.6).foregroundStyle(LTColor.ink2)                  // S117G
            Text(String(year)).font(RecapTypeS117.year).monospacedDigit().foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)   // S117G:銀の グラデを やめ 白(SF Pro)
            // F-E-07:表紙の チェキは 空に しない(のこした 1枚 → ひらいた 写真)。日付は その 年から
            PolaroidCard(image: coverImages.first ?? keptImages.first, name: "", stamp: RecapRulesV152.coverStamp(year: year), width: 180, textured: false)      // S116A:写真は 傾けない
                .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 24)
            Spacer(); Spacer()
        }.opacity(shown ? 1 : 0)
    }
    // 1
    private var pageHours: some View {
        VStack(spacing: 6) {
            Spacer()
            Text("見ないで待った").font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2)                                // S117G:字の 段を Apple の 形に
            Color.clear.frame(height: 0).modifier(CountUpV152(value: hours))
            Text("HOURS").font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(LTColor.ink2)                                 // S117G
            Text("\(stats.days)日ぶん").font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink).padding(.top, 8)      // S117G
            Spacer(); Spacer()
        }.padding(.horizontal, 20)
    }
    // 2
    private var pageTags: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Text("よく使った#").font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2)                                  // S117G
            if stats.topTags.isEmpty {
                Text("まだ、#を使っていません").font(LTFont.ui(20, weight: .semibold)).foregroundStyle(LTColor.ink)                     // S117G
            }
            ForEach(Array(stats.topTags.enumerated()), id: \.offset) { i, t in
                (Text("#").foregroundColor(LTColor.lime) + Text(t).foregroundColor(.white)).font(LTFont.fixed(44 - CGFloat(i) * 6, weight: .bold)).lineLimit(1).minimumScaleFactor(0.5)   // S117G:black → bold
                    .offset(x: shown ? 0 : 220).opacity(shown ? 1 : 0)
                    .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.25).delay(0.12 * Double(i)), value: shown)
            }
            Spacer(); Spacer()
        }.padding(.horizontal, 24).frame(maxWidth: .infinity, alignment: .leading)
    }
    // 3
    private var pageLongest: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("いちばん長く待った1枚").font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2)                        // S117G
            ZStack { RoundedRectangle(cornerRadius: 7).fill(LTColor.chekiFrame)
                RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom)).padding(.init(top: 12, leading: 12, bottom: 54, trailing: 12)) }
                .frame(width: 180, height: 250).overlay(alignment: .bottomTrailing) { DateStamp(text: stats.longest?.stamp ?? "", size: 11).padding(12) }
                .opacity(shown ? 1 : 0)
            if let l = stats.longest {
                LTDurationText.styled(.init(hours: l.h, minutes: l.m), unitFont: LTFont.fixed(28, weight: .semibold)).font(RecapTypeS117.big).monospacedDigit().foregroundStyle(LTColor.ink)      // 段階77:小文字の h ・ m(Home と 同じ)・ S117G:白 1色
            }
            Text("写真は7日で消えた。\n待った時間だけ、のこる。").font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)   // S117G
            Spacer(); Spacer()
        }
    }
    // 4
    private var pageType: some View {
        VStack(alignment: .leading, spacing: 10) {
            Spacer()
            Text("あなたは").font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2)                                      // S117G
            VStack(alignment: .leading, spacing: 0) {
                Text(stats.type.l1); if let l2 = stats.type.l2 { Text(l2) }
            }.font(RecapTypeS117.big).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)                              // S117G:銀の グラデ ・ 詰めた 行間を やめた
            HStack(alignment: .bottom, spacing: 3) {                    // 24時間の バー。いちばん 多い 時間だけ ライム
                let mx = max(1, stats.hist.max() ?? 1)
                ForEach(0..<24, id: \.self) { h in
                    Capsule().fill(h == stats.peakHour ? LTColor.lime : Color.white.opacity(0.28))
                        .frame(height: shown ? max(4, 90 * CGFloat(stats.hist[h]) / CGFloat(mx)) : 4)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.6).delay(0.02 * Double(h)), value: shown)
                }
            }.frame(height: 90, alignment: .bottom).padding(.top, 18)
            HStack { ForEach(["0", "6", "12", "18", "24"], id: \.self) { Text($0).frame(maxWidth: .infinity) } }.font(LTFont.ui(12, weight: .regular)).monospacedDigit().foregroundStyle(LTColor.ink2)   // S117G:目盛りは SF
            if let p = stats.peakHour { Text("いちばん撮ったのは、\(p)時台").font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink).padding(.top, 6) }   // S117G
            Spacer(); Spacer()
        }.padding(.horizontal, 24).frame(maxWidth: .infinity, alignment: .leading)
    }
    // 5
    private var pageKept: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("この1年の3枚").font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2)                                  // S117G
            if keptImages.isEmpty {
                Text("まだ、写真はありません").font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink)                       // S117G
            } else {
                HStack(spacing: 10) {
                    ForEach(Array(keptImages.prefix(3).enumerated()), id: \.offset) { i, img in
                        PolaroidCard(image: img, width: 112, textured: true)
                            .offset(y: shown ? 0 : -300).opacity(shown ? 1 : 0)
                            .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.3).delay(0.12 * Double(i)), value: shown)
                    }
                }
            }
            Text("えらんだ1枚は、\(String(year + 1))年もここに").font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)   // S117G
            Spacer(); Spacer()
        }.padding(.horizontal, 12)
    }
    // 6
    private var pageCard: some View {
        VStack(spacing: 16) {
            Spacer().frame(height: 56)
            RecapCardV152(stats: stats, year: year, kept: coverImages.isEmpty ? keptImages : coverImages).frame(width: 232, height: 412).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.3), radius: 18, y: 8)                                                                 // S117G:影は やわらかく
                .scaleEffect(shown ? 1 : 0.94).opacity(shown ? 1 : 0)
            Button { LTHaptics.tap(); page = 0; enter() } label: { Label("もう一度", systemImage: "arrow.counterclockwise").font(LTFont.ui(15, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 44).background(LTColor.surface2, in: Capsule()) }   // S117G
            Spacer()
            HStack(spacing: 10) {
                Button { LTHaptics.tap(); shareImage = renderCard() } label: {
                    Label(LTCopy.s59ShareTitle, systemImage: "square.and.arrow.up").font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 56).background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))   // S117G
                }.buttonStyle(PressShrinkStyle())
                Button { save() } label: { Image(systemName: "arrow.down.to.line").font(.system(size: 18, weight: .bold)).foregroundStyle(.white).frame(width: 56, height: 56).background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous)) }
                    .buttonStyle(PressShrinkStyle()).accessibilityLabel("画像を保存")
            }.padding(.horizontal, 16).padding(.bottom, 24)
        }
    }

    /// 9:16(1080×1920)。写真の メタデータ(位置など)は 入らない(画像を 描き直すだけ)
    @MainActor private func renderCard() -> UIImage? {
        LTExportImage.uiImage(scale: 3) {     // 段階26:字は 標準の 大きさ(決めうちの 枠から はみ出さない)
            RecapCardV152(stats: stats, year: year, kept: coverImages.isEmpty ? keptImages : coverImages).frame(width: 1080 / 3, height: 1920 / 3)
        }
    }

    private func save() {
        guard let img = renderCard() else { return }
        LTHaptics.tap()
        Task {
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) != .denied else { toast = String(localized: "写真への保存が許可されていません"); return }
            try? await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: img) }
            toast = String(localized: "保存しました"); DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { toast = nil }
        }
    }
}

private struct RecapLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "number").font(.system(size: 12, weight: .black)).foregroundStyle(LTColor.limeInk).frame(width: 24, height: 24).background(LTColor.lime, in: RoundedRectangle(cornerRadius: 6))
            configuration.title.font(LTFont.ui(15, weight: .semibold)).foregroundStyle(.white)      // S117G
        }
    }
}

/// 9:16 の シェアカード(待った 時間・TOP #・TYPE・のこした 3枚)
struct RecapCardV152: View {
    let stats: RecapStatsV152
    var year: Int = RecapRulesV152.year()
    var kept: [UIImage] = []
    var body: some View {
        GeometryReader { g in
            let k = g.size.width / 360                      // 360×640 を 基準に 拡縮
            ZStack {
                LinearGradient(colors: [Color(hex6: 0x14160F), .black], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 14 * k) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("RECAP").font(LTFont.ui(12 * k, weight: .semibold)).tracking(0.6).foregroundStyle(LTColor.ink2)      // S117G
                        Text(String(year)).font(LTFont.fixed(44 * k, weight: .bold)).foregroundStyle(.white)                     // S117G
                        Spacer()
                    }
                    HStack(spacing: 8 * k) {
                        ForEach(0..<3, id: \.self) { i in
                            Group {
                                if kept.indices.contains(i) { Image(uiImage: ChekiTexture.apply(kept[i])).resizable().scaledToFill() }
                                else { Color.clear }       // F-E-07:灰色の 空の 箱は 出さない
                            }.frame(maxWidth: .infinity).aspectRatio(3 / 4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 6 * k))
                        }
                    }
                    row(String(localized: "見ないで待った"), "\(stats.hours.formatted(.number.grouping(.automatic)))H", k)
                    row("TOP #", stats.topTags.first.map { "#" + $0 } ?? "—", k)
                    row("TYPE", stats.typeLine, k)
                    Spacer()
                    HStack {
                        HStack(spacing: 6 * k) {
                            Image(systemName: "number").font(.system(size: 10 * k, weight: .black)).foregroundStyle(LTColor.limeInk).frame(width: 18 * k, height: 18 * k).background(LTColor.lime, in: RoundedRectangle(cornerRadius: 5 * k))
                            Text("lattag.app").font(LTFont.ui(11 * k, weight: .semibold)).foregroundStyle(.white)      // S117G
                        }
                        Spacer()
                        DateStamp(text: RecapRulesV152.yy(year) + " 12 31", size: 10 * k)
                    }
                }.padding(22 * k)
            }
        }
        .aspectRatio(9 / 16, contentMode: .fit)
    }
    private func row(_ l: String, _ v: String, _ k: CGFloat) -> some View {
        HStack {
            Text(l).font(LTFont.ui(12 * k, weight: .regular)).foregroundStyle(LTColor.ink2)                                  // S117G
            Spacer()
            Text(v).font(LTFont.fixed(22 * k, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)   // S117G
        }.padding(.vertical, 8 * k).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
    }
}
