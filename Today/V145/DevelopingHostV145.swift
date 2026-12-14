import SwiftUI
import SwiftData

// v145 D3:Home の「今日のフィルム」から ひらく 現像中の 画面(`DevelopingView`)。
// 今日の 写真(夜 0:00〜9:00 は きのうの 写真)を、気配(6×8)だけで 見せる。本物の 写真は 読みこまない
// (気配が 無い 写真だけ、端末の 中の 写真から 1回だけ 小さく 作る。画面には 出さない)。

enum DevelopingBuilderV145 {
    @MainActor static func build(_ shots: [TodayShot], context: ModelContext) -> [DevelopingShot] {
        guard !shots.isEmpty else { return [] }
        let photos = (try? context.fetch(FetchDescriptor<LaterPhoto>())) ?? []
        let times = shots.map(\.takenAt)
        return shots.sorted { $0.takenAt < $1.takenAt }.map { shot in
            let key = LatentKey.sanitize(shot.id)
            let photo = photos.first { $0.dedupeKey == shot.id }
            // S118M:First Take(その日の 最初の 1枚)は 9:00 まで 気配も 出さない(読みこまない ・ 作らない)
            let firstTake = FirstTakeRulesS118.isFirstTake(shot.takenAt, among: times)
            var grid = firstTake ? nil : LatentStore.load(id: key)
            if !firstTake, grid == nil, let data = photo?.imageData, !data.isEmpty, let made = LatentGrid(imageData: data) {
                grid = made; try? LatentStore.save(made, id: key)               // 1回だけ 作る
            }
            return DevelopingShot(id: key, shotAt: shot.takenAt, opensAt: DevelopingRulesV143.nextOpen(after: shot.takenAt),
                                  tags: photo?.tags ?? [], place: shot.city ?? photo?.locationName, stamp: HomeV134Rules.stamp(shot.takenAt), latent: grid,
                                  firstTake: firstTake)
        }
    }

    /// のこりの 枚数(夜は 撮れない ので 出さない)
    static func remaining(shotCount: Int, now: Date) -> Int { DailyWindow.isNight(now) ? 0 : max(0, TodayFilmRules.frameCount - shotCount) }
}

struct DevelopingHostV145: View {
    let shots: [TodayShot]
    var onClose: () -> Void
    var onShoot: () -> Void
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @State private var built: [DevelopingShot]?

    var body: some View {
        Group {
            if let built {
                DevelopingView(shots: built, remaining: DevelopingBuilderV145.remaining(shotCount: built.count, now: Date()), onShoot: onShoot, onClose: onClose, handle: UserProfile.current(from: profiles)?.username ?? "")
            } else { Color.black.ignoresSafeArea() }
        }
        .task { if built == nil { built = DevelopingBuilderV145.build(shots, context: context) } }
    }
}
