import SwiftUI
import WidgetKit

// v96 B → S116D:小 3種(S1 レンズ ・ S2 9:00 まで ・ S3 友だちの 1枚)。
// システムの 余白(containerBackground + 余白 あり)。写真を 地いっぱいに 出す S3 だけ 余白なしで、字は `wMargins()`。

// MARK: S1 レンズ ・ すぐ撮る

struct LattagLensWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.lens, provider: LattagProvider()) { e in
            LattagLensView(model: e.model).widgetURL(LattagShared.Link.shoot)
                .containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName(LTCopy.s59WidgetLens).description(LTCopy.s59WidgetLensDesc)
        .supportedFamilies([.systemSmall])
    }
}

/// S116D:左上に Lattag の しるし(押すと 撮る)・ 下に「今日撮れるのは、あと」+ 大きな 数 + 24:00 までの 時計。
/// 撮り終えた 日は「今日はここまで」。0:00〜9:00 は 撮れない ので 9:00 までの 時計。
struct LattagLensView: View {
    let model: WidgetModel
    private var done: Bool { model.isDone }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WMark(size: 36)
            Spacer(minLength: 6)
            if model.beforeNine {
                Text(LTCopy.filmLeadNight).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary)
                WTimer(from: model.now, to: model.opensAt).font(WFont.system(size: 30, weight: .bold)).foregroundStyle(WInk.primary)
                Text(model.shots > 0 ? LTCopy.notYetDevelop : LTCopy.filmSubNight).font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            } else if done {
                Text(String(localized: "今日はここまで")).font(WFont.system(size: 17, weight: .bold)).foregroundStyle(WInk.primary).lineLimit(1).minimumScaleFactor(0.8)
                Text(LTCopy.filmSubShot).font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary).padding(.top, 2)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(LTCopy.filmLeadZero).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary).lineLimit(1).minimumScaleFactor(0.8)
                Text(verbatim: "\(model.remaining)").font(WFont.system(size: 44, weight: .bold)).foregroundStyle(WInk.primary)
                    .contentTransition(.numericText(value: Double(model.remaining)))
                HStack(spacing: 4) {
                    Text(String(localized: "24:00まで"))
                    WTimer(from: model.now, to: model.lightsOutAt)
                }
                .font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetCopy.lensSpeech(model))          // F-F-07:1つの 読み上げ
    }
}

// MARK: S2 9:00 まで(ライム)/ 21:00 から 24:00 まで(黒)

struct LattagUntil9Widget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.until9, provider: LattagProvider(hourly: true)) { e in     // 読み上げの「あと N時間」を 1時間ごとに
            LattagUntil9View(model: e.model).widgetURL(LattagShared.Link.develop)
                .containerBackground(for: .widget) { LattagUntil9View.ground(e.model.part) }     // 段階59 レビュー:地は View と 同じ 決まり(昼 = ライム ・ 夜 = 黒)
        }
        .configurationDisplayName(LTCopy.s59WidgetUntil9).description(LTCopy.s59WidgetUntil9Desc)
        .supportedFamilies([.systemSmall])
    }
}

/// S116D:ひらくまで(小)。上に # と 今日の 3枚 ・ 下に「9:00まで」+ 大きな 時計 + 進みの 線(時計と 同じ 段の 字)。
/// 段階59:ライムの 地の 上の 字 ・ 数字 ・ 枠 ・ 進みは すべて 黒(limeInk)。地と 字の 色は 1か所(`ground` / `ink(for:)`)で 決める。
/// ウィジェット本体 ・ 案内の 見本 ・ DEBUG の 一覧が 同じ 物を 使う。夜(21:00〜24:00)は 黒い 地に 白い 字。
struct LattagUntil9View: View {
    let model: WidgetModel
    /// ライムの 上の 黒(LTColor.limeInk と 同じ)
    static let ink = Color(hex6: 0x0B0D06)
    /// 夜の 地(黒)の 上の 字
    static let nightInk = Color.white
    /// 夜の 地
    static let nightGround = Color(hex6: 0x0E0E10)
    static func ground(_ part: WidgetDayClock.Part) -> Color { part == .evening ? nightGround : WColor.lime }
    static func ink(for part: WidgetDayClock.Part) -> Color { part == .evening ? nightInk : ink }
    /// S116D:スタンバイ ・ tinted で 地(ライム)が 外れた 時は 黒い 字が 見えなく なる ので 白
    @Environment(\.showsWidgetContainerBackground) private var showsGround
    private var ink: Color { showsGround ? Self.ink(for: model.part) : Self.nightInk }
    private var night: Bool { model.part == .evening }
    private var target: Date { night ? model.lightsOutAt : model.opensAt }
    private var progress: Double {
        let total: Double = 24 * 3600
        return min(1, max(0.03, 1 - target.timeIntervalSince(model.now) / total))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                WMark(style: night ? .tile : .glyph(ink), size: 26)
                Spacer(minLength: 0)
                WFrames(taken: model.shots, limit: model.limit, ink: ink, w: 9, h: 13)
            }
            Spacer(minLength: 4)
            Text(night ? String(localized: "24:00まで") : LTCopy.filmLeadShot).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(ink.opacity(0.7))
            WTimer(from: model.now, to: target)
                .font(WFont.system(size: 34, weight: .bold)).foregroundStyle(ink).widgetAccentable()
            WProgressBar(value: progress, fill: ink, track: ink.opacity(0.18)).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetCopy.until9Speech(model))          // F-F-07:1つの 読み上げ
    }
}

// MARK: S3 友だちの 1枚

struct LattagFriendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.friendPhoto, provider: LattagProvider(hourly: true)) { e in
            LattagFriendView(entry: e)
                .containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName(LTCopy.s59WidgetFriend).description(LTCopy.s59WidgetFriendDesc)
        .supportedFamilies([.systemSmall]).contentMarginsDisabled()       // 写真を 地いっぱいに(字は wMargins)
    }
}

/// S116D:ひらいた 後は 写真 1枚を 地いっぱいに(写真 ウィジェットと 同じ)+ 左下に 名前と 時刻。かたむけない ・ 台紙なし。
/// ロック中は 1回 ぼかした 画像 + まんなかに 鍵と 1行(F-F-05:撮った 友だちは 数で なく 同じ 形の 顔の 丸)。
struct LattagFriendView: View {
    let entry: LattagEntry
    private var m: WidgetModel { entry.model }
    var body: some View {
        if m.beforeNine || !m.unlocked || m.yesterdayPhotos.isEmpty {
            locked.widgetURL(m.unlocked ? LattagShared.Link.friends : m.openTarget)
                .accessibilityElement(children: .ignore).accessibilityLabel(WidgetCopy.friendLockedSpeech(m))
        } else {
            let list = m.yesterdayPhotos
            let i = ((entry.hourIndex % list.count) + list.count) % list.count
            open(list[i]).widgetURL(LattagShared.Link.yesterday(friend: list[i].uid))
                .accessibilityElement(children: .ignore).accessibilityLabel(WidgetCopy.friendOpenSpeech(name: list[i].name, time: list[i].time))
        }
    }

    private func open(_ p: YPhoto) -> some View {
        ZStack(alignment: .bottomLeading) {
            WPhotoFill(name: p.thumb).privacySensitive()
            WScrim()
            VStack(alignment: .leading, spacing: 1) {
                Text(p.name).font(WFont.system(size: 15, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                if !p.time.isEmpty {
                    Text(LTCopy.s54ShotAt(time: p.time)).font(WFont.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                }
            }
            .privacySensitive()
            .wMargins()
        }
    }

    private var locked: some View {
        ZStack {
            WPhotoFill(name: m.lockedPreviews.first, blur: 8)
            Color.black.opacity(0.32)
            VStack(spacing: 10) {
                WLockBadge(size: 36)
                // F-F-05:「1枚撮るとひらく」は 撮って いなくて ひらく 写真が ある 時 だけ。撮った 友だちは 数で なく 同じ 形の 顔の 丸
                Text(WidgetCopy.text(WidgetCopy.openLine(m))).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.9)
                if let f = m.friends.first(where: { $0.shotsToday > 0 }) { WFaceStack(front: f, tint: WColor.hex(f.colorHex), size: 22, edge: .black.opacity(0.45)) }
            }
            .wMargins()
        }
    }
}
