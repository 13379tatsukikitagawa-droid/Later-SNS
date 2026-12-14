#if DEBUG
import SwiftUI
import SwiftData

/// S107:場所の シート ・ QR を 読む 画面(Trip / 友だち)・ 案内の かたまり の 見本どり。
/// `-debugRoute placesheet`(`-debugPlaceOff YES` = 位置が とれない ・ `-debugPlaceChoice region|words|none`)
/// `-debugRoute tripscan`(`-debugTripSlot YES` = いまの Trip の QR を まん中に ・ `-debugCameraDenied YES`)
/// `-debugRoute friendscan`(`-debugCameraDenied YES` ・ S118I:`-debugScanFound none|incoming|requested|friend|nophoto` = 読んだ 人の ページ)・ `-debugRoute hints107`(案内の 見本 4つ)
@MainActor
enum DebugRoutesS107 {
    static let names: Set<String> = ["placesheet", "tripscan", "friendscan", "hints107"]

    static func view(_ name: String) -> AnyView {
        let d = UserDefaults.standard
        QRScanCamera.debugForcedAccess = d.bool(forKey: "debugCameraDenied") ? .denied : .authorized
        switch name {
        case "placesheet":
            return AnyView(DebugSheetHostS50 { PlaceSheetDebugS107() })
        case "tripscan":
            let slot: QRTripSlotS107? = d.bool(forKey: "debugTripSlot") ? .init(groupID: nil, name: "京都 2泊3日", cover: SampleData.iconSample("d")) : nil
            return AnyView(QRScanView(haptics: ExposureHaptics(), startsWithPassphrase: false, prepare: { _ in .failure(.network) }, onResolved: { _ in }, onClose: {}, tripSlotOverride: slot)
                .background(SampleBackdropS107()).modelContainer(for: [UserProfile.self, LaterGroup.self], inMemory: true))
        case "friendscan":
            return AnyView(FriendQRScanView(myName: "ゆい", friendCount: 0)
                .background(SampleBackdropS107()).modelContainer(for: [UserProfile.self], inMemory: true))
        default:
            return AnyView(HintGalleryS107())
        }
    }
}

/// シミュレータには カメラの 絵が ない ので、うしろに 見本の 景色を うすく(見本どり だけ)
private struct SampleBackdropS107: View {
    var body: some View {
        ZStack { Color.black; if let i = SampleData.iconSample("c") { Image(uiImage: i).resizable().scaledToFill().opacity(0.55) } }.ignoresSafeArea()
    }
}

private struct PlaceSheetDebugS107: View {
    @StateObject private var provider = CapturePlaceProvider()
    var body: some View {
        PlaceSheetV143(provider: provider) {}
            .task {
                try? await Task.sleep(for: .seconds(1.2))      // 本物の 位置の 答えの あとに 見本で 上書き
                let d = UserDefaults.standard
                if d.bool(forKey: "debugPlaceOff") { provider.debugSet(city: nil, area: nil, access: .denied) }
                else { provider.debugSet(city: "武蔵野市", area: "東京都", access: .allowed) }
                switch d.string(forKey: "debugPlaceChoice") ?? "" {
                case "region": provider.choice = .region
                case "words": provider.choice = .words("いつもの公園")
                case "none": provider.choice = .none
                default: provider.choice = d.bool(forKey: "debugPlaceOff") ? .none : .city
                }
            }
            .ltSheet()
    }
}

/// 案内の かたまりの 見本(さがして 見つからない ・ 連絡先 ・ カメラ ・ チャット)
private struct HintGalleryS107: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HintStateS107(symbol: "person.fill.questionmark", sentence: FriendSearchV170.notFoundText,
                              buttonTitle: LTCopy.s57FriendsSendLink, buttonSymbol: "square.and.arrow.up", action: {})
                Rectangle().fill(LTColor.hairline).frame(height: 1)
                HintStateS107(symbol: "video.slash.fill", title: String(localized: "カメラがつかえません"), message: String(localized: "友だちのQRを読むには、カメラの許可がいります"),
                              buttonTitle: String(localized: "設定をひらく"), action: {})
                Rectangle().fill(LTColor.hairline).frame(height: 1)
                HintStateS107(symbol: "bell.fill", title: InboxRulesV136.emptyTitle, message: InboxRulesV136.comingLines.joined(separator: LTCopy.s54Sep))
            }.padding(.top, 50)
        }
        .background(LTColor.bg.ignoresSafeArea()).preferredColorScheme(.dark)
    }
}
#endif
