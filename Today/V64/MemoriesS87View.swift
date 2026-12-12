import SwiftUI
import SwiftData

// 段階87:Memories(自分だけの カレンダー ・ BeReal の カレンダーの 入口)。
// どこからでも ひらける(プロフィール ・ お知らせ ・ Friends の 右上の ガラスの カプセル)。
// 月は 上から 新しい 順に 並べる(月の 見出し + 7列の マス + 日の 数字)。
// S104:写真は ぜんぶ ずっと のこる(1年のこす 1枚 ・ 7 Days ・ あと◯日 は なくした)。
// 上に「最近」の プリントの 列 ・ 写真の ある 日の マスは 小さな チェキ ・ 日を 押すと 全画面の ビューア(MemoriesDayViewerS104)。
// きょうの マスは 写真を 出さない ・ まだ ひらいて いない 日は 鍵(OwnReveal ・ 9:00 の 決まりは ProfileRevealRulesV170)。

enum MemoriesRulesS87 {
    /// 並べる 月(新しい 順)。first = いちばん 古い 記録の 日(なければ 今月 だけ)。写真は ずっと のこるので さかのぼりの 上限は なし
    static func months(first: Date?, now: Date = Date(), cal: Calendar = .current) -> [Date] {
        guard let cur = cal.date(from: cal.dateComponents([.year, .month], from: now)) else { return [] }
        let start = first.flatMap { cal.date(from: cal.dateComponents([.year, .month], from: min($0, now))) } ?? cur
        let span = max(0, cal.dateComponents([.month], from: start, to: cur).month ?? 0)
        return (0...span).compactMap { cal.date(byAdding: .month, value: -$0, to: cur) }
    }

    /// カレンダーの 1マス(ひらいた 写真 か、前の 版で のこした 写し)。プロフィールと 同じ 決まり
    @MainActor static func dayInfo(_ day: Date, days: ProfileDayIndexS65, now: Date = Date(), cal: Calendar = .current) -> ProfileDayInfoV143 {
        let d0 = cal.startOfDay(for: day), t0 = cal.startOfDay(for: now)
        if d0 > t0 { return .init(kind: .future) }
        if d0 == t0 { return .init(kind: .today) }
        let key = ExposureDayStore.dayKey(for: day, calendar: cal)
        // F-E-05:「ひらいた」は Home と 同じ OwnReveal(1枚 撮ると 1枚 ひらく)。時計だけで 決めない
        let all = days.photos(on: d0)
        let ps = all.filter { OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: cal) }.sorted { $0.captureDate < $1.captureDate }
        if let cover = ps.last {                                                  // 表紙は その日 さいごの 1枚
            let distinct = Set(ps.map { Int($0.captureDate.timeIntervalSince1970) }).count
            return .init(kind: .photo, cover: V64Images.image(key: "pc\(cover.id)", data: cover.imageData, maxPixel: 300), count: distinct,
                         isVideo: cover.isVideo, videoMs: ShotVideoRules.ms(seconds: cover.durationSeconds))      // 段階40
        }
        if let img = MEPickStore.thumbnail(day: key) { return .init(kind: .photo, cover: img, count: 1, isVideo: MEPickStore.video(day: key) != nil) }     // 前の 版で のこした 写し
        if !all.isEmpty { return .init(kind: .locked, note: ProfileRevealRulesV170.dayNote(all.map(\.captureDate), now: now, calendar: cal)) }        // 撮った けれど まだ ひらいて いない
        return .init(kind: .empty)
    }
}

/// 本物の データを つなぐ(端末 + iCloud の 写真 + 前の 版の 写し)。日 ・ プリントを 押すと ビューア
struct MemoriesS87Host: View {
    var onClose: (() -> Void)? = nil
    @Query private var profiles: [UserProfile]
    @Environment(\.modelContext) private var context
    @State private var viewer: MemoriesViewerRequestS104?
    @State private var legacyToken = 0          // 前の 版の 写しを 消した 時に 組みなおす

    var body: some View {
        let _ = legacyToken
        let me = UserProfile.current(from: profiles)
        let photos = me?.photos ?? []
        let days = ProfileDayIndexS65(photos: photos)
        let now = Date(), cal = Calendar.current
        let dates = photos.map(\.captureDate)
        let legacy = MEPickStore.picks.keys.compactMap { LampRules.date(fromDayKey: $0) }
        let w = HomeV134Rules.waitedTotals(captures: dates, month: now)
        MemoriesS87View(dayInfo: { MemoriesRulesS87.dayInfo($0, days: days, now: now) },
                        months: MemoriesRulesS87.months(first: (dates + legacy).min(), now: now),
                        recent: MemoriesPrintRulesS104.recent(photos: photos, now: now),
                        waited: .init(month: cal.component(.month, from: now), hours: w.hours, perDay: w.perDay, todayIndex: cal.component(.day, from: now) - 1),
                        onDay: { open(day: $0, start: nil, photos: photos) },
                        onPrint: { open(day: $0.day, start: $0.id, photos: photos) },
                        onClose: onClose)
            .fullScreenCover(item: $viewer) { r in
                MemoriesDayViewerS104(title: r.title, prints: r.prints, startID: r.start,
                                      onDelete: { item in
                                          MemoriesDeleteS104.delete(item, photos: UserProfile.current(from: profiles)?.photos ?? [], context: context)
                                          legacyToken += 1
                                      },
                                      onClose: { viewer = nil })
            }
    }

    private func open(day: Date, start: String?, photos: [LaterPhoto]) {
        let prints = MemoriesPrintRulesS104.prints(photos: photos, on: day)
        guard !prints.isEmpty else { return }
        viewer = .init(title: ProfileCalendarRulesV143.dayTitle(day), prints: prints, start: start)
    }
}

struct MemoriesS87View: View {
    struct Waited { var month: Int; var hours: Int; var perDay: [Double]; var todayIndex: Int }

    var dayInfo: (Date) -> ProfileDayInfoV143
    /// 並べる 月(新しい 順)
    var months: [Date]
    /// 最近の プリント(鍵の 今日 ・ きのう → ひらいた 写真 新しい 順)
    var recent: [MemoryPrintS104] = []
    var waited: Waited? = nil
    var onDay: (Date) -> Void = { _ in }
    var onPrint: (MemoryPrintS104) -> Void = { _ in }
    /// nil = とじる を 出さない(下に 引いて とじる だけ)
    var onClose: (() -> Void)? = nil
    /// DEBUG の 見本:はじめに この 所まで 下げる("m0" = 今月)
    var debugScrollTo: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var line: String?

    private var cal: Calendar { .current }
    private let weekdays = [String(localized: "日"), String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土")]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header
                    if !recent.isEmpty { recentStrip.padding(.top, 20) }
                    ForEach(Array(months.enumerated()), id: \.element) { i, m in
                        month(m).padding(.horizontal, 12).padding(.top, i == 0 ? (recent.isEmpty ? 22 : 12) : 34).id("m\(i)")
                        if i == 0, let waited {
                            let week = WaitWeekRulesV144.days(perDay: waited.perDay, todayIndex: waited.todayIndex, now: Date())
                            WaitWeekCardV144(monthLabel: String(localized: "\(ProfileV143View.monthWord(waited.month))に待った"), totalHours: waited.hours, days: week, shown: shown)
                                .padding(.horizontal, 16).padding(.top, 28)
                        }
                    }
                    Color.clear.frame(height: 40)
                }
            }
            .scrollIndicators(.hidden)
            .onAppear { if let debugScrollTo { proxy.scrollTo(debugScrollTo, anchor: .top) } }
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .overlay(alignment: .top) {                                          // F-E-05 の「1枚撮るとひらく」など
            if let line { Text(line).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 16).transition(.opacity) }
        }
        .preferredColorScheme(.dark)
        .onAppear { withAnimation(LTMotion.motion(.easeOut(duration: 0.5), reduceMotion: reduceMotion)) { shown = true } }
    }

    // MARK: 上(タイトル + 1行)

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                DisplayTitle(text: "Memories", size: 44).lineLimit(1).minimumScaleFactor(0.6)
                Text("自分だけ").font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                Spacer(minLength: 8)
                if let onClose { LTCloseButton(size: InboxRulesS82.topButton) { onClose() }.accessibilityIdentifier("memories.close") }
            }
            Text(LTCopy.s104MemoriesForever).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.leading, 20).padding(.trailing, LTSpacing.gutter - 4).padding(.top, 20)
    }

    // MARK: 最近(小さな プリントの 列)

    private var recentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(Array(recent.enumerated()), id: \.element.id) { i, p in
                    Button {
                        if let note = p.lockedNote { LTHaptics.play(.notYet); flash(note) }
                        else { LTHaptics.play(.select); onPrint(p) }
                    } label: {
                        MiniPrintS104(item: p).rotationEffect(.degrees(MemoriesPrintRulesS104.tilt(p.id) * 1.2))
                    }
                    .buttonStyle(PressShrinkStyle(haptic: nil))
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : -14)
                    .animation(reduceMotion ? LTMotion.reduced : LTMotion.card.delay(0.04 * Double(min(i, 6))), value: shown)
                    .accessibilityLabel(p.lockedNote.map { (Calendar.current.isDateInToday(p.day) ? LTCopy.s104MemoriesToday : LTCopy.s104MemoriesYesterday) + "。" + $0 }
                                        ?? MemoriesPrintRulesS104.shortDate(p.captured) + " " + LTCopy.s104ViewerPhotoA11y(time: HomeV134Rules.clock(p.captured)))
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .accessibilityIdentifier("memories.recent")
    }

    // MARK: 月(見出し + 曜日 + 7列の マス)

    private func month(_ m: Date) -> some View {
        let cells = ProfileCalendarRulesV143.cells(of: m, cal: cal)
        let today = cal.startOfDay(for: Date())
        return VStack(spacing: 8) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(ProfileCalendarRulesV143.title(m)).font(LTFont.display(30)).foregroundStyle(LTColor.ink).lineLimit(1)
                Text(String(cal.component(.year, from: m))).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                Spacer()
            }
            .padding(.leading, 8).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) { ForEach(weekdays, id: \.self) { Text($0).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity) } }
                .padding(.top, 6).accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 10) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, d in
                    if let d { cell(d, today: today) } else { Color.clear.aspectRatio(Self.cellAspect, contentMode: .fit) }
                }
            }
        }
    }

    /// マスの 形(小さな チェキ:写真 3:4 + 下の 余白)
    static let cellAspect: CGFloat = 0.66

    @ViewBuilder private func cell(_ d: Date, today: Date) -> some View {
        let info = dayInfo(d)
        let n = cal.component(.day, from: d)
        Button {
            if info.kind == .photo { LTHaptics.play(.select); onDay(d) }
            else if info.kind == .locked { LTHaptics.play(.notYet); flash(info.lockedLine) }      // F-E-05
        } label: {
            Color.clear.aspectRatio(Self.cellAspect, contentMode: .fit).frame(maxWidth: .infinity).overlay {
                switch info.kind {
                case .photo, .locked: tinyPrint(info, n: n, key: ExposureDayStore.dayKey(for: d, calendar: cal))
                case .today:
                    RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(LTColor.ink2, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .overlay { Text("\(n)").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink) }
                case .empty, .future:
                    Text("\(n)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2).opacity(info.kind == .future ? 0.6 : 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressShrinkStyle(haptic: nil))
        .disabled(info.kind == .empty || info.kind == .future || info.kind == .today)
        .accessibilityLabel(String(localized: "\(cal.component(.month, from: d))月\(n)日") + (info.kind == .photo ? String(localized: "。写真\(info.count)枚") : info.kind == .locked ? "。\(info.lockedLine)" : ""))
    }

    /// 写真の ある 日(と 鍵の 日)は 小さな チェキ:白い ふち ・ 下の 余白に 日の 数字 ・ 少し 傾く
    private func tinyPrint(_ info: ProfileDayInfoV143, n: Int, key: String) -> some View {
        VStack(spacing: 0) {
            ZStack {
                if info.kind == .photo, let c = info.cover { Image(uiImage: c).resizable().scaledToFill() }
                else { LockedDayFaceV170() }
                if info.kind == .photo, info.isVideo { VideoBadge(durationMs: info.videoMs, compact: true).scaleEffect(0.8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(1) }   // 段階40
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            Text("\(n)").font(LTFont.ui(10, weight: .heavy)).foregroundStyle(LTColor.paperInk2).frame(height: 15)   // 飾りの字(日は マスの 読み上げで 言う)
        }
        .padding(.horizontal, 3).padding(.top, 3)
        .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.4), radius: 3, y: 2))
        .rotationEffect(.degrees(MemoriesPrintRulesS104.tilt(key) * 0.7))
    }

    private func flash(_ t: String) {
        withAnimation { line = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { line = nil } }
    }
}
