import SwiftUI
import SwiftData

// 段階87:Memories(自分だけの カレンダー ・ BeReal の カレンダーの 入口)。
// どこからでも ひらける(プロフィール ・ お知らせ ・ Friends の 右上の ガラスの カプセル)。
// 月は 上から 新しい 順に 並べる(月の 見出し + 7列の マス + 日の 数字)。
// S104:写真は ぜんぶ ずっと のこる(1年のこす 1枚 ・ 7 Days ・ あと◯日 は なくした)。
// S116A:Apple の 写真の 形に。上は 大きな 題(SF Pro)・「最近」の 角丸の 写真の 列 ・ 月は 角丸の 写真の マス(傾けない ・ 白い ふちの 紙は やめた)。
// 日 ・ 写真を 押すと 全画面の ビューア(MemoriesDayViewerS104)が その マスから ズームで ひらき、下へ はらうと マスへ もどる。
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
        if !all.isEmpty {        // S118P:ぼかしの 板は きのう より 前(今日は 現像中 = 暗い 板)。小さな 絵(mosaicTiny)だけ 使う
            let plate = d0 < t0 ? all.lazy.compactMap { p in p.mosaicTiny.flatMap(UIImage.init(data:)).map { LockedBlurS118.plate(key: "mem-\(key)", $0) } }.first : nil
            return .init(kind: .locked, note: ProfileRevealRulesV170.dayNote(all.map(\.captureDate), now: now, calendar: cal), lockedPlate: plate)
        }        // 撮った けれど まだ ひらいて いない
        return .init(kind: .empty)
    }
}

/// 本物の データを つなぐ(端末 + iCloud の 写真 + 前の 版の 写し)。日 ・ 写真を 押すと ビューア(日を またいで めくれる)
struct MemoriesS87Host: View {
    var onClose: (() -> Void)? = nil
    @Query private var profiles: [UserProfile]
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var zoomNS
    @State private var viewer: MemoriesViewerRequestS104?
    @State private var zoomSource = ""
    @State private var openedFromRecent = false
    @State private var legacyToken = 0          // 前の 版の 写しを 消した 時に 組みなおす
    @State private var roll: RollS118?          // S118K:Memories から ひらいた 1本(ベタ焼き)

    var body: some View {
        let _ = legacyToken
        let me = UserProfile.current(from: profiles)
        let photos = me?.photos ?? []
        let days = ProfileDayIndexS65(photos: photos)
        let now = Date(), cal = Calendar.current
        let dates = photos.map(\.captureDate)
        let legacy = MEPickStore.picks.keys.compactMap { LampRules.date(fromDayKey: $0) }
        let w = HomeV134Rules.waitedTotals(captures: dates, month: now)
        let recent = MemoriesPrintRulesS104.recent(photos: photos, now: now)
        let owner = me?.id.uuidString ?? ""
        let ledger = RollRulesS118.synced(RollStoreS118.stored(owner: owner), captures: dates, now: now)          // S118K:フィルム1本(のこすのは onAppear)
        let flash = FlashbackRulesS118.pick(dates, now: now, isOpen: { OwnReveal.isOpen(takenAt: $0, now: now, calendar: cal) }, calendar: cal)
        let flashPhoto = flash.flatMap { f in photos.first { abs($0.captureDate.timeIntervalSince(f.taken)) < 1 } }
        MemoriesS87View(dayInfo: { MemoriesRulesS87.dayInfo($0, days: days, now: now) },
                        months: MemoriesRulesS87.months(first: (dates + legacy).min(), now: now),
                        recent: recent,
                        waited: .init(month: cal.component(.month, from: now), hours: w.hours, perDay: w.perDay, todayIndex: cal.component(.day, from: now) - 1),
                        onDay: { open(day: $0, start: nil, photos: photos, fromRecent: false) },
                        onPrint: { open(day: $0.day, start: $0.id, photos: photos, fromRecent: true) },
                        onClose: onClose, zoomNS: zoomNS,
                        rolls: owner.isEmpty ? nil : RollBuildS118.shelf(ledger: ledger, photos: photos, now: now, calendar: cal),
                        flashback: flash.flatMap { f in flashPhoto.map { p in FlashbackS118(kind: f.kind, taken: f.taken, image: { [weak p] in p.flatMap { V64Images.image(key: "pc\($0.id)", data: $0.imageData, maxPixel: 900) } }, photoID: p.id.uuidString) } },
                        onRoll: { roll = $0 },
                        onFlashback: { if let f = flash, let p = flashPhoto { open(day: f.taken, start: p.id.uuidString, photos: photos, fromRecent: false) } })
            .onAppear { if !owner.isEmpty { RollStoreS118.shared.sync(owner: owner, captures: dates, now: now) } }
            .fullScreenCover(item: $roll) { r in RollRevealS118(roll: r, playsReveal: false) { roll = nil } }
            .fullScreenCover(item: $viewer) { r in
                let v = MemoriesDayViewerS104(title: r.title, prints: r.prints, startID: r.start,
                                              onDelete: { item in
                                                  MemoriesDeleteS104.delete(item, photos: UserProfile.current(from: profiles)?.photos ?? [], context: context)
                                                  legacyToken += 1
                                              },
                                              onCurrent: { p in
                                                  // ズームで もどる 先:最近の 列から ひらいて、その 列に ある 1枚なら その 1枚 ・ ほかは カレンダーの 日の マス
                                                  zoomSource = openedFromRecent && recent.contains(where: { $0.id == p.id })
                                                      ? MemoriesPrintRulesS104.zoomID(printID: p.id) : MemoriesPrintRulesS104.zoomID(dayKey: p.dayKey)
                                              },
                                              onClose: { viewer = nil })
                if reduceMotion { v } else { v.navigationTransition(.zoom(sourceID: zoomSource, in: zoomNS)) }
            }
    }

    private func open(day: Date, start: String?, photos: [LaterPhoto], fromRecent: Bool) {
        let all = MemoriesPrintRulesS104.all(photos: photos)
        guard let first = MemoriesPrintRulesS104.startID(in: all, day: day, start: start), let p = all.first(where: { $0.id == first }) else { return }
        openedFromRecent = fromRecent
        zoomSource = fromRecent ? MemoriesPrintRulesS104.zoomID(printID: p.id) : MemoriesPrintRulesS104.zoomID(dayKey: p.dayKey)
        viewer = .init(title: ProfileCalendarRulesV143.dayTitle(day), prints: all, start: first)
    }
}

/// S117G:上の 端(ステータスバーの 下)で 中身が やわらかく 消える。上に バーが ない 画面なので、iOS 26 の
/// `scrollEdgeEffectStyle(.soft)` は 効かない(高さ 0 の safeAreaBar でも 出ない ことを シミュレータで 確かめた)。
/// どの 版でも シートの 色の グラデ 1枚(ステータスバーの 高さ + 12pt ・ 押す じゃまを しない ・ 中身の 位置は 変えない)
struct MemoriesTopEdgeS117: ViewModifier {
    static let fade: CGFloat = 12
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            GeometryReader { g in
                let top = g.safeAreaInsets.top
                LinearGradient(stops: [.init(color: LTColor.sheet, location: 0),
                                       .init(color: LTColor.sheet.opacity(0.85), location: top / max(1, top + Self.fade) * 0.8),
                                       .init(color: LTColor.sheet.opacity(0), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: top + Self.fade)
                    .offset(y: -top)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct MemoriesS87View: View {
    struct Waited { var month: Int; var hours: Int; var perDay: [Double]; var todayIndex: Int }

    var dayInfo: (Date) -> ProfileDayInfoV143
    /// 並べる 月(新しい 順)
    var months: [Date]
    /// 最近の 写真(鍵の 今日 ・ きのう → ひらいた 写真 新しい 順)
    var recent: [MemoryPrintS104] = []
    var waited: Waited? = nil
    var onDay: (Date) -> Void = { _ in }
    var onPrint: (MemoryPrintS104) -> Void = { _ in }
    /// nil = とじる を 出さない(下に 引いて とじる だけ)
    var onClose: (() -> Void)? = nil
    /// S116A:ビューアが ズームで もどる 元(マス ・ 最近の 1枚)
    var zoomNS: Namespace.ID? = nil
    /// DEBUG の 見本:はじめに この 所まで 下げる("m0" = 今月)
    var debugScrollTo: String? = nil
    /// S118K:フィルム1本の 列(nil = 出さない)と フラッシュバックの 1枚
    var rolls: RollShelfS118? = nil
    var flashback: FlashbackS118? = nil
    var onRoll: (RollS118) -> Void = { _ in }
    var onFlashback: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var line: String?

    private var cal: Calendar { .current }
    private let weekdays = [String(localized: "日"), String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土")]

    /// S116A:マスの 角丸 ・ すきま(8pt の 格子)
    static let cellRadius: CGFloat = 8
    static let cellSpacing: CGFloat = 4

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header
                    if let flashback {                                          // S118K:1年前 ・ 1か月前 ・ 1週間前 の きょう(ある 時 だけ 1枚)
                        FlashbackCardS118(item: flashback, onOpen: onFlashback).padding(.horizontal, 16).padding(.top, 20)
                    }
                    if !recent.isEmpty {
                        sectionTitle(LTCopy.s116aMemoriesRecent).padding(.top, 28)
                        recentStrip.padding(.top, 12)
                    }
                    if let rolls, !rolls.isEmpty {                              // S118K:フィルム1本(24枚で 1本 ・ へらない)
                        sectionTitle(String(localized: "フィルム")).padding(.top, 28)
                        RollShelfViewS118(shelf: rolls, onRoll: onRoll, onLocked: { flash($0) }).padding(.top, 12)
                    }
                    ForEach(Array(months.enumerated()), id: \.element) { i, m in
                        month(m).padding(.horizontal, 16).padding(.top, i == 0 ? 28 : 40).id("m\(i)")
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
            .modifier(MemoriesTopEdgeS117())                                    // S117G:ステータスバーの 下で 中身が やわらかく 消える
            .onAppear { if let debugScrollTo { proxy.scrollTo(debugScrollTo, anchor: .top) } }
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .overlay(alignment: .top) {                                          // F-E-05 の「1枚撮るとひらく」など
            if let line { Text(line).ltText(.body).foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 16).transition(.opacity) }
        }
        .preferredColorScheme(.dark)
        .onAppear { withAnimation(LTMotion.motion(.easeOut(duration: 0.5), reduceMotion: reduceMotion)) { shown = true } }
    }

    // MARK: 上(大きな 題 + 1行)

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                DisplayTitle(text: "Memories")                                  // S116A:Apple の Large Title(34 太字)
                Spacer(minLength: 8)
                if let onClose { LTCloseButton { onClose() }.accessibilityIdentifier("memories.close") }
            }
            HStack(spacing: 5) {
                Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .semibold))
                Text(LTCopy.s104MemoriesForever).lineLimit(1).minimumScaleFactor(0.8)
            }
            .ltText(.caption).foregroundStyle(LTText.secondaryInk)
            .accessibilityElement(children: .combine)
        }
        .padding(.leading, 20).padding(.trailing, 12).padding(.top, 20)
    }

    private func sectionTitle(_ t: String) -> some View {
        Text(t).ltText(.segment).foregroundStyle(LTColor.ink).padding(.horizontal, 20).accessibilityAddTraits(.isHeader)
    }

    // MARK: 最近(角丸の 写真の 列 ・ 傾けない)

    private var recentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 10) {
                ForEach(Array(recent.enumerated()), id: \.element.id) { i, p in
                    Button {
                        if let note = p.lockedNote { LTHaptics.play(.notYet); flash(note) }
                        else { LTHaptics.play(.select); onPrint(p) }
                    } label: {
                        MiniPrintS104(item: p)
                            .memoriesZoomSource(MemoriesPrintRulesS104.zoomID(printID: p.id), in: p.lockedNote == nil ? zoomNS : nil, radius: MiniPrintS104.radius)
                    }
                    .buttonStyle(LTPressStyle(.card, haptic: nil))
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 8)
                    .animation(reduceMotion ? LTMotion.reduced : LTMotion.card.delay(0.03 * Double(min(i, 6))), value: shown)
                    .accessibilityLabel(p.lockedNote.map { (Calendar.current.isDateInToday(p.day) ? LTCopy.s104MemoriesToday : LTCopy.s104MemoriesYesterday) + "。" + $0 }
                                        ?? MemoriesPrintRulesS104.dayLabel(p.captured) + " " + LTCopy.s104ViewerPhotoA11y(time: HomeV134Rules.clock(p.captured)))
                }
            }
            .padding(.horizontal, 20)
        }
        .accessibilityIdentifier("memories.recent")
    }

    // MARK: 月(見出し + 曜日 + 7列の マス)

    private func month(_ m: Date) -> some View {
        let cells = ProfileCalendarRulesV143.cells(of: m, cal: cal)
        let today = cal.startOfDay(for: Date())
        return VStack(alignment: .leading, spacing: 10) {
            Text(Self.monthTitle(m)).ltText(.title).foregroundStyle(LTColor.ink).lineLimit(1)
                .padding(.leading, 4).accessibilityAddTraits(.isHeader)
            HStack(spacing: Self.cellSpacing) { ForEach(weekdays, id: \.self) { Text($0).ltText(.caption).foregroundStyle(LTText.secondaryInk).frame(maxWidth: .infinity) } }
                .accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.cellSpacing), count: 7), spacing: Self.cellSpacing) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, d in
                    if let d { cell(d, today: today) } else { Color.clear.aspectRatio(Self.cellAspect, contentMode: .fit) }
                }
            }
        }
    }

    /// S116A:月の 見出し(「2026年12月」・ 英語 "December 2026")
    static func monthTitle(_ m: Date) -> String {
        let f = DateFormatter(); f.locale = LTLang.locale
        f.dateFormat = DateFormatter.dateFormat(fromTemplate: "yMMMM", options: 0, locale: LTLang.locale) ?? "y/M"
        return f.string(from: m)
    }

    /// マスの 形(写真 3:4)
    static let cellAspect: CGFloat = 0.75

    @ViewBuilder private func cell(_ d: Date, today: Date) -> some View {
        let info = dayInfo(d)
        let n = cal.component(.day, from: d)
        let key = ExposureDayStore.dayKey(for: d, calendar: cal)
        let shape = RoundedRectangle(cornerRadius: Self.cellRadius, style: .continuous)
        Button {
            if info.kind == .photo { LTHaptics.play(.select); onDay(d) }
            else if info.kind == .locked { LTHaptics.play(.notYet); flash(info.lockedLine) }      // F-E-05
        } label: {
            ZStack(alignment: .bottomLeading) {
                Group {
                    switch info.kind {
                    case .photo: if let c = info.cover { Image(uiImage: c).resizable().scaledToFill() } else { LTColor.surface3 }
                    case .locked: LockedDayFaceV170(plate: info.lockedPlate)
                    case .today, .empty: LTColor.surface1
                    case .future: Color.clear
                    }
                }
                .frame(maxWidth: .infinity).aspectRatio(Self.cellAspect, contentMode: .fit).clipped()
                Text("\(n)").font(LTFont.ui(12, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(numberColor(info.kind))
                    .shadow(color: info.kind == .photo ? .black.opacity(0.5) : .clear, radius: 2, y: 1)
                    .padding(.leading, 5).padding(.bottom, 4)
                if info.kind == .photo, info.isVideo {
                    VideoBadge(durationMs: info.videoMs, compact: true).scaleEffect(0.8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(2)   // 段階40
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(info.kind == .today ? LTColor.ink : .clear, lineWidth: 1.5))
            .memoriesZoomSource(MemoriesPrintRulesS104.zoomID(dayKey: key), in: info.kind == .photo ? zoomNS : nil, radius: Self.cellRadius)
            .contentShape(shape)
        }
        .buttonStyle(LTPressStyle(.card, haptic: nil))
        .disabled(info.kind == .empty || info.kind == .future || info.kind == .today)
        .accessibilityLabel(String(localized: "\(cal.component(.month, from: d))月\(n)日") + (info.kind == .photo ? String(localized: "。写真\(info.count)枚") : info.kind == .locked ? "。\(info.lockedLine)" : ""))
    }

    private func numberColor(_ k: ProfileDayInfoV143.Kind) -> Color {
        switch k {
        case .photo, .today: return .white
        case .locked: return .white            // S118P:まだの マスは 暗い ぼかし
        case .empty: return LTColor.ink2
        case .future: return LTColor.ink3
        }
    }

    private func flash(_ t: String) {
        withAnimation { line = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { line = nil } }
    }
}
