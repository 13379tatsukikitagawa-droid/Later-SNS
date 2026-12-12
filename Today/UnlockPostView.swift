import SwiftUI
import UIKit

/// v34「現像の瞬間」(翌日、撮ったあとにきのうの1枚がひらく)。見本:later_v34.html の「現像(チェキ)」「現像(レアフィルム)」。
/// テーマは暗室:赤いセーフライトの部屋でチェキが排出口から出てきて、ふって(こすって)現像する。
/// 色が出るほど部屋の光も赤→あたたかい色へ。解禁の決まり・投稿する/しないの処理は今のまま
/// (Outcome・onDecide・onFinished の呼び方は変えない)。変えるのは画面・アニメーション・バイブだけ。
/// 閉じる・戻る操作は置かない(選ばないと進めない。アプリを閉じるのは自由)。
/// 段階60:色 ・ 字 ・ ボタン ・ 動きを トークンと 共通の 部品(PrimaryButton ・ LTMotion)に。小さな 英語の ラベルは 日本語(LTCopy)、ボタンは ひらいた 画面と 同じ「のせる」「自分だけ」
struct UnlockPostView: View {
    enum Outcome { case posted, skipped }

    /// 昨日の自分の1枚(9:00以降にしか、この画面は出ない)
    let image: UIImage?
    let capturedAt: Date
    /// 共有先(MEを除くグループ)
    let groups: [ProfileShareGroup]
    /// 昨日ぜんぶで何こま(「YESTERDAY · 1 / 3」の表示だけ。決めるのは今まで通りまとめて)
    let totalCount: Int
    /// タグの1つめ(右上のステッカー)
    let tag: String?
    /// falseなら現像のアニメーションをせず、ひらいたところから始める
    let playsUnlock: Bool
    let haptics: ExposureHaptics
    /// 選んだ瞬間に呼ぶ(データの処理)
    let onDecide: (Outcome) -> Void
    /// 結果を見せ終えた。Homeへもどす
    let onFinished: (Outcome) -> Void
    private let frozenProgress: Double?

    init(
        image: UIImage?,
        capturedAt: Date,
        groups: [ProfileShareGroup],
        totalCount: Int = 1,
        tag: String? = nil,
        playsUnlock: Bool,
        haptics: ExposureHaptics,
        onDecide: @escaping (Outcome) -> Void,
        onFinished: @escaping (Outcome) -> Void,
        frozenProgress: Double? = nil
    ) {
        self.image = image
        self.capturedAt = capturedAt
        self.groups = groups
        self.totalCount = totalCount
        self.tag = tag
        self.playsUnlock = playsUnlock
        self.haptics = haptics
        self.onDecide = onDecide
        self.onFinished = onFinished
        self.frozenProgress = frozenProgress
        let initial: Phase = frozenProgress != nil ? .developing : (playsUnlock ? .intro : .opened)
        _phase = State(initialValue: initial)
        _developProgress = State(initialValue: frozenProgress ?? (initial == .opened ? 1 : 0))
        _clockLit = State(initialValue: initial == .opened)
        _stickerShown = State(initialValue: initial == .opened)
        _rareStampShown = State(initialValue: initial == .opened && Self.rareFilm(for: capturedAt))
        _buttonsShown = State(initialValue: initial == .opened)
    }

    private enum Phase { case intro, developing, opened }

    private enum Layout {
        static let print = DevelopSheet.Layout.print
        static let window = DevelopSheet.Layout.window
        static let windowOrigin = DevelopSheet.Layout.windowOrigin
        static let slotWidth: CGFloat = 196
    }

    /// 実機で調整する前提の初期値
    private enum Timing {
        static let slotAt: TimeInterval = 0.25
        static let ejectStart: TimeInterval = 0.6
        static let ejectEnd: TimeInterval = 2.0
        static let developDuration: TimeInterval = 6.4
        static let reducedDevelopDuration: TimeInterval = 1.5
        /// 向きが変わるたびに足す加速(レート倍率)。すぐ減衰する(時定数)
        static let shakeBoost: Double = 2.6
        static let shakeDecay: TimeInterval = 0.09
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isButtonFocused: Bool

    @State private var phase: Phase
    @State private var start = Date()
    @State private var developProgress: Double
    @State private var virtualElapsed: Double = 0
    @State private var rateBoost: Double = 0
    @State private var dragX: CGFloat = 0
    @State private var lastDragX: CGFloat = 0
    @State private var dragDirection: Int = 0
    @State private var hasShaken = false
    @State private var clockLit: Bool
    @State private var stickerShown: Bool
    @State private var rareStampShown: Bool
    @State private var buttonsShown: Bool
    @State private var wobbleTrigger = 0
    @State private var shineProgress: CGFloat = -1
    @State private var scheduled: [DispatchWorkItem] = []
    @State private var developTask: Task<Void, Never>?

    private var developDuration: TimeInterval { reduceMotion ? Timing.reducedDevelopDuration : Timing.developDuration }
    private var isOpen: Bool { phase == .opened }

    /// 7回に1回くらい(写真の撮影時刻から決める。同じ1枚はいつも同じ結果)
    private var isRareFilm: Bool { Self.rareFilm(for: capturedAt) }

    private static func rareFilm(for date: Date) -> Bool {
        let seed = Int(date.timeIntervalSince1970.rounded())
        return ((seed &* 2_654_435_761) & 0x7FFF_FFFF) % 7 == 0
    }

    private var headline: String {
        guard isOpen else { return "Developing" }
        return isRareFilm ? "Rare film" : "Opened"
    }

    /// 段階60:地(部屋)だけ 画面の 端まで。中身は セーフエリアの 中(前は 外から 0 が 来て 見出しが 時計の 下に もぐった)
    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 8)
            cheki
            Spacer(minLength: 8)
            bottomArea
                .padding(.horizontal, 26)
                .padding(.bottom, 14)
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { room.ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .onAppear(perform: begin)
        .onDisappear {
            scheduled.forEach { $0.cancel() }
            developTask?.cancel()
        }
    }

    // MARK: - 暗室の 部屋(赤いセーフライト → あたたかい色)

    private var room: some View {
        ZStack {
            LTColor.bg
            RadialGradient(      // 赤い セーフライト(黒の 上の うすい 赤)
                colors: [LTColor.danger.opacity(0.3 * (0.5 * (1 - developProgress) + 0.07)), .clear],
                center: UnitPoint(x: 0.5, y: 0.4), startRadius: 10, endRadius: 420
            )
            RadialGradient(      // 色が 出るほど あたたかい 光
                colors: [LTColor.stamp.opacity(0.48 * 0.4 * developProgress), .clear],
                center: UnitPoint(x: 0.5, y: 0.44), startRadius: 10, endRadius: 440
            )
            GrainView(seed: 11).opacity(0.045).blendMode(.overlay)
        }
        .allowsHitTesting(false)
    }

    // MARK: - 上(きのう・1/3・見出し・区切り線)

    private var header: some View {
        VStack(spacing: 8) {
            Text(verbatim: LTCopy.s60UnlockCount(n: "\(max(1, totalCount))"))
                .font(LTFont.label(12))
                .foregroundStyle(isOpen ? LTColor.ink : LTColor.ink2)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            Text(verbatim: headline)
                .font(Darkroom.title(headline, size: 32))
                .foregroundStyle(LTColor.ink)
                .id(headline)
                .transition(.opacity)
            Rectangle().fill(LTColor.hairline2).frame(height: 1)
                .padding(.horizontal, 26)
                .padding(.top, 8)
        }
        .animation(.easeOut(duration: 0.3), value: headline)
        .accessibilityElement(children: .combine)
    }

    // MARK: - チェキ(排出口・本体)

    @ViewBuilder
    private var cheki: some View {
        if phase == .intro, !reduceMotion {
            PausableTimeline(minimumInterval: nil, stopsForReduceMotion: false) { context in
                let elapsed = context.date.timeIntervalSince(start)
                chekiBody(travel: Self.ejectTravel(elapsed), slotProgress: Self.smooth(min(1, max(0, (elapsed - Timing.slotAt) / 0.25))))
            }
        } else {
            chekiBody(travel: 1, slotProgress: 1)
        }
    }

    private func chekiBody(travel: Double, slotProgress: Double) -> some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(LTColor.bg)
                .frame(width: Layout.slotWidth * (0.14 + 0.86 * slotProgress), height: 9)
                .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.8), radius: 6, y: 3)
                .opacity(slotProgress)

            chekiCard
                .padding(.top, 16)
                .mask(alignment: .top) {
                    Rectangle().frame(height: max(2, (Layout.print.height + 60) * travel))
                }
                .offset(y: -26 * (1 - travel))
                .opacity(travel > 0.02 ? 1 : 0)
        }
    }

    private var chekiCard: some View {
        let paper = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let tiltX = min(70, max(-70, dragX))
        return ZStack(alignment: .topLeading) {
            paper.fill(LinearGradient(colors: [LTColor.chekiFrame, LTColor.paper], startPoint: .top, endPoint: .bottom))

            photoWindow
                .frame(width: Layout.window.width, height: Layout.window.height)
                .clipped()
                .offset(x: Layout.windowOrigin.x, y: Layout.windowOrigin.y)

            if stickerShown, let tag {
                let c = Darkroom.stickerColors(tag)
                Text(verbatim: "#\(tag)")
                    .font(LTFont.ui(15, weight: .black))
                    .foregroundStyle(c.1)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 12).fill(c.0))
                    .rotationEffect(.degrees(8))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 10).padding(.top, 10)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.2, anchor: .topTrailing).combined(with: .opacity))
            }

            if rareStampShown {
                rareStamp
                    .padding(.leading, 18)
                    .padding(.top, Layout.windowOrigin.y + Layout.window.height - 28)
                    .transition(reduceMotion ? .opacity : .scale(scale: 2.2).combined(with: .opacity))
            }

            caption
                .padding(.horizontal, 17)
                .padding(.bottom, 13)
                .frame(width: Layout.print.width, height: Layout.print.height, alignment: .bottom)
        }
        .frame(width: Layout.print.width, height: Layout.print.height)
        .clipShape(paper)
        .shadow(color: .black.opacity(0.65), radius: 22, y: 22)
        .shadow(color: LTColor.stamp.opacity(0.12 * developProgress), radius: 28)
        .rotation3DEffect(.degrees(reduceMotion ? 0 : Double(tiltX) * 0.1), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .rotationEffect(.degrees(-2.2 + (reduceMotion ? 0 : Double(tiltX) * 0.02)))
        .keyframeAnimator(initialValue: 0.0, trigger: wobbleTrigger) { content, angle in
            content.rotationEffect(.degrees(angle))
        } keyframes: { _ in
            KeyframeTrack { CubicKeyframe(reduceMotion ? 0 : 5, duration: 0.12); SpringKeyframe(0, duration: 0.34) }
        }
        .animation(.easeOut(duration: 0.18), value: dragX)
        .contentShape(paper)
        .gesture(shakeGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAdjustableAction { direction in
            guard phase == .developing, direction == .increment else { return }
            bumpShake()
        }
    }

    // MARK: - 写真(ミルク色の膜・ぼかし・彩度・青緑・あたたかい色)

    private var photoWindow: some View {
        let look = DevelopLook.values(progress: developProgress)
        return ZStack {
            LTColor.milkTop
            Color.clear.overlay {
                Group {
                    if let image {
                        ZStack {
                            Image(uiImage: image).resizable().scaledToFill()
                            Image(uiImage: image).resizable().scaledToFill()
                                .opacity(max(0, look.brightness - 1)).blendMode(.plusLighter)
                        }
                        .compositingGroup()
                    } else {
                        LTColor.milkBottom
                    }
                }
                .saturation(look.saturation)
                .contrast(0.9)
                .blur(radius: look.blur)
                .scaleEffect(1.06)
            }
            .clipped()
            DevelopLook.teal.blendMode(.multiply).opacity(look.tealTint)
            LinearGradient(stops: [      // ミルク色の 膜(現像中の 膜の 色)
                .init(color: LTColor.milkTop, location: 0),
                .init(color: LTColor.veil, location: 0.6),
                .init(color: LTColor.milkTop, location: 1),
            ], startPoint: UnitPoint(x: 0.37, y: 0), endPoint: UnitPoint(x: 0.63, y: 1))
            .opacity(look.film)
            if isRareFilm { lightLeak }
            if !reduceMotion { shineSweep }
        }
        .clipped()
    }

    /// レアフィルム:45%をすぎたら、左からオレンジ・右下からピンクの光もれ
    private var lightLeak: some View {
        let leak = max(0, min(1, (developProgress - 0.45) / 0.55))
        return ZStack {
            LinearGradient(colors: [LTColor.stamp.opacity(0.55 * leak), .clear], startPoint: .leading, endPoint: .trailing)
                .blendMode(.screen)
            RadialGradient(colors: [LTColor.tagPink.opacity(0.5 * leak), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 220)
                .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }

    /// つや:100%になった瞬間、光のすじが一度だけ横切る
    private var shineSweep: some View {
        GeometryReader { proxy in
            LinearGradient(stops: [
                .init(color: .white.opacity(0), location: 0.3),
                .init(color: .white.opacity(0.55), location: 0.5),
                .init(color: .white.opacity(0), location: 0.7),
            ], startPoint: .top, endPoint: .bottom)
            .frame(width: proxy.size.width * 0.55)
            .rotationEffect(.degrees(18))
            .offset(x: shineProgress * proxy.size.width * 1.3)
        }
        .allowsHitTesting(false)
    }

    private var rareStamp: some View {
        Text(verbatim: "RARE")
            .font(LTFont.fixed(13, weight: .black, design: .monospaced))
            .tracking(2)
            .foregroundStyle(LTColor.danger)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(LTColor.danger, lineWidth: 2))
            .rotationEffect(.degrees(-14))
            .opacity(0.92)
    }

    /// チェキの白い部分:日付スタンプ・7セグふうの時刻(ひらく前は 88:88)
    private var caption: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(verbatim: Self.filmDate(capturedAt))
                .font(LTFont.stamp(12))
                .foregroundStyle(LTColor.paperLabel)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(verbatim: clockLit ? Darkroom.time(capturedAt) : "88:88")
                .font(LTFont.fixed(22, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(clockLit ? LTColor.stamp : LTColor.paperLabel)
                .opacity(clockLit ? 1 : 0.5)
                .shadow(color: clockLit ? LTColor.stampGlow : .clear, radius: 4)
                .scaleEffect(clockLit ? 1 : 0.94)
        }
    }

    // MARK: - 下(進み線 / ボタン)

    @ViewBuilder
    private var bottomArea: some View {
        if isOpen {
            buttons
                .opacity(buttonsShown ? 1 : 0)
                .offset(y: buttonsShown ? 0 : 20)
        } else {
            progressRow
        }
    }

    private var progressRow: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: hasShaken ? LTCopy.s60UnlockKeepShaking : LTCopy.s60UnlockShake)
                    .font(LTFont.ui(12, weight: .bold))
                    .foregroundStyle(LTColor.ink2)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                (Text(verbatim: "\(Int((developProgress * 100).rounded()))").font(LTFont.face(.serifItalic, 21))
                 + Text(verbatim: "%").font(LTFont.face(.serifItalic, 15)).foregroundColor(LTColor.ink2))
                    .foregroundStyle(LTColor.ink)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(LTColor.hairline2).frame(height: 2)
                    Capsule()
                        .fill(LinearGradient(colors: [LTColor.danger, LTColor.stamp, LTColor.paper], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(2, proxy.size.width * developProgress), height: 2)
                }
            }
            .frame(height: 2)
        }
        .accessibilityHidden(true)
    }

    /// ライムは「のせる」1つ ・ 2番目は 灰(ひらいた 画面 ReleaseRevealV89View と 同じ 言葉)。振動は action の 中(haptics)で 1回
    private var buttons: some View {
        VStack(spacing: 10) {
            PrimaryButton(title: LTCopy.s60UnlockPost, kind: .lime, haptic: nil, action: post)
                .accessibilityFocused($isButtonFocused)
                .accessibilityLabel(Text("darkroom.post.a11y"))
            PrimaryButton(title: LTCopy.s60UnlockKeep, kind: .gray, haptic: nil, action: keepPrivate)
                .accessibilityLabel(Text("darkroom.keep.a11y"))
        }
    }

    // MARK: - ふる / こする(DragGestureの横方向の向きが変わった回数で加速)

    private var shakeGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard phase == .developing, developProgress < 1 else { return }
                let dx = value.translation.width
                dragX = dx
                let delta = dx - lastDragX
                if abs(delta) > 1.2 {
                    let dir = delta > 0 ? 1 : -1
                    if dragDirection != 0, dir != dragDirection { bumpShake() }
                    dragDirection = dir
                }
                lastDragX = dx
            }
            .onEnded { _ in
                dragDirection = 0
                lastDragX = 0
                withAnimation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion)) { dragX = 0 }
            }
    }

    private func bumpShake() {
        rateBoost = min(6, rateBoost + Timing.shakeBoost)
        hasShaken = true
        Haptics.play(.tick, gap: 0.04)
    }

    // MARK: - 動き

    private func begin() {
        start = Date()
        switch phase {
        case .intro:
            Haptics.play(.soft)
            UIAccessibility.post(notification: .announcement, argument: String(localized: "きのうの1枚を、ひらいています"))
            if reduceMotion {
                phase = .developing
                developTask = Task { await runDevelopLoop() }
            } else {
                after(Timing.ejectStart) { Haptics.play(.rattle) }
                after(Timing.ejectEnd) {
                    Haptics.play(.land)
                    phase = .developing
                    developTask = Task { await runDevelopLoop() }
                }
            }
        case .developing:
            break // frozenProgress(見た目の確認用)はそのまま静止
        case .opened:
            isButtonFocused = true
        }
    }

    /// 0 → 1。ふる/こすると(向きが変わるたびに)レートが一時的に上がる
    private func runDevelopLoop() async {
        var last = Date()
        var lastTen = Int(developProgress * 10)
        while !Task.isCancelled {
            let now = Date()
            let dt = min(0.05, now.timeIntervalSince(last))
            last = now
            let rate = 1 + rateBoost
            virtualElapsed += dt * rate
            rateBoost *= exp(-dt / Timing.shakeDecay)
            developProgress = min(1, virtualElapsed / developDuration)
            let ten = Int(developProgress * 10)
            if ten != lastTen, ten > 0 {
                lastTen = ten
                haptics.playTransient(intensity: 0.12, sharpness: 0.25)
            }
            if developProgress >= 1 { break }
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard !Task.isCancelled, phase == .developing else { return }
        openFinishedSequence()
    }

    /// 100%:つや → ぽよん → 見出し「Opened」/「Rare film」→ 時刻 → ステッカー(・RARE)→ ボタン
    private func openFinishedSequence() {
        phase = .opened
        developProgress = 1
        if !reduceMotion {
            wobbleTrigger += 1
            withAnimation(.easeInOut(duration: 0.7)) { shineProgress = 1 }
        }
        Haptics.play(.heart)
        after(0.14) { Haptics.play(.success) }
        UIAccessibility.post(notification: .announcement, argument: isRareFilm ? String(localized: "レアフィルムです。ひらきました") : String(localized: "昨日の1枚が、ひらきました"))
        after(0.35) {
            withAnimation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion)) { clockLit = true }
            Haptics.play(.click)
        }
        after(0.5) {
            withAnimation(LTMotion.motion(LTMotion.springSpec, reduceMotion: reduceMotion)) { stickerShown = true }
            Haptics.play(.pop)
            if isRareFilm {
                withAnimation(LTMotion.motion(LTMotion.springSpec, reduceMotion: reduceMotion)) { rareStampShown = true }
                Haptics.play(.thud)
            }
        }
        after(1.0) {
            withAnimation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion)) { buttonsShown = true }
            isButtonFocused = true
        }
    }

    private func after(_ delay: TimeInterval, _ work: @escaping () -> Void) {
        let item = DispatchWorkItem(block: work)
        scheduled.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func post() {
        guard isOpen else { return }
        haptics.playTransient(intensity: 1.0, sharpness: 0.7)
        onDecide(.posted)
        finish(.posted)
    }

    private func keepPrivate() {
        guard isOpen else { return }
        haptics.playTransient(intensity: 0.3, sharpness: 0.35)
        onDecide(.skipped)
        finish(.skipped)
    }

    private func finish(_ outcome: Outcome) {
        withAnimation(.easeOut(duration: 0.25)) { buttonsShown = false }
        after(0.4) { onFinished(outcome) }
    }

    // MARK: - 進み(排出口から出てくる動き)

    private static func ejectTravel(_ elapsed: TimeInterval) -> Double {
        guard elapsed > Timing.ejectStart else { return 0 }
        let total = Timing.ejectEnd - Timing.ejectStart
        let u = min(1, (elapsed - Timing.ejectStart) / total)
        if u < 0.5 { return 0.58 * smooth(u / 0.5) }
        if u < 0.64 { return 0.58 }
        return 0.58 + 0.42 * smooth((u - 0.64) / 0.36)
    }

    private static func smooth(_ t: Double) -> Double {
        let c = min(1, max(0, t))
        return c * c * (3 - 2 * c)
    }

    // MARK: - 表記・読み上げ

    private var accessibilityText: String {
        if isOpen { return isRareFilm ? String(localized: "レアフィルム。ひらきました") : String(localized: "昨日の1枚、ひらきました") }
        return String(localized: "ひらいています、\(Int((developProgress * 100).rounded()))パーセント。指でふると早まります")
    }

    private static func filmDate(_ date: Date) -> String {
        ProfileShot.filmStamp(for: date)
    }
}

// MARK: - きのうの 1枚を ひらいた あとの 結果

/// 結果の 名前(ReleaseRevealV89View ・ TodayView ・ LattagLab が 使う)。
/// 段階60:前の 現像画面(モザイク → 本物 ・ YesterdayRevealView の 画面)は 呼ぶ 所が 無かったので 消して、結果の 名前だけ のこした
enum YesterdayRevealView {
    enum Outcome { case posted, skipped, later, deleted }
}
