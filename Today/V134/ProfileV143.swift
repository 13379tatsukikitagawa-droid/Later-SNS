import SwiftUI
import SwiftData
import PhotosUI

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
    @State private var shown = false
    @State private var note: String?
    @State private var scrollY: CGFloat = 0
    @State private var idBottom: CGFloat = 9999
    @State private var showMemories = false
    @State private var newFriendIDs: Set<String> = FriendAnnounceStoreV165.newUIDs()        // v165b:新しい 友だち(NEW)
    @State private var scrollPos = ScrollPosition()
    @Query private var profiles: [UserProfile]

    private var cal: Calendar { .current }
    /// v144 F3:まん中の @ID は 210pt スクロールした 時だけ(名前の 下と 二重に しない)
    /// v148 S5:ページの @ID の 下の はしが バー(104pt)より 上に 行ったら 上に @ID を 出す(名前・@ID が 2重に 見えない)
    /// v149 P1:@ID は ページに 出さず、上の バーの まん中に いつも 出す(v148 の「バーに 入ってから」は やめた)
    private var showsHandleInBar: Bool { true }
    /// v161 → 段階100:名前の 列が 消えきる 所(230pt)を すぎたら 上に @ID と 黒い 帯(それまでは 写真の 上の ガラスの ボタン)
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
                    // 段階100:カバーの 下は 見出し(Today ・ Pinned ・ Memories)の 同じ リズム(上 32 ・ 下 12 ・ 左右 20)。
                    // 最初の 1回 だけ 下から ふわっと(視差を へらす では 動かさない)
                    VStack(spacing: 0) {
                        // 段階92:今日の 写真(友だちの プロフィールと 同じ 形 ・ 9:00 までは 現像中の ぼかし)。押すと 現像中 / 0枚は 撮影
                        SectionHeadV148(title: "Today")
                        OwnTodayCardS92(shots: OwnTodayRulesS92.shots(UserProfile.current(from: profiles)?.photos ?? [], now: Date()), onDevelop: onDevelop)
                            .padding(.horizontal, 20)
                        linksCard.padding(.horizontal, 20).padding(.top, 12)
                        MyPinsSectionV147(me: data.recordName ?? data.username, meRecordName: data.recordName, meUserID: UserProfile.current(from: profiles)?.id.uuidString ?? "")
                        SectionHeadV148(title: "Memories", note: String(localized: "自分だけ"))
                        MemoriesStripV148(dayInfo: dayInfo, monthWord: String(localized: "\(Self.monthWord(data.waitedMonth))、\(HomeV134Rules.waitedText(seconds: TimeInterval(data.waitedHours) * 3600))"), onDay: onDay, onDevelop: onDevelop, onAll: { showMemories = true },
                                          onLocked: { flash($0.lockedLine) })
                    }
                    .opacity(shown ? 1 : 0).offset(y: shown || reduceMotion ? 0 : ProfileEntranceRulesS100.rise)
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
        .onAppear { withAnimation(LTMotion.motion(ProfileEntranceRulesS100.animation, reduceMotion: reduceMotion)) { shown = true } }
        .sheet(isPresented: $showMemories) { memoriesSheet.presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet) }
    }

    /// 段階100:［Friends］と Recap は 1つの カード(今日の カードと 同じ 面 ・ 角丸)に 行として 入れる(まんなかの カプセルと 別の 箱を やめた)
    private var linksCard: some View {
        let friends = PeopleStoreV147.shared.friends
        let shape = RoundedRectangle(cornerRadius: FriendTodayRulesS92.radius, style: .continuous)
        return VStack(spacing: 0) {
            if !friends.isEmpty {
                FriendsEntryPillV147(friends: friends, newIDs: newFriendIDs, asRow: true, action: { FriendAnnounceStoreV165.clearNew(); newFriendIDs = []; onFriends() })
                Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, 92).accessibilityHidden(true)
            }
            RecapEntryV152(onOpen: onRecap, asRow: true)          // v152:12.31 9:00 まで 閉じている
        }
        .background(LTColor.surface2, in: shape)
        .clipShape(shape)
    }

    /// 「Memories」:段階87 で 1つの 画面(MemoriesS87Host)に した。右上の カレンダー ・ Memories の［すべて］から ひらく
    private var memoriesSheet: some View { MemoriesS87Host() }

    /// v161:カバーに わたす 中身。写真は 「カバー → なければ アイコンの 写真 → なければ 色」
    private var coverModel: ProfileCoverModelV161 {
        ProfileCoverModelV161(name: data.name, nameEmoji: data.nameEmoji, handle: data.username, isMe: true, since: data.sinceDate, avatarDate: data.avatarDate,
                              avatar: data.avatar, cover: data.coverImage ?? data.avatar, tags: data.tags,
                              stats: CoverRulesV161.myStats(shots: data.shots, kept: data.kept, waitedHours: data.waitedHours),
                              avatarKey: data.recordName ?? "")     // 段階57 の レビュー:Friends の 自分の 丸と 同じ もと(recordName)で 同じ 色
    }

    // MARK: 上(丸 40・押せる 範囲 44)

    private var topBar: some View {
        // 段階87:右の カプセルが 3つに なった ので、@ID は 左の 丸と カプセルの 間に 並べる(重ねない ・ 長い ID は 小さく)
        HStack(spacing: 8) {
            circle("chevron.down", String(localized: "とじる")) { LTHaptics.play(.sheet); onBack() }
            ZStack {
                if showsHandleInBar && barShown {
                    // F-Z-08:押した カチは 鳴らさない(onCopyID が 成功の 振動を 鳴らす。同じ 瞬間の 2つめは 40ms の 間引きで 消える ため、1つの 操作 = 1つの 振動)
                    Button { onCopyID() } label: { Text("@\(data.username)").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 44) }
                        .buttonStyle(.ltPlain).transition(.opacity).accessibilityLabel("IDをコピー")
                }
            }.frame(maxWidth: .infinity)
            // 2026-12-09(BeReal と 同じ):右上は［友だち］・ 段階87 の カレンダー(Memories)・ 歯車の 1つの カプセル。カバーを かえるのは［編集］の 中(カバーの 列)
            topActions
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

    /// 右上の カプセル:［友だち］(来た 申請が あれば 赤い 点)+ カレンダー(段階87)+ 歯車。写真の 上は 止まった ガラスの 板 ・ カバーを すぎたら 黒い 帯の 上の 板
    private var topActions: some View {
        HStack(spacing: 0) {
            capsuleIcon("person.badge.plus", LTCopy.wordFriend, dot: friendsDot) { LTHaptics.play(.sheet); onOpenFriends() }
                .accessibilityValue(friendsDot ? LTCopy.s74ProfileFriendsDot : "")
                .accessibilityIdentifier("profile.friends")
            capsuleIcon("calendar", LTCopy.s87MemoriesOpen, dot: false) { LTHaptics.play(.sheet); showMemories = true }
                .accessibilityIdentifier("profile.memories")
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

    private func flash(_ t: String) {
        withAnimation { note = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { note = nil } }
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

/// v161:編集シートの「カバー」に 並べる 写真(自分が 投稿した 写真)
struct CoverChoiceV161: Identifiable { let id: String; let image: UIImage }

struct ProfileEditSheetV143: View {
    var name: String
    var username: String
    var tags: [String]
    var avatar: UIImage?
    var covers: [CoverChoiceV161] = []
    var coverID: String? = nil
    var nameEmoji: String = ""
    /// 段階96:写真から えらんで ある カバー(端末に ある 1枚)
    var libraryCover: UIImage? = nil
    var onPhoto: () -> Void
    var onID: () -> Void
    /// 段階96:最後は 写真から えらんだ 新しい カバー(えらんで いなければ nil)
    var onSave: (_ name: String, _ tags: [String], _ coverID: String?, _ emoji: String, _ pickedCover: UIImage?) -> Void
    var onClose: () -> Void

    @State private var text: String
    @State private var chips: [String]
    @State private var newTag = ""
    @State private var cover: String?
    @State private var emoji: String
    @State private var picked: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Field: Hashable { case name, tag }

    init(name: String, username: String, tags: [String], avatar: UIImage?, covers: [CoverChoiceV161] = [], coverID: String? = nil, nameEmoji: String = "", libraryCover: UIImage? = nil,
         onPhoto: @escaping () -> Void, onID: @escaping () -> Void, onSave: @escaping (String, [String], String?, String, UIImage?) -> Void, onClose: @escaping () -> Void) {
        self.name = name; self.username = username; self.tags = tags; self.avatar = avatar; self.covers = covers; self.coverID = coverID; self.nameEmoji = nameEmoji; self.libraryCover = libraryCover
        self.onPhoto = onPhoto; self.onID = onID; self.onSave = onSave; self.onClose = onClose
        _text = State(initialValue: name); _chips = State(initialValue: tags); _cover = State(initialValue: coverID); _emoji = State(initialValue: nameEmoji)
    }

    /// 段階58 レビュー:自分の 名前の 上限は 名前の 決まり(OnboardingRules ・ v144 の 1〜20文字)。Trip の 名前(GroupNameRules)とは 別
    private var cleanName: String { String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(OnboardingRules.nameMaxLength)) }
    /// 段階96:何か かわった 時 だけ 保存できる
    private var changed: Bool {
        ProfileEditRulesS96.changed(name: (cleanName.isEmpty ? name : cleanName, name), tags: (chips, tags), cover: (cover, coverID), emoji: (emoji, nameEmoji),
                                    picked: picked != nil, pendingTag: TagRules.clean(newTag))
    }
    /// 写真から えらんだ 1枚(今 えらんだ 物 → 前に えらんで あった 物)
    private var libraryImage: UIImage? { picked ?? libraryCover }
    /// 上の 帯に 出す カバー(えらんで いない 時は アイコン = プロフィールと 同じ)
    private var previewImage: UIImage? {
        if cover == ProfileEditRulesS96.libraryID { return libraryImage }
        if let cover, let c = covers.first(where: { $0.id == cover }) { return c.image }
        return nil
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                hero
                fields
                tagSection
                coverRow
                emojiSection
            }
            .padding(.horizontal, ProfileEditRulesS96.gutter).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
        .background(LTColor.sheet.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onChange(of: pickerItem) { _, item in load(item) }
    }

    // MARK: 上

    private var header: some View {
        HStack {
            DisplayTitle(text: "Edit", size: 40).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 8)
            LTCloseButton { LTHaptics.play(.sheet); onClose() }.accessibilityIdentifier("edit.close")
        }
        .padding(.top, 12)
    }

    /// 段階96:カバーの 帯(えらぶと うすく 入れかわる)+ まんなかに 大きな アイコン(右下の カメラで かえる)。
    /// キーボードが 出て いる 間は 帯を 低く(入力が 見える)
    private var hero: some View {
        let bannerH: CGFloat = focus == nil ? ProfileEditRulesS96.bannerHeight : ProfileEditRulesS96.bannerHeightTyping
        let a = ProfileEditRulesS96.avatarSize
        return ZStack(alignment: .top) {
            ZStack {
                LTColor.surface2
                if let img = previewImage {
                    Image(uiImage: img).resizable().scaledToFill().transition(.opacity).id(cover ?? "-")
                } else if let avatar {
                    Image(uiImage: avatar).resizable().scaledToFill().opacity(0.55).transition(.opacity).id("avatar")
                }
                LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
            }
            .frame(maxWidth: .infinity).frame(height: bannerH)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
            .accessibilityHidden(true)
            Button { LTHaptics.play(.sheet); onPhoto() } label: {
                ZStack(alignment: .bottomTrailing) {
                    Group { if let avatar { Image(uiImage: ChekiTexture.apply(avatar)).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(name)) } }
                        .frame(width: a, height: a).clipShape(Circle())
                        .overlay(Circle().strokeBorder(LTColor.sheet, lineWidth: 4))
                    Image(systemName: "camera.fill").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.bg)
                        .frame(width: 32, height: 32).background(LTColor.ink, in: Circle())
                        .overlay(Circle().strokeBorder(LTColor.sheet, lineWidth: 3))
                }
                .contentShape(Circle())
            }
            .buttonStyle(.lt(.button, haptic: nil))
            .accessibilityLabel(LTCopy.s96EditPhotoA11y)
            .accessibilityIdentifier("edit.avatar")
            .padding(.top, bannerH - a / 2)
        }
        .frame(maxWidth: .infinity)
        .animation(LTMotion.motion(.easeOut(duration: 0.25), reduceMotion: reduceMotion), value: bannerH)
    }

    // MARK: なまえ ・ ID

    private var fields: some View {
        VStack(spacing: 0) {
            row(String(localized: "なまえ")) {
                TextField("", text: $text).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.ink).tint(LTColor.lime)
                    .focused($focus, equals: .name).submitLabel(.done)
                    .onChange(of: text) { _, v in if v.count > OnboardingRules.nameMaxLength { text = String(v.prefix(OnboardingRules.nameMaxLength)) } }
                    .accessibilityIdentifier("edit.name")
            }
            Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, 16)
            Button { LTHaptics.play(.sheet); onID() } label: {
                row("ID") {
                    HStack(spacing: 2) {
                        Text("@").foregroundStyle(LTColor.ink2)
                        Text(username).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3)
                    }.font(LTFont.ui(18, weight: .heavy))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.ltPlain)
            .accessibilityIdentifier("edit.id")
        }
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        .padding(.top, 4)
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 12) {
            Text(label).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.6).frame(width: 64, alignment: .leading)
            content()
        }
        .padding(.horizontal, 16).frame(minHeight: ProfileEditRulesS96.rowHeight)
    }

    // MARK: タグ

    /// 段階96:タグは 1行の チップ(とちゅうで 折らない)。入らない 時は チップごと 次の 行へ。さいごに「＋ タグ」
    private var tagSection: some View {
        section(String(localized: "タグ")) {
            TagCandidateFlow(spacing: 8, lineSpacing: 8) {
                ForEach(chips, id: \.self) { t in
                    Button { LTHaptics.play(.select); withAnimation(.easeOut(duration: 0.2)) { chips.removeAll { $0 == t } } } label: {
                        HStack(spacing: 6) {
                            Text("#").foregroundStyle(TagHashColor.interactive)
                            Text(t).foregroundStyle(LTColor.ink)
                            Image(systemName: "xmark").font(LTFont.fixed(10, weight: .bold)).foregroundStyle(LTColor.ink3)
                        }
                        .font(LTFont.ui(15, weight: .heavy)).lineLimit(1).fixedSize()
                        .padding(.horizontal, 12).frame(height: 44)
                        .background(LTColor.surface1, in: Capsule())
                        .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
                    }
                    .buttonStyle(.ltPlain).accessibilityLabel("\(t)をはずす")
                    .accessibilityIdentifier("edit.tag")
                }
                if chips.count < TagRules.maxCount {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(LTFont.fixed(12, weight: .bold)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
                        TextField("", text: $newTag, prompt: Text("タグ").foregroundColor(LTColor.ink2)).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).tint(LTColor.lime)
                            .focused($focus, equals: .tag).submitLabel(.done).onSubmit { addTag() }
                            .accessibilityIdentifier("edit.tagField")
                    }
                    .padding(.horizontal, 14).frame(width: 128, height: 44)
                    .overlay(Capsule().strokeBorder(LTColor.hairline2, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .contentShape(Capsule())
                    .onTapGesture { focus = .tag }
                }
            }
        }
    }

    // MARK: カバー

    /// 段階96:さいしょに「写真から選ぶ」→ 写真から えらんだ 1枚 → 投稿した 写真(3:4)。えらんだ ものは ライムの 線。もう 1回 押すと はずれる
    private var coverRow: some View {
        section(String(localized: "カバー")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                        VStack(spacing: 6) {
                            Image(systemName: "photo.badge.plus").font(LTFont.fixed(20, weight: .semibold))
                            Text(LTCopy.s96EditPick).font(LTFont.ui(11, weight: .heavy)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(LTColor.ink)
                        .padding(.horizontal, 6)
                        .frame(width: ProfileEditRulesS96.tileWidth, height: ProfileEditRulesS96.tileWidth * 4 / 3)
                        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(LTColor.hairline2, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    }
                    .buttonStyle(.lt(.button))
                    .accessibilityIdentifier("edit.coverPick")
                    if let img = libraryImage { tile(id: ProfileEditRulesS96.libraryID, image: img) }
                    ForEach(covers) { c in tile(id: c.id, image: c.image) }
                }
                .padding(.vertical, 4).padding(.horizontal, 2)
            }
            .scrollClipDisabled()
        }
    }

    private func tile(id: String, image: UIImage) -> some View {
        let on = cover == id
        return Button { LTHaptics.play(.select); withAnimation(LTMotion.motion(.easeOut(duration: 0.3), reduceMotion: reduceMotion)) { cover = on ? nil : id } } label: {
            Color.clear.frame(width: ProfileEditRulesS96.tileWidth, height: ProfileEditRulesS96.tileWidth * 4 / 3)
                .overlay { Image(uiImage: image).resizable().scaledToFill() }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? LTColor.lime : LTColor.hairline, lineWidth: on ? 3 : 1))
                .overlay(alignment: .topTrailing) {
                    if on { Image(systemName: "checkmark").font(LTFont.fixed(10, weight: .black)).foregroundStyle(LTColor.limeInk).frame(width: 20, height: 20).background(LTColor.lime, in: Circle()).padding(6) }
                }
        }
        .buttonStyle(.ltPlain)
        .accessibilityLabel(String(localized: "カバーにする")).accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("edit.cover")
    }

    // MARK: 名前の となり

    /// 段階96:丸い チップ 1列(なし ・ 🌙🫧🍋📷🎧🌷)。えらんだ ものは 白い 輪(ライムの 面は 下の 保存 だけ)
    private var emojiSection: some View {
        section(String(localized: "名前のとなり")) {
            HStack(spacing: 0) {
                ForEach(Array(([""] + CoverRulesV161.emojis).enumerated()), id: \.offset) { i, e in
                    let on = emoji == e
                    if i > 0 { Spacer(minLength: 2) }
                    Button { LTHaptics.play(.select); emoji = e } label: {
                        Group { if e.isEmpty { Text("なし").font(LTFont.fixed(12, weight: .heavy)).foregroundStyle(on ? LTColor.ink : LTColor.ink2) } else { Text(e).font(LTFont.fixed(20)) } }
                            .frame(width: ProfileEditRulesS96.emojiSize, height: ProfileEditRulesS96.emojiSize)
                            .background(on ? LTColor.surface3 : LTColor.surface1, in: Circle())
                            .overlay(Circle().strokeBorder(on ? LTColor.ink : LTColor.hairline2, lineWidth: on ? 2 : 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.ltPlain).accessibilityLabel(e.isEmpty ? String(localized: "なし") : e).accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("edit.emoji")
                }
            }
        }
    }

    // MARK: 保存

    /// 段階96:下に 固定(安全な 所 ・ キーボードの 上)。かわった 時 だけ ライム
    private var saveBar: some View {
        PrimaryButton(title: String(localized: "保存"), kind: .lime(if: changed), size: .hero, haptic: nil) { save() }
            .disabled(!changed)
            .accessibilityIdentifier("edit.save")
            .padding(.horizontal, ProfileEditRulesS96.gutter).padding(.top, 12).padding(.bottom, 8)
            .background {
                // 下の 帯は 不透明(リストが 下に すけない)・ 上に 細い 線
                LTColor.sheet.ignoresSafeArea(edges: .bottom)
                    .overlay(alignment: .top) { Rectangle().fill(LTColor.hairline).frame(height: 1) }
            }
    }

    private func save() {
        addTag()
        LTHaptics.play(.success)
        onSave(cleanName.isEmpty ? name : cleanName, chips, cover, emoji, cover == ProfileEditRulesS96.libraryID ? picked : nil)
    }

    private func section<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.leading, 4)
            content()
        }
    }

    private func addTag() {
        var next = chips
        if TagRules.add(newTag, to: &next) == .added { chips = next }
        newTag = ""
    }

    /// 写真から えらんだ 1枚 → まんなかを 3:4 に 切る(カバーと 同じ たて長)→ えらんだ ことに する
    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let d = try? await item.loadTransferable(type: Data.self), let im = UIImage(data: d) else { return }
            let cut = CoverUploadS96.centerCrop(im)
            await MainActor.run {
                withAnimation(LTMotion.motion(.easeOut(duration: 0.3), reduceMotion: reduceMotion)) { picked = cut; cover = ProfileEditRulesS96.libraryID }
                pickerItem = nil
                LTHaptics.play(.select)
            }
        }
    }
}

/// 段階96:編集シートの 決まり(テストで 見る)
enum ProfileEditRulesS96 {
    /// 写真から えらんだ カバーの 印(UserProfile.coverPhotoID に 入る)
    static let libraryID = CoverUploadS96.id
    static let gutter: CGFloat = 16
    static let rowHeight: CGFloat = 56
    static let bannerHeight: CGFloat = 128
    static let bannerHeightTyping: CGFloat = 84
    static let avatarSize: CGFloat = 96
    static let tileWidth: CGFloat = 72
    /// 名前の となりの 丸(7つ × 46 = 322 ・ SE の 343 に 入る)
    static let emojiSize: CGFloat = 46

    /// かわったか(名前 ・ タグ ・ カバー ・ 絵文字 ・ 写真から えらんだ ・ 打ちかけの タグ)
    static func changed(name: (String, String), tags: ([String], [String]), cover: (String?, String?), emoji: (String, String), picked: Bool, pendingTag: String) -> Bool {
        name.0 != name.1 || tags.0 != tags.1 || cover.0 != cover.1 || emoji.0 != emoji.1 || picked || !pendingTag.isEmpty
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
                TripQRView(text: link, correction: link.count > 70 ? .m : .h, size: 220, spokenValue: String(localized: "読みこむと、友だちリクエストが届く"))
                Text(name).font(LTFont.ui(24, weight: .heavy)).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(20).frame(maxWidth: 360).background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous)).padding(.horizontal, 24).padding(.top, 20)
            HStack(spacing: 8) { Image(systemName: "lock").font(LTFont.fixed(13, weight: .semibold)); Text("読みこむと、友だちリクエストが届く").font(LTFont.ui(15, weight: .semibold)) }.foregroundStyle(LTColor.ink2)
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

/// 段階100:カバーの 下の 中身が 最初に 1回 だけ 出る 動き(下から 12pt ・ 0.45秒)
enum ProfileEntranceRulesS100 {
    static let rise: CGFloat = 12
    static let animation = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.45)
}

/// 2026-12-09:プロフィールの 上の ボタン(左の とじる ・ 右の［友だち］+ 歯車)を 大きく。ユーザーの 依頼「ボタンの サイズを 大きく」
enum ProfileTopBarRulesV179 {
    /// 丸 ・ カプセルの 1つぶん(Home の 上の バーの 通知 ・ アイコンの 押せる 範囲と 同じ 52)
    static let button: CGFloat = 52
    static let icon: CGFloat = 20
    /// 上の 帯の 高さ(上の あき 6 + 丸 52 + 下 6)
    static let barHeight: CGFloat = 64
}
