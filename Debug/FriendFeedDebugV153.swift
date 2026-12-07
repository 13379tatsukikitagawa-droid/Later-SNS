#if DEBUG
import SwiftUI
internal import Combine

// Mac だけで Friend の 写真の 出方を 見る 画面(DEBUG だけ)。シミュレーターで `-debugRoute friendfeed`。
// 手順:先に `-debugRoute lattaglab` で「dev ユーザー(sim_user)で 入る」→「テスト用の 友だちを 作る」→「testbot に 写真を 撮らせる」を 2回
// 下の パネル:更新・オフラインの 模擬(前に 取れた 分が のこる か)・「まだ」の ぼかしの 行の 見本

struct FriendFeedDebugV153: View {
    @ObservedObject private var feed = FriendFeedStore.shared
    @AppStorage(LattagAPI.simulateOfflineKey) private var offlineSim = false
    @State private var panel = true

    private var base: YesterdayV64Input { var y = YesterdayV64Input(); y.shotsUsed = 1; y.avatarName = "sim"; return y }

    var body: some View {
        ZStack(alignment: .bottom) {
            HomeV134View(input: feed.merged(into: base))   // 段階60:前の きのうの 全画面(YesterdayV64View)は 消した。今の Home に サーバーの 投稿を 入れて 見る
            if panel { statusPanel }
            VStack { HStack { Spacer(); Button(panel ? "パネルを しまう" : "パネル") { panel.toggle() }.font(.caption2).padding(6).background(.black.opacity(0.6), in: Capsule()).foregroundStyle(.white) }.padding(.top, 60).padding(.trailing, 12); Spacer() }
        }
    }

    private var statusPanel: some View {
        let pending = feed.posts.filter { !$0.published }
        return VStack(alignment: .leading, spacing: 8) {
            Text("のせた \(feed.posts.filter(\.published).count) ・ まだ \(pending.count) ・ \(feed.lightsOff ? "消灯中" : "ひらいている") ・ \(feed.failed ? "読みこめず(前の 分)" : "オンライン") ・ \(feed.lastUpdated.map { $0.formatted(date: .omitted, time: .standard) } ?? "未取得")")
                .font(.caption2.monospaced()).foregroundStyle(.white)
            HStack {
                Button("更新") { Task { await feed.refresh("手で 更新") } }.buttonStyle(.borderedProminent).tint(.gray)
                Toggle("オフライン(模擬)", isOn: $offlineSim).font(.caption).toggleStyle(.switch).tint(.orange)
                Spacer()
                Button("画像を 消す") { FeedImageCache.clear() }.font(.caption2)
            }
            ForEach(pending) { p in PendingBlurRowV153(name: p.name, avatar: p.avatar, blur: p.blur, place: p.place).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12)) }
        }
        .padding(12)
        .background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, 10).padding(.bottom, 12)
    }
}
#endif
