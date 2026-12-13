// v147 S12:Trip の 中の 部品(チケット・現像中の 山・誰が 何枚の 帯・レンズ・メンバーの 列・日にち)。見本:design/v147/reference/TripInsideParts.swift
import SwiftUI

// MARK: - チケット(段階58:共通の TripPass medium。紙の 色を 書き直さない)

struct TripTicketV147: View {
    enum Stub { case opensIn(TimeInterval, progress: Double)   // きょうの写真がひらくまで（秒は 1時間を 切ってから）
                case startsIn(days: Int, date: String)          // はじまる前
                case finished(total: Int) }                      // ぜんぶひらいた
    let code: String          // OSA
    let dest: String          // 大阪
    let range: String         // 11.25 → 11.27
    let status: String        // 2日目 / 3日間
    let live: Bool
    let stub: Stub

    var body: some View {
        TripPass(size: .medium, code: code, name: dest, status: status, live: live) {
            VStack(alignment: .leading, spacing: 10) {
                if !range.isEmpty {
                    Text(range).font(LTFont.stamp(12)).foregroundStyle(LTColor.paperInk2).lineLimit(1).minimumScaleFactor(0.8)
                }
                stubView
            }
        }
    }

    @ViewBuilder private var stubView: some View {
        switch stub {
        case let .opensIn(sec, progress):
            VStack(spacing: 12) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(LTCopy.s58PassUntil).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel)
                        duration(sec)
                    }
                    Spacer(minLength: 8)
                    TripPassField(label: LTCopy.s58PassTomorrow, value: "9:00", alignment: .trailing, valueFont: LTFont.display(31))
                }
                Capsule().fill(LTColor.paperInk.opacity(0.13))
                    .overlay(alignment: .leading) { Capsule().fill(LTColor.paperInk).scaleEffect(x: max(0.001, progress), y: 1, anchor: .leading) }
                    .frame(height: 3)
                    .accessibilityHidden(true)
            }
        case let .startsIn(days, date):
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(LTCopy.s58PassDepartIn).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel)
                    (Text("\(days)").font(LTFont.display(31)) + Text("日").font(LTFont.ui(13, weight: .heavy))).foregroundStyle(LTColor.paperInk)
                }
                Spacer(minLength: 8)
                TripPassField(label: LTCopy.s58PassStartDay, value: date, alignment: .trailing, valueFont: LTFont.display(31))
            }
        case let .finished(total):
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(LTCopy.s58PassFilm).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperLabel)
                    (Text("\(total)").font(LTFont.display(31)) + Text("枚").font(LTFont.ui(13, weight: .heavy))).foregroundStyle(LTColor.paperInk)
                }
                Spacer(minLength: 8)
                Text(LTCopy.s58PassAllOpened).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(LTColor.paperInk2)
            }
        }
    }

    /// 「20時間29分」：数字は大きく、単位は小さく(段階54:アプリ全体で 同じ 形 ・ 1時間を 切ったら「59:12」)
    private func duration(_ sec: TimeInterval) -> some View {
        FilmCountdownV170(target: HomeClockV170.now().addingTimeInterval(sec), font: LTFont.display(31), style: LTColor.paperInk, minimumScale: 0.7, unitFont: LTFont.ui(13, weight: .heavy))
    }
}

// MARK: - 現像中のプリントの山（長押しで、自分のプリントだけのぞく）

/// きょうのフィルムの1枚。写真そのものは持たない（9:00 まで読まない）
struct TripShotV147: Identifiable {
    let index: Int                 // 0〜22（撮った順）
    let takenBy: String            // uid
    let isMine: Bool
    let takenAt: Date              // 今の撮影データ
    let place: String?             // 今の撮影データ（無ければ「場所なし」）
    let latent: LatentGrid?        // 撮った時に端末で作る 6×8 の色(v145 と同じ。形は出ない)。端末に 無い 時は 膜の 色だけ
    var id: Int { index }
}

/// v145 の InstaxDevelop（Metal）と同じ式で「気配」を描くビュー。アプリの今の部品に置きかえてよい
/// t は 0〜0.34（DV_LMAX）。progress（撮った時 → あしたの9:00）から latentT = 0.34 × (1 − (1 − progress)^1.5)
struct LatentPrintV147: View {
    let grid: LatentGrid?
    let t: Double
    @State private var image: Image?
    var body: some View {
        ZStack {
            if let image {
                image.resizable().interpolation(.high).modifier(DevelopEffect(t: t, eCap: Develop.latentECap, satK: Develop.latentSatK))
            } else { Develop.veilColor }
            FilmGrain(opacity: 0.4)
        }
        .task(id: grid) { if let cg = grid?.smoothImage() { image = Image(decorative: cg, scale: 1) } }
    }
}

struct TripDevelopingPileV147: View {
    let shots: [TripShotV147]          // きょう撮った分（撮った順）
    let dateStamp: String          // "'26 11 26"
    let now: Date
    let opensAt: Date              // あしたの 9:00
    var introOnAppear = true
    var onHint: () -> Void = {}       // 入った時だけ、いちばん上を 1.4秒で早送り（撮って戻った時は false）

    @State private var peeking = 0                // すべり出ている自分のプリントの数
    @State private var holding = false
    @State private var introT: Double = 1
    @State private var doneTick = 0
    @State private var hint = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var mine: [TripShotV147] { shots.filter(\.isMine) }
    private var top3: [TripShotV147] { Array(shots.suffix(3)) }
    private var thickness: Int { max(0, min(4, Int((Double(shots.count) / 5).rounded(.up)) - 1)) }   // 5枚ごとに、うしろの紙が1枚ふえる

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            pile
            peekRow
        }
        .task { await intro() }
    }

    private var pile: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<thickness, id: \.self) { j in                  // うしろの紙（3pt ずつ・だんだん暗く）
                RoundedRectangle(cornerRadius: 4).fill(LTColor.milkBottom.opacity(1 - Double(j) * 0.15))
                    .frame(width: 82, height: 114).offset(x: 12 + CGFloat(j + 1) * 3, y: 8 - CGFloat(j + 1) * 3)
            }
            ForEach(Array(top3.enumerated()), id: \.element.id) { i, s in
                let layer = top3.count - 1 - i                         // 0 がいちばん上（最新）
                printCard(s, isTop: layer == 0)
                    .brightness(layer == 0 ? 0 : layer == 1 ? -0.04 : -0.09)
                    .offset(x: CGFloat(layer) * 6, y: 16 - CGFloat(layer) * 4)
                    .offset(y: holding && layer == 0 ? -3 : 0)
            }
        }
        .frame(width: 106, height: 130, alignment: .topLeading)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: holdDuration, maximumDistance: 30) {
            // 全部出た
            withAnimation(.spring(duration: 0.38, bounce: 0.35)) { peeking = mine.count }
            doneTick += 1; LTHaptics.endHold(); LTHaptics.play(.peekPile)
        } onPressingChanged: { pressing in
            holding = pressing
            if pressing { startRamp() } else { stopRamp(); withAnimation(.spring(duration: 0.3)) { peeking = 0 } }
        }
        .simultaneousGesture(TapGesture().onEnded { hint = true; onHint() })    // さっと押した時：「長押しで、あなたの写真をのぞける」（トースト）
        .accessibilityElement()
        .accessibilityLabel("まだひらいていない\(shots.count)枚")
        .accessibilityHint(mine.isEmpty ? "あなたの写真は、まだない" : "ダブルタップで、あなたの\(mine.count)枚の時刻と場所")
        .accessibilityAction { showForVoiceOver() }
    }

    private func printCard(_ s: TripShotV147, isTop: Bool) -> some View {
        VStack(spacing: 0) {
            LatentPrintV147(grid: s.latent, t: isTop ? latentT(s) * introT : latentT(s))
                .aspectRatio(3/4, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    if isTop { Text(dateStamp).font(LTFont.stamp(7.5)).foregroundStyle(LTColor.stamp).padding(3) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
        }
        .padding(.horizontal, 5).padding(.top, 5).padding(.bottom, 15)
        .frame(width: 82)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 4))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)       // S117G:影は やわらかく
    }

    /// 長押しで出てくる自分のプリント（時刻と場所だけ）
    private var peekRow: some View {
        GeometryReader { g in
            let n = mine.count, w: CGFloat = 64
            let step = n > 1 ? min(72, (g.size.width - w) / CGFloat(n - 1)) : 0
            ZStack(alignment: .topLeading) {
                ForEach(Array(mine.enumerated()), id: \.element.id) { i, s in
                    VStack(alignment: .leading, spacing: 3) {
                        LatentPrintV147(grid: s.latent, t: latentT(s)).aspectRatio(3/4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 2))
                        Text(LTCopy.clock(s.takenAt)).font(LTFont.stamp(12)).foregroundStyle(LTColor.stamp).padding(.top, 3)
                        Text(s.place ?? LTCopy.s54NoPlace).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.handInk).lineLimit(1)
                    }
                    .padding(4).padding(.bottom, 2)
                    .frame(width: w)
                    .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 5)      // S117G:影は やわらかく
                    .offset(x: i < peeking ? CGFloat(i) * step : -(CGFloat(i) * step + w))   // 山の方からすべり出る
                    .opacity(i < peeking ? 1 : 0)
                    .animation(.spring(duration: 0.38, bounce: 0.35).delay(Double(i) * 0.15), value: peeking)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var holdDuration: Double { 0.26 + 0.15 * Double(max(1, mine.count)) }

    /// 現像の進み：撮った時 → あしたの9:00（v145 と同じ曲線・同じ上限）
    private func latentT(_ s: TripShotV147) -> Double {
        let total = opensAt.timeIntervalSince(s.takenAt), el = now.timeIntervalSince(s.takenAt)
        let p = min(1, max(0, el / max(1, total)))
        return 0.34 * (1 - pow(1 - p, 1.5))
    }

    private func intro() async {
        guard introOnAppear, !reduceMotion else { return }
        introT = 0
        try? await Task.sleep(for: .milliseconds(260))
        withAnimation(.easeOut(duration: 1.4)) { introT = 1 }           // 「ここまでの夜」を早送り
        LTHaptics.play(.developingPeek)
    }

    // 押している間：今の「ながおし」と同じ CHHaptic（強さ 0.15→1.0・鋭さ 0.3→0.8、transient を 0.17→0.045秒おき）
    private func startRamp() { LTHaptics.beginHold(); Task { @MainActor in let d = holdDuration; var t = 0.0; while holding, t < d { try? await Task.sleep(for: .milliseconds(50)); t += 0.05; LTHaptics.updateHold(progress: min(1, t / d)) } } }
    private func stopRamp()  { LTHaptics.endHold() }
    private func showForVoiceOver() {
        withAnimation { peeking = mine.count }
        doneTick += 1
        UIAccessibility.post(notification: .announcement, argument: mine.map { "\($0.takenAt.formatted(.dateTime.hour().minute()))、\($0.place ?? String(localized: "場所なし"))" }.joined(separator: "。"))
        Task { try? await Task.sleep(for: .seconds(2.6)); withAnimation { peeking = 0 } }
    }
}

// MARK: - 誰が何枚の帯

struct TripFilmBarV147: View {
    struct Part: Identifiable { let id: String; let name: String; let count: Int; let color: Color }
    let parts: [Part]              // メンバーの列と同じ順（自分が先頭）。0枚の人は入れない
    var capacity = 23

    var body: some View {
        let used = parts.reduce(0) { $0 + $1.count }, left = max(0, capacity - used)
        GeometryReader { g in
            let gap: CGFloat = 2, n = CGFloat(parts.count + (left > 0 ? 1 : 0))
            let unit = (g.size.width - gap * max(0, n - 1)) / CGFloat(capacity)
            HStack(spacing: gap) {
                ForEach(parts) { p in Rectangle().fill(p.color).frame(width: max(4, unit * CGFloat(p.count))) }
                if left > 0 { Rectangle().fill(.white.opacity(0.09)).frame(width: unit * CGFloat(left)) }
            }
            .animation(.spring(duration: 0.6), value: used)
        }
        .frame(height: 8)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityElement()
        .accessibilityLabel((parts.map { String(localized: "\($0.name)\($0.count)枚") } + [String(localized: "あと\(left)枚")]).joined(separator: String(localized: "・")))
    }
}

// MARK: - 撮る：Lattag のレンズ(段階58:下の バー(トーク の となり)に 置く。字と かげは バーの 側)

struct TripLensButtonV147: View {
    let dest: String
    let left: Int                  // あと何枚
    let action: () -> Void
    var onFull: () -> Void = {}
    var size: CGFloat = 56
    @State private var dive = false

    var body: some View {
        Button {
            guard left > 0 else { LTHaptics.play(.warning); onFull(); return }              // 撮りきった:warning + トースト
            LTHaptics.play(.lensPress)                                                       // ふにっ
            withAnimation(.easeIn(duration: 0.17)) { dive = true }                           // レンズに 飛びこむ ように
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) { action(); dive = false }
        } label: {
            LTAppMark(size: size, locked: left <= 0).scaleEffect(dive ? 1.4 : 1).opacity(dive ? 0 : 1)
                .frame(minWidth: 56, minHeight: 56)
        }
        .buttonStyle(.lt(.icon, haptic: nil))
        .accessibilityLabel(left > 0 ? "\(dest)のフィルムで撮る(あと\(left)枚)" : "\(dest)のフィルムは、きょうは撮りきった")
        .accessibilityIdentifier("trip.room.lens")
    }
}

// MARK: - 人の色（帯・メンバーの輪・「4枚」）

enum TripFilmColorV147 {
    /// 段階58:黒の 上で 見える トークンの 色(Trip の ポップ 3色 + ミルク + 灰)。自分(index 0)は 白。
    /// 帯 ・ メンバーの 輪 ・「4枚」の 丸に 使う(丸の 字は paperInk)
    static let others: [Color] = [LTColor.tagPink, LTColor.tagSky, LTColor.tagYellow, LTColor.milkTop, LTColor.tagGray]
    static func of(_ index: Int, isMe: Bool) -> Color {
        if isMe || index == 0 { return LTColor.ink }
        return others[(max(1, index) - 1) % others.count]
    }
}

// MARK: - メンバーの列

struct TripMemberV147: Identifiable {
    let id: String                 // 押した 時に 開く プロフィールの ID(CloudKit の ユーザー名。自分は 空)
    let name: String
    let avatar: UIImage?
    let isMe: Bool
    let colorIndex: Int
}

struct TripMemberRowV147: View {
    let members: [TripMemberV147]          // 自分が 先頭
    let shotsToday: [Int: Int]?            // 撮れる 日だけ(colorIndex → 枚数)。ひらいた 日・まだの 日は nil(数を 出さない)
    let onAdd: () -> Void
    let onOpenMe: () -> Void               // 自分の Profile へ(push)
    let onOpenPerson: (TripMemberV147) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(LTCopy.s58SettingsMembers).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
            }.padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(members) { m in face(m) }
                    addButton
                }.padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 12)
            }
        }
    }

    private func face(_ m: TripMemberV147) -> some View {
        let color = TripFilmColorV147.of(m.colorIndex, isMe: m.isMe)
        let n = shotsToday?[m.colorIndex] ?? 0
        let name = m.isMe ? String(localized: "あなた") : m.name
        return Button { if m.isMe { onOpenMe() } else { onOpenPerson(m) } } label: {
            VStack(spacing: 12) {
                LTAvatar(name: m.name, id: m.id, image: m.avatar, size: 48)
                    .overlay {
                        if shotsToday != nil {
                            Circle().strokeBorder(LTColor.bg, lineWidth: 2).padding(-2)
                            Circle().strokeBorder(color, lineWidth: 2).padding(-4)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if n > 0 {
                            Text("\(n)枚").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperInk).padding(.horizontal, 6).frame(minHeight: 20)
                                .background(color, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.bg, lineWidth: 2).padding(-2))
                                .alignmentGuide(.bottom) { $0[VerticalAlignment.center] }        // 丸の 下の ふちに 札の まんなか(決めうちの offset なし)
                        }
                    }
                Text(name).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
            }
            .frame(minWidth: 52).contentShape(Rectangle())
        }
        .buttonStyle(.lt(.icon))
        .accessibilityLabel(n > 0 ? "\(name)のプロフィール(きょう\(n)枚)" : "\(name)のプロフィール")
    }

    private var addButton: some View {
        Button(action: onAdd) {
            VStack(spacing: 12) {
                Circle().strokeBorder(LTColor.hairline2, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(width: 48, height: 48)
                    .overlay(Image(systemName: "plus").font(LTFont.fixed(17, weight: .semibold)).foregroundStyle(LTColor.ink))
                Text(LTCopy.s58SettingsInvite).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
            }.frame(minWidth: 52)
        }
        .buttonStyle(.lt(.icon)).accessibilityLabel(LTCopy.s58RoomMenuInvite)
    }
}

// MARK: - 日にち（えらんだ日だけ白。ようすは点）

struct TripDayChipV147: View {
    enum State { case opened, today, tomorrow, later }
    let day: Int
    let date: String                       // "11.26"
    let state: State
    let selected: Bool
    let action: () -> Void

    private var word: String { switch state { case .opened: String(localized: "ひらいた"); case .today: String(localized: "きょう"); case .tomorrow: String(localized: "あした"); case .later: String(localized: "まだ") } }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                Text(LTCopy.s58PassDay(day: "\(day)")).font(LTFont.ui(14.5, weight: .heavy)).foregroundStyle(selected ? LTColor.paperInk : LTColor.ink)
                HStack(spacing: 5) {
                    dot
                    Text(date + LTCopy.s54Sep + word).font(LTFont.ui(12, weight: .bold)).lineLimit(1)
                }
                .foregroundStyle(selected ? LTColor.paperInk2 : LTColor.ink2)
            }
            .padding(.horizontal, 12)
            .frame(minWidth: 96, maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(selected ? LTColor.ink : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.lt(.button, haptic: .select))   // 段階83:呼ぶ 側が 鳴らさなければ sel
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var dot: some View {
        switch state {
        case .opened: Circle().fill(selected ? LTColor.paperInk : LTColor.ink2).frame(width: 6, height: 6)
        case .today: Circle().fill(selected ? LTColor.paperInk : LTColor.ink).frame(width: 6, height: 6)
        case .tomorrow, .later: Circle().strokeBorder(selected ? LTColor.paperInk : LTColor.ink2, lineWidth: 1.2).frame(width: 6, height: 6)
        }
    }
}


