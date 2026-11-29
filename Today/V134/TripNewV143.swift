import SwiftUI
import SwiftData

// v143 Phase 4:Trip を つくる(見本 73〜78)。搭乗券が できていく 4ステップ:
// どこへ行く? → いつ? → だれと行く? → これで発券する(長押し)。答える たびに 上の 券が 書きかわる。
// 保存は 今の `TripCreator`(LaterGroup + 共有 + 招待)。QR・リンクで 追加は 発券の あと(グループが できて から)。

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
    @State private var error: String?
    @State private var made: TripCreator.Made?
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
            if let made { issued(made) } else { wizard }
            if let error { Text(error).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 10).background(Color(hex6: 0xFF4F4F), in: Capsule()).frame(maxHeight: .infinity, alignment: .top).padding(.top, 100) }
        }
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
            if canNext { go(step + 1) } else { LTHaptics.play(.warning); error = step == 0 ? "行き先か、旅の名前を入れてください" : "日にちをえらんでください"; DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { error = nil } }
        } label: {
            Text("つぎへ").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(canNext ? LTColor.limeInk : LTColor.ink3).frame(maxWidth: .infinity).frame(height: 56)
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
                TextField("", text: $name, prompt: Text("行き先か、旅の名前").foregroundColor(LTColor.ink3))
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
                    MarqueeFlow(words: row.words, secondsPerLoop: row.seconds, reverse: row.reverse) { w in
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
                .foregroundStyle(isEdge ? LTColor.limeInk : (ok ? .white : LTColor.ink3))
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
                    Text("ともだちがいなくても、つくれます。QRやリンクで追加するのは、発券のあとです。").font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2)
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
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: LTRadius.button + 4, style: .continuous).fill(LTColor.lime.opacity(creating ? 0.4 : 1))
                GeometryReader { g in Rectangle().fill(Color.white.opacity(0.35)).frame(width: g.size.width * holdProgress) }.clipShape(RoundedRectangle(cornerRadius: LTRadius.button + 4, style: .continuous))
                Text(creating ? "つくっています…" : "長押しで発券").font(LTFont.ui(19, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity)
            }
            .frame(height: 64).padding(.horizontal, 16).padding(.bottom, 16)
            .holdToConfirm(duration: 1.5, progress: $holdProgress, isEnabled: !creating, haptics: HoldHaptics(begin: { LTHaptics.play(.printTicket) }, update: { _ in }, end: {}), maximumDistance: 60,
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
                LTHaptics.play(.tear)               // 半券が ちぎれる
                NotifAskCenter.post(.trip)
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { made = m }
            case .failure(let message):
                LTHaptics.play(.warning); error = message
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { error = nil }
            }
        }
    }

    // MARK: 発券のあと(WELCOME ABOARD)

    private func issued(_ m: TripCreator.Made) -> some View {
        IssuedTripV143(made: m, me: me, onShow: { if let id = m.groupID { onCreated(m.name); onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onOpenTrip(id) } } else { onCreated(m.name); onClose() } },
                       onClose: { onCreated(m.name); onClose() })
    }
}

private struct IssuedTripV143: View {
    let made: TripCreator.Made
    var me: UserProfile?
    var onShow: () -> Void
    var onClose: () -> Void
    @Environment(\.modelContext) private var context
    @State private var resolved: TripLinkV143.Resolved?
    @State private var showShare = false
    @State private var toast: String?

    var body: some View {
        VStack(spacing: 14) {
            DisplayTitle(text: "Welcome aboard", size: 44).padding(.top, 24)
            Text("「\(made.name)」のTripができました").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
            VStack(spacing: 10) {
                Text(TripV143Rules.code(name: made.name, id: made.groupID ?? UUID())).font(LTFont.stamp(17)).foregroundStyle(LTColor.paperInk)
                if let resolved { TripQRView(text: resolved.text, correction: resolved.correction, size: 200) }
                else { ProgressView().tint(LTColor.paperInk).frame(width: 220, height: 220) }
            }
            .padding(18).background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous))
            HStack(spacing: 10) {
                Button { LTHaptics.play(.tap); showShare = true } label: { pill("link", "リンクで追加") }.buttonStyle(PressShrinkStyle())
                Button { saveQR() } label: { pill("arrow.down.to.line", "QRを保存") }.buttonStyle(PressShrinkStyle()).disabled(resolved == nil)
            }.padding(.horizontal, 16)
            Spacer(minLength: 0)
            Button { LTHaptics.play(.tap); onShow() } label: {
                Text("Tripを見る").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 56)
                    .background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            }.buttonStyle(PressShrinkStyle()).padding(.horizontal, 16)
            Button("あとで", action: onClose).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(height: 44).padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { if let toast { Text(toast).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 60) } }
        .task { await load() }
        .sheet(isPresented: $showShare) {
            ShareSheet(activityItems: [InviteConfig.shareMessage(groupName: made.name, url: URL(string: resolved?.text ?? made.link) ?? URL(string: made.link)!)]) { _ in showShare = false }
        }
    }

    private func pill(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 8) { Image(systemName: symbol); Text(title) }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 54)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
    }

    private func load() async {
        guard let id = made.groupID, let group = (try? context.fetch(FetchDescriptor<LaterGroup>()))?.first(where: { $0.id == id }) else { return }
        resolved = await TripLinkV143.resolve(group: group, me: me, context: context)
    }

    @MainActor private func saveQR() {
        guard let resolved else { return }
        let card = VStack(spacing: 14) {
            Text("LATTAG TRIP").font(LTFont.stamp(15)).foregroundStyle(LTColor.paperInk)
            TripQRView(text: resolved.text, correction: resolved.correction, size: 280)
            Text(made.name).font(LTFont.ui(26, weight: .heavy)).foregroundStyle(LTColor.paperInk)
        }.padding(28).background(LTColor.paper)
        let r = ImageRenderer(content: card); r.scale = 3
        guard let img = r.uiImage else { return }
        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
        LTHaptics.play(.success)
        withAnimation { toast = "保存しました" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation { toast = nil } }
    }
}
