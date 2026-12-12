import SwiftUI

// v143 Phase 4:Trip の 写真ビューア(見本 86)。Trip の 写真を タップしたら、ストーリーでは なく これを ひらく。
// 上:×・「1日目 · 5 / 18」・保存。写真(左右 タップで めくる)。下:だれ・何時・どこで +[トークで話す]。

struct TripPhotoViewerV143: View {
    let dayNumber: Int
    let photos: [TripRoomV143Data.Photo]
    var startIndex = 0
    var onClose: () -> Void = {}
    var onTalk: (TripRoomV143Data.Photo) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var toast: String?

    private var photo: TripRoomV143Data.Photo? { photos.isEmpty ? nil : photos[max(0, min(index, photos.count - 1))] }

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            VStack(spacing: 10) {
                top.padding(.horizontal, 16).padding(.top, 8)
                ZStack {
                    if let photo, let img = V64Images.image(key: "tpv\(photo.id)", data: photo.imageData, maxPixel: 1400) {
                        // 段階63:1枚 全部を 見せる(Trip カメラの 9:16 も 前の 3:4 も 切らない)
                        Image(uiImage: img).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
                    } else { Color(hex6: 0x151517) }
                    HStack(spacing: 0) {
                        Color.clear.contentShape(Rectangle()).frame(maxWidth: .infinity).onTapGesture { step(-1) }
                            .accessibilityLabel("前の写真").accessibilityAddTraits(.isButton).accessibilityAction { step(-1) }
                        Color.clear.contentShape(Rectangle()).frame(maxWidth: .infinity).onTapGesture { step(1) }
                            .accessibilityLabel("次の写真").accessibilityAddTraits(.isButton).accessibilityAction { step(1) }
                    }
                    // 段階40:動画は 写真の 上で 流す(絵は 押せない ので めくる タップは 下へ 通る ・ 右下の スピーカーだけ 押せる)
                    if let v = photo?.video { ShotVideoView(source: v, controlPadding: EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 8)) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
                .padding(.horizontal, 12)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(photo.map { "\($0.author)が\(HomeV134Rules.clock($0.captured))に撮った写真" } ?? "写真")
                bottom.padding(.horizontal, 16).padding(.bottom, 12)
            }
            if let toast {
                Text(toast).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .top).padding(.top, 70).transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { index = min(startIndex, max(0, photos.count - 1)) }
        .onKeyPress(.leftArrow) { step(-1); return .handled }
        .onKeyPress(.rightArrow) { step(1); return .handled }
        .onKeyPress(.escape) { onClose(); return .handled }
    }

    private var top: some View {
        HStack {
            Button { LTHaptics.play(.tap); onClose() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
            }.buttonStyle(PressShrinkStyle()).accessibilityLabel("とじる")
            Spacer()
            Text("\(dayNumber)日目・\(min(index + 1, max(1, photos.count))) / \(photos.count)").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).monospacedDigit()
            Spacer()
            Button { save() } label: {
                Image(systemName: "arrow.down.to.line").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
            }.buttonStyle(PressShrinkStyle()).accessibilityLabel("保存")
        }
    }

    private var bottom: some View {
        HStack(spacing: 12) {
            if let photo {
                VStack(alignment: .leading, spacing: 3) {
                    Text(photo.author).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                    Text([HomeV134Rules.clock(photo.captured), photo.place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
                }
                Spacer()
                Button { LTHaptics.play(.tap); onTalk(photo) } label: {
                    HStack(spacing: 6) { Image(systemName: "bubble.left"); Text("トークで話す") }.font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 48).overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1.2))
                }.buttonStyle(PressShrinkStyle())
            }
        }
    }

    private func step(_ d: Int) {
        let next = index + d
        guard photos.indices.contains(next) else { return }
        LTHaptics.play(.select)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { index = next }
    }

    private func save() {
        guard let photo, let data = photo.imageData, let img = UIImage(data: data) else { return }
        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
        LTHaptics.play(.success)
        withAnimation { toast = String(localized: "保存しました") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { withAnimation { toast = nil } }
    }
}
