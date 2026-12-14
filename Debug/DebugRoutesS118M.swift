#if DEBUG
import SwiftUI

/// S118M:First Take の 見本どり。
/// `-debugRoute firsttakecam`(撮影画面。`-debugShotsUsed 0` = 今日の 1枚目 → 暗い ファインダー ・ `1` = ふつうの カメラ ・ S119S:`-debugCamTags 放課後,部活` = 見本の タグ)
/// `-debugRoute firsttakelatent`(現像中:1枚目 = First Take は 気配なし + 札 ・ 2枚目は 気配。`-debugDevelopingPage 1` で 2枚目)
/// `-debugRoute firsttakereveal`(9:00 の First Take。`-debugFTFreeze 0.5` で 現像の とちゅう ・ `-debugFTIndex 1` で 2枚目)
@MainActor
enum DebugRoutesS118M {
    static let names: Set<String> = ["firsttakecam", "firsttakelatent", "firsttakereveal"]

    static func view(_ name: String) -> AnyView {
        switch name {
        case "firsttakecam": return AnyView(FirstTakeCamDebugS118())
        case "firsttakelatent":
            let now = Date()
            let first = now.addingTimeInterval(-3 * 3600), second = now.addingTimeInterval(-40 * 60)
            let times = [first, second]
            let shots = times.enumerated().map { i, t in
                let ft = FirstTakeRulesS118.isFirstTake(t, among: times)
                return DevelopingShot(id: "ft\(i)", shotAt: t, opensAt: DevelopingRulesV143.nextOpen(after: t), tags: i == 0 ? ["朝"] : ["帰り道"], place: "目黒区",
                                      stamp: HomeV134Rules.stamp(t), latent: ft ? nil : DevelopingDebugV145.grid(i), firstTake: ft)
            }
            return AnyView(DevelopingView(shots: shots, remaining: 1, onShoot: {}, onClose: {}, handle: "lattag"))
        default:
            return AnyView(FirstTakeMorningS118View(frames: sampleFrames(), now: Date(), onClose: {},
                                                    debugFreeze: UserDefaults.standard.object(forKey: "debugFTFreeze") == nil ? nil : UserDefaults.standard.double(forKey: "debugFTFreeze")))
        }
    }

    static func sampleFrames() -> [FirstTakeFrameS118] {
        let y = Date().addingTimeInterval(-86_400)
        func at(_ h: Int, _ m: Int) -> Date { Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: y) ?? y }
        func photo(_ id: String, _ key: String, _ t: Date) -> YesterdayV64Input.Photo {
            var p = YesterdayV64Input.Photo(id: id, image: SampleData.iconSample(key), time: LTCopy.clock(t), tag: nil, captured: t, opened: true)
            p.firstTake = true
            return p
        }
        let all: [FirstTakeFrameS118] = [
            .init(id: "me-1", name: LTCopy.s118SyncYou, isMine: true, time: LTCopy.clock(at(9, 12)), photo: photo("m1", "d", at(9, 12))),
            .init(id: "p-r", name: "れな", isMine: false, time: LTCopy.clock(at(7, 42)), photo: photo("r1", "a", at(7, 42))),
            .init(id: "p-s", name: "そら", isMine: false, time: LTCopy.clock(at(10, 5)), photo: photo("s1", "c", at(10, 5))),
        ]
        let start = max(0, min(all.count - 1, UserDefaults.standard.integer(forKey: "debugFTIndex")))
        return Array(all[start...])
    }
}

/// 撮影画面の First Take(シミュレータには 映像が ない ので「動いて いる」形に する)。
/// 1枚目 かは CaptureFlow と 同じ きまり(FilmCounter の 今日の 枚数)で 決める
struct FirstTakeCamDebugS118: View {
    @StateObject private var camera = CaptureCameraModel()
    @State private var mode: CaptureMode = .photo
    @State private var firstTake: Bool = {
        FilmCounter.shared.debugReplace(used: UserDefaults.standard.integer(forKey: "debugShotsUsed"))
        return FirstTakeRulesS118.isFirstTakeMode(used: FilmCounter.shared.used, remaining: FilmCounter.shared.remaining)
    }()
    var body: some View {
        GeometryReader { g in
            CaptureScreenV21(camera: camera, layout: CaptureLayout.fullScreen(size: g.size, insets: g.safeAreaInsets),
                             tags: UserDefaults.standard.string(forKey: "debugCamTags").map { $0.split(separator: ",").map(String.init) } ?? ["朝"], place: "目黒区", left: FilmCounter.shared.remaining, firstTake: firstTake, mode: $mode,
                             onBack: {}, onEditTags: {}, onPhoto: { _ in }, onRecorded: { _ in })
        }
        .background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
        .onAppear { camera.debugForce(.ready) }
    }
}
#endif
