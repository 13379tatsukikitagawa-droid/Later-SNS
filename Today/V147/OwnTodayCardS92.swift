import SwiftUI

// 段階92:自分の プロフィールの「今日の写真」。友だちの カード(FriendTodayCardS92)と 同じ 形(TodayCardRowS92)。
// F-E-05:自分の 今日の 写真も 9:00 までは 現像中(OwnReveal.developing ・ DevelopingHostV145 は 気配 だけ)。
// なので 写真は 1回 だけ 強く ぼかした 小さな 絵 + 時刻 ・「9:00にひらく」の のこり ・ 枚数 ・ 場所 / ひとこと。押すと 現像中の 画面。
// 撮って いない 日は 静かな 1行 + 白い［撮る］(夜は 出さない)。

enum OwnTodayRulesS92 {
    /// F-E-05 の 決まりを 守る(今日の 自分の 写真を ぼかさずに 出すなら true)。決めるのは 持ち主(今は 守る)
    static let showsUnblurred = false

    struct Shot: Identifiable {
        let id: String
        var image: UIImage?
        var captured: Date
        var caption: String?
        var place: String?
        var isVideo = false
    }

    /// 今の 窓(昼 = 今日の 9:00〜24:00 ・ 夜 = 前の 日)で 撮った 自分の 写真(新しい 順 ・ 3枚 まで)
    static func todayShots(_ photos: [LaterPhoto], now: Date, calendar: Calendar = .current) -> [LaterPhoto] {
        let w = DailyWindow.latest(for: now, calendar: calendar)
        return Array(photos.filter { $0.captureDate >= w.open && $0.captureDate < w.close && $0.captureDate <= now }
            .sorted { $0.captureDate > $1.captureDate }.prefix(3))
    }
    /// 今日の 写真が ひらく 時刻(窓の 次の 日の 9:00)
    static func revealAt(now: Date, calendar: Calendar = .current) -> Date {
        let w = DailyWindow.latest(for: now, calendar: calendar)
        return calendar.date(byAdding: .day, value: 1, to: w.open) ?? w.close
    }
    /// 撮って いない 日に［撮る］を 出すか(夜は 撮れない)
    static func showsShoot(now: Date, calendar: Calendar = .current) -> Bool { !DailyWindow.isNight(now, calendar: calendar) }
    /// 右の 下の 1行:ひとこと → 場所(どちらも 無ければ 空)
    static func detail(_ s: Shot) -> String {
        [s.caption, s.place].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ・ ")
    }
    /// 小さな 絵 → 現像中の ぼかし(1回 だけ 作って キャッシュ ・ 顔も 字も 読めない)
    static func veil(id: String, _ img: UIImage) -> UIImage {
        let side = max(1, max(img.size.width, img.size.height))
        return V64Images.blurred(key: "ownToday-\(id)", source: img, maxPixel: 96, radius: side * 0.12 * UIGraphicsImageRendererFormat.preferred().scale, saturation: 0.7)
    }

    static func shots(_ photos: [LaterPhoto], now: Date) -> [Shot] {
        #if DEBUG
        if let n = UserDefaults.standard.string(forKey: "debugOwnToday").flatMap(Int.init) {
            return (0..<min(3, n)).map { i in
                Shot(id: "dbg-own-\(i)", image: SampleData.iconSample(["b", "e", "a"][i]), captured: now.addingTimeInterval(-Double(i + 1) * 2600),
                     caption: i == 0 ? "ひるやすみ" : nil, place: "代々木公園")
            }
        }
        #endif
        return todayShots(photos, now: now).map {
            Shot(id: $0.id.uuidString, image: V64Images.image(key: "pc\($0.id)", data: $0.imageData, maxPixel: 360), captured: $0.captureDate,
                 caption: $0.caption, place: $0.locationName, isVideo: $0.videoFileName != nil)
        }
    }
}

struct OwnTodayCardS92: View {
    let shots: [OwnTodayRulesS92.Shot]
    var now = Date()
    /// 現像中の 画面(0枚 なら Home が 撮影へ)
    var onDevelop: () -> Void

    var body: some View {
        if let latest = shots.first {
            Button { onDevelop() } label: {
                TodayCardRowS92 { thumb(latest) } text: { info(latest) }
            }
            .buttonStyle(.lt(.card, haptic: .sheet))
            .accessibilityLabel(LTCopy.s92TodayTitle)
            .accessibilityValue([HomeV134Rules.clock(latest.captured), String(localized: "9:00にひらく"), LTCopy.s92GridShotsA11y(count: "\(shots.count)")].joined(separator: "。"))
            .accessibilityIdentifier("profile.me.today")
        } else {
            TodayCardEmptyS92(text: LTCopy.s92TodayNone) {
                if OwnTodayRulesS92.showsShoot(now: now) {
                    Button { onDevelop() } label: {
                        Text(LTCopy.s92TodayShoot).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.bg)
                            .padding(.horizontal, 20).frame(height: 44).background(LTColor.ink, in: Capsule())
                    }
                    .buttonStyle(.lt(.button, haptic: .tap))
                    .accessibilityIdentifier("profile.me.today.shoot")
                }
            }
            .accessibilityIdentifier("profile.me.today.none")
        }
    }

    private func thumb(_ s: OwnTodayRulesS92.Shot) -> some View {
        ZStack {
            LTColor.surface3
            if let img = s.image {
                Image(uiImage: OwnTodayRulesS92.showsUnblurred ? img : OwnTodayRulesS92.veil(id: s.id, img)).resizable().scaledToFill()
            }
            if !OwnTodayRulesS92.showsUnblurred {
                Color.black.opacity(0.18)
                Image(systemName: "lock.fill").font(LTFont.fixed(17, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
        }
    }

    @ViewBuilder private func info(_ s: OwnTodayRulesS92.Shot) -> some View {
        Text(HomeV134Rules.clock(s.captured)).font(LTFont.ui(26, weight: .heavy)).foregroundStyle(LTColor.ink).monospacedDigit().lineLimit(1)
        HStack(spacing: 6) {
            Text("9:00にひらく").font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
            LTCountdownText(end: OwnTodayRulesS92.revealAt(now: now))
                .font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        HStack(spacing: 8) {
            Label(LTCopy.s92GridShotsA11y(count: "\(shots.count)"), systemImage: "square.stack.fill")
                .font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink)
                .padding(.horizontal, 9).frame(height: 24).background(Color.white.opacity(0.1), in: Capsule())
            let d = OwnTodayRulesS92.detail(s)
            if !d.isEmpty { Text(d).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1) }
        }
    }
}
