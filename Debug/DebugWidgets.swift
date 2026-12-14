#if DEBUG
import SwiftUI
import CoreImage
import WidgetKit

/// DEBUG:ウィジェットを アプリの 中で 本物の 大きさで 並べて 見る(iPhone 16 ・ 幅 393 の 大きさ)。
/// `-debugRoute widgets -debugWPart small|mid|midempty|large|lock|tinted -debugWShots 1 -debugWHour 22 -debugWPhotos 3 -debugWEmpty YES`
/// 実際の ウィジェットと 同じ View を 使う(画像は App Group の w/ に 書く)。tinted = iOS 26 の 色つき / クリアの ホーム画面(accented)の 近似。
struct DebugWidgetsView: View {
    private let d = UserDefaults.standard
    /// iPhone 16(393 × 852)の ウィジェットの 大きさ
    enum Size {
        static let small = CGSize(width: 170, height: 170)
        static let medium = CGSize(width: 364, height: 170)
        static let large = CGSize(width: 364, height: 382)
        static let circular = CGSize(width: 76, height: 76)
        static let rect = CGSize(width: 172, height: 76)
        static let radius: CGFloat = 22
    }

    var body: some View {
        let hour = d.object(forKey: "debugWHour") == nil ? 14 : d.integer(forKey: "debugWHour")
        let shots = d.integer(forKey: "debugWShots")
        let now = Calendar.current.date(bySettingHour: hour, minute: 40, second: 0, of: Date()) ?? Date()
        let snap = Self.snapshot(shots: shots, now: now, empty: d.bool(forKey: "debugWEmpty"))
        let m = WidgetModel.make(snap, now: now, filmShots: nil)
        let part = d.string(forKey: "debugWPart") ?? "small"
        let e = LattagEntry(date: now, model: m, hourIndex: d.integer(forKey: "debugWIndex"))
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: "\(part) ・ shots \(shots) ・ \(hour):40").font(.caption.monospaced()).foregroundStyle(.white.opacity(0.6))
                switch part {
                case "mid":
                    widget(Size.medium, WColor.ground) { LattagFriendsView(model: m) }
                    widget(Size.medium, WColor.ground, margins: false) { LattagYesterdayView(model: m) }
                    widget(Size.medium, WColor.ground, margins: false) { LattagTripView(trip: m.trip ?? Self.trip) }
                case "midempty":
                    widget(Size.medium, WColor.ground) { LattagFriendsView(model: m) }
                    widget(Size.medium, WColor.ground, margins: false) { LattagTripEmpty() }
                case "large":
                    widget(Size.large, WColor.ground) { LattagBoardView(model: m) }
                case "lock":
                    lockScreen(m)
                case "tinted":
                    // iOS 26 の 色つき / クリア:地を 外し、色を 1つに(アクセントの 所は 実機では 色が つく)
                    HStack(spacing: 14) {
                        widget(Size.small, nil, mode: .accented) { LattagLensView(model: m) }
                        widget(Size.small, nil, mode: .accented) { LattagUntil9View(model: m) }
                    }
                    // 写真の ウィジェットは のせない:実機では `.desaturated` で 白黒に なるが、この 近似(全部 白)では 白い 面に 見えて しまう
                    widget(Size.medium, nil, mode: .accented) { LattagFriendsView(model: m) }
                    widget(Size.medium, nil, mode: .accented, margins: false) { LattagTripEmpty() }
                default:
                    HStack(spacing: 14) {
                        widget(Size.small, WColor.ground) { LattagLensView(model: m) }
                        widget(Size.small, LattagUntil9View.ground(m.part)) { LattagUntil9View(model: m) }
                    }
                    HStack(spacing: 14) {
                        widget(Size.small, WColor.ground, margins: false) { LattagFriendView(entry: e) }
                        widget(Size.small, WColor.ground, margins: false) { LattagFriendView(entry: LattagEntry(date: now, model: WidgetModel.make(Self.snapshot(shots: 0, now: now), now: now), hourIndex: 0)) }
                    }
                }
            }
            .padding(.horizontal, 14.5).padding(.vertical, 16)
        }
        .background(wallpaper(tinted: part == "tinted").ignoresSafeArea())
    }

    /// ホーム画面の 壁紙(色の 面)
    private func wallpaper(tinted: Bool) -> some View {
        LinearGradient(colors: tinted ? [Color(hex6: 0x3B4A2A), Color(hex6: 0x18200F)] : [Color(hex6: 0x3A4250), Color(hex6: 0x1A1D24)], startPoint: .top, endPoint: .bottom)
    }

    /// 1つの ウィジェット(角丸 22 ・ システムの 余白 16)。`ground` = nil は 地なし(accented)
    @ViewBuilder private func widget<V: View>(_ size: CGSize, _ ground: Color?, mode: WidgetRenderingMode = .fullColor, margins: Bool = true, @ViewBuilder _ v: () -> V) -> some View {
        let shape = RoundedRectangle(cornerRadius: Size.radius, style: .continuous)
        let content = v()
            .padding(margins ? 16 : 0)
            .frame(width: size.width, height: size.height)
            .environment(\.widgetRenderingMode, mode)
        if mode == .fullColor {
            content.background(ground ?? .clear).clipShape(shape)
        } else {
            // accented の 近似:色を 捨てて 白(不透明度は のこる)・ ガラスの 地
            content.brightness(1).saturation(0).opacity(0.92)
                .background(.ultraThinMaterial.opacity(0.9), in: shape)
                .clipShape(shape)
        }
    }

    /// ロック画面(壁紙 + 1行 ・ 円 2つ ・ 長方形)。vibrant の 近似:白 だけ
    private func lockScreen(_ m: WidgetModel) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex6: 0x6B5A50), Color(hex6: 0x2A2326)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 10) {
                LattagLockInlineView(model: m).font(.system(size: 15, weight: .semibold)).frame(width: 257, height: 26).lineLimit(1)
                Text(verbatim: "14:40").font(.system(size: 92, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                HStack(spacing: 12) {
                    LattagLockRingView(model: m).frame(width: Size.circular.width, height: Size.circular.height)
                    LattagLockOpenView(model: m).frame(width: Size.circular.width, height: Size.circular.height)
                    LattagLockRectView(model: m).frame(width: Size.rect.width, height: Size.rect.height)
                }
                HStack(spacing: 12) {
                    LattagLockRectView(model: WidgetModel.make(Self.snapshot(shots: 0, now: m.now, empty: true), now: m.now)).frame(width: Size.rect.width, height: Size.rect.height)
                    LattagLockRectView(model: WidgetModel.make(Self.snapshot(shots: 3, now: m.now, empty: true), now: m.now)).frame(width: Size.rect.width, height: Size.rect.height)
                }
            }
            .foregroundStyle(.white)
            .environment(\.widgetRenderingMode, .vibrant)
            .padding(.top, 24)
        }
        .environment(\.colorScheme, .dark)
        .frame(height: 420)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    static let trip = TripSnap(id: "t", title: "京都 2泊3日", sub: "11/19 THU・3人", day: 2, count: 12, total: 23, passNo: 4065, filled: Array(0..<12), cover: "dbg_d.jpg")

    static func snapshot(shots: Int, now: Date, empty: Bool = false) -> WidgetSnapshot {
        func save(_ key: String, _ name: String) -> String {
            if let img = SampleData.photo(key), let url = LattagShared.imageURL(name) {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? img.jpegData(compressionQuality: 0.7)?.write(to: url)
            }
            return name
        }
        /// 本番の 書き手と 同じく、自分の こま ・ ロック中の 見本は ぼかした 画像(`.blur(120)`)だけ
        func saveBlur(_ key: String, _ name: String) -> String {
            if let img = SampleData.photo(key), let ci = CIImage(image: img), let url = LattagShared.imageURL(name) {
                let out = ci.clampedToExtent().applyingGaussianBlur(sigma: 24).cropped(to: ci.extent)
                if let cg = CIContext().createCGImage(out, from: ci.extent) {
                    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? UIImage(cgImage: cg).jpegData(compressionQuality: 0.7)?.write(to: url)
                }
            }
            return name
        }
        let a = save("a", "dbg_a.jpg"), b = save("b", "dbg_b.jpg"), dd = save("d", "dbg_d.jpg"), f = save("f", "dbg_f.jpg")
        let sa = saveBlur("a", "dbg_sa.jpg"), sb = saveBlur("b", "dbg_sb.jpg"), sc = saveBlur("c", "dbg_sc.jpg")
        let friends = empty ? [] : [("れな", "れ", "C8F25A", 3), ("あや", "あ", "9ED8FF", 2), ("そら", "そ", "EE5E9C", 0), ("かい", "か", "F4B942", 1)].map { n, i, col, s in
            FriendRing(uid: n, name: n, initial: i, colorHex: col, shotsToday: s, avatar: nil)
        }
        let cal = Calendar.current
        let key = LaterDay.key(for: now)
        let photos = [YPhoto(uid: "れな", name: "れな", time: "21:12", tag: "夕焼け", thumb: a), YPhoto(uid: "あや", name: "あや", time: "17:05", tag: "おやつ", thumb: b),
                      YPhoto(uid: "そら", name: "そら", time: "12:40", tag: nil, thumb: dd), YPhoto(uid: "かい", name: "かい", time: "19:02", tag: nil, thumb: f)]
        let count = max(1, UserDefaults.standard.object(forKey: "debugWPhotos") == nil ? 4 : UserDefaults.standard.integer(forKey: "debugWPhotos"))
        return WidgetSnapshot(dayKey: key, writtenAt: now, shots: shots, limit: 3,
                              shotTimes: (0..<shots).map { cal.date(byAdding: .minute, value: -60 * ($0 + 1), to: now) ?? now },
                              shotBlurs: [sa, sb, sc].prefix(shots).map { $0 },
                              friends: friends, today: nil,
                              yesterday: empty ? nil : DaySummary(dayKey: key, people: 4, count: 11, tag: "夕焼け", names: ["れな", "あや", "そら", "かい"]),
                              yesterdayPhotos: shots > 0 && !empty ? Array(photos.prefix(count)) : [],
                              lockedPreviews: [sc], trip: nil, next: nil, myRecordName: nil, myName: "ゆい")
    }
}

/// DEBUG:ライブ アクティビティ(`-debugRoute live -debugLPart lock|island|small`)。ロック画面は 幅 364 ・ 島は 本物の 大きさ
struct DebugLiveView: View {
    var body: some View {
        let now = Date()
        let a = DebugWidgetsView.snapshot(shots: 2, now: now)
        let night = LiveState(phase: .film, shotsTaken: 2, endsAt: now.addingTimeInterval(20 * 60 + 14), frameThumbs: a.shotBlurs, friendCount: 1, devPercent: 92)
        var last = night; last.phase = .lastCall; last.endsAt = now.addingTimeInterval(8 * 60 + 42)
        var morning = night; morning.phase = .opening; morning.endsAt = now.addingTimeInterval(29 * 60 + 46)
        var waiting = night; waiting.phase = .waiting; waiting.shotsTaken = 3; waiting.frameThumbs = DebugWidgetsView.snapshot(shots: 3, now: now).shotBlurs
        waiting.endsAt = now.addingTimeInterval(14 * 60 + 11 + 8 * 3600); waiting.shotAt = now.addingTimeInterval(-10 * 3600)
        var morningAfter = morning; morningAfter.endsAt = now.addingTimeInterval(-60)          // F-F-03:朝の 部の 9:00 すぎ(ロック画面も 待つ形と 同じ)
        let part = UserDefaults.standard.string(forKey: "debugLPart") ?? "lock"
        return ScrollView {
            VStack(spacing: 12) {
                if part == "island" {
                    island(night, label: "film"); island(last, label: "last"); island(waiting, label: "wait"); island(morningAfter, label: "9:00+", opened: true)
                    HStack(spacing: 10) { minimal(night); minimal(last); minimal(waiting) }
                    expanded(night)
                    expanded(waiting)
                    expandedOpened
                } else if part == "small" {
                    HStack(spacing: 10) { watch(night); watch(last) }
                    HStack(spacing: 10) { watch(waiting); watch(morningAfter, stale: true) }
                } else {
                    card { LiveWaitingView(s: waiting) }
                    card { LiveWaitingView(s: morningAfter, stale: LattagLiveCopy.showsOpened(phase: morningAfter.phase, isStale: LattagLiveCopy.isStale(contextStale: false, endsAt: morningAfter.endsAt, now: now))) }
                    card { LiveFilmView(s: night) }
                    card { LiveLastCallView(s: last) }
                    card { LiveOpeningView(s: morning) }
                }
            }
            .padding(.horizontal, 14.5).padding(.vertical, 16)
        }
        .background(LinearGradient(colors: [Color(hex6: 0x4A3F3A), Color(hex6: 0x1E1A18)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    /// ロック画面の カード(幅 364 ・ 高さは 中身 ・ 最大 160)
    private func card<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        v().frame(width: 364).frame(maxHeight: 160).background(Color.black.opacity(0.86))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .environment(\.colorScheme, .dark)
    }

    /// 島(小さな 形):左 + カメラ(126)+ 右 ・ 高さ 37
    private func island(_ s: LiveState, label: String, opened: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: label).font(.caption2.monospaced()).foregroundStyle(.white.opacity(0.6)).frame(width: 44, alignment: .leading)
            HStack(spacing: 0) {
                WMark(style: .glyph(WColor.lime), size: 20).padding(.leading, 12)
                Spacer(minLength: 126)
                LiveCompactTrailing(s: s, opened: opened, tint: s.phase == .lastCall ? WColor.lime : .white).padding(.trailing, 12)
            }
            .frame(height: 37).background(Color.black, in: Capsule())
            .fixedSize()
        }
    }

    private func minimal(_ s: LiveState) -> some View {
        Group {
            if s.phase == .film || s.phase == .lastCall {
                Text(verbatim: "\(max(0, 3 - s.shotsTaken))").font(WFont.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(s.phase == .lastCall ? WColor.lime : .white)
            } else { WMark(style: .glyph(WColor.lime), size: 18) }
        }
        .frame(width: 37, height: 37).background(Color.black, in: Circle())
    }

    /// 広げた 島(幅 371 ・ 角 44)。上の まんなかは カメラ
    private func expanded(_ s: LiveState) -> some View {
        VStack(spacing: 8) {
            HStack { LiveIslandLeading(); Spacer(minLength: 130); LiveIslandTrailing(s: s, opened: false) }
            LiveIslandBottom(s: s)
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 18)
        .frame(width: 371).background(Color.black).clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
        .overlay(alignment: .top) { Capsule().fill(Color(white: 0.08)).frame(width: 126, height: 37).padding(.top, 11) }
    }

    /// F-F-03:Dynamic Island(広げた 形)の 9:00 すぎ の 見本
    private var expandedOpened: some View {
        VStack(spacing: 8) {
            HStack { LiveIslandLeading(); Spacer(minLength: 130) }
            LiveIslandOpenedBottom()
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 18)
        .frame(width: 371).background(Color.black).clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
        .overlay(alignment: .top) { Capsule().fill(Color(white: 0.08)).frame(width: 126, height: 37).padding(.top, 11) }
    }

    /// Apple Watch の スマートスタック(小さな 形 ・ 約 170 × 84)
    private func watch(_ s: LiveState, stale: Bool = false) -> some View {
        LiveSmallView(s: s, stale: stale).frame(width: 170, height: 84).background(Color(white: 0.12)).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
#endif
