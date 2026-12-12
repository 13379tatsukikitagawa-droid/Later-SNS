import AVFoundation
import SwiftUI

// 撮影画面の動画モードの決めごと(画面は v21 の CaptureScreenV21・長押しは ShutterGesture)。
// 段階43(ユーザーの 決定 2026-12-07 ・ 案 A):ファインダーの すぐ 下に「PHOTO   VIDEO」の 列(iOS の カメラと 同じ 形)。
// 選んだ 方が まんなか ・ 白 ・ 下に 点。列の タップと 左右スワイプ だけで 切りかえる(ファインダーを なぞる 切りかえは 消した)。
// 動画:押した 瞬間に 録画(ためない)・ シャッターの 白い 丸が 白い 角丸の 四角に(段階49:白黒)・ はなすと とまる。10秒で 自動。1秒より みじかいと 1枚 使わない。

enum CaptureMode: String, Equatable {
    case photo, video
}

enum VideoShutterRules {
    /// 録画中の 1秒おきの 脈の 強さ。ふだんは 0.2(弱い)、のこり 3秒(7・8・9秒)は 0.3 → 0.45 → 0.6
    nonisolated static func pulseIntensity(second: Int) -> Float {
        let left = Int(VideoRules.maxDuration) - second
        switch left {
        case 3: return 0.3
        case 2: return 0.45
        case 1: return 0.6
        default: return 0.2
        }
    }

    /// PHOTO / VIDEO の 列を よこに スワイプ:24pt 以上 ・ 縦より 横が 大きい。左へ = 動画(右の 物を 引きよせる)
    static func swipe(dx: CGFloat, dy: CGFloat) -> CaptureMode? {
        guard abs(dx) >= 24, abs(dx) > abs(dy) else { return nil }
        return dx < 0 ? .video : .photo
    }

    /// 録画の経過 → ともった目もりの数
    static func litTicks(elapsed: Double) -> Int {
        min(VideoRules.tickCount, max(0, Int(elapsed / VideoRules.tickInterval)))
    }

    /// のこり わずか(ヒントが「もうすぐ10秒」・ 脈が 強く なる)
    static func isWarning(elapsed: Double) -> Bool { elapsed >= VideoRules.warnAfter }

    /// 録画中の連続バイブ(reel):ふだん 0.14「カラカラ」、7秒すぎで 0.16 → 0.76「ぎゅーっ」
    static func reelLevel(elapsed: Double) -> Double {
        guard elapsed >= VideoRules.warnAfter else { return 0.14 }
        let k = min(1, (elapsed - VideoRules.warnAfter) / (VideoRules.maxDuration - VideoRules.warnAfter))
        return 0.16 + 0.6 * k
    }

    /// 秒数の 札「0:03 / 0:10」(点は 札の 中の 白い 丸)
    static func timerText(_ elapsed: Double) -> String {
        let e = max(0, min(VideoRules.maxDuration, elapsed))
        return String(format: "%d:%02d / %d:%02d", Int(e) / 60, Int(e) % 60, Int(VideoRules.maxDuration) / 60, Int(VideoRules.maxDuration) % 60)
    }
}

/// 段階43:ファインダーの 下の「PHOTO   VIDEO」(案 A)。選んだ 方が まんなか(白 ・ 下に 点)、もう 1つは となり(ink2)。
/// 押せる 高さ 44pt ・ 字 15pt heavy ・ VoiceOver は「写真 / 動画」と 選択状態。Reduce Motion では すべらせず すぐ 変える
struct CaptureModeRow: View {
    let mode: CaptureMode
    /// 録画中 ・ 長押し中は 切りかえない
    var enabled = true
    let onChange: (CaptureMode) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// となりの 字までの 中心の きょり
    static let pitch: CGFloat = 92
    static let height: CGFloat = 44

    /// 字の 横の ずれ(選んだ 方が 0)
    static func offset(of item: CaptureMode, selected: CaptureMode) -> CGFloat {
        switch (item, selected) {
        case (.photo, .photo), (.video, .video): return 0
        case (.photo, .video): return -pitch
        case (.video, .photo): return pitch
        }
    }

    var body: some View {
        ZStack {
            item(.photo)
            item(.video)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12).onEnded { v in
                guard enabled, let next = VideoShutterRules.swipe(dx: v.translation.width, dy: v.translation.height), next != mode else { return }
                onChange(next)
            }
        )
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84), value: mode)
        .accessibilityElement(children: .contain)
    }

    private func item(_ value: CaptureMode) -> some View {
        let selected = mode == value
        return Button { if enabled, !selected { onChange(value) } } label: {
            VStack(spacing: 5) {
                Text(value == .photo ? LTCopy.captureModePhoto : LTCopy.captureModeVideo)
                    .font(LTFont.ui(15, weight: .heavy)).tracking(2.1)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Circle().frame(width: 5, height: 5).opacity(selected ? 1 : 0)
            }
            .foregroundStyle(selected ? LTColor.ink : LTColor.ink2)
            .frame(width: Self.pitch, height: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.ltPlain)
        .offset(x: Self.offset(of: value, selected: mode))
        .accessibilityLabel(value == .photo ? LTCopy.captureModePhotoA11y : LTCopy.captureModeVideoA11y)
        .accessibilityHint(LTCopy.captureModeA11yHint)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(value == .photo ? "capture.mode.photo" : "capture.mode.video")
    }
}
