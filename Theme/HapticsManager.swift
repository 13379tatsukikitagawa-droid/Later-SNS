import Foundation

/// 古い 画面(グループ・プロフィールの 一部)の 呼び名。F-Z-08:中身は `Haptics.play` の 1つの 入口だけ
/// (設定の オフ・40ms の 間引き・録画中の ミュートを 通る。形と 強さは 前の UIKit の まま)。使われていない 呼び名は 消した。
public enum HapticsManager {
    /// スワイプ時の軽いフィードバック
    @MainActor
    public static func swipeFeedback() { Haptics.play(.oldLight) }   // 前と 同じ light

    /// カード切り替え時のフィードバック
    @MainActor
    public static func cardChange() { Haptics.play(.oldMedium) }   // 前と 同じ medium

    /// アンロック成功時のフィードバック
    @MainActor
    public static func unlockSuccess() { Haptics.play(.notifySuccess) }   // 前と 同じ システムの 成功の 振動

    /// 軽いティック音のようなフィードバック（UI要素のタップ時）
    @MainActor
    public static func tick() { Haptics.play(.oldLight) }   // 前と 同じ light
}
