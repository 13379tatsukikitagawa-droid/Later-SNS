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
    struct Member: Identifiable { let id: String; var name: String; var avatar: UIImage?; var index: Int }
    struct Photo: Identifiable, Equatable {
        let id: String
        var captured: Date
        var author: String
        var authorIndex: Int
        var place: String?
        var imageData: Data?
        var developed: Bool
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
            .init(id: m.id.uuidString, name: m.id == myID ? "あなた" : m.name, avatar: m.profileImageData.flatMap { V64Images.image(key: "tm\(m.id)", data: $0, maxPixel: 96) }, index: i)
        }
        let index = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.index) })
        let dates = TripV143Rules.days(start: group.tripStart, end: group.tripEnd, created: group.creationDate, now: now, cal: cal)
        let photos = group.photos.sorted { $0.captureDate < $1.captureDate }
        let days: [TripRoomV143Data.Day] = dates.enumerated().map { i, d in
            let ps = photos.filter { cal.isDate($0.captureDate, inSameDayAs: d) }.map { p -> TripRoomV143Data.Photo in
                let owner = p.owner?.id.uuidString
                return .init(id: p.id.uuidString, captured: p.captureDate, author: p.owner.map { $0.id == myID ? "あなた" : $0.name } ?? (p.authorNameCache ?? "だれか"),
                             authorIndex: owner.flatMap { index[$0] } ?? 1, place: p.locationName, imageData: p.imageData,
                             developed: PhotoDevelop.isDeveloped(takenAt: p.captureDate, now: now, calendar: cal))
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: Int?
    @State private var showAll = false
    @State private var shake = 0

    private var cal: Calendar { .current }
    private var now: Date { Date() }
    private var day: TripRoomV143Data.Day { data.days.first { $0.number == (selected ?? data.dayNumber) } ?? data.days.first ?? .init(number: 1, date: now, state: .today, photos: []) }
    private var today: TripRoomV143Data.Day? { data.days.first { $0.state == .today } }

    var body: some View {
        ZStack(alignment: .top) {
            LTColor.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar.padding(.horizontal, 16).padding(.top, 8)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        titlePaper.padding(.horizontal, 14).padding(.top, 12)
                        tabs.padding(.horizontal, 14).padding(.top, 12)
                        dayChips.padding(.horizontal, 14).padding(.top, 12)
                        content.padding(.horizontal, 14).padding(.top, 12)
                        members.padding(.horizontal, 14).padding(.top, 28)
                        Color.clear.frame(height: 60)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: 上

    private var topBar: some View {
        HStack(spacing: 10) {
            circle("chevron.left", "もどる") { LTHaptics.play(.tap); onClose() }
            Spacer()
            Text(data.name).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            circle("qrcode", "このTripのQR") { LTHaptics.play(.sheet); onQR() }
            Menu {
                Button { onSettings() } label: { Label("Tripの名前", systemImage: "pencil") }
                Button { onInvite() } label: { Label("メンバーを追加", systemImage: "person.badge.plus") }
                Button { onRecap(nil) } label: { Label("Recapを見る", systemImage: "play.rectangle") }
                Button { onSettings() } label: { Label("このTripの通知をオフ", systemImage: "bell.slash") }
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

    // MARK: 見出しの 紙

    private var titlePaper: some View {
        let f = DateFormatter(); f.dateFormat = "M.d"
        return HStack(alignment: .center, spacing: 12) {
            Text(data.destCode).font(LTFont.display(64)).foregroundStyle(LTColor.paperInk)
            VStack(alignment: .leading, spacing: 2) {
                Text(data.name).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.7)
                if let s = data.start, let e = data.end {
                    Text("\(f.string(from: s)) → \(f.string(from: e))").font(LTFont.display(22)).foregroundStyle(LTColor.paperInk2)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                Circle().fill(LTColor.lime).frame(width: 9, height: 9)
                Text(dayText).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            }.padding(.horizontal, 14).frame(height: 36).background(Color(hex6: 0x111111), in: Capsule())
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var dayText: String { data.dayTotal.map { "\(data.dayNumber)日目 / \($0)日間" } ?? "\(data.dayNumber)日目" }

    // MARK: タブ ・ 日

    private var tabs: some View {
        HStack(spacing: 0) {
            tab("写真", on: true, badge: 0)
            tab("トーク", on: false, badge: data.unread) { LTHaptics.play(.select); onChat() }
        }
        .padding(4).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func tab(_ title: String, on: Bool, badge: Int, action: (() -> Void)? = nil) -> some View {
        Button { action?() } label: {
            HStack(spacing: 8) {
                Text(title).font(LTFont.ui(17, weight: .heavy))
                if badge > 0 { Text("\(min(99, badge))").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(.white).frame(minWidth: 22, minHeight: 22).background(LTColor.badge, in: Capsule()) }
            }
            .foregroundStyle(on ? LTColor.limeInk : LTColor.ink2).frame(maxWidth: .infinity).frame(height: 48)
            .background(on ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }.buttonStyle(.plain).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var dayChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(data.days) { d in
                    let on = d.number == day.number
                    Button { guard d.number != day.number else { return }; LTHaptics.play(.select); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { selected = d.number; showAll = false } } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(d.number)日目").font(LTFont.ui(17, weight: .heavy))
                            Text(TripV143Rules.chipSub(day: d.date, now: now)).font(LTFont.ui(12.5, weight: .semibold))
                        }
                        .foregroundStyle(on ? LTColor.limeInk : .white).padding(.horizontal, 14).frame(minWidth: 112, minHeight: 64, alignment: .leading)
                        .background(on ? Color(hex6: 0xF4F4F6) : LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? .clear : LTColor.hairline2, lineWidth: 1))
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    // MARK: 日の 中身

    @ViewBuilder private var content: some View {
        switch day.state {
        case .today: todayPanel
        case .opened: openedPanel
        case .tomorrow, .future: waitingPanel
        }
    }

    private var todayPanel: some View {
        let shots = day.photos.count
        let left = TripV143Rules.remaining(shots: shots)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .lastTextBaseline) {
                    Text("\(shots)").font(LTFont.display(64)).foregroundStyle(.white).contentTransition(.numericText())
                    Text("/ \(TripV143Rules.perDay)枚").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.ink2)
                    Spacer()
                    (Text("あと").foregroundColor(LTColor.ink2) + Text("\(left)").foregroundColor(LTColor.lime).font(LTFont.display(24)) + Text("枚撮れる").foregroundColor(LTColor.ink2))
                        .font(LTFont.ui(15, weight: .heavy)).accessibilityLabel("あと\(left)枚撮れる")
                }
                filmGrid(photos: day.photos)
                shooters
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1).overlay(Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundColor(Color.white.opacity(0.2)))
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("みんなの写真がひらくまで").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        Text(timerInterval: now...max(data.nextOpen, now.addingTimeInterval(1)), countsDown: true).font(LTFont.display(44)).monospacedDigit().foregroundStyle(.white)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("あしたの").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        Text("9:00").font(LTFont.display(36)).foregroundStyle(.white)
                    }
                }
            }
            .padding(16).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
            Button { LTHaptics.play(.tap); onShoot() } label: {
                HStack(spacing: 10) { Image(systemName: "camera"); Text("\(data.name)のフィルムで撮る").lineLimit(1).minimumScaleFactor(0.7) }
                    .font(LTFont.ui(19, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 62)
                    .background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button + 6, style: .continuous))
                    .shadow(color: LTColor.lime.opacity(0.4), radius: 14, y: 8)
            }.buttonStyle(PressShrinkStyle())
        }
    }

    /// 23こまの フィルム。撮った こまは ミルク色 + 撮った 人の 頭文字(中身は 見せない)
    private func filmGrid(photos: [TripRoomV143Data.Photo]) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 12)
        let sorted = photos.sorted { $0.captured < $1.captured }
        return LazyVGrid(columns: cols, spacing: 6) {
            ForEach(0..<TripV143Rules.perDay, id: \.self) { i in
                if i < sorted.count {
                    let p = sorted[i]
                    let c = TripV143Rules.initialColor(p.authorIndex)
                    Text(String(p.author.prefix(1))).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(c)
                        .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit)
                        .background(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(alignment: .bottom) { Rectangle().fill(c).frame(height: 3).clipShape(RoundedRectangle(cornerRadius: 1.5)) }
                } else {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                        .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit)
                }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("フィルム。\(photos.count)枚撮影ずみ。あと\(TripV143Rules.remaining(shots: photos.count))枚撮れる")
    }

    /// だれが 何枚(小さい 表示)
    private var shooters: some View {
        let counts = Dictionary(grouping: day.photos, by: \.authorIndex).mapValues(\.count)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(data.members) { m in
                    if let n = counts[m.index], n > 0 {
                        HStack(spacing: 6) {
                            face(m, 26)
                            Text("\(m.name) \(n)").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        }
                    }
                }
            }
        }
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
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var waitingPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(TripV143Rules.waitingLine(day: day.date, now: now)).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 12), spacing: 6) {
                ForEach(0..<TripV143Rules.perDay, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1).frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit)
                }
            }
            Text("1日\(TripV143Rules.perDay)枚までみんなで撮れて、次の朝9:00にまとめて見られます。").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2)
        }
        .padding(16).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .onTapGesture { LTHaptics.play(.warning); shake += 1 }
        .accessibilityElement(children: .combine)
    }

    private func emptyDay(_ text: String) -> some View {
        Text(text).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.vertical, 40)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: メンバー

    private var members: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("メンバー").font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white)
                Text("\(data.members.count)人").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2)
                Spacer()
                Button { LTHaptics.play(.sheet); onInvite() } label: {
                    HStack(spacing: 6) { Image(systemName: "person.badge.plus"); Text("追加") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 18).frame(height: 48).background(LTColor.surface3, in: Capsule())
                }.buttonStyle(PressShrinkStyle())
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(data.members) { m in
                        VStack(spacing: 6) { face(m, 58); Text(m.name).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1) }.frame(width: 64)
                    }
                    Button { LTHaptics.play(.sheet); onInvite() } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(LTColor.lime).frame(width: 58, height: 58)
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1.2))
                            Text("追加").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        }.frame(width: 64)
                    }.buttonStyle(.plain).accessibilityLabel("メンバーを追加")
                }
            }
        }
    }

    private func face(_ m: TripRoomV143Data.Member, _ size: CGFloat) -> some View {
        ZStack {
            if let a = m.avatar { Image(uiImage: a).resizable().scaledToFill() }
            else {
                Circle().fill(HomeV134Parts.color(m.name)).overlay(Text(String(m.name.prefix(1))).font(LTFont.ui(size * 0.42, weight: .heavy)).foregroundStyle(.white))
            }
        }.frame(width: size, height: size).clipShape(Circle())
    }
}
