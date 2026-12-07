import SwiftUI

/// Home v5 のあいだ、画面のあちこちから共有する小さな状態。
@MainActor
@Observable
final class HomeV5Signals {
    static let shared = HomeV5Signals()

    /// はじめての説明を出している間
    var isShowingGuide = false
    /// 写真ビューア・グループの部屋・カレンダーの日の詳細・位置の確認・通報などが重なっている間は、撮影画面への入口を受けない
    var blocksCameraEntry = false
    /// 画面の下から、タブバーの上端までの高さ
    var tabBarExtra: CGFloat = 0
    /// はじめての使い方カードが出ている間
    var isShowingCoach = false

    private init() {}
}

// MARK: - はじめての使い方カード

/// Homeのアバターの白い点(あなたのページに、見ていない変化がある)。
/// いまは「現像が100%になった」時だけ点ける。
enum AvatarBadge {
    /// 点いている時、その1枚を表すキー
    static let pendingKey = "avatarBadgePending"
    /// 最後に見た(消した)1枚のキー
    static let acknowledgedKey = "avatarBadgeAcknowledged"
}
