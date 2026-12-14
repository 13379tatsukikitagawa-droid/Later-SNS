import SwiftUI
import SwiftData
import UIKit

// S118K:フィルム1本(Roll of 24)の 画面。決まりは RollsS118.swift。
//  - ベタ焼き:6 × 4 の コマ(3:4 ・ まっすぐ ・ 角丸 3)を 黒い フィルムの 地に 並べる。上の 縁に「LATTAG 400」と 本の 番号、コマの 下に 番号(等幅)。
//  - ひらく 演出:コマが 1枚ずつ 上から 落ちて 止まる(0.055秒おき ・ scale / offset / opacity だけ)。1列 おわる ごとに projector、さいごに thud。
//    視差効果を減らす では 不透明度 だけ ・ 振動は さいごの 1回 だけ。
//  - ライムは「シェア」1つ(コマが ぜんぶ ひらいた 時 だけ。まだの コマが ある 時は その 1行)。

// MARK: - ベタ焼き(1枚)

struct RollContactSheetS118: View {
    let roll: RollS118
    /// 見えて いる コマの 数(ひらく 演出の 途中。24 = ぜんぶ)
    var landed: Int = RollRulesS118.framesPerRoll
    /// 書き出し(大きめの 絵 ・ 押せない)
    var exporting = false
    var onFrame: (RollFrameS118) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let spacing: CGFloat = 4
    static let frameRadius: CGFloat = 3
    static let sheetRadius: CGFloat = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: "LATTAG 400")
                Spacer(minLength: 8)
                Text(verbatim: String(format: "ROLL %02d", roll.number))
            }
            .font(LTFont.fixed(10, weight: .semibold, design: .monospaced))
            .foregroundStyle(LTColor.ink2)
            .accessibilityHidden(true)
            VStack(spacing: 6) {
                ForEach(0..<RollRulesS118.rows, id: \.self) { r in
                    HStack(alignment: .top, spacing: Self.spacing) {
                        ForEach(0..<RollRulesS118.columns, id: \.self) { c in
                            let i = r * RollRulesS118.columns + c
                            if roll.frames.indices.contains(i) { cell(roll.frames[i], index: i) }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: Self.sheetRadius, style: .continuous))
    }

    @ViewBuilder private func cell(_ f: RollFrameS118, index i: Int) -> some View {
        let shown = i < landed
        VStack(spacing: 3) {
            Button { onFrame(f) } label: {
                Color.clear
                    .aspectRatio(0.75, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay { face(f) }
                    .clipShape(RoundedRectangle(cornerRadius: Self.frameRadius, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(LTPressStyle(.card, haptic: nil))
            .disabled(exporting || f.state == .missing)
            Text(verbatim: "\(f.id)")
                .font(LTFont.fixed(10, weight: .medium, design: .monospaced))
                .foregroundStyle(LTColor.ink2)
                .accessibilityHidden(true)
        }
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown || reduceMotion ? 1 : 1.14)
        .offset(y: shown || reduceMotion ? 0 : -10)
        .animation(reduceMotion ? LTMotion.reduced : LTMotion.card, value: shown)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "\(f.id)コマ目") + (f.state == .sealed ? "。" + (f.note ?? "") : ""))
    }

    @ViewBuilder private func face(_ f: RollFrameS118) -> some View {
        switch f.state {
        case .open:
            if let img = exporting ? f.full() : f.thumb() { Image(uiImage: img).resizable().scaledToFill() } else { LTColor.surface3 }
        case .sealed: LockedDayFaceV170()
        case .missing: LTColor.surface3
        }
    }
}

// MARK: - 1本を ひらく(朝の 演出 ・ Memories から 見る)

struct RollRevealS118: View {
    let roll: RollS118
    /// true = 朝 9:00 の あとの はじめての 1回(コマが 1枚ずつ 落ちる)
    var playsReveal = true
    var onClose: () -> Void

    var body: some View {
        RollRevealBodyS118(roll: roll, playsReveal: playsReveal, onClose: onClose)
            .ltToastHost(.aboveBars(120))
    }
}

private struct RollRevealBodyS118: View {
    let roll: RollS118
    let playsReveal: Bool
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ltToast) private var toast
    @State private var landed = 0
    @State private var headShown = false
    @State private var footShown = false
    @State private var shareItems: [Any]?
    @State private var viewer: MemoriesViewerRequestS104?

    var body: some View {
        ZStack(alignment: .topLeading) {
            LTColor.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head.padding(.horizontal, 20).padding(.top, 64)
                    RollContactSheetS118(roll: roll, landed: landed, onFrame: tapped)
                        .padding(.horizontal, 16).padding(.top, 20)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("roll.sheet")
                    foot.padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 32)
                }
            }
            .scrollIndicators(.hidden)
            LTCloseButton(style: .glass) { onClose() }
                .padding(.leading, 8).padding(.top, 4)
                .accessibilityIdentifier("roll.close")
        }
        .preferredColorScheme(.dark)
        .task { await play() }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { done in shareItems = nil; if done { LTHaptics.play(.success) } }.presentationDetents([.medium, .large])
        }
        .fullScreenCover(item: $viewer) { r in
            MemoriesDayViewerS104(title: r.title, prints: r.prints, startID: r.start, onClose: { viewer = nil })
        }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 6) {
            if playsReveal {
                Text(String(localized: "フィルムを1本撮りきりました")).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2)
            }
            DisplayTitle(text: RollRulesS118.title(number: roll.number))
            Text(String(localized: "\(roll.range)・\(RollRulesS118.framesPerRoll)枚")).font(LTFont.ui(13, weight: .regular).monospacedDigit()).foregroundStyle(LTColor.ink2)
        }
        .opacity(headShown ? 1 : 0)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var foot: some View {
        Group {
            if roll.isComplete {
                PrimaryButton(title: String(localized: "シェア"), systemImage: "square.and.arrow.up", haptic: nil) { share() }
                    .accessibilityIdentifier("roll.share")
            } else if let note = roll.sealedNote ?? (roll.isReady ? nil : ProfileRevealRulesV170.developingNote) {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(LTFont.fixed(12, weight: .semibold))
                    Text(note).font(LTFont.ui(13, weight: .regular))
                }
                .foregroundStyle(LTColor.ink2)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("roll.sealedNote")
            }
        }
        .opacity(footShown ? 1 : 0)
        .allowsHitTesting(footShown)
    }

    private func play() async {
        let all = RollRulesS118.framesPerRoll
        guard playsReveal else { landed = all; headShown = true; footShown = true; return }
        withAnimation(LTMotion.motion(LTMotion.reveal, reduceMotion: reduceMotion)) { headShown = true }
        try? await Task.sleep(for: .milliseconds(450))
        for i in 0..<all {
            guard !Task.isCancelled else { break }
            landed = i + 1
            if !reduceMotion, (i + 1) % RollRulesS118.columns == 0, i + 1 < all { Haptics.play(.projector, intensity: 0.8) }   // 1列 おわる ごとに カタカタ
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 18 : 55))
        }
        landed = all
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 100 : 260))
        Haptics.play(.thud)                                                                   // さいごの 1枚が 止まった:ドン
        withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { footShown = true }
        UIAccessibility.post(notification: .announcement, argument: RollRulesS118.title(number: roll.number))
    }

    private func tapped(_ f: RollFrameS118) {
        switch f.state {
        case .sealed: LTHaptics.play(.notYet); toast(f.note ?? ProfileRevealRulesV170.lockedNote)
        case .open:
            let prints = roll.frames.compactMap(\.print)
            guard let start = f.print?.id, !prints.isEmpty else { return }
            LTHaptics.play(.select)
            viewer = .init(title: RollRulesS118.title(number: roll.number), prints: prints, start: start)
        case .missing: break
        }
    }

    private func share() {
        guard let img = RollExportS118.image(roll) else { LTHaptics.play(.warning); return }
        LTHaptics.play(.tap)
        shareItems = [RollShareItemS118(image: img, title: Brand.name + " · " + RollRulesS118.title(number: roll.number))]
    }
}

// MARK: - 書き出す 絵(シェア ・ 写真に 保存)

@MainActor
enum RollExportS118 {
    static let width: CGFloat = 390

    static func image(_ roll: RollS118) -> UIImage? {
        LTExportImage.uiImage(scale: 3, opaque: true, proposedSize: ProposedViewSize(width: width, height: nil)) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: RollRulesS118.title(number: roll.number)).font(LTFont.fixed(30, weight: .bold)).foregroundStyle(LTColor.ink)
                    Text(verbatim: roll.range).font(LTFont.fixed(13, weight: .regular)).foregroundStyle(LTColor.ink2)
                }
                .padding(.horizontal, 24).padding(.top, 28)
                RollContactSheetS118(roll: roll, exporting: true).padding(.horizontal, 16).padding(.top, 18)
                HStack {
                    Spacer()
                    Text(verbatim: Brand.name).font(LTFont.fixed(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
                }
                .padding(.horizontal, 24).padding(.vertical, 20)
            }
            .frame(width: width)
            .background(LTColor.bg)
            .environment(\.colorScheme, .dark)
        }
    }
}

// MARK: - Memories の「フィルム」の 列

struct RollShelfViewS118: View {
    let shelf: RollShelfS118
    var onRoll: (RollS118) -> Void = { _ in }
    /// まだ ひらかない 本を 押した 時の 1行(Memories の 上の 知らせ)
    var onLocked: (String) -> Void = { _ in }

    static let cardWidth: CGFloat = 156

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 12) {
                current
                ForEach(shelf.rolls) { r in
                    Button {
                        if r.isReady { LTHaptics.play(.select); onRoll(r) } else { LTHaptics.play(.notYet); onLocked(ProfileRevealRulesV170.developingNote) }
                    } label: { card(r) }
                    .buttonStyle(LTPressStyle(.card, haptic: nil))
                    .accessibilityLabel(RollRulesS118.title(number: r.number) + "。" + (r.isReady ? r.range : ProfileRevealRulesV170.developingNote))
                    .accessibilityIdentifier("memories.roll.\(r.number)")
                }
            }
            .padding(.horizontal, 20)
        }
        .accessibilityIdentifier("memories.rolls")
    }

    /// いまの 本:24の 小さな マス(撮った コマ = うすい 白)と「12/24」。せかさない(数は ここ だけ ・ 0 に もどらない)
    private var current: some View {
        VStack(alignment: .leading, spacing: 6) {
            miniGrid { i in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(i < shelf.currentFrames ? LTColor.ink2 : LTColor.surface3)
            }
            caption(RollRulesS118.title(number: shelf.currentNumber), "\(shelf.currentFrames)/\(RollRulesS118.framesPerRoll)")
        }
        .frame(width: Self.cardWidth, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RollRulesS118.title(number: shelf.currentNumber) + "。" + String(localized: "24コマ中\(shelf.currentFrames)コマ"))
        .accessibilityIdentifier("memories.roll.current")
    }

    private func card(_ r: RollS118) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                miniGrid { i in
                    let f = r.frames[i]
                    Group {
                        if r.isReady, f.state == .open, let t = f.thumb() { Image(uiImage: t).resizable().scaledToFill() }
                        else if f.state == .sealed, r.isReady { LTColor.milkBottom }
                        else { LTColor.surface3 }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                }
                if !r.isReady {
                    HStack(spacing: 4) {
                        Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .semibold))
                        Text(ProfileRevealRulesV170.developingNote).font(LTFont.ui(12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 10).frame(minHeight: 28)
                    .background(LTColor.surface4, in: Capsule())
                }
            }
            caption(RollRulesS118.title(number: r.number), r.range)
        }
        .frame(width: Self.cardWidth, alignment: .leading)
    }

    /// 6 × 4 の 小さな マス(フィルムの 地)
    private func miniGrid<C: View>(@ViewBuilder _ cell: @escaping (Int) -> C) -> some View {
        VStack(spacing: 2) {
            ForEach(0..<RollRulesS118.rows, id: \.self) { r in
                HStack(spacing: 2) {
                    ForEach(0..<RollRulesS118.columns, id: \.self) { c in
                        Color.clear.aspectRatio(0.75, contentMode: .fit).frame(maxWidth: .infinity)
                            .overlay { cell(r * RollRulesS118.columns + c) }
                            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    }
                }
            }
        }
        .padding(6)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }

    private func caption(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: title).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1)
            Text(verbatim: sub).font(LTFont.ui(12, weight: .regular)).foregroundStyle(LTColor.ink2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 2)
    }
}

// MARK: - フラッシュバック(Memories の 上の 1枚 ・ まっすぐ ・ Apple の 写真の「メモリー」の 形)

struct FlashbackCardS118: View {
    let item: FlashbackS118
    var onOpen: () -> Void = {}

    var body: some View {
        Button { LTHaptics.play(.select); onOpen() } label: {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let img = item.image() { Image(uiImage: img).resizable().scaledToFill() } else { LTColor.surface2 }
                }
                .frame(maxWidth: .infinity).frame(height: 220).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.kind.label).font(LTFont.ui(22, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Text(ProfileCalendarRulesV143.dayTitle(item.taken)).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2OnPhoto).lineLimit(1)
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(LTPressStyle(.card, haptic: nil))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("memories.flashback")
    }
}

// MARK: - 朝の 演出を 出す 所(Home の 上 ・ TodayView が つける)

/// Home が 前に 出て いて、起動の お願いの シートが 出て いない 時に、ひらける 本が あれば 1回 だけ 全画面で ひらく。
/// 9:00 を またいで アプリを ひらいた まま でも、その 時刻に もう一度 見る
struct RollRevealHostS118: ViewModifier {
    /// Home が 前に 出て いる(撮影 ・ ひらく 演出 ・ 決める の 間は false)
    var active: Bool
    @Query private var profiles: [UserProfile]
    @Environment(\.scenePhase) private var scenePhase
    @State private var request: RollS118?

    func body(content: Content) -> some View {
        content
            .task(id: "\(active)-\(scenePhase == .active)-\(OwnShotLedger.shared.captureDates.count)") { await watch() }
            .fullScreenCover(item: $request) { r in
                RollRevealS118(roll: r, playsReveal: true) { request = nil }
                    .onAppear { LaunchPromptQueueV170.shared.setBusy("roll", true) }
                    .onDisappear { LaunchPromptQueueV170.shared.setBusy("roll", false) }
            }
    }

    private func watch() async {
        guard active, scenePhase == .active, request == nil, let me = UserProfile.current(from: profiles) else { return }
        let owner = me.id.uuidString
        while !Task.isCancelled {
            let now = Date()
            let ledger = RollStoreS118.shared.sync(owner: owner, captures: OwnShotLedger.shared.captureDates, now: now)
            if let i = RollRulesS118.pendingReveal(ledger, now: now) {
                // オープニング ・ 起動の お願いの シートが 出て いる 間は 待つ
                if OpeningGateV170.finished, LaunchPromptQueueV170.shared.current == nil,
                   let roll = RollBuildS118.roll(i, ledger: ledger, photos: me.photos, now: now) {
                    RollStoreS118.shared.markRevealed(i)
                    request = roll
                    return
                }
                try? await Task.sleep(for: .seconds(2))
                continue
            }
            guard let next = RollRulesS118.nextReadyAt(ledger, now: now) else { return }
            try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSince(now) + 1)))
        }
    }
}

#if DEBUG
// MARK: - DEBUG の 見本(`-debugRoute rollreveal | rollsheet | rollsealed | rollcomplete | memoriesrolls`)

@MainActor
enum DebugRollsS118 {
    /// 見本の 1本(n = 本の 番号 ・ sealed = さいごの 何コマが まだか ・ ready = 9:00 を すぎたか)
    static func roll(number: Int, sealed: Int = 0, ready: Bool = true) -> RollS118 {
        let pics = MemoriesDebugS87.pics
        let cal = Calendar.current
        let end = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date())) ?? Date()
        let frames: [RollFrameS118] = (0..<RollRulesS118.framesPerRoll).map { i in
            let at = cal.date(byAdding: .hour, value: -(23 - i) * 9, to: end.addingTimeInterval(20 * 3600)) ?? end
            if !ready || i >= RollRulesS118.framesPerRoll - sealed {
                return RollFrameS118(id: i + 1, state: .sealed, captured: at, note: ready ? ProfileRevealRulesV170.lockedNote : ProfileRevealRulesV170.developingNote)
            }
            let img = pics.isEmpty ? nil : pics[(i * 5 + number) % pics.count]
            let day = cal.startOfDay(for: at)
            let p = MemoryPrintS104(id: "roll-\(number)-\(i)", day: day, dayKey: ExposureDayStore.dayKey(for: day, calendar: cal), captured: at, thumb: img, data: { img?.jpegData(compressionQuality: 0.9) })
            return RollFrameS118(id: i + 1, state: .open, captured: at, print: p, thumb: { img }, full: { img })
        }
        let times = frames.compactMap { $0.captured?.timeIntervalSinceReferenceDate }
        return RollS118(id: number - 1, frames: frames, range: RollRulesS118.rangeLabel(times), isReady: ready)
    }

    static func shelf(sealedNewest: Bool) -> RollShelfS118 {
        RollShelfS118(currentNumber: 4, currentFrames: sealedNewest ? 0 : 12,
                      rolls: [roll(number: 3, ready: !sealedNewest), roll(number: 2), roll(number: 1)])
    }

    static func flashback() -> FlashbackS118 {
        let pics = MemoriesDebugS87.pics
        let taken = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
        return FlashbackS118(kind: .year, taken: taken, image: { pics.isEmpty ? nil : pics[3 % pics.count] })
    }

    static func route(_ name: String) {
        switch name {
        case "rollreveal": DebugRouter.showRaw(RollRevealS118(roll: roll(number: 3), playsReveal: true, onClose: {}))
        case "rollsealed": DebugRouter.showRaw(RollRevealS118(roll: roll(number: 3, sealed: 3), playsReveal: true, onClose: {}))
        case "rollsheet": DebugRouter.showRaw(RollRevealS118(roll: roll(number: 2), playsReveal: false, onClose: {}))
        case "rollcomplete": DebugRouter.showPresented(memories(sealedNewest: true))
        default: DebugRouter.showPresented(memories(sealedNewest: false))   // memoriesrolls
        }
    }

    /// 見本の Memories に フィルムの 列(と フラッシュバック)を 足す。`-debugMemoriesScroll YES` は 使わない(上の 列を 見る)
    static func memories(sealedNewest: Bool) -> some View { DebugRollsMemoriesS118(sealedNewest: sealedNewest) }
}

/// 見本の Memories(本を 押すと 本物と 同じ 全画面の ベタ焼き)
struct DebugRollsMemoriesS118: View {
    let sealedNewest: Bool
    @State private var roll: RollS118?
    var body: some View {
        var v = MemoriesDebugS87.grid(zoomNS: nil)
        v.debugScrollTo = nil
        v.rolls = DebugRollsS118.shelf(sealedNewest: sealedNewest)
        v.flashback = sealedNewest ? nil : DebugRollsS118.flashback()
        v.onRoll = { roll = $0 }
        return v.fullScreenCover(item: $roll) { r in RollRevealS118(roll: r, playsReveal: false) { roll = nil } }
    }
}
#endif
