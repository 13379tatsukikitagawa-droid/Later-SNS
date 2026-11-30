// v147 S12:Trip の 中の 部品(チケット・現像中の 山・誰が 何枚の 帯・レンズ・メンバーの 列・日にち)。見本:design/v147/reference/TripInsideParts.swift
import SwiftUI

// MARK: - チケット

struct TripTicketV147: View {
    enum Stub { case opensIn(TimeInterval, progress: Double)   // きょうの写真がひらくまで（秒は出さない）
                case startsIn(days: Int, date: String)          // はじまる前
                case finished(total: Int) }                      // ぜんぶひらいた
    let code: String          // OSA
    let dest: String          // 大阪
    let range: String         // 11.25 → 11.27
    let status: String        // 2日目 / 3日間
    let live: Bool
    let stub: Stub

    private let paper = Color(hex6: 0xF4F2EC), sub = Color(hex6: 0x6E6A61)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(code).font(LTFont.display(20)).tracking(0.6)
                    Text(range).font(LTFont.stamp(11.5)).foregroundStyle(sub)
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Circle().fill(live ? LTColor.lime : Color(hex6: 0x8A867C)).frame(width: 7, height: 7)
                    Text(status).font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(.white)
                }
                .padding(.leading, 9).padding(.trailing, 11).frame(height: 26).background(Color(hex6: 0x111111), in: Capsule())
            }
            .padding(.top, 14).padding(.leading, 18).padding(.trailing, 14)

            Text(dest).font(LTFont.ui(46, weight: .black)).tracking(-0.9)
                .lineLimit(1).minimumScaleFactor(28 / 46)                 // 長い行き先は 28pt まで小さく
                .padding(.horizontal, 18).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)

            stubView
                .padding(.horizontal, 18).padding(.top, 13).padding(.bottom, 14)
                .overlay(alignment: .top) { perforation }
                .padding(.top, 12)
        }
        .foregroundStyle(Color(hex6: 0x111111))
        .background(paper)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.9), radius: 22, y: 20)
    }

    @ViewBuilder private var stubView: some View {
        switch stub {
        case let .opensIn(sec, progress):
            VStack(spacing: 12) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("みんなの写真がひらくまで").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(sub)
                        duration(sec)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 7) {
                        Text("あしたの").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(sub)
                        Text("9:00").font(LTFont.display(31)).foregroundStyle(sub)
                    }
                }
                GeometryReader { g in
                    Capsule().fill(Color(hex6: 0x2B2823).opacity(0.13))
                        .overlay(alignment: .leading) { Capsule().fill(Color(hex6: 0x2B2823)).frame(width: g.size.width * progress) }
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }
        case let .startsIn(days, date):
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("出発まで").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(sub)
                    (Text("\(days)").font(LTFont.display(31)) + Text("日").font(LTFont.ui(13, weight: .heavy)))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 7) {
                    Text("はじまる日").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(sub)
                    Text(date).font(LTFont.display(31)).foregroundStyle(sub)
                }
            }
        case let .finished(total):
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("旅のフィルム").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(sub)
                    (Text("\(total)").font(LTFont.display(31)) + Text("枚").font(LTFont.ui(13, weight: .heavy)))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 7) {
                    Text("ぜんぶ").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(sub)
                    Text("ひらいた").font(LTFont.ui(22, weight: .heavy)).foregroundStyle(sub)
                }
            }
        }
    }

    /// 「20時間29分」：数字は大きく、単位は小さく。秒は出さない（v145：せかさない）。1分ごとに更新すれば十分
    private func duration(_ sec: TimeInterval) -> some View {
        let s = max(0, Int(sec)), h = s / 3600, m = (s / 60) % 60
        return Group {
            if h > 0 { Text("\(h)").font(LTFont.display(31)) + Text("時間").font(LTFont.ui(13, weight: .heavy)) + Text(String(format: "%02d", m)).font(LTFont.display(31)) + Text("分").font(LTFont.ui(13, weight: .heavy)) }
            else { Text("\(m)").font(LTFont.display(31)) + Text("分").font(LTFont.ui(13, weight: .heavy)) }
        }
        .monospacedDigit()
        .accessibilityLabel(h > 0 ? "\(h)時間\(m)分" : "\(m)分")
    }

    /// 切り取り線（点線 2pt）と、左右の丸ぬき 18pt（一覧のチケットと同じ）
    private var perforation: some View {
        ZStack {
            LineV147().stroke(Color(hex6: 0xCFCABE), style: StrokeStyle(lineWidth: 2, dash: [5, 4])).frame(height: 2)
            HStack { Circle().fill(.black).frame(width: 18, height: 18).offset(x: -9); Spacer(); Circle().fill(.black).frame(width: 18, height: 18).offset(x: 9) }
        }
        .offset(y: -1)
    }
}

private struct LineV147: Shape { func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: 0, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }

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
                RoundedRectangle(cornerRadius: 4).fill(Color(hex6: 0xCFCBC1).opacity(1 - Double(j) * 0.15))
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
        .accessibilityLabel("現像中の\(shots.count)枚")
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
        .shadow(color: .black.opacity(0.9), radius: 10, y: 12)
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
                        Text(s.takenAt, format: .dateTime.hour().minute()).font(LTFont.stamp(11)).foregroundStyle(Color(hex6: 0xB4420E)).padding(.top, 3)
                        Text(s.place ?? "場所なし").font(LTFont.ui(9.5, weight: .heavy)).foregroundStyle(Color(hex6: 0x2B2823)).lineLimit(1)
                    }
                    .padding(4).padding(.bottom, 2)
                    .frame(width: w)
                    .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.9), radius: 12, y: 14)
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
        UIAccessibility.post(notification: .announcement, argument: mine.map { "\($0.takenAt.formatted(.dateTime.hour().minute()))、\($0.place ?? "場所なし")" }.joined(separator: "。"))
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
        .accessibilityLabel((parts.map { "\($0.name)\($0.count)枚" } + ["あと\(left)枚"]).joined(separator: "・"))
    }
}

// MARK: - 撮る：Lattag のレンズ

struct TripLensButtonV147: View {
    let dest: String
    let left: Int                  // あと何枚
    let action: () -> Void
    var onFull: () -> Void = {}
    @State private var dive = false

    var body: some View {
        VStack(spacing: 7) {
            Button {
                guard left > 0 else { LTHaptics.play(.warning); onFull(); return }              // 撮りきった:warning + トースト
                LTHaptics.play(.lensPress)                                                       // ふにっ
                withAnimation(.easeIn(duration: 0.17)) { dive = true }                           // レンズに 飛びこむ ように
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) { action(); dive = false }
            } label: {
                HashLensView(size: 64, locked: left <= 0).scaleEffect(dive ? 1.4 : 1).opacity(dive ? 0 : 1)
            }
            .buttonStyle(PressScaleV147(scale: 0.92))
            .accessibilityLabel(left > 0 ? "\(dest)のフィルムで撮る(あと\(left)枚)" : "\(dest)のフィルムは、きょうは撮りきった")

            Text(left > 0 ? "あと\(left)枚" : "きょうは撮りきった")
                .font(LTFont.ui(12, weight: .heavy))
                .foregroundStyle(left > 0 ? LTColor.ink : LTColor.ink2)
                .accessibilityHidden(true)
        }
        .padding(.bottom, 22)
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0), .init(color: .black.opacity(0.92), location: 0.66)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 150).frame(maxWidth: .infinity)
                .allowsHitTesting(false).ignoresSafeArea(edges: .bottom)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - 人の色（帯・メンバーの輪・「4枚」）

enum TripFilmColorV147 {
    /// ミルク色の 紙の 上で 4.5:1 以上に なる 色(モックの TCOL と 同じ)。帯・メンバーの 輪・「4枚」の 丸に 使う。自分(index 0)は 緑
    static func of(_ index: Int, isMe: Bool) -> Color {
        if isMe || index == 0 { return Color(hex6: 0x3A5C07) }
        let palette: [UInt32] = [0xA8225F, 0x2850B8, 0x4A2FB0, 0x7E4A08, 0x1A6B44, 0x9A3412, 0x4B4B52]
        return Color(hex6: palette[(index - 1) % palette.count])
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
                Text("メンバー").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
                Text("\(members.count)人").font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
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
        let name = m.isMe ? "あなた" : m.name
        return Button { LTHaptics.play(.tap); if m.isMe { onOpenMe() } else { onOpenPerson(m) } } label: {
            VStack(spacing: 11) {
                AvatarViewV147(name: m.name, id: m.id.isEmpty ? m.name : m.id, image: m.avatar, size: 48)
                    .overlay {
                        if shotsToday != nil {
                            Circle().strokeBorder(.black, lineWidth: 2).padding(-2)
                            Circle().strokeBorder(color, lineWidth: 2).padding(-4)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if n > 0 {
                            Text("\(n)枚").font(LTFont.ui(10.5, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 6).frame(height: 18)
                                .background(color, in: Capsule()).overlay(Capsule().strokeBorder(.black, lineWidth: 2).padding(-2)).offset(y: 7)
                        }
                    }
                Text(name).font(LTFont.ui(11.5, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
            }
            .frame(minWidth: 52).contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.94))
        .accessibilityLabel(n > 0 ? "\(name)のプロフィール(きょう\(n)枚)" : "\(name)のプロフィール")
    }

    private var addButton: some View {
        Button(action: onAdd) {
            VStack(spacing: 11) {
                Circle().strokeBorder(.white.opacity(0.24), lineWidth: 1.5).frame(width: 48, height: 48)
                    .overlay(Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(LTColor.lime))
                Text("追加").font(LTFont.ui(11.5, weight: .bold)).foregroundStyle(LTColor.ink2)
            }.frame(minWidth: 52)
        }
        .buttonStyle(PressScaleV147(scale: 0.94)).accessibilityLabel("メンバーを追加")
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

    private var word: String { switch state { case .opened: "ひらいた"; case .today: "きょう"; case .tomorrow: "あした"; case .later: "まだ" } }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(day)日目").font(LTFont.ui(14.5, weight: .heavy)).foregroundStyle(selected ? .black : LTColor.ink)
                HStack(spacing: 5) {
                    dot
                    Text("\(date) · \(word)").font(LTFont.ui(11, weight: .bold))
                }
                .foregroundStyle(selected ? .black : LTColor.ink2)
            }
            .padding(.horizontal, 12)
            .frame(minWidth: 96, maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(selected ? Color(hex6: 0xF5F5F7) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(PressScaleV147(scale: 0.97))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var dot: some View {
        switch state {
        case .opened: Circle().fill(selected ? Color(hex6: 0x111111) : .white.opacity(0.5)).frame(width: 6, height: 6)
        case .today: Circle().fill(selected ? Color(hex6: 0x111111) : LTColor.lime).frame(width: 6, height: 6)
        case .tomorrow, .later: Circle().strokeBorder(selected ? Color(hex6: 0x111111) : .white.opacity(0.5), lineWidth: 1.2).frame(width: 6, height: 6)
        }
    }
}


