import SwiftUI
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
import AppIntents

// P40 A → S116D:ライブ アクティビティ(ロック画面 ・ Dynamic Island ・ Apple Watch の スマートスタック)。
// どの 形も 同じ 骨組み:頭(しるし + Lattag + 札 ・ 右に 今日の 3枚)→ 小さな 説明 + 大きな 時計(秒まで 自動)→ 撮る ボタン。
// 地は 黒 1色(フィルムの 穴 ・ # の 帯 ・ 光の ぼかし ・ 色の 玉は やめた)。ライムは しるしと 撮る ボタン だけ(ラストコールも 白い 字)。

typealias LiveState = LattagLiveAttributes.ContentState

/// 段階59:札は 形ごとに 1つ(`LattagLiveCopy.badge`)。白の 字(日本語)。撮り終わり(.done)と 待つ形は 札なし
struct LiveBadge: View {
    var text: String
    /// ラストコール:色を ふやさず、白の 字で 強める
    var strong = false
    var body: some View {
        Text(text).font(WFont.system(size: 13, weight: strong ? .bold : .semibold)).foregroundStyle(strong ? WInk.primary : WInk.secondary).lineLimit(1)
    }
}

/// 頭:しるし ・ Lattag ・ 札 ・(右)今日の 3枚
struct LiveHeader: View {
    let s: LiveState
    var showsFrames = true
    /// 9:00 を すぎた 形:「もうすぐ9:00」の 札と きのうの こまは もう 出さない
    var stale = false
    var body: some View {
        HStack(spacing: 8) {
            WMark(size: 20)
            Text(verbatim: "Lattag").font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.primary)
            if !stale, let badge = LattagLiveCopy.badge(s.phase) { LiveBadge(text: badge, strong: s.phase == .lastCall) }
            Spacer(minLength: 0)
            if showsFrames && !stale { WFrames(taken: s.shotsTaken, ink: .white, w: 12, h: 16, thumbs: s.frameThumbs) }
        }
    }
}

/// 小さな 説明 + 大きな 時計
struct LiveCountdown: View {
    var caption: String
    var endsAt: Date
    var now: Date = Date()
    var showsHours = true
    var size: CGFloat = 40
    var tint: Color = .white
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caption).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary).lineLimit(1)
            WTimer(from: now, to: endsAt, showsHours: showsHours).font(WFont.system(size: size, weight: .bold)).foregroundStyle(tint)
        }
    }
}

/// 撮る(カメラを ひらく)。見た目は 40 ・ 押せる 所は 44
struct LiveShootButton: View {
    var body: some View {
        Button(intent: OpenCameraIntent()) {
            Label(String(localized: "撮る"), systemImage: "camera.fill")
                .font(WFont.system(size: 15, weight: .semibold)).foregroundStyle(WColor.ground)
                .padding(.horizontal, 16).frame(height: 40).background(WColor.lime, in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(String(localized: "撮る"))
    }
}

// MARK: A フィルム(夜 23:00〜)

struct LiveFilmView: View {
    let s: LiveState
    var now: Date = Date()
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                LiveHeader(s: s)
                LiveCountdown(caption: String(localized: "24:00まで・") + LattagLiveCopy.remainingText(shotsTaken: s.shotsTaken), endsAt: s.endsAt, now: now)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LattagLiveCopy.speech(s, stale: false))          // F-F-07:1つの 読み上げ(撮る ボタンは 別)
            if s.shotsTaken < 3 { LiveShootButton() }
        }
        .padding(16)
    }
}

// MARK: D ラストコール(最後の 10分)

struct LiveLastCallView: View {
    let s: LiveState
    var now: Date = Date()
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                LiveHeader(s: s)
                // F-F-08:「あと N分」は 描いた 時の 数で 止まる ので 出さない(時計が 動く)
                LiveCountdown(caption: String(localized: "24:00まで・") + LattagLiveCopy.remainingText(shotsTaken: s.shotsTaken), endsAt: s.endsAt, now: now, showsHours: false, size: 44)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LattagLiveCopy.speech(s, stale: false))          // F-F-07:1つの 読み上げ(撮る ボタンは 別)
            LiveShootButton()
        }
        .padding(16)
    }
}

// MARK: E 朝の 部(8:30〜9:00)

struct LiveOpeningView: View {
    let s: LiveState
    var now: Date = Date()
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LiveHeader(s: s, showsFrames: false)
            HStack(alignment: .bottom) {
                if s.phase == .opened {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LTCopy.s59LiveOpened).font(WFont.system(size: 22, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        Text(String(localized: "きのうがひらいた")).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        LiveCountdown(caption: LTCopy.filmLeadShot, endsAt: s.endsAt, now: now)
                        Text(LTCopy.s54LiveYesterday).font(WFont.system(size: 13, weight: .medium)).foregroundStyle(WInk.secondary).lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                Spacer(minLength: 8)
                // F-F-05 → S116D:友だちが いれば 人の しるし 1つ(灰色の 丸 3つは 中身の ない 見本に 見えた ・ 人数は 出さない)
                if s.friendCount > 0 {
                    Image(systemName: "person.2.fill").font(WFont.system(size: 17, weight: .semibold)).foregroundStyle(WInk.secondary)
                        .padding(.bottom, 6).accessibilityHidden(true)
                }
            }
        }
        .padding(16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LattagLiveCopy.speech(s, stale: false))          // F-F-07:1つの 読み上げ
    }
}

// MARK: v134 待つ形(1枚目を 撮った 瞬間 → あした 9:00)

struct LiveWaitingView: View {
    let s: LiveState
    var stale = false
    var now: Date = Date()

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            info
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LattagLiveCopy.speech(s, stale: stale))          // F-F-07:1つの 読み上げ(撮る ボタンは 別)
            if stale { LiveShootButton() }
        }
        .padding(16)
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 10) {
            LiveHeader(s: s, stale: stale)
            if stale {
                // F-F-03:9:00 を すぎたら「0:00」「9:00まで」を 出さない
                VStack(alignment: .leading, spacing: 2) {
                    Text(LattagLiveCopy.openedTitle).font(WFont.system(size: 22, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                    Text(LattagLiveCopy.openedSub).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary)
                }
            } else {
                LiveCountdown(caption: LTCopy.filmLeadShot, endsAt: s.endsAt, now: now, size: 36)
                if let shotAt = s.shotAt {
                    ProgressView(timerInterval: shotAt...max(s.endsAt, shotAt.addingTimeInterval(1)), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(.white)                                   // 段階59:進みは 白(ライムは 撮る だけ)
                    HStack {
                        Text(LTCopy.s54ShotAt(time: LTCopy.clock(shotAt)))
                        Spacer(minLength: 8)
                        Text(LTCopy.notYetDevelop).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(WFont.system(size: 12, weight: .medium)).foregroundStyle(WInk.secondary)
                }
            }
        }
    }
}

// MARK: Apple Watch の スマートスタック ・ CarPlay(小さな 形)

struct LiveSmallView: View {
    let s: LiveState
    var stale = false
    var now: Date = Date()
    var body: some View {
        let opened = LattagLiveCopy.showsOpened(phase: s.phase, isStale: stale) || s.phase == .opened
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                WMark(size: 18)
                Text(LiveIsland.shortCaption(s, opened: opened)).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary).lineLimit(1)
            }
            if opened {
                Text(s.phase == .opened ? LTCopy.s59LiveOpened : LattagLiveCopy.openedSub).font(WFont.system(size: 17, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                WTimer(from: now, to: s.endsAt, showsHours: s.phase != .lastCall).font(WFont.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LattagLiveCopy.speech(s, stale: stale))
    }
}

// MARK: Dynamic Island の 文

enum LiveIsland {
    /// 時計の 上の 小さな 説明
    static func caption(_ s: LiveState, opened: Bool) -> String {
        if opened { return LattagLiveCopy.openedTitle }
        switch s.phase {
        case .waiting, .opening, .opened: return LTCopy.filmLeadShot
        default: return String(localized: "24:00まで・") + LattagLiveCopy.remainingText(shotsTaken: s.shotsTaken)
        }
    }
    /// 小さな 形(Apple Watch):のこりの 枚数は 入れない(幅 170 で 切れる)
    static func shortCaption(_ s: LiveState, opened: Bool) -> String {
        if !opened, s.phase == .film || s.phase == .lastCall { return String(localized: "24:00まで") }
        return caption(s, opened: opened)
    }
    /// 撮る ボタンを 出すか(撮れる 時間 だけ)
    static func canShoot(_ s: LiveState, opened: Bool) -> Bool {
        opened || ((s.phase == .film || s.phase == .lastCall) && s.shotsTaken < 3)
    }
}

// MARK: F-F-03 9:00 を すぎた 島(広げた 時)。DEBUG の 見本(`-debugRoute live`)でも 使う

/// まん中:「9:00になりました」(時計の 0:00 は 出さない)
struct LiveIslandOpenedCenter: View {
    var body: some View {
        Text(LattagLiveCopy.openedTitle).font(WFont.system(size: 20, weight: .bold)).foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// 下:「1枚撮るとひらく」+ 撮る(カメラを ひらく)
struct LiveIslandOpenedBottom: View {
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                LiveIslandOpenedCenter()
                Text(LattagLiveCopy.openedSub).font(WFont.system(size: 13, weight: .semibold)).foregroundStyle(WInk.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 8)
            LiveShootButton()
        }
    }
}

/// 広げた 島の 下(時計 + 撮る ・ 待つ形は 進みの 線)
struct LiveIslandBottom: View {
    let s: LiveState
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom) {
                LiveCountdown(caption: LiveIsland.caption(s, opened: false), endsAt: s.endsAt, now: .now, showsHours: s.phase != .lastCall, size: 36)
                Spacer(minLength: 8)
                if LiveIsland.canShoot(s, opened: false) { LiveShootButton() }
            }
            if s.phase == .waiting, let shotAt = s.shotAt {
                ProgressView(timerInterval: shotAt...max(s.endsAt, shotAt.addingTimeInterval(1)), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(.white)
            }
        }
    }
}

/// 広げた 島(左上 ・ 右上 ・ 下)。DEBUG の 見本でも 同じ 物を 並べる
struct LiveIslandLeading: View {
    var body: some View {
        HStack(spacing: 6) {
            WMark(size: 22)
            Text(verbatim: "Lattag").font(WFont.system(size: 14, weight: .semibold)).foregroundStyle(.white)
        }
        .padding(.leading, 4)
    }
}

struct LiveIslandTrailing: View {
    let s: LiveState
    var opened: Bool
    var body: some View {
        Group {
            if opened { EmptyView() }
            else if let badge = LattagLiveCopy.badge(s.phase) { LiveBadge(text: badge) }
            else { WFrames(taken: s.shotsTaken, ink: .white, w: 12, h: 16, thumbs: s.frameThumbs) }
        }
        .padding(.trailing, 4)
    }
}

/// 島の 小さな 形(右):のこり時間(ラストコール だけ ライム)。幅を 決めて 島を 広げすぎない
struct LiveCompactTrailing: View {
    let s: LiveState
    var opened: Bool
    var tint: Color = .white
    var body: some View {
        if opened {
            Text(verbatim: "9:00").font(WFont.system(size: 15, weight: .semibold)).foregroundStyle(.white)     // ライムに しない(ライムは 撮る だけ)
        } else {
            Text(timerInterval: Date.now...max(s.endsAt, Date.now.addingTimeInterval(1)), pauseTime: nil, countsDown: true, showsHours: s.phase != .lastCall)
                .font(WFont.system(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundStyle(tint)
                .multilineTextAlignment(.trailing)
                .frame(width: s.phase == .lastCall ? 44 : 64, alignment: .trailing)
        }
    }
}

// MARK: ロック画面 + Dynamic Island

/// ロック画面(と スマートスタック)の 中身
struct LiveLockContent: View {
    let s: LiveState
    let stale: Bool
    @Environment(\.activityFamily) private var family
    var body: some View {
        if family == .small {
            LiveSmallView(s: s, stale: stale)
        } else {
            switch s.phase {
            case .lastCall: LiveLastCallView(s: s)
            case .opening, .opened:
                if LattagLiveCopy.showsOpened(phase: s.phase, isStale: stale) { LiveWaitingView(s: s, stale: true) }
                else { LiveOpeningView(s: s) }
            case .waiting: LiveWaitingView(s: s, stale: stale)
            default: LiveFilmView(s: s)
            }
        }
    }
}

struct LattagLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LattagLiveAttributes.self) { ctx in
            // F-F-03:待つ形と 朝の 部は 9:00(staleDate)を すぎたら 同じ「9:00になりました・1枚撮るとひらく」
            let stale = LattagLiveCopy.isStale(contextStale: ctx.isStale, endsAt: ctx.state.endsAt, now: .now)
            LiveLockContent(s: ctx.state, stale: stale)
                .activityBackgroundTint(Color.black.opacity(0.86))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(LattagLiveCopy.link(phase: ctx.state.phase, isStale: stale))
        } dynamicIsland: { ctx in
            let s = ctx.state
            let stale = LattagLiveCopy.isStale(contextStale: ctx.isStale, endsAt: s.endsAt, now: .now)
            let opened = LattagLiveCopy.showsOpened(phase: s.phase, isStale: stale)      // F-F-03:島も stale を 見る
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { LiveIslandLeading() }
                DynamicIslandExpandedRegion(.trailing) { LiveIslandTrailing(s: s, opened: opened) }
                DynamicIslandExpandedRegion(.bottom) {
                    if opened { LiveIslandOpenedBottom() } else { LiveIslandBottom(s: s) }
                }
            } compactLeading: {
                WMark(style: .glyph(WColor.lime), size: 20)
            } compactTrailing: {
                // 島は いつも 黒。ライムは ラストコール だけ(F-F-08 ・ v97 ・ 段階59)。幅を 決めて 島を 広げすぎない
                LiveCompactTrailing(s: s, opened: opened, tint: s.phase == .lastCall ? WColor.lime : .white)
            } minimal: {
                if s.phase == .film || s.phase == .lastCall {
                    Text(verbatim: "\(max(0, 3 - s.shotsTaken))").font(WFont.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(s.phase == .lastCall ? WColor.lime : .white)
                } else {
                    WMark(style: .glyph(WColor.lime), size: 18)
                }
            }
            .widgetURL(LattagLiveCopy.link(phase: s.phase, isStale: stale))
            .keylineTint(WColor.lime)
        }
        .supplementalActivityFamilies([.small])
    }
}
#endif
