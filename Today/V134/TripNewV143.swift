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
    struct Rows { static let places = ["京都", "大阪", "沖縄", "北海道", "東京", "福岡", "名古屋", "金沢", "広島", "箱根", "横浜", "神戸", "仙台"]
        static let school = ["修学旅行", "部活の合宿", "卒業旅行", "近所", "遠足", "文化祭", "オープンキャンパス"]
        static let season = ["花火大会", "初詣", "海", "誕生日", "夏祭り", "お花見", "紅葉"]
        static let holiday = ["テーマパーク", "スキー合宿", "ライブ遠征", "週末ドライブ", "キャンプ", "日帰り旅"]
        static let all: [(title: String, words: [String], seconds: Double, reverse: Bool)] = [
            ("場所", places, 44, false), ("学校の行事", school, 40, false), ("季節やできごと", season, 36, false), ("休み", holiday, 48, true)]
    }

    static let maxName = 14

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

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var profiles: [UserProfile]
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
    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var cleanName: String { TripNewV143Rules.cleanName(name) }
    private var canNext: Bool {
        switch step { case 0: return !cleanName.isEmpty; case 1: return start != nil; default: return true }
    }
    private let titles = ["どこへ行く?", "いつ?", "だれと行く?", "これで発券する"]

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            if seq.phase != .rules { issueStage } else { wizard }
        }
        .ltToastHost(.underBar, center: toastCenter)
        .preferredColorScheme(.dark)
    }

    // MARK: ウィザード

    private var wizard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { LTHaptics.play(.tap); if step == 0 { onClose() } else { go(step - 1) } } label: {
                    Image(systemName: step == 0 ? "xmark" : "chevron.left").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
                }.buttonStyle(PressShrinkStyle()).accessibilityLabel(step == 0 ? "とじる" : "もどる")
                HStack(spacing: 5) { ForEach(0..<4, id: \.self) { i in Capsule().fill(i <= step ? LTColor.lime : Color.white.opacity(0.14)).frame(height: 4) } }
                Text("\(step + 1) / 4").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(width: 44, alignment: .trailing)
                    .accessibilityLabel(HomeV134Rules.spokenStep(step, of: 4))      // F-Z-24:「4段のうち1段目」(見た目の 数字は そのまま)
            }.padding(.horizontal, 16).padding(.top, 8)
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
            if canNext { go(step + 1) } else { LTHaptics.play(.warning); toastCenter.show(step == 0 ? "行き先か、旅の名前を入れてください" : "日にちをえらんでください", kind: .error) }
        } label: {
            Text("つぎへ").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(canNext ? LTColor.limeInk : LTColor.ink2).frame(maxWidth: .infinity).frame(height: 56)
                .background(canNext ? Color.white : Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
        }.buttonStyle(PressShrinkStyle())
    }

    // 搭乗券(紙)。答えるたびに 書きかわる
    private var ticket: some View {
        let f = DateFormatter(); f.dateFormat = "M.d"
        let code = TripV143Rules.destinationCode(cleanName)
        return HStack(spacing: 12) {
            Text(cleanName.isEmpty ? "—" : code).font(LTFont.display(56)).foregroundStyle(LTColor.paperInk).frame(minWidth: 96, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(cleanName.isEmpty ? "どこへ行く?" : cleanName).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(cleanName.isEmpty ? LTColor.paperLabel : LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 6) {
                    Text(start.map { f.string(from: $0) } ?? "—").font(LTFont.display(22))
                    Text("→").font(LTFont.ui(14, weight: .heavy))
                    Text(end.map { f.string(from: $0) } ?? (start == nil ? "—" : f.string(from: start!))).font(LTFont.display(22))
                }.foregroundStyle(LTColor.paperInk2)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(max(1, TripNewV143Rules.dayCount(start: start, end: end)))日間").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.paperInk)
                Text("\(invited.count + 1)人").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.paperInk2)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(height: 96)
        .background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: cleanName)
        .accessibilityElement(children: .ignore).accessibilityLabel("搭乗券。\(cleanName.isEmpty ? "行き先はまだ" : cleanName)。\(TripNewV143Rules.dayCount(start: start, end: end))日間。\(invited.count + 1)人")
    }

    // 1 どこへ
    private var stepWhere: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "airplane").foregroundStyle(LTColor.lime)
                TextField("", text: $name, prompt: Text("行き先か、旅の名前").foregroundColor(LTColor.ink2))
                    .font(LTFont.ui(19, weight: .heavy)).foregroundStyle(.white).tint(LTColor.lime).focused($focused).submitLabel(.done)
                    .onChange(of: name) { _, v in if v.count > TripNewV143Rules.maxName { name = String(v.prefix(TripNewV143Rules.maxName)) } }
                Text("\(cleanName.count)/\(TripNewV143Rules.maxName)").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).monospacedDigit()
            }
            .padding(.horizontal, 16).frame(height: 56).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(focused ? LTColor.lime.opacity(0.7) : LTColor.hairline2, lineWidth: 1.5))
            .padding(.horizontal, 16).padding(.top, 14)
            ForEach(Array(TripNewV143Rules.Rows.all.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 20)
                    MarqueeFlow(words: row.words, secondsPerLoop: row.seconds, reverse: row.reverse, paused: showShare) { w in
                        Button { LTHaptics.play(.select); name = w; focused = false } label: {
                            Text(w).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(cleanName == w ? LTColor.limeInk : .white).padding(.horizontal, 16).frame(height: 44)
                                .background(cleanName == w ? Color.white : LTColor.surface1, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(.top, 6)
            Spacer(minLength: 0)
        }
    }

    // 2 いつ(5週のカレンダー)
    private var stepWhen: some View {
        let weeks = TripNewV143Rules.weeks(from: today)
        let wd = ["月", "火", "水", "木", "金", "土", "日"]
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
        }.buttonStyle(.plain).accessibilityLabel("\(cal.component(.month, from: d))月\(cal.component(.day, from: d))日").accessibilityAddTraits(isEdge ? .isSelected : [])
    }

    // 3 だれと
    private var stepWho: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 10) {
                if friends.isEmpty {
                    Text(LTCopy.tripNewNoFriends).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 14)
                } else {
                    ForEach(friends) { f in
                        let on = invited.contains(f.id)
                        Button { LTHaptics.play(.select); if on { invited.remove(f.id) } else { invited.insert(f.id) } } label: {
                            HStack(spacing: 12) {
                                Group { if let d = f.avatarData, let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(f.name)).overlay(Text(f.initial).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)) } }
                                    .frame(width: 44, height: 44).clipShape(Circle())
                                Text(f.name).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                                Spacer()
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 24)).foregroundStyle(on ? LTColor.lime : Color.white.opacity(0.3))
                            }
                            .padding(.horizontal, 14).frame(height: 64).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? LTColor.lime.opacity(0.5) : LTColor.hairline, lineWidth: 1))
                        }.buttonStyle(PressShrinkStyle()).accessibilityAddTraits(on ? .isSelected : [])
                    }.padding(.horizontal, 16)
                }
            }.padding(.top, 8).padding(.bottom, 12)
        }
    }

    // 4 これで発券する
    private var stepRules: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                rule("camera.on.rectangle", "1日\(TripV143Rules.perDay)枚まで", "みんなで分けて撮る")
                rule("sunrise", "次の朝9:00に、みんなでひらく", "撮った日は、だれも見られない")
                rule("qrcode", "このTripだけのQR", "あとからでも、メンバーを追加できる")
                rule("play.rectangle", "Recapが自動でできる", "ひらいた日ごとに、みんなの写真で")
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
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(LTColor.lime).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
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
            let result = await TripCreator.create(draft: draft, cover: nil, friends: friends, context: modelContext, user: me)
            creating = false
            withAnimation(.easeOut(duration: 0.2)) { holdProgress = 0 }
            switch result {
            case .success(let m):
                made = m
                link = await resolveLink(m)
                await seq.run(reduceMotion: reduceMotion, elapsed: Date().timeIntervalSince(issueStart)) {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) { finalShown = true }       // 振動は ない(v143 の トトンは やめた)
                }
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
                        }.buttonStyle(PressShrinkStyle())
                        Button { saveStub() } label: {
                            HStack(spacing: 8) { Image(systemName: "arrow.down.to.line"); Text("QRを保存") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).frame(height: 56).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
                        }.buttonStyle(PressShrinkStyle())
                    }
                    // 字だけの ボタン(「あとで」は なくした。同じ 所へ 行く ので)
                    Button { LTHaptics.play(.tap); openTrip() } label: {
                        Text("Tripを見る").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 44)
                    }.buttonStyle(.plain).padding(.top, 4)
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

    private static var nowClock: String { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: Date()) }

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
                                joinLink: link?.text ?? m.link, correction: link?.correction ?? .m, style: .issued(stamp: "ISSUED " + Self.nowClock), width: 314).padding(24).background(Color(hex6: 0x0B0B0D))
        guard let img = LTExportImage.uiImage(scale: 3, { stub }) else { return }   // 段階26:字は 標準の 大きさ
        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
        LTHaptics.play(.tap)
        toastCenter.show("保存しました", kind: .success)
    }
}

/// F-F-19:新しい Trip の「リンクで追加」の 文(v164 の tripText。リンクが なければ 文だけ)
enum TripNewShareV143 {
    static func text(name: String, link: String?) -> String {
        guard let link, let url = URL(string: link) else { return "「\(name)」の写真、みんなで撮ろう" }
        return ShareCardRulesV164.tripText(name: name, link: url)
    }
}
