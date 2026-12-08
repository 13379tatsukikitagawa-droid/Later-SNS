import SwiftUI

/// 段階67:0件の 流れる チップを 動かすのは 見えて いて 夜で ない 時 だけ(見えない タブ ・ 夜は 止める)
enum TripHubFlowS67 {
    static func flows(visible: Bool, night: Bool) -> Bool { visible && !night }
}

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
    /// 段階67:この 一覧が 見えて いるか(Home の Trip タブを えらんで いる 時 だけ true)。
    /// iOS 18〜25 の Home は 見えない タブも 透明で のこす ので、0件の 流れる チップを ここで 止める
    var visible = true

    @State private var visibleHeight: CGFloat = 0
    /// 週の 帯で 見て いる 週の 月曜(nil = いまの 週)
    @State private var shownWeek: Date?
    /// 週の 帯の 幅(1列 = 幅 / 7)
    @State private var bandWidth: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 0件の 中身に つかう 高さ(上の バーの 下 〜 下の バーの 上)
    private var emptyHeight: CGFloat {
        let legacy: Bool = { if #available(iOS 26.0, *) { return false } else { return true } }()
        return TripEmptyLayoutV44.available(visibleHeight: visibleHeight, topInset: topInset, legacyBar: legacy)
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
                Color.clear.frame(height: topInset)
                if items.isEmpty {
                    // 段階44:0件は 見える 高さに 合わせて 縦に そろえる(題 → 紙の カード → 地名 ・ ボタン は 下の バーの すぐ 上)
                    let compact = TripEmptyLayoutV44.isCompact(available: emptyHeight)
                    VStack(alignment: .leading, spacing: 0) {
                        if let title { DisplayTitle(text: title, size: compact ? TripEmptyLayoutV44.titleCompact : 64).padding(.horizontal, 20) }
                        TripEmptyV143(onNew: onNew, onJoin: onJoinKey, compact: compact, flows: TripHubFlowS67.flows(visible: visible, night: DailyWindow.isNight(now, calendar: cal)))
                    }
                    .frame(minHeight: emptyHeight > 0 ? emptyHeight : nil, alignment: .top)
                } else {
                    let parts = self.parts
                    if let title { DisplayTitle(text: title, size: 64).padding(.horizontal, 20).padding(.bottom, 12) }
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
                weekButton("chevron.left", "前の週") { shownWeek = TripHubRules.shiftWeek(week, by: -1, cal: cal) }
                weekButton("chevron.right", "次の週") { shownWeek = TripHubRules.shiftWeek(week, by: 1, cal: cal) }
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
        .accessibilityLabel("\(cal.component(.month, from: d))月\(n)日 \(TripWeekBandFormat.weekdays[i])曜\(today ? "、きょう" : "")")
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
    static let weekdays = ["月", "火", "水", "木", "金", "土", "日"]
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

/// Trip が 0の 時(見本 72 ・ 段階44 で みがいた ・ ユーザーが 決めた 形):紙の 搭乗券「WHERE TO?」+ 行き先の アイデア + [Tripをつくる] [QRかリンクで参加]
/// 段階58:紙の 券は 共通の TripPass。地名チップを 押すと その 地名で 新しい Trip(TripNewPrefillV58)
struct TripEmptyV143: View {
    var onNew: () -> Void
    var onJoin: () -> Void
    /// 背の 低い 画面(TripEmptyLayoutV44.isCompact)
    var compact = false
    /// 段階63:チップを 流して よいか(夜は Home ごと ぼかす ので 止める = ぼかしを 毎コマ 作りなおさない)
    var flows = true
    /// シート ・ 全画面 ・ Trip の 画面が 上に ある 間は 止める
    @Environment(\.homeCoveredV169) private var covered

    static let ideas = ["京都", "大阪", "沖縄", "修学旅行", "部活の合宿", "卒業旅行"]

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: TripEmptyLayoutV44.gapAbove(compact: compact))
            card.padding(.horizontal, 18)
            Spacer(minLength: TripEmptyLayoutV44.gapBelow(compact: compact))
            chips
            VStack(spacing: 10) {
                Button { onNew() } label: {
                    Text(LTCopy.tripEmptyCreate).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                        .frame(maxWidth: .infinity).frame(minHeight: 56).contentShape(Rectangle())
                }.buttonStyle(.lt(.ledge(face: LTColor.lime, ledge: LTColor.limeLo, radius: LTRadius.button, depth: 4)))
                Button { onJoin() } label: {
                    Text(LTCopy.tripEmptyJoin).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .frame(maxWidth: .infinity).frame(minHeight: 52).contentShape(Rectangle())
                }.buttonStyle(.lt(.ledge(face: LTColor.surface1, ledge: LTColor.surface4, radius: LTRadius.button, depth: 4)))
            }
            .padding(.horizontal, 14).padding(.top, compact ? 10 : 14)
            Color.clear.frame(height: TripEmptyLayoutV44.bottom(compact: compact))
        }
        .frame(maxHeight: .infinity)
    }

    /// 紙の 搭乗券(共通の TripPass ・ 内側に 細い 点線 ・ 左右の 切りこみ ・ -1° ・ 影)
    private var card: some View {
        TripPass(size: compact ? .medium : .large, code: "WHERE TO?", showsLabel: !compact, alignment: .center, perforated: false) {
            VStack(spacing: 6) {
                Text(LTCopy.tripEmptyTitle).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.paperInk)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(LTCopy.tripEmptyLine(n: "\(TripV143Rules.perDay)")).font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.paperInk2)
                    .lineLimit(TripEmptyLayoutV44.lineLimit).minimumScaleFactor(0.75)
            }
            .multilineTextAlignment(.center)
            .padding(.top, compact ? 2 : 4)
        }
        .rotationEffect(.degrees(TripEmptyLayoutV44.tilt))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trip.empty.card")
    }

    /// 行き先の アイデア:押すと その 地名で 新しい Trip(段階58)。段階63:「どこへ行く?」と 同じく ゆっくり 流れる
    /// (さわると 止まる ・ 横に ずらせる ・ 視差効果を減らす ・ VoiceOver では 止まった 横スクロール)。右端は フェードで 切る
    private var chips: some View {
        MarqueeChipRow(words: Self.ideas, secondsPerLoop: 30, active: flows && !covered, margin: 14, a11yLabel: { LTCopy.s58EmptyChipA11y(place: $0) }) { w in
            TripNewPrefillV58.set(w); onNew()
        }
        .mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 36) } }
    }
}

/// 段階58:0件の 地名チップ → 新しい Trip の 名前に 入れておく(1分 だけ ・ 1回 だけ 取りだす)。
/// Home の 入口(HomeV64Host ・ TodayView)は 今の まま(onNew の 形を 変えない)
@MainActor
enum TripNewPrefillV58 {
    private static var pending: (name: String, at: Date)?
    static let lifetime: TimeInterval = 60

    static func set(_ name: String, now: Date = Date()) { pending = (name, now) }
    /// 1回 だけ 取りだす(古い 物は すてる)
    static func take(now: Date = Date()) -> String? {
        defer { pending = nil }
        guard let p = pending, now.timeIntervalSince(p.at) <= lifetime else { return nil }
        return p.name
    }
}
