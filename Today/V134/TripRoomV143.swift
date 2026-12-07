import SwiftUI
import SwiftData

// v143 Phase 4:Trip の 中(見本 80〜84)。
// 上:戻る・行き先・QR・「…」。見出しの 紙「OSA 大阪 11.25 → 11.27」+「● 2日目 / 3日間」。
// タブ[写真|トーク]・日にちの 切りかえ。きょう:大きい「14 / 23枚」+ 23こまの フィルム(撮った こまは ミルク色 + 撮った 人の 頭文字・中身は 見えない)。
// ひらいた 日:Recap + 写真の グリッド。まだの 日:待つ カード。
// 数え方:その 日の Trip の 写真の 数を 読むだけ(上限を 数える 仕組みは 12/17 のあと)。

// MARK: - ルール(純粋な 計算)

enum TripV143Rules {
    static let perDay = 23

    /// Trip の 日付の 範囲。日にちが ない Trip は 作った 日から きょうまで
    static func days(start: Date?, end: Date?, created: Date, now: Date, cal: Calendar = .current) -> [Date] {
        let first = cal.startOfDay(for: start ?? created)
        let lastDate = end.map { cal.startOfDay(for: $0) } ?? max(cal.startOfDay(for: now), first)
        let count = max(1, (cal.dateComponents([.day], from: first, to: lastDate).day ?? 0) + 1)
        return (0..<min(count, 31)).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
    }

    enum DayState: Equatable { case opened, today, tomorrow, future }

    static func state(of day: Date, now: Date, cal: Calendar = .current) -> DayState {
        let d = cal.startOfDay(for: day), t = cal.startOfDay(for: now)
        if d < t { return .opened }
        if d == t { return .today }
        return (cal.dateComponents([.day], from: t, to: d).day ?? 9) == 1 ? .tomorrow : .future
    }

    /// 「1日目 11.25 · ひらいた」の 2行目
    static func chipSub(day: Date, now: Date, cal: Calendar = .current) -> String {
        let f = DateFormatter(); f.dateFormat = "M.d"
        let tail: String
        switch state(of: day, now: now, cal: cal) { case .opened: tail = "ひらいた"; case .today: tail = "きょう"; case .tomorrow: tail = "あした"; case .future: tail = "まだ" }
        return "\(f.string(from: day)) · \(tail)"
    }

    /// あと n 枚 撮れる(0 以下は 0)
    static func remaining(shots: Int) -> Int { max(0, perDay - shots) }

    /// 待つ カードの 文言
    static func waitingLine(day: Date, now: Date, cal: Calendar = .current) -> String {
        let f = DateFormatter(); f.dateFormat = "M.d"
        return state(of: day, now: now, cal: cal) == .tomorrow ? "あしたの9:00から撮れる" : "\(f.string(from: day))の9:00から撮れる"
    }

    /// 見出しの 3文字 コード(行き先 → OSA など)
    static func destinationCode(_ name: String) -> String { TripShortCode.destinationCode[name] ?? "TRP" }

    /// 見せる ための コード(OSA-7K2Q)。参加の 判定には 使わない
    static func code(name: String, id: UUID) -> String { TripShortCode.make(destination: name, uniqueID: id.uuidString) }

    /// メンバーの 頭文字の 色(並び順で 6色を 順に。自分が 先頭)
    static func initialColor(_ index: Int) -> Color { LTColor.frameInitials[max(0, index) % LTColor.frameInitials.count] }
}

// MARK: - データ

struct TripRoomV143Data {
    struct Member: Identifiable { let id: String; var name: String; var avatar: UIImage?; var index: Int; var profileID: String = ""; var isMe = false }
    struct Photo: Identifiable, Equatable {
        let id: String
        var captured: Date
        var author: String
        var authorIndex: Int
        var place: String?
        var imageData: Data?
        var developed: Bool
        var latentKey = ""
        var isMine = false
        /// 段階40:動画なら 出どころ(ひらいた あと だけ ・ 端末の ファイル か CloudKit の CKAsset)
        var video: ShotVideoSource? = nil
        static func == (a: Photo, b: Photo) -> Bool { a.id == b.id }
    }
    struct Day: Identifiable {
        var id: Int { number }
        var number: Int
        var date: Date
        var state: TripV143Rules.DayState
        var photos: [Photo]
    }
    var id: UUID
    var name: String
    var code: String
    var destCode: String
    var start: Date?
    var end: Date?
    var dayTotal: Int?
    var dayNumber: Int
    var members: [Member]
    var days: [Day]
    var unread: Int
    var nextOpen: Date
}

@MainActor
enum TripRoomV143Builder {
    static func data(group: LaterGroup, me: UserProfile?, now: Date, unread: Int, cal: Calendar = .current) -> TripRoomV143Data {
        let myID = me?.id
        // 自分が 先頭(頭文字の 色 = 自分が 緑)
        var ordered = group.members.sorted { $0.name < $1.name }
        if let myID, let i = ordered.firstIndex(where: { $0.id == myID }) { let m = ordered.remove(at: i); ordered.insert(m, at: 0) }
        let members: [TripRoomV143Data.Member] = ordered.enumerated().map { i, m in
            .init(id: m.id.uuidString, name: m.id == myID ? "あなた" : m.name, avatar: m.profileImageData.flatMap { V64Images.image(key: "tm\(m.id)", data: $0, maxPixel: 96) }, index: i,
                  profileID: m.cloudKitUserRecordName ?? "", isMe: m.id == myID)
        }
        let index = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.index) })
        let dates = TripV143Rules.days(start: group.tripStart, end: group.tripEnd, created: group.creationDate, now: now, cal: cal)
        let photos = group.photos.sorted { $0.captureDate < $1.captureDate }
        let days: [TripRoomV143Data.Day] = dates.enumerated().map { i, d in
            let ps = photos.filter { cal.isDate($0.captureDate, inSameDayAs: d) }.map { p -> TripRoomV143Data.Photo in
                let owner = p.owner?.id.uuidString
                let developed = PhotoDevelop.isDeveloped(takenAt: p.captureDate, now: now, calendar: cal)
                // v147 S12:写真・サムネイルは 9:00 まで 読まない(ひらいた 写真だけ データを 持つ)
                return .init(id: p.id.uuidString, captured: p.captureDate, author: p.owner.map { $0.id == myID ? "あなた" : $0.name } ?? (p.authorNameCache ?? "だれか"),
                             authorIndex: owner.flatMap { index[$0] } ?? 1, place: p.locationName, imageData: developed ? p.imageData : nil,
                             developed: developed, latentKey: LatentKey.of(p), isMine: owner == myID.map { $0.uuidString },
                             video: developed ? ShotVideoSource.laterPhoto(p) : nil)
            }
            return .init(number: i + 1, date: d, state: TripV143Rules.state(of: d, now: now, cal: cal), photos: ps)
        }
        let today = days.first { $0.state == .today }?.number ?? (days.last { $0.state == .opened }?.number ?? 1)
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let next = nine > now ? nine : (cal.date(byAdding: .day, value: 1, to: nine) ?? nine.addingTimeInterval(86400))
        return .init(id: group.id, name: group.name, code: TripV143Rules.code(name: group.name, id: group.id), destCode: TripV143Rules.destinationCode(group.name),
                     start: group.tripStart, end: group.tripEnd, dayTotal: group.tripEnd == nil ? nil : dates.count, dayNumber: today,
                     members: members, days: days, unread: unread, nextOpen: next)
    }
}

// MARK: - 画面

struct TripRoomV143View: View {
    var data: TripRoomV143Data
    var onClose: () -> Void = {}
    var onShoot: () -> Void = {}
    var onChat: () -> Void = {}
    var onInvite: () -> Void = {}
    var onSettings: () -> Void = {}
    var onQR: () -> Void = {}
    var onRecap: (_ dayNumber: Int?) -> Void = { _ in }
    var onOpenPhoto: (_ day: Int, _ index: Int) -> Void = { _, _ in }
    var onOpenMyProfile: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: Int?
    @State private var showAll = false
    @State private var shake = 0
    @State private var scrolled = false
    @State private var toastCenter = LTToastCenter()     // F-G-08:知らせは 1つの 部品
    @State private var profileID: String?
    @State private var introDone = false

    private var cal: Calendar { .current }
    private var now: Date { Date() }
    private var day: TripRoomV143Data.Day { data.days.first { $0.number == (selected ?? data.dayNumber) } ?? data.days.first ?? .init(number: 1, date: now, state: .today, photos: []) }
    private var today: TripRoomV143Data.Day? { data.days.first { $0.state == .today } }
    /// 撮れる 日の「写真」タブだけ レンズを 出す
    private var canShoot: Bool { day.state == .today }

    var body: some View {
        ZStack(alignment: .top) {
            LTColor.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar.padding(.horizontal, 16).padding(.top, 8)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        TimelineView(.everyMinute) { ctx in ticket(now: ctx.date).padding(.horizontal, 14).padding(.top, 12) }
                        tabs.padding(.top, 14)
                        dayChips.padding(.horizontal, 14).padding(.top, 10)
                        content.padding(.horizontal, 14).padding(.top, 12)
                        TripMemberRowV147(members: memberItems, shotsToday: canShoot ? shotCounts : nil, onAdd: onInvite, onOpenMe: onOpenMyProfile, onOpenPerson: openPerson)
                            .padding(.top, 26)
                        Color.clear.frame(height: canShoot ? 150 : 60)
                    }
                }
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 70 } action: { _, v in withAnimation(.easeOut(duration: 0.2)) { scrolled = v } }
            }
            if canShoot {
                VStack { Spacer(); TripLensButtonV147(dest: data.name, left: TripV143Rules.remaining(shots: day.photos.count), action: { onShoot() }, onFull: { flash("きょうの\(TripV143Rules.perDay)枚は、撮りきりました。あしたの9:00から、また撮れる") }) }
            }
            if let item = toastCenter.item {
                // 置き場所:上の バー(もどる ・ DAY ・ 設定)の すぐ 下に 重ねる(下の「Trip で 撮る」に かけない)
                LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                    .padding(.top, 70).padding(.horizontal, 16).id(item.id)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -8)))
                    .zIndex(10)
            }
        }
        .preferredColorScheme(.dark)
        .friendProfileCoverV147(id: $profileID)
    }

    private func flash(_ t: String) { toastCenter.show(t) }

    // MARK: 上(「大阪」は チケットが 上に 隠れて から 出す)

    private var topBar: some View {
        HStack(spacing: 10) {
            circle("chevron.left", "もどる") { LTHaptics.play(.tap); onClose() }
            Spacer()
            Text(data.name).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).opacity(scrolled ? 1 : 0)
            Spacer()
            circle("qrcode", "このTripのQR") { LTHaptics.play(.sheet); onQR() }
            Menu {
                Button { onSettings() } label: { Label("Tripの名前", systemImage: "pencil") }
                Button { onInvite() } label: { Label("メンバーを追加", systemImage: "person.badge.plus") }
                Button { onRecap(nil) } label: { Label("Recapを見る", systemImage: "play.rectangle") }
                Button { onSettings() } label: { Label(LTCopy.tripChatNotifyRow, systemImage: "bell") }      // F-F-20:着いた 先の 行と 同じ 字
                Button(role: .destructive) { onSettings() } label: { Label("Tripを抜ける", systemImage: "rectangle.portrait.and.arrow.right") }
                Button("やめる", role: .cancel) {}
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
            }.accessibilityLabel("メニュー")
        }
    }

    private func circle(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
        }.buttonStyle(PressShrinkStyle()).accessibilityLabel(label)
    }

    // MARK: チケット(「大阪」が 主役・半券に ひらくまで)

    private var tripStarted: Bool { data.days.first.map { $0.state != .tomorrow && $0.state != .future } ?? true }
    private var allOpened: Bool { !data.days.isEmpty && data.days.allSatisfy { $0.state == .opened } }

    private func ticket(now: Date) -> some View {
        let f = DateFormatter(); f.dateFormat = "MM.dd"
        let range = (data.start != nil && data.end != nil) ? "\(f.string(from: data.start!)) → \(f.string(from: data.end!))" : ""
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let prev = nine > now ? (cal.date(byAdding: .day, value: -1, to: nine) ?? nine) : nine
        let span = max(1, data.nextOpen.timeIntervalSince(prev))
        let stub: TripTicketV147.Stub
        if allOpened { stub = .finished(total: data.days.reduce(0) { $0 + $1.photos.count }) }
        else if !tripStarted, let s = data.start {
            let days = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: s)).day ?? 1)
            let g = DateFormatter(); g.dateFormat = "MM.dd"
            stub = .startsIn(days: days, date: g.string(from: s))
        } else { stub = .opensIn(max(0, data.nextOpen.timeIntervalSince(now)), progress: min(1, max(0, now.timeIntervalSince(prev) / span))) }
        return TripTicketV147(code: data.destCode, dest: data.name, range: range, status: dayText, live: day.state == .today, stub: stub)
    }

    private var dayText: String { data.dayTotal.map { "\(data.dayNumber)日目 / \($0)日間" } ?? "\(data.dayNumber)日目" }

    // MARK: タブ(下線)・日

    private var tabs: some View {
        HStack(spacing: 0) {
            underlineTab("写真", on: true, badge: 0, action: nil)
            underlineTab("トーク", on: false, badge: data.unread) { LTHaptics.play(.select); onChat() }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1) }
        .accessibilityElement(children: .contain)
    }

    private func underlineTab(_ title: String, on: Bool, badge: Int, action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(title).font(LTFont.ui(17, weight: .heavy))
                    if badge > 0 { Text("\(min(99, badge))").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(.white).frame(minWidth: 22, minHeight: 22).background(LTColor.badge, in: Capsule()) }
                }
                .foregroundStyle(on ? Color.white : LTColor.ink2)
                Capsule().fill(on ? Color.white : .clear).frame(width: 36, height: 2.5)
            }
            .frame(maxWidth: .infinity).frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var dayChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(data.days) { d in
                    let f: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MM.dd"; return f }()
                    let st: TripDayChipV147.State = { switch d.state { case .opened: .opened; case .today: .today; case .tomorrow: .tomorrow; case .future: .later } }()
                    TripDayChipV147(day: d.number, date: f.string(from: d.date), state: st, selected: d.number == day.number) {
                        guard d.number != day.number else { return }
                        LTHaptics.play(.select); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { selected = d.number; showAll = false }
                    }
                }
            }
        }
    }

    // MARK: 日の 中身(23コマの 列は 出さない)

    @ViewBuilder private var content: some View {
        switch day.state {
        case .today: todayPanel
        case .opened: openedPanel
        case .tomorrow, .future: waitingPanel
        }
    }

    private var memberItems: [TripMemberV147] { data.members.map { .init(id: $0.profileID, name: $0.name, avatar: $0.avatar, isMe: $0.isMe, colorIndex: $0.index) } }
    private var shotCounts: [Int: Int] { Dictionary(grouping: day.photos, by: \.authorIndex).mapValues(\.count) }

    private func shots(for d: TripRoomV143Data.Day) -> [TripShotV147] {
        d.photos.sorted { $0.captured < $1.captured }.enumerated().map { i, p in
            // 気配は 端末の 中だけ。自分の 写真で 気配が 無い 時だけ 1回 作る(ほかの 人の 写真は 読まない)
            var grid = LatentStore.load(id: p.latentKey)
            if grid == nil, p.isMine, let dat = p.imageData ?? nil, let g = LatentGrid(imageData: dat) { grid = g; try? LatentStore.save(g, id: p.latentKey) }
            return TripShotV147(index: i, takenBy: p.author, isMine: p.isMine, takenAt: p.captured, place: p.place, latent: grid)
        }
    }

    private var todayPanel: some View {
        let used = day.photos.count
        let list = shots(for: day)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 18) {
                if list.isEmpty {
                    emptyPile
                } else {
                    TripDevelopingPileV147(shots: list, dateStamp: PinFormatV147.stamp(day.date), now: now, opensAt: data.nextOpen, introOnAppear: !introDone,
                                           onHint: { flash("長押しで、あなたの写真をのぞける") })
                }
                VStack(alignment: .leading, spacing: 10) {
                    if used > 0 {   // ひらく 物が ない 日は「9:00にひらく」と 言わない(Q8 ・ F-F-17)
                        HStack(spacing: 7) { Circle().fill(Color(hex6: 0xFF9A3C)).frame(width: 7, height: 7); Text(LTCopy.tripRoomOpensAt).font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2) }
                    }
                    (Text("\(used)").font(LTFont.display(48)).foregroundColor(.white) + Text(" / \(TripV143Rules.perDay)枚").font(LTFont.ui(15, weight: .heavy)).foregroundColor(LTColor.ink2))
                        .contentTransition(.numericText())
                    TripFilmBarV147(parts: barParts, capacity: TripV143Rules.perDay)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            }
            .padding(14).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { introDone = true } }
    }

    private var emptyPile: some View {
        RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.18), lineWidth: 1.2).frame(width: 82, height: 114).padding(.top, 16).padding(.leading, 12)
            .overlay { Text("まだ").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(LTColor.ink3).padding(.top, 16).padding(.leading, 12) }.frame(width: 106, height: 130, alignment: .topLeading)
    }

    private var barParts: [TripFilmBarV147.Part] {
        let counts = shotCounts
        return data.members.compactMap { m in
            guard let n = counts[m.index], n > 0 else { return nil }
            return .init(id: m.id, name: m.isMe ? "あなた" : m.name, count: n, color: TripFilmColorV147.of(m.index, isMe: m.isMe))
        }
    }

    private func openPerson(_ m: TripMemberV147) {
        guard !m.id.isEmpty else { return }
        if PeopleStoreV147.shared.person(m.id) == nil { PeopleStoreV147.shared.upsert(PersonV147(id: m.id, name: m.name, avatar: m.avatar, relation: .none)) }
        profileID = m.id
    }

    // ひらいた 日:Recap + グリッド
    private var openedPanel: some View {
        let list = day.photos.filter(\.developed)
        let shown = showAll ? list : Array(list.prefix(12))
        return VStack(alignment: .leading, spacing: 14) {
            if !list.isEmpty {
                Button { LTHaptics.play(.sheet); onRecap(day.number) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(day.number)日目のRecap").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.paperInk)
                            Text("みんなの\(list.count)枚で、自動でつくった").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.paperInk2)
                        }
                        Spacer()
                        Image(systemName: "play.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(LTColor.limeInk).frame(width: 44, height: 44).background(LTColor.lime, in: Circle())
                    }
                    .padding(.horizontal, 16).frame(height: 76).background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous))
                }.buttonStyle(PressShrinkStyle()).accessibilityLabel("\(day.number)日目のRecap。みんなの\(list.count)枚で、自動でつくった")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, p in
                        Button { LTHaptics.play(.select); onOpenPhoto(day.number, i) } label: { photoCell(p) }.buttonStyle(.plain)
                            .accessibilityLabel("\(p.author)が\(HomeV134Rules.clock(p.captured))に撮った写真")
                    }
                }
                if list.count > shown.count {
                    Button { LTHaptics.play(.tap); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { showAll = true } } label: {
                        Text("ぜんぶ見る(\(list.count)枚)").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 54)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1.2))
                    }.buttonStyle(PressShrinkStyle())
                }
            } else {
                emptyDay("この日の写真は、まだありません")
            }
        }
    }

    private func photoCell(_ p: TripRoomV143Data.Photo) -> some View {
        Group {
            if let img = V64Images.image(key: "trp\(p.id)", data: p.imageData, maxPixel: 320) { Image(uiImage: img).resizable().scaledToFill() }
            else { Color(hex6: 0x2A2A2E) }
        }
        .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
        .overlay(alignment: .bottomTrailing) { if let v = p.video { VideoBadge(durationMs: v.durationMs).padding(6) } }   // 段階40:アルバムの 動画は 印
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var waitingPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(TripV143Rules.waitingLine(day: day.date, now: now)).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white)
            TripFilmBarV147(parts: [], capacity: TripV143Rules.perDay)                       // 空の 帯だけ(コマの 列は 出さない)
            Text("1日\(TripV143Rules.perDay)枚までみんなで撮れて、次の朝9:00にまとめて見られます。").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
        }
        .padding(16).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .notYetLift(trigger: shake)
        .onTapGesture { NotYetV171.touch(); shake += 1 }                                     // F-Z-15:まだ ひらかない 日は 叱らない(knock)
        .accessibilityElement(children: .combine)
    }

    private func emptyDay(_ text: String) -> some View {
        Text(text).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.vertical, 40)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
