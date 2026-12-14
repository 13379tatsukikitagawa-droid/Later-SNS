import SwiftUI
import SwiftData
import ImageIO
import UIKit

// S104:Memories の 写真。自分の 写真は ずっと のこる(端末 + 自分の iCloud の ME)。1年のこす 1枚を えらぶ 仕組みは なくした。
// S116A:写真は 傾けない(ユーザーの 決定)。日を ひらくと Apple の 写真と 同じ 形の 全画面の ビューア:
// ・写真は まっすぐ ・ 画面いっぱい(つまむ / 2回 タップで その 場所を 大きく ・ 大きい 時は 動かせる)
// ・よこに めくると 日を またいで 前後の 写真へ(下の 小さな 列で も えらべる)・ 1回 タップで 上下の バーを 出す / かくす
// ・下へ はらうと マスへ ズームで もどる(navigationTransition(.zoom))
// ・上:とじる ・ 日付(題)+ 時刻 ・ 場所 / 下:ガラスの バー(共有 ・ 保存 ・ 情報 ・ 消す(確認つき))
// ・9:00 の きまりは 今の まま(ひらいて いない 写真は ビューアに 出さない)
// ・重さ:小さな 絵は 見える 時に 1回 だけ 縮めて キャッシュ(300px)・ 大きな 絵は 今の 1枚と となり だけ main の 外で 縮める ・
//   動画は 今の 1枚 だけ 流す(音なしで はじまる)・ くり返しの 動きは なし

/// 1枚の 写真(Memories の 最近 ・ ビューア)
struct MemoryPrintS104: Identifiable {
    let id: String
    /// その 日(0:00)と キー
    var day: Date
    var dayKey: String
    var captured: Date
    /// 前の 版の 写しは 時刻が わからない(日付 だけ)
    var showsTime = true
    var tags: [String] = []
    var caption: String? = nil
    var isVideo = false
    var videoMs: Int? = nil
    /// S116A:情報(ⓘ)に 出す 場所 ・ 音楽(無ければ 出さない)
    var place: String? = nil
    var music: String? = nil
    /// nil = 前の 版で のこした 写し(MEPickStore)
    var photoID: UUID? = nil
    /// 小さな 絵(300px ・ カレンダーと 同じ キャッシュ)。nil なら lazyThumb で 見える 時に 読む
    var thumb: UIImage? = nil
    var lazyThumb: (@MainActor () -> UIImage?)? = nil
    /// 大きな 絵の もと(取るのは main ・ 縮めるのは main の 外)
    var data: @MainActor () -> Data? = { nil }
    var video: @MainActor () -> ShotVideoSource? = { nil }
    /// まだ ひらいて いない(今日 ・ 9:00 まえ):鍵の マス。押すと この 1行
    var lockedNote: String? = nil
    /// S118P:まだの マスの ぼかし(きのう だけ ・ 自分の 小さな 絵 → LockedBlurS118)
    var lockedPlate: UIImage? = nil

    /// 小さな 絵(持って いなければ 読む ・ V64Images の キャッシュ)
    @MainActor func thumbImage() -> UIImage? { thumb ?? lazyThumb?() }
}

/// ビューアを ひらく 時の 中身
struct MemoriesViewerRequestS104: Identifiable {
    let id = UUID()
    var title: String
    var prints: [MemoryPrintS104]
    var start: String?
}

enum MemoriesPrintRulesS104 {
    /// 最近の 列に 並べる 枚数(ひらいた 写真)
    static let recentLimit = 12
    /// 大きな 絵の 長い 辺
    static let fullPixel: CGFloat = 1400

    /// S116A:写真は 傾けない(どこでも 0°)。前の「少し 傾ける」は やめた
    static let tilt: Double = 0

    /// その 日に ひらいた 物(古い 順 ・ 同じ 秒の 写し(グループごと)は 1つ)
    static func openOn<T>(_ items: [T], date: (T) -> Date, day: Date, isOpen: (Date) -> Bool, cal: Calendar = .current) -> [T] {
        var seen = Set<Int>()
        return items.filter { cal.isDate(date($0), inSameDayAs: day) && isOpen(date($0)) }
            .sorted { date($0) < date($1) }
            .filter { seen.insert(Int(date($0).timeIntervalSince1970)).inserted }
    }

    /// 最近 ひらいた 物(新しい 順 ・ 同じ 秒は 1つ ・ limit まで)
    static func recentOpen<T>(_ items: [T], date: (T) -> Date, isOpen: (Date) -> Bool, limit: Int = recentLimit) -> [T] {
        var seen = Set<Int>()
        return Array(items.filter { isOpen(date($0)) }
            .sorted { date($0) > date($1) }
            .filter { seen.insert(Int(date($0).timeIntervalSince1970)).inserted }
            .prefix(limit))
    }

    /// S116A:ビューアで めくる 全部の 写真(古い 順)。ひらいた 物 だけ ・ 同じ 秒は 1つ
    static func allOpen<T>(_ items: [T], date: (T) -> Date, isOpen: (Date) -> Bool) -> [T] {
        var seen = Set<Int>()
        return items.filter { isOpen(date($0)) }
            .sorted { date($0) < date($1) }
            .filter { seen.insert(Int(date($0).timeIntervalSince1970)).inserted }
    }

    /// 「12.10」
    static func shortDate(_ d: Date, cal: Calendar = .current) -> String {
        "\(cal.component(.month, from: d)).\(String(format: "%02d", cal.component(.day, from: d)))"
    }

    /// スタンプ「'26 12 10」
    static func stamp(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yy MM dd"
        return "'" + f.string(from: d)
    }

    /// S116A:最近の 列の 日付(「12月10日」・ 英語 "Dec 10")
    static func dayLabel(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = LTLang.locale
        f.dateFormat = DateFormatter.dateFormat(fromTemplate: "MMMd", options: 0, locale: LTLang.locale) ?? "M/d"
        return f.string(from: d)
    }

    /// S116A:ビューアの 題の 下の 1行(時刻 ・ 場所)。前の 版の 写しは 時刻が ない
    static func subtitle(_ p: MemoryPrintS104) -> String {
        [p.showsTime ? HomeV134Rules.clock(p.captured) : nil, p.place?.trimmingCharacters(in: .whitespacesAndNewlines)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: LTCopy.s54Sep)
    }

    /// S116A:ひらく 1枚(start が あれば それ ・ なければ その 日の 1枚目)
    static func startID(in all: [MemoryPrintS104], day: Date, start: String?, cal: Calendar = .current) -> String? {
        if let start, all.contains(where: { $0.id == start }) { return start }
        return all.first { cal.isDate($0.day, inSameDayAs: day) }?.id
    }

    /// S116A:ズームで もどる 先(カレンダーの マス)
    static func zoomID(dayKey: String) -> String { "mem-day-\(dayKey)" }
    /// S116A:ズームで もどる 先(最近の 列の 1枚)
    static func zoomID(printID: String) -> String { "mem-print-\(printID)" }

    // MARK: 端末の 写真 → プリント

    @MainActor static func print(_ p: LaterPhoto, cal: Calendar = .current, eagerThumb: Bool = true) -> MemoryPrintS104 {
        let day = cal.startOfDay(for: p.captureDate)
        let key = "pc\(p.id)"
        let music = [p.musicTitle, p.musicArtist].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " — ")
        return MemoryPrintS104(id: p.id.uuidString, day: day, dayKey: ExposureDayStore.dayKey(for: p.captureDate, calendar: cal), captured: p.captureDate,
                               tags: p.tags, caption: p.caption, isVideo: p.isVideo, videoMs: ShotVideoRules.ms(seconds: p.durationSeconds),
                               place: p.locationName, music: music.isEmpty ? nil : music, photoID: p.id,
                               thumb: eagerThumb ? V64Images.image(key: key, data: p.imageData, maxPixel: 300) : nil,
                               lazyThumb: { [weak p] in p.flatMap { V64Images.image(key: key, data: $0.imageData, maxPixel: 300) } },
                               data: { [weak p] in p?.imageData }, video: { [weak p] in p.flatMap { ShotVideoSource.laterPhoto($0) } })
    }

    /// 前の 版で のこした 写し(その 日に 端末の 写真が ない 時 だけ)
    @MainActor static func legacy(day: Date, cal: Calendar = .current) -> MemoryPrintS104? {
        let key = ExposureDayStore.dayKey(for: day, calendar: cal)
        guard let thumb = MEPickStore.thumbnail(day: key) else { return nil }
        let video = MEPickStore.video(day: key)
        return MemoryPrintS104(id: "legacy-\(key)", day: cal.startOfDay(for: day), dayKey: key, captured: day, showsTime: false, tags: MEPickStore.tags(day: key),
                               isVideo: video != nil, thumb: thumb, data: { MEPickStore.imageData(day: key) },
                               video: { video.map { ShotVideoSource.local($0, id: "kept-\(key)", durationMs: nil) } })
    }

    /// その 日の プリント(ひらいた 写真 だけ ・ 無ければ 前の 版の 写し)
    @MainActor static func prints(photos: [LaterPhoto], on day: Date, now: Date = Date(), cal: Calendar = .current) -> [MemoryPrintS104] {
        let open = openOn(photos, date: \.captureDate, day: day, isOpen: { OwnReveal.isOpen(takenAt: $0, now: now, calendar: cal) }, cal: cal)
        if !open.isEmpty { return open.map { print($0, cal: cal) } }
        return legacy(day: day, cal: cal).map { [$0] } ?? []
    }

    /// S116A:ビューアの 全部(ひらいた 写真 + 端末の 写真が ない 日の 前の 版の 写し ・ 古い 順)。小さな 絵は 見える 時に 読む
    @MainActor static func all(photos: [LaterPhoto], now: Date = Date(), cal: Calendar = .current) -> [MemoryPrintS104] {
        let open = allOpen(photos, date: \.captureDate, isOpen: { OwnReveal.isOpen(takenAt: $0, now: now, calendar: cal) })
        let openDays = Set(open.map { ExposureDayStore.dayKey(for: $0.captureDate, calendar: cal) })
        let kept = MEPickStore.picks.keys.filter { !openDays.contains($0) }
            .compactMap { LampRules.date(fromDayKey: $0, calendar: cal) }
            .compactMap { legacy(day: $0, cal: cal) }
        return (open.map { print($0, cal: cal, eagerThumb: false) } + kept).sorted { $0.captured < $1.captured }
    }

    /// 最近の 列:まだ ひらいて いない 今日 ・ きのう(鍵)→ ひらいた 写真(新しい 順)
    @MainActor static func recent(photos: [LaterPhoto], now: Date = Date(), cal: Calendar = .current) -> [MemoryPrintS104] {
        var out: [MemoryPrintS104] = []
        let t0 = cal.startOfDay(for: now)
        for ago in 0...1 {
            guard let d = cal.date(byAdding: .day, value: -ago, to: t0) else { continue }
            let shots = photos.filter { cal.isDate($0.captureDate, inSameDayAs: d) && !OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: cal) }
            guard !shots.isEmpty else { continue }
            let note = ago == 0 ? ProfileRevealRulesV170.lockedNote : (ProfileRevealRulesV170.dayNote(shots.map(\.captureDate), now: now, calendar: cal) ?? ProfileRevealRulesV170.lockedNote)
            let plate = ago == 0 ? nil : shots.lazy.compactMap { p in p.mosaicTiny.flatMap(UIImage.init(data:)).map { LockedBlurS118.plate(key: "memp-\(ago)-\(Int(d.timeIntervalSince1970))", $0) } }.first
            out.append(MemoryPrintS104(id: "locked-\(ago)", day: d, dayKey: ExposureDayStore.dayKey(for: d, calendar: cal), captured: d, showsTime: false, lockedNote: note, lockedPlate: plate))
        }
        let open = recentOpen(photos, date: \.captureDate, isOpen: { OwnReveal.isOpen(takenAt: $0, now: now, calendar: cal) })
        return out + open.map { print($0, cal: cal) }
    }

    /// 縮めて 読む(main の 外で 呼ぶ)
    nonisolated static func decode(_ data: Data, maxPixel: CGFloat) -> UIImage? {
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel]
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// 消す(本人だけ ・ 確認の あと)。写真は 共有の 写し ・ 端末 ・ iCloud ・ サーバーごと。前の 版の 写しは 端末と サーバーの 写しを 手ばなす
@MainActor enum MemoriesDeleteS104 {
    static func delete(_ item: MemoryPrintS104, photos: [LaterPhoto], context: ModelContext) {
        if let pid = item.photoID, let p = photos.first(where: { $0.id == pid }) {
            let copies = photos.filter { abs($0.captureDate.timeIntervalSince(p.captureDate)) < 1 }
            if MEPickStore.pick(day: item.dayKey) == pid.uuidString { forgetLegacy(item.dayKey) }   // 同じ 1枚の 前の 版の 写しも 出さない
            YesterdayPostStore.deleteOwn(copies, context: context)
        } else if item.photoID == nil {
            forgetLegacy(item.dayKey)
        }
    }

    private static func forgetLegacy(_ day: String) {
        LegacyKeptImport.release(day: day)
        MEPickStore.remove(day: day)
    }
}

extension View {
    /// S116A:ビューアが ズームで もどる 元(namespace が 無ければ なにも しない)
    @ViewBuilder func memoriesZoomSource(_ id: String, in ns: Namespace.ID?, radius: CGFloat) -> some View {
        if let ns { matchedTransitionSource(id: id, in: ns) { $0.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)) } }
        else { self }
    }
}

// MARK: - 最近の 列(写真の 角丸 カード ・ まっすぐ)

/// S116A:最近の 1枚。Apple の 写真の「最近の日」と 同じ:角丸の 写真 + 下に 日付 ・ 時刻(傾けない ・ 白い ふちの 紙は やめた)
struct MiniPrintS104: View {
    let item: MemoryPrintS104
    var width: CGFloat = 112
    static let radius: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                if item.lockedNote != nil { LockedDayFaceV170(plate: item.lockedPlate) }
                else if let t = item.thumbImage() { Image(uiImage: t).resizable().scaledToFill() }
                else { LTColor.surface2 }
                if item.lockedNote == nil, item.isVideo {
                    VideoBadge(durationMs: item.videoMs, compact: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(6)
                }
            }
            .frame(width: width, height: width * 4 / 3)
            .clipShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(label).ltText(.name).foregroundStyle(LTColor.ink).lineLimit(1)
                if item.lockedNote == nil, item.showsTime {
                    Text(HomeV134Rules.clock(item.captured)).ltText(.caption, monospacedDigit: true).foregroundStyle(LTText.secondaryInk).lineLimit(1)
                }
            }
            .padding(.horizontal, 2)
        }
        .frame(width: width, alignment: .leading)
    }

    private var label: String {
        if item.lockedNote != nil {
            return Calendar.current.isDateInToday(item.day) ? LTCopy.s104MemoriesToday : LTCopy.s104MemoriesYesterday
        }
        return MemoriesPrintRulesS104.dayLabel(item.captured)
    }
}

// MARK: - 全画面の ビューア(Apple の 写真と 同じ 形)

struct MemoriesDayViewerS104: View {
    let title: String
    var startID: String?
    /// DEBUG の 見本(大きく した 所を 撮る)
    var startZoom: CGFloat = 1
    var onDelete: (MemoryPrintS104) -> Void = { _ in }
    /// S116A:今 見て いる 1枚(呼ぶ 側が ズームで もどる 先を 合わせる)
    var onCurrent: (MemoryPrintS104) -> Void = { _ in }
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var prints: [MemoryPrintS104]
    @State private var current: String?
    @State private var stripID: String?
    @State private var stripScrolling = false
    @State private var images: [String: UIImage] = [:]
    @State private var zoomed = false
    @State private var chrome = true
    @State private var confirmDelete = false
    @State private var showInfo = false
    @State private var shareItems: [Any]?
    @State private var toasts = LTToastCenter()

    init(title: String, prints: [MemoryPrintS104], startID: String? = nil, startZoom: CGFloat = 1, startInfo: Bool = false,
         onDelete: @escaping (MemoryPrintS104) -> Void = { _ in }, onCurrent: @escaping (MemoryPrintS104) -> Void = { _ in }, onClose: @escaping () -> Void) {
        self.title = title; self.startID = startID; self.startZoom = startZoom; self.onDelete = onDelete; self.onCurrent = onCurrent; self.onClose = onClose
        _prints = State(initialValue: prints)
        _showInfo = State(initialValue: startInfo)
        let first = startID.flatMap { id in prints.first { $0.id == id }?.id } ?? prints.first?.id
        _current = State(initialValue: first)
        _stripID = State(initialValue: first)
    }

    /// めくる 時の 写真と 写真の あいだ(Apple の 写真と 同じ 黒い すきま)
    static let pageGap: CGFloat = 16
    /// 下の 小さな 列の 1枚
    static let thumbSize = CGSize(width: 30, height: 40)
    /// 下の バーの ボタン(押せる 所 48)
    static let toolSize: CGFloat = 48

    private var index: Int { prints.firstIndex { $0.id == current } ?? 0 }
    private var currentItem: MemoryPrintS104? { prints.indices.contains(index) ? prints[index] : nil }
    private var chromeShown: Bool { chrome && !zoomed }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            pager
        }
        .overlay(alignment: .top) {
            topBar.opacity(chromeShown ? 1 : 0).allowsHitTesting(chromeShown)
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 14) {
                if prints.count > 1 { filmstrip }
                toolbar
            }
            .padding(.bottom, 6)
            .opacity(chromeShown ? 1 : 0).allowsHitTesting(chromeShown)
        }
        .animation(LTMotion.motion(.smooth(duration: 0.25), reduceMotion: reduceMotion), value: chromeShown)
        .statusBarHidden(!chromeShown)
        .ltToastHost(center: toasts)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(zoomed)                               // 大きく して いる 間は 下へ はらっても とじない(まず 小さく)
        .onAppear { if let c = currentItem { onCurrent(c) } }
        .task(id: current) { await loadAround() }
        .onChange(of: current) { _, new in
            if let c = currentItem { onCurrent(c) }
            if stripID != new, !stripScrolling { withAnimation(LTMotion.motion(.smooth(duration: 0.3), reduceMotion: reduceMotion)) { stripID = new } }
        }
        .onChange(of: stripID) { _, new in
            guard stripScrolling, let new, new != current else { return }       // 下の 列を 指で 動かした 時 だけ 写真を 合わせる
            current = new
        }
        .confirmationDialog(LTCopy.s104ViewerDeleteTitle, isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(LTCopy.s104ViewerDelete, role: .destructive) { deleteCurrent() }
            Button(LTCopy.s104ViewerCancel, role: .cancel) {}
        } message: { Text(LTCopy.s104ViewerDeleteBody) }
        .sheet(isPresented: $showInfo) {
            if let c = currentItem { MemoriesInfoSheetS116(item: c).ltSheet() }
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { _ in shareItems = nil }.presentationDetents([.medium, .large])
        }
        .onKeyPress(.escape) { onClose(); return .handled }
        .accessibilityAction(.escape) { onClose() }
    }

    // MARK: めくる(よこ ・ ページごとに 止まる ・ 大きく した 間は めくらない)

    private var pager: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(prints) { p in
                        page(p)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .padding(.horizontal, Self.pageGap / 2)
                            .id(p.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollDisabled(zoomed)
            .frame(width: geo.size.width + Self.pageGap, height: geo.size.height)
            .offset(x: -Self.pageGap / 2)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private func page(_ p: MemoryPrintS104) -> some View {
        let isCur = p.id == current
        let image = images[p.id] ?? p.thumbImage()
        Group {
            if p.isVideo {
                ZStack {
                    if let image { Image(uiImage: image).resizable().scaledToFit() }
                    if isCur, let v = p.video() {
                        ShotVideoView(source: v, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 10, trailing: 10))   // 音なしで はじまる(右下で 音)
                            .aspectRatio(image.map { $0.size.width / max(1, $0.size.height) } ?? 0.75, contentMode: .fit)
                    } else {
                        VideoBadge(durationMs: p.videoMs).padding(12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { toggleChrome() }
            } else {
                ZoomablePhotoS116(image: image, startZoom: isCur ? startZoom : 1,
                                  onZoomChange: { z in if isCur { zoomChanged(z) } },
                                  onSingleTap: { toggleChrome() })
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11yLabel(p))
        .accessibilityAddTraits(.isImage)
        .accessibilityHint(prints.count > 1 ? LTCopy.s116aViewerSwipeA11y : "")
        .accessibilityAction(named: LTCopy.s116aViewerInfo) { showInfo = true }
    }

    private func a11yLabel(_ p: MemoryPrintS104) -> String {
        var parts = [ProfileCalendarRulesV143.dayTitle(p.captured)]
        if p.showsTime { parts.append(LTCopy.s104ViewerPhotoA11y(time: HomeV134Rules.clock(p.captured))) }
        if !p.tags.isEmpty { parts.append(p.tags.map { "#" + $0 }.joined(separator: " ")) }
        return parts.joined(separator: "、")
    }

    private func zoomChanged(_ z: Bool) {
        zoomed = z
        if !z { chrome = true }                                              // 小さく もどしたら バーも もどす
    }

    private func toggleChrome() { chrome.toggle() }

    // MARK: 上(とじる ・ 日付 ・ 時刻と 場所)

    private var topBar: some View {
        HStack(spacing: 8) {
            LTCloseButton(style: .glass) { LTHaptics.play(.sheet); onClose() }.accessibilityIdentifier("memories.viewer.close")
            VStack(spacing: 2) {
                Text(currentItem.map { ProfileCalendarRulesV143.dayTitle($0.captured) } ?? title)
                    .ltText(.title).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                let sub = currentItem.map(MemoriesPrintRulesS104.subtitle) ?? ""
                if !sub.isEmpty {
                    Text(sub).ltText(.caption, monospacedDigit: true).foregroundStyle(LTText.secondaryInk).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(nil, value: current)
            Color.clear.frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).accessibilityHidden(true)
        }
        .padding(.horizontal, 12).padding(.top, 2)
        .accessibilityElement(children: .contain)                          // 中の とじる ボタンの 名前(memories.viewer.close)を 上書き しない
        .accessibilityIdentifier("memories.viewer.top")
    }

    // MARK: 下の 小さな 列(Apple の 写真と 同じ ・ 指で 動かすと 写真も 動く ・ 押すと その 1枚)

    private var filmstrip: some View {
        GeometryReader { g in
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 2) {
                        ForEach(prints) { p in
                            Button { pick(p.id) } label: { thumb(p) }
                                .buttonStyle(.ltPlain(haptic: nil))               // 振動は pick(今の 1枚と ちがう 時 だけ)
                                .id(p.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, max(0, (g.size.width - Self.thumbSize.width) / 2), for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $stripID, anchor: .center)
                .onScrollPhaseChange { _, phase in stripScrolling = phase == .tracking || phase == .interacting || phase == .decelerating }
                // 最初の 1枚を まんなかに(はばが きまる 前の 位置は 使われない ので、はばが きまって から 合わせる)
                .onAppear { centerStrip(proxy) }
                .onChange(of: g.size.width) { _, _ in centerStrip(proxy) }
            }
        }
        .frame(height: Self.thumbSize.height)
        .accessibilityHidden(true)                                         // 読み上げは 写真の めくり(3本指)で
        .accessibilityIdentifier("memories.viewer.strip")
    }

    private func thumb(_ p: MemoryPrintS104) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let isCur = p.id == current
        return ZStack {
            if let t = p.thumbImage() { Image(uiImage: t).resizable().scaledToFill() } else { LTColor.surface3 }
        }
        .frame(width: Self.thumbSize.width, height: Self.thumbSize.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white, lineWidth: isCur ? 2 : 0))
        .opacity(isCur ? 1 : 0.72)
        .contentShape(shape)
    }

    private func centerStrip(_ proxy: ScrollViewProxy) {
        guard let c = current else { return }
        DispatchQueue.main.async { proxy.scrollTo(c, anchor: .center) }
    }

    private func pick(_ id: String) {
        guard id != current else { return }
        LTHaptics.play(.select)
        current = id
    }

    // MARK: 下の ガラスの バー(共有 ・ 保存 ・ 情報 ・ 消す)

    private var toolbar: some View {
        LGGlassGroup(spacing: 16) {
            HStack(spacing: 0) {
                tool("square.and.arrow.up", LTCopy.s104ViewerShare, id: "share", glass: true) { share() }
                Spacer(minLength: 12)
                HStack(spacing: 4) {
                    tool("square.and.arrow.down", LTCopy.s104ViewerSave, id: "save") { save() }
                    tool(showInfo ? "info.circle.fill" : "info.circle", LTCopy.s116aViewerInfo, id: "info") { LTHaptics.play(.sheet); showInfo = true }
                }
                .padding(.horizontal, 6)
                .ltGlass(in: Capsule(), interactive: true)
                Spacer(minLength: 12)
                tool("trash", LTCopy.s104ViewerDelete, id: "delete", glass: true) { LTHaptics.play(.warning); confirmDelete = true }
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder private func tool(_ icon: String, _ label: String, id: String, glass: Bool = false, _ run: @escaping () -> Void) -> some View {
        let button = Button(action: run) {
            Image(systemName: icon).font(LTFont.fixed(19, weight: .medium)).foregroundStyle(LTColor.ink)
                .frame(width: Self.toolSize, height: Self.toolSize).contentShape(Circle())
        }
        .buttonStyle(LTPressStyle(.icon, haptic: nil))
        .accessibilityLabel(label)
        .accessibilityIdentifier("memories.viewer.\(id)")
        if glass { button.ltGlass(in: Circle(), interactive: true) } else { button }
    }

    // MARK: 絵(今の 1枚と となり だけ ・ main の 外で 縮める)

    private func loadAround() async {
        let i = index
        let near = Set(prints.indices.filter { abs($0 - i) <= 1 }.map { prints[$0].id })
        images = images.filter { near.contains($0.key) }
        for j in [i, i + 1, i - 1] where prints.indices.contains(j) {
            let p = prints[j]
            guard images[p.id] == nil, let data = p.data() else { continue }
            let px = MemoriesPrintRulesS104.fullPixel
            let img = await Task.detached(priority: .userInitiated) { MemoriesPrintRulesS104.decode(data, maxPixel: px) }.value
            guard !Task.isCancelled else { return }
            if let img { images[p.id] = img }
        }
    }

    // MARK: 共有 ・ 保存 ・ 消す

    private func share() {
        guard let p = currentItem else { return }
        LTHaptics.play(.sheet)
        Task { @MainActor in
            if p.isVideo, let v = p.video(), let url = await v.resolve() { shareItems = [url]; return }
            guard let data = p.data(), let img = UIImage(data: data) else { LTHaptics.play(.warning); return }
            shareItems = [img]
        }
    }

    private func save() {
        guard let p = currentItem else { return }
        Task { @MainActor in
            if p.isVideo, let v = p.video(), let url = await v.resolve(), UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path) {
                UISaveVideoAtPathToSavedPhotosAlbum(url.path, nil, nil, nil)
            } else if let data = p.data(), let img = UIImage(data: data) {
                UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
            } else {
                LTHaptics.play(.warning); toasts.show(LTCopy.s104ViewerSaveFailed, kind: .error); return
            }
            LTHaptics.play(.success)
            toasts.show(LTCopy.s104ViewerSaved, kind: .success)
        }
    }

    private func deleteCurrent() {
        guard let p = currentItem else { return }
        let i = index
        onDelete(p)
        LTHaptics.play(.tap)
        withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) {
            prints.removeAll { $0.id == p.id }
            images[p.id] = nil
            current = prints.isEmpty ? nil : prints[min(i, prints.count - 1)].id
        }
        if prints.isEmpty { onClose() }
    }
}

// MARK: - 情報(ⓘ):日付 ・ ひとこと ・ タグ ・ 場所 ・ 音楽 ・ 9:00 に ひらいた こと

struct MemoriesInfoSheetS116: View {
    let item: MemoryPrintS104

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(ProfileCalendarRulesV143.dayTitle(item.captured)).ltText(.title).foregroundStyle(LTColor.ink)
                    .accessibilityAddTraits(.isHeader)
                if item.showsTime {
                    Text(HomeV134Rules.clock(item.captured)).ltText(.caption, monospacedDigit: true).foregroundStyle(LTText.secondaryInk)
                }
            }
            if let c = item.caption?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty {
                Text(c).ltText(.body).foregroundStyle(LTColor.ink).fixedSize(horizontal: false, vertical: true)
            }
            if !item.tags.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { tagChips }
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { tagChips } }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LTCopy.s116aViewerTagsA11y + "、" + item.tags.joined(separator: "、"))
            }
            VStack(spacing: 0) {
                if let place = item.place?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty {
                    row("mappin.and.ellipse", place, a11y: LTCopy.s116aViewerPlaceA11y)
                    divider
                }
                if let music = item.music {
                    row("music.note", music, a11y: LTCopy.s116aViewerMusicA11y)
                    divider
                }
                if item.showsTime {
                    row("lock.open", HomeV134Rules.waitedLabel(captured: item.captured), sub: LTCopy.s116aViewerOpened)
                    divider
                }
                row("lock", LTCopy.s116aViewerOnlyYou, sub: LTCopy.s104MemoriesForever)
            }
            .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.horizontal, LTSpacing.l)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .preferredColorScheme(.dark)
    }

    private var tagChips: some View {
        ForEach(item.tags, id: \.self) { t in
            Text("#" + t).ltText(.buttonSmall).foregroundStyle(LTColor.ink).lineLimit(1)
                .padding(.horizontal, 12).frame(height: 32).background(LTColor.surface2, in: Capsule())
        }
    }

    private var divider: some View { Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, 52) }

    private func row(_ icon: String, _ text: String, sub: String? = nil, a11y: String? = nil) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(LTFont.fixed(17, weight: .medium)).foregroundStyle(LTColor.ink2).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).ltText(.body).foregroundStyle(LTColor.ink).lineLimit(2)
                if let sub { Text(sub).ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(2) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(a11y.map { "\($0)、\(text)" } ?? [text, sub].compactMap { $0 }.joined(separator: "、"))
    }
}

// MARK: - 写真の ズーム(UIScrollView ・ Apple の 写真と 同じ ふるまい)

/// S116A:つまんで 1〜4倍 ・ 2回 タップで その 場所を 2.5倍(もう 2回で もどる)・ 大きい 時は 動かせる(はしで はねる)・
/// 1回 タップ(2回 タップでは ない 時)で 上下の バーを 出す / かくす。等倍の 時は 外の めくり ・ 下へ はらう を じゃましない
struct ZoomablePhotoS116: UIViewRepresentable {
    var image: UIImage?
    /// DEBUG の 見本(はじめから 大きく)
    var startZoom: CGFloat = 1
    var onZoomChange: (Bool) -> Void
    var onSingleTap: () -> Void

    func makeUIView(context: Context) -> ZoomPhotoScrollS116 {
        let v = ZoomPhotoScrollS116()
        v.pendingZoom = startZoom > 1.01 ? startZoom : nil
        return v
    }

    func updateUIView(_ v: ZoomPhotoScrollS116, context: Context) {
        v.onZoomChange = onZoomChange
        v.onSingleTap = onSingleTap
        v.setImage(image)
    }
}

final class ZoomPhotoScrollS116: UIScrollView, UIScrollViewDelegate {
    static let maxZoom: CGFloat = 4
    static let doubleTapZoom: CGFloat = 2.5

    let imageView = UIImageView()
    var onZoomChange: ((Bool) -> Void)?
    var onSingleTap: (() -> Void)?
    var pendingZoom: CGFloat?
    private var zoomed = false
    private var fittedSize: CGSize = .zero
    private var fittedAspect: CGFloat = 0

    init() {
        super.init(frame: .zero)
        delegate = self
        backgroundColor = .clear
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        bouncesZoom = true
        minimumZoomScale = 1
        maximumZoomScale = Self.maxZoom
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        addSubview(imageView)
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        double.numberOfTapsRequired = 2
        addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: self, action: #selector(singleTapped))
        single.require(toFail: double)
        addGestureRecognizer(single)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setImage(_ img: UIImage?) {
        guard imageView.image !== img else { return }
        imageView.image = img
        setNeedsLayout()
    }

    /// 枠の 中に 収まる 大きさ(縦横比 そのまま)
    static func fit(aspect: CGFloat, in box: CGSize) -> CGSize {
        guard aspect > 0, box.width > 0, box.height > 0 else { return .zero }
        let w = min(box.width, box.height * aspect)
        return CGSize(width: w, height: w / aspect)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let aspect = imageView.image.map { $0.size.width / max(1, $0.size.height) } ?? 0.75
        // 大きさ ・ 縦横比が かわった 時 だけ 等倍に もどして 置きなおす(小さな 絵 → 大きな 絵 は 同じ 形 なので 大きさは そのまま)
        if fittedSize != bounds.size || abs(fittedAspect - aspect) > 0.001 {
            fittedSize = bounds.size; fittedAspect = aspect
            zoomScale = 1
            let fit = Self.fit(aspect: aspect, in: bounds.size)
            imageView.frame = CGRect(origin: .zero, size: fit)
            contentSize = fit
            if let z = pendingZoom { pendingZoom = nil; setZoomScale(z, animated: false) }
        }
        centerImage()
    }

    private func centerImage() {
        var f = imageView.frame
        f.origin.x = f.width < bounds.width ? (bounds.width - f.width) / 2 : 0
        f.origin.y = f.height < bounds.height ? (bounds.height - f.height) / 2 : 0
        imageView.frame = f
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerImage(); report() }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) { report() }

    private func report() {
        let z = zoomScale > 1.01
        guard z != zoomed else { return }
        zoomed = z
        onZoomChange?(z)
    }

    @objc private func doubleTapped(_ g: UITapGestureRecognizer) {
        if zoomScale > 1.01 { setZoomScale(1, animated: true); return }
        let p = g.location(in: imageView)
        let w = bounds.width / Self.doubleTapZoom, h = bounds.height / Self.doubleTapZoom
        zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
    }

    @objc private func singleTapped() { onSingleTap?() }
}
