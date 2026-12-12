import SwiftUI
import SwiftData
import ImageIO
import UIKit

// S104:Memories の 写真を「チェキの プリント」で 見る。
// ・自分の 写真は ずっと のこる(端末 + 自分の iCloud の ME)。1年のこす 1枚を えらぶ 仕組みは なくした
// ・日を ひらくと 全画面の ビューア:白い ふち ・ 下が 厚い 余白(時刻 ・ ひとこと ・ タグ ・ 日付の スタンプ)・ やわらかい 影 ・ 少し 傾く。
//   よこに めくる(ページごとに 止まる ・ 動くのは 回転 ・ 大きさ ・ 不透明度 だけ)・ ピンチ / ダブルタップ / 長押しで 大きく
// ・下の 静かな バー:共有 ・ 保存 ・ 消す(確認つき)
// ・9:00 の きまりは 今の まま(ひらいて いない 日は 鍵の プリント ・ ビューアには 出さない)
// ・重さ:小さな 絵は 1回 だけ 縮めて キャッシュ(カレンダーと 同じ 300px)・ 大きな 絵は 今の 1枚と となり だけ main の 外で 縮める ・
//   動画は 今の 1枚 だけ 流す(音なしで はじまる)・ くり返しの 動きは なし

/// 1枚の プリント(Memories の 最近 ・ 日の ビューア)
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
    /// nil = 前の 版で のこした 写し(MEPickStore)
    var photoID: UUID? = nil
    /// 小さな 絵(300px ・ カレンダーと 同じ キャッシュ)
    var thumb: UIImage? = nil
    /// 大きな 絵の もと(取るのは main ・ 縮めるのは main の 外)
    var data: @MainActor () -> Data? = { nil }
    var video: @MainActor () -> ShotVideoSource? = { nil }
    /// まだ ひらいて いない(今日 ・ 9:00 まえ):鍵の プリント。押すと この 1行
    var lockedNote: String? = nil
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

    /// プリントの 傾き(-2.2° 〜 2.2° ・ id から 決まる ・ 毎回 同じ)
    static func tilt(_ id: String) -> Double {
        let h = id.unicodeScalars.reduce(UInt32(7)) { $0 &* 31 &+ $1.value }
        return Double(Int(h % 9) - 4) * 0.55
    }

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

    /// 「12.10」
    static func shortDate(_ d: Date, cal: Calendar = .current) -> String {
        "\(cal.component(.month, from: d)).\(String(format: "%02d", cal.component(.day, from: d)))"
    }

    /// スタンプ「'26 12 10」
    static func stamp(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yy MM dd"
        return "'" + f.string(from: d)
    }

    // MARK: 端末の 写真 → プリント

    @MainActor static func print(_ p: LaterPhoto, cal: Calendar = .current) -> MemoryPrintS104 {
        let day = cal.startOfDay(for: p.captureDate)
        return MemoryPrintS104(id: p.id.uuidString, day: day, dayKey: ExposureDayStore.dayKey(for: p.captureDate, calendar: cal), captured: p.captureDate,
                               tags: p.tags, caption: p.caption, isVideo: p.isVideo, videoMs: ShotVideoRules.ms(seconds: p.durationSeconds), photoID: p.id,
                               thumb: V64Images.image(key: "pc\(p.id)", data: p.imageData, maxPixel: 300),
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

    /// 最近の 列:まだ ひらいて いない 今日 ・ きのう(鍵)→ ひらいた 写真(新しい 順)
    @MainActor static func recent(photos: [LaterPhoto], now: Date = Date(), cal: Calendar = .current) -> [MemoryPrintS104] {
        var out: [MemoryPrintS104] = []
        let t0 = cal.startOfDay(for: now)
        for ago in 0...1 {
            guard let d = cal.date(byAdding: .day, value: -ago, to: t0) else { continue }
            let shots = photos.filter { cal.isDate($0.captureDate, inSameDayAs: d) && !OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: cal) }
            guard !shots.isEmpty else { continue }
            let note = ago == 0 ? ProfileRevealRulesV170.lockedNote : (ProfileRevealRulesV170.dayNote(shots.map(\.captureDate), now: now, calendar: cal) ?? ProfileRevealRulesV170.lockedNote)
            out.append(MemoryPrintS104(id: "locked-\(ago)", day: d, dayKey: ExposureDayStore.dayKey(for: d, calendar: cal), captured: d, showsTime: false, lockedNote: note))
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

// MARK: - プリント(白い ふち ・ 下が 厚い)

/// 小さな プリント(最近の 列)
struct MiniPrintS104: View {
    let item: MemoryPrintS104
    var width: CGFloat = 118

    var body: some View {
        let side: CGFloat = 7
        let photoW = width - side * 2
        VStack(spacing: 0) {
            ZStack {
                if item.lockedNote != nil { LockedDayFaceV170() }
                else if let t = item.thumb { Image(uiImage: t).resizable().scaledToFill() }
                else { LTColor.surface2 }
                if item.lockedNote == nil, item.isVideo {
                    VideoBadge(durationMs: item.videoMs, compact: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(5)
                }
            }
            .frame(width: photoW, height: photoW * 4 / 3).clipped()
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperInk).lineLimit(1)
                Spacer(minLength: 4)
                if item.lockedNote == nil, item.showsTime {
                    Text(HomeV134Rules.clock(item.captured)).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.paperInk2).monospacedDigit().lineLimit(1)
                }
            }
            .frame(width: photoW, height: 30)
        }
        .padding([.horizontal, .top], side)
        .background(RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous).fill(LTColor.chekiFrame)
            .shadow(color: .black.opacity(0.45), radius: 10, y: 6))
    }

    private var label: String {
        if item.lockedNote != nil {
            return Calendar.current.isDateInToday(item.day) ? LTCopy.s104MemoriesToday : LTCopy.s104MemoriesYesterday
        }
        return MemoriesPrintRulesS104.shortDate(item.captured)
    }
}

/// 大きな プリント(ビューア)
struct PrintCardS104: View {
    let item: MemoryPrintS104
    var image: UIImage?
    var width: CGFloat
    /// 今の 1枚 だけ 動画を 流す
    var playsVideo = false

    var body: some View {
        let side = (width * 0.05).rounded()
        let photoW = width - side * 2
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let image = image ?? item.thumb { Image(uiImage: image).resizable().scaledToFill() }
                else { LTColor.surface2 }
                if playsVideo, let v = item.video() {
                    ShotVideoView(source: v, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 8))   // 音なしで はじまる(右下で 音)
                } else if item.isVideo {
                    VideoBadge(durationMs: item.videoMs).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(10)
                }
            }
            .frame(width: photoW, height: photoW * 4 / 3).clipped()
            footer.frame(width: photoW, height: (width * 0.22).rounded(), alignment: .top).padding(.top, 12)
        }
        .padding([.horizontal, .top], side)
        .background(RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous).fill(LTColor.chekiFrame)
            .shadow(color: .black.opacity(0.55), radius: 26, y: 18))
    }

    private var footer: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.showsTime ? HomeV134Rules.clock(item.captured) : MemoriesPrintRulesS104.shortDate(item.captured))
                    .font(LTFont.ui(20, weight: .heavy)).foregroundStyle(LTColor.paperInk).monospacedDigit()
                if let c = item.caption?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty {
                    Text(c).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.handInk).lineLimit(1).minimumScaleFactor(0.8)
                }
                if !item.tags.isEmpty {
                    Text(item.tags.prefix(3).map { "#" + $0 }.joined(separator: " ")).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.paperInk2).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            DateStamp(text: MemoriesPrintRulesS104.stamp(item.captured), size: 12, onPaper: true).padding(.top, 5)
        }
    }
}

// MARK: - 日の ビューア(全画面)

struct MemoriesDayViewerS104: View {
    let title: String
    var startID: String?
    /// DEBUG の 見本(大きく した 所を 撮る)
    var startZoom: CGFloat = 1
    var onDelete: (MemoryPrintS104) -> Void = { _ in }
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var prints: [MemoryPrintS104]
    @State private var current: String?
    @State private var images: [String: UIImage] = [:]
    @State private var zoom: CGFloat = 1
    @State private var pinch: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var panStart: CGSize = .zero
    @State private var appeared = false
    @State private var confirmDelete = false
    @State private var shareItems: [Any]?
    @State private var toasts = LTToastCenter()

    init(title: String, prints: [MemoryPrintS104], startID: String? = nil, startZoom: CGFloat = 1,
         onDelete: @escaping (MemoryPrintS104) -> Void = { _ in }, onClose: @escaping () -> Void) {
        self.title = title; self.startID = startID; self.startZoom = startZoom; self.onDelete = onDelete; self.onClose = onClose
        _prints = State(initialValue: prints)
    }

    /// となりの プリントが 見える 幅
    static let peek: CGFloat = 26
    private var isZoomed: Bool { zoom > 1.01 || pinch > 1.01 }
    private var index: Int { prints.firstIndex { $0.id == current } ?? 0 }
    private var currentItem: MemoryPrintS104? { prints.indices.contains(index) ? prints[index] : nil }

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            GeometryReader { geo in
                // となりの プリントの はしが 少し 見える(めくれる ことが 字なしで わかる)
                let cardW = min(geo.size.width - 2 * Self.peek - 20, 340, (geo.size.height - 40) / 1.62)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(prints) { p in page(p, cardW: cardW).containerRelativeFrame(.horizontal).id(p.id) }
                    }.scrollTargetLayout()
                }
                .contentMargins(.horizontal, Self.peek, for: .scrollContent)
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollPosition(id: $current)
                .scrollDisabled(isZoomed)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 40)
            .safeAreaInset(edge: .top, spacing: 0) { top }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        }
        .ltToastHost(center: toasts)
        .preferredColorScheme(.dark)
        .onAppear {
            current = startID.flatMap { id in prints.first { $0.id == id }?.id } ?? prints.first?.id
            zoom = startZoom
            withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) { appeared = true }
        }
        .task(id: current) { await loadAround() }
        .onChange(of: current) { old, _ in
            guard old != nil else { return }                                  // はじめの 1枚を きめた 時は 鳴らさない
            LTHaptics.play(.select)
            zoom = 1; pinch = 1; pan = .zero; panStart = .zero
        }
        .confirmationDialog(LTCopy.s104ViewerDeleteTitle, isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(LTCopy.s104ViewerDelete, role: .destructive) { deleteCurrent() }
            Button(LTCopy.s104ViewerCancel, role: .cancel) {}
        } message: { Text(LTCopy.s104ViewerDeleteBody) }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { _ in shareItems = nil }.presentationDetents([.medium, .large])
        }
        .onKeyPress(.escape) { onClose(); return .handled }
    }

    // MARK: 1ページ

    private func page(_ p: MemoryPrintS104, cardW: CGFloat) -> some View {
        let isCur = p.id == current
        return PrintCardS104(item: p, image: images[p.id], width: cardW, playsVideo: isCur && appeared && !isZoomed)
            .rotationEffect(.degrees(isCur && isZoomed ? 0 : MemoriesPrintRulesS104.tilt(p.id)))
            .scaleEffect(isCur ? zoom * pinch : 1)
            .offset(isCur ? pan : .zero)
            .scrollTransition(.interactive, axis: .horizontal) { c, phase in
                c.rotationEffect(.degrees(reduceMotion ? 0 : phase.value * 6))
                    .scaleEffect(reduceMotion ? 1 : 1 - abs(phase.value) * 0.08)
                    .offset(y: reduceMotion ? 0 : abs(phase.value) * 22)
                    .opacity(1 - abs(phase.value) * 0.4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(isZoomed && !isCur ? 0 : 1)                              // 大きく した 時は その 1枚 だけ
            .zIndex(isCur ? 1 : 0)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { toggleZoom(at: 2.2) }
            .onLongPressGesture(minimumDuration: 0.35) { if !isZoomed { toggleZoom(at: 2.2) } }
            .simultaneousGesture(magnify)
            .simultaneousGesture(panGesture, including: isCur && isZoomed ? .all : .none)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LTCopy.s104ViewerPhotoA11y(time: p.showsTime ? HomeV134Rules.clock(p.captured) : MemoriesPrintRulesS104.shortDate(p.captured))
                                + (p.tags.isEmpty ? "" : " " + p.tags.map { "#" + $0 }.joined(separator: " ")))
            .accessibilityAddTraits(.isImage)
            .accessibilityAction(named: LTCopy.s104ViewerZoomA11y) { toggleZoom(at: 2.2) }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { v in pinch = v.magnification }
            .onEnded { v in
                let z = min(4, max(1, zoom * v.magnification))
                let wasZoomed = zoom > 1.01
                pinch = 1
                withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) {
                    zoom = z < 1.15 ? 1 : z
                    if zoom == 1 { pan = .zero; panStart = .zero }
                }
                if !wasZoomed, zoom > 1 { LTHaptics.play(.peek) }
            }
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { v in pan = CGSize(width: panStart.width + v.translation.width, height: panStart.height + v.translation.height) }
            .onEnded { _ in panStart = pan }
    }

    private func toggleZoom(at level: CGFloat) {
        let zoomIn = !isZoomed
        if zoomIn { LTHaptics.play(.peek) }
        withAnimation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)) {
            zoom = zoomIn ? level : 1
            pan = .zero; panStart = .zero
        }
    }

    // MARK: 上 ・ 下

    private var top: some View {
        HStack(spacing: 8) {
            LTCloseButton(size: 44) { LTHaptics.play(.sheet); onClose() }.accessibilityIdentifier("memories.viewer.close")
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Text(title).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
                if prints.count > 1 {
                    Text("\(index + 1) / \(prints.count)").font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).monospacedDigit()
                        .contentTransition(.numericText()).animation(LTMotion.list, value: index)
                }
            }
            Spacer(minLength: 0)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 4)
        .opacity(isZoomed ? 0 : 1).animation(LTMotion.list, value: isZoomed)
    }

    private var actions: some View {
        HStack(spacing: 2) {
            actionButton("square.and.arrow.up", LTCopy.s104ViewerShare, id: "share") { share() }
            actionButton("arrow.down.to.line", LTCopy.s104ViewerSave, id: "save") { save() }
            actionButton("trash", LTCopy.s104ViewerDelete, tint: LTColor.danger, id: "delete") { LTHaptics.play(.warning); confirmDelete = true }
        }
        .padding(.horizontal, 8).frame(height: 64)
        .ltGlass(in: Capsule())
        .padding(.top, 8).padding(.bottom, 10)
        .opacity(isZoomed ? 0 : 1).allowsHitTesting(!isZoomed).animation(LTMotion.list, value: isZoomed)
    }

    private func actionButton(_ icon: String, _ label: String, tint: Color = LTColor.ink, id: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(LTFont.fixed(18, weight: .bold))
                Text(label).font(LTFont.ui(11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(tint).frame(width: 76, height: 56).contentShape(Rectangle())
        }
        .buttonStyle(PressShrinkStyle(haptic: nil))
        .accessibilityIdentifier("memories.viewer.\(id)")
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
