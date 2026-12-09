import SwiftUI
import Photos

// v134 Phase 5:シェアカード(のせる → ストーリーにのせる)と 招待(INVITE)。見本 screens/40〜43。

// MARK: シェアカード

enum ShareCardKind: String, CaseIterable, Identifiable {
    case film = "Film", time = "Time", clean = "Clean"
    var id: String { rawValue }
}

/// 9:16 の カード(270×480 の 比で かいて、書き出す 時は 拡大)
struct ShareCardArt: View {
    var kind: ShareCardKind
    var image: UIImage?
    var captured: Date
    var tag: String?

    /// 段階77:Home の のこり時間と 同じ 形(大きな 数字 + 小さな 小文字の h ・ m)
    private func waitedText(unit: CGFloat) -> Text { LTDurationText.styled(seconds: HomeV134Rules.waitedSeconds(captured: captured), unitFont: LTFont.fixed(unit, weight: .heavy)) }      // カードは 画像に するので 字の 大きさは 決めうち
    private var opened: Date { HomeV134Rules.unlockTime(captured: captured) }

    var body: some View {
        ZStack {
            switch kind {
            case .film: film
            case .time: time
            case .clean: clean
            }
        }
        .frame(width: 270, height: 480)
        .overlay(alignment: .topLeading) {
            // v150 答え合わせ:きのう 予告した 1枚の Film カードには「ANSWER」の 札
            // 段階59:押せない 札は ライムに しない(白地に 黒い 字)
            if kind == .film, TeaserStoreV152.wasTeased(shotDay: captured) {
                Text("ANSWER").font(LTFont.stamp(12)).tracking(1.2).foregroundStyle(LTColor.paperInk)
                    .padding(.horizontal, 9).frame(height: 20).background(LTColor.paper, in: Capsule()).padding(12)
                    .accessibilityLabel(LTCopy.s59ShareAnswer)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// 段階59:写真が まだ ない 間は 黒い 箱に しない(現像中の 膜 = veil)
    private func photo(_ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { LinearGradient(colors: [LTColor.veil, LTColor.milkBottom], startPoint: .top, endPoint: .bottom) }
        }.frame(width: w, height: h).clipped()
    }

    private var film: some View {
        ZStack {
            Color(hex6: 0x0E0E10)
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    photo(220, 270).clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    HStack { Spacer(); DateStamp(text: HomeV134Rules.stamp(captured), size: 10) }.frame(height: 26).padding(.horizontal, 4)
                }
                .padding(.top, 8).padding(.horizontal, 8).padding(.bottom, 0)
                .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .padding(.top, 28)
                Text(LTCopy.s59ShareWaited).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.top, 16)
                waitedText(unit: 18).font(LTFont.display(54)).accessibilityLabel(HomeV134Rules.waitedLabel(captured: captured)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)
                // 段階59:SHOT と OPENED は 1行の まま(折らない)。入らない 時は 2段に
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        shotLabel.fixedSize()
                        Rectangle().fill(LTColor.hairline2).frame(minWidth: 8, maxWidth: .infinity).frame(height: 1)
                        openedLabel.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 2) { shotLabel; openedLabel }
                }
                .lineLimit(1).padding(.top, 2)
                HStack(spacing: 6) {
                    Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 13).foregroundStyle(.white)
                    Spacer()
                    Text(HomeV134Rules.dayLabel(captured).prefix(5)).font(LTFont.display(15)).foregroundStyle(LTColor.ink2)
                }.padding(.top, 8)
                Spacer(minLength: 0)
            }.padding(.horizontal, 22)
        }
    }

    private var shotLabel: some View { Text(verbatim: "SHOT \(HomeV134Rules.clock(captured))").font(LTFont.stamp(12)).foregroundStyle(LTColor.ink2) }
    private var openedLabel: some View { Text(verbatim: "OPENED \(HomeV134Rules.clock(opened))").font(LTFont.stamp(12)).foregroundStyle(LTColor.ink2) }

    private var time: some View {
        ZStack {
            photo(270, 480)
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Spacer()
                waitedText(unit: 22).font(LTFont.display(72)).accessibilityLabel(HomeV134Rules.waitedLabel(captured: captured)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                Text(LTCopy.s59ShareWaitedOne).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white.opacity(0.85))
                HStack {
                    Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 12).foregroundStyle(.white)
                    Spacer()
                    DateStamp(text: HomeV134Rules.stamp(captured), size: 10)
                }.padding(.top, 14)
            }.padding(22)
        }
    }

    private var clean: some View {
        ZStack {
            Color(hex6: 0xF6F5F0)
            VStack(spacing: 0) {
                photo(226, 302).clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous)).padding(.top, 34)
                HStack {
                    if let tag, !tag.isEmpty { Text("#\(tag)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(Color(hex6: 0x2A2A2E)) }
                    Spacer()
                    DateStamp(text: HomeV134Rules.stamp(captured), size: 10)
                }.frame(width: 226).padding(.top, 12)
                Spacer()
                Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 16).foregroundStyle(Color(hex6: 0x0E0E10))
                Text("lattag.app").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.paperInk2).padding(.top, 4).padding(.bottom, 26)
            }
        }
    }
}

struct ShareCardScreenV134: View {
    var image: UIImage?
    var captured: Date
    var tag: String?
    var onClose: () -> Void
    @State private var kind: ShareCardKind = .film
    @State private var exported: UIImage?
    @State private var showShare = false
    @State private var saving = false
    @State private var toast = LTToastCenter()             // 段階59:知らせは 共通の トースト
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 写真が ない 時は のせる ・ 保存を 押せない(黒い 箱を 書き出さない)。写真は 渡された 時に 決まる(読みこみ 待ちは ない)
    private var ready: Bool { ShareCardRulesS59.canExport(image: image) }

    var body: some View {
        VStack(spacing: 0) {
            // 段階59:全画面の 上の バーは 部品(左上 ×・まんなかに 題)
            LTNavBar(title: LTCopy.s59ShareTitle, leading: .close(onClose))
            ShareCardArt(kind: kind, image: image, captured: captured, tag: tag)
                .shadow(color: .black.opacity(0.5), radius: 20, y: 10).padding(.top, 14)
                .id(kind).transition(.opacity)
            HStack(spacing: 4) {
                ForEach(ShareCardKind.allCases) { k in
                    Button { if kind != k { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { kind = k } } } label: {
                        Text(k.rawValue).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(kind == k ? LTColor.bg : LTColor.ink2)
                            .frame(maxWidth: .infinity).frame(height: 44).background(kind == k ? LTColor.ink : .clear, in: Capsule())
                    }.buttonStyle(LTPressStyle(.button, haptic: kind == k ? nil : .select)).accessibilityAddTraits(kind == k ? [.isSelected] : [])
                }
            }.padding(4).background(LTColor.surface2, in: Capsule()).padding(.horizontal, 40).padding(.top, 22)
            Spacer(minLength: 0)
            // 段階59 レビュー:写真は 渡された 1つ だけ(あとから 来ない)。無い 時は 回りつづける 印を 出さず、押せない わけを 1行で 言う
            if !ready {
                LTEmptyLine(text: LTCopy.s59ShareNoPhoto).padding(.horizontal, 24).padding(.bottom, 10)
                    .accessibilityIdentifier("shareCard.noPhoto")
            }
            HStack(spacing: 10) {
                // 段階66:押せない 間は 灰(うすい ライムに しない)
                PrimaryButton(title: LTCopy.s59ShareTitle, systemImage: "square.and.arrow.up", kind: .lime(if: ready), size: .regular, haptic: nil) { post() }
                    .disabled(!ready)
                LTCircleButton(systemImage: "arrow.down.to.line", label: LTCopy.s54ActionSave, size: 56, haptic: nil) { save() }
                    .disabled(!ready || saving).opacity(ready ? 1 : 0.45)
            }.padding(.horizontal, 14).padding(.bottom, 14)
        }
        .background(LTColor.bg.ignoresSafeArea())
        .ltToastHost(.underBar, center: toast)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showShare) { if let exported { ShareSheet(activityItems: [exported]) { _ in showShare = false }.presentationDetents([.medium, .large]) } }
    }

    /// 9:16(1080×1920)の 1枚に 書き出す。写真は チェキの 質感の まま
    @MainActor private func render() -> UIImage? {
        LTExportImage.uiImage(scale: 4) { ShareCardArt(kind: kind, image: image, captured: captured, tag: tag) }   // 段階26:字は 標準の 大きさ
    }

    private func post() { guard ready, let img = render() else { return }; exported = img; LTHaptics.play(.posted); showShare = true }

    /// 段階59:保存の 結果を 見て から 言う(断られた ・ 失敗した 時に「保存しました」と 言わない)
    private func save() {
        guard ready, !saving, let img = render() else { return }
        saving = true
        Task { @MainActor in
            let r = await PhotoSaveS59.save(img)
            saving = false
            switch r {
            case .saved:
                LTHaptics.play(.success)
                toast.show(LTCopy.s59ShareSaved, kind: .success)
            case .denied:
                LTHaptics.play(.warning)
                toast.show(LTCopy.s59ShareSaveDenied, kind: .error, button: LTToastButton(label: LTCopy.s59ShareOpenSettings) {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                })
            case .failed:
                LTHaptics.play(.warning)
                toast.show(LTCopy.s59ShareSaveFailed, kind: .error)
            }
        }
    }
}

/// 段階59:シェアカードの 決まり
enum ShareCardRulesS59 {
    /// 写真が ある 時だけ 書き出せる(黒い 箱を のせない)
    static func canExport(image: UIImage?) -> Bool { image != nil }
}

/// 段階59:写真への 保存(1か所)。追加だけの 許可 → 保存 → 結果
enum PhotoSaveS59 {
    enum Result: Equatable { case saved, denied, failed }

    /// 許可の 状態から:断られて いる(denied ・ restricted)なら 聞かずに denied
    static func allowed(_ status: PHAuthorizationStatus) -> Bool { status == .authorized || status == .limited }

    static func save(_ image: UIImage) async -> Result {
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined { status = await PHPhotoLibrary.requestAuthorization(for: .addOnly) }
        guard allowed(status) else { return .denied }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: image) }
            return .saved
        } catch {
            return .failed
        }
    }
}
