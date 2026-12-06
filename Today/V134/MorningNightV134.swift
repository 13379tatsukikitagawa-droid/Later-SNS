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
    /// まだ ひらいて いない きのうの 枚数(段階7 と 同じ 名前。見出しの 文は 段階7)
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
                    ForEach(Array(headline.enumerated()), id: \.offset) { i, word in
                        Text(word).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(i == 0 ? AnyShapeStyle(Color.white) : AnyShapeStyle(LinearGradient(colors: [Color(hex6: 0xDADADF), LTColor.tagGray], startPoint: .top, endPoint: .bottom)))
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
                            MilkFilmV134(time: HomeV134Rules.clock(t), width: 96, sheen: i == 0)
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
                    Text("きのうの写真が\(max(1, times.count))枚ひらけます").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                    Text("今日1枚撮るたびに、1枚ずつひらきます。").font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)
                }.frame(maxWidth: .infinity).padding(.top, 24)
                VStack(spacing: 14) {
                    // F-B-11:名前は 見えて いる 字「撮るとひらく」(音声コントロールで 押せる)。下の 字は 2回 読まない
                    Button { onShoot() } label: { HashLensView(size: 84) }.buttonStyle(HVPress(scale: 0.94)).accessibilityLabel("撮るとひらく")
                    Text("撮るとひらく").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).accessibilityHidden(true)
                    Button { LTHaptics.play(.tap); onLater() } label: {
                        Text("あとで").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(width: 120, height: 44)
                    }.buttonStyle(.plain)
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
                Text(litWho > 0 ? list.prefix(litWho).map(\.name).joined(separator: "・") + "がひらいた" : "")
                    .font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.leading, 20)
                    .opacity(litWho > 0 ? 1 : 0).animation(.easeOut(duration: 0.3), value: litWho)
            }
            .frame(minHeight: 34).accessibilityElement(children: .ignore)
            .accessibilityLabel(litWho > 0 ? list.prefix(litWho).map(\.name).joined(separator: "・") + "がひらいた" : "")
        }
    }
}

/// 消灯中(0:00〜9:00):Home の 中身は 強く ぼかして 暗く(呼ぶ 側で)、まんなかに カウントダウン
struct LightsOutV134: View {
    var times: [Date]
    var target: Date
    var now: Date
    /// 入らない 高さ(夜の 招待と ならべる 時)では フィルムの 列を はぶく(F-B-09)
    var compact = false

    var body: some View {
        VStack(spacing: 0) {
            Text("9:00まで").font(LTFont.ui(14, weight: .heavy)).tracking(1).foregroundStyle(LTColor.ink2)
            Text(timerInterval: now...max(target, now.addingTimeInterval(1)), countsDown: true).font(LTFont.display(86)).monospacedDigit()
                .foregroundStyle(LinearGradient(colors: [.white, LTColor.tagGray], startPoint: .top, endPoint: .bottom)).lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 6)
            // F-Z-05:うその 数(max(1, n))を やめ、「撮ると」を 入れる。0枚の 日は 撮れる ことだけ 言う(DESIGN_SPEC 7.4)
            Text(times.isEmpty ? LTCopy.nightLeadZero : LTCopy.nightLeadShot(count: "\(times.count)")).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .multilineTextAlignment(.center).lineSpacing(5).padding(.top, 14)
            if !compact {
                HStack(spacing: 12) {
                    ForEach(Array(times.prefix(3).enumerated()), id: \.offset) { _, t in MilkFilmV134(time: HomeV134Rules.clock(t), width: 62) }
                }.padding(.top, 34)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RadialGradient(colors: [Color(hex6: 0x2A2118).opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 260).allowsHitTesting(false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(times.isEmpty ? LTCopy.nightA11yZero : LTCopy.nightA11yShot(count: "\(times.count)"))
    }
}
