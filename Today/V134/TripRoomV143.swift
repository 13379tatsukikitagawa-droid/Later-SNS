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
        let f = TripRoomFormatS63.monthDay
        let tail: String
        switch state(of: day, now: now, cal: cal) { case .opened: tail = String(localized: "ひらいた"); case .today: tail = String(localized: "きょう"); case .tomorrow: tail = String(localized: "あした"); case .future: tail = String(localized: "まだ") }
        return f.string(from: day) + LTCopy.s54Sep + tail
    }

    /// あと n 枚 撮れる(0 以下は 0)
    static func remaining(shots: Int) -> Int { max(0, perDay - shots) }

    /// 待つ カードの 文言
    static func waitingLine(day: Date, now: Date, cal: Calendar = .current) -> String {
        let f = TripRoomFormatS63.monthDay
        return state(of: day, now: now, cal: cal) == .tomorrow ? String(localized: "あしたの9:00から撮れる") : String(localized: "\(f.string(from: day))の9:00から撮れる")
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
    /// 段階58:下の トークの バーの 1行(最後の ことば)。nil = まだ 何も ない
    struct LastChat: Equatable { var name: String; var text: String }
    var lastChat: LastChat? = nil
}

@MainActor
enum TripRoomV143Builder {
    static func data(group: LaterGroup, me: UserProfile?, now: Date, unread: Int, lastChat: TripRoomV143Data.LastChat? = nil, cal: Calendar = .current) -> TripRoomV143Data {
        let myID = me?.id
        // 自分が 先頭(頭文字の 色 = 自分が 緑)
        var ordered = group.members.sorted { $0.name < $1.name }
        if let myID, let i = ordered.firstIndex(where: { $0.id == myID }) { let m = ordered.remove(at: i); ordered.insert(m, at: 0) }
        let members: [TripRoomV143Data.Member] = ordered.enumerated().map { i, m in
            .init(id: m.id.uuidString, name: m.id == myID ? String(localized: "あなた") : m.name, avatar: m.profileImageData.flatMap { V64Images.image(key: "tm\(m.id)", data: $0, maxPixel: 96) }, index: i,
                  profileID: m.cloudKitUserRecordName ?? "", isMe: m.id == myID)
        }
        let index = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.index) })
        // 段階63:Trip カメラの 1枚は owner が ない。撮った 人は CloudKit の 名前 ・ 自分の 分は 端末の 記録で 見る
        let recordIndex = Dictionary(ordered.enumerated().compactMap { i, m in m.cloudKitUserRecordName.map { ($0, i) } }, uniquingKeysWith: { a, _ in a })
        let myRecord = me?.cloudKitUserRecordName ?? CloudKitManager.current?.currentUserRecordName
        let ledger = TripShotLedgerS63.ids
        let dates = TripV143Rules.days(start: group.tripStart, end: group.tripEnd, created: group.creationDate, now: now, cal: cal)
        let photos = group.photos.sorted { $0.captureDate < $1.captureDate }
        let days: [TripRoomV143Data.Day] = dates.enumerated().map { i, d in
            let ps = photos.filter { cal.isDate($0.captureDate, inSameDayAs: d) }.map { p -> TripRoomV143Data.Photo in
                let owner = p.owner
                let developed = PhotoDevelop.isDeveloped(takenAt: p.captureDate, now: now, calendar: cal)
                let mine = TripCameraRulesS63.isMine(ownerID: owner?.id, authorRecord: p.authorCloudKitUserRecordName, photoID: p.id, myID: myID, myRecord: myRecord, ledger: ledger)
                let who = owner.flatMap { index[$0.id.uuidString] } ?? p.authorCloudKitUserRecordName.flatMap { recordIndex[$0] }
                // v147 S12:写真・サムネイルは 9:00 まで 読まない(ひらいた 写真だけ データを 持つ)
                return .init(id: p.id.uuidString, captured: p.captureDate, author: mine ? String(localized: "あなた") : (owner?.name ?? p.authorNameCache ?? String(localized: "だれか")),
                             authorIndex: mine ? 0 : (who ?? 1), place: p.locationName, imageData: developed ? p.imageData : nil,
                             developed: developed, latentKey: LatentKey.of(p), isMine: mine,
                             video: developed ? ShotVideoSource.laterPhoto(p) : nil)
            }
            return .init(number: i + 1, date: d, state: TripV143Rules.state(of: d, now: now, cal: cal), photos: ps)
        }
        let today = days.first { $0.state == .today }?.number ?? (days.last { $0.state == .opened }?.number ?? 1)
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let next = nine > now ? nine : (cal.date(byAdding: .day, value: 1, to: nine) ?? nine.addingTimeInterval(86400))
        return .init(id: group.id, name: group.name, code: TripV143Rules.code(name: group.name, id: group.id), destCode: TripV143Rules.destinationCode(group.name),
                     start: group.tripStart, end: group.tripEnd, dayTotal: group.tripEnd == nil ? nil : dates.count, dayNumber: today,
                     members: members, days: days, unread: unread, nextOpen: next, lastChat: lastChat)
    }
}

// MARK: - 画面

/// 段階58:部屋の 決まり(テストで 見る)
enum TripRoomV58Rules {
    /// 「…」の 行(押した 物と 起きる 事を 1対1 に)
    enum MenuItem: CaseIterable { case settings, invite, recap, leave }
    static let menu: [MenuItem] = MenuItem.allCases
    /// 下の トークの バーの 2行目(最後の ことば。なければ さそう 1行)
    static func chatLine(_ last: TripRoomV143Data.LastChat?) -> String {
        guard let last, !last.text.isEmpty else { return LTCopy.s58RoomChatEmpty }
        return last.name + ":" + last.text
    }
    /// アルバムは チェキ 2列(写真だけ 傾ける ・ 1枚ごとに ±1.5°)
    static let albumColumns = 2
    static func albumTilt(_ index: Int) -> Double { index % 2 == 0 ? -1.5 : 1.5 }
}

struct TripRoomV143View: View {
    var data: TripRoomV143Data
    var onClose: () -> Void = {}
    /// 段階63:nil = 「Trip で 撮る」を 出さない(Trip カメラの アルバムの ページ ・ 撮る のは 窓の シャッター)
    var onShoot: (() -> Void)? = nil
    var onChat: () -> Void = {}
    /// メンバーを 追加 = この Trip の QR(新しい 全画面の QR)
    var onInvite: () -> Void = {}
    var onSettings: () -> Void = {}
    /// ぬける(長押しの 確認 → パスが やぶれる)
    var onLeave: () -> Void = {}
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
    /// 撮れる 日だけ レンズを 出す
    private var canShoot: Bool { day.state == .today }

    var body: some View {
        ZStack(alignment: .top) {
            LTColor.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar.padding(.horizontal, 12).padding(.top, 4)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        LTEveryMinute { minute in ticket(now: minute).padding(.horizontal, 14).padding(.top, 12) }      // 段階68:TimelineView を 使わない
                        dayChips.padding(.horizontal, 14).padding(.top, 18)
                        content.padding(.horizontal, 14).padding(.top, 12)
                        TripMemberRowV147(members: memberItems, shotsToday: canShoot ? shotCounts : nil, onAdd: onInvite, onOpenMe: onOpenMyProfile, onOpenPerson: openPerson)
                            .accessibilityElement(children: .contain).accessibilityIdentifier("trip.room.members")
                            .padding(.top, 26)
                    }
                    .padding(.bottom, 16)
                }
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 70 } action: { _, v in withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { scrolled = v } }
                // 段階58:下は トークの バー 1本 + 撮る # を 並べる(中身の 上に 重ねない ・ スクロールは この 上で 止まる)
                .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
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
        HStack(spacing: 4) {
            LTBackButton { onClose() }
            Spacer()
            Text(data.name).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7).opacity(scrolled ? 1 : 0)
                .accessibilityHidden(!scrolled)
            Spacer()
            LTCircleButton(systemImage: "qrcode", label: LTCopy.s58PassQrA11y(name: data.name), haptic: .sheet) { onQR() }
            Menu {
                ForEach(TripRoomV58Rules.menu, id: \.self) { item in menuRow(item) }
            } label: {
                Image(systemName: "ellipsis").font(LTFont.fixed(LTCircleButton.iconSize(LTCircleButton.defaultSize), weight: .bold)).foregroundStyle(LTColor.ink)
                    .frame(width: LTCircleButton.defaultSize, height: LTCircleButton.defaultSize)
                    .background(Color.white.opacity(0.1), in: Circle()).overlay(Circle().strokeBorder(LTColor.hairline, lineWidth: 1))
                    .frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).contentShape(Circle())
            }
            .accessibilityLabel(LTCopy.s58RoomMenuA11y)
        }
    }

    /// 段階58:押した 物と 起きる 事を 1対1 に(前は 3つの 行が ぜんぶ 設定を ひらいた)
    @ViewBuilder private func menuRow(_ item: TripRoomV58Rules.MenuItem) -> some View {
        switch item {
        case .settings: Button { onSettings() } label: { Label(LTCopy.s58RoomMenuSettings, systemImage: "slider.horizontal.3") }
        case .invite: Button { onInvite() } label: { Label(LTCopy.s58RoomMenuInvite, systemImage: "person.badge.plus") }
        case .recap: Button { onRecap(nil) } label: { Label(LTCopy.s58RoomMenuRecap, systemImage: "play.rectangle") }
        case .leave: Button(role: .destructive) { onLeave() } label: { Label(LTCopy.s58RoomMenuLeave, systemImage: "rectangle.portrait.and.arrow.right") }
        }
    }

    // MARK: 下の バー(トーク 1本 + 撮る #)

    private var bottomBar: some View {
        HStack(spacing: 12) {
            chatBar
            if canShoot, let onShoot {
                TripLensButtonV147(dest: data.name, left: TripV143Rules.remaining(shots: day.photos.count), action: { onShoot() },
                                   onFull: { flash(String(localized: "きょうの\(TripV143Rules.perDay)枚は、撮りきりました。あしたの9:00から、また撮れる")) })
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 8)
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: LTColor.bg.opacity(0), location: 0), .init(color: LTColor.bg.opacity(0.92), location: 0.5)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
        }
    }

    /// v129:下に チャットの バー 1本(最後の ことば ・ 未読)。押すと トーク
    private var chatBar: some View {
        let line = TripRoomV58Rules.chatLine(data.lastChat)
        return Button { onChat() } label: {
            HStack(spacing: 12) {
                Image(systemName: "bubble.left.and.bubble.right.fill").font(LTFont.fixed(17, weight: .semibold)).foregroundStyle(LTColor.ink)
                    .frame(width: 36, height: 36).background(Color.white.opacity(0.1), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(LTCopy.s58RoomChatTitle).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                    Text(line).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1)
                }
                Spacer(minLength: 4)
                if data.unread > 0 {
                    Text("\(min(99, data.unread))").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink).monospacedDigit()
                        .padding(.horizontal, 7).frame(minWidth: 24, minHeight: 24).background(LTColor.badge, in: Capsule())
                        .contentTransition(.numericText())
                }
                Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink2)
            }
            .padding(.leading, 10).padding(.trailing, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .ltGlass(in: Capsule(), interactive: true)
            .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button, haptic: .select))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([LTCopy.s58RoomChatA11y, line, data.unread > 0 ? LTCopy.s58RoomChatUnread(n: "\(data.unread)") : nil].compactMap { $0 }.joined(separator: "。"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("trip.room.chatBar")
    }

    // MARK: チケット(共通の TripPass ・ 半券に ひらくまで)

    private var tripStarted: Bool { data.days.first.map { $0.state != .tomorrow && $0.state != .future } ?? true }
    private var allOpened: Bool { !data.days.isEmpty && data.days.allSatisfy { $0.state == .opened } }

    private func ticket(now: Date) -> some View {
        let f = TripRoomFormatS63.monthDayPadded
        let range = (data.start != nil && data.end != nil) ? "\(f.string(from: data.start!)) → \(f.string(from: data.end!))" : ""
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let prev = nine > now ? (cal.date(byAdding: .day, value: -1, to: nine) ?? nine) : nine
        let span = max(1, data.nextOpen.timeIntervalSince(prev))
        let stub: TripTicketV147.Stub
        if allOpened { stub = .finished(total: data.days.reduce(0) { $0 + $1.photos.count }) }
        else if !tripStarted, let s = data.start {
            let days = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: s)).day ?? 1)
            stub = .startsIn(days: days, date: f.string(from: s))
        } else { stub = .opensIn(max(0, data.nextOpen.timeIntervalSince(now)), progress: min(1, max(0, now.timeIntervalSince(prev) / span))) }
        return TripTicketV147(code: data.destCode, dest: data.name, range: range, status: dayText, live: day.state == .today, stub: stub)
    }

    private var dayText: String { data.dayTotal.map { LTCopy.s58PassDayOf(day: "\(data.dayNumber)", total: "\($0)") } ?? LTCopy.s58PassDay(day: "\(data.dayNumber)") }

    // MARK: 日

    private var dayChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(data.days) { d in
                    let f = TripRoomFormatS63.monthDayPadded
                    let st: TripDayChipV147.State = { switch d.state { case .opened: .opened; case .today: .today; case .tomorrow: .tomorrow; case .future: .later } }()
                    TripDayChipV147(day: d.number, date: f.string(from: d.date), state: st, selected: d.number == day.number) {
                        guard d.number != day.number else { return }
                        LTHaptics.play(.select); withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { selected = d.number; showAll = false }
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
            // 段階63:読んだ 気配は 覚えて おく(描くたびに ディスクを 読まない)
            var grid = TripLatentCacheS63.grid(p.latentKey)
            if grid == nil, p.isMine, let dat = p.imageData ?? nil, let g = LatentGrid(imageData: dat) { grid = g; try? LatentStore.save(g, id: p.latentKey); TripLatentCacheS63.store(g, key: p.latentKey) }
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
                                           onHint: { flash(String(localized: "長押しで、あなたの写真をのぞける")) })
                }
                VStack(alignment: .leading, spacing: 10) {
                    if used > 0 {   // ひらく 物が ない 日は「9:00にひらく」と 言わない(Q8 ・ F-F-17)
                        HStack(spacing: 7) { Circle().fill(LTColor.ink2).frame(width: 7, height: 7); Text(LTCopy.tripRoomOpensAt).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2) }
                    }
                    (Text("\(used)").font(LTFont.display(48)).foregroundColor(LTColor.ink) + Text(" / \(TripV143Rules.perDay)枚").font(LTFont.ui(15, weight: .heavy)).foregroundColor(LTColor.ink2))
                        .contentTransition(.numericText())
                    TripFilmBarV147(parts: barParts, capacity: TripV143Rules.perDay)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            }
            .padding(14).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { introDone = true } }
    }

    /// まだ 1枚も ない 日:点線の 枠(共通の 空の コマ)
    private var emptyPile: some View {
        LTEmptySlot(number: nil, cornerRadius: 4) { Text(LTCopy.s58RoomPileEmpty).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2) }
            .frame(width: 82, height: 114).padding(.top, 8).padding(.leading, 8)
            .frame(width: 106, height: 130, alignment: .topLeading)
            .accessibilityLabel(LTCopy.s58RoomPileEmpty)
    }

    private var barParts: [TripFilmBarV147.Part] {
        let counts = shotCounts
        return data.members.compactMap { m in
            guard let n = counts[m.index], n > 0 else { return nil }
            return .init(id: m.id, name: m.isMe ? String(localized: "あなた") : m.name, count: n, color: TripFilmColorV147.of(m.index, isMe: m.isMe))
        }
    }

    private func openPerson(_ m: TripMemberV147) {
        guard !m.id.isEmpty else { return }
        if PeopleStoreV147.shared.person(m.id) == nil { PeopleStoreV147.shared.upsert(PersonV147(id: m.id, name: m.name, avatar: m.avatar, relation: .none)) }
        profileID = m.id
    }

    // ひらいた 日:Recap + アルバム(チェキ 2列 ・ v132)
    private var openedPanel: some View {
        let list = day.photos.filter(\.developed)
        let shown = showAll ? list : Array(list.prefix(8))
        return VStack(alignment: .leading, spacing: 14) {
            if !list.isEmpty {
                Button { onRecap(day.number) } label: {
                    TripPass(size: .small, code: "Recap", name: LTCopy.s58PassDay(day: "\(day.number)"), showsLabel: false) {
                        HStack(spacing: 12) {
                            Text("みんなの\(list.count)枚で、自動でつくった").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.paperInk2).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 4)
                            Image(systemName: "play.fill").font(LTFont.fixed(15, weight: .bold)).foregroundStyle(LTColor.ink).frame(width: 40, height: 40).background(LTColor.paperInk, in: Circle())
                        }
                    }
                }.buttonStyle(.lt(.card, haptic: .sheet)).accessibilityLabel("\(day.number)日目のRecap。みんなの\(list.count)枚で、自動でつくった")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: TripRoomV58Rules.albumColumns), spacing: 18) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, p in
                        Button { onOpenPhoto(day.number, i) } label: { photoCell(p, index: i) }.buttonStyle(.lt(.card, haptic: .select))
                            .accessibilityLabel("\(p.author)が\(HomeV134Rules.clock(p.captured))に撮った写真")
                    }
                }
                .padding(.horizontal, 4)
                if list.count > shown.count {
                    PrimaryButton(title: String(localized: "ぜんぶ見る(\(list.count)枚)"), kind: .gray) { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { showAll = true } }
                }
            } else {
                emptyDay(String(localized: "この日の写真は、まだありません"))
            }
        }
    }

    private func photoCell(_ p: TripRoomV143Data.Photo, index: Int) -> some View {
        ChekiFrame(caption: p.author, captionSize: 15, tilt: TripRoomV58Rules.albumTilt(index)) {
            Group {
                if let img = V64Images.image(key: "trp\(p.id)", data: p.imageData, maxPixel: 420) { Image(uiImage: img).resizable().scaledToFill() }
                else { LTColor.surface3 }
            }
            .overlay(alignment: .bottomTrailing) { if let v = p.video { VideoBadge(durationMs: v.durationMs).padding(6) } }   // 段階40:アルバムの 動画は 印
        }
    }

    private var waitingPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(TripV143Rules.waitingLine(day: day.date, now: now)).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(LTColor.ink)
            TripFilmBarV147(parts: [], capacity: TripV143Rules.perDay)                       // 空の 帯だけ(コマの 列は 出さない)
            Text("1日\(TripV143Rules.perDay)枚までみんなで撮れて、次の朝9:00にまとめて見られます。").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
        }
        .padding(16).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .notYetLift(trigger: shake)
        .onTapGesture { NotYetV171.touch(); shake += 1 }                                     // F-Z-15:まだ ひらかない 日は 叱らない(knock)
        .accessibilityElement(children: .combine)
    }

    private func emptyDay(_ text: String) -> some View {
        LTEmpty(text: text, systemImage: "photo.on.rectangle")
    }
}
