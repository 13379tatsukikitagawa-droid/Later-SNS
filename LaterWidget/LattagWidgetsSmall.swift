import SwiftUI
import WidgetKit

// v96 B:小 3種(S1 レンズ ・ S2 9:00 まで ・ S3 Friendの 1枚)。見本 widgets/v96/S1〜S3。

// MARK: S1 レンズ ・ すぐ撮る

struct LattagLensWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.lens, provider: LattagProvider()) { e in
            LattagLensView(model: e.model).widgetURL(LattagShared.Link.shoot)
                .containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName(LTCopy.s59WidgetLens).description(LTCopy.s59WidgetLensDesc)
        .supportedFamilies([.systemSmall]).contentMarginsDisabled()
    }
}

struct LattagLensView: View {
    let model: WidgetModel
    private var done: Bool { model.isDone }
    var body: some View {
        ZStack {
            WHashBand(color: done ? WColor.doneBand : WColor.lime).widgetAccentable()
            WLens(done: done).offset(y: -14)
            VStack { Spacer(); capsule.padding(.horizontal, 10).padding(.bottom, 10) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetCopy.lensSpeech(model))          // F-F-07:1つの 読み上げ
    }
    private var capsule: some View {
        HStack(spacing: 5) {
            WBars(remaining: done ? 0 : model.remaining, h: 12, w: 5).widgetAccentable()
            Text(done ? LTCopy.filmSubShotShort : String(localized: "のこり\(model.remaining)")).font(WFont.inter(900, 12)).foregroundStyle(.white).lineLimit(1).fixedSize().layoutPriority(2)
            Spacer(minLength: 0)
            // F-F-07:11pt ・ 白85%。撮り終えた 日は 24:00 までの 時間を 出さない(次は 9:00)
            if !done { WTimer(from: model.now, to: model.lightsOutAt).font(WFont.mono(11)).foregroundStyle(.white.opacity(0.85)).frame(maxWidth: 56, alignment: .trailing) }
        }
        .padding(.horizontal, 8).frame(height: 32)
        .background(Color.black.opacity(0.85), in: Capsule())
    }
}

// MARK: S2 9:00 まで(ライム)/ 21:00 から 消灯まで(黒)

struct LattagUntil9Widget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.until9, provider: LattagProvider(hourly: true)) { e in     // 読み上げの「あと N時間」を 1時間ごとに
            LattagUntil9View(model: e.model).widgetURL(LattagShared.Link.develop)
                .containerBackground(for: .widget) { LattagUntil9View.ground(e.model.part) }     // 段階59 レビュー:地は View と 同じ 決まり(昼 = ライム ・ 夜 = 黒)
        }
        .configurationDisplayName(LTCopy.s59WidgetUntil9).description(LTCopy.s59WidgetUntil9Desc)
        .supportedFamilies([.systemSmall]).contentMarginsDisabled()
    }
}

/// v134:ひらくまで(小)。#レンズ + フィルム 3枠 + 大きい 残り時間(Barlow)+ 進み(見本 70)
/// 段階59:ライムの 地の 上の 字 ・ 数字 ・ 枠 ・ 進みは すべて 黒(limeInk)。白 → 灰の グラデは やめた(1.3:1 で 読めない)
/// 段階59 レビュー:地と 字の 色は 1か所(`ground` / `ink(for:)`)で 決める。ウィジェット本体 ・ 案内の 見本 ・ DEBUG の 一覧が 同じ 物を 使う
/// (前は 本体の 地が いつも 黒で、黒い 字が 見えなかった)。夜(21:00〜消灯)は 黒い 地に 白い 字。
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
    private var ink: Color { Self.ink(for: model.part) }
    private var night: Bool { model.part == .evening }
    private var target: Date { night ? model.lightsOutAt : model.opensAt }
    private var progress: Double {
        let total: Double = 24 * 3600
        return min(1, max(0.03, 1 - target.timeIntervalSince(model.now) / total))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                WLiveLens(size: 30)
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(i < model.shots ? ink : .clear)
                            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(ink.opacity(i < model.shots ? 0 : 0.45), lineWidth: 1))
                            .frame(width: 9, height: 14)
                    }
                }
            }
            Spacer(minLength: 4)
            Text(night ? String(localized: "24:00まで") : LTCopy.filmLeadShot).font(WFont.system(size: 12, weight: .heavy)).foregroundStyle(ink.opacity(0.8))
            WTimer(from: model.now, to: target)
                .font(WFont.display(40)).foregroundStyle(ink).widgetAccentable()
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(ink.opacity(0.15))
                    Capsule().fill(ink).frame(width: g.size.width * progress).widgetAccentable()
                }
            }.frame(height: 4).padding(.top, 4)
        }
        .padding(14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetCopy.until9Speech(model))          // F-F-07:1つの 読み上げ
    }
}

// MARK: S3 Friendの 1枚

struct LattagFriendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LattagShared.Kind.friendPhoto, provider: LattagProvider(hourly: true)) { e in
            LattagFriendView(entry: e)
                .containerBackground(for: .widget) { WColor.ground }
        }
        .configurationDisplayName(LTCopy.s59WidgetFriend).description(LTCopy.s59WidgetFriendDesc)
        .supportedFamilies([.systemSmall]).contentMarginsDisabled()
    }
}

struct LattagFriendView: View {
    let entry: LattagEntry
    private var m: WidgetModel { entry.model }
    var body: some View {
        if m.beforeNine || !m.unlocked || m.yesterdayPhotos.isEmpty {
            locked.widgetURL(m.unlocked ? LattagShared.Link.friends : LattagShared.Link.shoot)
                .accessibilityElement(children: .ignore).accessibilityLabel(WidgetCopy.friendLockedSpeech(m))
        } else {
            let list = m.yesterdayPhotos
            let i = ((entry.hourIndex % list.count) + list.count) % list.count
            open(list[i], index: i, total: list.count).widgetURL(LattagShared.Link.yesterday(friend: list[i].uid))
                .accessibilityElement(children: .ignore).accessibilityLabel(WidgetCopy.friendOpenSpeech(name: list[i].name, time: list[i].time))
        }
    }

    private func open(_ p: YPhoto, index: Int, total: Int) -> some View {
        let friend = m.friends.first { $0.uid == p.uid }
        return ZStack {
            VStack(spacing: 0) {
                ZStack {
                    Rectangle().fill(WColor.paper)
                    VStack(spacing: 0) {
                        Group { if let img = WImage.load(p.thumb) { Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill() } else { Color.gray } }
                            .frame(width: 118, height: 106).clipped().padding(.top, 8)
                        HStack(alignment: .firstTextBaseline) {
                            Text(p.name).font(WFont.hand(19)).foregroundStyle(Color(hex6: 0x1A1A1C)).lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            Text(p.time).font(WFont.mono(11)).foregroundStyle(WColor.stamp).lineLimit(1).fixedSize()
                        }.padding(.horizontal, 10).padding(.top, 3)
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 134, height: 150).shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                .rotationEffect(.degrees(-5))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(.leading, 6).padding(.top, 4)
            if let tag = p.tag { Text("#" + tag).font(WFont.inter(900, 11)).foregroundStyle(Color(hex6: 0x111111)).padding(.horizontal, 8).padding(.vertical, 4).background(WColor.pink, in: RoundedRectangle(cornerRadius: 8)).rotationEffect(.degrees(-6)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(10).padding(.bottom, 14) }
            Group {
                if let f = friend { avatar(f) } else { Circle().fill(WColor.lime).frame(width: 34, height: 34).overlay(Text(String(p.name.prefix(1))).font(WFont.inter(900, 14)).foregroundStyle(.black)) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(8)
            // F-F-05:全部の 枚数(= のせた 友だちの 数)は 出さない
            HStack(spacing: 3) { Circle().fill(WColor.lime).frame(width: 5, height: 5); Text("›").font(WFont.mono(11)).foregroundStyle(.white.opacity(0.85)) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.leading, 12).padding(.bottom, 8)
        }
        .background { Group { if let img = WImage.load(p.thumb) { Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill().blur(radius: 14).opacity(0.5) } }.clipped() }
        .clipped()
    }

    private func avatar(_ f: FriendRing) -> some View {
        ZStack {
            Circle().fill(WColor.hex(f.colorHex))
            if let img = WImage.load(f.avatar) { Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill() }
            else { Text(f.initial).font(WFont.inter(900, 14)).foregroundStyle(.white) }
        }.frame(width: 34, height: 34).clipShape(Circle()).overlay(Circle().strokeBorder(WColor.lime, lineWidth: 2))
    }

    private var locked: some View {
        ZStack {
            Group {
                if let img = WImage.load(m.lockedPreviews.first) { Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill().blur(radius: 10) }
                else { LinearGradient(colors: [Color(hex6: 0x2A2326), Color(hex6: 0x151313)], startPoint: .top, endPoint: .bottom) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            Color.black.opacity(0.25)
            VStack(spacing: 8) {
                Image(systemName: "lock.fill").font(WFont.system(size: 20, weight: .black)).foregroundStyle(Color(hex6: 0x0B0B0C)).frame(width: 46, height: 46).background(WColor.lime, in: Circle()).widgetAccentable()
                // F-F-05:「1枚撮るとひらく」は 撮って いなくて ひらく 写真が ある 時 だけ。撮った 友だちは 数で なく 同じ 形の 顔の 丸
                Text(WidgetCopy.text(WidgetCopy.openLine(m))).font(WFont.inter(900, 13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.85)
                if let f = m.friends.first(where: { $0.shotsToday > 0 }) { WFaceStack(front: f, tint: WColor.hex(f.colorHex), size: 22, edge: .black.opacity(0.6)) }
            }
        }
    }
}

