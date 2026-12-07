import SwiftUI

/// v111 §7:参加の 演出「搭乗ゲート」(約 3.0 秒 ・ 右上に スキップ)。動きは scale ・ rotation ・ opacity と 出入りの offset だけ(ぼかし なし)。
/// 参加の 処理が 終わって から 出す。終わったら `onDone`(その Trip の 画面へ)。
/// 段階58:券は 共通の TripPass(medium)。置き方は VStack(決めうちの offset で 置かない)・ 画面の ゆれは やめた(ゆれは モック だけ)・
/// 自分の 丸は 券から 席へ matchedGeometryEffect で 飛ぶ(座標を 計算しない)。
struct BoardingGateV111: View {
    var tripName: String
    var colorIndex: Int
    var date: Date = Date()
    var seatIndex: Int
    var memberLimit: Int
    var occupied: Int
    var myName: String
    var myAvatar: UIImage?
    var onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var flight
    @State private var passIn = false
    @State private var passUp = false
    @State private var seatsIn = false
    @State private var seated = false
    @State private var seatPop = false
    @State private var stamp = 0               // 0 まえ / 1 ドン / 2 おちつく
    @State private var wipe = false
    @State private var finished = false
    @State private var task: Task<Void, Never>?

    private var c: Color { PopColor.trip(colorIndex) }
    private var seatCount: Int { BoardingGateRulesV58.seatCount(memberLimit: memberLimit, seatIndex: seatIndex) }
    private var seatName: String { Self.label(seatIndex) }
    private var dateText: String { let f = DateFormatter(); f.dateFormat = "M/d"; return f.string(from: date) }

    static func label(_ i: Int) -> String { "\(Character(UnicodeScalar(65 + i / 4)!))\(i % 4 + 1)" }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                pass
                    .rotationEffect(.degrees(passIn ? TripPassRules.tilt : 6))
                    .scaleEffect(passUp ? 0.9 : 1)
                    .offset(y: passIn ? 0 : 80)                 // 出てくる 動き だけ
                    .opacity(passIn ? 1 : 0)
                seats
                    .opacity(seatsIn ? 1 : 0)
                    .scaleEffect(seatsIn ? 1 : 0.96)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            stampView
            Circle().fill(LTColor.lime).frame(width: 40, height: 40)
                .scaleEffect(wipe ? 46 : 0).allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .topTrailing) {
            Button { skip() } label: {
                Text(LTCopy.s58GateSkip).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
                    .padding(.horizontal, 16).frame(minHeight: 44).background(Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.lt(.button))
            .padding(.trailing, 16).padding(.top, 6)
        }
        .onAppear { start() }
        .onDisappear { task?.cancel() }
    }

    private var background: some View {
        ZStack {
            LTColor.bg
            RadialGradient(colors: [c.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: 420)
        }.ignoresSafeArea()
    }

    // MARK: パス(共通の TripPass)

    private var pass: some View {
        TripPass(size: .medium, code: TripV143Rules.destinationCode(tripName), name: tripName, status: dateText) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle().strokeBorder(c, lineWidth: 3).frame(width: 50, height: 50)
                    if !seated { avatar(44).matchedGeometryEffect(id: "me", in: flight) }
                }
                .frame(width: 50, height: 50)
                TripPassField(label: LTCopy.s58GatePassenger, value: myName, valueFont: LTFont.ui(17, weight: .heavy))
                TripPassField(label: LTCopy.s58GateSeat, value: seatName, valueFont: LTFont.display(26))
                Spacer(minLength: 4)
                TripPassField(label: LTCopy.s58GateOpens, value: "9:00", alignment: .trailing, valueFont: LTFont.display(26))
            }
        }
    }

    private func avatar(_ s: CGFloat) -> some View {
        LTAvatar(name: myName, image: myAvatar, size: s)
    }

    // MARK: 席

    private var seats: some View {
        VStack(spacing: 10) {
            Text(LTCopy.s58GateFront).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(0..<seatCount, id: \.self) { i in seat(i) }
            }
        }
        .padding(14)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(seatName)の席")
    }

    private func seat(_ i: Int) -> some View {
        let mine = i == seatIndex
        let taken = !mine && i < occupied
        return ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LTColor.surface3)
            if mine && seated { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.opacity(0.22)) }
            if mine { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(c, lineWidth: 2) }
            VStack(spacing: 4) {
                if mine && seated {
                    avatar(34).matchedGeometryEffect(id: "me", in: flight)
                    Text(myName).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)
                } else if taken {
                    Circle().fill(PopColor.tripCycle[i % 4]).frame(width: 34, height: 34)
                    Text(Self.label(i)).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
                } else {
                    Text(Self.label(i)).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
                }
            }.padding(.horizontal, 2)
        }
        .frame(height: 74)
        .padding(.leading, i % 4 == 2 ? 10 : 0).padding(.trailing, i % 4 == 1 ? 10 : 0)     // 通路
        .scaleEffect(mine && seatPop ? 0.86 : 1)
    }

    // MARK: スタンプ

    private var stampView: some View {
        VStack(spacing: 4) {
            Text("\(dateText)・\(seatName)").font(LTFont.stamp(12)).tracking(2.2)
            Text(verbatim: "WELCOME\nABOARD").font(LTFont.display(40)).tracking(1.4).multilineTextAlignment(.center).lineSpacing(0)
        }
        .foregroundStyle(LTColor.lime).padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 12)
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(LTColor.lime, lineWidth: 4))
        .background(LTColor.bg.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
        .rotationEffect(.degrees(-9))
        .scaleEffect(stamp == 0 ? 2.4 : (stamp == 1 ? 0.92 : 1))
        .opacity(stamp == 0 ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(stamp == 0)
    }

    // MARK: 進行

    private func start() {
        if reduceMotion {
            passIn = true; stamp = 2; seated = true; seatsIn = true
            LTHaptics.play(.success)
            task = Task { try? await Task.sleep(for: .milliseconds(900)); if !Task.isCancelled { finish() } }
            return
        }
        task = Task { @MainActor in
            func at(_ ms: Int, from: inout Int) async { try? await Task.sleep(for: .milliseconds(ms - from)); from = ms }
            var now = 0
            Haptics.play(.soft)
            withAnimation(LTMotion.card) { passIn = true }
            await at(620, from: &now); if Task.isCancelled { return }
            Haptics.play(.edge)
            withAnimation(LTMotion.sheet) { passUp = true }
            await at(900, from: &now); if Task.isCancelled { return }
            withAnimation(LTMotion.card) { seatsIn = true }
            await at(1180, from: &now); if Task.isCancelled { return }
            Haptics.play(.stretch)
            withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.55)) { seated = true }          // 券 → 席へ 飛ぶ
            await at(1740, from: &now); if Task.isCancelled { return }
            seatPop = true
            withAnimation(LTMotion.tap) { seatPop = false }
            Haptics.play(.land)
            await at(1960, from: &now); if Task.isCancelled { return }
            Haptics.play(.thud)
            withAnimation(.timingCurve(0.2, 1.4, 0.4, 1, duration: 0.2)) { stamp = 1 }
            withAnimation(.timingCurve(0.2, 1.4, 0.4, 1, duration: 0.22).delay(0.2)) { stamp = 2 }
            await at(2560, from: &now); if Task.isCancelled { return }
            LTHaptics.play(.success)
            withAnimation(.timingCurve(0.6, 0, 0.3, 1, duration: 0.5)) { wipe = true }
            await at(3050, from: &now); if Task.isCancelled { return }
            finish()
        }
    }

    private func skip() { task?.cancel(); finish() }
    private func finish() { guard !finished else { return }; finished = true; onDone() }
}

/// 段階58:ゲートの 決まり(テストで 見る)
enum BoardingGateRulesV58 {
    /// 席の 数(4つずつ ・ 8 以上)
    static func seatCount(memberLimit: Int, seatIndex: Int) -> Int { max(8, ((max(memberLimit, seatIndex + 1) + 3) / 4) * 4) }
    /// 画面を ゆらさない(モック だけの 物)
    static let shakesScreen = false
}
