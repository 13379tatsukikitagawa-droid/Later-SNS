import SwiftUI

// v134 Phase 4:GOOD MORNING(9:00)と 消灯(0:00〜9:00)。見本 screens/12 ・ 24。

/// ミルク色の フィルム(撮った 時刻つき)。光が 流れる
struct MilkFilmV134: View {
    var time: String
    var width: CGFloat = 96
    var sheen = false
    /// 段階40:動画なら 長さ(▶ の 印。中身は 見せない)
    var videoMs: Int? = nil
    @State private var sweep = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let photoW = width - 12
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: photoW, height: photoW * 4 / 3 - 4)
                .overlay {
                    if sheen && !reduceMotion {
                        LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: photoW * 0.5).rotationEffect(.degrees(18)).offset(x: sweep ? photoW : -photoW).blendMode(.plusLighter)
                    }
                }.clipped()
                .overlay(alignment: .bottomTrailing) { if videoMs != nil { VideoBadge(durationMs: videoMs, compact: width < 90).padding(4) } }
            Text(time).font(LTFont.stamp(11)).foregroundStyle(Color(hex6: 0x7A766D)).frame(height: 22)
        }
        .padding(.top, 6).padding(.horizontal, 6)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .loopWhileVisible(.easeInOut(duration: 2.4), autoreverses: false, delay: 0.6, value: $sweep, active: sheen)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(time)に撮った1枚")
    }
}

/// 9:00 に はじめて ひらいた とき(1日1回)
struct GoodMorningV134: View {
    var times: [Date]
    /// 段階40:times と 同じ 順の 動画の 長さ(写真は nil)
    var videoMs: [Int?] = []
    /// まだ ひらいて いない きのうの 枚数(段階7:うその 数を 言わない。0 なら 見出しを 出さない)
    var waiting: Int = 0
    var now: Date = Date()
    /// F-B-15:本当に 出た 時(ここで「今日は 出した」の 印を つける)
    var onShown: () -> Void = {}
    var onShoot: () -> Void
    var onLater: () -> Void
    /// v150:「9:00に みんなで ひらく」。友だちの 顔(3人まで)。0人 なら 出さない。数は 出さない
    /// だれの 顔を 出すかは 質問14 の 答えまで 待つ(今は 呼ぶ 側が 空を わたす。DEBUG の 代用も しない)
    var friends: [(name: String, avatar: UIImage?, id: String)] = []
    @State private var lit = false
    /// F-B-15:友だちが ひらいた 振動の 予約。閉じたら 取り消す(閉じた あとに 鳴らさない)
    @State private var cheer: Task<Void, Never>?
    @State private var rise = [false, false, false]
    @State private var litWho = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            RadialGradient(colors: [Color(hex6: 0xC8D4A0).opacity(0.5), Color(hex6: 0x2A3318).opacity(0.25), .clear], center: UnitPoint(x: 0.5, y: 0.05), startRadius: 0, endRadius: 420)
                .ignoresSafeArea().opacity(lit ? 1 : 0).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 0) {
                // F-B-15:見出しは 時間で 変える(11:00 より 後は YESTERDAY)
                let headline = HomeV134Rules.goodMorningHeadline(now: now)
                VStack(alignment: .leading, spacing: -28) {
                    // 段階55(監査 2-5):銀の グラデを やめて 白 1色(並びは s59 の GOOD MORNING で 直す)
                    ForEach(Array(headline.enumerated()), id: \.offset) { _, word in
                        Text(word).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(LTColor.ink)
                    }
                }
                .font(LTFont.display(84)).padding(.top, 70).accessibilityElement(children: .combine).accessibilityLabel(headline.joined(separator: " ")).accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    Text(HomeV134Rules.dayLabel(now).replacingOccurrences(of: " ", with: " · ")).font(LTFont.display(24)).foregroundStyle(LTColor.ink2)
                }.padding(.top, 4)
                whoOpened.padding(.top, 18)
                Spacer(minLength: 16)
                HStack(spacing: 14) {
                    ForEach(Array(times.prefix(3).enumerated()), id: \.offset) { i, t in
                        // F-Z-12:ひらく 瞬間に 待った 時間(「16時間20分待った」)
                        VStack(spacing: 8) {
                            MilkFilmV134(time: HomeV134Rules.clock(t), width: 96, sheen: i == 0, videoMs: videoMs.indices.contains(i) ? videoMs[i] : nil)
                            Text(HomeV134Rules.waitedLabel(captured: t)).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
                                .lineLimit(1).minimumScaleFactor(0.85).accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(HomeV134Rules.clock(t))に撮った1枚。\(HomeV134Rules.waitedLabel(captured: t))")
                        .offset(y: rise[i] ? 0 : 60).opacity(rise[i] ? 1 : 0)
                    }
                }
                VStack(spacing: 6) {
                    if waiting > 0 { Text(LTCopy.morningLead(count: "\(waiting)")).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white) }
                    Text(LTCopy.morningSub).font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)
                }.frame(maxWidth: .infinity).padding(.top, 24).accessibilityElement(children: .combine)
                VStack(spacing: 14) {
                    // F-B-11:名前は 見えて いる 字(音声コントロールで 押せる)。下の 字は 2回 読まない ・ F-Z-06:「あとで」の 上に 1行
                    // F-Z-16:アプリの 印(平ら)・押すと 段の 分 しずむ
                    Button { onShoot() } label: { LTAppMark(size: 84) }.buttonStyle(LTAppMarkSinkStyle(size: 84)).accessibilityLabel(LTCopy.filmSubWaiting)
                    Text(LTCopy.filmSubWaiting).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8).accessibilityHidden(true)
                    Button { LTHaptics.play(.tap); onLater() } label: {
                        Text("あとで").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(width: 120, height: 44)
                    }.buttonStyle(.ltPlain)
                }.frame(maxWidth: .infinity).padding(.top, 34).padding(.bottom, 24)
            }.padding(.horizontal, 22)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            onShown()
            LTHaptics.play(.nineAM)
            if reduceMotion { lit = true; rise = [true, true, true]; litWho = friends.prefix(3).count; return }
            let n = min(3, friends.count)
            if n > 0 {                                     // 1.3秒から 0.7秒おき ・ 1人に 1回 コツ(Task で 持ち、閉じたら 取り消す)
                cheer = Task { @MainActor in
                    for i in 0..<n {
                        try? await Task.sleep(for: .seconds(i == 0 ? 1.3 : 0.7))
                        guard !Task.isCancelled else { return }
                        withAnimation(LTMotion.springSpec) { litWho = i + 1 }
                        LTHaptics.friendOpened()
                    }
                }
            }
            withAnimation(.easeOut(duration: 1.6)) { lit = true }
            for i in 0..<3 { withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.7).delay(0.5 + 0.18 * Double(i))) { rise[i] = true } }
        }
        .onDisappear { cheer?.cancel(); cheer = nil }
    }
}

extension GoodMorningV134 {
    /// Friend の 顔が 1人ずつ あかるく(ライムの 輪)+「ようこ・れなが ひらいた」。数は 出さない
    @ViewBuilder var whoOpened: some View {
        let list = Array(friends.prefix(3))
        if !list.isEmpty {
            HStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.offset) { i, f in
                    let on = litWho > i
                    AvatarViewV147(name: f.name, id: f.id, image: f.avatar, size: 30)
                        .saturation(on ? 1 : 0).brightness(on ? 0 : -0.55)
                        .overlay(Circle().strokeBorder(LTColor.lime, lineWidth: 2).padding(-4).opacity(on ? 1 : 0))
                        .padding(2.5).background(Circle().fill(Color.black))
                        .scaleEffect(on ? 1.08 : 1).padding(.trailing, -8)
                }
                Text(litWho > 0 ? list.prefix(litWho).map(\.name).joined(separator: String(localized: "・")) + String(localized: "がひらいた") : "")
                    .font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.leading, 20)
                    .opacity(litWho > 0 ? 1 : 0).animation(.easeOut(duration: 0.3), value: litWho)
            }
            .frame(minHeight: 34).accessibilityElement(children: .ignore)
            .accessibilityLabel(litWho > 0 ? list.prefix(litWho).map(\.name).joined(separator: String(localized: "・")) + String(localized: "がひらいた") : "")
        }
    }
}

/// 消灯中(0:00〜9:00):Home の 中身は 強く ぼかして 暗く(呼ぶ 側で)、まんなかに カウントダウン。
/// 段階7(F-B-05):文は 枚数から 作る(times = 9:00 から ひらく 自分の 写真 = 直近の 窓の 写真)。読み上げも 同じ 文 + のこり時間(1分ごと)
struct LightsOutV134: View {
    var times: [Date]
    /// 段階40:times と 同じ 順の 動画の 長さ(写真は nil)
    var videoMs: [Int?] = []
    var target: Date
    var now: Date
    /// 入らない 高さ(夜の 招待と ならべる 時)では フィルムの 列を はぶく(F-B-09)
    var compact = false

    var body: some View {
        LTEveryMinute { _ in                                     // 段階68:TimelineView を 使わない(iOS 27.3 の 起動 フリーズ)
            VStack(spacing: 0) {
                Text(LTCopy.filmLeadNight).font(LTFont.ui(14, weight: .heavy)).tracking(1).foregroundStyle(LTGlassText.fill(0.72)).ltGlassText(0.72)   // 段階72:ガラスの 字
                FilmCountdownV170(target: target, font: LTFont.display(86), style: LTGlassText.fill(), minimumScale: 0.6, unitFont: LTFont.ui(24, weight: .heavy))   // 段階72:ガラスの 字
                    .ltGlassText()
                    .padding(.top, 6)
                Text(HomeV134Rules.nightLead(shots: times.count)).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTGlassText.fill(0.72)).ltGlassText(0.72)
                    .multilineTextAlignment(.center).lineSpacing(5).padding(.top, 14)
                if !compact {
                    HStack(spacing: 12) {
                        ForEach(Array(times.prefix(3).enumerated()), id: \.offset) { i, t in MilkFilmV134(time: HomeV134Rules.clock(t), width: 62, videoMs: videoMs.indices.contains(i) ? videoMs[i] : nil) }
                    }.padding(.top, 34)
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RadialGradient(colors: [Color(hex6: 0x2A2118).opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 260).allowsHitTesting(false))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(HomeV134Rules.nightSpoken(shots: times.count, now: HomeClockV170.now(), target: target))
        }
    }
}
