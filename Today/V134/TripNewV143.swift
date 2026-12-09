import SwiftUI
import SwiftData

// v143 Phase 4:Trip を つくる(見本 73〜78)。搭乗券が できていく 4ステップ:
// どこへ行く? → いつ? → だれと行く? → これで発券する(長押し)。答える たびに 上の 券が 書きかわる。
// 保存は 今の `TripCreator`(LaterGroup + 共有 + 招待)。QR・リンクで 追加は 発券の あと(グループが できて から)。

/// F-F-15:Trip の 発券の あと。失敗の 文は 次に 押すまで のこす ・ 通知の おすすめは 演出の あと
struct TripIssueFailureV21: Equatable {
    private(set) var message: String?
    mutating func failed(_ m: String) { message = m }
    /// 次に 押しはじめた(長押しの はじめ ・ 発券)時に 消す
    mutating func pressBegan() { message = nil }
    /// 最後の 見た目(0.6秒の フェード)が 終わるまで 待つ
    static func notifAskDelay(reduceMotion: Bool) -> Double { reduceMotion ? 0.2 : 0.7 }
}

enum TripNewV143Rules {
    struct Rows { static let places = [String(localized: "京都"), String(localized: "大阪"), String(localized: "沖縄"), String(localized: "北海道"), String(localized: "東京"), String(localized: "福岡"), String(localized: "名古屋"), String(localized: "金沢"), String(localized: "広島"), String(localized: "箱根"), String(localized: "横浜"), String(localized: "神戸"), String(localized: "仙台")]
        static let school = [String(localized: "修学旅行"), String(localized: "部活の合宿"), String(localized: "卒業旅行"), String(localized: "近所"), String(localized: "遠足"), String(localized: "文化祭"), String(localized: "オープンキャンパス")]
        static let season = [String(localized: "花火大会"), String(localized: "初詣"), String(localized: "海"), String(localized: "誕生日"), String(localized: "夏祭り"), String(localized: "お花見"), String(localized: "紅葉")]
        static let holiday = [String(localized: "テーマパーク"), String(localized: "スキー合宿"), String(localized: "ライブ遠征"), String(localized: "週末ドライブ"), String(localized: "キャンプ"), String(localized: "日帰り旅")]
        /// 段階63:段ごとに 向きを かえて ゆっくり 流す(左 → 右 → 左 → 右)
        static let all: [(title: String, words: [String], seconds: Double, reverse: Bool)] = [
            (String(localized: "場所"), places, 44, false), (String(localized: "学校の行事"), school, 40, true), (String(localized: "季節やできごと"), season, 36, false), (String(localized: "休み"), holiday, 48, true)]
    }

    /// 段階58:上限は GroupNameRules.maxLength 1つ(設定 ・ 保存と 同じ)
    static var maxName: Int { GroupNameRules.maxLength }

    static func cleanName(_ s: String) -> String { String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxName)) }

    /// 過去の 日は えらべない(今日は えらべる)
    static func isSelectable(_ day: Date, today: Date, cal: Calendar = .current) -> Bool { cal.startOfDay(for: day) >= cal.startOfDay(for: today) }

    /// 日を タップ:はじまり → おわり の 順。おわりが はじまりより 前なら はじまりを 取りなおす
    static func pick(_ day: Date, start: Date?, end: Date?, cal: Calendar = .current) -> (start: Date?, end: Date?) {
        let d = cal.startOfDay(for: day)
        guard let s = start else { return (d, nil) }
        if end != nil { return (d, nil) }
        return d < s ? (d, nil) : (s, d)
    }

    static func dayCount(start: Date?, end: Date?, cal: Calendar = .current) -> Int {
        guard let s = start else { return 0 }
        guard let e = end else { return 1 }
        return max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: s), to: cal.startOfDay(for: e)).day ?? 0) + 1)
    }

    /// 5週分の 日(月曜はじまり)
    static func weeks(from today: Date, cal: Calendar = .current) -> [[Date]] {
        let first = TripHubRules.weekStart(of: today, cal: cal)
        return (0..<5).map { w in (0..<7).compactMap { cal.date(byAdding: .day, value: w * 7 + $0, to: first) } }
    }
}

struct TripNewV143View: View {
    var friends: [GroupCreateFriend]
    var myAvatar: UIImage?
    var onCreated: (String) -> Void = { _ in }
    var onOpenTrip: (UUID) -> Void = { _ in }
    var onClose: () -> Void
    /// DEBUG の 見本どり 用(本番は nil ・ サーバーの 友だちは FriendFeedStore から)
    var rosterOverride: [RosterCache.Person]? = nil
    var avatarOverride: ((RosterCache.Person) -> UIImage?)? = nil
    /// DEBUG の 見本どり 用:はじめから この 段 ・ 行き先(本番は 0 ・ 空)
    var startStep = 0
    var startName = ""

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var profiles: [UserProfile]
    @Query private var blockedUsers: [BlockedUser]
    @ObservedObject private var feed = FriendFeedStore.shared        // 段階80:サーバーの 友だち(Friends の 画面と 同じ 置き場)
    @State private var rosterLoading = false
    @State private var startApplied = false
    @State private var step = 0
    @State private var name = ""
    @State private var start: Date?
    @State private var end: Date?
    @State private var invited: Set<String> = []
    @State private var holdProgress = 0.0
    @State private var creating = false
    @State private var toastCenter = LTToastCenter()      // F-G-08:知らせは 1つの 部品(エラー 6秒 ・ 読み上げ つき ・ 上に 入れて 中身を ずらす)
    @State private var made: TripCreator.Made?
    // v144 F4:発券の 流れ(印刷 → スタンプ → ちぎれる → 半券)
    @StateObject private var seq = IssueSequenceV144()
    @State private var link: TripLinkV143.Resolved?
    @State private var issueStart = Date()
    @State private var finalShown = false
    @State private var issueFail = TripIssueFailureV21()   // F-F-15:発券の 失敗の 文は 次に 押すまで のこす
    @State private var showShare = false
    @FocusState private var focused: Bool

    private var today: Date { Calendar.current.startOfDay(for: Date()) }
    /// 段階80:えらべる 友だち = サーバーの 友だち + 呼ぶ 側の 一覧(招待が 届く 人 だけ ・ 同じ 人は 1人)
    private var pickable: [GroupCreateFriend] {
        let roster = rosterOverride ?? (SocialBackend.isAPI ? feed.roster?.friends : nil)
        return TripNewFriendsS80.list(base: friends, roster: roster, baseInvitable: FriendCloud.cardsAvailable,
                                      blocked: Set(blockedUsers.map(\.blockedCloudKitUserRecordName)), avatar: avatarOverride ?? Self.rosterAvatar)
    }
    private static func rosterAvatar(_ p: RosterCache.Person) -> UIImage? {
        p.avatarUrl == nil ? nil : FeedImageCache.memory(FriendFeedStore.avatarKey(p))
    }
    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var cleanName: String { TripNewV143Rules.cleanName(name) }
    private var canNext: Bool {
        switch step { case 0: return !cleanName.isEmpty; case 1: return start != nil; default: return true }
    }
    private let titles = [String(localized: "どこへ行く?"), String(localized: "いつ?"), String(localized: "だれと行く?"), String(localized: "これで発券する")]

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            if seq.phase != .rules { issueStage } else { wizard }
        }
        .ltToastHost(.underBar, center: toastCenter)
        .preferredColorScheme(.dark)
        .onAppear {
            guard !startApplied else { return }
            startApplied = true
            if !startName.isEmpty { name = startName; start = today }
            if startStep > 0 { step = min(startStep, 3) }
        }
        // 段階80:サーバーの 友だちを 取りなおす(待たずに 進める ・ 前の 控えが あれば すぐ 出る)
        .task {
            guard rosterOverride == nil, SocialBackend.isAPI else { return }
            rosterLoading = true
            await feed.refreshRoster()
            rosterLoading = false
        }
        .onChange(of: pickable.map(\.id)) { _, _ in invited = TripNewFriendsS80.pruned(invited, to: pickable) }
    }

    // MARK: ウィザード

    private var wizard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if step == 0 { LTCloseButton { onClose() } } else { LTBackButton { go(step - 1) } }
                HStack(spacing: 5) { ForEach(0..<4, id: \.self) { i in Capsule().fill(i <= step ? LTColor.ink : Color.white.opacity(0.14)).frame(height: 4) } }   // 段階58:進みは 棒 だけ(ライムは 発券 1つ)
                    .accessibilityElement().accessibilityLabel(HomeV134Rules.spokenStep(step, of: 4))      // F-Z-24:「4段のうち1段目」
            }.padding(.horizontal, 12).padding(.trailing, 8).padding(.top, 4)
            ticket.padding(.horizontal, 16).padding(.top, 12)
            Text(titles[step]).font(LTFont.ui(30, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 16)
                .accessibilityAddTraits(.isHeader)
            ZStack {
                switch step {
                case 0: stepWhere
                case 1: stepWhen
                case 2: stepWho
                default: stepRules
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: step)
            if step < 3 { nextButton.padding(.horizontal, 16).padding(.bottom, 14) }
        }
    }

    private func go(_ s: Int) { focused = false; LTHaptics.play(.select); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { step = s } }

    private var nextButton: some View {
        Button {
            if canNext { go(step + 1) } else { LTHaptics.play(.warning); toastCenter.show(step == 0 ? String(localized: "行き先か、旅の名前を入れてください") : String(localized: "日にちをえらんでください"), kind: .error) }
        } label: {
            Text("つぎへ")
        }.buttonStyle(PrimaryButtonStyle(kind: canNext ? .white : .gray, haptic: nil))
    }

    // 搭乗券(段階58:共通の TripPass small)。答えるたびに 書きかわる。空の 時は「—」だけ(題と 2回 言わない)
    private var ticket: some View {
        let f = TripRoomFormatS63.monthDay
        let code = TripV143Rules.destinationCode(cleanName)
        return TripPass(size: .small, code: cleanName.isEmpty ? "—" : code, name: cleanName.isEmpty ? nil : cleanName,
                        status: String(localized: "\(max(1, TripNewV143Rules.dayCount(start: start, end: end)))日間")) {
            HStack(spacing: 8) {
                Text(start.map { f.string(from: $0) } ?? "—").font(LTFont.display(22))
                Image(systemName: "airplane").font(LTFont.fixed(12, weight: .bold)).accessibilityHidden(true)
                Text(end.map { f.string(from: $0) } ?? (start == nil ? "—" : f.string(from: start!))).font(LTFont.display(22))
                Spacer(minLength: 0)
            }.foregroundStyle(LTColor.paperInk2)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: cleanName)
        .accessibilityElement(children: .ignore).accessibilityLabel("搭乗券。\(cleanName.isEmpty ? String(localized: "行き先はまだ") : cleanName)。\(TripNewV143Rules.dayCount(start: start, end: end))日間。\(invited.count + 1)人")
    }

    // 1 どこへ
    private var stepWhere: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "airplane").foregroundStyle(LTColor.ink2)
                TextField("", text: $name, prompt: Text("行き先か、旅の名前").foregroundColor(LTColor.ink2))
                    .font(LTFont.ui(19, weight: .heavy)).foregroundStyle(LTColor.ink).tint(LTColor.ink).focused($focused).submitLabel(.done)
                    .onChange(of: name) { _, v in if v.count > TripNewV143Rules.maxName { name = String(v.prefix(TripNewV143Rules.maxName)) } }
                Text("\(cleanName.count)/\(TripNewV143Rules.maxName)").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).monospacedDigit()
            }
            .padding(.horizontal, 16).frame(height: 56).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(focused ? LTColor.ink.opacity(0.7) : LTColor.hairline2, lineWidth: 1.5))
            .padding(.horizontal, 16).padding(.top, 14)
            // 段階63:地名は ゆっくり 流れる(段ごとに 向きを かえる)。さわると 止まり、指で 横へ ずらせる。
            // 視差効果を減らす ・ VoiceOver では 流さない(ふつうの 横スクロール ・ 左は 20)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(TripNewV143Rules.Rows.all.enumerated()), id: \.offset) { _, row in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 20)
                            MarqueeChipRow(words: row.words, secondsPerLoop: row.seconds, reversed: row.reverse, selected: cleanName,
                                           active: step == 0, margin: 20) { w in name = w; focused = false }
                        }
                    }
                }.padding(.top, 6).padding(.bottom, 12)
            }
            Spacer(minLength: 0)
        }
    }

    // 2 いつ(5週のカレンダー)
    private var stepWhen: some View {
        let weeks = TripNewV143Rules.weeks(from: today)
        let wd = [String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土"), String(localized: "日")]
        return VStack(spacing: 8) {
            HStack { ForEach(wd, id: \.self) { Text($0).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity) } }.padding(.horizontal, 12).padding(.top, 14)
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) { ForEach(week, id: \.self) { d in dayCell(d) } }.padding(.horizontal, 12)
            }
            Text(start == nil ? "出発の日をえらんでください" : "\(TripNewV143Rules.dayCount(start: start, end: end))日間・1日\(TripV143Rules.perDay)枚をみんなで分けて撮る")
                .font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.top, 12)
            Spacer(minLength: 0)
        }
    }

    private func dayCell(_ d: Date) -> some View {
        let cal = Calendar.current
        let ok = TripNewV143Rules.isSelectable(d, today: today)
        let s = start.map { cal.startOfDay(for: $0) }, e = end.map { cal.startOfDay(for: $0) }
        let day = cal.startOfDay(for: d)
        let isEdge = day == s || day == e
        let inside = s != nil && e != nil && day > s! && day < e!
        return Button {
            if !ok { LTHaptics.play(.warning); return }
            LTHaptics.play(.select)
            let r = TripNewV143Rules.pick(d, start: start, end: end)
            start = r.start; end = r.end
        } label: {
            Text("\(cal.component(.day, from: d))").font(LTFont.ui(17, weight: .heavy))
                .foregroundStyle(isEdge ? LTColor.limeInk : (ok ? .white : LTColor.ink2))
                .frame(maxWidth: .infinity).frame(height: 48)
                .background { if isEdge { Circle().fill(Color.white) } else if inside { Rectangle().fill(Color.white.opacity(0.14)) } }
                .contentShape(Rectangle())
        }.buttonStyle(.ltPlain).accessibilityLabel("\(cal.component(.month, from: d))月\(cal.component(.day, from: d))日").accessibilityAddTraits(isEdge ? .isSelected : [])
    }

    // 3 だれと
    private var stepWho: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 10) {
                let list = pickable
                if TripNewFriendsS80.showsLoading(count: list.count, loading: rosterLoading) {
                    ProgressView().tint(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 28)
                        .accessibilityLabel(LTCopy.a11yLoading)
                } else if TripNewFriendsS80.showsEmpty(count: list.count, loading: rosterLoading) {
                    Text(LTCopy.tripNewNoFriends).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 14)
                } else {
                    ForEach(list) { f in
                        let on = invited.contains(f.id)
                        Button { LTHaptics.play(.select); if on { invited.remove(f.id) } else { invited.insert(f.id) } } label: {
                            HStack(spacing: 12) {
                                Group { if let i = f.avatar { Image(uiImage: i).resizable().scaledToFill() } else if let d = f.avatarData, let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(f.name)).overlay(Text(f.initial).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)) } }
                                    .frame(width: 44, height: 44).clipShape(Circle())
                                Text(f.name).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 8)
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(LTFont.fixed(24)).foregroundStyle(on ? LTColor.ink : Color.white.opacity(0.3))
                            }
                            .padding(.horizontal, 14).frame(height: 64).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? LTColor.ink.opacity(0.6) : LTColor.hairline, lineWidth: 1))
                        }.buttonStyle(.lt(.button, haptic: nil)).accessibilityAddTraits(on ? .isSelected : [])
                    }.padding(.horizontal, 16)
                }
            }.padding(.top, 8).padding(.bottom, 12)
        }
    }

    // 4 これで発券する
    private var stepRules: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                rule("camera.on.rectangle", String(localized: "1日\(TripV143Rules.perDay)枚まで"), String(localized: "みんなで分けて撮る"))
                rule("sunrise", String(localized: "次の朝9:00に、みんなでひらく"), String(localized: "撮った日は、だれも見られない"))
                rule("qrcode", String(localized: "このTripだけのQR"), String(localized: "あとからでも、メンバーを追加できる"))
                rule("play.rectangle", String(localized: "Recapが自動でできる"), String(localized: "ひらいた日ごとに、みんなの写真で"))
            }.padding(.horizontal, 16).padding(.top, 12)
            Spacer(minLength: 0)
            if let m = issueFail.message {                                                          // F-F-15:次に 押すまで のこす(時間で 消さない)
                Label(m, systemImage: "exclamationmark.circle").font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20).padding(.bottom, 10).transition(.opacity)
            }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: LTRadius.button + 4, style: .continuous).fill(LTColor.lime.opacity(creating ? 0.4 : 1))
                GeometryReader { g in Rectangle().fill(Color.white.opacity(0.35)).frame(width: g.size.width * holdProgress) }.clipShape(RoundedRectangle(cornerRadius: LTRadius.button + 4, style: .continuous))
                Text(creating ? "つくっています…" : "長押しで発券").font(LTFont.ui(19, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity)
            }
            .frame(height: 64).padding(.horizontal, 16).padding(.bottom, 16)
            .holdToConfirm(duration: 1.5, progress: $holdProgress, isEnabled: !creating, haptics: HoldHaptics(begin: { LTHaptics.play(.printTicket); issueFail.pressBegan() }, update: { _ in }, end: {}), maximumDistance: 60,
                           onBlocked: { LTHaptics.play(.warning) }) { issue() }
            .accessibilityElement(children: .ignore).accessibilityLabel("発券する").accessibilityAddTraits(.isButton).accessibilityHint("長押しで発券します")
            .accessibilityAction { issue() }
        }
    }

    private func rule(_ symbol: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(LTColor.ink).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                Text(sub).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 14).frame(height: 68).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func issue() {
        guard !creating else { return }
        creating = true
        issueFail.pressBegan()
        issueStart = Date()
        focused = false
        seq.lift()                                   // 0秒:説明と ボタンが 消えて、搭乗券が 上へ
        var draft = TripDraft()
        draft.name = cleanName
        draft.start = start ?? today
        draft.end = end ?? (start ?? today)
        draft.invited = invited
        Task { @MainActor in
            let result = await TripCreator.create(draft: draft, cover: nil, friends: pickable, context: modelContext, user: me)
            creating = false
            withAnimation(.easeOut(duration: 0.2)) { holdProgress = 0 }
            switch result {
            case .success(let m):
                made = m
                link = await resolveLink(m)
                await seq.run(reduceMotion: reduceMotion, elapsed: Date().timeIntervalSince(issueStart)) {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) { finalShown = true }       // 振動は ない(v143 の トトンは やめた)
                }
                // 段階80:えらんだ 友だちに 送れなかった 時は だまらない(Trip は できて いる ので リンクで 追加できる)
                if m.invitesFailed { toastCenter.show(LTCopy.tripNewInvitesFailed, kind: .error) }
                // F-F-15:通知の おすすめは 演出が 終わって から(発券の 瞬間に シートを 重ねない)
                try? await Task.sleep(for: .seconds(TripIssueFailureV21.notifAskDelay(reduceMotion: reduceMotion)))
                NotifAskCenter.post(.trip)
            case .failure(let message):
                seq.reset()
                LTHaptics.play(.warning)
                withAnimation(.easeOut(duration: 0.2)) { issueFail.failed(message) }
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    /// QR の 中身(短い リンク → だめなら 今の 長い リンク)。2.5秒で 待ちきれなければ 長い リンクで 先へ
    private func resolveLink(_ m: TripCreator.Made) async -> TripLinkV143.Resolved {
        let fallback = TripLinkV143.Resolved(text: m.link, correction: .m, isShort: false)
        guard let id = m.groupID, let group = (try? modelContext.fetch(FetchDescriptor<LaterGroup>()))?.first(where: { $0.id == id }) else { return fallback }
        return await withTaskGroup(of: TripLinkV143.Resolved?.self) { g in
            g.addTask { @MainActor in await TripLinkV143.resolve(group: group, me: me, context: modelContext) }
            g.addTask { try? await Task.sleep(for: .seconds(2.5)); return nil }
            let first = await g.next() ?? nil
            g.cancelAll()
            return first ?? fallback
        }
    }

    // MARK: 発券の 流れ ・ 最後の 画面(WELCOME ABOARD)

    private var stubDates: String { TripStubRulesV144.dates(start: start ?? today, end: end ?? (start ?? today)) }

    private var issueStage: some View {
        let phase = seq.phase
        let lifted = phase >= .lifting
        let torn = phase >= .torn
        let id = made?.groupID ?? UUID()
        let stubH: CGFloat = 392
        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                // 最後の 画面の 見出し(2.05秒で 下から)
                VStack(spacing: 6) {
                    DisplayTitle(text: "Welcome aboard", size: 48)
                    Text("「\(cleanName)」のTripができました").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white).multilineTextAlignment(.center)
                }
                .padding(.top, 70).frame(height: 168, alignment: .top)
                .opacity(finalShown ? 1 : 0).offset(y: finalShown ? 0 : 24)
                // 半券(搭乗券の 下から 印刷されて 出る。押す ISSUED は 半券だけ)
                TripStubView(code3: TripV143Rules.destinationCode(cleanName), destination: cleanName, dates: stubDates,
                             shortCode: TripV143Rules.code(name: cleanName, id: id), joinLink: link?.text ?? made?.link ?? "https://\(AppLinks.tripHost)",
                             correction: link?.correction ?? .m, style: .issued(stamp: "ISSUED " + Self.nowClock), stampVisible: phase >= .stamped, width: 314)
                    .mask(alignment: .top) { Rectangle().frame(height: reduceMotion ? stubH + 60 : stubH * seq.printed + 12 + (phase >= .stamped ? 60 : 0)) }
                    .opacity(phase >= .printing || reduceMotion && phase >= .torn ? 1 : 0)
                    .keyframeAnimator(initialValue: 0.0, trigger: torn) { v, r in v.rotationEffect(.degrees(reduceMotion ? 0 : r)) } keyframes: { _ in
                        KeyframeTrack { LinearKeyframe(0, duration: 0.01); LinearKeyframe(-2.2, duration: 0.2); LinearKeyframe(0.7, duration: 0.2); LinearKeyframe(0, duration: 0.2) }
                    }
                    .offset(y: torn || reduceMotion ? 0 : 16)
                    .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.78), value: torn)
                Spacer(minLength: 0)
                VStack(spacing: 4) {
                    HStack(spacing: 10) {
                        Button { LTHaptics.play(.tap); showShare = true } label: {
                            HStack(spacing: 8) { Image(systemName: "link"); Text("リンクで追加") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                                .frame(maxWidth: .infinity).frame(height: 56).background(LTColor.lime, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }.buttonStyle(.lt(.button, haptic: nil))
                        Button { saveStub() } label: {
                            HStack(spacing: 8) { Image(systemName: "arrow.down.to.line"); Text("QRを保存") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).frame(height: 56).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
                        }.buttonStyle(.lt(.button, haptic: nil))
                    }
                    // 字だけの ボタン(「あとで」は なくした。同じ 所へ 行く ので)
                    Button { LTHaptics.play(.tap); openTrip() } label: {
                        Text("Tripを見る").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 44)
                    }.buttonStyle(.ltPlain).padding(.top, 4)
                }
                .padding(.horizontal, 16).padding(.bottom, 14).opacity(finalShown ? 1 : 0).offset(y: finalShown ? 0 : 20)
                .allowsHitTesting(finalShown)
            }
            // 搭乗券:0秒で 上へ 36pt ・ 0.84倍。ちぎれたら 上へ 飛んで 消える
            ticket.padding(.horizontal, 16).padding(.top, 64)
                .scaleEffect(lifted && !reduceMotion ? 0.84 : 1, anchor: .top)
                .offset(y: torn ? -700 : (lifted && !reduceMotion ? -36 : 0))
                .opacity(torn ? 0 : 1)
                .animation(reduceMotion ? nil : (torn ? .easeIn(duration: 0.55) : .easeOut(duration: 0.32)), value: lifted)
                .animation(reduceMotion ? nil : .easeIn(duration: 0.55), value: torn)
                .allowsHitTesting(false)
        }
        .sheet(isPresented: $showShare) {
            // F-F-19:部屋の「メンバーを追加」と 同じ v164 の 文 + 同じ ドメインの /t/<KEY>
            ShareSheet(activityItems: [LattagShareItem.trip(text: TripNewShareV143.text(name: cleanName, link: link?.text ?? made?.link), groupName: cleanName)]) { _ in showShare = false }
        }
    }

    private static var nowClock: String { LTCopy.clock(Date()) }

    private func openTrip() {
        guard let m = made else { onClose(); return }
        onCreated(m.name)
        onClose()
        if let id = m.groupID { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onOpenTrip(id) } }
    }

    /// 「QRを保存」:半券ごと 画像に して 保存(ImageRenderer・scale 3)
    @MainActor private func saveStub() {
        guard let m = made else { return }
        let stub = TripStubView(code3: TripV143Rules.destinationCode(cleanName), destination: cleanName, dates: stubDates, shortCode: TripV143Rules.code(name: cleanName, id: m.groupID ?? UUID()),
                                joinLink: link?.text ?? m.link, correction: link?.correction ?? .m, style: .issued(stamp: "ISSUED " + Self.nowClock), width: 314).padding(24).background(LTColor.sheet)
        guard let img = LTExportImage.uiImage(scale: 3, { stub }) else { return }   // 段階26:字は 標準の 大きさ
        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
        LTHaptics.play(.tap)
        toastCenter.show(String(localized: "保存しました"), kind: .success)
    }
}

/// F-F-19:新しい Trip の「リンクで追加」の 文(v164 の tripText。リンクが なければ 文だけ)
enum TripNewShareV143 {
    static func text(name: String, link: String?) -> String {
        guard let link, let url = URL(string: link) else { return String(localized: "「\(name)」の写真、みんなで撮ろう") }
        return ShareCardRulesV164.tripText(name: name, link: url)
    }
}


// 段階80:Trip を つくる「だれと行く?」に 出す 友だち と、えらんだ 人への 招待。
// 前は 呼ぶ 側(TodayView)が「いっしょの グループの 人」(CloudKit の 共有の メンバー)だけを わたして いて、
// サーバーの 友だち(Worker + D1 ・ CLAUDE v103)が 1人も 出なかった(「友だちがいなくても…」だけ)。
// さらに えらんでも、サーバーモードでは 招待カード(公開DB)が 止まって いて だれにも 届かなかった。
// 今は:サーバーの 友だち(FriendFeedStore の roster)を 先に 出し、えらんだ 人には Worker の
// POST /v1/trip-invites/:tripId/friends で 招待を 送る(相手の お知らせの Trip の 行 + 通知)。

enum TripNewFriendsS80 {
    /// 出す 友だち。サーバーの 友だち(uid)→ 呼ぶ 側の 一覧(CloudKit の ID)の 順 ・ 同じ ID は 1人 ・ ブロックした 人は 出さない。
    /// 呼ぶ 側の 一覧は 招待カードが 届く 時(`baseInvitable` = CloudKit の カードが 使える)だけ 出す
    /// (届かない 人を えらべる ように すると、えらんでも だまって 落ちる)
    static func list(base: [GroupCreateFriend], roster: [RosterCache.Person]?, baseInvitable: Bool, blocked: Set<String> = [],
                     avatar: (RosterCache.Person) -> UIImage? = { _ in nil }) -> [GroupCreateFriend] {
        var out: [GroupCreateFriend] = []
        var seen = Set<String>()
        for p in roster ?? [] where !blocked.contains(p.uid) && seen.insert(p.uid).inserted {
            out.append(GroupCreateFriend(id: p.uid, name: p.name.isEmpty ? LTCopy.wordFriend : p.name, avatarData: nil,
                                         seed: LattagFriends.uuid(for: p.uid), avatar: avatar(p), viaServer: true))
        }
        guard baseInvitable else { return out }
        for f in base where !blocked.contains(f.id) && seen.insert(f.id).inserted { out.append(f) }
        return out
    }

    /// 読みこみ中の 丸を 出すか(出せる 人が まだ いない 間 だけ。1人でも いれば 一覧を 出す)
    static func showsLoading(count: Int, loading: Bool) -> Bool { count == 0 && loading }

    /// 「友だちがいなくても、つくれます」を 出すか(読みおわって 本当に 0人の 時 だけ)
    static func showsEmpty(count: Int, loading: Bool) -> Bool { count == 0 && !loading }

    /// 一覧から 消えた 人(友だちを やめた ・ ブロック)の えらびを 外す
    static func pruned(_ invited: Set<String>, to friends: [GroupCreateFriend]) -> Set<String> {
        invited.intersection(friends.map(\.id))
    }
}

enum TripFriendInviteRulesS80 {
    /// サーバーが 1回で 受けとる 人数の 上限(lattag-server の friendsBody と 同じ)
    static let maxPerCall = 30

    /// 送る uid(空 ・ 重複を 外す ・ 順は そのまま ・ 上限まで)
    static func payload(_ uids: [String]) -> [String] {
        var seen = Set<String>()
        return Array(uids.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(maxPerCall))
    }

    /// えらんだ 人を 届け方で わける(一覧の 順)。server = Worker の 招待 ・ cloud = CloudKit の 招待カード
    static func split(invited: Set<String>, friends: [GroupCreateFriend]) -> (server: [String], cloud: [String]) {
        let picked = friends.filter { invited.contains($0.id) }
        return (picked.filter(\.viaServer).map(\.id), picked.filter { !$0.viaServer }.map(\.id))
    }

    /// 送れなかった 人が いるか(返事が ない = 全員 送れて いない)。サーバーが 外した 人(友だちで なくなった 等)は 数えない
    static func failed(requested: [String], sent: [String]?) -> Bool { !requested.isEmpty && sent == nil }

    // MARK: お知らせ(受け取った 側)

    static let cardPrefix = "srv-"

    /// サーバーの 招待 → お知らせの カード(状態は 端末の InviteCardStore)
    static func card(_ i: TripInviteAPI.InboxItem, status: InviteCardStatus) -> FriendInviteCard {
        FriendInviteCard(id: cardPrefix + i.id, fromName: i.fromName.isEmpty ? LTCopy.wordFriend : i.fromName, groupName: i.groupName,
                         memberCount: i.memberCount, shareURL: URL(string: i.shareURL), status: status)
    }

    /// お知らせの カードの id → サーバーの 招待の id(サーバーの カードで なければ nil)
    static func serverID(cardID: String) -> String? {
        cardID.hasPrefix(cardPrefix) ? String(cardID.dropFirst(cardPrefix.count)) : nil
    }
}
