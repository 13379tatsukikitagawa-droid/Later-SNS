import SwiftUI
import SwiftData

// v143 Phase 5:Profile(見本 60〜63・66・67)。
// 上:⌄・@ID・歯車。丸い 写真 + 名前 + @ID · 〇年〇月から + タグ(# だけ 色)。[編集][プロフィールを送る][QR]。
// 「見ないで待った」の 数字 → 月の カレンダー(日曜はじまり・前の月 / 次の月)。日を タップで 日の シート。
// 7日以内の 日は 3枚から「1年のこす 1枚」を えらべる(7日で 消える。のこした 1枚だけ 1年)。連続記録の 数字は 出さない。

struct ProfileDayInfoV143 {
    /// locked:撮った けれど まだ ひらいて いない 日(F-E-05。Home と 同じ 鍵・押すと「1枚撮るとひらく」)
    enum Kind: Equatable { case photo, empty, today, future, locked }
    var kind: Kind
    var cover: UIImage? = nil
    var count = 0
    var kept = false
    /// locked の 時の 1行(OwnReveal の 状態から。夜は「9:00のあと、1枚撮るとひらく」・現像中は「9:00にひらく」)
    var note: String? = nil
    var lockedLine: String { note ?? ProfileRevealRulesV170.lockedNote }
    /// 段階40:表紙が 動画(マスに ▶ の 印)。videoMs = 長さ(のこした 写しは わからない ので nil)
    var isVideo = false
    var videoMs: Int? = nil
}

/// F-E-05:まだ ひらいて いない 日の マス(ミルクの 膜 + 鍵)。今日の 7 Days の カードと 同じ 色
struct LockedDayFaceV170: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom)
            Image(systemName: "lock.fill").font(LTFont.fixed(12, weight: .semibold)).foregroundStyle(LTColor.paperInk2)
        }.accessibilityHidden(true)
    }
}

enum ProfileCalendarRulesV143 {
    /// 日曜はじまりの 月の マス(先頭の 空きは nil)
    static func cells(of month: Date, cal: Calendar = .current) -> [Date?] {
        guard let first = cal.date(from: cal.dateComponents([.year, .month], from: month)),
              let range = cal.range(of: .day, in: .month, for: first) else { return [] }
        let offset = cal.component(.weekday, from: first) - 1   // 日 = 0 … 土 = 6
        var out: [Date?] = Array(repeating: nil, count: offset)
        out += range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: first) }
        return out
    }

    static func title(_ month: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.dateFormat = "MMMM"
        return f.string(from: month).uppercased()
    }

    static func shift(_ month: Date, by n: Int, cal: Calendar = .current) -> Date { cal.date(byAdding: .month, value: n, to: month) ?? month }

    /// 「あと3日で消えます」。7日より 前 / きょう は nil
    static func daysLeft(day: Date, now: Date, cal: Calendar = .current) -> Int? {
        let age = cal.dateComponents([.day], from: cal.startOfDay(for: day), to: cal.startOfDay(for: now)).day ?? 99
        return (1...6).contains(age) ? 7 - age : nil
    }

    static func dayTitle(_ day: Date) -> String {
        let f = DateFormatter(); f.locale = LTLang.locale; f.dateFormat = LTLang.isEnglish ? "EEE, MMM d" : "M月d日(E)"
        return f.string(from: day)
    }
}

struct ProfileV143View: View {
    var data: ProfileV82Data
    var dayInfo: (Date) -> ProfileDayInfoV143
    var onBack: () -> Void = {}
    var onSettings: () -> Void = {}
    var onEdit: () -> Void = {}
    var onShare: () -> Void = {}
    var onQR: () -> Void = {}
    /// v165:自動で ついた ID(later_xxxxxxxx)の ままの 時の「ID を決めよう」
    var onChooseID: () -> Void = {}
    var onCopyID: () -> Void = {}
    var onDay: (Date) -> Void = { _ in }
    var onFriends: () -> Void = {}
    /// 右上の［友だち］(BeReal と 同じ 場所 ・ 歯車と 1つの カプセル)。friendsDot = 来た 申請が ある(赤い 点)
    var onOpenFriends: () -> Void = {}
    var friendsDot = false
    var onDevelop: () -> Void = {}
    /// v149 P1:SCAN(QR の読み取り)・写真を かえる・写真を かえて 保存した 直後だけ true(現像)
    var onScan: () -> Void = {}
    var onPhoto: () -> Void = {}
    var onRecap: () -> Void = {}        // TODO(phase4):Recap 2026 の ストーリー
    var developing = false
    /// v161:カバーを かえて 保存した 時に +1(カバーの 現像)
    var coverDevelopToken = 0
    /// DEBUG の 確認用:この 位置まで スクロールして 見せる(`-debugScrollY 380`)
    var debugScrollY: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
    @State private var shown = false
    @State private var note: String?
    @State private var scrollY: CGFloat = 0
    @State private var idBottom: CGFloat = 9999
    @State private var showMemories = false
    @State private var newFriendIDs: Set<String> = FriendAnnounceStoreV165.newUIDs()        // v165b:新しい 友だち(NEW)
    @State private var scrollPos = ScrollPosition()
    @Query private var profiles: [UserProfile]

    private var cal: Calendar { .current }
    private let weekdays = [String(localized: "日"), String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土")]
    /// v144 F3:まん中の @ID は 210pt スクロールした 時だけ(名前の 下と 二重に しない)
    /// v148 S5:ページの @ID の 下の はしが バー(104pt)より 上に 行ったら 上に @ID を 出す(名前・@ID が 2重に 見えない)
    /// v149 P1:@ID は ページに 出さず、上の バーの まん中に いつも 出す(v148 の「バーに 入ってから」は やめた)
    private var showsHandleInBar: Bool { true }
    /// v161:カバーの 下はしの 150pt 手前を すぎたら 上に @ID と 黒い 帯(それまでは 写真の 上の ガラスの ボタン)
    private var barShown: Bool { CoverRulesV161.isPast(scrollY: scrollY) }

    var body: some View {
        ZStack(alignment: .top) {
            LTColor.bg.ignoresSafeArea()
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ProfileHeadV149(model: coverModel, scrollY: scrollY, developToken: coverDevelopToken,
                                    onPhoto: onPhoto, onQR: onQR, onEdit: onEdit, onShare: onShare, onScan: onScan)
                    if AutoHandleV165.isAuto(data.username) {
                        Button { LTHaptics.play(.tap); onChooseID() } label: {
                            HStack(spacing: 6) {
                                Text("@").font(LTFont.stamp(11))
                                Text("IDを決めよう").font(LTFont.ui(12, weight: .heavy))
                            }
                            .foregroundStyle(LTColor.lime).padding(.horizontal, 12).frame(minHeight: 44)
                            .overlay(Capsule().strokeBorder(LTColor.lime.opacity(0.5), lineWidth: 1).frame(height: 30))
                        }
                        .buttonStyle(.ltPlain).padding(.top, 6)
                        .accessibilityLabel("IDを決めよう。友だちがさがす時に使うIDです")
                    }
                    let friends = PeopleStoreV147.shared.friends
                    if !friends.isEmpty { FriendsEntryPillV147(friends: friends, newIDs: newFriendIDs, action: { FriendAnnounceStoreV165.clearNew(); newFriendIDs = []; onFriends() }).padding(.top, 14) }
                    RecapEntryV152(onOpen: onRecap).padding(.top, 14)          // v152:12.31 9:00 まで 閉じている
                    MyPinsSectionV147(me: data.recordName ?? data.username, meRecordName: data.recordName, meUserID: UserProfile.current(from: profiles)?.id.uuidString ?? "")
                    SectionHeadV148(title: "Memories", note: String(localized: "自分だけ"))
                    MemoriesStripV148(dayInfo: dayInfo, monthWord: String(localized: "\(Self.monthWord(data.waitedMonth))、\(HomeV134Rules.waitedText(seconds: TimeInterval(data.waitedHours) * 3600))"), onDay: onDay, onDevelop: onDevelop, onAll: { showMemories = true },
                                      onLocked: { flash($0.lockedLine) })
                    Color.clear.frame(height: 50)
                }
            }
            .ignoresSafeArea(edges: .top)                                                  // v161:カバーは 時計の 裏まで
            .scrollPosition($scrollPos)
            .onAppear { if let y = debugScrollY { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { scrollPos.scrollTo(y: y) } } }
            .onAppear { newFriendIDs = FriendAnnounceStoreV165.newUIDs() }
            .onReceive(NotificationCenter.default.publisher(for: .lattagFriendAnnounce)) { _ in newFriendIDs = FriendAnnounceStoreV165.newUIDs() }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, v in scrollY = v }     // 上に 引くと マイナス(カバーが のびる)
            topBar
            if let note { Text(note).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 110).transition(.opacity) }
        }
        .preferredColorScheme(.dark)
        .onAppear { withAnimation(.easeOut(duration: 0.5)) { shown = true } }
        .sheet(isPresented: $showMemories) { memoriesSheet.presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet) }
    }

    /// 「Memories」シート:月の カレンダー・見ないで 待った 時間・7 Days(前の プロフィールの 下半分を そのまま 移した)
    private var memoriesSheet: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack { DisplayTitle(text: "Memories", size: 44); Spacer() }.padding(.horizontal, 20).padding(.top, 24)
                waited.padding(.horizontal, 16).padding(.top, 18)
                calendar.padding(.horizontal, 12).padding(.top, 30)
                sevenDays.padding(.top, 30)
                Color.clear.frame(height: 40)
            }
        }
        .overlay(alignment: .top) {                                          // シートの 中でも 1行を 見せる(F-E-05 の「1枚撮るとひらく」など)
            if let note { Text(note).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 16).transition(.opacity) }
        }
        .preferredColorScheme(.dark)
    }

    /// v161:カバーに わたす 中身。写真は 「カバー → なければ アイコンの 写真 → なければ 色」
    private var coverModel: ProfileCoverModelV161 {
        ProfileCoverModelV161(name: data.name, nameEmoji: data.nameEmoji, handle: data.username, isMe: true, since: data.sinceDate, avatarDate: data.avatarDate,
                              avatar: data.avatar, cover: data.coverImage ?? data.avatar, tags: data.tags,
                              stats: CoverRulesV161.myStats(shots: data.shots, kept: data.kept, waitedHours: data.waitedHours),
                              avatarKey: data.recordName ?? "")     // 段階57 の レビュー:Friends の 自分の 丸と 同じ もと(recordName)で 同じ 色
    }

    // MARK: 上(丸 40・押せる 範囲 44)

    private var topBar: some View {
        ZStack {
            HStack(spacing: 12) {
                circle("chevron.down", String(localized: "とじる")) { LTHaptics.play(.sheet); onBack() }
                Spacer(minLength: 0)
                // 2026-12-09(BeReal と 同じ):右上は［友だち］と 歯車の 1つの カプセル。カバーを かえるのは［編集］の 中(カバーの 列)
                topActions
            }
            if showsHandleInBar && barShown {
                // F-Z-08:押した カチは 鳴らさない(onCopyID が 成功の 振動を 鳴らす。同じ 瞬間の 2つめは 40ms の 間引きで 消える ため、1つの 操作 = 1つの 振動)
                Button { onCopyID() } label: { Text("@\(data.username)").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).lineLimit(1).frame(minHeight: 44) }
                    .buttonStyle(.ltPlain).transition(.opacity).accessibilityLabel("IDをコピー")
            }
        }
        .padding(.horizontal, 12).padding(.top, 6).frame(height: ProfileTopBarRulesV179.barHeight)
        // v148 S5:少しでも スクロールしたら、時計の 下(104pt)を 黒で ふさぐ(下に 22pt の フェード)
        .background(alignment: .top) {
            VStack(spacing: 0) {
                Color.black.frame(height: 104)
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 22)
            }.ignoresSafeArea().opacity(barShown ? 1 : 0).allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.2), value: showsHandleInBar)
        .animation(.easeOut(duration: 0.15), value: barShown)
    }

    /// 右上の カプセル:［友だち］(来た 申請が あれば 赤い 点)+ 歯車。写真の 上は 止まった ガラスの 板 ・ カバーを すぎたら 黒い 帯の 上の 板
    private var topActions: some View {
        HStack(spacing: 0) {
            capsuleIcon("person.badge.plus", LTCopy.wordFriend, dot: friendsDot) { LTHaptics.play(.sheet); onOpenFriends() }
                .accessibilityValue(friendsDot ? LTCopy.s74ProfileFriendsDot : "")
                .accessibilityIdentifier("profile.friends")
            capsuleIcon("gearshape", String(localized: "設定"), dot: false) { LTHaptics.play(.sheet); onSettings() }
        }
        .padding(.horizontal, 3)
        .background(barShown ? LTColor.surface3 : CoverGlassV161Plate.fill, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(barShown ? 0 : 0.16)))
        .environment(\.colorScheme, .dark)
    }

    private func capsuleIcon(_ icon: String, _ label: String, dot: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(LTFont.fixed(ProfileTopBarRulesV179.icon, weight: .semibold)).foregroundStyle(.white)
                .frame(width: ProfileTopBarRulesV179.button, height: ProfileTopBarRulesV179.button)
                .overlay(alignment: .topTrailing) {
                    if dot {
                        Circle().fill(LTColor.badge).frame(width: 9, height: 9)
                            .overlay(Circle().strokeBorder(LTColor.bg, lineWidth: 1.5))
                            .padding(.top, 11).padding(.trailing, 8).accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.94)).accessibilityLabel(label)
    }

    /// 写真の 上は ガラスの 丸(44pt)。カバーを すぎたら 今までどおりの 黒い 帯の 上の 丸
    @ViewBuilder private func circle(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        if barShown {
            Button(action: action) {
                Image(systemName: icon).font(LTFont.fixed(ProfileTopBarRulesV179.icon, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: ProfileTopBarRulesV179.button, height: ProfileTopBarRulesV179.button).background(LTColor.surface3, in: Circle())
                    .contentShape(Rectangle())
            }.buttonStyle(PressShrinkStyle()).accessibilityLabel(label)
        } else { CoverGlassButtonV161(symbol: icon, label: label, size: ProfileTopBarRulesV179.button, iconSize: ProfileTopBarRulesV179.icon, action: action) }
    }

    /// 月の 名前(日本語 =「12月」・ 英語 = "December")
    static func monthWord(_ m: Int) -> String {
        guard LTLang.isEnglish else { return "\(m)月" }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US")
        let names = f.standaloneMonthSymbols ?? []
        return names.indices.contains(m - 1) ? names[m - 1] : "\(m)"
    }

    // 「見ないで待った」(自分だけに 見える 数字)+ 直近7日の 棒
    private var waited: some View {
        let week = WaitWeekRulesV144.days(perDay: data.waitedPerDay, todayIndex: data.todayIndex, now: Date())
        return WaitWeekCardV144(monthLabel: String(localized: "\(Self.monthWord(data.waitedMonth))に待った"), totalHours: data.waitedHours, days: week, shown: shown)
    }

    // MARK: 月の カレンダー

    private var calendar: some View {
        let cells = ProfileCalendarRulesV143.cells(of: month, cal: cal)
        let today = cal.startOfDay(for: Date())
        let year = cal.component(.year, from: month)
        return VStack(spacing: 8) {
            HStack(alignment: .lastTextBaseline) {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(ProfileCalendarRulesV143.title(month)).font(LTFont.display(30)).foregroundStyle(LinearGradient(colors: [.white, LTColor.tagGray], startPoint: .top, endPoint: .bottom)).lineLimit(1)
                    Text(String(year)).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                }.padding(.leading, 8).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                Spacer()
                arrow("chevron.left", -1); arrow("chevron.right", 1)
            }
            HStack(spacing: 5) { ForEach(weekdays, id: \.self) { Text($0).font(LTFont.ui(11, weight: .bold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity) } }.padding(.top, 6)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, d in
                    if let d { cell(d, today: today) } else { Color.clear.aspectRatio(3.0 / 4.0, contentMode: .fit) }
                }
            }
        }
    }

    private func arrow(_ symbol: String, _ n: Int) -> some View {
        Button {
            let next = ProfileCalendarRulesV143.shift(month, by: n)
            if monthHasData(next) || cal.isDate(next, equalTo: Date(), toGranularity: .month) {
                LTHaptics.play(.select); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { month = next }
            } else {
                if n < 0 { LTHaptics.play(.warning); flash(String(localized: "これより前の写真は、ありません")) }
                else { NotYetV171.touch(condition: String(localized: "まだ、あしたのことです")); flash(String(localized: "まだ、あしたのことです")) }     // F-Z-15:先の 月は 叱らない(knock)
            }
        } label: { Image(systemName: symbol).font(LTFont.fixed(14, weight: .bold)).foregroundStyle(.white).frame(width: 40, height: 40).background(LTColor.surface3, in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(PressShrinkStyle()).accessibilityLabel(n < 0 ? "前の月" : "次の月")
    }

    /// その 月に 見せる 写真が あるか(なければ「できない」)。未来の 月は なし
    private func monthHasData(_ m: Date) -> Bool {
        if m > Date() { return false }
        return ProfileCalendarRulesV143.cells(of: m, cal: cal).contains { d in
            guard let d else { return false }
            return dayInfo(d).kind == .photo
        }
    }

    private func flash(_ t: String) {
        withAnimation { note = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { note = nil } }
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
                    else { Color(hex6: info.kind == .future ? 0x070708 : 0x0E0E10) }
                }.frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
                Text("\(n)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(info.kind == .photo ? .white : info.kind == .locked ? LTColor.paperInk2 : LTColor.ink2).shadow(color: .black.opacity(info.kind == .photo ? 0.6 : 0), radius: 2).padding(6)
                if info.kept { Circle().fill(LTColor.lime).frame(width: 6, height: 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(5) }
                if info.kind == .photo, info.isVideo { VideoBadge(durationMs: info.videoMs, compact: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(4) }   // 段階40
            }
            .clipShape(shape).overlay(shape.strokeBorder(isToday ? Color.white : .clear, lineWidth: 2))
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
                Text(f.string(from: d)).font(LTFont.display(24)).foregroundStyle(veiled ? LTColor.paperInk : .white).padding(12)
                if !veiled, info.isVideo { VideoBadge(durationMs: info.videoMs).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(12) }   // 段階40
            }
            .overlay(alignment: .topTrailing) {
                Text(isToday ? "今日" : (left.map { "あと\($0)日" } ?? "")).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 26).background(Color.black.opacity(0.55), in: Capsule()).padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }.buttonStyle(PressShrinkStyle())
        .accessibilityLabel(isToday ? String(localized: "今日。") + LTCopy.filmSubShot : String(localized: "\(cal.component(.month, from: d))月\(cal.component(.day, from: d))日。") + (info.kind == .locked ? info.lockedLine : (left.map { String(localized: "あと\($0)日で消えます") } ?? "")))
    }
}

/// v144 F3:Profile の 上半分。まん中ぞろえ・数字を 固定・文字は 1行(長い 名前は 小さく して、それでも 入らなければ …)
struct ProfileHeaderV144: View {
    let data: ProfileV82Data
    var onEdit: () -> Void
    var onSend: () -> Void
    var onQR: () -> Void
    var friends: [PersonV147] = []
    var onFriends: () -> Void = {}
    @Binding var idBottom: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            // v147 S9:頭は 大きな チェキ(Friend と 同じ 部品)。写真を 押すと 写真を かえる。名前は チェキの 手書き
            ProfileHeroCardV147(name: data.name, initial: String(data.name.prefix(1)), hue: AvatarHueV147.of(data.recordName ?? data.username),
                                photo: data.avatar, photoDate: nil, action: { LTHaptics.play(.sheet); onEdit() })
            Text("@" + data.username).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).truncationMode(.middle).padding(.top, 18)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { idBottom = $0 }      // 上の バーに @ID を 出す 目安

            let colors = [LTColor.tagPink, LTColor.tagSky, LTColor.tagYellow]
            HStack(spacing: 6) {
                ForEach(Array(data.tags.prefix(3).enumerated()), id: \.offset) { i, t in
                    (Text("#").foregroundColor(colors[i % 3]) + Text(t).foregroundColor(.white)).font(LTFont.ui(14, weight: .heavy)).lineLimit(1)
                        .padding(.horizontal, 12).frame(height: 36).background(LTColor.surface1, in: Capsule())
                }
            }.padding(.top, 14)

            // 3つが 入らない 時(文字を 大きく して いる 人)は QR だけ 下の 段へ
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { editButton; sendButton; qrButton }
                VStack(spacing: 8) { HStack(spacing: 8) { editButton; sendButton }; qrButton }
            }.padding(.top, 18)

            // [Friends](顔が 3つ 重なる。数は 出さない)→ Friends シートの「Friends」タブ
            if !friends.isEmpty { FriendsEntryPillV147(friends: friends, action: onFriends).padding(.top, 14) }       // いない 時は 場所も とらない(間のびしない)
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity)
    }

    private var editButton: some View {
        Button { LTHaptics.play(.tap); onEdit() } label: {
            Text("編集").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 44).background(LTColor.surface2, in: Capsule())
        }.buttonStyle(PressShrinkStyle())
    }
    private var sendButton: some View {
        Button { LTHaptics.play(.tap); onSend() } label: {
            Label("送る", systemImage: "square.and.arrow.up").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity, minHeight: 44).background(LTColor.lime, in: Capsule())
        }.buttonStyle(PressShrinkStyle()).accessibilityLabel("プロフィールを送る")
    }
    private var qrButton: some View {
        Button { LTHaptics.play(.sheet); onQR() } label: {
            Image(systemName: "qrcode").font(LTFont.fixed(18, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface2, in: Circle())
        }.buttonStyle(PressShrinkStyle()).accessibilityLabel("QRを見せる")
    }
}

enum WaitWeekRulesV144 {
    struct Day: Equatable { var label: String; var hours: Int? }

    /// 直近7日(最後が きょう)。月の はじめより 前の 日と、まだ 撮って いない 日は hours = nil(低い 点)
    static func days(perDay: [Double], todayIndex: Int, now: Date, calendar: Calendar = .current) -> [Day] {
        let names = [String(localized: "日"), String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土")]
        return (0..<7).reversed().map { back in
            let d = calendar.date(byAdding: .day, value: -back, to: now) ?? now
            let label = back == 0 ? String(localized: "今日") : names[calendar.component(.weekday, from: d) - 1]
            let idx = todayIndex - back
            let h: Int? = (idx >= 0 && idx < perDay.count && perDay[idx] > 0) ? Int(perDay[idx].rounded()) : nil
            return Day(label: label, hours: h)
        }
    }

    /// 棒の 高さ(データの ない 日は 低い 点 = 4)
    static func barHeight(hours: Int?, maxHeight: CGFloat = 56) -> CGFloat {
        guard let hours, hours > 0 else { return 4 }
        return max(6, maxHeight * min(1, CGFloat(hours) / 19))
    }
}

struct WaitWeekCardV144: View {
    let monthLabel: String
    let totalHours: Int
    let days: [WaitWeekRulesV144.Day]
    var shown = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(monthLabel).font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1)
                Spacer(minLength: 8)
                Label("自分だけ", systemImage: "lock.fill").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(LTColor.ink2).labelStyle(.titleAndIcon).imageScale(.small)
            }
            HStack(alignment: .bottom, spacing: 18) {
                (Text("\(shown ? totalHours : 0)").font(LTFont.display(58)) + Text("h").font(LTFont.display(26)))
                    .foregroundStyle(LinearGradient(stops: [.init(color: .white, location: 0.35), .init(color: LTColor.tagGray, location: 1)], startPoint: .top, endPoint: .bottom)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                VStack(spacing: 6) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(i == days.count - 1 ? Color.white : Color.white.opacity(d.hours == nil ? 0.08 : 0.22))
                                .frame(height: shown ? WaitWeekRulesV144.barHeight(hours: d.hours) : 4)
                        }
                    }.frame(height: 56, alignment: .bottom).animation(.easeOut(duration: 0.6), value: shown)
                    HStack(spacing: 8) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            Text(d.label).font(LTFont.ui(10.5, weight: .heavy)).foregroundStyle(i == days.count - 1 ? Color.white : LTColor.ink2).frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LTColor.hairline))
        .accessibilityElement(children: .ignore).accessibilityLabel("\(monthLabel)、\(totalHours)時間。自分だけに見える数字")
    }
}

// MARK: - 日の シート(見本 62・63)

struct ProfileDaySheetV143: View {
    let day: Date
    let user: UserProfile?
    var onClose: () -> Void
    var onToast: (String) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @State private var items: [Item] = []
    @State private var selected: String?
    @State private var confirmDelete = false
    @State private var reloadToken = 0
    @State private var working = false          // サーバーの 返事を 待つ 間(2回 押せない)

    struct Item: Identifiable, Equatable { let id: String; var image: UIImage?; var captured: Date; var kept: Bool
        /// 段階40:動画(7日の 間は 端末の ファイル か CloudKit ・ のこした 1枚は MEPickStore の 写し)
        var video: ShotVideoSource? = nil }

    private var cal: Calendar { .current }
    private var key: String { ExposureDayStore.dayKey(for: day, calendar: cal) }
    private var daysLeft: Int? { ProfileCalendarRulesV143.daysLeft(day: day, now: Date(), cal: cal) }
    private var canPick: Bool { daysLeft != nil }
    private var keptID: String? { MEPickStore.pick(day: key) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ProfileCalendarRulesV143.dayTitle(day)).font(LTFont.ui(28, weight: .heavy)).foregroundStyle(.white)
                    if let n = daysLeft { Text("あと\(n)日で消えます").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2) }
                    else { Text("のこした1枚").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2) }
                }
                Spacer()
                Button { LTHaptics.play(.sheet); onClose() } label: { Image(systemName: "xmark").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle()) }.accessibilityLabel("閉じる")
            }.padding(.horizontal, 18).padding(.top, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) { ForEach(items) { cheki($0) } }.padding(.horizontal, 18)
            }.padding(.top, 18)
            Text(canPick ? "1年のこす1枚を、えらんでください" : "えらべるのは、7日以内の日だけ").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 20).padding(.top, 16)
            if canPick {
                Button { keep() } label: {
                    Text("この1枚を1年のこす").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 60)
                        .background(LTColor.lime.opacity(selected == nil || working ? 0.45 : 1), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }.buttonStyle(PressShrinkStyle()).disabled(working).padding(.horizontal, 18).padding(.top, 14)
            }
            if selected != nil || !canPick && !items.isEmpty {
                Button { LTHaptics.play(.warning); confirmDelete = true } label: {
                    HStack(spacing: 8) { Image(systemName: "trash"); Text("この写真を消す") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.danger).frame(maxWidth: .infinity).frame(height: 52)
                }.buttonStyle(.ltPlain).padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .onAppear(perform: load)
        .confirmationDialog("この写真を消しますか?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("消す", role: .destructive) { deleteSelected() }
            Button("やめる", role: .cancel) {}
        } message: { Text("この日の写真から消えます。もとにもどせません。") }
    }

    private func cheki(_ it: Item) -> some View {
        let on = selected == it.id
        let f = DateFormatter(); f.dateFormat = "yy MM dd"
        return VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Group { if let i = it.image { Image(uiImage: i).resizable().scaledToFill() } else { Color(hex6: 0x2A2A2E) } }
                    .frame(width: 252, height: 336).clipped()
                    .overlay { if let v = it.video { ShotVideoView(source: v) } }      // 段階40:いちばん 大きく 見えて いる 1本 だけ 流れる
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                if canPick {
                    Circle().fill(on ? LTColor.lime : Color.black.opacity(0.4)).frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        .overlay { if on { Image(systemName: "checkmark").font(LTFont.fixed(14, weight: .black)).foregroundStyle(LTColor.limeInk) } }
                        .padding(10)
                }
            }.padding(.top, 10)
            HStack {
                Text(HomeV134Rules.clock(it.captured)).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.paperInk2)
                Spacer()
                DateStamp(text: "'" + f.string(from: it.captured), size: 12)
            }.padding(.horizontal, 6).frame(height: 44)
        }
        .padding(.horizontal, 10).background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous).strokeBorder(on || it.kept ? LTColor.lime : .clear, lineWidth: 3))
        .contentShape(Rectangle())
        .onTapGesture { guard canPick else { return }; LTHaptics.play(.select); selected = on ? nil : it.id }
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityLabel(String(localized: "\(HomeV134Rules.clock(it.captured))の写真") + (it.kept ? String(localized: "。1年のこしています") : ""))
    }

    private func load() {
        var out: [Item] = []
        if canPick, let user {
            let now = Date()
            let ps = user.photos.filter { cal.isDate($0.captureDate, inSameDayAs: day) && OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: cal) }.sorted { $0.captureDate < $1.captureDate }   // F-E-05
            var seen = Set<Int>()
            for p in ps where seen.insert(Int(p.captureDate.timeIntervalSince1970)).inserted {
                out.append(Item(id: p.id.uuidString, image: V64Images.image(key: "pd\(p.id)", data: p.imageData, maxPixel: 900), captured: p.captureDate, kept: p.id.uuidString == keptID,
                                video: ShotVideoSource.laterPhoto(p)))
            }
        } else if let img = MEPickStore.image(day: key) {
            out = [Item(id: keptID ?? "kept", image: img, captured: day, kept: true,
                        video: MEPickStore.video(day: key).map { ShotVideoSource.local($0, id: "kept-\(key)", durationMs: nil) })]     // 段階40:★の 写し
        }
        items = Array(out.prefix(3))
        selected = items.first { $0.kept }?.id
    }

    /// 1年のこす(コトン×2)。F-E-06:サーバー(POST /v1/shots/:id/keep)に 届いてから 端末に 写しを 置いて「1年のこしました」。
    /// サーバーに ない 1枚(動画 ・ 送れなかった 1枚)は この iPhone だけに のこし、そう 伝える。電波の 問題なら 何も 変えず「のこせませんでした」
    private func keep() {
        guard !working else { return }
        guard let id = selected, let user, let p = user.photos.first(where: { $0.id.uuidString == id }) else { LTHaptics.play(.warning); return }
        let day = key, data = p.imageData, tags = p.tags, at = p.captureDate
        let video = p.videoFileName != nil ? LaterVideoStore.localURL(for: p) : nil
        working = true
        Task { @MainActor in
            let r = await LattagKeep.keep(day: day, captureDate: at, isVideo: p.videoFileName != nil)
            working = false
            let copy = ProfileKeepCopyV143.toast(for: r)
            guard r != .failed else { LTHaptics.play(.warning); onToast(copy); return }
            MEPickStore.set(day: day, shotID: id, imageData: data, videoURL: video, tags: tags)
            LTHaptics.play(.keep)
            onToast(copy)
            load()
        }
    }

    private func deleteSelected() {
        if canPick, let id = selected, let user, let p = user.photos.first(where: { $0.id.uuidString == id }) {
            let copies = user.photos.filter { abs($0.captureDate.timeIntervalSince(p.captureDate)) < 1 }
            if MEPickStore.pick(day: key) == id { MEPickStore.remove(day: key); LattagKeep.forget(day: key) }
            YesterdayPostStore.deleteOwn(copies, context: context)          // サーバーの 写真ごと 消す(列で 送る)
            finishDelete()
        } else {
            // 7日を すぎた 日:のこした 1枚を サーバーで 取り消して(DELETE /v1/shots/:id/keep)から 端末の 写しを 消す
            guard !working else { return }
            let day = key
            working = true
            Task { @MainActor in
                let ok = await LattagKeep.unkeep(day: day)
                working = false
                guard ok else { LTHaptics.play(.warning); onToast(ProfileKeepCopyV143.deleteFailed); return }
                MEPickStore.remove(day: day)
                finishDelete()
            }
        }
    }

    private func finishDelete() {
        LTHaptics.play(.tap)
        load()
        if items.isEmpty { onClose() }
    }
}

/// F-E-06:1年のこす の 返事(成功は サーバーの 返事の あと)
enum ProfileKeepCopyV143 {
    static let kept = String(localized: "1年のこしました")
    /// サーバーに ない 1枚(動画 ・ 送れなかった 1枚)。入れなおすと 消える ことを うそに しない
    static let deviceOnly = String(localized: "このiPhoneにだけ、1年のこしました")
    static let failed = String(localized: "のこせませんでした")
    static let deleteFailed = String(localized: "消せませんでした")
    static func toast(for r: LattagKeep.Result) -> String {
        switch r { case .server: return kept; case .deviceOnly: return deviceOnly; case .failed: return failed }
    }
}

// MARK: - 編集(見本 66)

/// v161:編集シートの「カバー」に 並べる 写真(自分が のせた 写真)
struct CoverChoiceV161: Identifiable { let id: String; let image: UIImage }

struct ProfileEditSheetV143: View {
    var name: String
    var username: String
    var tags: [String]
    var avatar: UIImage?
    var covers: [CoverChoiceV161] = []
    var coverID: String? = nil
    var nameEmoji: String = ""
    var onPhoto: () -> Void
    var onID: () -> Void
    var onSave: (_ name: String, _ tags: [String], _ coverID: String?, _ emoji: String) -> Void
    var onClose: () -> Void

    @State private var text: String
    @State private var chips: [String]
    @State private var newTag = ""
    @State private var cover: String?
    @State private var emoji: String
    @FocusState private var focus: Bool

    init(name: String, username: String, tags: [String], avatar: UIImage?, covers: [CoverChoiceV161] = [], coverID: String? = nil, nameEmoji: String = "",
         onPhoto: @escaping () -> Void, onID: @escaping () -> Void, onSave: @escaping (String, [String], String?, String) -> Void, onClose: @escaping () -> Void) {
        self.name = name; self.username = username; self.tags = tags; self.avatar = avatar; self.covers = covers; self.coverID = coverID; self.nameEmoji = nameEmoji
        self.onPhoto = onPhoto; self.onID = onID; self.onSave = onSave; self.onClose = onClose
        _text = State(initialValue: name); _chips = State(initialValue: tags); _cover = State(initialValue: coverID); _emoji = State(initialValue: nameEmoji)
    }

    /// 段階58 レビュー:自分の 名前の 上限は 名前の 決まり(OnboardingRules ・ v144 の 1〜20文字)。Trip の 名前(GroupNameRules)とは 別
    private var cleanName: String { String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(OnboardingRules.nameMaxLength)) }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack { DisplayTitle(text: "Edit", size: 52); Spacer()
                    Button { LTHaptics.play(.sheet); onClose() } label: { Image(systemName: "xmark").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle()) }.accessibilityLabel("閉じる")
                }.padding(.top, 20)
                HStack(spacing: 14) {
                    Group { if let avatar { Image(uiImage: ChekiTexture.apply(avatar)).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(name)) } }.frame(width: 68, height: 68).clipShape(Circle())
                    Button { LTHaptics.play(.sheet); onPhoto() } label: {
                        HStack(spacing: 8) { Image(systemName: "photo"); Text("写真をかえる") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 18).frame(height: 52).background(LTColor.surface1, in: Capsule())
                    }.buttonStyle(PressShrinkStyle())
                }
                field("なまえ") { TextField("", text: $text).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white).tint(LTColor.lime).focused($focus).submitLabel(.done)
                    .onChange(of: text) { _, v in if v.count > OnboardingRules.nameMaxLength { text = String(v.prefix(OnboardingRules.nameMaxLength)) } } }
                Button { LTHaptics.play(.sheet); onID() } label: {
                    field("ID") { HStack { Text("@").foregroundStyle(LTColor.ink2); Text(username).foregroundStyle(.white); Spacer(); Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3) }.font(LTFont.ui(20, weight: .heavy)) }
                }.buttonStyle(.ltPlain)
                VStack(alignment: .leading, spacing: 8) {
                    Text("タグ").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                    HStack(spacing: 8) {
                        ForEach(chips, id: \.self) { t in
                            Button { LTHaptics.play(.select); chips.removeAll { $0 == t } } label: {
                                HStack(spacing: 6) { Text("#").foregroundStyle(TagHashColor.interactive); Text(t); Image(systemName: "xmark").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(LTColor.ink3) }
                                    .font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 44).background(LTColor.surface1, in: Capsule())
                            }.buttonStyle(.ltPlain).accessibilityLabel("\(t)をはずす")
                        }
                        if chips.count < TagRules.maxCount {
                            TextField("", text: $newTag, prompt: Text("じぶんで書く").foregroundColor(LTColor.ink2)).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).tint(LTColor.lime).submitLabel(.done)
                                .frame(minWidth: 90, minHeight: 44).onSubmit { addTag() }
                        }
                    }
                }.padding(.horizontal, 16).padding(.vertical, 10).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                coverRow
                emojiRow
                Button { addTag(); LTHaptics.play(.success); onSave(cleanName.isEmpty ? name : cleanName, chips, cover, emoji) } label: {
                    Text("保存").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 60).background(LTColor.lime, in: RoundedRectangle(cornerRadius: 22, style: .continuous)).shadow(color: LTColor.lime.opacity(0.35), radius: 12, y: 6)
                }.buttonStyle(PressShrinkStyle()).padding(.top, 6)
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
    }

    /// 「カバー」:自分が のせた 写真の サムネイル(3:4)を 6列。えらんだ ものは ライムの 線 2.5pt。もう 1回 押すと はずれる
    private var coverRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("カバー").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.leading, 2)
            if covers.isEmpty {
                Text("のせた写真が出ると、ここからえらべます").font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).padding(.horizontal, 4)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                    ForEach(covers) { c in
                        let on = cover == c.id
                        Button { LTHaptics.play(.select); cover = on ? nil : c.id } label: {
                            Color.clear.aspectRatio(3.0 / 4.0, contentMode: .fit)
                                .overlay { Image(uiImage: c.image).resizable().scaledToFill() }
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? LTColor.lime : LTColor.hair, lineWidth: on ? 2.5 : 1))
                                .scaleEffect(on ? 0.94 : 1).animation(.spring(response: 0.25, dampingFraction: 0.7), value: on)
                        }.buttonStyle(.ltPlain).accessibilityLabel("カバーにする").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }

    /// 「名前のとなり」:なし・🌙🫧🍋📷🎧🌷(高さ 44pt)。えらんだ ものは ライムの 地
    private var emojiRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("名前のとなり").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.leading, 2)
            HStack(spacing: 6) {
                ForEach([""] + CoverRulesV161.emojis, id: \.self) { e in
                    let on = emoji == e
                    Button { LTHaptics.play(.select); emoji = e } label: {
                        Group { if e.isEmpty { Text("なし").font(LTFont.fixed(12, weight: .heavy)).foregroundStyle(on ? LTColor.limeInk : LTColor.ink2) } else { Text(e).font(LTFont.fixed(20)) } }
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(on ? LTColor.lime : LTColor.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? .clear : LTColor.hair))
                    }.buttonStyle(.ltPlain).accessibilityLabel(e.isEmpty ? String(localized: "なし") : e).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private func addTag() {
        var next = chips
        if TagRules.add(newTag, to: &next) == .added { chips = next }
        newTag = ""
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 14) {
            Text(label).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.6).frame(width: 64, alignment: .leading)
            content()
        }.padding(.horizontal, 16).frame(height: 64).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
    }
}

// MARK: - 自分の QR(見本 67)

struct SelfQRSheetV143: View {
    var name: String
    var username: String
    var link: String
    var onScan: () -> Void = {}
    var onClose: () -> Void = {}
    @State private var toast: String?
    @State private var showShare = false

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 14) {
                HStack {
                    Text("LATTAG ID").font(LTFont.ui(13, weight: .heavy)).tracking(1.6).foregroundStyle(LTColor.paperLabel)
                    Spacer()
                    Text("@\(username)").font(LTFont.stamp(15)).foregroundStyle(LTColor.paperInk)
                }
                TripQRView(text: link, correction: link.count > 70 ? .m : .h, size: 220, spokenValue: String(localized: "読みこむと、友だち申請が届く"))
                Text(name).font(LTFont.ui(24, weight: .heavy)).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(20).frame(maxWidth: 360).background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous)).padding(.horizontal, 24).padding(.top, 20)
            HStack(spacing: 8) { Image(systemName: "lock").font(LTFont.fixed(13, weight: .semibold)); Text("読みこむと、友だち申請が届く").font(LTFont.ui(15, weight: .semibold)) }.foregroundStyle(LTColor.ink2)
            HStack(spacing: 10) {
                pill("link", String(localized: "コピー")) { UIPasteboard.general.string = link; LTHaptics.play(.tap); flash(String(localized: "コピーしました")) }
                pill("paperplane", String(localized: "送る")) { LTHaptics.play(.tap); showShare = true }
                pill("viewfinder", String(localized: "読む")) { LTHaptics.play(.tap); onScan() }
            }.padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity).background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .overlay(alignment: .top) { if let toast { Text(toast).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 8) } }
        .sheet(isPresented: $showShare) { ShareSheet(activityItems: [link]) { _ in showShare = false } }
    }

    private func pill(_ symbol: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 8) { Image(systemName: symbol); Text(title) }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 54)
                .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        }.buttonStyle(PressShrinkStyle())
    }

    private func flash(_ t: String) { withAnimation { toast = t }; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation { toast = nil } } }
}

/// 2026-12-09:プロフィールの 上の ボタン(左の とじる ・ 右の［友だち］+ 歯車)を 大きく。ユーザーの 依頼「ボタンの サイズを 大きく」
enum ProfileTopBarRulesV179 {
    /// 丸 ・ カプセルの 1つぶん(Home の 上の バーの 通知 ・ アイコンの 押せる 範囲と 同じ 52)
    static let button: CGFloat = 52
    static let icon: CGFloat = 20
    /// 上の 帯の 高さ(上の あき 6 + 丸 52 + 下 6)
    static let barHeight: CGFloat = 64
}
