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
                    // v173:0件は 0人 Home と 同じ ことば(セリフの 見出し + 1行 → 主役の 紙の 券 1枚 → 手がかり)。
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
/// k = clamp(見える 高さ ÷ 560, 0.82, 1.08)、字の 大きさは 左右 31 を のこす 幅まで。入らない 時は k を 0.72 まで 下げる。
/// S111(ユーザー「背景に Trip の 写真みたいな ものを ・ BeReal の デザインを もとに」):中身は 1枚の 大きな カード(角丸 32)。
/// カードの 上は ぼかした 写真の モザイク → カードの 色へ 消える。のこりの 高さは 見出しの 上の 写真の 帯が のびる(黒い 空きを のこさない)
enum TripEmptyLayoutV173 {
    static let baseHeight: CGFloat = 560
    /// 主役の 券(見本 328 × 約 236)
    static let passW: CGFloat = 328, passH: CGFloat = 236
    static let headingLarge: CGFloat = 48, headingSmall: CGFloat = 40
    static let sideMargin: CGFloat = 31
    /// S111:カード(画面の 左右 12 ・ 上 6 ・ 中の 余白 12 ・ 角丸 32 = かたまりの 形)
    static let cardMargin: CGFloat = 12, cardPad: CGFloat = 12, cardTop: CGFloat = 6, cardRadius: CGFloat = 32
    /// S111:見出しの 上に 見える 写真の 帯(最小)。のこりの 高さは ここが のびる
    static let bandMin: CGFloat = 28
    /// S111:手がかり → 参加の タイル
    static let joinTop: CGFloat = 16
    /// 2026-12-09(ユーザーの 依頼「前の 形 ・ 横に もう少し 長く」):券の 幅は カードの 中 いっぱい(画面の 左右 24 ・ 字の 大きさ k は そのまま ・ 傾けても カードの 中)
    static let wideMargin: CGFloat = cardMargin + cardPad
    static func wideWidth(screen w: CGFloat, _ m: Metrics) -> CGFloat { max(m.passW, w - wideMargin * 2) }
    static let minK: CGFloat = 0.82, maxK: CGFloat = 1.08, floorK: CGFloat = 0.72
    /// 紙 だけ 傾ける(封筒と 同じ)
    static let tilt: Double = -1.5
    /// 入って くる 時の 傾き ・ 位置(見えた 時に 1回 だけ ・ 視差効果を減らす では 動かさない)
    static let landTilt: Double = -4, landRise: CGFloat = 18
    /// 説明は 1行
    static let lineLimit = 1
    /// 段階88:参加の 2枚の タイル(QR の 読む 枠 ・ リンクの 鎖)の 高さ と 下の バーとの 間
    static let joinHeight: CGFloat = 60, bottomGap: CGFloat = 18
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
        /// 説明 → 券 の あき ・ 券 → 手がかり
        var gap: CGFloat { 24 * k }
        var hintGap: CGFloat { 18 * k }
    }

    /// 中身の 高さ(カードの 上 + 写真の 帯 + 見出し + 12 + 説明 20 + 券 + 手がかり + 参加 + カードの 下)。字が ふつうの 大きさの 時
    static func content(_ m: Metrics) -> CGFloat {
        cardTop + bandMin + m.heading + 12 + 20 + m.passH + m.hintGap + 17 + joinTop + joinHeight + cardPad + bottomGap
    }
    static func required(_ m: Metrics) -> CGFloat { content(m) + m.gap }

    /// S111:見出しの 上の 写真の 帯 = のこりの 高さ ぜんぶ(最小 bandMin)。スクロールの 中では Spacer が のびないので 計算で 決める
    static func band(available h: CGFloat, _ m: Metrics) -> CGFloat {
        guard h > 0 else { return bandMin }
        return max(bandMin, bandMin + h - required(m))
    }

    /// S111:写真が 消えはじめる 所(下から):券の 上 35% から 下は カードの 色
    static func fade(_ m: Metrics) -> (length: CGFloat, tail: CGFloat) { (m.gap + m.passH * 0.6, m.passH * 0.4) }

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
/// ・段階88(ユーザー「動きが 少ない ・ 参加を 字では なく 見て わかる 形に」):
///   見えた 時に 1回 = 見出しが 1語ずつ ・ 券が 入る → 消印が トン(振動 land)→ 紙の 光が 1回 横切る → 切り取り線を 飛行機が 1回 わたる。
///   見えて いる 間 = 券が ゆっくり 浮く(2.5pt ・ 0.35°)+ 端末の 傾きで 3D に 傾き 光が 動く ・ ＋の 輪が 3回 だけ ひろがる ・ QR の 線が 上下。
///   動きは offset ・ rotation ・ scale ・ opacity だけ(ぼかし なし)。見えない タブ ・ 視差効果を減らす では 止める
/// ・参加は 2枚の タイル:［QR の 読む 枠 → 読む 画面］［鎖 → KEY / リンクの 画面］(ライムは 使わない ・ 券の ＋ が 主役)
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
    @State private var landed = false
    @State private var stamped = false
    @State private var sweep: CGFloat = TripEmptyMotionV174.sweepFrom
    @State private var planeGo = false
    @State private var planeDone = false
    @State private var sheenRest = false
    @State private var pulse = 0
    @State private var introDone = false
    @State private var tilt = GlassTilt()
    /// S111:ぼかした 写真の モザイク(1回 だけ 作って キャッシュ ・ nil = 写真 なしの 背景)
    @State private var backdrop: UIImage?

    /// くり返しの 動き(浮く ・ 傾き ・ QR の 線)を 動かす か
    private var moving: Bool { TripEmptyMotionV174.runs(visible: visible, reduceMotion: reduceMotion) }

    var body: some View {
        let m = TripEmptyLayoutV173.metrics(available: available, width: width)
        VStack(spacing: 0) {
            card(m)
                .padding(.horizontal, TripEmptyLayoutV173.cardMargin)
                .padding(.top, TripEmptyLayoutV173.cardTop)
                .padding(.bottom, TripEmptyLayoutV173.bottomGap)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: available > 0 ? available : nil)
        .task(id: visible) { await play() }
        .task(id: TripBackdropRulesS111.signature(friendPosts)) { await loadBackdrop() }
        .onDisappear { tilt.stop() }
    }

    /// S111:BeReal の ような 1枚の カード。上 = ぼかした 写真(見出しの 上の 帯が のびる)→ 見出し → 券 / 下 = 手がかり → 参加
    private func card(_ m: TripEmptyLayoutV173.Metrics) -> some View {
        let r = TripEmptyLayoutV173.cardRadius
        let fade = TripEmptyLayoutV173.fade(m)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                Color.clear.frame(height: TripEmptyLayoutV173.band(available: available, m))
                header(m)
                Color.clear.frame(height: m.gap)
                pass(m)
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                TripBackdropS111(image: backdrop, fadeLength: fade.length, fadeTail: fade.tail)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r, style: .continuous))
            }
            Text(LTCopy.tripEmptyTap).font(LTFont.ui(13, weight: .semibold)).tracking(0.4).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 24).padding(.top, m.hintGap)
                .opacity(landed ? 1 : 0)
                .animation(reduceMotion ? nil : LTMotion.reveal.delay(0.5), value: landed)
                .accessibilityHidden(true)                                                  // 券の ボタンの 名前で 読む
            join
                .padding(.top, TripEmptyLayoutV173.joinTop)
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

    /// 見えた 時:はじめの 1回 だけ 入って くる 流れ。見えて いる 間 だけ 傾きを 読み、＋の 輪を 3回(iOS 18〜25 の 見えない タブでは 待つ)
    private func play() async {
        guard visible else { tilt.stop(); return }
        guard !reduceMotion else {
            landed = true; stamped = true; sweep = TripEmptyMotionV174.sweepTo; planeDone = true; sheenRest = true; introDone = true
            return
        }
        tilt.start()
        defer { if !visible { tilt.stop() } }
        if !introDone {
            introDone = true
            withAnimation(LTMotion.reveal) { landed = true }
            guard await wait(TripEmptyMotionV174.stampAt) else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) { stamped = true }
            LTHaptics.play(.land)
            guard await wait(TripEmptyMotionV174.sweepAt - TripEmptyMotionV174.stampAt) else { return }
            withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: TripEmptyMotionV174.sweepDuration)) { sweep = TripEmptyMotionV174.sweepTo }
            guard await wait(TripEmptyMotionV174.planeAt - TripEmptyMotionV174.sweepAt) else { return }
            withAnimation(.timingCurve(0.5, 0, 0.3, 1, duration: TripEmptyMotionV174.planeDuration)) { planeGo = true }
            guard await wait(TripEmptyMotionV174.planeDuration - 0.25) else { return }
            withAnimation(.easeOut(duration: 0.3)) { planeDone = true; sheenRest = true }
        }
        for _ in 0..<TripEmptyMotionV174.pulses {
            guard await wait(TripEmptyMotionV174.pulseGap) else { return }
            pulse += 1
        }
    }

    /// 待つ(見えなく なったら false)
    private func wait(_ s: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(max(0, s)))
        return !Task.isCancelled && visible
    }

    private func header(_ m: TripEmptyLayoutV173.Metrics) -> some View {
        VStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                TripEmptyHeadingV173(size: m.heading, shown: landed, animated: !reduceMotion)
                TripEmptyHeadingV173(size: TripEmptyLayoutV173.headingSmall, shown: landed, animated: !reduceMotion)
            }
            Text(LTCopy.tripEmptyTitle).font(LTFont.ui(14.5, weight: .heavy)).foregroundStyle(backdrop == nil ? LTColor.ink2 : LTColor.ink2OnPhoto)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : TripEmptyLayoutV173.lineLimit).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .opacity(landed ? 1 : 0).offset(y: landed ? 0 : 8)
                .animation(reduceMotion ? nil : LTMotion.reveal.delay(TripEmptyMotionV174.wordStagger * 2), value: landed)
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    /// 主役の 券(全体 = Trip を つくる)。押すと 少し 縮む(LTPressStyle の .button ・ 振動 tick)
    private func pass(_ m: TripEmptyLayoutV173.Metrics) -> some View {
        Button { onNew() } label: {
            TripEmptyPassV173(k: m.k, issued: TripEmptyLayoutV173.issued(now),
                              stamped: stamped, planeGo: planeGo, planeDone: planeDone, pulse: pulse, sweep: sweep, sheenRest: sheenRest, tilt: moving ? tilt : nil)
                .frame(width: TripEmptyLayoutV173.wideWidth(screen: width, m))
        }
        .buttonStyle(.lt(.button))
        .modifier(TripEmptyFloatV174(running: moving && landed, tilt: tilt, k: m.k))
        .rotationEffect(.degrees(landed ? TripEmptyLayoutV173.tilt : TripEmptyLayoutV173.landTilt))
        .offset(y: landed ? 0 : TripEmptyLayoutV173.landRise * m.k)
        .opacity(landed ? 1 : 0)
        .animation(reduceMotion ? nil : LTMotion.reveal.delay(TripEmptyMotionV174.wordStagger), value: landed)
        .accessibilityLabel(LTCopy.tripEmptyCreate)
        .accessibilityHint(LTCopy.tripEmptyLine(n: "\(TripV143Rules.perDay)"))
        .accessibilityIdentifier("trip.empty.card")
    }

    /// 参加:2枚の しずかな タイル(面は surface2 ・ 細い ふち ・ ライム なし)。左 = QR を 読む 枠(線が 上下)・ 右 = 鎖(KEY / リンク)
    private var join: some View {
        HStack(spacing: 10) {
            Button { onJoin() } label: {
                TripJoinTileV174(label: LTCopy.tripEmptyJoinQR) { TripJoinScanGlyphV174(running: moving) }
            }
            .buttonStyle(.lt(.button))
            .accessibilityLabel(LTCopy.tripEmptyJoinQRA11y)
            .accessibilityIdentifier("trip.empty.join.qr")
            Button { onJoinCode() } label: {
                TripJoinTileV174(label: LTCopy.tripEmptyJoinLink) { TripJoinLinkGlyphV174() }
            }
            .buttonStyle(.lt(.button))
            .accessibilityLabel(LTCopy.tripEmptyJoinLinkA11y)
            .accessibilityIdentifier("trip.empty.join.link")
        }
        .opacity(landed ? 1 : 0).offset(y: landed ? 0 : 10)
        .animation(reduceMotion ? nil : LTMotion.reveal.delay(0.6), value: landed)
    }
}

/// 段階88:0件の 動きの きまり(時間 ・ 大きさ)。テストで 読む
enum TripEmptyMotionV174 {
    /// 見出しの 1語ずつ の 間
    static let wordStagger: Double = 0.09
    /// 消印が トン と 押される(券が 入って から)
    static let stampAt: Double = 0.55
    /// 紙の 光が 1回 横切る(-1.6 → 1.6 = 左の 外 → 右の 外)。そのあとは 端末を 傾けた 時 だけ 光る(まっすぐ = 光 なし ・ 消印と ＋を 白く しない)
    static let sweepAt: Double = 0.75, sweepDuration: Double = 1.1
    static let sweepFrom: CGFloat = -1.6, sweepTo: CGFloat = 1.6
    /// 止まった あとの 光:位置 = 傾き × 0.9 ・ 濃さ = |傾き| × 2.5(1 まで)
    static func restSheen(tiltX: Double) -> (x: CGFloat, opacity: Double) { (CGFloat(tiltX) * 0.9, min(1, abs(tiltX) * 2.5)) }
    /// 飛行機が 切り取り線を 1回 わたる
    static let planeAt: Double = 1.0, planeDuration: Double = 1.8
    /// ＋の 輪:見える たびに 3回 だけ
    static let pulses = 3, pulseGap: Double = 2.4
    /// 浮く:周期 6秒 ・ 2.5pt / 傾き 周期 8秒 ・ 0.35°
    static let floatPeriod: Double = 6, floatAmp: CGFloat = 2.5
    static let swayPeriod: Double = 8, swayAmp: Double = 0.35
    /// 端末の 傾き(-1〜1)→ 3D の 角度
    static let tiltY: Double = 6, tiltX: Double = 4
    /// QR の 線の 周期
    static let scanPeriod: Double = 2.2

    static func runs(visible: Bool, reduceMotion: Bool) -> Bool { visible && !reduceMotion }

    /// 浮く 量(t 秒)
    static func float(_ t: Double) -> (y: CGFloat, rotation: Double) {
        (floatAmp * CGFloat(sin(t * 2 * .pi / floatPeriod)), swayAmp * sin(t * 2 * .pi / swayPeriod))
    }

    /// QR の 線の 位置(0 = 上 〜 1 = 下 ・ 行って 戻る)
    static func scan(_ t: Double) -> CGFloat {
        let p = t.truncatingRemainder(dividingBy: scanPeriod) / scanPeriod
        let tri = p < 0.5 ? p * 2 : 2 - p * 2
        return CGFloat(tri * tri * (3 - 2 * tri))                  // はしで ゆっくり
    }
}

/// 券を ゆっくり 浮かせ、端末の 傾きで 3D に 傾ける。中身(券)は 描きなおさない(この 修飾の 中 だけ 毎コマ)
struct TripEmptyFloatV174: ViewModifier {
    var running: Bool
    var tilt: GlassTilt
    var k: CGFloat

    func body(content: Content) -> some View {
        PausableTimeline(minimumInterval: nil, paused: !running) { ctx in
            let f: (y: CGFloat, rotation: Double) = running ? TripEmptyMotionV174.float(ctx.date.timeIntervalSinceReferenceDate) : (0, 0)
            content
                .rotation3DEffect(.degrees(running ? tilt.x * TripEmptyMotionV174.tiltY : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .rotation3DEffect(.degrees(running ? -tilt.y * TripEmptyMotionV174.tiltX : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
                .rotationEffect(.degrees(f.rotation))
                .offset(y: f.y * k)
        }
    }
}

/// 参加の タイル 1枚(絵 40pt + 短い 字)。高さ 60 ・ 押せる 所は タイル ぜんぶ
struct TripJoinTileV174<Glyph: View>: View {
    var label: String
    @ViewBuilder var glyph: () -> Glyph

    var body: some View {
        HStack(spacing: 10) {
            glyph().frame(width: 40, height: 40)
            Text(label).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: TripEmptyLayoutV173.joinHeight)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// QR を 読む 絵:ファインダーの 4つの 角 + 小さな QR(v92 と 同じ 角の 目 + 点)+ 上下する 線。
/// 飾りの 絵(読めない ・ 読む 必要 なし)。線は 見えて いる 間 だけ 動く
struct TripJoinScanGlyphV174: View {
    var running: Bool

    /// 5×5 の 点(角の 目の 所は 抜く)
    private static let dots: [(Int, Int)] = [(2, 0), (2, 1), (0, 2), (1, 2), (3, 2), (2, 3), (4, 3), (3, 4), (4, 4), (2, 4)]

    var body: some View {
        ZStack {
            TripScanCornersV174().stroke(LTColor.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            miniQR.frame(width: 22, height: 22)
            PausableTimeline(minimumInterval: nil, paused: !running) { ctx in
                let p = running ? TripEmptyMotionV174.scan(ctx.date.timeIntervalSinceReferenceDate) : 0.5
                Capsule().fill(LTColor.ink).frame(width: 30, height: 1.6)
                    .shadow(color: LTColor.ink.opacity(0.5), radius: 2)
                    .offset(y: (p - 0.5) * 26)
                    .opacity(running ? 0.9 : 0)
            }
        }
        .accessibilityHidden(true)
    }

    private var miniQR: some View {
        Canvas { ctx, size in
            let c = size.width / 5
            let ink = GraphicsContext.Shading.color(LTColor.ink2)
            for (x, y) in [(0, 0), (3, 0), (0, 3)] {
                let r = CGRect(x: CGFloat(x) * c, y: CGFloat(y) * c, width: c * 2, height: c * 2)
                ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.8, dy: 0.8), cornerRadius: c * 0.5), with: ink, lineWidth: 1.4)
                ctx.fill(Path(ellipseIn: r.insetBy(dx: c * 0.62, dy: c * 0.62)), with: ink)
            }
            for (x, y) in Self.dots {
                ctx.fill(Path(ellipseIn: CGRect(x: CGFloat(x) * c, y: CGFloat(y) * c, width: c, height: c).insetBy(dx: c * 0.18, dy: c * 0.18)), with: ink)
            }
        }
    }
}

/// ファインダーの 4つの 角(長さ 9)
struct TripScanCornersV174: Shape {
    func path(in r: CGRect) -> Path {
        let l: CGFloat = 9, q: CGFloat = 4
        var p = Path()
        for (cx, cy, sx, sy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0), (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
            p.move(to: CGPoint(x: cx, y: cy + sy * l))
            p.addLine(to: CGPoint(x: cx, y: cy + sy * q))
            p.addQuadCurve(to: CGPoint(x: cx + sx * q, y: cy), control: CGPoint(x: cx, y: cy))
            p.addLine(to: CGPoint(x: cx + sx * l, y: cy))
        }
        return p.insetBy(1)
    }
}

private extension Path {
    /// 線の 太さの ぶん 内側へ(角が 切れない)
    func insetBy(_ d: CGFloat) -> Path {
        let b = boundingRect
        guard b.width > 2 * d, b.height > 2 * d else { return self }
        let t = CGAffineTransform(translationX: b.midX, y: b.midY)
            .scaledBy(x: (b.width - 2 * d) / b.width, y: (b.height - 2 * d) / b.height)
            .translatedBy(x: -b.midX, y: -b.midY)
        return applying(t)
    }
}

/// リンク ・ KEY の 絵:点線の 丸(券の 切り取り線と 同じ ことば)+ 鎖
struct TripJoinLinkGlyphV174: View {
    var body: some View {
        ZStack {
            Circle().strokeBorder(LTColor.ink2.opacity(0.6), style: StrokeStyle(lineWidth: 1.4, dash: [3.5, 3]))
            Image(systemName: "link").font(LTFont.fixed(16, weight: .heavy)).foregroundStyle(LTColor.ink)
        }
        .accessibilityHidden(true)
    }
}

/// 見出し:英語の セリフ(Instrument Serif)。斜体は 1語(somewhere.)だけ。0人 Home の 見出しと 同じ 作り。
/// 段階88:見えた 時に 1語ずつ 下から(shown)
struct TripEmptyHeadingV173: View {
    var size: CGFloat
    var shown = true
    var animated = true
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.24) {
            word(Text(LTCopy.tripEmptyHeadingLead).font(Typo.title(size)), 0)
            word(Text(LTCopy.tripEmptyHeadingEm).font(Typo.title(size, italic: true)), 1)
        }
        .tracking(-size * 0.01)
        .foregroundStyle(LTColor.ink).lineLimit(1).fixedSize()
    }

    private func word(_ t: some View, _ i: Int) -> some View {
        t.opacity(shown ? 1 : 0).offset(y: shown ? 0 : size * 0.3)
            .animation(animated ? LTMotion.reveal.delay(Double(i) * TripEmptyMotionV174.wordStagger) : nil, value: shown)
    }
}

/// 0件の 主役:まだ 行き先の ない 紙の 搭乗券(共通の 券の 紙 ・ 形 ・ 切り取り線)。
/// 頭 =「LATTAG TRIP」+ 消印(発券した 日 ・ かざりは これ 1つ)/ 大きな「WHERE TO?」。
/// 半券 = 1日の枚数 23 ・ ひらく 9:00 + ライムの ＋(この 画面の ライムは これ 1つ ・ 一覧の 券で QR が ある 所)
struct TripEmptyPassV173: View {
    var k: CGFloat = 1
    var issued: String
    /// 段階88:消印が 押された か(押される 時に 大きい → トン)
    var stamped = true
    /// 飛行機が 切り取り線を わたる(左 → 右)・ わたり 終えて 消えた
    var planeGo = false
    var planeDone = true
    /// ＋の 輪(1つ ふえる たびに 1回 ひろがる)
    var pulse = 0
    /// 紙の 光の 位置(券の 幅の 半分 単位)・ 横切り 終えた か
    var sweep: CGFloat = TripEmptyMotionV174.sweepTo
    var sheenRest = true
    /// 端末の 傾き(nil = 動かさない)
    var tilt: GlassTilt? = nil

    @State private var perfY: CGFloat?
    private static let space = "tripEmptyPass"

    var body: some View {
        let pad = 22 * k
        let shape = TripPassShape(radius: TripPassRules.radius, notch: 10 * k, notchY: perfY)
        VStack(alignment: .leading, spacing: 0) {
            head.padding(.horizontal, pad).padding(.top, pad * 0.8).padding(.bottom, pad * 0.75)
            TripPassPerforation()
                .overlay { plane }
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
        // 紙の 光は 影の 外(光が 動いても 影を 描きなおさない)
        .overlay { TripEmptySheenV174(sweep: sweep, rest: sheenRest, tilt: tilt).clipShape(shape).allowsHitTesting(false) }
    }

    /// 切り取り線の 上を 1回 わたる 飛行機(わたり 終えたら 消える ・ かざりは 消印 1つ の まま)
    private var plane: some View {
        Image(systemName: "airplane").font(LTFont.fixed(13 * k, weight: .heavy)).foregroundStyle(LTColor.paperInk2)
            .padding(.horizontal, 4 * k)
            .frame(maxWidth: .infinity, alignment: planeGo ? .trailing : .leading)
            .padding(.horizontal, 18 * k)
            .opacity(planeGo && !planeDone ? 0.85 : 0)
            .accessibilityHidden(true)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 4 * k) {
            HStack(alignment: .center, spacing: 8) {
                Text(verbatim: TripPassRules.label).font(LTFont.stamp(TripPassRules.labelSize)).tracking(2.2).foregroundStyle(LTColor.paperLabel)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                ZeroPostmarkV172(date: issued, k: 0.9 * k)
                    .scaleEffect(stamped ? 1 : 1.7)
                    .opacity(stamped ? 1 : 0)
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
                .background { ring }
        }
        .accessibilityHidden(true)
    }

    /// ＋の 輪:pulse が ふえる たびに 1回 ひろがって 消える(scale ・ opacity だけ)
    private var ring: some View {
        Circle().strokeBorder(LTColor.limeInk.opacity(0.55), lineWidth: 1.5)
            .keyframeAnimator(initialValue: CGFloat(1), trigger: pulse) { v, s in
                v.scaleEffect(s).opacity(pulse == 0 ? 0 : Double(max(0, 1.75 - s) / 0.75))
            } keyframes: { _ in
                KeyframeTrack { CubicKeyframe(1, duration: 0.01); CubicKeyframe(1.75, duration: 1.2) }
            }
    }
}

/// 紙の 光の 帯(白の うすい 斜めの 帯)。位置 = 1回 横切る sweep + 端末の 傾き。この 部品 だけ 傾きを 読む(券は 描きなおさない)
struct TripEmptySheenV174: View {
    var sweep: CGFloat
    var rest: Bool
    var tilt: GlassTilt?

    var body: some View {
        let r = TripEmptyMotionV174.restSheen(tiltX: tilt?.x ?? 0)
        let x = rest ? r.x : sweep
        // 斜めの 帯は 勾配の 向きで 作る(回転 ・ 拡大を しない = 券の 読み上げの 枠を 大きく しない)
        LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.36), .init(color: .white.opacity(0.28), location: 0.5), .init(color: .white.opacity(0), location: 0.64)],
                       startPoint: UnitPoint(x: 0, y: 0.25), endPoint: UnitPoint(x: 1, y: 0.75))
            .visualEffect { c, p in c.offset(x: x * p.size.width * 0.5) }
            .blendMode(.plusLighter)
            .opacity(rest ? r.opacity : 1)
            .accessibilityHidden(true)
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
