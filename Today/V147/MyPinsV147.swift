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
        .sheet(isPresented: $picking) {
            PinPickerSheetV147(pinned: pins, posted: recentPosted) { pick($0) }
                .presentationDetents([.large])                  // F-Z-19:写真の 一覧は 画面の 高さ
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

/// ピンする写真をえらぶ：のせた写真だけ。ピンしている物は ✓（押せない）
struct PinPickerSheetV147: View {
    let pinned: [PinnedPhotoV147]
    let posted: [PinnedPhotoV147]
    var onPick: (PinnedPhotoV147) -> Void
    @Environment(\.dismiss) private var dismiss
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                Text("PIN").font(LTFont.display(52))
                Spacer()
                CloseGlassButtonV147 { dismiss() }
            }
            Label("投稿した写真から3枚まで。友だちだけに見えます", systemImage: "lock")
                .font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.top, 12).padding(.bottom, 14)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(pinned + posted.filter { !pinned.contains($0) }) { p in
                    let on = pinned.contains(p)
                    Button { onPick(p) } label: {
                        PinPhotoV147(photoID: p.id).aspectRatio(3 / 4, contentMode: .fill)
                            .brightness(on ? -0.55 : 0)
                            .overlay(alignment: .bottomLeading) { Text(PinFormatV147.day(p.takenAt)).font(LTFont.display(15)).foregroundStyle(.white).padding(8) }
                            .overlay(alignment: .topTrailing) {
                                if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.black).frame(width: 24, height: 24).background(.white, in: Circle()).padding(8) }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PressScaleV147(scale: 0.94))
                    .disabled(on)
                    .accessibilityLabel(String(localized: "\(PinFormatV147.day(p.takenAt))の写真") + (on ? String(localized: "（ピンしている）") : String(localized: "をピンする")))
                }
            }
            Text("ピンしている間は、7日たっても消えません").font(LTFont.ui(12)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 14)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.top, 20)
        .presentationBackground(LTColor.sheet)
    }
}


