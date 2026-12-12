import SwiftUI

// S114:はじめての 設定の 段ごとの 物(OnboardingS114Roll.swift の 流れの 中に 置く)。
// 名前 = レンズの アイコン + 大きな 名前(1字ずつ 落ちる)・ ID = 大きな @ID + 消印の はんこ ・ タグ = シールを はがして プリントに 貼る
// 通知 = ロック画面の 見本(時計が 9:00 に まわり 通知が 落ちる)・ はじめる = # の シャッターを ながおし(ライムが 下から たまる)。

// MARK: - 名前:レンズの アイコン

/// 名前の 段の アイコン(# の レンズの 丸)。写真が 入ると 白い 膜が うすく なって 現像される(不透明度 だけ)
struct OBLensAvatarS114: View {
    var initial: String
    var colors: (Color, Color)
    var image: UIImage?
    var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var milk = 0.0

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [colors.0, colors.1], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
                    .id(ObjectIdentifier(image)).transition(.opacity)
            } else {
                Text(initial).font(LTFont.fixed(size * 0.42, weight: .black)).foregroundStyle(.white)
                    .contentTransition(.opacity)
            }
            // 現像の 膜(写真が 入った 時に 1 → 0)
            Image(uiImage: OBFilmPanel.milkWindow).resizable().clipShape(Circle()).opacity(milk).allowsHitTesting(false)
            // レンズの つや(動かない 1枚)
            Circle().fill(RadialGradient(colors: [.white.opacity(0.28), .clear], center: UnitPoint(x: 0.3, y: 0.25), startRadius: 0, endRadius: size * 0.42))
                .allowsHitTesting(false)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(LTColor.lime, lineWidth: max(2.5, size * 0.035)))
        .overlay(Circle().strokeBorder(.black, lineWidth: 2).padding(max(2.5, size * 0.035)))
        .overlay(alignment: .bottomTrailing) { badge }
        .onChange(of: image.map(ObjectIdentifier.init)) { _, id in
            guard id != nil else { return }
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { milk = 1 }
            withAnimation(.timingCurve(0.3, 0.1, 0.3, 1, duration: reduceMotion ? 0.3 : 1.4)) { milk = 0 }
        }
    }

    /// 右下の 丸:まだ = ライムの ＋ ・ ある = 白の カメラ
    private var badge: some View {
        let filled = image != nil
        let d = max(28, size * 0.27)
        return ZStack {
            Circle().fill(filled ? Color.white : LTColor.lime)
            Image(systemName: filled ? "camera.fill" : "plus")
                .font(LTFont.fixed(d * 0.42, weight: .black)).foregroundStyle(LTColor.paperInk)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: d, height: d)
        .overlay(Circle().strokeBorder(.black, lineWidth: 2.5))
        .accessibilityHidden(true)
    }
}

// MARK: - 名前:1字ずつ 落ちる 大きな 名前

/// 打った 名前を 大きく(名前は 明朝 ・ 1字ずつ 上から 落ちて 止まる)。空の 時は 英語の 1語
struct OBKineticNameS114: View {
    var name: String
    var maxSize: CGFloat
    var width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 字の 幅(全角 = 1 ・ 半角 = 0.6)から 1行に 入る 大きさ
    static func size(for name: String, width: CGFloat, maxSize: CGFloat) -> CGFloat {
        let units = name.reduce(0.0) { $0 + ($1.isASCII ? 0.62 : 1.0) }
        guard units > 0 else { return maxSize }
        return max(28, min(maxSize, width / CGFloat(units) * 0.96))
    }

    var body: some View {
        let chars = Array(name)
        let size = Self.size(for: name, width: width, maxSize: maxSize)
        ZStack {
            if chars.isEmpty {
                Text(verbatim: "Name").font(Typo.title(maxSize, italic: true)).foregroundStyle(LTColor.ink3)   // 飾りの字(打つ 前の 見本)
                    .transition(.opacity)
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(chars.enumerated()), id: \.offset) { i, c in
                        Text(String(c)).font(LGFont.mincho(size)).foregroundStyle(.white)
                            .rotationEffect(.degrees(reduceMotion ? 0 : (i % 2 == 0 ? -2 : 2.5)))
                            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .modifier(active: OBDropS114(p: 0), identity: OBDropS114(p: 1)), removal: .opacity))
                    }
                }
                .fixedSize()
            }
        }
        .frame(width: width, height: maxSize * 1.2)
        .animation(reduceMotion ? nil : .timingCurve(0.2, 1.5, 0.4, 1, duration: 0.38), value: chars.count)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: size)
        .accessibilityHidden(true)            // 読み上げは 入力欄
    }
}

/// 上から 落ちて 止まる(位置 ・ 大きさ ・ 角度 ・ 不透明度)
struct OBDropS114: ViewModifier {
    var p: CGFloat
    func body(content: Content) -> some View {
        content.offset(y: -42 * (1 - p)).scaleEffect(1 + 0.7 * (1 - p)).rotationEffect(.degrees(-14 * (1 - p))).opacity(Double(p))
    }
}

// MARK: - ID:大きな @ID と 消印の はんこ

/// 大きな @ID(打つ と その まま 大きく 出る)。とれた 時に「@」の 右に 消印の はんこが 押される(stamp が ふえた 時に 1回)。
/// はんこは @ID の 字に かからない 行に 置く(重ねない)
struct OBHandlePosterS114: View {
    var handle: String
    var stamp: Int
    var compact: Bool

    var body: some View {
        let h = handle.isEmpty ? "your_id" : handle
        // キーボードが 出て いる 間は 小さく(字の 大きさは 変えず 大きさ だけ ・ 入れかえの 二重うつりを 出さない)
        let k: CGFloat = compact ? 0.72 : 1
        VStack(spacing: 4 * k) {
            ZStack {
                Text(verbatim: "@").font(Typo.title(76, italic: true)).foregroundStyle(LTColor.ink2).scaleEffect(k)
                OBPostmarkS114(size: 100)
                    .modifier(OBStampInS114(trigger: stamp))
                    .scaleEffect(k)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, compact ? 30 : 6)
            }
            .frame(height: 100 * k)
            Text(verbatim: h).font(LTFont.fixed(54, weight: .black)).tracking(-0.03 * 54)
                .foregroundStyle(handle.isEmpty ? LTColor.ink3 : .white)   // 飾りの字(打つ 前の 見本)
                .lineLimit(1).minimumScaleFactor(0.35)
                .scaleEffect(k)
                .frame(height: 66 * k)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// 消印(はんこ)。日付の スタンプなので 色は スタンプの オレンジ。字は SF ・ まんなかの 9:00 は 大きな 数字(セリフ)
struct OBPostmarkS114: View {
    var size: CGFloat
    var body: some View {
        let ink = LTColor.stamp
        ZStack {
            Circle().strokeBorder(ink, lineWidth: size * 0.035)
            Circle().strokeBorder(ink, lineWidth: size * 0.018).padding(size * 0.09)
            VStack(spacing: size * 0.01) {
                Text(verbatim: "LATTAG").font(LTFont.fixed(size * 0.1, weight: .heavy)).tracking(size * 0.02)
                Text(verbatim: "9:00").font(Typo.title(size * 0.3))
                Text(OpeningStyle.shortDate(Date(), apostrophe: true)).font(LTFont.fixed(size * 0.085, weight: .heavy)).monospacedDigit()
            }
            .foregroundStyle(ink)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(-12))
        .opacity(0.92)
    }
}

/// はんこの 決まり:上から 大きく 来て 押す → 少し 沈んで もどる。押した 瞬間に land(呼ぶ 側)
enum OBStampRulesS114 {
    static let wait = 0.16, slam = 0.14, settle = 0.18
    /// 押した 瞬間
    static var impact: Double { wait + slam }
    /// はんこを 見せてから つぎの 段へ
    static let advanceAfter = 0.7
    static let fromScale: CGFloat = 2.6
    static let fromAngle = -26.0
}

struct OBStampKeyS114: Equatable {
    var scale: CGFloat = 1
    var angle: Double = 0
    var alpha: Double = 0
}

/// trigger が 0 の 間は 見えない。ふえた 時に 1回 押す(視差効果を減らす では 不透明度 だけ)
struct OBStampInS114: ViewModifier {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: OBStampKeyS114(alpha: trigger > 0 ? 1 : 0), trigger: trigger) { v, k in
            v.scaleEffect(reduceMotion ? 1 : k.scale)
                .rotationEffect(.degrees(reduceMotion ? 0 : k.angle))
                .opacity(k.alpha)
        } keyframes: { _ in
            let R = OBStampRulesS114.self
            KeyframeTrack(\.scale) {
                LinearKeyframe(R.fromScale, duration: 0.001)
                LinearKeyframe(R.fromScale, duration: R.wait)
                CubicKeyframe(0.9, duration: R.slam)
                CubicKeyframe(1, duration: R.settle)
            }
            KeyframeTrack(\.angle) {
                LinearKeyframe(R.fromAngle, duration: 0.001)
                LinearKeyframe(R.fromAngle, duration: R.wait)
                CubicKeyframe(0, duration: R.slam)
            }
            KeyframeTrack(\.alpha) {
                LinearKeyframe(0, duration: 0.001)
                LinearKeyframe(0, duration: R.wait)
                LinearKeyframe(1, duration: R.slam * 0.5)
            }
        }
    }
}

// MARK: - プリント(タグの 段 ・ 最後の 演出)

/// 自分の プリント(写真 ・ 名前 ・ @ID ・ 貼った シール)。タグの 段では シールの 席(点線)を 見せる
struct OBPrintS114: View {
    struct Model {
        var initial: String
        var colors: (Color, Color)
        var photo: UIImage?
        var name: String
        var handle: String
        var tags: [String]
    }
    var model: Model
    /// シールの 席(点線)を 見せる
    var slots = false
    /// 現像の 膜(1 = まっ白 ・ 0 = 現像ずみ)
    var milk: Double = 0

    static let size = CGSize(width: 200, height: 248)
    /// シールの 席(プリントの 中の 位置 ・ 角度)
    static let seats: [(x: CGFloat, y: CGFloat, rot: Double)] = [(46, 30, -9), (160, 118, 8), (58, 176, 5)]
    static let stickerColors: [(bg: Color, fg: Color)] = [(PopColor.pink, LTColor.paperInk), (PopColor.sky, LTColor.paperInk), (PopColor.sun, LTColor.paperInk)]

    var body: some View {
        let W = Self.size.width, H = Self.size.height, pad: CGFloat = 12, photo = W - pad * 2
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(LTColor.chekiFrame)
                .shadow(color: .black.opacity(0.85), radius: 26, y: 24)
            ZStack {
                LinearGradient(colors: [model.colors.0, model.colors.1], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
                if let p = model.photo {
                    Image(uiImage: p).resizable().scaledToFill().frame(width: photo, height: photo).id(ObjectIdentifier(p)).transition(.opacity)
                } else {
                    Text(model.initial).font(LTFont.fixed(84, weight: .black)).foregroundStyle(.white).shadow(color: .black.opacity(0.18), radius: 7, y: 2)
                }
                Image(uiImage: OBFilmPanel.milkWindow).resizable().opacity(milk)
            }
            .frame(width: photo, height: photo)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .offset(x: pad, y: pad)
            // 下の 白い ふち:名前(明朝)と @ID
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(model.name).font(LGFont.mincho(19)).foregroundStyle(LTColor.handInk).lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 4)
                if !model.handle.isEmpty {
                    Text(verbatim: "@\(model.handle)").font(LTFont.fixed(10, weight: .heavy)).foregroundStyle(LTColor.paperInk2).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(width: photo, height: H - photo - pad - 8, alignment: .center)
            .offset(x: pad, y: pad + photo + 2)
            // シールの 席 と 貼った シール
            ForEach(0..<3, id: \.self) { i in
                let s = Self.seats[i]
                Group {
                    if i < model.tags.count {
                        OBStickerS114(text: "#" + model.tags[i], bg: Self.stickerColors[i].bg, fg: Self.stickerColors[i].fg)
                            .transition(.asymmetric(insertion: .modifier(active: OBSlapS114(p: 0), identity: OBSlapS114(p: 1)), removal: .scale(scale: 0.6).combined(with: .opacity)))
                    } else if slots {
                        OBStickerSlotS114().transition(.opacity)
                    }
                }
                .rotationEffect(.degrees(s.rot))
                .position(x: s.x, y: s.y)
            }
        }
        .frame(width: W, height: H)
        .animation(.timingCurve(0.2, 1.35, 0.35, 1, duration: 0.44), value: model.tags)
        .animation(.easeOut(duration: 0.7), value: model.photo.map(ObjectIdentifier.init))
    }
}

/// シール(ダイカットの 白い ふち + 影)。色は ステッカーの 色だけ
struct OBStickerS114: View {
    var text: String
    var bg: Color
    var fg: Color
    var size: CGFloat = 15

    var body: some View {
        Text(text).font(LTFont.fixed(size, weight: .black)).foregroundStyle(fg).lineLimit(1).fixedSize()
            .padding(.horizontal, size * 0.8).frame(height: size * 2.3)
            .background(bg, in: Capsule())
            .overlay(Capsule().strokeBorder(.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2.5)
    }
}

/// シールの 席(点線 ・ 何も 貼って いない)
struct OBStickerSlotS114: View {
    var body: some View {
        Capsule().strokeBorder(LTColor.paperInk2.opacity(0.55), style: StrokeStyle(lineWidth: 1.6, dash: [4, 4]))
            .frame(width: 78, height: 32)
            .background(Color.white.opacity(0.35), in: Capsule())
            .accessibilityHidden(true)
    }
}

/// はがした シールが プリントに 飛んで 貼られる(下から 大きく 来て 角度が もどる ・ 位置 ・ 大きさ ・ 角度 ・ 不透明度 だけ)
struct OBSlapS114: ViewModifier {
    var p: CGFloat
    func body(content: Content) -> some View {
        content.offset(y: 300 * (1 - p)).scaleEffect(1 + 0.9 * (1 - p)).rotationEffect(.degrees(-24 * (1 - p))).opacity(Double(min(1, p * 3)))
    }
}

// MARK: - 通知:ロック画面の 見本

/// 通知の 段の 物:ロック画面。出た 時に 1回 だけ 時計が 9:00 に まわり、Lattag の 朝の 通知が 上から 落ちる。
/// 文は 本物の 朝の 通知と 同じ(NotifScheduleV170.morningBody)
struct OBLockScreenS114: View {
    var k: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var atNine = false
    @State private var dropped = false

    /// 時計:いまの 時刻 → 9:00
    private var clock: String {
        if atNine { return "9:00" }
        let c = Calendar.current.dateComponents([.hour, .minute], from: HomeClockV170.now())
        return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    private var tomorrow: String {
        let now = HomeClockV170.now()
        let d = Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        return d.formatted(.dateTime.month().day().weekday(.wide))
    }

    var body: some View {
        let W = 262 * k, H = 380 * k, R = 46 * k
        let shape = RoundedRectangle(cornerRadius: R, style: .continuous)
        ZStack(alignment: .top) {
            shape.fill(LinearGradient(colors: [LTColor.surface4, LTColor.surface1, .black], startPoint: .top, endPoint: .bottom))
            VStack(spacing: 0) {
                Capsule().fill(.black).frame(width: 78 * k, height: 22 * k).padding(.top, 10 * k)
                Text(tomorrow).font(LTFont.fixed(13 * k, weight: .bold)).foregroundStyle(.white.opacity(0.75)).padding(.top, 14 * k)
                Text(verbatim: clock).font(LTFont.fixed(76 * k, weight: .bold)).foregroundStyle(.white).tracking(-2 * k)
                    .contentTransition(.numericText(countsDown: true)).monospacedDigit()
                    .frame(height: 84 * k)
                notice.padding(.horizontal, 12 * k).padding(.top, 14 * k)
                    .offset(y: dropped || reduceMotion ? 0 : -40 * k)
                    .opacity(dropped || reduceMotion ? 1 : 0)
                Spacer(minLength: 0)
                HStack {
                    corner("flashlight.off.fill")
                    Spacer()
                    corner("camera.fill")
                }
                .padding(.horizontal, 26 * k).padding(.bottom, 22 * k)
            }
        }
        .frame(width: W, height: H)
        .overlay(shape.strokeBorder(LTColor.hairline2, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.8), radius: 30 * k, y: 20 * k)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s59OnbLockSample(body: NotifScheduleV170.morningBody))
        .onAppear(perform: play)
    }

    private var notice: some View {
        HStack(alignment: .top, spacing: 10 * k) {
            LTAppMark(size: 34 * k)
            VStack(alignment: .leading, spacing: 2 * k) {
                HStack {
                    Text(Brand.name).font(LTFont.fixed(13 * k, weight: .heavy))
                    Spacer(minLength: 4)
                    Text(verbatim: "9:00").font(LTFont.fixed(11.5 * k, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                }
                Text(NotifScheduleV170.morningBody).font(LTFont.fixed(12.5 * k, weight: .semibold)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
        }
        .padding(11 * k)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LTColor.surface3.opacity(0.94), in: RoundedRectangle(cornerRadius: 20 * k, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20 * k, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1))
    }

    private func corner(_ symbol: String) -> some View {
        Image(systemName: symbol).font(LTFont.fixed(15 * k, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 44 * k, height: 44 * k).background(.white.opacity(0.12), in: Circle())
    }

    /// 1回 だけ:0.55秒 → 時計が 9:00 に まわる(notch)→ 0.45秒 → 通知が 落ちる(pop)
    private func play() {
        guard !atNine else { return }
        if reduceMotion { atNine = true; dropped = true; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            Haptics.play(.notch)
            withAnimation(.timingCurve(0.3, 0.9, 0.3, 1, duration: 0.6)) { atNine = true }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
            Haptics.play(.pop)
            withAnimation(.timingCurve(0.2, 1.3, 0.4, 1, duration: 0.5)) { dropped = true }
        }
    }
}

// MARK: - はじめる:# の シャッターを ながおし

/// 最後の 段:# の シャッター(アプリの 印)を ながおし。ライムが 下から たまり、上の 大きな 時計が いま → あしたの 9:00 へ すすむ。
/// 決まり(時間 ・ 1時間ごとの カチ ・ 9:00 の 振動 ・ はなすと 巻きもどる)は 前の ダイヤル(OBDialRulesV143)と 同じ。
/// VoiceOver では「あしたへ進む」の アクションで ながおし なしに 進める
struct OBShutterGoS114: View {
    var onFinish: () -> Void
    var k: CGFloat = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var p = 0.0
    @State private var holding = false
    @State private var done = false
    @State private var lastHour = 0
    @State private var task: Task<Void, Never>?

    private let total = OBDialRulesV143.hoursToNine(from: HomeClockV170.now())
    private let nowHour = Calendar.current.component(.hour, from: HomeClockV170.now())

    /// 大きな 時計の 字(いま → 9:00)
    private var clock: String {
        if p >= 1 { return "9:00" }
        let h = (nowHour + OBDialRulesV143.hoursPassed(progress: p, total: total)) % 24
        return "\(h):00"
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            Text(verbatim: clock).font(Typo.title(118 * k)).foregroundStyle(.white).tracking(-3 * k)
                .contentTransition(.numericText()).monospacedDigit()
                .animation(reduceMotion ? nil : .timingCurve(0.3, 0.9, 0.3, 1, duration: 0.22), value: clock)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityHidden(true)
            Spacer(minLength: 18 * k)
            shutter
            Text(String(localized: "長押しで、あしたへ")).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.7).padding(.top, 26 * k)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            Spacer(minLength: 8)
        }
    }

    private var shutter: some View {
        let s = 176 * k
        return ZStack {
            // 空の シャッター(うすい 印 ・ 動かない)
            LTAppMark(size: s).opacity(0.2)
            // ライムが 下から たまる(大きさ だけ)
            LTAppMark(size: s)
                .mask(alignment: .bottom) {
                    Rectangle().frame(width: s, height: s).scaleEffect(x: 1, y: max(0.001, OBDialRulesV143.ease(p)), anchor: .bottom)
                }
            RoundedRectangle(cornerRadius: LTAppMark.cornerRadius(s), style: .continuous)
                .strokeBorder(LTColor.lime.opacity(0.55), lineWidth: 2).frame(width: s + 14, height: s + 14)
                .opacity(holding ? 1 : 0.35)
        }
        .scaleEffect(holding && !reduceMotion ? 0.95 : 1)
        .offset(x: reduceMotion ? 0 : shake)
        .animation(reduceMotion ? nil : LTMotion.tap, value: holding)
        .frame(width: s + 40, height: s + 40)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { _ in begin() }.onEnded { _ in end() })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "長押しで、あしたへ")).accessibilityAddTraits(.isButton)
        .accessibilityAction(named: String(localized: "あしたへ進む")) { LTHaptics.play(.nineAM); complete() }
        .accessibilityIdentifier("ob.shutter")
        #if DEBUG
        // 見本どり:-debugOnbDemo hold で ながおしの 途中を 見る(n.object 秒 おして はなす)
        .onReceive(NotificationCenter.default.publisher(for: .obDebugHoldS114)) { n in
            begin()
            DispatchQueue.main.asyncAfter(deadline: .now() + ((n.object as? Double) ?? 1.3)) { end() }
        }
        #endif
    }

    /// 最後の 45% は 小さく ふるえる(ながおしの 間 だけ ・ 最大 ±1.5pt)
    private var shake: CGFloat {
        guard holding, p > 0.55 else { return 0 }
        return CGFloat(sin(Date().timeIntervalSinceReferenceDate * 60)) * 1.5 * CGFloat((p - 0.55) / 0.45)
    }

    private func begin() {
        guard !holding, !done else { return }
        holding = true
        task?.cancel()
        LTHaptics.play(.lensPress)
        task = Task { @MainActor in
            var last = Date()
            while !Task.isCancelled, holding, !done {
                try? await Task.sleep(for: .milliseconds(16))
                let now = Date(); let dt = now.timeIntervalSince(last); last = now
                p = min(1, p + dt / OBDialRulesV143.holdSeconds)
                let beat = OBDialRulesV143.beat(progress: p, total: total, lastHour: lastHour)
                OBDialRulesV143.play(beat, progress: p)
                if case .hour(let h) = beat { lastHour = h }
                if beat == .nineAM { complete(); break }
            }
        }
    }

    private func end() {
        guard holding else { return }
        holding = false
        guard !done else { return }
        task?.cancel()
        lastHour = 0
        withAnimation(.easeOut(duration: OBDialRulesV143.rewindSeconds)) { p = 0 }            // 巻きもどる
    }

    private func complete() {
        guard !done else { return }
        done = true; holding = false; task?.cancel()
        p = 1
        onFinish()
    }
}

#if DEBUG
extension Notification.Name {
    /// 見本どり:# の シャッターを しばらく おす
    static let obDebugHoldS114 = Notification.Name("obDebugHoldS114")
}
#endif
