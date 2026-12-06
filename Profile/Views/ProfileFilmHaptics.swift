import Foundation

/// プロフィール(フィルム版)の触覚。設計表(§7)の分だけを鳴らす。
/// 設定の「触覚」がオフのときは、何も鳴らさない(AppHapticsSetting)。
@MainActor
final class ProfileFilmHaptics {
    enum Kind {
        /// コマを押した瞬間
        case press
        /// 日がひらく
        case deck
        /// ページが1枚決まる
        case tick
        /// フィルムの中央のコマが変わる
        case slide
        /// いちばん新しい日・古い日のはじ
        case edge
        /// 共有シートがひらく / スイッチ / とじる
        case light
        /// 空のコマ・現像中の今日を押した
        case nope
        /// 消えた
        case del
    }

    private var lastTick: Date?

    /// F-Z-08:入口は Haptics.play の 1つ(設定の オフ・40ms の 間引き・録画中の ミュートを 通る。形と 強さは 前の UIKit の まま)
    func prepare() { Haptics.prepare() }

    func play(_ kind: Kind) {
        // 形と 強さは 前の UIKit の まま(質問18 まで)
        switch kind {
        case .press, .light: Haptics.play(.oldLight, intensity: 0.5)
        case .deck: Haptics.play(.oldMedium, intensity: 0.7)
        case .tick:
            let now = Date()
            guard ProfileFilmMath.shouldTick(last: lastTick, now: now) else { return }
            lastTick = now
            Haptics.play(.oldRigid, intensity: 0.4)
        case .slide: Haptics.play(.oldSoft, intensity: 0.3)
        case .edge: Haptics.play(.oldMedium, intensity: 0.8)
        case .nope:
            Haptics.play(.oldSoft, intensity: 0.5)
            Task {
                try? await Task.sleep(for: .milliseconds(90))
                Haptics.play(.oldSoft, intensity: 0.5)
            }
        case .del: Haptics.play(.oldHeavy, intensity: 1.0)
        }
    }
}
