#if DEBUG
import SwiftUI
import WidgetKit

/// DEBUG:ウィジェットを アプリの 中で 並べて 見る(`-debugRoute widgets -debugWShots 1 -debugWHour 22`)。
/// 実際の ウィジェットと 同じ View を 使う(画像は App Group の w/ に 書く)。
struct DebugWidgetsView: View {
    private let d = UserDefaults.standard
    var body: some View {
        let hour = d.object(forKey: "debugWHour") == nil ? 14 : d.integer(forKey: "debugWHour")
        let shots = d.integer(forKey: "debugWShots")
        let now = Calendar.current.date(bySettingHour: hour, minute: 40, second: 0, of: Date()) ?? Date()
        let snap = Self.snapshot(shots: shots, now: now)
        let m = WidgetModel.make(snap, now: now, filmShots: nil)
        let part = d.string(forKey: "debugWPart") ?? "all"
        let e = LattagEntry(date: now, model: m, hourIndex: d.integer(forKey: "debugWIndex"))
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("shots \(shots) ・ \(hour):40").font(.caption).foregroundStyle(.white)
                if part == "all" || part == "small" { HStack(spacing: 14) {
                    box(158, 158, WColor.ground) { LattagLensView(model: m) }
                    box(158, 158, m.part == .evening ? WColor.ground : WColor.lime) { LattagUntil9View(model: m) }
                } }
                if part == "all" || part == "small" { HStack(spacing: 14) {
                    box(158, 158, WColor.ground) { LattagFriendView(entry: e) }
                } }
                if part == "all" || part == "mid" {
                box(338, 158, WColor.ground) { LattagFriendsView(model: m) }
                box(338, 158, WColor.ground) { LattagYesterdayView(model: m) }
                box(338, 158, WColor.ground) { LattagTripView(trip: m.trip ?? TripSnap(id: "t", title: "京都 2泊3日", sub: "11/19 THU ・ 3人", day: 2, count: 12, total: 23, passNo: 4065, filled: Array(0..<12), cover: "dbg_a.jpg")) }
                box(338, 354, WColor.ground) { LattagBoardView(model: m) }
                }
                if part == "all" || part == "lock" { ZStack {
                    LinearGradient(colors: [Color(hex6: 0x6B5A50), Color(hex6: 0x2A2326)], startPoint: .top, endPoint: .bottom)
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            LattagLockRingView(model: m).frame(width: 76, height: 76).clipShape(Circle())
                            LattagLockOpenView(model: m).frame(width: 76, height: 76).clipShape(Circle())
                        }
                        LattagLockRectView(model: m).frame(width: 172, height: 76).padding(8).background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
                        LattagLockInlineView(model: m).font(.system(size: 15)).foregroundStyle(.white)
                    }.foregroundStyle(.white).padding(16)
                }.clipShape(RoundedRectangle(cornerRadius: 24)) }
            }.padding(16)
        }
        .background(Color(hex6: 0x1C1C1E).ignoresSafeArea())
    }

    private func box<V: View>(_ w: CGFloat, _ h: CGFloat, _ bg: Color, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(width: w, height: h).background(bg).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    static func snapshot(shots: Int, now: Date) -> WidgetSnapshot {
        func save(_ key: String, _ name: String) -> String {
            if let img = SampleData.photo(key), let url = LattagShared.imageURL(name) {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? img.jpegData(compressionQuality: 0.7)?.write(to: url)
            }
            return name
        }
        let a = save("a", "dbg_a.jpg"), b = save("b", "dbg_b.jpg"), c = save("c", "dbg_c.jpg")
        let friends = [("れな", "れ", "C8F25A", 3), ("あや", "あ", "9ED8FF", 2), ("そら", "そ", "EE5E9C", 0), ("かい", "か", "F4B942", 1)].map { n, i, col, s in
            FriendRing(uid: n, name: n, initial: i, colorHex: col, shotsToday: s, avatar: nil)
        }
        let cal = Calendar.current
        let key = LaterDay.key(for: now)
        return WidgetSnapshot(dayKey: key, writtenAt: now, shots: shots, limit: 3,
                              shotTimes: (0..<shots).map { cal.date(byAdding: .minute, value: -60 * ($0 + 1), to: now) ?? now },
                              shotBlurs: [a, b, c].prefix(shots).map { $0 },
                              friends: friends, today: nil,
                              yesterday: DaySummary(dayKey: key, people: 4, count: 11, tag: "夕焼け", names: ["れな", "あや", "そら", "かい"]),
                              yesterdayPhotos: shots > 0 ? [YPhoto(uid: "れな", name: "れな", time: "21:12", tag: "夕焼け", thumb: a), YPhoto(uid: "あや", name: "あや", time: "17:05", tag: "おやつ", thumb: b)] : [],
                              lockedPreviews: [c], trip: nil, next: nil, myRecordName: nil, myName: "ゆい")
    }
}

/// DEBUG:ライブ アクティビティの 3つの 形(`-debugRoute live`)
struct DebugLiveView: View {
    var body: some View {
        let now = Date()
        let a = DebugWidgetsView.snapshot(shots: 2, now: now)
        let night = LiveState(phase: .film, shotsTaken: 2, endsAt: now.addingTimeInterval(20 * 60 + 14), frameThumbs: a.shotBlurs, friendCount: 1, devPercent: 92)
        var last = night; last.phase = .lastCall; last.endsAt = now.addingTimeInterval(8 * 60 + 42)
        var morning = night; morning.phase = .opening; morning.endsAt = now.addingTimeInterval(29 * 60 + 46)
        var waiting = night; waiting.phase = .waiting; waiting.shotsTaken = 3; waiting.endsAt = now.addingTimeInterval(14 * 60 + 11); waiting.shotAt = now.addingTimeInterval(-10 * 3600)
        var morningAfter = morning; morningAfter.endsAt = now.addingTimeInterval(-60)          // F-F-03:朝の 部の 9:00 すぎ(ロック画面も 待つ形と 同じ)
        return ScrollView {
            VStack(spacing: 14) {
                card(Color(hex6: 0x0E0E10)) { LiveWaitingView(s: waiting) }
                card(Color(hex6: 0x0E0E10)) { LiveWaitingView(s: waiting, stale: true) }
                card(Color(hex6: 0x0E0E10)) { LiveWaitingView(s: morningAfter, stale: LattagLiveCopy.showsOpened(phase: morningAfter.phase, isStale: LattagLiveCopy.isStale(contextStale: false, endsAt: morningAfter.endsAt, now: now))) }
                islandOpened
                card(Color.black.opacity(0.9)) { LiveFilmView(s: night) }
                card(WColor.lime) { LiveLastCallView(s: last) }
                card(Color.black.opacity(0.9)) { LiveOpeningView(s: morning) }
            }.padding(16)
        }.background(Color(hex6: 0x4A3F3A).ignoresSafeArea())
    }
    /// F-F-03:Dynamic Island(広げた 形)の 9:00 すぎ の 見本。左に レンズ・まん中に 字・下に 撮る
    private var islandOpened: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) { WLiveLens(size: 30); LiveIslandOpenedCenter(); Spacer(minLength: 0) }
            LiveIslandOpenedBottom()
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .frame(width: 362).background(Color.black).clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
    }
    private func card<V: View>(_ bg: Color, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(width: 362, height: bg == Color(hex6: 0x0E0E10) ? 118 : 160).background(bg).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
#endif
