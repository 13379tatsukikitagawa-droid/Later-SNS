import SwiftUI
// F-Z-20 の のこり:古い 横スライドの 画面は 消した。のこりは 今の 画面が 使う データの 形と 部品だけ。
internal import Combine

// P03:横スライドの 5ページ(Camera / Friends / Trip / Mondo / Yesterday)。仕様:PROMPT_v64 §9〜11、v65 §5、v66 §4、v67(Mondo)。
// 座標は spec/screens/H11〜H18.json(カードの 左上 = (10, 178))。ここでは カード内の 座標(= 絶対 − (10, 178))で 書く。

struct HomeV64Friend: Identifiable {
    let id: String
    var name: String
    var color: Color
    var image: UIImage? = nil
    /// アイコン写真 だけ(今日の 写真の モザイクは 入れない。Home の 写真の カード 用)
    var avatar: UIImage? = nil
    /// 今日 撮った 枚数(0〜3)
    var shots: Int = 0
    /// 最後に 撮った 時刻("17:05")。わからない ときは nil
    var time: String? = nil
}

/// Friendに なりたい 人(申請)
struct HomeV64Request: Identifiable {
    let id: String
    var name: String
    var handle: String
    var ago: String
    var color: Color
    var image: UIImage? = nil
}

struct HomeV64Thumb: Identifiable {
    let id: String
    var image: UIImage?
    var time: String
    var tag: String? = nil
    var tagColor: Color = .white
}

struct HomeV64TripInfo {
    var id: UUID? = nil
    var name: String
    var members: [HomeV64Face]
    /// 23こま:撮った 人の 番号(撮って いない = nil)
    var frames: [Int?]
    var cover: UIImage? = nil
    var sub = ""
    var dayText = ""
    var unread = 0
}

/// 押せる 物の 下に 色の 段。押すと しずむ(段 6 → 2)
/// 段階83:action が 何も 鳴らさなかった 時 だけ 小さな tick(LTPressRules.fire)
struct HVLedgePress: PrimitiveButtonStyle {
    let face: Color
    let ledge: Color
    var radius: CGFloat = 30
    var depth: CGFloat = 6
    var haptic: LTHaptics.Moment? = .tap
    func makeBody(configuration: Configuration) -> some View {
        configuration.ltTap(haptic) { label, pressed in
            label
                .background(face, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .offset(y: pressed ? depth - 2 : 0)
                .background { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(ledge).offset(y: depth) }
                .padding(.bottom, depth)
                .animation(.timingCurve(0.3, 1.4, 0.5, 1, duration: 0.16), value: pressed)
        }
    }
}

// MARK: - 2 Trip(v110:一覧は TripHubView 1つ。きのうの Trip タブと 同じ もの)
