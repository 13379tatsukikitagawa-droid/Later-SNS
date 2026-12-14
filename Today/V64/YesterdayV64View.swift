import SwiftUI

// きのう(Friends ・ Trip)の 画面に わたす 値と 動き。今は Home(HomeV134View)が 使う。
// 段階60:前の きのうの 全画面(YesterdayV64View ・ FriendsTabV110 ・ TopBar)は ひらく 道が 無かったので 消した。

struct YesterdayV64Input {
    struct Cell: Identifiable { let id: String; var photo: UIImage?; var name: String; var time: String?; var tag: String?; var music: MusicPick? = nil }
    /// 1枚(1日 3枚まで)
    struct Photo: Identifiable { let id: String; var image: UIImage?; var time: String; var tag: String?; var music: MusicPick? = nil
        /// v134:撮った 時刻(「待った」の 計算)と、ひらいて いるか(false の 間は ぼかし + 鍵)
        var captured: Date? = nil; var opened = true
        /// F-B-10:まだの 写真の ぼかしの 絵(受けとった 時に 1回 だけ 作る ・ PostV134.lockedImage)。表示の たびに blur を かけない
        var lockedPlate: UIImage? = nil
        /// 段階25:友だちの 写真は 絵を 持たず キー だけ(FeedImageCache)。表示は FeedPhotoReaderV25 が 出て いる 間 だけ にぎる
        var imageKey: String? = nil
        /// 段階25:キーの 絵が ディスク か メモリに ある(読みに 行く 合図)
        var imageReady = false
        /// 段階40:動画(サーバーの videoUrl ・ 端末の ファイル ・ CloudKit)。nil = 写真。絵(image / imageKey)は ポスター
        var video: ShotVideoSource? = nil
        /// S118M:その 人の その 日の First Take(友だちは サーバーの firstTake ・ 自分は 撮った 時刻で いちばん 早い 1枚)
        var firstTake = false
        /// 段階70:撮った 場所(友だちの 写真は サーバーの place ・ 公開垢は いつも nil)
        var place: String? = nil
        /// 段階86:まだの 1枚の タグ(全部 ・ かくした カードに 出す)
        var tags: [String] = []
        /// 段階91:コメントの 数(友だちの のせた 1枚 だけ)
        var commentCount = 0
        /// 段階98:撮る 時の ひとこと(写真の 上に 出す ・ 1枚ごと)
        var caption: String? = nil
        /// 段階109:友だちが 貼った デコ(友だちの のせた 1枚 だけ ・ 長押しの 間は かくす)
        var decos: [PostDecoS109] = []
        /// S118L:「お題で撮る」の お題の 日(YYYY-MM-DD ・ 無ければ nil)
        var promptKey: String? = nil
        /// S118L:Sync(友だちの 1枚 だけ):組みに なった 自分の 1枚の 時刻(サーバーの syncAt)
        var syncAt: Date? = nil }
    /// Friend 1人 = 1つの 投稿(大きな 1枚 + 小さな 2枚)。`published` が false =「まだ 公開して いません」
    struct Post: Identifiable {
        let id: String
        var name: String
        var avatar: UIImage?
        var place: String = ""
        var when: String = String(localized: "昨日")
        var photos: [Photo] = []
        var caption: String?
        var reactors: [UIImage?] = []
        var published = true
        var friendID = ""
        /// 「まだ」の 人の ぼかし(24×32)。Friend の 写真(lattag-server)の 「まだ」の 行で 使う
        var blur: UIImage? = nil
        /// 段階47:フォロー中の 公開垢の 投稿(友だちでは ない ・ #で返す ・ 返信は 出さない)
        var followed = false
        /// 段階86:まだ ひらいて いない 1枚(新しい 順 ・ 3枚まで)。写真は 32px の ぼかし(image)か なし(色の グラデーション)。
        /// 時刻 ・ タグ ・ 場所 ・ 曲は 見せる(BeReal の ように 写真だけ かくす)。photos には 入れない(のせた 写真 だけ)
        var locked: [Photo] = []
        /// 段階95:予告(ストーリーの 最後の 1枚 ・ 丸は 白い 輪)。teaserOnly = 予告 だけの 丸(フィードには 出さない ・ HomeV134View が 作る)
        var teaser: TeaserV175? = nil
        var teaserOnly = false
    }
    struct Notice: Identifiable {
        enum Kind { case person, lattag }
        let id: String
        var kind: Kind = .person
        var name: String
        var avatar: UIImage?
        var text: String
        var time: String
        var isNew = false
        var approveID: String? = nil
    }

    var shotsUsed = 0
    var cells: [Cell] = []
    var viewerOnly: [Cell] = []
    var requestFaces: [HomeV64Face] = []
    var requestCount = 0
    var inboxCount = 0
    var friendCount = 0
    var shotFriends = 0
    var trips: [TripHubItem] = []
    var dateLabel = "NOV 15"
    var avatar: UIImage?
    var avatarName = ""
    var now = Date()
    var startTab = 0
    var startViewing: String? = nil
    var scrollToMe = false
    var locked: Bool { shotsUsed == 0 }
    // v76〜v82
    var mine: [Photo] = []
    var mineCaption: String?
    var posts: [Post] = []
    /// 段階47:フォロー中の 公開垢の 投稿(友だちの 下の「Following」。人数 ・ 丸 ・ ストーリーには 入れない)
    var followed: [Post] = []
    /// 段階95:友だちの 予告(9:00 で 切れる ・ 友だち だけ)。自分の 分は TeaserPostStoreV175
    var teasers: [TeaserV175] = []
    var notices: [Notice] = []
    var openNotices = false
    var openMine = false
    var mineIndex = 1
    var debugScrollY: CGFloat? = nil
    // v134
    /// v152:avatar と mutual(共通の Friend の 顔)は サーバーから 来る まで 空(TODO(api))
    struct Request: Identifiable { let id: String; var name: String; var sub: String; var avatar: UIImage? = nil; var mutual: [MutualFriendsV152.Face] = [] }
    struct Friend: Identifiable { let id: String; var name: String; var avatar: UIImage? }
    var shotTimes: [Date] = []
    /// 段階40:shotTimes と 同じ 順の 動画の 長さ(写真は nil)。ひもの チェキの ▶ の 印
    var shotVideoMs: [Int?] = []
    /// 段階40:myYesterdayTimes(= mine)と 同じ 順の 動画の 長さ
    var myYesterdayVideoMs: [Int?] = []
    /// 段階7(F-B-06):自分が きのう(前の 窓)撮った 時刻。`mine` が 空の 時の GOOD MORNING ・ 0枚の 日の「撮るとひらく・24:00まで」に 使う
    var myYesterdayTimes: [Date] = []
    var tripBadge = 0
    var requestItems: [Request] = []
    /// F-G-04:申請の 一覧を 読めなかった(requestItems は 前に 読めた 分)。「いま、リクエストはありません」と 言わない
    var requestsFailed = false
    var friendList: [Friend] = []

    /// 段階51:Friends タブの 上の 題の 下。人数は 入れない
    static func friendsSubtitle(hasMine: Bool, noFriends: Bool) -> String {
        (!hasMine && noFriends) ? "DAY 1" : LTCopy.s51YesterdaySub
    }
    var hasNew: Bool { notices.contains(where: \.isNew) }
}

struct YesterdayV64Actions {
    var close: () -> Void = {}
    var openPhoto: (String) -> Void = { _ in }
    var addFriends: () -> Void = {}
    var openRequests: () -> Void = {}
    var openFriends: () -> Void = {}
    var shoot: () -> Void = {}
    var openProfile: () -> Void = {}
    var scanQR: () -> Void = {}
    /// F-D-02:サーバーが 受けたら true(承認の ボタンは FriendActionButtonV165 で 返事を 待つ)
    var approve: (String) async -> Bool = { _ in false }
    var openChat: (String, String) -> Void = { _, _ in }
    var openTrip: (UUID) -> Void = { _ in }
    var newTrip: () -> Void = {}
    var joinKey: () -> Void = {}
    // v134
    /// F-D-08:申請を 断る(4秒 もどせる 間の あとに 呼ぶ)。サーバーが 受けたら true
    var declineRequest: (String) async -> Bool = { _ in false }
    /// F-G-04:申請の 一覧を もう一度 読む
    var reloadRequests: () -> Void = {}
    var showQR: () -> Void = {}
    var shareLink: () -> Void = {}
    var searchByID: () -> Void = {}
    var toast: (String) -> Void = { _ in }
    /// F-G-08:エラーの 知らせ(6秒 か 押して とじる まで)
    var toastError: (String) -> Void = { _ in }
    // v136
    var openInviteCard: () -> Void = {}
    // v143:自分の きのうの ビューア
    var openMyYesterday: () -> Void = {}
    /// F-B-16:今日の フィルムの バー(1枚 以上)→ v145 の 現像中
    var openDevelop: () -> Void = {}
    // v143:Trip の QR(一覧の 搭乗券の 半券から)
    var openTripQR: (UUID) -> Void = { _ in }
    // v143:連絡先から さがす
    var openContacts: () -> Void = {}
    /// 招待に 入れる リンク(いまの「プロフィールを 送る」と 同じ)
    var inviteLink: () -> String = { "" }
}
