import SwiftUI
import WidgetKit
import AppIntents

// v96 C → S116D:中 ・ 大(M1 友だち / M2 きのう / M3 Trip / L1 ボード)。
// 写真は 地いっぱい か 角丸 12 の 枠に まっすぐ(かたむけない ・ 台紙 ・ テープ ・ 影なし)。字は SF Pro の 段だけ。

/// きのうの 人(ひらいた 後は 本物の サムネ ・ ロック中は 1回 ぼかした 画像)
private struct WPerson {
    let name: String
    let time: String
    let thumb: String?
}

private func wPeople(_ m: WidgetModel) -> [WPerson] {
    if m.unlocked && !m.yesterdayPhotos.isEmpty { return m.yesterdayPhotos.map { WPerson(name: $0.name, time: $0.time, thumb: $0.thumb) } }
    // F-F-05:のせて いない 友だちの 名前で 埋めない(きのうの 名前が なければ 0枚)
    let names = m.yesterday?.names ?? []
    return names.prefix(5).enumerated().map { i, n in WPerson(name: n, time: "", thumb: m.lockedPreviews[safeW: i] ?? m.lockedPreviews.first) }
}

/// 中 ・ 大の 頭(しるし + 小さな 見出し)
private struct WHeader: View {
    var title: String
    var body: some View {
        HStack(spacing: 6) {
            WMark(size: 18)
            Text(title).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary).lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

// MARK: M1 友だち

struct LattagFriendsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.friends, provider: LattagProvider()) { e in
            LattagFriendsView(model: e.model).widgetURL(LattagShared.Link.friends)
                .containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName(LTCopy.s59WidgetFriends).description(LTCopy.s59WidgetFriendsDesc)
        .supportedFamilies([.systemMedium])
    }
}

/// S116D:頭 ・ 撮った 友だち(顔の 丸 + 名前)・ ひらく 条件 ・ 下に 9:00 までの 時計。
struct LattagFriendsView: View {
    let model: WidgetModel
    private var nextLine: String { model.beforeNine ? WidgetCopy.text(.beforeNine) : LTCopy.s54WidgetToday }
    var body: some View {
        // F-F-05:撮った 人 だけ(まだの 人は 名指し しない)。顔は 人数に よらず 同じ 形の WFaceStack(丸の 数で 人数が わからない)
        let first = model.friends.first { $0.shotsToday > 0 }
        VStack(alignment: .leading, spacing: 0) {
            WHeader(title: LTCopy.s59WidgetFriends)
            Spacer(minLength: 6)
            if model.friends.isEmpty {
                Text(String(localized: "友だちを招待すると、ここにならびます")).font(WFont.system(size: 15, weight: .semibold)).foregroundStyle(WInk.primary).lineLimit(2)
            } else if let f = first {
                HStack(spacing: 12) {
                    WFaceStack(front: f, tint: WColor.hex(f.colorHex), size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "\(f.name)が撮った")).font(WFont.system(size: 17, weight: .bold)).foregroundStyle(WInk.primary).lineLimit(1).minimumScaleFactor(0.8)
                            .privacySensitive()
                        Text(nextLine).font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary).lineLimit(2)
                    }
                }
            } else {
                Text(String(localized: "まだだれも撮っていない")).font(WFont.system(size: 17, weight: .bold)).foregroundStyle(WInk.primary).lineLimit(1)
                Text(nextLine).font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary).lineLimit(2).padding(.top, 2)
            }
            Spacer(minLength: 6)
            HStack(alignment: .firstTextBaseline) {
                Text(LTCopy.filmLeadShot).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary)
                Spacer(minLength: 8)
                WTimer(from: model.now, to: model.opensAt).font(WFont.system(size: 17, weight: .semibold)).foregroundStyle(WInk.primary)
                    .frame(maxWidth: 110, alignment: .trailing)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: M2 きのう

struct LattagYesterdayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.yesterday, provider: LattagProvider()) { e in
            LattagYesterdayView(model: e.model).widgetURL(LattagYesterdayView.locked(e.model) ? e.model.openTarget : LattagShared.Link.yesterday())
                .containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName("きのう").description(Text(LTCopy.s54WidgetYesterdayDesc))
        .supportedFamilies([.systemMedium]).contentMarginsDisabled()       // 写真を 地いっぱいに(字は wMargins)
    }
}

/// S116D:友だちが「のせた」きのうの 写真を 地いっぱいに +「◯◯のきのう」+「11時間48分 見ないで待った」。ロック中は ぼかし + 鍵 + 1行
struct LattagYesterdayView: View {
    let model: WidgetModel
    static func locked(_ m: WidgetModel) -> Bool { !(m.unlocked && !m.yesterdayPhotos.isEmpty) }
    /// "21:12" → 翌朝 9:00 までの 時間("11時間48分")
    static func waited(_ hm: String) -> String? {
        let p = hm.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return nil }
        let mins = ((9 * 60 - (p[0] * 60 + p[1])) % 1440 + 1440) % 1440
        return LTCopy.remaining(TimeInterval(mins * 60))      // 段階54:「19時間18分」(アプリと 同じ 書き方)
    }
    var body: some View {
        let ppl = wPeople(model)
        let locked = Self.locked(model)
        let first = ppl.first
        ZStack {
            WPhotoFill(name: first?.thumb, blur: locked ? 10 : 0).privacySensitive()
            if locked { Color.black.opacity(0.34) } else { WScrim(strength: 0.62) }
            if locked {
                VStack(spacing: 8) {
                    WLockBadge(size: 34)
                    Text(WidgetCopy.text(WidgetCopy.openLine(model))).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    WMark(size: 18)
                    Text(LTCopy.s54WidgetYesterdayLine).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
                if !locked, let f = first {
                    Text(String(localized: "\(f.name)のきのう")).font(WFont.system(size: 17, weight: .bold)).foregroundStyle(.white).lineLimit(1).privacySensitive()
                    if let w = Self.waited(f.time) {
                        HStack(spacing: 4) {
                            Text(w).foregroundStyle(.white)
                            Text(String(localized: "見ないで待った")).foregroundStyle(.white.opacity(0.8))
                        }
                        .font(WFont.system(size: 12, weight: .semibold)).lineLimit(1).padding(.top, 1)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .wMargins()
        }
    }
}

// MARK: M3 Trip

struct LattagTripWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.trip, provider: LattagProvider()) { e in
            Group {
                if let t = e.model.trip { LattagTripView(trip: t).widgetURL(LattagShared.Link.trip(t.id)) }
                else { LattagTripEmpty().widgetURL(LattagShared.Link.friends) }
            }.containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName("Trip").description(LTCopy.s59WidgetTripDesc)
        .supportedFamilies([.systemMedium]).contentMarginsDisabled()       // 表紙を 地いっぱいに(字は wMargins)
    }
}

struct LattagTripEmpty: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WHeader(title: "Trip")
            Spacer(minLength: 6)
            Text(LTCopy.s59WidgetTripEmpty).font(WFont.system(size: 15, weight: .semibold)).foregroundStyle(WInk.primary).lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .wMargins()
    }
}

/// S116D:左に 表紙(地いっぱい)・ 右に DAY ・ 題 ・ 日付 ・ 大きな 枚数 + 今日の こま(撮った = ライム)。搭乗券の 飾り(穴 ・ No. ・ 帯)は やめた
struct LattagTripView: View {
    let trip: TripSnap
    var body: some View {
        HStack(spacing: 0) {
            WPhotoFill(name: trip.cover).frame(width: 140).privacySensitive()
            VStack(alignment: .leading, spacing: 0) {
                // 段階59 レビュー:中身の 字は 12pt 以上(縮めない)
                Text(verbatim: "Trip · DAY \(trip.day)").font(WFont.system(size: 12, weight: .semibold)).foregroundStyle(WInk.secondary).lineLimit(1)
                Text(trip.title).font(WFont.system(size: 20, weight: .bold)).foregroundStyle(WInk.primary).lineLimit(2).padding(.top, 3)
                Text(trip.sub).font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary).lineLimit(1).padding(.top, 2)
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: "\(trip.count)").font(WFont.system(size: 28, weight: .bold)).foregroundStyle(WInk.primary)
                        .contentTransition(.numericText(value: Double(trip.count)))
                    Text(LTCopy.s59WidgetTripCount(total: "\(trip.total)")).font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary).lineLimit(1)
                }
                cells.padding(.top, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .wMargins()
        }
    }

    /// 今日の こま(撮った 所 = ライム ・ まだ = うすい)
    private var cells: some View {
        let n = max(1, trip.total)
        let filled = Set(trip.filled)
        return HStack(spacing: 2) {
            ForEach(Array(0..<n), id: \.self) { i in
                Capsule().fill(filled.contains(i) ? WColor.lime : WInk.fill).frame(height: 6)
            }
        }
        .widgetAccentable()
        .accessibilityHidden(true)
    }
}

// MARK: L1 ボード

struct LattagBoardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.board, provider: LattagProvider()) { e in
            LattagBoardView(model: e.model).widgetURL(LattagShared.Link.shoot)
                .containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName(LTCopy.s59WidgetBoard).description(LTCopy.s59WidgetBoardDesc)
        .supportedFamilies([.systemLarge])
    }
}

/// S116D:頭(きのうの写真 + 時計)・ 写真の 格子(1〜4枚 ・ 角丸 12)・ 下に「つぎ」の 1行(押すと 撮る)。
/// 写真の 所と 下の 行は 別の 行き先(Link)。
struct LattagBoardView: View {
    let model: WidgetModel
    private var locked: Bool { LattagYesterdayView.locked(model) }
    var body: some View {
        let ppl = Array(wPeople(model).prefix(4))
        VStack(alignment: .leading, spacing: 12) {
            header
            Link(destination: locked ? model.openTarget : LattagShared.Link.yesterday()) {
                grid(ppl)
            }
            Link(destination: model.nextURL) { nextRow }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(LTCopy.s54WidgetYesterdayLine).font(WFont.system(size: 17, weight: .bold)).foregroundStyle(WInk.primary).lineLimit(1)
            Spacer(minLength: 4)
            if locked {
                // 0:00〜9:00 は 9:00 まで(撮れるのは 9:00 から)・ それ 以外は 24:00 まで
                let night = model.part == .lightsOut
                HStack(spacing: 4) {
                    Text(night ? LTCopy.filmLeadNight : String(localized: "24:00まで"))
                    WTimer(from: model.now, to: night ? model.opensAt : model.lightsOutAt)
                }
                .font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary).frame(maxWidth: 170, alignment: .trailing)
            } else {
                Text(String(localized: "きのうがひらいた")).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary)      // F-F-05:人数は 出さない
            }
        }
    }

    @ViewBuilder private func grid(_ ppl: [WPerson]) -> some View {
        ZStack {
            if ppl.isEmpty {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.07))
            } else {
                GeometryReader { g in
                    let s: CGFloat = 6, w = g.size.width, h = g.size.height
                    switch ppl.count {
                    case 1:
                        tile(ppl[0])
                    case 2:
                        HStack(spacing: s) { tile(ppl[0]); tile(ppl[1]) }
                    case 3:
                        HStack(spacing: s) {
                            tile(ppl[0]).frame(width: (w - s) * 0.56)
                            VStack(spacing: s) { tile(ppl[1]); tile(ppl[2]) }
                        }
                    default:
                        VStack(spacing: s) {
                            HStack(spacing: s) { tile(ppl[0]); tile(ppl[1]) }
                            HStack(spacing: s) { tile(ppl[2]); tile(ppl[3]) }
                        }.frame(height: h)
                    }
                }
            }
            if locked || ppl.isEmpty {
                VStack(spacing: 10) {
                    if locked { WLockBadge(size: 40) }
                    Text(WidgetCopy.text(WidgetCopy.openLine(model))).font(WFont.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .multilineTextAlignment(.center).lineLimit(2)
                }
                .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tile(_ p: WPerson) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack(alignment: .bottomLeading) {
            WPhotoFill(name: p.thumb, blur: locked ? 10 : 0)
            if locked { Color.black.opacity(0.3) } else {
                WScrim(strength: 0.55)
                Text(p.name).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1).padding(8)
            }
        }
        .clipShape(shape)
        .privacySensitive()
    }

    private var nextRow: some View {
        let item = model.next
        let night = model.beforeNine
        let title = item?.title ?? (night ? LTCopy.filmSubNight : (model.remaining > 0 ? String(localized: "のこり\(model.remaining)枚・撮る") : String(localized: "今日はここまで")))
        return HStack(spacing: 12) {
            WMark(size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(WFont.system(size: 15, weight: .semibold)).foregroundStyle(WInk.primary).lineLimit(1).minimumScaleFactor(0.8)
                Group {
                    if let sub = item?.sub { Text(sub) }
                    else if night { HStack(spacing: 4) { Text(LTCopy.filmLeadNight); WTimer(from: model.now, to: model.opensAt) } }
                    else if model.remaining == 0 { Text(LTCopy.filmSubShot) }
                    else { HStack(spacing: 4) { Text(String(localized: "24:00まで")); WTimer(from: model.now, to: model.lightsOutAt) } }
                }
                .font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.tertiary)
        }
    }
}
