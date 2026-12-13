// v147 S9:自分の Profile の [Friends] の 入口と Pinned。12/17 までは ピンは 端末の 中だけ(LocalPinSourceV147)。見本:design/v147/reference/MyPinsSection.swift
// MyPinsSectionV147.swift — Lattag v146
// 自分の Profile：［Friends］の入口（顔が3つ重なるだけ。数なし）と「Pinned」（Friendだけ）。
// あいている所は「＋ ピンを足す」→ のせた写真からえらぶシート。えらぶと、プリントが舞台に着いた時に「カチッ」。
// 12/17 までは、ピンは端末の中だけ（LocalPinSourceV147）。Friend の端末に届けるのは、スキーマを変えたあと。
// モック：parts/app.js の pfFrRender / pfStageRender / pinPickerOpen / pvUnpin / openMyPin

import SwiftUI
import SwiftData

/// F-E-11:友だちが 0人の 時は［Friends］を 置かない(見えない ボタンを 押せたり 読み上げたり しない)。0人の 招待は 同じ 画面の「送る」
enum FriendsEntryRulesV21 {
    static func shows(friendCount: Int) -> Bool { friendCount > 0 }
}

/// ［Friends］：アイコンが3つ重なったボタン。数は出さない → Friends シートの「Friends」タブ
struct FriendsEntryPillV147: View {
    let friends: [PersonV147]
    /// v165b:新しく 友だちに なった 人(アイコンに 小さく NEW)
    var newIDs: Set<String> = []
    /// 段階100:プロフィールの 1つの カードの 中の 行(横いっぱい ・ 箱は 呼ぶ 側)
    var asRow = false
    var action: () -> Void
    var body: some View {
        if FriendsEntryRulesV21.shows(friendCount: friends.count) { if asRow { row } else { pill } }
    }

    private var faces: some View {
        HStack(spacing: -8) {
            ForEach(friends.sorted { newIDs.contains($0.id) && !newIDs.contains($1.id) }.prefix(5)) { f in
                AvatarViewV147(f, size: 28).overlay(Circle().stroke(LTColor.surface2, lineWidth: 2))
                    .overlay(alignment: .topTrailing) {
                        if newIDs.contains(f.id) {
                            Text("NEW").font(LTFont.stamp(7)).foregroundStyle(LTColor.limeInk).padding(.horizontal, 3).frame(height: 11)
                                .background(LTColor.lime, in: Capsule()).offset(x: 6, y: -5)
                        }
                    }
            }
        }
    }

    private var row: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                faces.frame(width: 64, alignment: .leading)
                Text("Friends").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3)
            }
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.lt(.card))
        .accessibilityLabel("Friendsを見る")
    }

    private var pill: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                HStack(spacing: -8) {
                    ForEach(friends.sorted { newIDs.contains($0.id) && !newIDs.contains($1.id) }.prefix(5)) { f in
                        AvatarViewV147(f, size: 28).overlay(Circle().stroke(Color(hex6: 0x151517), lineWidth: 2))
                            .overlay(alignment: .topTrailing) {
                                if newIDs.contains(f.id) {
                                    Text("NEW").font(LTFont.stamp(7)).foregroundStyle(LTColor.limeInk).padding(.horizontal, 3).frame(height: 11)
                                        .background(LTColor.lime, in: Capsule()).offset(x: 6, y: -5)
                                }
                            }
                    }
                }
                Text("Friends").font(LTFont.ui(13.5, weight: .heavy)).padding(.leading, 10)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(LTColor.ink3).padding(.leading, 6)
            }
            .padding(.leading, 8).padding(.trailing, 14).frame(height: 44)
            .background(Color(hex6: 0x151517), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
        }
        .buttonStyle(PressScaleV147(scale: 0.96))
        .accessibilityLabel("Friendsを見る")
    }
}

struct MyPinsSectionV147: View {
    let me: String                                  // 自分の uid
    var meRecordName: String?
    var meUserID: String = ""
    var source: PinSourceV147 = LocalPinSourceV147()
    @Query private var allPhotos: [LaterPhoto]
    /// のせた 写真だけ(7日の間・自分の 物・グループごとの 写しは 1つに)
    private var recentPosted: [PinnedPhotoV147] {
        var seen = Set<String>()
        return allPhotos.filter { $0.isPosted && !$0.postDeclined && !$0.isVideo && !DailyExposureRules.isExpired(capturedAt: $0.captureDate, now: .now) && ($0.authorCloudKitUserRecordName == meRecordName || $0.owner?.id.uuidString == meUserID) }
            .sorted { $0.captureDate > $1.captureDate }
            .compactMap { p in seen.insert(p.dedupeKey).inserted ? PinnedPhotoV147(id: p.id.uuidString, takenAt: p.captureDate, waited: max(0, p.unlockDate.timeIntervalSince(p.captureDate)), tags: p.tags) : nil }
    }
    @Namespace private var ns
    @State private var pins: [PinnedPhotoV147] = []
    @State private var center = 0
    @State private var viewerIndex: Int?
    @State private var picking = false
    @State private var landed = 0                   // カチッ
    @State private var stageID = UUID()
    @State private var freshID: String?

    private var items: [StageItemV147] { pins.map(StageItemV147.pin) + (pins.count < 3 ? [.add] : []) }

    var body: some View {
        VStack(spacing: 0) {
            SectionHeadV148(title: "Pinned", note: String(localized: "友だちだけ"))
            PinRowV147(owner: me, pins: pins, editable: true, liftedPinID: viewerIndex.map { pins[$0].id }, namespace: ns,
                       onOpen: { i in withAnimation(.spring(duration: 0.5, bounce: 0.1)) { viewerIndex = i } }, onAdd: { picking = true })
        }
        .overlay {
            if let i = viewerIndex, pins.indices.contains(i) {
                PinViewerV147(owner: me, pins: pins, index: Binding(get: { i }, set: { viewerIndex = $0 }), namespace: ns, mine: true,
                          onClose: { center = viewerIndex ?? 0; withAnimation(.spring(duration: 0.47, bounce: 0.08)) { viewerIndex = nil } },
                          onUnpin: unpin)
            }
        }
        .fullScreenCover(isPresented: $picking) {
            // 黒い 1枚の 画面(カレンダーの 思い出)。9:00 の 約束で まだ ひらいて いない 物は 鍵
            let now = Date.now
            PinPickerSheetV147(pinned: pins, shots: recentPosted.map { PinPickShotV147(pin: $0, open: OwnReveal.isOpen(takenAt: $0.takenAt, now: now)) },
                               now: now, image: thumb) { pick($0) }
        }
        .onAppear {
            // 写真が 消えて 読めない ピンは、舞台から 静かに 外す
            let alive = Set(allPhotos.map { $0.id.uuidString })
            let kept = source.myPins().filter { alive.contains($0.id) }
            if kept.count != source.myPins().count { source.setMyPins(kept) }
            pins = kept
        }
    }

    @ViewBuilder private var caption: some View {
        if let it = items[safe: center] {
            HStack(spacing: 10) {
                if let p = it.pin {
                    Text(PinFormatV147.day(p.takenAt)).font(LTFont.stamp(12)).foregroundStyle(LTColor.ink)
                    Text(p.tags.map { "#" + $0 }.joined(separator: " ")).foregroundStyle(LTColor.ink2)
                } else {
                    Text("投稿した写真から、えらべます").foregroundStyle(LTColor.ink2)
                }
            }
            .font(LTFont.ui(13, weight: .bold))
        }
    }

    /// えらぶ 画面の サムネ:端末(CloudKit から 来た 物も)の 写真を 1回 だけ 縮めて 置き場に
    private func thumb(_ id: String) async -> UIImage? {
        guard let p = allPhotos.first(where: { $0.id.uuidString == id }), !p.imageData.isEmpty else { return nil }
        return await LayerImageCache.photo(p.imageData, key: "pinpick-\(id)", maxPixel: PinPickerRulesV147.thumbPixel)
    }

    private func pick(_ p: PinnedPhotoV147) {
        guard pins.count < 3, !pins.contains(p) else { return }
        picking = false
        pins.append(p); source.setMyPins(pins)
        center = pins.count - 1
        Task { try? await Task.sleep(for: .milliseconds(720)); landed += 1; LTHaptics.play(.pinned) }   // 舞台に着いた時（モックと同じ 0.72 秒）
    }

    private func unpin(_ p: PinnedPhotoV147) {
        pins.removeAll { $0.id == p.id }; source.setMyPins(pins)
        // 7日をすぎた写真なら、ここで「7日で消える」処理にもどす（その日にえらんだ1枚は、カレンダーにのこる）
        viewerIndex = nil; center = max(0, center - 1)
    }
}

// MARK: - ピンを えらぶ(カレンダーの 思い出の 形)

/// ピンを えらぶ 1枚:のせた 写真 + 9:00 の 約束で ひらいて いるか(OwnReveal)
struct PinPickShotV147: Identifiable, Hashable {
    let pin: PinnedPhotoV147
    var open: Bool = true
    var id: String { pin.id }
}

/// ピンを えらぶ 画面の きまり(テストで 見る)。
/// 黒い 1枚の 画面 ・ 4列の 縦長の マス(3:4 ・ 角丸 12 ・ すき間 4)・ 左下に 小さな 日の 数字(S116A:写真に 大きな 字を 重ねない)・ 月の 見出し。
/// 古い 月が 上 ・ いちばん 新しい 日が 下(ひらくと 下に いる)。きょうの マスは 写真なしの 鍵(9:00 の 約束)
enum PinPickerRulesV147 {
    static let maxPins = 3
    static let columns = 4
    static let gap: CGFloat = 4
    static let tileRadius: CGFloat = 12
    static let tileAspect: CGFloat = 3 / 4
    /// サムネの 長い 辺(1回 だけ 縮めて キャッシュ ・ 毎コマ 作らない)
    static let thumbPixel: CGFloat = 360

    /// 日ごと(1日 1マス ・ 2枚目は 左上の 小窓)/ すべて(1枚 1マス)
    enum Mode: String, CaseIterable, Identifiable {
        case days, all
        var id: String { rawValue }
        var symbol: String { self == .days ? "rectangle.inset.topleft.filled" : "square.grid.2x2.fill" }
        var label: String { self == .days ? String(localized: "日ごと") : String(localized: "すべて") }
    }

    struct Tile: Identifiable, Hashable {
        let id: String
        /// その日(9:00 で 区切る 日の はじまり)
        let day: Date
        /// nil = 鍵(きょう ・ まだ ひらいて いない 日)。写真は 出さない
        let main: PinPickShotV147?
        /// 日ごとの 時 だけ:その日の 2枚目
        let inset: PinPickShotV147?
        var locked: Bool { main == nil }
    }

    struct Month: Identifiable, Hashable {
        let id: String
        let start: Date
        let tiles: [Tile]
    }

    /// その日の 写真が 2枚 以上 ある 日が あるか(なければ 切りかえは 出さない)
    static func hasPairs(_ shots: [PinPickShotV147], calendar: Calendar = .current) -> Bool {
        Dictionary(grouping: shots.filter(\.open)) { LaterDay.start(of: $0.pin.takenAt, calendar: calendar) }.values.contains { $0.count >= 2 }
    }

    static func months(_ shots: [PinPickShotV147], mode: Mode, now: Date, calendar: Calendar = .current) -> [Month] {
        guard !shots.isEmpty else { return [] }
        let today = LaterDay.start(of: now, calendar: calendar)
        var byDay = Dictionary(grouping: shots) { LaterDay.start(of: $0.pin.takenAt, calendar: calendar) }
        if byDay[today] == nil { byDay[today] = [] }
        var tiles: [Tile] = []
        for day in byDay.keys.sorted() {
            let key = LaterDay.key(for: day, calendar: calendar)
            // きょう(9:00 から 次の 9:00 まで)の 写真は ひらいて いても 鍵(プロフィールの アーカイブと 同じ)
            let open = day >= today ? [] : (byDay[day] ?? []).filter(\.open).sorted { $0.pin.takenAt < $1.pin.takenAt }
            if open.isEmpty { tiles.append(Tile(id: "lock-\(key)", day: day, main: nil, inset: nil)); continue }
            switch mode {
            case .days: tiles.append(Tile(id: "day-\(key)", day: day, main: open[0], inset: open.count > 1 ? open[1] : nil))
            case .all: tiles += open.map { Tile(id: $0.id, day: day, main: $0, inset: nil) }
            }
        }
        var months: [Month] = []
        for t in tiles {
            let c = calendar.dateComponents([.year, .month], from: t.day)
            let id = String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
            if months.last?.id == id {
                let m = months.removeLast()
                months.append(Month(id: id, start: m.start, tiles: m.tiles + [t]))
            } else {
                months.append(Month(id: id, start: calendar.date(from: c) ?? t.day, tiles: [t]))
            }
        }
        return months
    }

    /// えらべるか:ひらいて いて ・ まだ ピンして いなくて ・ あきが ある
    static func canSelect(_ tile: Tile, pinned: Set<String>, pinnedCount: Int) -> Bool {
        guard let m = tile.main, m.open else { return false }
        return !pinned.contains(m.id) && pinnedCount < maxPins
    }

    static func dayNumber(_ d: Date, calendar: Calendar = .current) -> String { "\(calendar.component(.day, from: d))" }
}

/// ピンする 写真を えらぶ:黒い 1枚の 画面(カレンダーの 思い出)。マスを 押すと 少し 寄って ✓ → 下の ライムの「ピンする」で 決める。
/// ピンして いる 物は 暗く + ピンの しるし(押せない)。きょうの マスは 鍵(押すと コツコツ)
struct PinPickerSheetV147: View {
    let pinned: [PinnedPhotoV147]
    let shots: [PinPickShotV147]
    var now: Date = .now
    /// サムネ(1回 だけ 縮めた 物)
    var image: @MainActor (String) async -> UIImage?
    var onPick: (PinnedPhotoV147) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode: PinPickerRulesV147.Mode
    @State private var selected: PinPickShotV147?
    @Namespace private var modeNS

    init(pinned: [PinnedPhotoV147], shots: [PinPickShotV147], now: Date = .now, mode: PinPickerRulesV147.Mode = .days, selectedID: String? = nil,
         image: @escaping @MainActor (String) async -> UIImage?, onPick: @escaping (PinnedPhotoV147) -> Void) {
        self.pinned = pinned; self.shots = shots; self.now = now; self.image = image; self.onPick = onPick
        let start = PinPickerRulesV147.hasPairs(shots) ? mode : .days
        _mode = State(initialValue: start)
        let visible = Set(PinPickerRulesV147.months(shots, mode: start, now: now).flatMap { $0.tiles.compactMap { $0.main?.id } })
        _selected = State(initialValue: shots.first { $0.id == selectedID && visible.contains($0.id) })
    }

    private var pinnedIDs: Set<String> { Set(pinned.map(\.id)) }
    private var months: [PinPickerRulesV147.Month] { PinPickerRulesV147.months(shots, mode: mode, now: now) }
    private var anim: Animation { LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion) }

    var body: some View {
        ScrollView {
            let ms = months
            if ms.isEmpty {
                Text("投稿した写真から、えらべます").font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .frame(maxWidth: .infinity).padding(.top, 120)
            } else {
                VStack(alignment: .leading, spacing: 22) {          // 7日 ぶん だけ なので 遅延の 列に しない(下から ひらく 時に 空白が 出ない)
                    ForEach(ms) { m in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(m.start, format: .dateTime.year().month(.wide))
                                .font(LTFont.ui(22, weight: .bold)).foregroundStyle(LTColor.ink)
                                .padding(.leading, 4)
                                .accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: PinPickerRulesV147.gap), count: PinPickerRulesV147.columns),
                                      spacing: PinPickerRulesV147.gap) {
                                ForEach(m.tiles) { cell($0) }
                            }
                        }
                    }
                    footnote
                }
                .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 12)
            }
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)  // いちばん 新しい 日(下)から
        .defaultScrollAnchor(.top, for: .alignment)          // S116A:少ない 時は 上に 寄せる(上に 大きな 空きを 作らない)
        .scrollIndicators(.hidden)
        .modifier(PinPickerBarsV147(top: header, bottom: bottomBar))
        .background(LTColor.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationBackground(LTColor.bg)
        .onChange(of: mode) { _, m in
            // 日ごとに もどした 時、2枚目を えらんで いたら はずす(見えない 物を ピンしない)
            if m == .days, let s = selected, !months.contains(where: { $0.tiles.contains { $0.main?.id == s.id } }) { selected = nil }
        }
    }

    // MARK: 上:ガラスの もどる + 題

    /// S116A:Apple の ナビの 形(左に もどる ・ まんなかに 題 17pt)
    private var header: some View {
        HStack(spacing: 8) {
            LTCircleButton(systemImage: "chevron.left", label: String(localized: "もどる"), style: .glass, size: 44) { dismiss() }
            Text("ピンする写真").font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).accessibilityHidden(true)
        }
        .padding(.horizontal, 10).padding(.bottom, 6)
    }

    // MARK: マス

    private func cell(_ t: PinPickerRulesV147.Tile) -> some View {
        let on = t.main.map { pinnedIDs.contains($0.id) } ?? false
        let sel = t.main != nil && t.main?.id == selected?.id
        return Button { tap(t) } label: {
            PinPickTileV147(tile: t, pinned: on, selected: sel, showsInset: mode == .days, reduceMotion: reduceMotion, image: image)
        }
        .buttonStyle(.lt(.card, haptic: nil))
        .disabled(on)
        .accessibilityLabel(label(t, pinned: on))
        .accessibilityAddTraits(sel ? .isSelected : [])
    }

    private func label(_ t: PinPickerRulesV147.Tile, pinned on: Bool) -> String {
        guard let m = t.main else { return PinFormatV147.day(t.day) + " " + PhotoDevelop.lockedNote }
        return String(localized: "\(PinFormatV147.day(m.pin.takenAt))の写真") + (on ? String(localized: "（ピンしている）") : String(localized: "をピンする"))
    }

    private func tap(_ t: PinPickerRulesV147.Tile) {
        guard PinPickerRulesV147.canSelect(t, pinned: pinnedIDs, pinnedCount: pinned.count), let m = t.main else {
            LTHaptics.play(.notYet); return                 // 鍵:叱らない コツコツ
        }
        withAnimation(anim) { selected = selected?.id == m.id ? nil : m }
        LTHaptics.play(.select)
    }

    // MARK: 下:切りかえ(2枚の 日が ある 時 だけ)+ ライムの「ピンする」(えらんだ 時 だけ)

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if PinPickerRulesV147.hasPairs(shots) { modeToggle }
            Spacer(minLength: 0)
            if selected != nil {
                PrimaryButton(title: String(localized: "ピンする"), systemImage: "pin.fill", size: .hero) { confirm() }
                    .fixedSize()
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.9, anchor: .trailing).combined(with: .opacity))
            }
        }
        .frame(minHeight: 62)
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 6)
        .animation(anim, value: selected)
    }

    private var modeToggle: some View {
        HStack(spacing: 2) {
            ForEach(PinPickerRulesV147.Mode.allCases) { m in
                Button { withAnimation(anim) { mode = m } } label: {
                    Image(systemName: m.symbol)
                        .font(LTFont.fixed(15, weight: .bold))
                        .foregroundStyle(mode == m ? LTColor.bg : LTColor.ink)
                        .frame(width: 48, height: 44)
                        .background {
                            if mode == m { Capsule().fill(LTColor.ink).matchedGeometryEffect(id: "mode", in: modeNS) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.lt(.icon, haptic: .select))
                .accessibilityLabel(m.label)
                .accessibilityAddTraits(mode == m ? .isSelected : [])
            }
        }
        .padding(3)
        .ltGlass(in: Capsule(), interactive: true)
    }

    private var footnote: some View {
        VStack(spacing: 4) {
            Label("投稿した写真から3枚まで。友だちだけに見えます", systemImage: "lock")
            Text("ピンしている間は、7日たっても消えません")
        }
        .font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity).padding(.top, 8)
    }

    private func confirm() {
        guard let s = selected, !pinnedIDs.contains(s.id), pinned.count < PinPickerRulesV147.maxPins else { return }
        onPick(s.pin)                                       // 舞台に 着いた 時の カチッは 呼ぶ 側(pick)
    }
}

/// 1マス:写真(1回 縮めた サムネ)・ 左上に 2枚目の 小窓 ・ 左下に 小さな 日の 数字(S116A ・ 鍵の 日は まんなかに 鍵)。
/// えらぶと 写真が 少し 寄り(マスの 大きさは 変えない)、白い ふち + 白い ✓。ピン中は 暗く + ピンの しるし
struct PinPickTileV147: View {
    let tile: PinPickerRulesV147.Tile
    var pinned = false
    var selected = false
    var showsInset = true
    var reduceMotion = false
    var image: @MainActor (String) async -> UIImage?

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: PinPickerRulesV147.tileRadius, style: .continuous) }

    var body: some View {
        Color.clear
            .aspectRatio(PinPickerRulesV147.tileAspect, contentMode: .fit)
            .background {
                if let m = tile.main {
                    PinPickThumbV147(id: m.id, image: image)
                        .scaleEffect(selected && !reduceMotion ? 1.08 : 1)
                        .brightness(pinned ? -0.45 : 0)
                } else {
                    shape.fill(LTColor.surface2)
                }
            }
            .overlay(alignment: .topLeading) {
                if showsInset, let s = tile.inset {
                    PinPickThumbV147(id: s.id, image: image)
                        .frame(width: 28, height: 37)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(LTColor.bg, lineWidth: 1.5))
                        .padding(5)
                        .brightness(pinned ? -0.45 : 0)
                }
            }
            .overlay {
                if tile.locked { Image(systemName: "lock.fill").font(LTFont.fixed(14, weight: .semibold)).foregroundStyle(LTColor.ink2) }
            }
            .overlay(alignment: .bottomLeading) {
                Text(PinPickerRulesV147.dayNumber(tile.day)).font(LTFont.ui(13, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(tile.locked ? LTColor.ink2 : LTColor.ink)
                    .shadow(color: .black.opacity(tile.locked ? 0 : 0.5), radius: 2, y: 1)
                    .padding(.leading, 7).padding(.bottom, 6)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    badge("checkmark").transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                } else if pinned {
                    badge("pin.fill")
                }
            }
            .clipShape(shape)
            .overlay { if selected { shape.strokeBorder(LTColor.ink, lineWidth: 3) } }
            .contentShape(shape)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol).font(LTFont.fixed(11, weight: .heavy)).foregroundStyle(LTColor.bg)
            .frame(width: 22, height: 22).background(LTColor.ink, in: Circle())
            .padding(6)
    }
}

/// サムネ:置き場(LayerImageCache)で 1回 だけ 縮める。来るまでは 色の 気配
struct PinPickThumbV147: View {
    let id: String
    var image: @MainActor (String) async -> UIImage?
    @State private var ui: UIImage?
    var body: some View {
        Rectangle().fill(AvatarHueV147.of(id).gradient)
            .overlay { if let ui { Image(uiImage: ui).resizable().scaledToFill() } }
            .clipped()
            .task(id: id) { if ui == nil { ui = await image(id) } }
    }
}

/// 上の バー ・ 下の バー:iOS 26 は システムの やわらかい ふち(safeAreaBar + scrollEdgeEffect ・ 自作の ぼかしなし)、
/// それより 前は 動かない 黒の グラデ 1枚(毎コマ ぼかさない)
private struct PinPickerBarsV147<Top: View, Bottom: View>: ViewModifier {
    let top: Top
    let bottom: Bottom
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .safeAreaBar(edge: .top, spacing: 0) { top }
                .safeAreaBar(edge: .bottom, spacing: 0) { bottom }
                .scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    top.background(LinearGradient(colors: [LTColor.bg, LTColor.bg.opacity(0)], startPoint: .center, endPoint: .bottom).padding(.bottom, -20).ignoresSafeArea(edges: .top))
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    bottom.background(LinearGradient(colors: [LTColor.bg.opacity(0), LTColor.bg], startPoint: .top, endPoint: .center).padding(.top, -20).ignoresSafeArea(edges: .bottom))
                }
        }
    }
}

#if DEBUG
/// DEBUG:ピンを えらぶ 画面の 確認用(`-debugRoute pinpicker`)。見本の 写真(顔の 写らない 景色)。
/// `-debugPickSpan 7`(何日 さかのぼるか ・ 本物は 7日)・ `-debugPickMode all` ・ `-debugPickSel 1`(えらんだ 状態)・ `-debugPickEmpty YES`
enum PinPickerDebugV147 {
    @MainActor static func view() -> some View {
        let d = UserDefaults.standard, cal = Calendar.current, now = Date()
        let span = d.object(forKey: "debugPickSpan") == nil ? 7 : max(1, d.integer(forKey: "debugPickSpan"))
        let perDay = [2, 1, 3, 1, 0, 2, 1]                  // きのう から:2枚(1枚は まだ)・ 1 ・ 3 ・ 1 ・ なし ・ 2 ・ 1
        let today = LaterDay.start(of: now, calendar: cal)
        let keys = ["a", "b", "c", "e", "f"]
        var shots: [PinPickShotV147] = [], art: [String: String] = [:]
        if !d.bool(forKey: "debugPickEmpty") {
            for i in 0..<span {
                let day = cal.date(byAdding: .day, value: -(i + 1), to: today) ?? today
                for k in 0..<perDay[i % perDay.count] {
                    let id = "dbg-pick-\(i)-\(k)"
                    art[id] = keys[(i * 2 + k) % keys.count]
                    shots.append(PinPickShotV147(pin: PinnedPhotoV147(id: id, takenAt: day.addingTimeInterval(Double(3 + k * 3) * 3600), waited: 50_000, tags: []), open: !(i == 0 && k == 1)))
                }
            }
        }
        let pinned = shots.count > 3 ? [shots[3].pin] : []
        let sel = d.object(forKey: "debugPickSel") == nil ? nil : shots.filter { $0.open && !pinned.contains($0.pin) }[safe: d.integer(forKey: "debugPickSel")]?.id
        return PinPickerSheetV147(pinned: pinned, shots: shots, now: now, mode: d.string(forKey: "debugPickMode") == "all" ? .all : .days, selectedID: sel,
                                  image: { id in
                                      guard let k = art[id], let full = UIImage(named: "SampleScene_\(k)") else { return nil }
                                      return await full.byPreparingThumbnail(ofSize: CGSize(width: 270, height: 360))
                                  }, onPick: { _ in })
    }
}
#endif
