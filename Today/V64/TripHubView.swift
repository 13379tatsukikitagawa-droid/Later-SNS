import SwiftUI

/// v132 1章:Trip の 一覧(Home の Trip ページ ・ きのうの Trip タブの どちらも これ 1つ)。
/// 週の 帯(箱 なし)→ Boarding(搭乗パスの 束)→ ひらいた 写真 → 新しい Trip / KEY → Album。
struct TripHubView: View {
    var items: [TripHubItem]
    var now: Date = Date()
    var onOpen: (UUID) -> Void = { _ in }
    var onNew: () -> Void = {}
    var onJoinKey: () -> Void = {}
    /// v143:この Trip の QR の シート
    var onQR: (UUID) -> Void = { _ in }
    @Binding var position: ScrollPosition
    var topInset: CGFloat = 118
    /// v134:大見出し(Barlow ・ 例 "Trip")。nil なら 出さない
    var title: String? = nil
    var onScroll: (CGFloat) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var weekOffset = 0
    @State private var picked: Date?
    @State private var frontRequest: UUID?
    @State private var note: String?
    @State private var frontID: UUID?

    private static let wd = ["月", "火", "水", "木", "金", "土", "日"]
    private var cal: Calendar { .current }
    private var thisWeek: Date { TripHubRules.weekStart(of: now, cal: cal) }
    private var week: Date { cal.date(byAdding: .day, value: weekOffset * 7, to: thisWeek) ?? thisWeek }

    private func phaseOf(_ t: TripHubItem) -> (phase: TripPhase, needsDates: Bool) { TripHubRules.phase(start: t.start, end: t.end, created: t.created, now: now, cal: cal) }
    private var live: [TripHubItem] { items.filter { phaseOf($0).phase == .live }.sorted { ($0.start ?? $0.created) > ($1.start ?? $1.created) } }
    private var upcoming: [TripHubItem] { items.filter { phaseOf($0).phase == .upcoming }.sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) } }
    private var ended: [TripHubItem] { items.filter { phaseOf($0).phase == .ended }.sorted { ($0.end ?? $0.created) > ($1.end ?? $1.created) } }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: topInset)
                if let title { DisplayTitle(text: title, size: 64).padding(.horizontal, 20).padding(.bottom, 12) }
                if items.isEmpty { TripEmptyV143(onNew: onNew, onJoin: onJoinKey) }
                else {
                    if let front = live.first ?? upcoming.first { ticket(front).padding(.horizontal, 14) }
                    actions.padding(.horizontal, 14).padding(.top, 12)
                    let rest = (live.dropFirst().map { $0 } + upcoming.filter { $0.id != (live.first ?? upcoming.first)?.id })
                    if !rest.isEmpty { section("これから", sub: nil).padding(.top, 28); VStack(spacing: 8) { ForEach(rest) { smallRow($0) } }.padding(.horizontal, 14) }
                    if !ended.isEmpty { endedSection }
                }
                Color.clear.frame(height: 140)
            }
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, v in onScroll(v) }
    }

    // MARK: 搭乗券(紙)。左 = Trip を ひらく / 右の 半券 = この Trip の QR + 9:00 までの 時間(押すと QR の シート)

    private func ticket(_ t: TripHubItem) -> some View {
        let f = DateFormatter(); f.dateFormat = "M.d"
        let (phase, _) = phaseOf(t)
        let total = (t.start != nil && t.end != nil) ? TripHubRules.totalDays(start: t.start!, end: t.end!, cal: cal) : nil
        let dayNo = t.start.map { TripHubRules.dayNumber(start: $0, now: now, cal: cal) } ?? 1
        let dayText: String = phase == .upcoming ? "あと\(t.start.map { TripHubRules.daysUntil($0, now: now, cal: cal) } ?? 0)日" : (total.map { "\(dayNo)日目 / \($0)日間" } ?? "\(dayNo)日目")
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        let next = nine > now ? nine : (cal.date(byAdding: .day, value: 1, to: nine) ?? nine.addingTimeInterval(86400))
        return HStack(spacing: 0) {
            Button { LTHaptics.play(.tap); onOpen(t.id) } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("LATTAG TRIP").font(LTFont.ui(12.5, weight: .heavy)).tracking(1.6).foregroundStyle(LTColor.paperLabel)
                        Spacer(minLength: 4)
                        HStack(spacing: 6) { Circle().fill(LTColor.lime).frame(width: 8, height: 8); Text(dayText).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7) }
                            .padding(.horizontal, 12).frame(height: 32).background(Color(hex6: 0x111111), in: Capsule())
                    }
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        Text(TripV143Rules.destinationCode(t.name)).font(LTFont.display(66)).foregroundStyle(LTColor.paperInk)
                        Text(t.name).font(LTFont.ui(19, weight: .heavy)).foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    if let s = t.start, let e = t.end {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 0) { Text("FROM").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel); Text(f.string(from: s)).font(LTFont.display(26)).foregroundStyle(LTColor.paperInk) }
                            Rectangle().fill(LTColor.paperInk2.opacity(0.4)).frame(height: 1).overlay(Circle().fill(LTColor.paperInk).frame(width: 9, height: 9))
                            VStack(alignment: .trailing, spacing: 0) { Text("TO").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel); Text(f.string(from: e)).font(LTFont.display(26)).foregroundStyle(LTColor.paperInk) }
                        }
                    }
                    HStack(spacing: 8) {
                        HStack(spacing: -10) { ForEach(Array(t.memberImages.prefix(4).enumerated()), id: \.offset) { i, img in ticketFace(img, t.memberNames[safe: i] ?? "", 34) } }
                        Text("\(t.members)人").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.paperInk2)
                        Spacer(minLength: 4)
                        (Text("きょう ").foregroundColor(LTColor.paperInk2) + Text("\(t.shotsToday)").font(LTFont.display(22)).foregroundColor(LTColor.paperInk) + Text(" / \(t.perDay)枚").foregroundColor(LTColor.paperInk2))
                            .font(LTFont.ui(13.5, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("\(t.name)をひらく。\(dayText)。きょう\(t.shotsToday)枚、\(t.perDay)枚まで")
            Rectangle().fill(.clear).frame(width: 1).overlay(Rectangle().stroke(style: StrokeStyle(lineWidth: 1.4, dash: [5, 4])).foregroundColor(LTColor.paperInk2.opacity(0.4)))
            Button { LTHaptics.play(.sheet); onQR(t.id) } label: {
                VStack(spacing: 6) {
                    Image(systemName: "qrcode").font(LTFont.fixed(44, weight: .regular)).foregroundStyle(LTColor.paperInk)
                        .frame(width: 84, height: 84).background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Text("9:00に\nひらく").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel).multilineTextAlignment(.center)
                    Text(timerInterval: now...max(next, now.addingTimeInterval(1)), countsDown: true).font(LTFont.display(24)).monospacedDigit().foregroundStyle(LTColor.paperInk).lineLimit(1).minimumScaleFactor(0.6)
                }.frame(width: 116).padding(.vertical, 12).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("\(t.name)のQRをひらく")
        }
        .background(LTColor.paper, in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous))
    }

    private func ticketFace(_ img: UIImage?, _ name: String, _ size: CGFloat) -> some View {
        ZStack {
            if let img { Image(uiImage: img).resizable().scaledToFill() }
            else { Circle().fill(HomeV134Parts.color(name)).overlay(Text(String(name.prefix(1))).font(LTFont.fixed(size * 0.42, weight: .heavy)).foregroundStyle(.white)) }
        }.frame(width: size, height: size).clipShape(Circle()).overlay(Circle().strokeBorder(LTColor.paper, lineWidth: 2))
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button { LTHaptics.play(.tap); onNew() } label: {
                HStack(spacing: 8) { Image(systemName: "plus").foregroundStyle(LTColor.lime); Text("新しいTrip") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 56).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
            }.buttonStyle(PressShrinkStyle())
            Button { LTHaptics.play(.tap); onJoinKey() } label: {
                HStack(spacing: 8) { Image(systemName: "viewfinder"); Text("QRで参加") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 56).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
            }.buttonStyle(PressShrinkStyle())
        }
    }

    private func section(_ title: String, sub: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(LTFont.ui(24, weight: .heavy)).foregroundStyle(.white)
            Spacer()
            if let sub { Text(sub).font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2) }
        }.padding(.horizontal, 20).padding(.bottom, 12)
    }

    /// 「これから」の Trip(小さい 行)
    private func smallRow(_ t: TripHubItem) -> some View {
        let f = DateFormatter(); f.dateFormat = "M.d"
        let until = t.start.map { TripHubRules.daysUntil($0, now: now, cal: cal) }
        return Button { LTHaptics.play(.tap); onOpen(t.id) } label: {
            HStack(spacing: 12) {
                Text(TripV143Rules.destinationCode(t.name)).font(LTFont.display(30)).foregroundStyle(LTColor.paperInk).frame(width: 64, height: 48).background(LTColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                    Text([t.start.map { f.string(from: $0) }, t.end.map { f.string(from: $0) }].compactMap { $0 }.joined(separator: " – ") + " · \(t.members)人").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                }
                Spacer()
                if let until { Text(until == 0 ? "きょうから" : "あと\(until)日").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2) }
            }.padding(.horizontal, 12).frame(height: 68).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }.buttonStyle(PressShrinkStyle())
    }

    // MARK: おわった Trip(写真の 表紙 + ▶ Recap・2列)

    private var endedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            section("おわったTrip", sub: ended.contains { $0.photoCount > 0 } ? "Recapができています" : nil).padding(.top, 30)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(ended) { t in endedCard(t) }
            }.padding(.horizontal, 14)
        }
    }

    private func endedCard(_ t: TripHubItem) -> some View {
        let f = DateFormatter(); f.dateFormat = "M.dd"
        let range = [t.start, t.end].compactMap { $0 }.map { f.string(from: $0) }.joined(separator: " – ")
        return Button { LTHaptics.play(.tap); onOpen(t.id) } label: {
            ZStack(alignment: .bottomLeading) {
                Group { if let c = t.cover { Image(uiImage: c).resizable().scaledToFill() } else { LinearGradient(colors: [Color(hex6: 0x3A3A3F), Color(hex6: 0x1C1C1F)], startPoint: .top, endPoint: .bottom) } }
                    .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(LTFont.ui(19, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                    Text("\(range) · \(t.members)人 · \(t.photoCount)枚").font(LTFont.ui(12, weight: .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.7)
                }.padding(12)
            }
            .overlay(alignment: .topLeading) {
                if t.photoCount > 0 {                                                   // F-F-21:押せない 札は ライムに しない(押すと カード全体 = 部屋。Recap は 部屋の メニュー)
                    HStack(spacing: 5) { Image(systemName: "play.fill").font(LTFont.fixed(11, weight: .bold)); Text("Recap").font(LTFont.ui(TripEndedBadgeV21.textSize, weight: .heavy)) }
                        .foregroundStyle(LTColor.ink).padding(.horizontal, 10).frame(height: TripEndedBadgeV21.height)
                        .background(TripEndedBadgeV21.fill, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1)).padding(10)
                        .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        }.buttonStyle(PressShrinkStyle()).accessibilityLabel(t.photoCount > 0 ? "\(t.name)。おわったTrip。Recapあり" : "\(t.name)。おわったTrip")
    }
}

/// F-F-21:おわった Trip の カードの「▶ Recap」の 札。ボタンでは ない ので ライムに しない(暗い 板 + ink の 字)
enum TripEndedBadgeV21 {
    static let isButton = false
    static let usesLime = false
    static let height: CGFloat = 28
    static let textSize: CGFloat = 13
    static let fill = Color.black.opacity(0.55)
}

/// Trip が 0の 時(見本 72):点線の 搭乗券「WHERE TO?」+ 行き先の アイデア + [Tripをつくる] [QRかリンクで参加]
struct TripEmptyV143: View {
    var onNew: () -> Void
    var onJoin: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 8) {
                Text("WHERE TO?").font(LTFont.display(54)).foregroundStyle(LTColor.paperInk)
                Text("旅行の写真を、みんなで撮る").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.paperInk)
                Text("1日\(TripV143Rules.perDay)枚までみんなで撮れて、次の朝9:00にまとめて見られます。").font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.paperInk2).multilineTextAlignment(.center)
            }
            .padding(20).frame(maxWidth: .infinity).background(LTColor.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: LTRadius.pass, style: .continuous).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6])).foregroundColor(LTColor.paperInk2.opacity(0.5)))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["京都", "大阪", "沖縄", "修学旅行", "部活の合宿", "卒業旅行"], id: \.self) { w in
                        Text(w).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 40).background(LTColor.surface1, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
                    }
                }
            }.accessibilityHidden(true)
            Button { LTHaptics.play(.tap); onNew() } label: {
                Text("Tripをつくる").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 56).background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            }.buttonStyle(PressShrinkStyle())
            Button { LTHaptics.play(.tap); onJoin() } label: {
                Text("QRかリンクで参加").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52)
                    .overlay(RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1.2))
            }.buttonStyle(PressShrinkStyle())
        }.padding(.horizontal, 14)
    }
}
