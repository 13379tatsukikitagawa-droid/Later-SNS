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
    var onScroll: (CGFloat) -> Void = { _ in }
    /// 段階67:この 一覧が 見えて いるか(Home の Trip タブを えらんで いる 時 だけ true)。
    /// iOS 18〜25 の Home は 見えない タブも 透明で のこす ので、v173 の 0件の 券が 入って くる 動きは 見えた 時に 1回
    var visible = true
    /// 段階78:引っぱって 読みなおす(nil = 付けない)
    var onRefresh: (() async -> Void)? = nil

    @State private var visibleSize: CGSize = .zero
    /// 週の 帯で 見て いる 週の 月曜(nil = いまの 週)
    @State private var shownWeek: Date?
    /// 週の 帯の 幅(1列 = 幅 / 7)
    @State private var bandWidth: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 0件の 中身に つかう 高さ(上の バーの 下 〜 下の バーの 上)
    private var emptyHeight: CGFloat {
        let legacy: Bool = { if #available(iOS 26.0, *) { return false } else { return true } }()
        return TripEmptyLayoutV173.available(visibleHeight: visibleSize.height, topInset: topInset, legacyBar: legacy)
    }

    private var cal: Calendar { .current }

    private func phaseOf(_ t: TripHubItem) -> (phase: TripPhase, needsDates: Bool) { TripHubRules.phase(start: t.start, end: t.end, created: t.created, now: now, cal: cal) }
    /// 段階63:いま / これから / おわった を 1回で わける(描くたびに 3回 なめない)
    private struct Parts { var live: [TripHubItem] = []; var upcoming: [TripHubItem] = []; var ended: [TripHubItem] = [] }
    private var parts: Parts {
        var p = Parts()
        for t in items {
            switch phaseOf(t).phase { case .live: p.live.append(t); case .upcoming: p.upcoming.append(t); case .ended: p.ended.append(t) }
        }
        p.live.sort { ($0.start ?? $0.created) > ($1.start ?? $1.created) }
        p.upcoming.sort { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
        p.ended.sort { ($0.end ?? $0.created) > ($1.end ?? $1.created) }
        return p
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                if items.isEmpty {
                    // v173:0件は 0人 Home と 同じ ことば(セリフの 見出し + 1行 → 主役の 紙の 券 1枚 → 手がかり)。
                    // 大きな「TRIP」の 題は 出さない(上の バーが ある ・ セリフの 見出しと けんか する)
                    TripEmptyV173(available: emptyHeight, width: visibleSize.width > 0 ? visibleSize.width : 390, now: now, visible: visible,
                                  onNew: onNew, onJoin: onJoinKey)
                } else {
                    let parts = self.parts
                    // 段階78:大きな「TRIP」の 題は 出さない(上の バー ・ 月の 見出しと 3つ 重なって 搭乗パスが フィルムの バーの 下に 沈んだ)
                    // 予定の Trip が 2つ 以上:週の 帯(箱 なし)で いつ どれが あるかを 見せる
                    let soon = parts.live + parts.upcoming
                    if TripHubRules.showsWeekBand(soon) { weekBand(soon).padding(.horizontal, 14).padding(.bottom, 20) }
                    let front = parts.live.first ?? parts.upcoming.first
                    if let front {
                        ticket(front).padding(.horizontal, 14)
                        openedRow(front).padding(.horizontal, 14).padding(.top, 14)
                    }
                    actions.padding(.horizontal, 14).padding(.top, 14)
                    let rest = (parts.live.dropFirst().map { $0 } + parts.upcoming.filter { $0.id != front?.id })
                    if !rest.isEmpty { section(LTCopy.s58HubUpcoming, sub: nil).padding(.top, 28); VStack(spacing: 12) { ForEach(rest) { smallRow($0) } }.padding(.horizontal, 14) }
                    if !parts.ended.isEmpty { endedSection(parts.ended) }
                }
                Color.clear.frame(height: items.isEmpty ? TripEmptyLayoutV173.trailing : 140)
            }
            .background {
                // 入って いる スクロールの 見える 大きさを 測る(UIScreen を 読まない ・ v172 と 同じ)
                Color.clear.containerRelativeFrame([.horizontal, .vertical])
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { s in
                        var t = Transaction(); t.disablesAnimations = true
                        withTransaction(t) { visibleSize = s }
                    }
            }
        }
        .scrollPosition($position)
        // 段階78:上の バーの ぶんは スクロールの 上の 余白(中身の 透明な 板 では なく)。引っぱった 時の ぐるぐるが バーの 下に 出る
        .contentMargins(.top, topInset, for: .scrollContent)
        .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, v in onScroll(v) }
        .ltRefreshable(onRefresh)
    }

    // MARK: 週の 帯(v132:箱 なし ・ きょう = 白い 丸 ・ Trip の 日 = その Trip の 色の 線)。予定の Trip が 2つ 以上の 時 だけ

    private func weekBand(_ trips: [TripHubItem]) -> some View {
        let week = shownWeek ?? TripHubRules.weekStart(of: now, cal: cal)
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: week) ?? week }
        let band = TripHubRules.segments(trips, weekStart: week, cal: cal)
        let lanes = (band.segments.map(\.lane).max() ?? -1) + 1
        let byID = Dictionary(trips.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let col = bandWidth / 7
        let f = TripWeekBandFormat.monthDay
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 4) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: TripWeekBandFormat.month.string(from: days[3]).uppercased())
                        .font(LTFont.display(30)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(verbatim: "\(f.string(from: days[0])) 〜 \(f.string(from: days[6]))")
                        .font(LTFont.ui(13, weight: .heavy)).monospacedDigit().foregroundStyle(LTColor.ink2).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 4)
                weekButton("chevron.left", String(localized: "前の週")) { shownWeek = TripHubRules.shiftWeek(week, by: -1, cal: cal) }
                weekButton("chevron.right", String(localized: "次の週")) { shownWeek = TripHubRules.shiftWeek(week, by: 1, cal: cal) }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.offset) { i, d in dayCell(d, weekday: i) }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bandWidth = $0 }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<lanes, id: \.self) { lane in
                        HStack(alignment: .top, spacing: 0) {
                            ForEach(Array(TripHubRules.laneCells(band.segments, lane: lane).enumerated()), id: \.offset) { _, cell in
                                switch cell {
                                case .gap:
                                    Color.clear.frame(width: col, height: 1)
                                case let .trip(id, _, bar, label):
                                    if let t = byID[id], let seg = band.segments.first(where: { $0.id == id }) {
                                        weekLine(t, seg, bar: bar, label: label, col: col)
                                    }
                                }
                            }
                        }
                    }
                    if !band.overflow.isEmpty {
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { i in
                                Text(verbatim: (band.overflow[i] ?? 0) > 0 ? "+\(band.overflow[i] ?? 0)" : " ")
                                    .font(LTFont.ui(11, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                }
                .id(week)
                .transition(.opacity)
            }
            .animation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion), value: week)
        }
        .accessibilityIdentifier("trip.hub.week")
    }

    private func dayCell(_ d: Date, weekday i: Int) -> some View {
        let today = cal.isDate(d, inSameDayAs: now)
        let n = cal.component(.day, from: d)
        return VStack(spacing: 6) {
            Text(verbatim: TripWeekBandFormat.weekdays[i]).font(LTFont.ui(11, weight: .heavy)).foregroundStyle(LTColor.ink2)
            Text(verbatim: "\(n)").font(LTFont.ui(15, weight: .heavy)).monospacedDigit()
                .foregroundStyle(today ? LTColor.bg : LTColor.ink)
                .frame(width: 32, height: 32)
                .background { if today { Circle().fill(LTColor.ink) } }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cal.component(.month, from: d))月\(n)日 \(TripWeekBandFormat.weekdays[i])曜\(today ? String(localized: "、きょう") : "")")
    }

    /// Trip の 線(その Trip の 色 ・ 週を はみ出す 端は 角を 切る)+ 始まりの 下に 名前。押すと その Trip(券を 押すのと 同じ)
    private func weekLine(_ t: TripHubItem, _ s: TripHubRules.Segment, bar: Int, label: Int, col: CGFloat) -> some View {
        let tint = PopColor.trip(t.color)
        let f = TripRoomFormatS63.monthDay
        let range = [t.start, t.end].compactMap { $0 }.map { f.string(from: $0) }.joined(separator: "〜")
        return Button { onOpen(t.id) } label: {
            VStack(alignment: .leading, spacing: 5) {
                UnevenRoundedRectangle(topLeadingRadius: s.startsHere ? 3 : 0, bottomLeadingRadius: s.startsHere ? 3 : 0,
                                       bottomTrailingRadius: s.endsHere ? 3 : 0, topTrailingRadius: s.endsHere ? 3 : 0, style: .continuous)
                    .fill(tint)
                    .frame(width: max(0, col * CGFloat(bar) - 6), height: 6)
                Text(t.name).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 3).padding(.top, 6)
            .frame(width: max(0, col * CGFloat(label)), alignment: .leading)
            .frame(minHeight: LTSpacing.minTap, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.lt(.card))
        .accessibilityLabel("\(t.name)。\(range)")
    }

    private func weekButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(LTFont.fixed(14, weight: .heavy)).foregroundStyle(LTColor.ink)
                .frame(width: 36, height: 36)
                .background(LTColor.surface2, in: Circle())
                .overlay(Circle().strokeBorder(LTColor.hairline, lineWidth: 1))
                .frame(width: LTSpacing.minTap, height: LTSpacing.minTap).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.icon))
        .accessibilityLabel(label)
    }

    // MARK: 搭乗券(段階58:共通の TripPass)。押すと Trip の 部屋 ・ 半券の # = この Trip の QR

    private func dayText(_ t: TripHubItem) -> String {
        let (phase, _) = phaseOf(t)
        if phase == .upcoming { return LTCopy.s58PassStartsIn(n: "\(t.start.map { TripHubRules.daysUntil($0, now: now, cal: cal) } ?? 0)") }
        let total = (t.start != nil && t.end != nil) ? TripHubRules.totalDays(start: t.start!, end: t.end!, cal: cal) : nil
        let dayNo = t.start.map { TripHubRules.dayNumber(start: $0, now: now, cal: cal) } ?? 1
        return total.map { LTCopy.s58PassDayOf(day: "\(dayNo)", total: "\($0)") } ?? LTCopy.s58PassDay(day: "\(dayNo)")
    }

    private func ticket(_ t: TripHubItem) -> some View {
        let f = TripRoomFormatS63.monthDay
        let status = dayText(t)
        return Button { onOpen(t.id) } label: {
            TripPass(size: .large, code: TripV143Rules.destinationCode(t.name), name: t.name, status: status, live: phaseOf(t).phase == .live) {
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        if let s = t.start, let e = t.end {
                            HStack(alignment: .bottom, spacing: 10) {
                                TripPassField(label: LTCopy.s58PassFrom, value: f.string(from: s))
                                Rectangle().fill(LTColor.paperInk2.opacity(0.35)).frame(height: 1).padding(.bottom, 12)
                                    .overlay { Image(systemName: "airplane").font(LTFont.fixed(12, weight: .bold)).foregroundStyle(LTColor.paperInk2).padding(.bottom, 12) }
                                    .accessibilityHidden(true)
                                TripPassField(label: LTCopy.s58PassTo, value: f.string(from: e), alignment: .trailing)
                            }
                        }
                        HStack(spacing: 8) {
                            HStack(spacing: -10) { ForEach(Array(t.memberImages.prefix(4).enumerated()), id: \.offset) { i, img in ticketFace(img, t.memberNames[safe: i] ?? "", 32) } }
                            Spacer(minLength: 4)
                            (Text(LTCopy.s58PassToday).foregroundColor(LTColor.paperInk2) + Text("\(t.shotsToday)").font(LTFont.display(22)).foregroundColor(LTColor.paperInk) + Text(" / \(t.perDay)枚").foregroundColor(LTColor.paperInk2))
                                .font(LTFont.ui(13, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    qrStub(t)
                }
            }
        }
        .buttonStyle(.lt(.card))
        .accessibilityLabel("\(t.name)をひらく。\(status)。きょう\(t.shotsToday)枚、\(t.perDay)枚まで")
        .accessibilityIdentifier("trip.hub.front")
        .accessibilityAction(named: LTCopy.s58PassQrA11y(name: t.name)) { onQR(t.id) }   // 半券の # は 券の 中の ボタン。読み上げでは 動作で 出す
    }

    /// 半券の QR(本物の QR は 押した 先の シート)。段階58 レビュー:ライムの # の 印(= 撮る)は 使わない。
    /// 券の ライムは いま の Trip の 点 1つ だけ(ライムの 面は 1かたまりに 1つ)。印は Lattag の QR と 同じ 形
    /// (3つの 目 + まんなかの #)を 紙の 黒 1色で(システムの 仮の 絵 ・ ライムの アイコンは 使わない)
    private func qrStub(_ t: TripHubItem) -> some View {
        Button { onQR(t.id) } label: {
            VStack(spacing: 4) {
                qrMark.frame(width: 48, height: 48)
                Text(verbatim: "QR").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel)
            }
            .frame(minWidth: 56, minHeight: 64).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.icon, haptic: .sheet))
        .accessibilityLabel(LTCopy.s58PassQrA11y(name: t.name))
    }

    /// 半券の QR の 印(かざり ・ 読みこめる QR は シートの 方)。目 3つ(外 枠 + 中の 四角)+ 右下に #
    private var qrMark: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            let eye = s * 0.4, gap = s - eye * 2
            let eyeView = ZStack {
                RoundedRectangle(cornerRadius: eye * 0.22, style: .continuous).strokeBorder(LTColor.paperInk, lineWidth: eye * 0.16)
                RoundedRectangle(cornerRadius: eye * 0.1, style: .continuous).fill(LTColor.paperInk).padding(eye * 0.3)
            }.frame(width: eye, height: eye)
            VStack(spacing: gap) {
                HStack(spacing: gap) { eyeView; eyeView }
                HStack(spacing: gap) {
                    eyeView
                    Image("HashGlyph").renderingMode(.template).resizable().scaledToFit().foregroundStyle(LTColor.paperInk)
                        .padding(eye * 0.14).frame(width: eye, height: eye)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func ticketFace(_ img: UIImage?, _ name: String, _ size: CGFloat) -> some View {
        LTAvatar(name: name, image: img, size: size).overlay(Circle().strokeBorder(LTColor.paper, lineWidth: 2))
    }

    /// v132:ひらいた 写真の 1行(サムネ だけ ・ きょうの 分は ぼかし + 鍵)。何も ない 時は 出さない
    @ViewBuilder private func openedRow(_ t: TripHubItem) -> some View {
        if !t.openedThumbs.isEmpty || t.hasLocked {
            Button { onOpen(t.id) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(t.openedDay > 0 ? LTCopy.s58HubOpened(day: "\(t.openedDay)", n: "\(t.openedCount)") : LTCopy.s58HubNotYet)
                        .font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 6) {
                        ForEach(Array(t.openedThumbs.enumerated()), id: \.offset) { _, img in thumb(img) }
                        if t.hasLocked { lockedThumb(t.lockedThumb) }
                        Spacer(minLength: 0)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.lt(.card))
            .accessibilityLabel(t.openedDay > 0 ? LTCopy.s58HubOpened(day: "\(t.openedDay)", n: "\(t.openedCount)") : LTCopy.s58HubNotYet)
        }
    }

    private func thumb(_ img: UIImage?) -> some View {
        Group { if let img { Image(uiImage: img).resizable().scaledToFill() } else { LTColor.surface3 } }
            .frame(width: 54, height: 72).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    /// 鍵の 1枚 = 小さな チェキ(Trip の カメラの チェキと 同じ 紙 ・ 窓は 自分の 写真の 気配 か 現像中の 膜)。
    /// まんなかに 暗い 丸の 鍵 ・ 下の 余白に ひらく 時刻。写真 なので 少し かたむける(動かさない)
    private func lockedThumb(_ img: UIImage?) -> some View {
        VStack(spacing: 0) {
            ZStack {
                if let img { Image(uiImage: img).resizable().scaledToFill() } else { LTColor.veil }
                Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(LTColor.ink)
                    .frame(width: 26, height: 26)
                    .background(LTColor.bg.opacity(0.55), in: Circle())
                    .overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 0.5))
            }
            .frame(width: 46, height: 56).clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            Text("\(DailyExposureRules.openingHour):00").font(LTFont.fixed(10.5, weight: .heavy)).monospacedDigit()
                .foregroundStyle(LTColor.paperLabel).lineLimit(1)
                .frame(height: 16)
        }
        .padding(.horizontal, 4).padding(.top, 4)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .shadow(color: LTColor.bg.opacity(0.45), radius: 6, y: 3)
        .rotationEffect(.degrees(-3))
        .accessibilityHidden(true)     // 読みあげは 行の ボタン(ひらいた 枚数 / まだ)
    }

    /// 0件と 同じ 2つ(文 ・ 段 ・ 角丸)。一覧では ライムに しない(主役は 券)
    private var actions: some View {
        HStack(spacing: 10) {
            Button { onNew() } label: {
                Label(LTCopy.tripEmptyCreate, systemImage: "plus").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 10)
                    .frame(maxWidth: .infinity).frame(minHeight: 52).contentShape(Rectangle())
            }.buttonStyle(.lt(.ledge(face: LTColor.surface1, ledge: LTColor.surface4, radius: LTRadius.button, depth: 4)))
            Button { onJoinKey() } label: {
                Label(LTCopy.tripEmptyJoin, systemImage: "qrcode.viewfinder").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 10)
                    .frame(maxWidth: .infinity).frame(minHeight: 52).contentShape(Rectangle())
            }.buttonStyle(.lt(.ledge(face: LTColor.surface1, ledge: LTColor.surface4, radius: LTRadius.button, depth: 4)))
        }
    }

    private func section(_ title: String, sub: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(LTFont.ui(24, weight: .heavy)).foregroundStyle(LTColor.ink)
            Spacer()
            if let sub { Text(sub).font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2) }
        }.padding(.horizontal, 20).padding(.bottom, 12)
    }

    /// 「これから」の Trip(小さい 券)
    private func smallRow(_ t: TripHubItem) -> some View {
        let f = TripRoomFormatS63.monthDay
        let range = [t.start.map { f.string(from: $0) }, t.end.map { f.string(from: $0) }].compactMap { $0 }.joined(separator: " → ")
        return Button { onOpen(t.id) } label: {
            TripPass(size: .small, code: TripV143Rules.destinationCode(t.name), name: t.name, status: dayText(t), showsLabel: false) {
                Text(range.isEmpty ? "—" : range)
                    .font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.paperInk2).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.lt(.card))
        .accessibilityLabel("\(t.name)。\(dayText(t))")
    }

    // MARK: おわった Trip(写真の 表紙 + ▶ Recap・2列)

    private func endedSection(_ ended: [TripHubItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            section(LTCopy.s58HubEnded, sub: ended.contains { $0.photoCount > 0 } ? LTCopy.s58HubRecapReady : nil).padding(.top, 30)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(ended) { t in endedCard(t) }
            }.padding(.horizontal, 14)
        }
    }

    private func endedCard(_ t: TripHubItem) -> some View {
        let f = TripRoomFormatS63.monthDayShort
        let range = [t.start, t.end].compactMap { $0 }.map { f.string(from: $0) }.joined(separator: " – ")
        return Button { onOpen(t.id) } label: {
            ZStack(alignment: .bottomLeading) {
                Group { if let c = t.cover { Image(uiImage: c).resizable().scaledToFill() } else { LinearGradient(colors: [LTColor.surface4, LTColor.surface2], startPoint: .top, endPoint: .bottom) } }
                    .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(LTFont.ui(19, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                    Text("\(range)・\(t.members)人・\(t.photoCount)枚").font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1).minimumScaleFactor(0.7)
                }.padding(12)
            }
            .overlay(alignment: .topLeading) {
                if t.photoCount > 0 {                                                   // F-F-21:押せない 札は ライムに しない(押すと カード全体 = 部屋。Recap は 部屋の メニュー)
                    HStack(spacing: 5) { Image(systemName: "play.fill").font(LTFont.fixed(11, weight: .bold)); Text(verbatim: "Recap").font(LTFont.ui(TripEndedBadgeV21.textSize, weight: .heavy)) }
                        .foregroundStyle(LTColor.ink).padding(.horizontal, 10).frame(height: TripEndedBadgeV21.height)
                        .background(TripEndedBadgeV21.fill, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1)).padding(10)
                        .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        }.buttonStyle(.lt(.card)).accessibilityLabel(t.photoCount > 0 ? "\(t.name)。おわったTrip。Recapあり" : "\(t.name)。おわったTrip")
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

/// 週の 帯の 字(月の 名前は 英語の 大文字 ・ 日にちと 曜日は 日本語)
enum TripWeekBandFormat {
    static let month: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MMMM"; return f }()
    static let monthDay: DateFormatter = { let f = DateFormatter(); f.dateFormat = "M/d"; return f }()
    /// 月曜 はじまり
    static let weekdays = [String(localized: "月"), String(localized: "火"), String(localized: "水"), String(localized: "木"), String(localized: "金"), String(localized: "土"), String(localized: "日")]
}

/// v173:Trip 0件の 置き方(0人 Home の ZeroFriendsLayoutV172 と 同じ はかり方 ・ SE 〜 Pro Max)。
/// k = clamp(見える 高さ ÷ 560, 0.82, 1.08)、幅は 左右 31 を のこす(傾けても 端に つかない)。入らない 時は k を 0.72 まで 下げる
enum TripEmptyLayoutV173 {
    static let baseHeight: CGFloat = 560
    /// 主役の 券(見本 328 × 約 236)
    static let passW: CGFloat = 328, passH: CGFloat = 236
    static let headingLarge: CGFloat = 48, headingSmall: CGFloat = 40
    static let minEdge: CGFloat = 12
    static let sideMargin: CGFloat = 31
    /// 2026-12-09(ユーザーの 依頼「前の 形 ・ 横に もう少し 長く」):券の 幅は 画面の 左右 18 まで のばす(字の 大きさ k は そのまま ・ 傾けても 端に つかない)
    static let wideMargin: CGFloat = 18
    static func wideWidth(screen w: CGFloat, _ m: Metrics) -> CGFloat { max(m.passW, w - wideMargin * 2) }
    static let minK: CGFloat = 0.82, maxK: CGFloat = 1.08, floorK: CGFloat = 0.72
    /// 紙 だけ 傾ける(封筒と 同じ)
    static let tilt: Double = -1.5
    /// 入って くる 時の 傾き ・ 位置(見えた 時に 1回 だけ ・ 視差効果を減らす では 動かさない)
    static let landTilt: Double = -4, landRise: CGFloat = 18
    /// 説明は 1行
    static let lineLimit = 1
    /// 参加の ボタン(しずかな 字の ボタン)の 高さ と 下の バーとの 間
    static let joinHeight: CGFloat = 44, bottomGap: CGFloat = 10
    /// 0件の 時の 最後の 余白(バーの 下に もぐりこむ ぶん)
    static let trailing: CGFloat = 30

    /// 見える 高さ(スクロールの 見える 枠)から 上の バーの ぶんを 引く。iOS 26 より 前は 自作の 下の バーが 重なる ぶんも 引く
    static func available(visibleHeight: CGFloat, topInset: CGFloat, legacyBar: Bool) -> CGFloat {
        guard visibleHeight > 0 else { return 0 }
        var v = visibleHeight
        if legacyBar { v -= HomeV134Rules.bottomBarInset(safeBottom: 0) - 10 }
        return max(0, v - topInset)
    }

    struct Metrics: Equatable {
        var k: CGFloat
        var heading: CGFloat
        var passW: CGFloat { TripEmptyLayoutV173.passW * k }
        var passH: CGFloat { TripEmptyLayoutV173.passH * k }
        /// 説明 → 券 の 最小の あき ・ 券 → 手がかり
        var gap: CGFloat { 24 * k }
        var hintGap: CGFloat { 20 * k }
    }

    /// 中身の 高さ(見出し + 12 + 説明 20 + 券 + 手がかり + 参加)。字が ふつうの 大きさの 時
    static func content(_ m: Metrics) -> CGFloat {
        m.heading + 12 + 20 + m.passH + m.hintGap + 17 + joinHeight + bottomGap
    }
    static func required(_ m: Metrics) -> CGFloat { content(m) + m.gap + minEdge * 2 }

    /// 説明 → 券 の あき:のこりを 3つ(上 ・ まんなか ・ 下)に 分けた 1つ(24k 〜 56k)
    static let midMax: CGFloat = 56
    static func midGap(available h: CGFloat, _ m: Metrics) -> CGFloat {
        guard h > 0 else { return m.gap }
        let free = max(0, h - content(m) - minEdge * 2)
        return min(midMax * m.k, max(m.gap, free / 3))
    }

    static func metrics(available h: CGFloat, width w: CGFloat = 390) -> Metrics {
        let widthK = max(floorK, (w - sideMargin * 2) / passW)
        func make(_ k: CGFloat) -> Metrics { Metrics(k: k, heading: k < 0.9 ? headingSmall : headingLarge) }
        guard h > 0 else { return make(min(1, widthK)) }      // まだ 測って いない
        var k = min(maxK, widthK, max(minK, h / baseHeight))
        while required(make(k)) > h && k > floorK + 0.001 { k = max(floorK, k - 0.02) }
        return make(k)
    }

    /// 券の 頭の 消印(発券した 日 = きょう ・ 月.日)
    static func issued(_ now: Date, calendar: Calendar = .current) -> String { ZeroFriendsStateV172.postmark(now, calendar: calendar) }
}

/// v173:Trip が 0の 時 = 0人 Home(封筒)と 同じ ことば。ユーザーの 依頼「Home を 参考に もっと おしゃれに」(2026-12-08)。
/// ・上から:セリフの 見出し「Go somewhere.」(斜体は 1語)+ 1行 → 主役の 紙の 搭乗券 1枚(= Trip を つくる ボタン)→ 小さな 手がかり「タップして発券」
/// ・下に しずかな［QRかリンクで参加］(ふちだけの 字の ボタン)。ライムは 券の 半券の ＋ 1つ ・ かざりは 消印 1つ
/// ・地名の 流れる チップは 出さない(名前を えらぶのは つくる 画面の 流れる 列)
/// ・動きは 見えた 時に 1回 だけ 券が 入って くる(offset ・ rotation ・ opacity)。視差効果を減らす では 動かさない
struct TripEmptyV173: View {
    var available: CGFloat
    var width: CGFloat
    var now: Date
    var visible = true
    var onNew: () -> Void
    var onJoin: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var landed = false

    var body: some View {
        let m = TripEmptyLayoutV173.metrics(available: available, width: width)
        VStack(spacing: 0) {
            Spacer(minLength: TripEmptyLayoutV173.minEdge)
            header(m)
            Color.clear.frame(height: TripEmptyLayoutV173.midGap(available: available, m))
            pass(m)
            Text(LTCopy.tripEmptyTap).font(LTFont.ui(13, weight: .semibold)).tracking(0.4).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 24).padding(.top, m.hintGap)
                .opacity(landed ? 1 : 0)
                .accessibilityHidden(true)                                                  // 券の ボタンの 名前で 読む
            Spacer(minLength: TripEmptyLayoutV173.minEdge)
            join
            Color.clear.frame(height: TripEmptyLayoutV173.bottomGap)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: available > 0 ? available : nil)
        .onAppear { land() }
        .onChange(of: visible) { land() }
    }

    /// 見えた 時に 1回 だけ(iOS 18〜25 の 見えない タブでは 待つ)
    private func land() {
        guard visible, !landed else { return }
        if reduceMotion { landed = true } else { withAnimation(LTMotion.reveal) { landed = true } }
    }

    private func header(_ m: TripEmptyLayoutV173.Metrics) -> some View {
        VStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                TripEmptyHeadingV173(size: m.heading)
                TripEmptyHeadingV173(size: TripEmptyLayoutV173.headingSmall)
            }
            Text(LTCopy.tripEmptyTitle).font(LTFont.ui(14.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : TripEmptyLayoutV173.lineLimit).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    /// 主役の 券(全体 = Trip を つくる)。押すと 少し 縮む(LTPressStyle の .button ・ 振動 tick)
    private func pass(_ m: TripEmptyLayoutV173.Metrics) -> some View {
        Button { onNew() } label: {
            TripEmptyPassV173(k: m.k, issued: TripEmptyLayoutV173.issued(now))
                .frame(width: TripEmptyLayoutV173.wideWidth(screen: width, m))
        }
        .buttonStyle(.lt(.button))
        .rotationEffect(.degrees(landed ? TripEmptyLayoutV173.tilt : TripEmptyLayoutV173.landTilt))
        .offset(y: landed ? 0 : TripEmptyLayoutV173.landRise * m.k)
        .opacity(landed ? 1 : 0)
        .accessibilityLabel(LTCopy.tripEmptyCreate)
        .accessibilityHint(LTCopy.tripEmptyLine(n: "\(TripV143Rules.perDay)"))
        .accessibilityIdentifier("trip.empty.card")
    }

    /// しずかな 参加:面 なし ・ 細い ふち ・ 弱い 字(主役は 券)
    private var join: some View {
        Button { onJoin() } label: {
            Label(LTCopy.tripEmptyJoin, systemImage: "qrcode.viewfinder")
                .font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal, 18).frame(minHeight: TripEmptyLayoutV173.joinHeight)
                .overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button))
        .padding(.horizontal, 20)
        .accessibilityIdentifier("trip.empty.join")
    }
}

/// 見出し:英語の セリフ(Instrument Serif)。斜体は 1語(somewhere.)だけ。0人 Home の 見出しと 同じ 作り
struct TripEmptyHeadingV173: View {
    var size: CGFloat
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.24) {
            Text(LTCopy.tripEmptyHeadingLead).font(Typo.title(size))
            Text(LTCopy.tripEmptyHeadingEm).font(Typo.title(size, italic: true))
        }
        .tracking(-size * 0.01)
        .foregroundStyle(LTColor.ink).lineLimit(1).fixedSize()
    }
}

/// 0件の 主役:まだ 行き先の ない 紙の 搭乗券(共通の 券の 紙 ・ 形 ・ 切り取り線)。
/// 頭 =「LATTAG TRIP」+ 消印(発券した 日 ・ かざりは これ 1つ)/ 大きな「WHERE TO?」。
/// 半券 = 1日の枚数 23 ・ ひらく 9:00 + ライムの ＋(この 画面の ライムは これ 1つ ・ 一覧の 券で QR が ある 所)
struct TripEmptyPassV173: View {
    var k: CGFloat = 1
    var issued: String

    @State private var perfY: CGFloat?
    private static let space = "tripEmptyPass"

    var body: some View {
        let pad = 22 * k
        let shape = TripPassShape(radius: TripPassRules.radius, notch: 10 * k, notchY: perfY)
        VStack(alignment: .leading, spacing: 0) {
            head.padding(.horizontal, pad).padding(.top, pad * 0.8).padding(.bottom, pad * 0.75)
            TripPassPerforation()
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midY } action: { perfY = $0 }
            stub.padding(.horizontal, pad).padding(.top, pad * 0.75).padding(.bottom, pad * 0.9)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .coordinateSpace(name: Self.space)
        .background { TripPassPaper() }
        .overlay { TripPassEdge(shape: shape) }
        .clipShape(shape)
        .contentShape(shape)
        .compositingGroup()
        // 封筒と 同じ 2つの 影(近い 影 = 紙の ふち ・ 遠い 影 = 浮き)
        .shadow(color: .black.opacity(0.55), radius: 1.2, y: 1)
        .shadow(color: .black.opacity(0.55), radius: 26 * k, y: 20 * k)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 4 * k) {
            HStack(alignment: .center, spacing: 8) {
                Text(verbatim: TripPassRules.label).font(LTFont.stamp(TripPassRules.labelSize)).tracking(2.2).foregroundStyle(LTColor.paperLabel)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                ZeroPostmarkV172(date: issued, k: 0.9 * k)
            }
            Text(verbatim: "WHERE TO?").font(LTFont.display(58 * k)).tracking(0.6).foregroundStyle(LTColor.paperInk)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityHidden(true)
    }

    private var stub: some View {
        HStack(alignment: .bottom, spacing: 18 * k) {
            TripPassField(label: LTCopy.tripEmptyPerDay, value: "\(TripV143Rules.perDay)", valueFont: LTFont.display(30 * k))
            TripPassField(label: LTCopy.tripEmptyOpens, value: "\(DailyExposureRules.openingHour):00", valueFont: LTFont.display(30 * k))
            Spacer(minLength: 4)
            Image(systemName: "plus").font(LTFont.fixed(19 * k, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                .frame(width: 46 * k, height: 46 * k)
                .background(LTColor.lime, in: Circle())
                .overlay(Circle().strokeBorder(LTColor.limeInk.opacity(0.12), lineWidth: 1))
                .shadow(color: LTColor.chekiInkV169.opacity(0.25), radius: 1, y: 1)
        }
        .accessibilityHidden(true)
    }
}
