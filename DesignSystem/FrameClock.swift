import UIKit

/// 画面の1コマごとに動く時計（CADisplayLink）。
/// MarqueeRow（流れる候補）・HashDive（#の奥へ）・RecapPlayer で使う。
/// 止めている間は時間が進まないので、「指をのせている間は止まる」「一時停止」が素直に書ける。
@MainActor
final class FrameClock: NSObject {
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    /// dt：前のコマからの秒数（最大 0.05 秒。アプリが裏に行った後に大きく飛ばないように）
    var onFrame: (@MainActor (Double) -> Void)?

    var isRunning: Bool { link != nil }
    /// 段階26:止めて いる 間は CADisplayLink ごと 休ませる(指で 止めた ・ 見えない ・ 裏 ・ 一時停止)。もどすと dt 0 から
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            link?.isPaused = isPaused
            last = 0
        }
    }
    /// 1コマごとに 呼ばれて いるか(テスト用)
    var isTicking: Bool { link.map { !$0.isPaused } ?? false }

    func start() {
        guard link == nil else { return }
        last = 0
        let l = CADisplayLink(target: self, selector: #selector(step(_:)))
        l.isPaused = isPaused
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ l: CADisplayLink) {
        let dt = last == 0 ? 0 : min(0.05, l.timestamp - last)
        last = l.timestamp
        onFrame?(dt)
    }
}
