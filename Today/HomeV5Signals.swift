import SwiftUI

/// 撮影後の Home の3つのタブ
enum HomeTab: Hashable {
    case mondo, group, calendar
}

/// Home v5 のあいだ、画面のあちこちから共有する小さな状態。
@MainActor
@Observable
final class HomeV5Signals {
    static let shared = HomeV5Signals()

    /// はじめての説明を出している間
    var isShowingGuide = false
    /// 写真ビューア・グループの部屋・カレンダーの日の詳細・Mondo の設定・位置の確認・通報などが重なっている間は、撮影画面への入口を受けない
    var blocksCameraEntry = false
    /// 3つのタブのうち、いま見ているもの
    var activeTab: HomeTab = .mondo
    /// 画面の下から、タブバーの上端までの高さ
    var tabBarExtra: CGFloat = 0
    /// はじめての使い方カードが出ている間
    var isShowingCoach = false

    private init() {}
}

// MARK: - はじめての使い方カード
