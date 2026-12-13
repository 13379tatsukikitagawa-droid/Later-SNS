// v147 S7:ピンの 舞台と 現像。見本:design/v147/reference/PinStage.swift(名前に V147 を 付けて 今の アプリに 合わせた)
// PinStageV147.swift — Lattag v146
// ピンの舞台：3枚のプリント。まん中が前、左右は小さく後ろで暗い。床の線（下）をそろえる。ななめにはしない。
// ・開いた時：下から1枚ずつ（0.09秒ずつ）。はじめて見るピンだけ、v145 の現像エンジンで濃くなる（1.3秒）
// ・左右を押す／横になぞる → まわる（コツ）。まん中を押す → その場所から大きく（PinViewerV147）
// モック：parts/app.js の stageMake / stageSet / stageBind / pcDevelop、style.css の .pstage

import SwiftUI
import SwiftData

/// 舞台にのせる物：ピン、または「＋ ピンを足す」（自分の Profile で、3枚より少ない時だけ）
enum StageItemV147: Identifiable, Hashable {
    case pin(PinnedPhotoV147)
    case add
    var id: String { switch self { case .pin(let p): p.id; case .add: "add" } }
    var pin: PinnedPhotoV147? { if case .pin(let p) = self { p } else { nil } }
}

/// まん中からの位置。3枚の時はまわる（いつも左右に1枚ずつ）。2枚の時はまわらない
struct StageSlotV147 {
    enum Kind { case center, right, left, hidden }
    let kind: Kind
    init(index i: Int, center c: Int, count n: Int) {
        if n >= 3 {
            let d = ((i - c) % n + n) % n
            kind = d == 0 ? .center : d == 1 ? .right : d == n - 1 ? .left : .hidden
        } else {
            kind = i == c ? .center : (i < c ? .left : .right)
        }
    }
    var x: CGFloat { kind == .right ? 112 : kind == .left ? -112 : 0 }
    var scale: CGFloat { kind == .center ? 1 : kind == .hidden ? 0.6 : 0.66 }
    var dim: Double { kind == .center ? 1 : 0.36 }          // かけ算で暗く（モックの brightness(.36)）
    var z: Double { kind == .center ? 3 : 2 }
}

struct PinStageV147: View {
    let owner: String
    let items: [StageItemV147]
    @Binding var center: Int
    let namespace: Namespace.ID
    var liftedPinID: String?                 // 大きく見ている1枚（舞台からは消しておく＝持ち上げた）
    var onOpen: (Int) -> Void
    var onAdd: () -> Void = {}

    private let seen = SeenPinsV147.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: CGFloat = 0
    @State private var shown = false
    @State private var newPins: Set<String> = []
    @State private var selectTick = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                let s = StageSlotV147(index: i, center: center, count: items.count)
                card(item, index: i)
                    .scaleEffect(s.scale, anchor: .bottom)                       // 床の線をそろえる
                    .colorMultiply(Color(white: item == .add ? 1 : s.dim))
                    .saturation(s.kind == .center || item == .add ? 1 : 0.85)
                    .offset(x: s.x + drag)
                    .zIndex(s.z)
                    .opacity(s.kind == .hidden ? 0 : 1)
                    .offset(y: shown || reduceMotion ? 0 : 56)                    // 下から1枚ずつ
                    .opacity(shown || reduceMotion ? 1 : 0)
                    .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.62).delay(Double(i) * 0.09), value: shown)
                    .onTapGesture { tap(i, s) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label(item, s))
                    .accessibilityAddTraits(.isButton)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 262, alignment: .bottom)
        .padding(.top, 14).padding(.bottom, 20)
        .animation(.spring(duration: 0.5, bounce: 0.12), value: center)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { v in
                    guard abs(v.translation.width) > abs(v.translation.height) else { return }
                    drag = max(-34, min(34, v.translation.width * 0.3))          // なぞる間は少しだけついてくる
                }
                .onEnded { v in
                    withAnimation(.spring(duration: 0.45)) { drag = 0 }
                    if abs(v.translation.width) > 36, abs(v.translation.width) > abs(v.translation.height) {
                        step(v.translation.width < 0 ? 1 : -1)
                    }
                })
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { dir in step(dir == .increment ? 1 : -1) }
        .onAppear {
            let pins = items.compactMap(\.pin)
            newPins = Set(pins.filter { seen.isNew(owner: owner, pin: $0) }.map(\.id))   // 見たことがないピンだけ現像
            shown = true
            seen.markSeen(owner: owner, pins: pins)
        }
    }

    @ViewBuilder private func card(_ item: StageItemV147, index i: Int) -> some View {
        switch item {
        case .add:
            AddPrintCardV147()
        case .pin(let p):
            PrintCardV147(pin: p, width: 184, develop: newPins.contains(p.id) && !reduceMotion, delay: Double(i) * 0.09)
                .matchedGeometryEffect(id: "pin-\(owner)-\(p.id)", in: namespace, isSource: liftedPinID != p.id)
                .opacity(liftedPinID == p.id ? 0 : 1)
        }
    }

    private func tap(_ i: Int, _ s: StageSlotV147) {
        if items[i] == .add { onAdd(); return }
        if s.kind == .center { onOpen(i); return }
        center = i; selectTick += 1; LTHaptics.play(.select)
    }
    private func step(_ d: Int) {
        let n = items.count; guard n > 1 else { return }
        var c = center + d
        c = n >= 3 ? ((c % n) + n) % n : max(0, min(n - 1, c))
        guard c != center else { return }
        center = c; selectTick += 1; LTHaptics.play(.select)
    }
    private func label(_ item: StageItemV147, _ s: StageSlotV147) -> String {
        guard let p = item.pin else { return String(localized: "ピンを足す") }
        return s.kind == .center ? String(localized: "\(PinFormatV147.day(p.takenAt))の写真。大きく見る") : String(localized: "\(PinFormatV147.day(p.takenAt))の写真。前にする")
    }
}

/// 1枚のプリント（ひらく画面のチェキと同じ紙）。紙の余白は幅に比例する（舞台 184pt と 大きく見る 301pt で同じ比率）
struct PrintCardV147: View {
    let pin: PinnedPhotoV147
    var width: CGFloat = 184
    var showTags = false
    @State private var t: Double
    @State private var veil: Double
    private let develop: Bool
    private let delay: Double

    init(pin: PinnedPhotoV147, width: CGFloat = 184, showTags: Bool = false, develop: Bool = false, delay: Double = 0) {
        self.pin = pin; self.width = width; self.showTags = showTags; self.develop = develop; self.delay = delay
        _t = State(initialValue: develop ? 0 : 1)
        _veil = State(initialValue: develop ? 1 : 0)
    }
    private var k: CGFloat { width / 184 }

    var body: some View {
        VStack(spacing: 0) {
            PinPhotoV147(photoID: pin.id, url: pin.imageURL)                               // 今の「写真を読む」部品で（のせた写真なので読んでよい）
                .aspectRatio(3 / 4, contentMode: .fit)
                .modifier(DevelopEffect(t: t))                      // v145 の instaxDevelop（同じ式）
                .overlay(Develop.veilColor.opacity(veil))           // うす灰緑の膜
                .clipShape(RoundedRectangle(cornerRadius: 2 * k))
            HStack(alignment: .center, spacing: 8) {
                if showTags {
                    Text(pin.tags.map { "#" + $0 }.joined(separator: " "))
                        .font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(Color(white: 0.16)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(PinFormatV147.stamp(pin.takenAt)).font(LTFont.stamp(9.5 * k)).foregroundStyle(LTColor.stamp)
            }
            .frame(height: 28 * k).padding(.horizontal, 3 * k)
        }
        .padding([.top, .horizontal], 7 * k)
        .frame(width: width)
        .background { RoundedRectangle(cornerRadius: 6 * k).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.4), radius: 18 * k, y: 10 * k) }     // S117G:影は やわらかく
        .onAppear {
            guard develop else { return }
            withAnimation(.easeInOut(duration: 0.5).delay(delay + 0.2)) { veil = 0 }
            withAnimation(.linear(duration: 1.3).delay(delay + 0.2)) { t = 1 }
        }
    }
}

/// 「＋ ピンを足す」：からの紙のふち。黄緑は押せる所だけ
struct AddPrintCardV147: View {
    var body: some View {
        VStack(spacing: 0) {
            Circle().fill(LTColor.lime).frame(width: 52, height: 52)
                .overlay(Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundStyle(LTColor.limeInk))
                .frame(maxWidth: .infinity).aspectRatio(3 / 4, contentMode: .fit)
            Text("ピンを足す").font(LTFont.ui(11, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(height: 28)
        }
        .padding([.top, .horizontal], 7)
        .frame(width: 184)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.16), lineWidth: 1.5))
    }
}

/// のせた 写真を 読む(のせた 写真なので 読んで よい)。写真が 見つからない(DEBUG の 見本・消えた 写真)時は 色の 台
struct PinPhotoV147: View {
    let photoID: String
    var url: URL? = nil          // サーバーの ピン(API モード)
    @Environment(\.modelContext) private var context
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Rectangle().fill(AvatarHueV147.of(photoID).gradient)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .clipped()
        .task(id: photoID) {
            if let url { image = await FeedImageCache.fetch(key: "pin-\(photoID)", url: url); return }
            guard let uuid = UUID(uuidString: photoID) else { return }
            var d = FetchDescriptor<LaterPhoto>(predicate: #Predicate { $0.id == uuid }); d.fetchLimit = 1
            guard let data = (try? context.fetch(d))?.first?.imageData, !data.isEmpty, let img = UIImage(data: data) else { return }
            image = await img.byPreparingThumbnail(ofSize: CGSize(width: 600, height: 800)) ?? img
        }
    }
}
