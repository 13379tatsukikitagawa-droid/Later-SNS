#if DEBUG
import SwiftUI

/// S118L:みんなの お題 ・ Sync の 見本どり。
/// `-debugRoute promptsyncfeed`(Home の 友だちの 丸の 下に Sync ・ きのうの お題。`-debugScrollY 520` で 下へ)
/// `-debugRoute promptsync`(かたまり だけ)・ `-debugRoute promptchip`(撮る 画面 ・ お題で撮る オン)
/// ほかの Home の 見本にも `-debugPromptSync YES` で 同じ 印を つける
@MainActor
enum DebugRoutesS118L {
    static let names: Set<String> = ["promptsyncfeed", "promptsync", "promptchip"]
    /// 見本の 印を つける(ルートから)
    static var sample = false

    static func view(_ name: String) -> AnyView {
        switch name {
        case "promptsyncfeed":
            sample = true
            return AnyView(YesterdayV64Preview())
        case "promptchip":
            PromptDraftS118.set(true)
            return AnyView(TagDebugHostV153(initial: []).background(Color.black).preferredColorScheme(.dark))
        default:
            sample = true
            let y = YesterdayV64Preview.makeInput()
            let posts = y.posts.filter { $0.published && !$0.photos.isEmpty }
            return AnyView(ScrollView {
                PromptSyncSectionsS118(posts: posts, mine: y.mine, now: y.now, onOpen: { _ in }, onOpenMine: {})
                    .padding(.top, 60)
            }
            .background(LTColor.bg.ignoresSafeArea()).preferredColorScheme(.dark))
        }
    }

    /// Home の 見本に 印を つける:自分の 1枚目 ↔ そらの 1枚目 = Sync(70秒)・ 自分 ・ あや ・ そら ・ れな = きのうの お題
    static func decorate(_ y: inout YesterdayV64Input) {
        guard sample || UserDefaults.standard.bool(forKey: "debugPromptSync") else { return }
        let yday = PromptSyncDayS118.key(y.now.addingTimeInterval(-86_400))
        guard !y.mine.isEmpty else { return }
        y.mine[0].opened = true
        y.mine[0].promptKey = yday
        let syncAt = y.mine[0].captured ?? y.now.addingTimeInterval(-86_400)
        if y.mine[0].captured == nil { y.mine[0].captured = syncAt }
        for i in y.posts.indices where y.posts[i].published && !y.posts[i].photos.isEmpty {
            switch y.posts[i].id {
            case "sora":
                y.posts[i].photos[0].syncAt = syncAt
                y.posts[i].photos[0].captured = syncAt.addingTimeInterval(70)
                if y.posts[i].photos.count > 1 { y.posts[i].photos[1].promptKey = yday }
            case "rena":
                y.posts[i].photos[y.posts[i].photos.count - 1].promptKey = yday
            case "aya":
                y.posts[i].photos[y.posts[i].photos.count > 1 ? 1 : 0].promptKey = yday
            default: break
            }
        }
    }
}
#endif
