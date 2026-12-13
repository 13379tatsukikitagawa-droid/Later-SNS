import CoreImage
import ImageIO
import SwiftData
import SwiftUI

/// v132 1章:Trip の 一覧(Home の Trip ページ ・ きのうの Trip タブの どちらも これ 1つ)。
/// 週の 帯(箱 なし)→ Boarding(搭乗パスの 束)→ ひらいた 写真 → 新しい Trip / KEY → Album。
struct TripHubView: View {
    var items: [TripHubItem]
    var now: Date = Date()
    var onOpen: (UUID) -> Void = { _ in }
    var onNew: () -> Void = {}
    var onJoinKey: () -> Void = {}
    /// 段階88:0件の［リンク・KEY］= パスワード(KEY)の 画面(貼った リンクも ここで 読む)。QR は onJoinKey(読む 画面)
    var onJoinCode: () -> Void = { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.passphrase) }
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
    /// S111:0件の 背景に 使う 友だちの 投稿(ひらいた 写真 だけ 使う ・ TripBackdropRulesS111)
    var friendPosts: [YesterdayV64Input.Post] = []

    @State private var visibleSize: CGSize = .zero
    /// 週の 帯で 見て いる 週の 月曜(nil = いまの 週)
    @State private var shownWeek: Date?
    /// 週の 帯の 幅(1列 = 幅 / 7)
    @State private var bandWidth: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 0件の 中身に つかう 高さ(上の バーの 下 〜 下の バーの 上)
    private var emptyHeight: CGFloat {
        let legacy: Bool = { if #available(iOS 26.0, *) { return false } else { return true } }()
        // S111:containerRelativeFrame の 高さは もう 上の 余白(contentMargins の topInset)を 引いた 後。2回 引くと 下に 黒い 空きが のこった
        return TripEmptyLayoutV173.available(visibleHeight: visibleSize.height, topInset: 0, legacyBar: legacy)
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
                    // S116B:0件は 写真が 主役の 1枚の カード(見出し + 説明 → ライムの［Tripをつくる］→ 参加 2つ)。
                    // 大きな「TRIP」の 題は 出さない(上の バーが ある ・ セリフの 見出しと けんか する)
                    TripEmptyV173(available: emptyHeight, width: visibleSize.width > 0 ? visibleSize.width : 390, now: now, visible: visible,
                                  onNew: onNew, onJoin: onJoinKey, onJoinCode: onJoinCode, friendPosts: friendPosts)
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
    /// まんなかに 暗い 丸の 鍵 ・ 下の 余白に ひらく 時刻。S116A:写真は 傾けない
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
        .accessibilityHidden(true)     // 読みあげは 行の ボタン(ひらいた 枚数 / まだ)。S116A:写真は 傾けない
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

/// S116B(ユーザー「もっと Apple らしく ・ 紙の 質感 ・ 傾き ・ 重い 影 ・ ごちゃごちゃを なくす」):Trip 0件の 置き方。
/// 1枚の カード(角丸 32 ・ 左右 16):上 = ぼかした 写真の モザイク(S111)→ カードの 色へ 消える / 見出し + 説明 /
/// ライムの［Tripをつくる］1つ / しずかな 参加 2つ(QR ・ リンク / KEY)。のこりの 高さは 写真の 帯が のびる(黒い 空きを のこさない)
enum TripEmptyLayoutV173 {
    static let cardMargin: CGFloat = LTSpacing.gutter, cardPad: CGFloat = 20, cardTop: CGFloat = 8, cardRadius: CGFloat = 32
    /// 見出しの 上の 写真の 帯(最小 〜 最大)
    static let bandMin: CGFloat = 96, bandMax: CGFloat = 360
    static let headingLarge: CGFloat = 44, headingSmall: CGFloat = 36
    /// 説明は 2行 まで(大きな 文字では 4行)
    static let lineLimit = 2
    /// つくる(ライム)52 ・ 参加 48(どちらも 44 以上)
    static let createHeight: CGFloat = 52, joinHeight: CGFloat = 48
    /// 見出し → 説明 8 ・ 説明 → ボタン 24 ・ ボタンの 間 12(8 の 倍数 ・ 12 は 組の 中)
    static let headerGap: CGFloat = 8, actionsGap: CGFloat = 24, joinGap: CGFloat = 12
    /// カード → 下の バー
    static let bottomGap: CGFloat = 16
    /// 0件の 時の 最後の 余白(バーの 下に もぐりこむ ぶん)
    static let trailing: CGFloat = 30

    /// 見える 高さ(スクロールの 見える 枠)から 上の バーの ぶんを 引く。iOS 26 より 前は 自作の 下の バーが 重なる ぶんも 引く
    static func available(visibleHeight: CGFloat, topInset: CGFloat, legacyBar: Bool) -> CGFloat {
        guard visibleHeight > 0 else { return 0 }
        var v = visibleHeight
        if legacyBar { v -= HomeV134Rules.bottomBarInset(safeBottom: 0) - 10 }
        return max(0, v - topInset)
    }

    /// 見出しの 大きさ(低い 画面 = SE は 36)
    static func heading(available h: CGFloat) -> CGFloat { h > 0 && h < 520 ? headingSmall : headingLarge }

    /// 写真の 帯より 下の 高さ(字が ふつうの 大きさ の 時:見出し + 説明 2行 + ボタン 2段 + カードの 下)
    static func content(heading: CGFloat) -> CGFloat {
        heading * 1.15 + headerGap + 42 + actionsGap + createHeight + joinGap + joinHeight + cardPad
    }

    /// 写真の 帯 = のこりの 高さ(bandMin 〜 bandMax)。スクロールの 中では Spacer が のびないので 計算で 決める
    static func band(available h: CGFloat, heading: CGFloat) -> CGFloat {
        guard h > 0 else { return bandMin }
        return min(bandMax, max(bandMin, h - cardTop - bottomGap - content(heading: heading)))
    }

    /// 写真が 消える 所:帯の 下 半分 から 見出しの 下 まで(説明の 字は カードの 色の 上)
    static func fade(band: CGFloat) -> (length: CGFloat, tail: CGFloat) { (band * 0.55 + 40, 64) }
}

/// Trip 0件。写真が 主役の 1枚の カード(Apple の 招待 / ジャーナルの 空の 画面と 同じ 考え):
/// 動きは 写真が 入る 時の 1回 だけ(TripBackdropRulesS111.settle)。浮く ・ 傾く ・ 光 ・ 飛行機 ・ 輪 ・ 紙の 券 は 出さない
struct TripEmptyV173: View {
    var available: CGFloat
    var width: CGFloat
    var now: Date
    var visible = true
    var onNew: () -> Void
    var onJoin: () -> Void
    var onJoinCode: () -> Void = {}
    /// S111:背景の 写真の 出どころ(友だちの ひらいた 写真)。自分の 写真は 端末の ExposureDay から 読む
    var friendPosts: [YesterdayV64Input.Post] = []

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.modelContext) private var modelContext
    /// S111:ぼかした 写真の モザイク(1回 だけ 作って キャッシュ ・ nil = 写真 なしの 背景)
    @State private var backdrop: UIImage?

    var body: some View {
        let heading = TripEmptyLayoutV173.heading(available: available)
        card(heading: heading, band: TripEmptyLayoutV173.band(available: available, heading: heading))
            .padding(.horizontal, TripEmptyLayoutV173.cardMargin)
            .padding(.top, TripEmptyLayoutV173.cardTop)
            .padding(.bottom, TripEmptyLayoutV173.bottomGap)
            .frame(maxWidth: .infinity)
            .task(id: TripBackdropRulesS111.signature(friendPosts)) { await loadBackdrop() }
    }

    private func card(heading: CGFloat, band: CGFloat) -> some View {
        let r = TripEmptyLayoutV173.cardRadius
        let fade = TripEmptyLayoutV173.fade(band: band)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                Color.clear.frame(height: band)
                header(heading)
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                TripBackdropS111(image: backdrop, fadeLength: fade.length, fadeTail: fade.tail)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r, style: .continuous))
            }
            VStack(spacing: TripEmptyLayoutV173.joinGap) {
                create
                join
            }
            .padding(.top, TripEmptyLayoutV173.actionsGap)
            .padding([.horizontal, .bottom], TripEmptyLayoutV173.cardPad)
        }
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: r, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1).allowsHitTesting(false))
    }

    /// S111:背景の 写真を えらんで 1回 だけ 組む(端末の 自分の 写真 → 友だちの ひらいた 写真)。
    /// えらぶ のは メイン(数十件の 日付 ・ 小さな サムネ だけ)、縮める ・ 組む ・ ぼかすは メインの 外。同じ 組みあわせは キャッシュ
    private func loadBackdrop() async {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "debugTripBackdrop") == "none" { backdrop = nil; return }   // 見本どり:写真 なし
        #endif
        let input = TripBackdropRulesS111.inputs(days: Self.recentDays(modelContext), friendPosts: friendPosts, now: now)
        guard !input.pixels.isEmpty else { backdrop = nil; return }
        let key = TripBackdropRulesS111.key(input.chosen)
        if let hit = TripBackdropRenderS111.cached(key) { backdrop = hit; return }
        let img = await TripBackdropRenderS111.render(input.pixels, key: key)
        guard !Task.isCancelled, let img else { return }
        // 入る 時に 1回 だけ 少し 大きい → 落ちつく(scale ・ opacity だけ)。視差効果を減らす ・ 見えない タブ では 動かさない
        if reduceMotion || !visible { backdrop = img } else { withAnimation(TripBackdropRulesS111.settle) { backdrop = img } }
    }

    /// 端末の 自分の 記録(新しい 順 ・ 数十件 だけ)
    private static func recentDays(_ context: ModelContext) -> [ExposureDay] {
        var fd = FetchDescriptor<ExposureDay>(sortBy: [SortDescriptor(\.captureDate, order: .reverse)])
        fd.fetchLimit = TripBackdropRulesS111.dayScan
        return (try? context.fetch(fd)) ?? []
    }

    /// 見出し(英語の セリフ ・ 斜体 1語)+ 説明(1日の 枚数 と 9:00)
    private func header(_ size: CGFloat) -> some View {
        VStack(spacing: TripEmptyLayoutV173.headerGap) {
            ViewThatFits(in: .horizontal) {
                TripEmptyHeadingV173(size: size)
                TripEmptyHeadingV173(size: TripEmptyLayoutV173.headingSmall)
            }
            Text(LTCopy.tripEmptyLine(n: "\(TripV143Rules.perDay)"))
                .font(LTFont.ui(15, weight: .regular)).foregroundStyle(backdrop == nil ? LTColor.ink2 : LTColor.ink2OnPhoto)
                .multilineTextAlignment(.center)
                .lineLimit(typeSize.isAccessibilitySize ? 4 : TripEmptyLayoutV173.lineLimit).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, TripEmptyLayoutV173.cardPad)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    /// この 画面の ライムは これ 1つ(Trip を つくる)
    private var create: some View {
        Button { onNew() } label: {
            Label(LTCopy.tripEmptyCreate, systemImage: "plus")
                .font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.limeInk)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: TripEmptyLayoutV173.createHeight)
                .background(LTColor.lime, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button))
        .accessibilityLabel(LTCopy.tripEmptyCreate)
        .accessibilityIdentifier("trip.empty.card")
    }

    /// 参加:QR を 読む ・ リンク / KEY(面は surface3 ・ ライム なし)。大きな 文字では たてに ならべる
    private var join: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: TripEmptyLayoutV173.joinGap)) : AnyLayout(HStackLayout(spacing: TripEmptyLayoutV173.joinGap))
        return layout {
            joinButton(LTCopy.tripEmptyJoinQR, symbol: "qrcode.viewfinder", a11y: LTCopy.tripEmptyJoinQRA11y, id: "trip.empty.join.qr", action: onJoin)
            joinButton(LTCopy.tripEmptyJoinLink, symbol: "link", a11y: LTCopy.tripEmptyJoinLinkA11y, id: "trip.empty.join.link", action: onJoinCode)
        }
    }

    private func joinButton(_ title: String, symbol: String, a11y: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: TripEmptyLayoutV173.joinHeight)
                .background(LTColor.surface3, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button))
        .accessibilityLabel(a11y)
        .accessibilityIdentifier(id)
    }
}

/// 見出し:英語の セリフ(Instrument Serif)。斜体は 1語(somewhere.)だけ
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

// MARK: - S111:Trip 0件の 背景(ぼかした 写真の モザイク)

/// S111:背景に 使う 写真を えらぶ ただ1つの きまり。
/// 出どころの 順:① 前の Trip の ひらいた 写真 → ② 自分の ひらいた 写真(端末の 記録 ・ Memories)→ ③ 友だちの ひらいた 写真。
/// 使わない:まだ ひらいて いない 写真 ・ 撮った あとの 9:00 より 前(きょうの 写真)・ 見本の 写真(本番は 実データ だけ)。
/// 1枚も ない 時は 写真を 出さない(空の マスを 出さない ・ TripBackdropS111 の 写真 なしの 背景)。
/// ① は いまは 来ない:Trip が 1つでも 端末に あれば この 画面は 出ず、Trip を ぬける / おわる と その 写真も 端末から 消える
enum TripBackdropRulesS111 {
    enum Source: Int, Comparable, Sendable {
        case trip = 0, own = 1, friend = 2
        static func < (a: Source, b: Source) -> Bool { a.rawValue < b.rawValue }
    }
    struct Candidate: Equatable, Sendable {
        var id: String
        var source: Source
        var takenAt: Date?
        /// その 出どころの きまりで ひらいて いるか(自分 = OwnReveal ・ 友だち = 投稿の opened)
        var opened: Bool
    }

    /// モザイクの 枚数(3 × 3 まで)
    static let limit = 9
    /// 端末の 自分の 記録を 見る 件数(新しい 順)
    static let dayScan = 30
    /// 入る 時の 1回 だけの 落ちつき(拡大 1.06 → 1 ・ 濃さ)。くり返さない
    static let settleScale: CGFloat = 1.06
    static let settle: Animation = .timingCurve(0.22, 1, 0.36, 1, duration: 1.2)

    /// 使って よい 1枚か:ひらいて いる ・ 撮った 時刻が ある ・ 撮った あとの 9:00 を すぎた(PhotoDevelop と 同じ 1つの 判定)
    static func usable(_ c: Candidate, now: Date, calendar: Calendar = .current) -> Bool {
        guard c.opened, let t = c.takenAt, t <= now else { return false }
        return PhotoDevelop.isDeveloped(takenAt: t, now: now, calendar: calendar)
    }

    /// 使える 物を 出どころの 順 → 新しい 順(同じ id は 1つ)
    static func ordered(_ cands: [Candidate], now: Date, calendar: Calendar = .current) -> [Candidate] {
        var seen = Set<String>()
        return cands.filter { usable($0, now: now, calendar: calendar) && seen.insert($0.id).inserted }
            .sorted { a, b in a.source != b.source ? a.source < b.source : (a.takenAt ?? .distantPast) > (b.takenAt ?? .distantPast) }
    }

    static func pick(_ cands: [Candidate], now: Date, calendar: Calendar = .current, limit: Int = limit) -> [Candidate] {
        Array(ordered(cands, now: now, calendar: calendar).prefix(max(0, limit)))
    }

    /// モザイクの 列 × 行(1 = 1枚 ・ 2 = 2列 ・ 3 = 3列 ・ 4 = 2×2 ・ 5〜6 = 3×2 ・ 7〜 = 3×3)。マスが 余る 時は はじめから くり返す(空の マスは 出さない)
    nonisolated static func grid(_ n: Int) -> (cols: Int, rows: Int) {
        switch n {
        case ..<1: return (0, 0)
        case 1: return (1, 1)
        case 2: return (2, 1)
        case 3: return (3, 1)
        case 4: return (2, 2)
        case 5, 6: return (3, 2)
        default: return (3, 3)
        }
    }

    static func key(_ picks: [Candidate]) -> String { "s111|" + picks.map(\.id).joined(separator: ",") }

    /// 友だちの 投稿 → 候補(のせた 写真 だけ。まだの 写真(locked)・ 予告は 入れない)
    static func friendCandidates(_ posts: [YesterdayV64Input.Post]) -> [Candidate] {
        posts.filter(\.published).flatMap { p in p.photos.map { Candidate(id: "f-\($0.id)", source: .friend, takenAt: $0.captured, opened: $0.opened) } }
    }

    /// 自分の 記録 → 候補(ひらいたかは OwnReveal ・ Home と 同じ)
    static func ownCandidate(dayKey: String, takenAt: Date, opened: Bool) -> Candidate {
        Candidate(id: "o-\(dayKey)", source: .own, takenAt: takenAt, opened: opened)
    }

    /// 変わった 時 だけ 組みなおす ための しるし(友だちの 写真の id と 絵が あるか)
    static func signature(_ posts: [YesterdayV64Input.Post]) -> String {
        posts.filter(\.published).flatMap { p in p.photos.map { "\($0.id):\($0.image != nil || $0.imageReady ? 1 : 0)" } }.joined(separator: ",")
    }

    /// えらんだ 物と その 絵の もと(絵の ない 物は 飛ばして 次へ)
    static func inputs(days: [ExposureDay], friendPosts: [YesterdayV64Input.Post], now: Date, calendar: Calendar = .current)
        -> (chosen: [Candidate], pixels: [TripBackdropPixelsS111]) {
        var cands = days.map { ownCandidate(dayKey: $0.dayKey, takenAt: $0.captureDate, opened: OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: calendar)) }
        cands += friendCandidates(friendPosts)
        let dayByID = Dictionary(days.map { ("o-\($0.dayKey)", $0) }, uniquingKeysWith: { a, _ in a })
        let photoByID = Dictionary(friendPosts.flatMap(\.photos).map { ("f-\($0.id)", $0) }, uniquingKeysWith: { a, _ in a })
        var chosen: [Candidate] = [], pixels: [TripBackdropPixelsS111] = []
        for c in ordered(cands, now: now, calendar: calendar) where chosen.count < limit {
            let px: TripBackdropPixelsS111?
            switch c.source {
            case .own: px = dayByID[c.id]?.thumbnailData.map { .data($0) }
            case .friend: px = photoByID[c.id].flatMap { p in p.image.map { .image($0) } ?? (p.imageReady ? p.imageKey.map { .key($0) } : nil) }
            case .trip: px = nil
            }
            if let px { chosen.append(c); pixels.append(px) }
        }
        return (chosen, pixels)
    }
}

/// S111:モザイクの 1マスの もと(小さな JPEG ・ 持って いる 絵 ・ 友だちの 写真の キャッシュの キー)
nonisolated enum TripBackdropPixelsS111: Sendable {
    case data(Data)
    case image(UIImage)
    case key(String)
}

/// S111:小さく 組んで 1回 だけ ぼかす(CIGaussianBlur ・ 半径は 動かさない)→ キャッシュ。表示は 引きのばす だけ
nonisolated enum TripBackdropRenderS111 {
    /// 組む 大きさ(px)。表示は 約 366 × 360pt に 引きのばす
    static let size = CGSize(width: 180, height: 180)
    /// マスの あいだ(ぼかした あとも 写真が 並んで いると わかる)
    static let gap: CGFloat = 4
    static let thumbPixel = 128
    /// ぼかしの 半径(組んだ 絵の px)・ 暗さ(字が 読める)
    static let blurRadius: CGFloat = 2.6
    static let exposure: CGFloat = -0.7
    static let saturation: CGFloat = 1.12

    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>(); c.countLimit = 4; return c
    }()
    nonisolated(unsafe) private static let ci = CIContext(options: [.cacheIntermediates: false])

    static func cached(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }

    @concurrent static func render(_ items: [TripBackdropPixelsS111], key: String) async -> UIImage? {
        if let hit = cached(key) { return hit }
        var thumbs: [CGImage] = []
        for it in items {
            switch it {
            case .data(let d): if let c = thumb(d) { thumbs.append(c) }
            case .image(let u): if let c = u.cgImage { thumbs.append(c) }
            case .key(let k): if let u = await FeedImageCache.cached(k), let c = u.cgImage { thumbs.append(c) }   // 端末の キャッシュ だけ(取りに 行かない)
            }
        }
        guard !thumbs.isEmpty, let out = compose(thumbs) else { return nil }
        cache.setObject(out, forKey: key as NSString)
        return out
    }

    static func thumb(_ d: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                  kCGImageSourceThumbnailMaxPixelSize: thumbPixel]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary)
    }

    static func compose(_ thumbs: [CGImage]) -> UIImage? {
        let g = TripBackdropRulesS111.grid(thumbs.count)
        let w = Int(size.width), h = Int(size.height)
        guard g.cols > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.setFillColor(CGColor(red: 14 / 255, green: 14 / 255, blue: 16 / 255, alpha: 1))      // LTColor.surface1(カードの 色)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let cw = (size.width - gap * CGFloat(g.cols - 1)) / CGFloat(g.cols)
        let ch = (size.height - gap * CGFloat(g.rows - 1)) / CGFloat(g.rows)
        for r in 0..<g.rows {
            for c in 0..<g.cols {
                let img = thumbs[(r * g.cols + c) % thumbs.count]
                let cell = CGRect(x: CGFloat(c) * (cw + gap), y: CGFloat(g.rows - 1 - r) * (ch + gap), width: cw, height: ch)   // CG は 下が 0
                ctx.saveGState(); ctx.clip(to: cell)
                ctx.draw(img, in: MosaicRenderer.aspectFillRect(imageSize: CGSize(width: img.width, height: img.height), in: cell.size).offsetBy(dx: cell.minX, dy: cell.minY))
                ctx.restoreGState()
            }
        }
        guard let grid = ctx.makeImage() else { return nil }
        let extent = CGRect(x: 0, y: 0, width: w, height: h)
        var out = CIImage(cgImage: grid).clampedToExtent()
        if let f = CIFilter(name: "CIGaussianBlur") {
            f.setValue(out, forKey: kCIInputImageKey); f.setValue(blurRadius, forKey: kCIInputRadiusKey)
            if let o = f.outputImage { out = o }
        }
        if let f = CIFilter(name: "CIExposureAdjust") {
            f.setValue(out, forKey: kCIInputImageKey); f.setValue(exposure, forKey: kCIInputEVKey)
            if let o = f.outputImage { out = o }
        }
        if let f = CIFilter(name: "CIColorControls") {
            f.setValue(out, forKey: kCIInputImageKey); f.setValue(saturation, forKey: kCIInputSaturationKey)
            if let o = f.outputImage { out = o }
        }
        guard let cg = ci.createCGImage(out, from: extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// S111:カードの 上の 背景。写真 = ぼかした モザイクを 引きのばす(毎コマ ぼかさない)→ 下へ カードの 色に 消える。
/// 写真 なし = Trip の 色(そら ・ ピンク)を うすく(空の マスは 出さない ・ かざりは 足さない)
struct TripBackdropS111: View {
    var image: UIImage?
    /// 消える 長さ ・ 下の 消えた ぶん(下から)
    var fadeLength: CGFloat
    var fadeTail: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Color.clear.overlay {
                    Image(uiImage: image).resizable().interpolation(.medium).scaledToFill()
                }
                .clipped()
                .transition(.opacity.combined(with: .scale(scale: TripBackdropRulesS111.settleScale)))
            } else {
                LinearGradient(colors: [LTColor.tagSky.opacity(0.20), LTColor.tagPink.opacity(0.10), LTColor.tagPink.opacity(0)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .transition(.opacity)
            }
        }
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: fadeLength)
                Color.clear.frame(height: fadeTail)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
