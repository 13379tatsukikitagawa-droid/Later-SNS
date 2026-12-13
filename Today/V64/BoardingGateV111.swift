import SwiftUI

/// v111 §7:参加の 演出「搭乗ゲート」。リンクから Trip に 入った 時に 1回 だけ(約 3 秒 ・ どこを タップしても スキップ)。
/// Lattag の # の 改札を 紙の 券で 通る:
///   1 券が 下から 出る → 2 # の 読み取り機が 光り、光が 券を なでる → 3 # の 消印(切り取り線に またがる)ドン →
///   4 ビリッ(半券が 切り取り線で 切れて 落ちる ・ 消印も 半分 持って いく)→ 5 自分の 丸が 席へ 飛ぶ →
///   6 自分の 席から ライムが 広がり、WELCOME ABOARD が 1行ずつ 上がる(ライムは この 1か所 だけ)。
/// 動きは scale ・ rotation ・ opacity と 出入りの offset だけ(ぼかし なし ・ 画面は ゆらさない)。動きを 減らす = 重ねて 切りかえる だけ。
/// 参加の 処理が 終わって から 出す。終わったら `onDone`(その Trip の 画面へ)。
/// 段階58:券は 共通の TripPass(medium)。置き方は VStack(決めうちの offset で 置かない)・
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
    /// 読み取り機の ピッ(数が 変わる たびに 1回 光る)
    @State private var beep = 0
    /// 券を なでる 光(0 = 券の 上の 外 → 1 = 下の 外)
    @State private var scan: CGFloat = 0
    /// # の 消印:0 まえ / 1 ドン / 2 おちつく
    @State private var stamp = 0
    @State private var press = false
    @State private var passUp = false
    /// 半券の ビリッ:0 つながって いる / 1 さける / 2 落ちた
    @State private var tear = 0
    @State private var tearY: CGFloat?
    @State private var seatsIn = false
    @State private var seated = false
    @State private var seatPop = false
    /// 席から 広がる ライム:floodOn = 見える ・ flood = 広がった
    @State private var floodOn = false
    @State private var flood = false
    /// WELCOME ABOARD の 出た 行の 数(0〜4)
    @State private var welcome = 0
    @State private var seatPoint: CGPoint?
    @State private var rootSize: CGSize = .zero
    @State private var finished = false
    @State private var task: Task<Void, Never>?

    private var c: Color { PopColor.trip(colorIndex) }
    private var seatCount: Int { BoardingGateRulesV58.seatCount(memberLimit: memberLimit, seatIndex: seatIndex) }
    private var seatName: String { Self.label(seatIndex) }
    private var dateText: String { let f = DateFormatter(); f.dateFormat = "M/d"; return f.string(from: date) }

    static func label(_ i: Int) -> String { "\(Character(UnicodeScalar(65 + i / 4)!))\(i % 4 + 1)" }

    private static var rootSpace: String { "gateRoot" }
    private static var passSpace: String { "gatePass" }
    private static let readerSize: CGFloat = 52

    /// DEBUG だけ:`-debugGateSlow 6` で 全部を 6倍 ゆっくり(スクショで 途中の コマを 撮る ため)
    private static var slow: Double {
#if DEBUG
        max(1, UserDefaults.standard.double(forKey: "debugGateSlow"))
#else
        1
#endif
    }
    private func a(_ x: Animation) -> Animation { Self.slow == 1 ? x : x.speed(1 / Self.slow) }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                reader
                    .padding(.bottom, 16)
                    .opacity(passIn ? 1 : 0)
                    .scaleEffect(passIn ? 1 : 0.6)
                pass
                    .rotationEffect(.degrees(TripPassRules.tilt))      // S117G:券は まっすぐ(下から 上がる だけ)
                    .scaleEffect((passUp ? 0.9 : 1) * (press ? 0.975 : 1))
                    .offset(y: passIn ? 0 : 120)                // 出てくる 動き だけ
                    .opacity(passIn ? 1 : 0)
                    .zIndex(1)                                  // 落ちる 半券は 席の 上を 通る
                seats
                    .padding(.top, 18)
                    .opacity(seatsIn ? 1 : 0)
                    .scaleEffect(seatsIn ? 1 : 0.96)
                    .offset(y: seatsIn ? 0 : 24)                // 出てくる 動き だけ
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
        }
        // ライムの 大きな 丸は overlay に 置く(ZStack の 中だと 画面の 大きさが 丸に 合わせて 広がり、測り直しが 止まらない)
        .overlay { floodLayer }
        .overlay { welcomeView }
        .coordinateSpace(name: Self.rootSpace)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { rootSize = $0 }
        .contentShape(Rectangle())
        .onTapGesture { skip() }                                // どこを タップしても スキップ
        .overlay(alignment: .topTrailing) {
            Button { skip() } label: {
                Text(LTCopy.s58GateSkip).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2)
                    .padding(.horizontal, 16).frame(minHeight: 44).background(Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.lt(.button))
            .padding(.trailing, 16).padding(.top, 6)
            .opacity(floodOn ? 0 : 1)
        }
        .onAppear { start() }
        .onDisappear { task?.cancel() }
    }

    private var background: some View {
        ZStack {
            LTColor.bg
            RadialGradient(colors: [c.opacity(0.24), .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 440)
        }.ignoresSafeArea()
    }

    // MARK: # の 読み取り機(アプリの 印 = 改札の 目)

    private var reader: some View {
        let shape = RoundedRectangle(cornerRadius: LTAppMark.cornerRadius(Self.readerSize), style: .continuous)
        return LTAppMark(size: Self.readerSize)
            .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
            .background {
                shape.strokeBorder(Color.white.opacity(0.85), lineWidth: 2)
                    .keyframeAnimator(initialValue: ReaderRing(), trigger: beep) { ring, v in
                        ring.scaleEffect(v.scale).opacity(v.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(1, duration: 0.01 * Self.slow)
                            CubicKeyframe(2.1, duration: 0.5 * Self.slow)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(0.9, duration: 0.01 * Self.slow)
                            CubicKeyframe(0, duration: 0.5 * Self.slow)
                        }
                    }
            }
            .keyframeAnimator(initialValue: 1.0, trigger: beep) { mark, s in
                mark.scaleEffect(s)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(1.12, duration: 0.1 * Self.slow)
                    SpringKeyframe(1, duration: 0.34 * Self.slow, spring: .bouncy)
                }
            }
            .accessibilityHidden(true)
    }

    // MARK: パス(共通の TripPass)
    // 段階58 レビュー:v111 §7 の「ビリッ」。券の いちばん 下の 半券(ひらく 9:00 ・ バーコード)が 切り取り線で 切れて 落ちる。
    // 同じ 券を 2枚 かさね、上の 1枚は 切り取り線より 上 だけ ・ 下の 1枚は 下 だけ 見せる(ぎざぎざの マスク)。
    // 下の 1枚だけ 回して 落とす(動きは rotation ・ offset ・ opacity だけ)。読み上げ ・ 飛ぶ 丸は 上の 1枚 だけに 置く。
    // # の 消印は 切り取り線に またがって 押す ので、ビリッで 半分が 半券と 一緒に 落ちる。

    private var pass: some View {
        ZStack(alignment: .top) {
            passCard(keepsTop: true)
                .mask { GateTearMask(y: tearY, keepsTop: true) }
            passCard(keepsTop: false)
                .mask { GateTearMask(y: tearY, keepsTop: false) }
                .rotationEffect(.degrees(tear == 0 ? 0 : (tear == 1 ? 5 : 30)), anchor: .topTrailing)
                .offset(x: tear == 2 ? -64 : 0, y: tear == 0 ? 0 : (tear == 1 ? 5 : 320))        // 出入りの 動き だけ(置く 位置では ない)
                .opacity(tear == 2 ? 0 : 1)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .overlay { scanSweep }
        .coordinateSpace(name: Self.passSpace)
    }

    /// 読み取りの 光:券の 上の 外から 下の 外へ なでる(券の 形で 切る ・ 端では 見えない)
    private var scanSweep: some View {
        GeometryReader { g in
            let band: CGFloat = 84
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.28), location: 0.42),
                                   .init(color: .white.opacity(0.78), location: 0.5), .init(color: .white.opacity(0.28), location: 0.58),
                                   .init(color: .white.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: band)
                .offset(y: -band + scan * (g.size.height + band))
        }
        .clipShape(RoundedRectangle(cornerRadius: TripPassRules.radius, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func passCard(keepsTop: Bool) -> some View {
        TripPass(size: .medium, code: TripV143Rules.destinationCode(tripName), name: tripName, status: dateText) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        Circle().strokeBorder(c, lineWidth: 3).frame(width: 50, height: 50)
                        if keepsTop && !seated { avatar(44).matchedGeometryEffect(id: "me", in: flight) }
                    }
                    .frame(width: 50, height: 50)
                    TripPassField(label: LTCopy.s58GatePassenger, value: myName, valueFont: LTFont.ui(17, weight: .semibold))
                    Spacer(minLength: 4)
                    TripPassField(label: LTCopy.s58GateSeat, value: seatName, alignment: .trailing, valueFont: LTFont.fixed(24, weight: .semibold))      // S116E:Wallet の パスと 同じ SF の 数字
                }
                // 半券の 切り取り線(ここで ビリッ)。# の 消印は この 線に またがる
                TripPassPerforation()
                    .padding(.vertical, 14)
                    .overlay { inkStamp.padding(.leading, 96) }
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.passSpace)).midY } action: { if keepsTop { tearY = $0 } }
                HStack(alignment: .bottom, spacing: 14) {
                    TripPassField(label: LTCopy.s58GateOpens, value: "9:00", valueFont: LTFont.fixed(24, weight: .semibold))
                    Spacer(minLength: 4)
                    gateBarcode
                }
            }
        }
        .accessibilityHidden(!keepsTop)
    }

    /// # の 消印(紙の インク ・ 紙に なじむ よう 乗算)
    private var inkStamp: some View {
        ZStack {
            Circle().strokeBorder(LTColor.paperInk, lineWidth: 2.6)
            Circle().strokeBorder(LTColor.paperInk, lineWidth: 1).padding(5.5)
            VStack(spacing: 0) {
                Text(verbatim: Brand.caps).font(LTFont.stamp(10)).tracking(1.6)
                Text(verbatim: "#").font(LTFont.fixed(34, weight: .black)).padding(.vertical, -4)
                Text(verbatim: dateText).font(LTFont.stamp(11)).tracking(1)
            }
        }
        .foregroundStyle(LTColor.paperInk)
        .frame(width: 84, height: 84)
        .opacity(0.8)
        .blendMode(.multiply)                                   // S117G:消印も まっすぐ(傾けない)
        .scaleEffect(stamp == 0 ? 1.8 : (stamp == 1 ? 0.92 : 1))
        .opacity(stamp == 0 ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 半券の バーコード(かざり)
    private var gateBarcode: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<22, id: \.self) { i in
                Rectangle().fill(LTColor.paperInk).frame(width: i % 3 == 0 ? 2.5 : 1.2, height: 30)
            }
        }
        .accessibilityHidden(true)
    }

    private func avatar(_ s: CGFloat) -> some View {
        LTAvatar(name: myName, image: myAvatar, size: s)
    }

    // MARK: 席

    private var seats: some View {
        VStack(spacing: 10) {
            Text(LTCopy.s58GateFront).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2)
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
                    Text(myName).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)
                } else if taken {
                    Circle().fill(PopColor.tripCycle[i % 4]).frame(width: 34, height: 34)
                    Text(Self.label(i)).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2)
                } else {
                    Text(Self.label(i)).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2)
                }
            }.padding(.horizontal, 2)
        }
        .frame(height: 74)
        .onGeometryChange(for: CGPoint.self) { p in
            let f = p.frame(in: .named(Self.rootSpace)); return CGPoint(x: f.midX, y: f.midY)
        } action: { if mine { seatPoint = $0 } }
        .padding(.leading, i % 4 == 2 ? 10 : 0).padding(.trailing, i % 4 == 1 ? 10 : 0)     // 通路
        .scaleEffect(mine && seatPop ? 0.86 : 1)
    }

    // MARK: ライム(自分の 席から 広がる)と WELCOME ABOARD

    /// 大きな 丸を 小さく 縮めて おき、広げる(小さな 丸を 何十倍に しない ので ふちが ぼけない)。中心は 測った 自分の 席
    private var floodLayer: some View {
        let d = 2 * hypot(max(rootSize.width, 1), max(rootSize.height, 1)) + 80
        let p = seatPoint ?? CGPoint(x: rootSize.width / 2, y: rootSize.height / 2)
        return Circle().fill(LTColor.lime)
            .frame(width: d, height: d)
            .scaleEffect(flood ? 1 : 0.02)
            .offset(x: p.x - rootSize.width / 2, y: p.y - rootSize.height / 2)
            .opacity(floodOn ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var welcomeView: some View {
        VStack(spacing: 6) {
            welcomeLine(1) {
                Text(verbatim: TripPassRules.label).font(LTFont.stamp(13)).tracking(2.6)
            }
            VStack(spacing: -6) {
                welcomeLine(2) { Text(verbatim: "Welcome").font(LTFont.fixed(64, weight: .bold)).tracking(-1) }      // S116E:細長い 大文字を やめ、Apple の 大きな 題(SF Bold)
                welcomeLine(3) { Text(verbatim: "aboard").font(LTFont.fixed(64, weight: .bold)).tracking(-1) }
            }
            welcomeLine(4) {
                HStack(spacing: 10) {
                    Text(tripName).font(LTFont.ui(20, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(dateText)・\(seatName)").font(LTFont.stamp(13)).tracking(1.6)
                        .padding(.horizontal, 10).frame(minHeight: 28)
                        .overlay(Capsule().strokeBorder(LTColor.limeInk, lineWidth: 1.5))
                }
            }
            .padding(.top, 6)
        }
        .foregroundStyle(LTColor.limeInk)
        .padding(.horizontal, 24)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(welcome == 0)
    }

    /// 1行ずつ 下から 上がる(行の 箱で 切る ので 字は 下から 生える)。動きを 減らす 時は 不透明度 だけ
    private func welcomeLine<V: View>(_ n: Int, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .offset(y: welcome >= n || reduceMotion ? 0 : 90)
            .padding(.vertical, 4)
            .clipped()
            .opacity(welcome >= n ? 1 : 0)
    }

    // MARK: 進行

    private func start() {
        if reduceMotion {
            passIn = true; tear = 2; stamp = 2; seated = true; seatsIn = true; passUp = true; flood = true
            task = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700)); if Task.isCancelled { return }
                LTHaptics.play(.success)
                withAnimation(LTMotion.reduced) { floodOn = true; welcome = 4 }
                try? await Task.sleep(for: .milliseconds(1100)); if !Task.isCancelled { finish() }
            }
            return
        }
        let k = Self.slow
        task = Task { @MainActor in
            func at(_ ms: Int, from: inout Int) async { try? await Task.sleep(for: .milliseconds(Int(Double(ms - from) * k))); from = ms }
            var now = 0
            Haptics.play(.soft)
            withAnimation(a(LTMotion.card)) { passIn = true }
            await at(BoardingGateRulesV58.scanMs, from: &now); if Task.isCancelled { return }
            Haptics.play(.notch)                                                                    // ピッ:# の 読み取り機が 光る
            beep += 1
            withAnimation(a(.timingCurve(0.45, 0, 0.25, 1, duration: 0.5))) { scan = 1 }            // 光が 券を なでる
            await at(BoardingGateRulesV58.stampMs, from: &now); if Task.isCancelled { return }
            Haptics.play(.thud)                                                                     // ドン:# の 消印
            withAnimation(a(.timingCurve(0.5, 0, 0.9, 0.6, duration: 0.14))) { stamp = 1; press = true }
            await at(BoardingGateRulesV58.stampMs + 140, from: &now); if Task.isCancelled { return }
            withAnimation(a(LTMotion.tap)) { stamp = 2; press = false }
            await at(BoardingGateRulesV58.tearMs, from: &now); if Task.isCancelled { return }
            LTHaptics.play(.tear)                                                                   // ビリッ:半券が 切り取り線で さける
            withAnimation(a(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.12))) { tear = 1 }
            await at(BoardingGateRulesV58.tearMs + 120, from: &now); if Task.isCancelled { return }
            withAnimation(a(.timingCurve(0.5, 0, 0.75, 0, duration: 0.48))) { tear = 2 }             // 落ちる
            withAnimation(a(LTMotion.sheet)) { passUp = true }
            withAnimation(a(LTMotion.card)) { seatsIn = true }
            await at(BoardingGateRulesV58.flyMs, from: &now); if Task.isCancelled { return }
            Haptics.play(.stretch)
            withAnimation(a(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.52))) { seated = true }       // 券 → 席へ 飛ぶ
            await at(BoardingGateRulesV58.flyMs + 480, from: &now); if Task.isCancelled { return }
            seatPop = true
            withAnimation(a(LTMotion.tap)) { seatPop = false }
            Haptics.play(.land)
            await at(BoardingGateRulesV58.floodMs, from: &now); if Task.isCancelled { return }
            floodOn = true
            withAnimation(a(.timingCurve(0.65, 0, 0.35, 1, duration: 0.55))) { flood = true }         // 席から ライムが 広がる
            for n in 1...4 {
                await at(BoardingGateRulesV58.floodMs + 260 + n * 60, from: &now); if Task.isCancelled { return }
                if n == 2 { LTHaptics.play(.success) }
                withAnimation(a(.timingCurve(0.16, 1, 0.3, 1, duration: 0.55))) { welcome = n }
            }
            await at(BoardingGateRulesV58.totalMs, from: &now); if Task.isCancelled { return }
            finish()
        }
    }

    private func skip() { task?.cancel(); finish() }
    private func finish() { guard !finished else { return }; finished = true; onDone() }
}

/// 読み取り機の 光の 輪(keyframeAnimator の 値)
private struct ReaderRing {
    var scale: CGFloat = 1
    var opacity: Double = 0
}

/// 段階58:ゲートの 決まり(テストで 見る)
enum BoardingGateRulesV58 {
    /// 席の 数(4つずつ ・ 8 以上)
    static func seatCount(memberLimit: Int, seatIndex: Int) -> Int { max(8, ((max(memberLimit, seatIndex + 1) + 3) / 4) * 4) }
    /// 画面を ゆらさない(モック だけの 物)
    static let shakesScreen = false
    /// v111 §7 の 順番:パス → # の 読み取り → # の 消印 → ビリッ(半券が 切れて 落ちる)→ 席へ 飛ぶ → 席から ライム → WELCOME ABOARD
    static let tearsStub = true
    static let scanMs = 280
    static let stampMs = 620
    static let tearMs = 860
    static let flyMs = 1300
    static let floodMs = 1900
    /// 終わり(3 秒 以内 ・ どこを タップしても スキップ)
    static let totalMs = 3000
    static let tapAnywhereSkips = true
}

/// 段階58 レビュー:券を 切り取り線で 上 / 下に 分ける マスク(線の 所は ぎざぎざ ・ 上と 下で かみ合う)。
/// 影が 切れない ように 左右 ・ 外側は 大きめに 出す。`y` が まだ ない 時は 上 = 全部 ・ 下 = なし
struct GateTearMask: Shape {
    var y: CGFloat?
    var keepsTop: Bool
    var tooth: CGFloat = 3
    var pitch: CGFloat = 7

    func path(in r: CGRect) -> Path {
        let out: CGFloat = 80
        guard let y else { return keepsTop ? Path(r.insetBy(dx: -out, dy: -out)) : Path() }
        let left = r.minX - out, right = r.maxX + out
        return Path { p in
            p.move(to: CGPoint(x: left, y: keepsTop ? r.minY - out : r.maxY + out))
            p.addLine(to: CGPoint(x: right, y: keepsTop ? r.minY - out : r.maxY + out))
            p.addLine(to: CGPoint(x: right, y: y))
            var x = right, up = true
            while x > left {
                x = max(left, x - pitch / 2)
                p.addLine(to: CGPoint(x: x, y: y + (up ? -tooth : tooth)))
                up.toggle()
            }
            p.addLine(to: CGPoint(x: left, y: y))
            p.closeSubpath()
        }
    }
}
