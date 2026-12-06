import SwiftUI

// v134 Phase 4:GOOD MORNING(9:00)と 消灯(0:00〜9:00)。見本 screens/12 ・ 24。

/// ミルク色の フィルム(撮った 時刻つき)。光が 流れる
struct MilkFilmV134: View {
    var time: String
    var width: CGFloat = 96
    var sheen = false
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
            Text(time).font(LTFont.stamp(11)).foregroundStyle(Color(hex6: 0x7A766D)).frame(height: 22)
        }
        .padding(.top, 6).padding(.horizontal, 6)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onAppear { if sheen && !reduceMotion { withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: false).delay(0.6)) { sweep = true } } }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(time)に撮った1枚")
    }
}

/// 9:00 に はじめて ひらいた とき(1日1回)
struct GoodMorningV134: View {
    var times: [Date]
    /// まだ ひらいて いない きのうの 枚数(段階7:うその 数を 言わない。0 なら 見出しを 出さない)
    var waiting: Int = 0
    var now: Date = Date()
    var onShoot: () -> Void
    var onLater: () -> Void
    /// v150:「9:00に みんなで ひらく」。Friend の 顔(3人まで)。0人 なら 出さない。数は 出さない
    /// TODO(api):「いま ひらいた 人」は サーバーに まだ 無い。今は きのう のせた Friend を 代わりに 使う
    var friends: [(name: String, avatar: UIImage?, id: String)] = []
    @State private var lit = false
    @State private var rise = [false, false, false]
    @State private var litWho = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            RadialGradient(colors: [Color(hex6: 0xC8D4A0).opacity(0.5), Color(hex6: 0x2A3318).opacity(0.25), .clear], center: UnitPoint(x: 0.5, y: 0.05), startRadius: 0, endRadius: 420)
                .ignoresSafeArea().opacity(lit ? 1 : 0).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: -28) {
                    Text("GOOD").foregroundStyle(.white)
                    Text("MORNING").foregroundStyle(LinearGradient(colors: [Color(hex6: 0xDADADF), LTColor.tagGray], startPoint: .top, endPoint: .bottom))
                }
                .font(LTFont.display(84)).padding(.top, 70).accessibilityElement(children: .combine).accessibilityLabel("GOOD MORNING").accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    Text(HomeV134Rules.dayLabel(now).replacingOccurrences(of: " ", with: " · ")).font(LTFont.display(24)).foregroundStyle(LTColor.ink2)
                }.padding(.top, 4)
                whoOpened.padding(.top, 18)
                Spacer(minLength: 16)
                HStack(spacing: 14) {
                    ForEach(Array(times.prefix(3).enumerated()), id: \.offset) { i, t in
                        MilkFilmV134(time: HomeV134Rules.clock(t), width: 96, sheen: i == 0)
                            .frame(maxWidth: .infinity)
                            .offset(y: rise[i] ? 0 : 60).opacity(rise[i] ? 1 : 0)
                    }
                }
                VStack(spacing: 6) {
                    if waiting > 0 { Text(LTCopy.morningLead(count: "\(waiting)")).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white) }
                    Text(LTCopy.morningSub).font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)
                }.frame(maxWidth: .infinity).padding(.top, 24).accessibilityElement(children: .combine)
                VStack(spacing: 14) {
                    Button { onShoot() } label: { HashLensView(size: 84) }.buttonStyle(HVPress(scale: 0.94)).accessibilityLabel("撮る")
                    Text(LTCopy.filmSubWaiting).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)     // F-Z-06:「あとで」の 上に 1行
                    Button { LTHaptics.play(.tap); onLater() } label: {
                        Text("あとで").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(width: 120, height: 44)
                    }.buttonStyle(.plain)
                }.frame(maxWidth: .infinity).padding(.top, 34).padding(.bottom, 24)
            }.padding(.horizontal, 22)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            LTHaptics.play(.nineAM)
            if reduceMotion { lit = true; rise = [true, true, true]; litWho = friends.prefix(3).count; return }
            for i in 0..<min(3, friends.count) {          // 1.3秒から 0.7秒おき ・ 1人に 1回 コツ
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.3 + 0.7 * Double(i)) { withAnimation(LTMotion.springSpec) { litWho = i + 1 }; LTHaptics.friendOpened() }
            }
            withAnimation(.easeOut(duration: 1.6)) { lit = true }
            for i in 0..<3 { withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.7).delay(0.5 + 0.18 * Double(i))) { rise[i] = true } }
        }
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
                Text(litWho > 0 ? list.prefix(litWho).map(\.name).joined(separator: "・") + "がひらいた" : "")
                    .font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.leading, 20)
                    .opacity(litWho > 0 ? 1 : 0).animation(.easeOut(duration: 0.3), value: litWho)
            }
            .frame(minHeight: 34).accessibilityElement(children: .ignore)
            .accessibilityLabel(litWho > 0 ? list.prefix(litWho).map(\.name).joined(separator: "・") + "がひらいた" : "")
        }
    }
}

/// 消灯中(0:00〜9:00):Home の 中身は 強く ぼかして 暗く(呼ぶ 側で)、まんなかに カウントダウン。
/// 段階7(F-B-05):文は 枚数から 作る(times = 9:00 から ひらく 自分の 写真 = 直近の 窓の 写真)。読み上げも 同じ 文 + のこり時間(1分ごと)
struct LightsOutV134: View {
    var times: [Date]
    var target: Date
    var now: Date

    var body: some View {
        TimelineView(ClockMinutesScheduleV170()) { _ in
            VStack(spacing: 0) {
                Text(LTCopy.filmLeadNight).font(LTFont.ui(14, weight: .heavy)).tracking(1).foregroundStyle(LTColor.ink2)
                FilmCountdownV170(target: target, font: LTFont.display(86), style: LinearGradient(colors: [.white, LTColor.tagGray], startPoint: .top, endPoint: .bottom), minimumScale: 0.6)
                    .padding(.top, 6)
                Text(HomeV134Rules.nightLead(shots: times.count)).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink2)
                    .multilineTextAlignment(.center).lineSpacing(5).padding(.top, 14)
                HStack(spacing: 12) {
                    ForEach(Array(times.prefix(3).enumerated()), id: \.offset) { _, t in MilkFilmV134(time: HomeV134Rules.clock(t), width: 62) }
                }.padding(.top, 34)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RadialGradient(colors: [Color(hex6: 0x2A2118).opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 260).allowsHitTesting(false))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(HomeV134Rules.nightSpoken(shots: times.count, now: HomeClockV170.now(), target: target))
        }
    }
}
