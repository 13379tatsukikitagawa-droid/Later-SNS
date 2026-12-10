import SwiftUI
import SwiftData

// 段階87:Memories(自分だけの カレンダー ・ BeReal の カレンダーの 入口)。
// 前の プロフィールの「Memories」シート(見ないで待った ・ 月の カレンダー 1か月ずつ ・ 7 Days)を 1つの 画面に して、
// どこからでも ひらける ように した(プロフィール ・ お知らせ ・ Friends の 右上の ガラスの カプセル)。
// 月は 上から 新しい 順に 並べる(BeReal と 同じ 形:月の 見出し + 7列の マス + 日の 数字)。
// きょうの マスは 写真を 出さない ・ まだ ひらいて いない 日は 鍵(OwnReveal ・ 9:00 の 決まりは ProfileRevealRulesV170)。

enum MemoriesRulesS87 {
    /// 何か月 さかのぼって 並べるか(写真は 7日で 消える ・ のこした 1枚は 1年)
    static let maxMonths = 13

    /// 並べる 月(新しい 順)。first = いちばん 古い 記録の 日(なければ 今月 だけ)
    static func months(first: Date?, now: Date = Date(), cal: Calendar = .current) -> [Date] {
        guard let cur = cal.date(from: cal.dateComponents([.year, .month], from: now)) else { return [] }
        let start = first.flatMap { cal.date(from: cal.dateComponents([.year, .month], from: min($0, now))) } ?? cur
        let span = max(0, min(maxMonths - 1, cal.dateComponents([.month], from: start, to: cur).month ?? 0))
        return (0...span).compactMap { cal.date(byAdding: .month, value: -$0, to: cur) }
    }

    /// カレンダーの 1マス(7日以内の ひらいた 写真 か、のこした 1枚)。プロフィールと 同じ 決まり
    @MainActor static func dayInfo(_ day: Date, days: ProfileDayIndexS65, now: Date = Date(), cal: Calendar = .current) -> ProfileDayInfoV143 {
        let d0 = cal.startOfDay(for: day), t0 = cal.startOfDay(for: now)
        if d0 > t0 { return .init(kind: .future) }
        if d0 == t0 { return .init(kind: .today) }
        let key = ExposureDayStore.dayKey(for: day, calendar: cal)
        let keptID = MEPickStore.pick(day: key)
        // F-E-05:「ひらいた」は Home と 同じ OwnReveal(1枚 撮ると 1枚 ひらく)。時計だけで 決めない
        let all = days.photos(on: d0)
        let ps = all.filter { OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: cal) }.sorted { $0.captureDate < $1.captureDate }
        if let first = ps.first {
            let distinct = Set(ps.map { Int($0.captureDate.timeIntervalSince1970) }).count
            let cover = keptID.flatMap { id in ps.first { $0.id.uuidString == id } } ?? first
            return .init(kind: .photo, cover: V64Images.image(key: "pc\(cover.id)", data: cover.imageData, maxPixel: 300), count: distinct, kept: keptID != nil,
                         isVideo: cover.isVideo, videoMs: ShotVideoRules.ms(seconds: cover.durationSeconds))      // 段階40
        }
        if let img = MEPickStore.thumbnail(day: key) { return .init(kind: .photo, cover: img, count: 1, kept: true, isVideo: MEPickStore.video(day: key) != nil) }     // 段階68:おぼえた 小さな 1枚
        if !all.isEmpty { return .init(kind: .locked, note: ProfileRevealRulesV170.dayNote(all.map(\.captureDate), now: now, calendar: cal)) }                       // 撮った けれど まだ ひらいて いない
        return .init(kind: .empty)
    }
}

/// 本物の データを つなぐ(端末の 写真 + のこした 1枚)。日を 押すと 日の シート(ProfileDaySheetV143)
struct MemoriesS87Host: View {
    var onClose: (() -> Void)? = nil
    @Query private var profiles: [UserProfile]
    @State private var openDay: Date?
    @State private var toasts = LTToastCenter()

    var body: some View {
        let me = UserProfile.current(from: profiles)
        let photos = me?.photos ?? []
        let days = ProfileDayIndexS65(photos: photos)
        let now = Date(), cal = Calendar.current
        let dates = photos.map(\.captureDate)
        let kept = MEPickStore.picks.keys.compactMap { LampRules.date(fromDayKey: $0) }
        let w = HomeV134Rules.waitedTotals(captures: dates, month: now)
        MemoriesS87View(dayInfo: { MemoriesRulesS87.dayInfo($0, days: days, now: now) },
                        months: MemoriesRulesS87.months(first: (dates + kept).min(), now: now),
                        waited: .init(month: cal.component(.month, from: now), hours: w.hours, perDay: w.perDay, todayIndex: cal.component(.day, from: now) - 1),
                        onDay: { openDay = $0 }, onClose: onClose)
            .ltToastHost(.aboveBars(LTToastRules.homeBottom), center: toasts)
            .sheet(isPresented: Binding(get: { openDay != nil }, set: { if !$0 { openDay = nil } })) {
                if let day = openDay {
                    ProfileDaySheetV143(day: day, user: me, onClose: { openDay = nil }, onToast: { t in toasts.show(t) })
                        .sheetFitsContent(allowsLarge: false, background: LTColor.sheet).presentationCornerRadius(LTRadius.sheet)   // F-Z-19
                }
            }
    }
}

struct MemoriesS87View: View {
    struct Waited { var month: Int; var hours: Int; var perDay: [Double]; var todayIndex: Int }

    var dayInfo: (Date) -> ProfileDayInfoV143
    /// 並べる 月(新しい 順)
    var months: [Date]
    var waited: Waited? = nil
    var onDay: (Date) -> Void = { _ in }
    /// nil = とじる を 出さない(下に 引いて とじる だけ)
    var onClose: (() -> Void)? = nil

    @State private var shown = false
    @State private var line: String?

    private var cal: Calendar { .current }
    private let weekdays = [String(localized: "日"), String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土")]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    DisplayTitle(text: "Memories", size: 44).lineLimit(1).minimumScaleFactor(0.6)
                    Text("自分だけ").font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                    Spacer(minLength: 8)
                    if let onClose { LTCloseButton(size: InboxRulesS82.topButton) { onClose() }.accessibilityIdentifier("memories.close") }
                }
                .padding(.leading, 20).padding(.trailing, LTSpacing.gutter - 4).padding(.top, 20)
                // BeReal と 同じ:いちばん 上は 今月の カレンダー。7 Days ・ 見ないで待った は 今月の 下、その 下に 前の 月(新しい 順)
                ForEach(Array(months.enumerated()), id: \.element) { i, m in
                    month(m).padding(.horizontal, 12).padding(.top, i == 0 ? 18 : 30)
                    if i == 0 {
                        sevenDays.padding(.top, 30)
                        if let waited {
                            let week = WaitWeekRulesV144.days(perDay: waited.perDay, todayIndex: waited.todayIndex, now: Date())
                            WaitWeekCardV144(monthLabel: String(localized: "\(ProfileV143View.monthWord(waited.month))に待った"), totalHours: waited.hours, days: week, shown: shown)
                                .padding(.horizontal, 16).padding(.top, 24)
                        }
                    }
                }
                Color.clear.frame(height: 40)
            }
        }
        .scrollIndicators(.hidden)
        .background(LTColor.sheet.ignoresSafeArea())
        .overlay(alignment: .top) {                                          // F-E-05 の「1枚撮るとひらく」など
            if let line { Text(line).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 16).transition(.opacity) }
        }
        .preferredColorScheme(.dark)
        .onAppear { withAnimation(.easeOut(duration: 0.5)) { shown = true } }
    }

    // MARK: 月(見出し + 曜日 + 7列の マス)

    private func month(_ m: Date) -> some View {
        let cells = ProfileCalendarRulesV143.cells(of: m, cal: cal)
        let today = cal.startOfDay(for: Date())
        return VStack(spacing: 8) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(ProfileCalendarRulesV143.title(m)).font(LTFont.display(30)).foregroundStyle(LinearGradient(colors: [LTColor.ink, LTColor.tagGray], startPoint: .top, endPoint: .bottom)).lineLimit(1)
                Text(String(cal.component(.year, from: m))).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                Spacer()
            }
            .padding(.leading, 8).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            HStack(spacing: 5) { ForEach(weekdays, id: \.self) { Text($0).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity) } }
                .padding(.top, 6).accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, d in
                    if let d { cell(d, today: today) } else { Color.clear.aspectRatio(3.0 / 4.0, contentMode: .fit) }
                }
            }
        }
    }

    @ViewBuilder private func cell(_ d: Date, today: Date) -> some View {
        let info = dayInfo(d)
        let n = cal.component(.day, from: d)
        let isToday = cal.startOfDay(for: d) == today
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button {
            if info.kind == .photo { LTHaptics.play(.select); onDay(d) }
            else if info.kind == .locked { LTHaptics.play(.warning); flash(info.lockedLine) }      // F-E-05
            else if info.kind != .today { LTHaptics.play(.warning) }
        } label: {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if info.kind == .photo, let c = info.cover { Image(uiImage: c).resizable().scaledToFill() }
                    else if info.kind == .locked { LockedDayFaceV170() }
                    else { info.kind == .future ? LTColor.sheet : LTColor.surface1 }
                }.frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
                Text("\(n)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(info.kind == .photo ? LTColor.ink : info.kind == .locked ? LTColor.paperInk2 : LTColor.ink2).shadow(color: .black.opacity(info.kind == .photo ? 0.6 : 0), radius: 2).padding(6)
                if info.kept { Circle().fill(LTColor.lime).frame(width: 6, height: 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(5) }
                if info.kind == .photo, info.isVideo { VideoBadge(durationMs: info.videoMs, compact: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(4) }   // 段階40
            }
            .clipShape(shape).overlay(shape.strokeBorder(isToday ? LTColor.ink : .clear, lineWidth: 2))
        }.buttonStyle(.ltPlain)
        .accessibilityLabel(String(localized: "\(cal.component(.month, from: d))月\(n)日") + (info.kind == .photo ? String(localized: "。写真\(info.count)枚") : info.kind == .locked ? "。\(info.lockedLine)" : ""))
    }

    // MARK: 7 DAYS(見出しの 下の 行に 説明)

    private var sevenDays: some View {
        let today = cal.startOfDay(for: Date())
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        return VStack(alignment: .leading, spacing: 6) {
            DisplayTitle(text: "7 Days", size: 40).padding(.horizontal, 20)
            Text("写真は7日で消えます。えらんだ1枚は1年のこります").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(days, id: \.self) { d in
                        let info = dayInfo(d)
                        if info.kind == .photo || info.kind == .today || info.kind == .locked { weekCard(d, info) }
                    }
                }.padding(.horizontal, 16)
            }.padding(.top, 12)
        }
    }

    private func weekCard(_ d: Date, _ info: ProfileDayInfoV143) -> some View {
        let isToday = info.kind == .today
        let veiled = isToday || info.kind == .locked                         // F-E-05:まだ ひらいて いない 日は 今日と 同じ 鍵の 見た目
        let left = ProfileCalendarRulesV143.daysLeft(day: d, now: Date(), cal: cal)
        let f = DateFormatter(); f.dateFormat = "M.dd"
        return Button {
            if info.kind == .photo { LTHaptics.play(.select); onDay(d) }
            else if info.kind == .locked { LTHaptics.play(.warning); flash(info.lockedLine) }
            else { LTHaptics.play(.warning) }
        } label: {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let c = info.cover, !veiled { Image(uiImage: c).resizable().scaledToFill() }
                    else { LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom) }
                }.frame(width: 184, height: 245).clipped()
                if veiled { Image(systemName: "lock.fill").font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(LTColor.paperInk2).frame(maxWidth: .infinity, maxHeight: .infinity) }
                LinearGradient(colors: [.clear, .black.opacity(veiled ? 0 : 0.45)], startPoint: .center, endPoint: .bottom)
                Text(f.string(from: d)).font(LTFont.display(24)).foregroundStyle(veiled ? LTColor.paperInk : LTColor.ink).padding(12)
                if !veiled, info.isVideo { VideoBadge(durationMs: info.videoMs).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(12) }   // 段階40
            }
            .overlay(alignment: .topTrailing) {
                Text(isToday ? "今日" : (left.map { "あと\($0)日" } ?? "")).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 10).frame(height: 26).background(Color.black.opacity(0.55), in: Capsule()).padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }.buttonStyle(PressShrinkStyle())
        .accessibilityLabel(isToday ? String(localized: "今日。") + LTCopy.filmSubShot : String(localized: "\(cal.component(.month, from: d))月\(cal.component(.day, from: d))日。") + (info.kind == .locked ? info.lockedLine : (left.map { String(localized: "あと\($0)日で消えます") } ?? "")))
    }

    private func flash(_ t: String) {
        withAnimation { line = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { line = nil } }
    }
}
