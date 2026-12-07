import SwiftUI

/// Home の 入口。TodayView が 決めた 値を まとめて、今の Home(`HomeV64Host` → `HomeV134View`)へ 渡す。
/// F-Z-20 の のこり:古い Home(HomeView ・ HomeV5 ・ HomeV17 ・ HomeV22 など)と その 切りかえ(UIFlag.v64)は 消した。
struct HomeViewSwitch: View {
    /// 今日撮った枚数(のこりフィルムに出す)
    var shotsToday: Int = 0
    /// タグ画面・撮影画面・昨日を見る画面などで、Homeが覆われているか
    let isCovered: Bool
    let avatarImage: UIImage?
    let showsAvatarBadge: Bool
    let onOpenProfile: () -> Void
    var avatarName = ""
    let onCreateGroup: () -> Void
    /// 下へつづく層の中身と操作(HomeLayerModel.swift)
    var layerData: HomeLayerData = .empty
    var layerActions = HomeLayerActions()
    /// v14:今日撮った1枚(時刻と街だけ)
    var todayShots: [TodayShot] = []
    var groups: [LaterGroup] = []
    var onOpenChat: (UUID) -> Void = { _ in }

    var body: some View {
        HomeV64Host(src: self)
    }
}
