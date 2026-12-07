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
    @State private var visibleHeight: CGFloat = 0

    /// 0件の 中身に つかう 高さ(上の バーの 下 〜 下の バーの 上)
    private var emptyHeight: CGFloat {
        let legacy: Bool = { if #available(iOS 26.0, *) { return false } else { return true } }()
        return TripEmptyLayoutV44.available(visibleHeight: visibleHeight, topInset: topInset, legacyBar: legacy)
    }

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
                if items.isEmpty {
                    // 段階44:0件は 見える 高さに 合わせて 縦に そろえる(題 → 紙の カード → 地名 ・ ボタン は 下の バーの すぐ 上)
                    let compact = TripEmptyLayoutV44.isCompact(available: emptyHeight)
                    VStack(alignment: .leading, spacing: 0) {
                        if let title { DisplayTitle(text: title, size: compact ? TripEmptyLayoutV44.titleCompact : 64).padding(.horizontal, 20) }
                        TripEmptyV143(onNew: onNew, onJoin: onJoinKey, compact: compact)
                    }
                    .frame(minHeight: emptyHeight > 0 ? emptyHeight : nil, alignment: .top)
                } else {
                if let title { DisplayTitle(text: title, size: 64).padding(.horizontal, 20).padding(.bottom, 12) }
                    if let front = live.first ?? upcoming.first { ticket(front).padding(.horizontal, 14) }
                    actions.padding(.horizontal, 14).padding(.top, 12)
                    let rest = (live.dropFirst().map { $0 } + upcoming.filter { $0.id != (live.first ?? upcoming.first)?.id })
                    if !rest.isEmpty { section("これから", sub: nil).padding(.top, 28); VStack(spacing: 8) { ForEach(rest) { smallRow($0) } }.padding(.horizontal, 14) }
                    if !ended.isEmpty { endedSection }
                }
                Color.clear.frame(height: items.isEmpty ? TripEmptyLayoutV44.trailing : 140)
            }
            .background {
                // 入って いる スクロールの 見える 大きさを 測る(UIScreen を 読まない ・ v172 と 同じ)
                Color.clear.containerRelativeFrame([.horizontal, .vertical])
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                        var t = Transaction(); t.disablesAnimations = true
                        withTransaction(t) { visibleHeight = h }
                    }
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
                    FilmCountdownV170(target: next.addingTimeInterval(HomeClockV170.offset), font: LTFont.display(24), style: LTColor.paperInk, minimumScale: 0.6, unitFont: LTFont.ui(11, weight: .heavy))   // 段階54:のこり時間は「20時間57分」(秒は 1時間を 切ってから)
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
                    Text([t.start.map { f.string(from: $0) }, t.end.map { f.string(from: $0) }].compactMap { $0 }.joined(separator: " – ") + "・\(t.members)人").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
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
                    Text("\(range)・\(t.members)人・\(t.photoCount)枚").font(LTFont.ui(12, weight: .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.7)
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

/// 段階44:0件の 縦の そろえ方(v172 の 0人 Home と 同じ はかり方)
enum TripEmptyLayoutV44 {
    /// 題と カードの 間 ・ カードと 地名の 間(最小)・ ボタンと 下の バーの 間
    static let gapAboveCard: CGFloat = 14
    static let gapBelowCard: CGFloat = 22
    static let bottomGap: CGFloat = 26
    /// 0件の 時の 最後の 余白(バーの 下に もぐりこむ ぶん)
    static let trailing: CGFloat = 30
    /// 紙の カードの 傾き(紙 だけ かたむける)
    static let tilt: Double = -1
    /// 見える 高さ(スクロールの 見える 枠)から 上の バーの ぶんを 引く。iOS 26 より 前は 自作の 下の バーが 重なる ぶんも 引く
    static func available(visibleHeight: CGFloat, topInset: CGFloat, legacyBar: Bool) -> CGFloat {
        guard visibleHeight > 0 else { return 0 }
        var v = visibleHeight
        if legacyBar { v -= HomeV134Rules.bottomBarInset(safeBottom: 0) - 10 }
        return max(0, v - topInset)
    }
    /// 説明は 1行(2行に 折り返さない)
    static let lineLimit = 1
    /// 背の 低い 画面(iPhone SE など):この 高さ より 低い 時は 題 ・ カード ・ 間を つめて ボタンを バーの 上に のこす
    static let compactBelow: CGFloat = 560
    static let titleCompact: CGFloat = 48
    static func isCompact(available: CGFloat) -> Bool { available > 0 && available < compactBelow }
    static func gapAbove(compact: Bool) -> CGFloat { compact ? 6 : gapAboveCard }
    static func gapBelow(compact: Bool) -> CGFloat { compact ? 12 : gapBelowCard }
    static func bottom(compact: Bool) -> CGFloat { compact ? 12 : bottomGap }
}

/// 段階44:押せる 物は 下に 段(色の 影)・ 押すと しずむ(offset と 影の 長さ だけ 動かす)
struct TripLedgeButtonStyleV44: ButtonStyle {
    var fill: Color
    var ledge: Color
    var stroke: Color? = nil
    var depth: CGFloat = 4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous)
        let down = configuration.isPressed ? depth - 1 : 0
        return configuration.label
            .background(fill, in: shape)
            .overlay { if let stroke { shape.strokeBorder(stroke, lineWidth: 1.2) } }
            .compositingGroup()
            .shadow(color: ledge, radius: 0, y: depth - down)
            .offset(y: down)
            .padding(.bottom, depth)
            .animation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 搭乗券の 形(角丸 + 左右の まんなかに 切りこみ)
struct TripTicketShapeV44: Shape {
    var radius: CGFloat = LTRadius.pass
    var notch: CGFloat = 9
    func path(in r: CGRect) -> Path {
        let base = Path(roundedRect: r, cornerRadius: radius, style: .continuous)
        let cut = Path { p in
            p.addEllipse(in: CGRect(x: r.minX - notch, y: r.midY - notch, width: notch * 2, height: notch * 2))
            p.addEllipse(in: CGRect(x: r.maxX - notch, y: r.midY - notch, width: notch * 2, height: notch * 2))
        }
        return base.subtracting(cut)
    }
}

/// Trip が 0の 時(見本 72 ・ 段階44 で みがいた):紙の 搭乗券「WHERE TO?」+ 行き先の アイデア + [Tripをつくる] [QRかリンクで参加]
struct TripEmptyV143: View {
    var onNew: () -> Void
    var onJoin: () -> Void
    /// 背の 低い 画面(TripEmptyLayoutV44.isCompact)
    var compact = false

    static let ideas = ["京都", "大阪", "沖縄", "修学旅行", "部活の合宿", "卒業旅行"]

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: TripEmptyLayoutV44.gapAbove(compact: compact))
            card.padding(.horizontal, 18)
            Spacer(minLength: TripEmptyLayoutV44.gapBelow(compact: compact))
            chips
            VStack(spacing: 10) {
                Button { LTHaptics.play(.tap); onNew() } label: {
                    Text(LTCopy.tripEmptyCreate).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                        .frame(maxWidth: .infinity).frame(height: 56).contentShape(Rectangle())
                }.buttonStyle(TripLedgeButtonStyleV44(fill: LTColor.lime, ledge: LTColor.limeLo))
                Button { LTHaptics.play(.tap); onJoin() } label: {
                    Text(LTCopy.tripEmptyJoin).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .frame(maxWidth: .infinity).frame(height: 52).contentShape(Rectangle())
                }.buttonStyle(TripLedgeButtonStyleV44(fill: LTColor.surface1, ledge: LTColor.surface4, stroke: LTColor.hairline2))
            }
            .padding(.horizontal, 14).padding(.top, compact ? 10 : 14)
            Color.clear.frame(height: TripEmptyLayoutV44.bottom(compact: compact))
        }
        .frame(maxHeight: .infinity)
    }

    /// 紙の 搭乗券(封筒と 同じ 紙 ・ 内側に 細い 点線 ・ 左右の 切りこみ ・ -1° ・ 影)
    private var card: some View {
        let shape = TripTicketShapeV44()
        let inner = RoundedRectangle(cornerRadius: LTRadius.pass - 9, style: .continuous)
        return VStack(spacing: 0) {
            if !compact { Text(verbatim: "LATTAG TRIP").font(LTFont.stamp(12)).tracking(2.6).foregroundStyle(LTColor.paperLabel).padding(.bottom, 8) }
            Text(verbatim: "WHERE TO?").font(LTFont.display(compact ? 46 : 58)).tracking(0.6).foregroundStyle(LTColor.paperInk)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(LTCopy.tripEmptyTitle).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.paperInk)
                .lineLimit(1).minimumScaleFactor(0.75).padding(.top, compact ? 8 : 12)
            Text(LTCopy.tripEmptyLine(n: "\(TripV143Rules.perDay)")).font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.paperInk2)
                .lineLimit(TripEmptyLayoutV44.lineLimit).minimumScaleFactor(0.75).padding(.top, 6)
        }
        .padding(.horizontal, 26).padding(.top, compact ? 18 : 26).padding(.bottom, compact ? 20 : 28)
        .frame(maxWidth: .infinity)
        .background { ZeroPaperV172(sheen: true) }
        .overlay { inner.inset(by: 9).strokeBorder(LTColor.paperInk2.opacity(0.32), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
        .overlay { shape.stroke(LinearGradient(colors: [.white.opacity(0.7), .clear, LTColor.chekiInkV169.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }   // 角の すれ ・ 上の 光
        .clipShape(shape)
        .compositingGroup()
        .shadow(color: .black.opacity(0.55), radius: 18, y: 14)
        .rotationEffect(.degrees(TripEmptyLayoutV44.tilt))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trip.empty.card")
    }

    /// 行き先の アイデア(見るだけ)。右端は フェードで 切る
    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.ideas, id: \.self) { w in
                    Text(w).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.horizontal, 14).frame(height: 40)
                        .background(LTColor.surface1, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
                }
            }
        }
        .contentMargins(.horizontal, 14, for: .scrollContent)
        .mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 36) } }
        .accessibilityHidden(true)
    }
}
