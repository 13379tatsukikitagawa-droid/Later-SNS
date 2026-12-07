import SwiftUI

// 段階22:古い Home の 画面(HomeV64View ・ DEBUG の `home` だけ)は 消した。今の Home は HomeV64Host → HomeV134View。
// のこりは 今の Home が 使う 入力 ・ 動きの 形と 小さな 部品だけ。

struct HomeV64Face: Identifiable, Equatable {
    let id: String
    let initial: String
    let color: Color
    var image: UIImage? = nil
    static func == (a: HomeV64Face, b: HomeV64Face) -> Bool { a.id == b.id && a.initial == b.initial }
}

/// 画面を 描く ための 値(状態は ぜんぶ ここに 集める。DEBUG の 状態メニューも この 値を 作る)
struct HomeV64Input {
    var shotsUsed = 0
    var limit = 3
    var isNight = false
    var isFirstDay = false
    /// 今日 撮った Friend(多い 順)
    var faces: [HomeV64Face] = []
    var friendCount = 0
    var requestCount = 0
    var avatar: UIImage?
    var avatarName = ""
    var avatarBadge = false
    /// v131:写真の カードの Friends に 敷く Friendの アイコン写真(なければ 色の 地)
    var friendsCardPhoto: UIImage?
    /// v108:お知らせの 数(未対応の Friend申請 + Trip の 招待)
    var inboxCount = 0
    /// うしろに ぼかして 敷く 写真(Friendの 今日 → 自分の きのう → なし)
    var backdrop: [UIImage] = []
    /// 3枚 撮りおわった とき、まんなかの 窓に 出す きのうの 写真
    var yesterdayPhoto: UIImage?
    var friends: [HomeV64Friend] = []
    var requestFaces: [HomeV64Face] = []
    var requests: [HomeV64Request] = []
    var yesterdayThumbs: [HomeV64Thumb] = []
    var trip: HomeV64TripInfo? = nil
    var tripItems: [TripHubItem] = []
    var tripSamples: [UIImage] = []
    var lower = HomeV64LowerData()
    var debugScroll: CGFloat = 0
    /// DEBUG:セクションの 頭を 画面の このへんに あわせる(例 \"sec-mondo:157\")
    var debugSection: String? = nil
    var now = Date()
    var showHint = false
    var pressedFocus = false
    /// はじめの 合図:ほかを ぼかして うすく して、月と ふきだしだけ のこす
    var spotlight = false
    /// DEBUG:ライブパネルを 最初から ひらく / 時刻を 止める
    var openLiveAtStart = false
    var debugClock: Date? = nil
    /// 最初に 出す ページ(DEBUG の 見本どり 用)
    var page = 0

    var remaining: Int { max(0, limit - shotsUsed) }
    var done: Bool { shotsUsed >= limit }
    var locked: Bool { shotsUsed == 0 }
}

struct HomeV64Actions {
    var shoot: () -> Void = {}
    var openYesterday: () -> Void = {}
    var openFriends: () -> Void = {}
    var openTrip: () -> Void = {}
    var openTripHome: (_ id: UUID) -> Void = { _ in }
    var joinKey: () -> Void = {}
    var openProfile: () -> Void = {}
    var openDevelop: () -> Void = {}
    var openLive: () -> Void = {}
    var addFriends: () -> Void = {}
    var scrollToToday: () -> Void = {}
    var scanQR: () -> Void = {}
    var openRequests: () -> Void = {}
    var openInbox: () -> Void = {}
    var openChat: (_ friendID: String, _ name: String) -> Void = { _, _ in }
    var approve: (_ requestID: String) -> Void = { _ in }
    var shareLink: () -> Void = {}
    var showQR: () -> Void = {}
    var searchByID: () -> Void = {}
}

// MARK: - 背景

// MARK: - カードの うしろ(ぼかした 写真 + 光のもれ + かげ + 粒子)

// MARK: - レンズ(ガラスの ボタン・目盛り・3本の 弧)

// MARK: - 四すみ

// MARK: - 下の ピル / 上の チップ

struct HVLiveDot: View {
    @State private var p: Double = 0
    var body: some View {
        ZStack {
            Circle().stroke(HV.lime.opacity(0.5 * (1 - p)), lineWidth: 4.5 * p + 0.5).frame(width: 7 + 9 * p, height: 7 + 9 * p)
            Circle().fill(HV.lime).frame(width: 7, height: 7)
        }
        .frame(width: 7, height: 7)
        .loopWhileVisible(.linear(duration: 2.2), autoreverses: false, value: $p)   // v111
    }
}

// MARK: - v131:写真の カード 3枚(NEXT の 下)と スクロール 中の 小さな 列

/// カードの 色(v114 の 3色。この カードと 小さな 列 だけに 使う)
enum HVCardTint {
    static let friends = Color(hex: "FF9CC8")
    static let trip = Color(hex: "7CCBFF")
    static let yesterday = Color(hex: "FFD84D")
    static let badge = Color(hex: "FF4D6D")
    static let ground = Color(hex: "141416")
    static let milk = Color(hex: "FAFAF7")
}

/// 人の 丸(写真 か 名前の 1文字 + 色)
struct HVCardFace: View {
    let face: HomeV64Face
    var body: some View {
        ZStack {
            Circle().fill(face.color)
            if let img = face.image { Image(uiImage: img).resizable().scaledToFill().clipShape(Circle()) }
            else { Text(face.initial).font(Typo.ui(800, 11)).foregroundStyle(Color(hex: "111113")) }
        }
    }
}

