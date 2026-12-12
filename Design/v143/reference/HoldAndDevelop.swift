import SwiftUI

// 長押しで決まる（Opal の Hold）と「現像」の見た目 — 参考実装
// design/v133 の同名ファイルを置きかえる。
//
// v143 での使い道
// ・撮影ボタンには使わない（撮影は FocusPullShutter.swift の「ピント合わせ」。ゲージ・リングがたまる形はやめた）
// ・Trip の「長押しで発券」：1.5秒（成功で .printTicket → 半券で .tear）
// ・ひらく：写真をおさえている間だけ、1.4秒の速さで現像が進む（progress を外から足していく形でもよい）
// ・はじめての設定の最後の 24時間ダイヤルは、目盛りごとのカチが要るので、ここではなく専用に作る（指示書 4-2）

struct HoldToConfirm: ViewModifier {
    let duration: Double
    @Binding var progress: Double
    var isEnabled: Bool = true
    let onComplete: () -> Void

    @State private var task: Task<Void, Never>?
    @State private var completed = false

    func body(content: Content) -> some View {
        content
            .onLongPressGesture(minimumDuration: duration, maximumDistance: 60) {
                guard isEnabled else { return }
                complete()
            } onPressingChanged: { pressing in
                guard isEnabled else {
                    if pressing { LattagHaptics.shared.play(.warning) }
                    return
                }
                if pressing { begin() } else if !completed { cancel() }
            }
    }

    private func begin() {
        completed = false
        LattagHaptics.shared.beginHold()
        let start = Date()
        task?.cancel()
        task = Task { @MainActor in
            while !Task.isCancelled {
                let p = min(1, Date().timeIntervalSince(start) / duration)
                progress = p
                LattagHaptics.shared.updateHold(progress: p)
                if p >= 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func complete() {
        completed = true
        task?.cancel()
        LattagHaptics.shared.endHold()
        progress = 1
        onComplete()            // 発券なら、ここで .printTicket を鳴らす
    }

    private func cancel() {
        task?.cancel()
        LattagHaptics.shared.cancelHoldSmoothly()   // すっと止まる。warning は鳴らさない
        withAnimation(LTMotion.spring) { progress = 0 }
    }
}

extension View {
    func holdToConfirm(duration: Double, progress: Binding<Double>, isEnabled: Bool = true,
                       onComplete: @escaping () -> Void) -> some View {
        modifier(HoldToConfirm(duration: duration, progress: progress, isEnabled: isEnabled, onComplete: onComplete))
    }
}

// MARK: - 現像の見た目（ミルク色 → 写真）
// progress 0→1。ふつうは 9秒で自然にひらき、写真をおさえている間は 1.4秒の速さでひらく。
// 1 になったら LattagHaptics.shared.play(.opened)
// 使う所：ひらく（9:00の流れ）・まだのせていない友だちが、見ている間にのせた時（1.6秒・.friendPosted）

struct FilmDevelop: ViewModifier {
    var progress: Double

    func body(content: Content) -> some View {
        let q = Self.smooth(max(0, min(1, (progress - 0.04) / 0.9)))
        content
            .blur(radius: (1 - q) * 14)
            .saturation(0.15 + 0.85 * q)
            .brightness(0.25 * (1 - q))
            .contrast(0.85 + 0.15 * q)
            .overlay(
                LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .opacity(1 - q)
            )
            .clipped()
    }

    private static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
}

extension View {
    func filmDevelop(_ progress: Double) -> some View { modifier(FilmDevelop(progress: progress)) }
}

// MARK: - まだのせていない友だちの写真（v140）
// 本物の写真を強くぼかして（20pt）、白いくもりをかける。くもりは 3.6秒でゆっくり濃さが変わる。
// 注意：のせる前の写真を相手のスマホに送ることになる。送るのは本人のスマホで作った「小さくぼかした写真」
// （幅 24pt くらい）だけにして、元の写真はのせるまで送らない。「自分だけ」「消す」を選んだら、その小さい写真もすぐ消す。
// ここはサーバーの作りに関わるので、Phase 0 で今の作りを報告し、実装の前に必ず確認すること。

struct NotPostedYetPhoto: View {
    let thumbnail: Image          // 本人のスマホで作った小さいぼかし画像
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        thumbnail
            .resizable()
            .scaledToFill()
            .blur(radius: 20)
            .saturation(0.9).contrast(0.82).brightness(0.04)
            .scaleEffect(1.16)                      // ぼかしのふちが見えないように少し大きく
            .overlay(
                ZStack {
                    RadialGradient(colors: [Color(hex: 0xFFFCF4, opacity: 0.30), Color(hex: 0xFFFCF4, opacity: 0.12)],
                                   center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 260)
                    LinearGradient(colors: [Color(hex: 0xECEAE3, opacity: 0.10), Color(hex: 0xD2CEC3, opacity: 0.16)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .opacity(reduceMotion ? 0.6 : (breathe ? 0.8 : 0.45))   // 3.6秒で 0.45 ↔ 0.8
            )
            .clipped()
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathe = true }
            }
            .accessibilityLabel("まだひらいていない写真")
    }
}
