// DevelopingView.swift — Lattag v145
// 現像中の画面（Home の「今日のフィルム」から）。正解：lattag_v145.html の「現像中」・スクショ 49〜49e
// ・プリントは「気配」（LatentGrid）だけを InstaxDevelop.metal で濃くする。9:00 まで形は出ない
// ・濃くなるのは1時間に1段。開くたびに「ここまでの夜」を 1.4 秒で早送り（プリントとウェッジが一緒に）
// ・かたむきでプリントが少し傾き、ツヤの帯が動く（CoreMotion）。視差効果を減らす・低電力モードでは止める
// ・トークンは design/v143 の LattagTheme（LTColor / LTFont）

import SwiftUI
import CoreMotion
import Observation

struct DevelopingShot: Identifiable, Equatable {
    let id: String            // 写真の recordName（気配もこの ID で保存）
    let shotAt: Date
    let opensAt: Date         // 次の日の 9:00（今の作りの「ひらく時刻」をそのまま使う）
    let tags: [String]
    let place: String?
    let stamp: String         // '26 11 26
    let latent: LatentGrid?   // 端末に 写真が なく 気配が 作れない 時は nil(膜の 色だけ)
}

struct DevelopingView: View {
    let shots: [DevelopingShot]          // 今日撮った写真。夜（0:00〜9:00）は、きのうの写真
    let remaining: Int                   // のこりの枚数（空いたページに「撮る」）
    var onShoot: () -> Void = {}
    var onClose: (() -> Void)? = nil
    var handle: String = ""             // v152:予告カードの ID(いまは 画面に 出さない。lattag.app/@ID という ページは ない)
    var nowOverride: Date? = nil          // デバッグ・テスト用(いつもは 時計)

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var page: Int? = 0
    @State private var replay: Double = 0             // 0→1：開くたびの早送り
    @State private var tilt = TiltModel()
    @State private var showTeaser = false              // v152:予告(フィルムが 1枚 以上の 時だけ)
    @State private var notYet = false                 // 「まだ見られません」
    @State private var shakeX: CGFloat = 0

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let now = nowOverride ?? ctx.date
            let current = shots.indices.contains(page ?? 0) ? shots[page ?? 0] : nil
            ZStack(alignment: .top) {
                LTColor.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    topBar
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DEVELOPING").font(LTFont.display(54)).foregroundStyle(.linearGradient(colors: [.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
                        Text(shots.first.map { _ in "あしたの9:00に見られる" } ?? "撮った写真は、ここに入ります")
                            .font(LTFont.ui(13.5)).foregroundStyle(LTColor.ink2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22)

                    pager(now: now).frame(height: 392)

                    if let s = current {
                        let step = DevelopStep(shotAt: s.shotAt, opensAt: s.opensAt, now: now)
                        Text("\(s.shotAt.formatted(.dateTime.hour().minute()))に撮った · \(s.place ?? "場所なし")")
                            .font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).padding(.top, 10)
                        StepWedge(step: step, latent: s.latent, progress: replay)
                            .padding(.horizontal, 34).padding(.top, 14)
                        HStack {
                            Text(s.shotAt.formatted(.dateTime.hour().minute()))
                            Spacer()
                            Text("あした 9:00")
                        }
                        .font(LTFont.stamp(11)).foregroundStyle(LTColor.ink2).padding(.horizontal, 34).padding(.top, 12)
                        Spacer(minLength: 8)
                        countdown(to: s.opensAt, now: now)
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if notYet {
                Text("まだ見られません").font(LTFont.ui(13)).padding(.horizontal, 14).frame(height: 34)
                    .foregroundStyle(.white).glassCapsule().padding(.top, 356).transition(.opacity.combined(with: .offset(y: 8)))
            }
        }
        .onAppear { startReplay(); tilt.start(enabled: !reduceMotion); Task { try? await Task.sleep(for: .seconds(0.28)); LTHaptics.play(.developingPeek) } }
        .onDisappear { tilt.stop() }
        .onChange(of: page) { startReplay(); LTHaptics.play(.select) }
        .onChange(of: scenePhase) { _, p in if p == .active { tilt.start(enabled: !reduceMotion) } else { tilt.stop() } }      // 裏に 行ったら 止める
        .background(Color.black.ignoresSafeArea()).environment(\.colorScheme, .dark).preferredColorScheme(.dark)
        
    }

    // MARK: 上のバー（ガラスはここだけ）
    private var topBar: some View {
        HStack {
            Button { LTHaptics.play(.sheet); if let onClose { onClose() } else { dismiss() } } label: { Image(systemName: "chevron.down").font(.system(size: 15, weight: .bold)).foregroundStyle(.white).frame(width: 40, height: 40) }
                .glassCircle().frame(width: 44, height: 44).accessibilityLabel("とじる")
            Spacer()
            Text("今日のフィルム").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
            Spacer()
            if shots.isEmpty {
                Text("\(shots.count)/3").font(LTFont.display(20)).foregroundStyle(LTColor.ink2).frame(width: 44, alignment: .trailing)
            } else {
                Button { LTHaptics.play(.sheet); showTeaser = true } label: {
                    Text("予告する").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 34).background(.ultraThinMaterial, in: Capsule()).environment(\.colorScheme, .dark)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityHint("まだ見られない1枚を、ストーリーで予告します")
                .fullScreenCover(isPresented: $showTeaser) {
                    TeaserScreenV152(shot: shots.indices.contains(page ?? 0) ? shots[page ?? 0] : shots[0], handle: handle, onClose: { showTeaser = false })
                }
            }
        }
        .padding(.horizontal, 16).frame(height: 56)
    }

    // MARK: プリントのページ送り（となりは小さく・暗く）
    private func pager(now: Date) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(shots.enumerated()), id: \.element.id) { i, s in
                    let step = DevelopStep(shotAt: s.shotAt, opensAt: s.opensAt, now: now)
                    DevelopingPrint(shot: s, t: step.latentT * (i == (page ?? 0) ? replay : 1), tilt: tilt)
                        .offset(x: i == (page ?? 0) ? shakeX : 0)
                        .onTapGesture { tapNotYet() }
                        .containerRelativeFrame(.horizontal)
                        .id(i)
                        .scrollTransition { c, phase in c.scaleEffect(phase.isIdentity ? 1 : 0.92).opacity(phase.isIdentity ? 1 : 0.5) }
                }
                if remaining > 0 { EmptySlotV145(remaining: remaining, onShoot: onShoot).containerRelativeFrame(.horizontal).id(shots.count) }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
    }

    // MARK: カウントダウン（時:分だけ。秒は出さない）
    private func countdown(to opens: Date, now: Date) -> some View {
        let s = max(0, Int(opens.timeIntervalSince(now)))
        return VStack(spacing: 6) {
            Text("\(s / 3600):\(String(format: "%02d", s / 60 % 60))").font(LTFont.display(54)).monospacedDigit()
                .foregroundStyle(.linearGradient(colors: [.white, Color(white: 0.54)], startPoint: .top, endPoint: .bottom))
            Text("見られるまで").font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2)
        }
        .padding(.bottom, 40)
        .accessibilityElement(children: .combine)
    }

    private func startReplay() {
        replay = 0
        withAnimation(reduceMotion ? nil : .easeOut(duration: 1.4).delay(0.26)) { replay = 1 }
    }
    private func tapNotYet() {
        // 今の warn（.warning）＋ プリントが小さく横にゆれる
        LTHaptics.play(.warning)
        if !reduceMotion {
            withAnimation(.linear(duration: 0.05)) { shakeX = -6 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { withAnimation(.linear(duration: 0.07)) { shakeX = 6 } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation(.linear(duration: 0.07)) { shakeX = -3 } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.19) { withAnimation(.easeOut(duration: 0.06)) { shakeX = 0 } }
        }
        withAnimation(.snappy) { notYet = true }
        Task { try? await Task.sleep(for: .seconds(1.3)); withAnimation(.snappy) { notYet = false } }
    }
}

// MARK: - プリント（チェキの枠＋気配＋粒子＋ツヤ）

struct DevelopingPrint: View {
    let shot: DevelopingShot
    let t: Double
    let tilt: TiltModel
    @State private var latent: Image?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if let latent {
                    latent.resizable().interpolation(.high)
                        .modifier(DevelopEffect(t: t, eCap: Develop.latentECap, satK: Develop.latentSatK))
                } else { Develop.veilColor }
                FilmGrain(opacity: 0.5)                                   // 粒子は別の層
                Gloss(x: tilt.x, y: tilt.y)                               // ツヤの帯（かたむきで動く）
            }
            .aspectRatio(3 / 4, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            HStack(alignment: .bottom) {
                Text(shot.tags.isEmpty ? "タグなし" : shot.tags.map { "#" + $0 }.joined(separator: " "))
                    .font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(Color(white: 0.16)).lineLimit(1)
                Spacer(minLength: 8)
                Text(shot.stamp).font(LTFont.stamp(11)).foregroundStyle(LTColor.stamp)
            }
            .padding(.horizontal, 2).frame(height: 32, alignment: .bottom)
        }
        .padding(10)
        .frame(width: 264)
        .background { RoundedRectangle(cornerRadius: 6).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.95), radius: 30, y: 30) }
        .rotation3DEffect(.degrees(tilt.y * -3.5), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .rotation3DEffect(.degrees(tilt.x * 4.5), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .task(id: shot.id) {
            if let cg = shot.latent?.smoothImage() { latent = Image(decorative: cg, scale: 1) }
        }
        .accessibilityElement()
        .accessibilityLabel("\(shot.shotAt.formatted(.dateTime.hour().minute()))に撮った写真。現像中。あしたの9:00に見られる")
        .accessibilityAddTraits(.isButton)
    }
}

/// ツヤの帯（うすい白・スクリーン合成）。かたむきで位置が動く
struct Gloss: View {
    var x: Double, y: Double
    var body: some View {
        GeometryReader { g in
            LinearGradient(stops: [.init(color: .clear, location: 0.34), .init(color: .white.opacity(0.07), location: 0.44),
                                   .init(color: .white.opacity(0.13), location: 0.49), .init(color: .white.opacity(0.04), location: 0.56),
                                   .init(color: .clear, location: 0.66)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: g.size.width * 2.2, height: g.size.height * 2.2)
                .offset(x: -g.size.width * 0.6 + x * g.size.width * 0.22, y: -g.size.height * 0.6 + y * g.size.height * 0.15)
                .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }
}

/// フィルムの粒（Assets の FilmGrain：180×180 のノイズ。モックの --grain と同じ）
struct FilmGrain: View {
    var opacity: Double
    var body: some View {
        Image("FilmGrain").resizable(resizingMode: .tile).blendMode(.multiply).opacity(opacity).allowsHitTesting(false)
    }
}

// MARK: - ステップウェッジ（1マス＝1時間）

struct StepWedge: View, Animatable {
    let step: DevelopStep
    let latent: LatentGrid?
    var progress: Double                                // 早送り 0→1（埋まったマスが1つずつ出る）
    var animatableData: Double { get { progress } set { progress = newValue } }

    var body: some View {
        let shown = Int((Double(step.done) * progress).rounded())
        HStack(spacing: 2) {
            ForEach(0..<step.total, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i < shown ? (latent?.wedgeColor(step: i, of: step.total) ?? Develop.veilColor) : .clear)
                    .overlay { if i >= shown { RoundedRectangle(cornerRadius: 2).strokeBorder(.white.opacity(0.14), lineWidth: 1) } }
                    .overlay(alignment: .bottom) {
                        if i == step.done - 1 && i < shown { Circle().fill(.white).frame(width: 4, height: 4).offset(y: 7) }
                    }
            }
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel("現像 \(step.total)段のうち \(step.done)段")
    }
}

// MARK: - かたむき（CoreMotion）

@Observable final class TiltModel {
    var x: Double = 0          // −1〜1
    var y: Double = 0
    private let motion = CMMotionManager()
    private var reference: CMAttitude?

    func start(enabled: Bool) {
        guard enabled, motion.isDeviceMotionAvailable, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        motion.deviceMotionUpdateInterval = 1 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            if self.reference == nil { self.reference = m.attitude.copy() as? CMAttitude }   // 開いた時の持ち方を 0 に
            if let r = self.reference { m.attitude.multiply(byInverseOf: r) }
            // 少ししか 動いて いない 時は 更新しない(画面を 無駄に 描きなおさない)
            let nx = max(-1, min(1, m.attitude.roll / 0.35)), ny = max(-1, min(1, m.attitude.pitch / 0.35))
            if abs(nx - self.x) > 0.01 { self.x = nx }
            if abs(ny - self.y) > 0.01 { self.y = ny }
        }
    }
    func stop() { motion.stopDeviceMotionUpdates(); reference = nil; x = 0; y = 0 }
}

// MARK: - 空いたページ

private struct EmptySlotV145: View {
    let remaining: Int
    var onShoot: () -> Void
    var body: some View {
        VStack(spacing: 6) {
            Text("\(remaining)").font(LTFont.display(64)).foregroundStyle(.white.opacity(0.22))
            Text("のこり\(remaining)枚").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
            Button("撮る", action: onShoot).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                .padding(.horizontal, 22).frame(height: 44).background(LTColor.lime, in: Capsule()).padding(.top, 10)
        }
        .frame(width: 264, height: 383)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.16), lineWidth: 1.5))
    }
}

// MARK: - ガラス（iOS 26 は glassEffect、前の OS は material）

extension View {
    @ViewBuilder func glassCircle() -> some View {
        if #available(iOS 26, *) { self.glassEffect(.regular.interactive(), in: Circle()) }
        else { self.background(.ultraThinMaterial, in: Circle()) }
    }
    @ViewBuilder func glassCapsule() -> some View {
        if #available(iOS 26, *) { self.glassEffect(.regular, in: Capsule()) }
        else { self.background(.ultraThinMaterial, in: Capsule()) }
    }
}
