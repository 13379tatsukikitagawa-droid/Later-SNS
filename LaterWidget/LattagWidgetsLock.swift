import SwiftUI
import WidgetKit

// v96 B → S116D:ロック画面 4種(色は iOS が きめる ・ vibrant)。Apple の 部品(Gauge)で 作る。
// 円 ① のこりの 枚数(容量の 輪)/ 円 ② 9:00 まで(進みの 輪 + 時計)/ 長方形(3行)/ 1行。字は 11pt 以上。

struct LattagLockRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.lockRing, provider: LattagProvider()) { e in
            LattagLockRingView(model: e.model).widgetURL(LattagShared.Link.shoot).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName(LTCopy.s59WidgetCount).description(LTCopy.s59WidgetCountDesc)
        .supportedFamilies([.accessoryCircular])
    }
}

/// のこりの 枚数(バッテリーの 輪と 同じ 形)。0:00〜9:00 は 撮れない ので 輪は 空
struct LattagLockRingView: View {
    let model: WidgetModel
    private var left: Int { model.beforeNine ? 0 : model.remaining }
    var body: some View {
        Gauge(value: Double(left), in: 0...Double(max(1, model.limit))) {
            Text(String(localized: "のこり\(left)"))
        } currentValueLabel: {
            VStack(spacing: -1) {
                Text(verbatim: "\(left)").font(WFont.system(size: 24, weight: .bold, design: .rounded))
                    .contentTransition(.numericText(value: Double(left)))
                Image(systemName: "camera.fill").font(WFont.system(size: 10, weight: .semibold))
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityLabel(LTCopy.s59WidgetCount)
        .accessibilityValue(String(localized: "のこり\(left)枚"))
    }
}

struct LattagLockOpenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.lockOpen, provider: LattagProvider(hourly: true)) { e in     // 輪の 進みを 1時間ごとに
            LattagLockOpenView(model: e.model).widgetURL(LattagShared.Link.develop).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName(LTCopy.s59WidgetUntil9).description(LTCopy.s59WidgetUntil9Desc)
        .supportedFamilies([.accessoryCircular])
    }
}

/// 9:00 まで:輪 = 前の 9:00 → 次の 9:00 の 進み ・ まんなか = のこり時間(秒まで 自動)・ 下 = 9:00
struct LattagLockOpenView: View {
    let model: WidgetModel
    private var progress: Double {
        let total: Double = 24 * 3600
        return min(1, max(0, 1 - model.opensAt.timeIntervalSince(model.now) / total))
    }
    var body: some View {
        Gauge(value: progress) {
            Text(verbatim: "9:00")
        } currentValueLabel: {
            WTimer(from: model.now, to: model.opensAt).font(WFont.system(size: 13, weight: .semibold, design: .rounded))
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
        .accessibilityLabel(LTCopy.s59WidgetUntil9)
    }
}

struct LattagLockRectWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.lockRect, provider: LattagProvider()) { e in
            LattagLockRectView(model: e.model).widgetURL(LattagLockRectView.url(e.model)).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName(LTCopy.s59WidgetRect).description(LTCopy.s59WidgetRectDesc)
        .supportedFamilies([.accessoryRectangular])
    }
}

/// 3行(Apple の 長方形と 同じ):太い 見出し ・ 大きな 値 ・ 補足
struct LattagLockRectView: View {
    let model: WidgetModel
    /// S116D:出して いる 行と 同じ 行き先(きのう = まだ ひらいて いなければ 撮る ・ 9:00 まで = ひらく 画面 ・ のこり = 撮る)
    static func url(_ m: WidgetModel) -> URL {
        if m.part == .day, let y = m.yesterday, y.count > 0 { return m.openTarget }
        return m.part == .lightsOut || m.isDone ? LattagShared.Link.develop : LattagShared.Link.shoot
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.part == .day, let y = model.yesterday, y.count > 0 {
                // F-F-05:人数は 出さない(ロック画面は 人にも 見られる)
                head(LTCopy.s54WidgetYesterdayLine)
                Text(model.unlocked ? String(localized: "きのうがひらいた") : WidgetCopy.text(.shootToOpen)).font(WFont.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .widgetAccentable()
                if let tag = y.tag {
                    Text(verbatim: "#" + tag).font(WFont.system(size: 13, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).privacySensitive()
                }
            } else {
                // 0:00〜9:00 と 撮り終えた 日は 9:00 まで ・ それ 以外は 24:00 まで(のこりの 枚数)
                let wait9 = model.part == .lightsOut || model.isDone
                head(wait9 ? LTCopy.filmLeadNight : String(localized: "24:00まで"))
                WTimer(from: model.now, to: wait9 ? model.opensAt : model.lightsOutAt).font(WFont.system(size: 20, weight: .semibold, design: .rounded))
                    .widgetAccentable()
                Text(wait9 ? (model.shots > 0 ? LTCopy.notYetDevelop : LTCopy.filmSubNight) : String(localized: "のこり\(model.remaining)枚"))
                    .font(WFont.system(size: 13, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func head(_ s: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "number").font(WFont.system(size: 12, weight: .heavy))
            Text(s).font(WFont.system(size: 13, weight: .bold)).lineLimit(1)
        }
    }
}

struct LattagLockInlineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.lockInline, provider: LattagProvider()) { e in
            LattagLockInlineView(model: e.model).widgetURL(e.model.beforeNine || e.model.isDone ? LattagShared.Link.develop : LattagShared.Link.shoot)     // 出して いる 時計と 同じ 行き先
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName(LTCopy.s59WidgetInline).description(LTCopy.s59WidgetInlineDesc)
        .supportedFamilies([.accessoryInline])
    }
}

/// 1行:しるし + のこり + 24:00 までの 時計。撮り終えた 日 ・ 0:00〜9:00 は 9:00 までの 時計
struct LattagLockInlineView: View {
    let model: WidgetModel
    var body: some View {
        if model.beforeNine || model.isDone {
            Label {
                Text(LTCopy.filmLeadNight + " ") + Text(timerInterval: model.now...max(model.opensAt, model.now.addingTimeInterval(1)), pauseTime: nil, countsDown: true, showsHours: true)
            } icon: {
                Image(systemName: "sunrise.fill")
            }
        } else {
            Label {
                Text(String(localized: "のこり\(model.remaining)枚")) + Text(verbatim: "  ") + Text(timerInterval: model.now...max(model.lightsOutAt, model.now.addingTimeInterval(1)), pauseTime: nil, countsDown: true, showsHours: true)
            } icon: {
                Image(systemName: "camera.fill")
            }
        }
    }
}
