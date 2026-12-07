import SwiftUI
import PhotosUI
import UIKit

// P25(v81):アイコン = プロフィール写真。写真を えらぶ シート(丸の プレビュー ・ 大きさ ・ 撮る / ライブラリ / 消す ・ 最近の 写真 ・ これに する)。見本:F11 F12。
// 保存:丸く 切って 512 × 512 ・ JPEG 0.8(= `UserProfile.profileImageData`。今までの 保存 と 同じ 流れ)。写真が 無い 時は 名前の 1文字 + 色。

struct IconPickerV81Sheet: View {
    var name: String
    var current: UIImage?
    /// F-E-02:locked = まだ ひらいて いない 写真(今日の 分など)。鍵の 四角に して 押せない(写真は 読まない)
    var recent: [(id: String, image: UIImage?, label: String?, locked: Bool)]
    /// nil = 写真を 消す(1文字 + 色に もどる)
    var onSave: (Data?) -> Void
    var onClose: () -> Void

    @State private var preview: UIImage?
    @State private var zoom: Double = 1
    @State private var picked: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var selected: String?
    @State private var removed = false

    init(name: String, current: UIImage?, recent: [(id: String, image: UIImage?, label: String?, locked: Bool)], onSave: @escaping (Data?) -> Void, onClose: @escaping () -> Void) {
        self.name = name; self.current = current; self.recent = recent; self.onSave = onSave; self.onClose = onClose
        _preview = State(initialValue: current)
    }

    @State private var pinchBase: Double = 1
    /// 段階59:絵が 読めた 写真と 鍵の 写真 だけ(空の 四角を 並べない)
    private var shownRecent: [(id: String, image: UIImage?, label: String?, locked: Bool)] { Array(IconPickerRulesS59.shown(recent).prefix(8)) }

    var body: some View {
        VStack(spacing: 0) {
            // 段階59:頭は 部品(題 + 右上の とじる)・ つまみは システム(.ltSheet)
            LTSheetHeader(title: LTCopy.s59IconTitle, onClose: onClose)
            previewCircle.padding(.top, 14)
                .gesture(MagnifyGesture().onChanged { v in zoom = IconPickerRulesS59.zoom(base: pinchBase, scale: v.magnification) }
                    .onEnded { _ in pinchBase = zoom })
                .onTapGesture(count: 2) { withAnimation(LTMotion.tap) { zoom = 1; pinchBase = 1 } }
                .accessibilityAdjustableAction { d in
                    zoom = IconPickerRulesS59.zoom(base: zoom, scale: d == .increment ? 1.1 : 1 / 1.1); pinchBase = zoom
                }
            if preview != nil {
                Text(LTCopy.s59IconPinch).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).padding(.top, 10)
            }
            // 段階59:撮る ・ ライブラリ だけ 同じ 段。消すは 下の 赤い 字の ボタンに 分ける(まちがえて 押さない)
            HStack(spacing: 8) {
                actionButton("camera", LTCopy.s59IconCamera) { showsCamera = true }
                PhotosPicker(selection: $picked, matching: .images, photoLibrary: .shared()) { actionLabel("photo", LTCopy.s59IconLibrary) }
                    .buttonStyle(LTPressStyle(.button))
            }.padding(.horizontal, 16).padding(.top, 16)
            // 段階59:最近の 写真が ない 時は 見出しも マスも 出さない(空の 四角を 並べない)
            if !shownRecent.isEmpty {
                Text(LTCopy.s59IconRecent).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.top, 18)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(shownRecent, id: \.id) { r in
                        if r.locked { lockedTile(r.label ?? ProfileRevealRulesV170.lockedNote) } else {
                        Button { withAnimation(LTMotion.card) { preview = r.image; selected = r.id; removed = false; zoom = 1; pinchBase = 1 } } label: {
                            ZStack(alignment: .bottomLeading) {
                                LTColor.surface3
                                if let im = r.image { Image(uiImage: im).resizable().scaledToFill() }
                                if let l = r.label { Text(l).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink).padding(6) }
                            }.aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(LTColor.ink, lineWidth: selected == r.id ? 3 : 0))
                        }.buttonStyle(LTPressStyle(.card, haptic: .select))
                        }
                    }
                }.padding(.horizontal, 16).padding(.top, 8)
            }
            Spacer(minLength: 8)
            if preview != nil || current != nil, !removed {
                Button { LTHaptics.play(.warning); preview = nil; removed = true; selected = nil; zoom = 1; pinchBase = 1 } label: {
                    Text(LTCopy.s59IconRemove).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.danger).frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.plain).accessibilityIdentifier("icon.remove")
            }
            PrimaryButton(title: LTCopy.s59IconSave, size: .hero, haptic: nil) {
                LTHaptics.play(.success); onSave(removed ? nil : Self.circleData(preview, zoom: zoom)); onClose()
            }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(LTColor.sheet)
        .environment(\.colorScheme, .dark)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { if let d = try? await item.loadTransferable(type: Data.self), let im = UIImage(data: d) { await MainActor.run { preview = im; selected = nil; removed = false; zoom = 1; pinchBase = 1; LTHaptics.play(.select) } } }
        }
        .fullScreenCover(isPresented: $showsCamera) { IconCamera { im in showsCamera = false; if let im { preview = im; selected = nil; removed = false; zoom = 1; pinchBase = 1 } }.ignoresSafeArea() }
    }

    /// F-E-02:まだ ひらいて いない 写真の 場所(鍵の 四角・押せない)。プロフィールの 鍵の 日と 同じ ミルクの 膜 + 鍵 + その 写真の 1行
    private func lockedTile(_ note: String) -> some View {
        ZStack {
            LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 4) {
                Image(systemName: "lock.fill").font(LTFont.fixed(14, weight: .semibold))
                Text(note).font(LTFont.ui(12, weight: .heavy)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.95)
            }
            .foregroundStyle(LTColor.paperInk2).padding(.horizontal, 6)
        }
        .aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel("まだひらいていない写真。\(note)")
    }

    /// F-E-02:「最近の 写真」の 中身。ひらいた 写真だけ 絵を 読み、まだの 写真は 鍵(絵を 読まない)
    @MainActor static func recent(from photos: [LaterPhoto], now: Date = Date()) -> [(id: String, image: UIImage?, label: String?, locked: Bool)] {
        let byID = Dictionary(photos.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
        return ProfileRevealRulesV170.iconPicks(photos.map { (id: $0.id.uuidString, takenAt: $0.captureDate) }, now: now).map { pick in
            guard !pick.locked, let p = byID[pick.id] else { return (id: pick.id, image: nil, label: pick.note, locked: true) }    // 鍵の 時の label = その 写真の 1行
            return (id: pick.id, image: V64Images.image(key: "ip\(p.id)", data: p.imageData, maxPixel: 240), label: Calendar.current.isDateInYesterday(p.captureDate) ? "きのう" : nil, locked: false)
        }
    }

    private var previewCircle: some View {
        ZStack {
            Circle().fill(Color.black).frame(width: 188, height: 188)
            Group {
                if let preview { Image(uiImage: preview).resizable().scaledToFill().scaleEffect(zoom) }
                else { LTAvatar(name: name, size: 182) }          // 段階59:写真が ない 時は 人の 丸の 部品(1文字 + 色)
            }.frame(width: 182, height: 182).clipShape(Circle())
            Circle().strokeBorder(LTColor.hairline2, lineWidth: 2).frame(width: 196, height: 196)
        }.frame(width: 200, height: 200)
    }

    private func actionButton(_ icon: String, _ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { actionLabel(icon, t) }.buttonStyle(LTPressStyle(.button))
    }
    private func actionLabel(_ icon: String, _ t: String) -> some View {
        VStack(spacing: 8) { Image(systemName: icon).font(LTFont.fixed(20, weight: .semibold)); Text(t).font(LTFont.ui(14, weight: .heavy)) }
            .foregroundStyle(LTColor.ink).frame(maxWidth: .infinity).frame(minHeight: 64).background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
    }

    /// 丸く 切って 512 × 512(JPEG 0.8)
    static func circleData(_ img: UIImage?, zoom: Double) -> Data? {
        guard let img else { return nil }
        let size = CGSize(width: 512, height: 512)
        let r = UIGraphicsImageRenderer(size: size)
        let out = r.image { _ in
            let s = max(size.width / img.size.width, size.height / img.size.height) * CGFloat(zoom)
            let w = img.size.width * s, h = img.size.height * s
            img.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        return out.jpegData(compressionQuality: 0.8)
    }
}

/// 内カメラで その場で 撮る
private struct IconCamera: UIViewControllerRepresentable {
    var done: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        if p.sourceType == .camera { p.cameraDevice = .front }
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { done(info[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}

/// 段階59:アイコンの 大きさ(ピンチ)。1〜3 倍の 間
enum IconPickerRulesS59 {
    static let range: ClosedRange<Double> = 1...3
    static func zoom(base: Double, scale: Double) -> Double { min(range.upperBound, max(range.lowerBound, base * scale)) }
    /// 最近の 写真の うち 並べる 物(鍵 か 絵が ある 物)
    static func shown<T>(_ items: [(id: String, image: T?, label: String?, locked: Bool)]) -> [(id: String, image: T?, label: String?, locked: Bool)] {
        items.filter { $0.locked || $0.image != nil }
    }
}
