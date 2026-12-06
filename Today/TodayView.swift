import SwiftUI
import SwiftData

/// Home。画面の中身はHomeView(v3)で、ここはデータの用意・状態(HomeState)と時刻の決定・
/// CloudKitの定期同期と、画面の下の「月」による切り替え(Home → タグ → 撮影、Home → 昨日を見る)、
/// グループのシート・現像シートを受け持つ。
///
/// 状態はここで1か所だけ計算し(HomeState.resolve)、HomeViewと月は同じ値を見て表示する。
/// 時計(clock)は外から差しかえられる。
struct TodayView: View {
    /// 右上のアバター・左スワイプでProfileへ(MainNavigationViewが切り替える)
    var onOpenProfile: () -> Void = {}
    /// v54:ME 画面(Recap)の 別の 入口(ME カード・ALBUMS 見出し)。右上の 丸(onOpenProfile)とは ちがう
    var onOpenMe: () -> Void = {}
    /// 現在時刻(テスト・プレビューでは任意の時刻を返す)
    var clock: () -> Date = Date.init

    private enum Screen {
        case home, shoot, yesterday, mondo
        /// 昨日の自分の1枚がひらく → 投稿するか選ぶ
        case decide
    }

    /// 昨日の光の取得状況(取得できていない・失敗を「0」にしない)
    private enum SyncStatus {
        case loading, ok, failed
    }

    @Environment(\.modelContext) private var context
    @Environment(\.selectedMainTabIndex) private var selectedMainTabIndex
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    private static let homeTabIndex = 0

    @State private var now = Date()
    @State private var screen: Screen = .home
    @State private var screenSize: CGSize = .zero
    /// 画面全体の大きさ(撮影画面を払って閉じる判定・円のひろがりに使う)
    @State private var rootSize: CGSize = .zero
    /// 月のふくらみ(1 → 画面を満たす倍率)と、各層の不透明度
    @State private var moonScale: CGFloat = 1
    @State private var moonOpacity = 1.0
    @State private var moonTextOpacity = 1.0
    @State private var homeOpacity = 1.0
    @State private var bottomFadeOpacity = 1.0
    /// ひらく瞬間に画面をおおうオレンジの光
    @State private var openLightScale: CGFloat = 0.01
    @State private var openLightOpacity = 0.0
    /// 月が動いている間は操作を受けつけない(二重のタップを防ぐ)
    @State private var isMoonAnimating = false
    /// 月の ふくらむ / ちぢむ の 切りかえ番号(のこったタイマーが、あとの切りかえを こわさないように)
    @State private var moonToken = UUID()
    /// タグ画面の各要素をずらして入れる時の、開始までの遅れ(nilなら演出なし)
    @State private var shootEntranceDelay: Double?
    @State private var holdModel = HoldGaugeModel()
    @State private var haptics = ExposureHaptics()
    /// 撮影画面(暗転したまま閉じる)から戻った直後に、Homeの上に一瞬だけ残す黒い幕。
    @State private var isShowingExposureVeil = false
    /// その日の最初の1枚のあと、月の中心から広がる光(白→ピンク)。progress 0〜1・opacity は消えるとき
    @State private var firstLightProgress: CGFloat = 0
    @State private var firstLightOpacity = 0.0
    /// 光の下で、2画面(v5)をフェードインさせるための不透明度
    @State private var v5Opacity = 1.0
    /// F-G-08:Home の 知らせ(1つの 部品 LTToast。下の バーの 上 ・ 成功 2.5秒 ・ エラー 6秒 ・ 読み上げ つき)
    @State private var toastCenter = LTToastCenter()
    /// 「追加」タイルから出す、参加する / つくる のシート
    @State private var showingAddGroupSheet = false
    @State private var addSheetHeight: CGFloat = 300
    /// グループ作成(4ステップ)
    @State private var showingNewGroup = false
    /// 空の GROUP 画面のステッカーから開いたとき、最初から入れておくグループ名
    @State private var newGroupPrefill: String?
    /// グループのシート
    @Environment(\.palette) private var palette
    @State private var sheetGroup: LaterGroup?
    /// v23:グループの 部屋(チャット)
    @State private var chatGroup: LaterGroup?
    /// v83:Trip の ホーム(チャットは サブ)
    @State private var tripHome: LaterGroup?
    /// v83:パス(QR + KEY)をあとから ひらく
    @State private var tripPass: TripPassData?
    /// v28:暗室の ビューアで「reply」を 押した 写真(部屋で その 写真への 返信に)
    @State private var chatReply: LaterPhoto?
    /// いま入ったグループ(Home の列に「ぽんと入る」)
    @State private var arrivingGroupID: UUID?
    /// グループの招待の QR(画面いっぱいに重ねる)。v58:Trip パス(チケット)の 形で 出す。
    @State private var inviteQR: (group: LaterGroup, url: URL, aura: Int, memberCount: Int)?
    @State private var showingDevelopSheet = false
    /// v14 ⑤:Friend(呼ぶ / グループに えらぶ / とどいた)
    @State private var showingFriendsHub = false
    /// v99:はじめての 説明(Friends ・ Trip ・ Mondo)
    @State private var introRequest: IntroRequest?
    /// v48:Friend画面の中から「とどいた」を見るときだけの、今の画面
    /// v18.2:撮ったチェキが、物干しへ とんでいる間
    @State private var shotFlight: (handOff: ShotHandOff, start: Date)?
    /// v21 E:オープニング(ゼロから起動した時だけ)
    @State private var ejectRamp = HapticRamp()
    /// v17:QR などで つながった人(公開 DB の Friendship)
    @State private var bumpFriends: [BumpFriend] = BumpFriendStore.cached
    /// 現像ページャーで開く枚数目(v14 ⑧)
    @State private var developPage = 0
    /// グループの設定(グループの画面の上に重ねる。「←」でもどる)
    @State private var settingsGroup: LaterGroup?
    /// 抜ける(確認 → 長押し → 抜ける動き)
    @State private var leaveSnapshot: LeaveSnapshot?
    @State private var leavingGroup: LaterGroup?
    /// v58 §5:leaveSnapshot の 演出を「Trip を おわる」でも 再利用する ときに true(perform が endTrip を呼ぶ)
    @State private var isEndingTrip = false
    /// 参加していたグループが終わった(その1回だけ)
    @State private var endedGroup: EndedGroupsStore.Ended?
    /// 昨日を見る画面の範囲
    @State private var yesterdayScope: YesterdayScope = .everyone
    @State private var syncStatus: SyncStatus = .loading
    /// 撮った1枚の保存(端末)。ホームへもどるときに、終わっているかを見る
    @State private var shotSaveTask: Task<Bool, Never>?
    @State private var developTexture: UIImage?
    /// 起動アニメーションの1本の時計(nilなら出していない・終わった)
    @State private var launchClock: LaunchClock?
    /// Reduce Motion の起動:黒 → Home の250msフェード
    @State private var launchFadeOpacity = 0.0
    /// ウォーム起動の、光だけ0.4秒きらめく開始時刻
    @State private var sparkleStart: Date?
    @State private var wasInBackground = false
    /// Mondo へのダイブ中(光の球に吸い込まれる)
    @State private var isDivingToMondo = false
    /// 層の「昨日の世界のことば」からひらく、Mondo のことばページ
    @State private var mondoInitialTag: String?
    /// 層の「昨日のみんな」からひらいた1枚(ビューアの先頭に置く)
    @State private var yesterdayLeadID: String?
    /// ビューアの「Mondo」の範囲の取得
    @State private var mondoLoad: MondoLoad = .idle
    /// 撮った瞬間の合図(撮影後の Home v5:写真が右上のアバターへ飛び、1.4秒後に GROUP の解禁)
    @State private var shotEvent: ShotEvent?
    /// 【D】撮ったあとの 現像の画面(前日の 自分の N枚目)と、1枚ずつの 投稿の 選択
    @State private var revealRequest: RevealRequest?
    /// v134:のせた あと「ストーリーにのせる」(シェアカード)
    @State private var shareCardRequest: RevealRequest?
    /// v143:のせた 後の 6秒の 帯
    @State private var postedBand: RevealRequest?
    /// 保存の 成功を 待つ あいだの 黒い幕(最大3秒)
    @State private var revealCover = false
    // 友だち写真(lattag-server・DEBUG の API モードだけ):サーバーが 選んだ 1枚を ひらく
    @State private var serverRevealWaiting = false      // 撮った 直後に サーバーを 待って いる(最大8秒 ・ 電波が ない 時は 待たない)
    /// F-C-04:サーバーは ひらいたが 画像が とれなかった 1枚(あとで 画像だけ とりなおす。もう1回 open() すると 「なし」に なる)
    @State private var serverRevealOwed: OwedRevealV14?
    /// F-C-04:撮った 1枚の 分で サーバーが「失敗」を 返した 回数(上限を こえたら やめる)
    @State private var serverRevealFailedTries = 0
    /// F-C-04:待つ 間に 見せる、撮った 1枚の 小さな 絵(ぼかしは 幕で 1回だけ 作る)
    @State private var revealWaitThumb: (key: String, data: Data)?
    @State private var serverRevealPending = false      // あとから ひらく かもしれない(Today / Home に いる 時だけ 出す)
    @State private var serverRevealForce = false        // DEBUG:端末の 枚数の めやすを 無視
    /// 現像の画面の あとで、チェキを カードへ とばす
    @State private var pendingHandOff: ShotHandOff?
    /// 撮った 1枚の 保存の 前の「前日の ひらいた数 / 前日の 枚数」と、保存の 結果
    @State private var revealBaseline: (opened: Int, total: Int)?
    @State private var lastSaveOK: Bool?

    // MARK: 今日 / 昨日 のホームの手動切りかえ(アバターの2回タップ・長押し)
    /// 手で選んだ日(DailyWindow.key)。その日だけ有効(次の日・9:00以降は、自動の決めかたにもどる)
    @AppStorage("home.pickedOnDay") private var pickedOnDay: String = ""
    /// 手で選んだホーム(HomeKind.rawValue)
    @AppStorage("home.current") private var pickedKindRaw: String = ""
    private enum IrisMode { case circle, fade }
    /// 切りかえ中だけ、2つのホームを重ねて出す(nil なら、いまのホームだけ)
    @State private var irisMode: IrisMode?
    @State private var irisRadius: CGFloat = 0
    @State private var irisFade = 1.0
    @State private var isSwitchingHome = false
    @State private var avatarCenter: CGPoint = .zero
    @State private var avatarFlipToken = 0
    @State private var showsHomeMenu = false
    @State private var switchChip: HomeKind?
    @State private var chipGeneration = 0
    @State private var rootFrame: CGRect = .zero
    private let v5Signals = HomeV5Signals.shared

    // MARK: 撮影画面をひらく
    /// 撮れないときのカード
    @State private var cameraDenied: (title: String, detail: String)?
    @State private var cameraDeniedGeneration = 0

    private enum MondoLoad: Equatable {
        case idle, loading, failed
        case loaded([MondoEntry])
    }
    /// 最後に長押しで昨日をひらいた窓(DailyWindow.key)。窓が変わる9:00で自然にリセットされる。
    @AppStorage("yesterdayOpenedWindow") private var openedWindowKey: String = ""
    /// 解禁のアニメーションを見せた窓(DailyWindow.key)。一度見た解禁は、くり返さない
    @AppStorage("yesterdayUnlockPlayedWindow") private var unlockPlayedWindowKey: String = ""
    /// 選ぶ画面で、解禁のアニメーションから始めるか
    @State private var decidePlaysUnlock = false
    /// 選び終えて、結果を見せている間(この間は state が変わっても画面を閉じない)
    @State private var isFinishingDecision = false
    /// 選ぶ画面に出す昨日の1枚(開いた時点で写す。「消す」で写真が消えても、結果を見せ終えるまで残す)
    @State private var decideSnapshot: DecideSnapshot?

    private struct DecideSnapshot {
        let image: UIImage?
        let capturedAt: Date
        let groups: [ProfileShareGroup]
        let showsMondo: Bool
        /// 昨日ぜんぶで何こま(v34:「YESTERDAY · 1 / 3」の表示だけに使う)
        let totalCount: Int
        let tag: String?
    }
    @AppStorage(AvatarBadge.pendingKey) private var avatarBadgePending: String = ""
    @AppStorage(AvatarBadge.acknowledgedKey) private var avatarBadgeAcknowledged: String = ""

    @Query private var profiles: [UserProfile]
    @Query private var groups: [LaterGroup]
    @Query(sort: \ExposureDay.captureDate, order: .reverse) private var exposureDays: [ExposureDay]
    @Query private var blockedUsers: [BlockedUser]
    @Bindable private var captureRequest = CaptureRequestStore.shared
    @Bindable private var developRequest = DevelopRequestStore.shared

    private var currentUser: UserProfile? {
        UserProfile.current(from: profiles)
    }

    private var userGroups: [LaterGroup] {
        guard let user = currentUser else { return [] }
        let userID = user.id
        return groups.filter { $0.members.contains(where: { $0.id == userID }) }
    }

    /// MEを除いた、参加中のグループ
    private var sharedGroups: [LaterGroup] {
        // 新しく作った・入ったグループが先頭(投稿数では並べない)
        userGroups.filter { !$0.isPersonalSpace }.sorted { ($0.joinedAt ?? $0.creationDate) > ($1.joinedAt ?? $1.creationDate) }
    }

    /// 今日(直近の窓)撮った1枚ずつ(時刻と街だけ。グループごとの複製は1つにまとめる)
    /// F-B-07:ひらいた 画面で 友だちが 0人か(のせても いま 見る 人が いない)
    private var revealNoFriends: Bool { !layerData(sharedGroups: sharedGroups).friends.contains { !$0.isMe } }

    private var todayShots: [TodayShot] {
        guard let user = currentUser else { return [] }
        let window = DailyWindow.latest(for: now)
        var seen = Set<String>()
        return user.photos
            .filter { $0.captureDate >= window.open && $0.captureDate < window.close }
            .sorted { $0.captureDate < $1.captureDate }
            .compactMap { photo -> TodayShot? in
                guard seen.insert(photo.dedupeKey).inserted else { return nil }
                return TodayShot(id: photo.dedupeKey, takenAt: photo.captureDate, city: photo.locationName)
            }
    }

    private var myCaptureDates: [Date] {
        currentUser?.photos.map(\.captureDate) ?? []
    }

    private var hasDeposited: Bool {
        !exposureDays.isEmpty || !myCaptureDates.isEmpty
    }

    // MARK: - 状態(1か所で計算する)

    private func homeState(at date: Date) -> HomeState {
        HomeState.resolve(
            now: date,
            myCaptureDates: myCaptureDates,
            hasDeposited: hasDeposited,
            openedWindowKey: openedWindowKey.isEmpty ? nil : openedWindowKey,
            yesterdayDecision: YesterdayDecision.resolve(yesterdayOwnPosted: openedUndeclined(at: date).map(\.isPosted)),
            filmUsed: FilmCounter.shared.used
        )
    }

    /// 【D】昨日の 自分の 写真のうち、今日 ひらいていて「投稿しない」を 選んでいないもの(投稿の 選択の 対象)
    private func openedUndeclined(at date: Date) -> [LaterPhoto] {
        yesterdayOwnPhotos(at: date).filter { !$0.postDeclined && OwnReveal.isOpen(takenAt: $0.captureDate, now: date) }
    }

    /// 昨日の窓の、自分の写真(グループごとの複製を含む)
    private func yesterdayOwnPhotos(at date: Date) -> [LaterPhoto] {
        guard let currentUser else { return [] }
        return YesterdayPostStore.yesterdayOwnPhotos(of: currentUser, now: date)
    }

    private var state: HomeState { homeState(at: now) }

    /// 自動で決まるホーム:撮影後(ready / opened / more)は昨日のホーム、それ以外は今日のホーム。
    private var autoHomeKind: HomeKind { state.usesGroupHome ? .yesterday : .today }

    /// いま見せるホーム。今日手で選んでいれば、それ。なければ自動(撮ったあとは昨日、まだなら今日)。
    private var homeKind: HomeKind {
        if pickedOnDay == DailyWindow.key(for: now), let kind = HomeKind(rawValue: pickedKindRaw) { return kind }
        return autoHomeKind
    }

    /// 昨日のホーム(v5:MONDO / GROUP / カレンダー)を見せているか。
    private var usesV5Home: Bool { homeKind == .yesterday && !UIFlag.v64 }

    /// 今日を撮る前に、手で昨日のホームをひらいている(昨日のものは、ぼかしてロック)
    private var yesterdayLocked: Bool { usesV5Home && !state.usesGroupHome }

    /// 切りかえ中は、2つのホームをどちらも出す
    private var rendersToday: Bool { !usesV5Home || irisMode != nil }
    private var rendersV5: Bool { usesV5Home || irisMode != nil }

    /// 白 × シックのホームを見せているか(撮る前の今日のホーム。背景・月の下のフェードも白地用にする)
    private var isChicHome: Bool { state.usesChicHome && !usesV5Home }

    private var avatarSwitch: AvatarSwitch {
        AvatarSwitch(
            current: homeKind,
            flipToken: avatarFlipToken,
            onSwitch: { switchHome(to: homeKind.other) },
            onMenu: presentHomeMenu,
            onCenter: { avatarCenter = $0 }
        )
    }

    /// 今日、シャッターを切った数(FilmCounter。切った瞬間に増え、保存の成否では戻らない。上限は FilmRoll.shotsPerDay)
    private var filmUsed: Int { FilmCounter.shared.used }

    /// のこりが 0 のとき、撮影の入口(月・今日を撮る・ショートカットなど)をことわる:knock(F-Z-15:叱らない)+「今日は、ここまで」。
    /// ことわったら true
    private func refuseIfFilmEmpty() -> Bool {
        guard FilmCounter.shared.remaining == 0 else { return false }
        NotYetV171.touch()
        presentToast("今日は、ここまで")
        return true
    }

    /// 今日(直近の窓)、保存ずみの自分の写真の撮影ごとのキー。FilmCounter に合わせる(昔の写真・ほかの端末の撮影も数に入る)
    private func reconcileFilm() {
        FilmCounter.shared.refresh()
        FilmCounter.shared.reconcile(savedKeys: todayShots.map(\.id))
    }

    /// 昨日の光(件数だけを数える。昨日の写真の画像はHomeで取得しない)。
    /// ユーザー未確定・まだ同期していない間は「確認中」、同期に失敗して0件の時は「失敗」。
    private var yesterdayLight: YesterdayLight {
        guard currentUser != nil else { return .loading }
        let count = HomeState.yesterdayPhotoCount(in: userGroups, now: now)
        if count > 0 { return .count(count) }
        switch syncStatus {
        case .loading: return .loading
        case .failed: return .failed
        case .ok: return .count(0)
        }
    }

    /// グループの列の要約(昨日、投稿した人数。だれが投稿したかは持たない)
    private var groupSummaries: [GroupSummary] {
        GroupRingMath.summaries(for: sharedGroups, now: now, blocked: Set(blockedUsers.map(\.blockedCloudKitUserRecordName)))
    }

    /// 今日(直近の窓)預けた人数(グループごと。誰が預けたかは出さない)
    private var depositedToday: [UUID: Int] {
        let window = DailyWindow.latest(for: now)
        var result: [UUID: Int] = [:]
        for group in sharedGroups {
            let authors = Set(group.photos.filter { $0.captureDate >= window.open && $0.captureDate < window.close }.map(\.dedupeKey))
            result[group.id] = authors.count
        }
        return result
    }

    private func yesterdayDepositors(in group: LaterGroup) -> Int {
        let window = DailyWindow.yesterday(for: now)
        return Set(group.photos.filter { $0.captureDate >= window.open && $0.captureDate < window.close }.map(\.dedupeKey)).count
    }

    // MARK: - 現像カード

    /// 現像カードに出す1枚の撮影時刻
    private var developCapture: Date? {
        switch state {
        case .night, .deciding, .ready, .opened, .more:
            let window = DailyWindow.latest(for: now)
            return myCaptureDates.filter { $0 >= window.open && $0 < window.close }.max()
                ?? exposureDays.first { $0.captureDate >= window.open && $0.captureDate < window.close }?.captureDate
        case .dawn:
            let open = DailyWindow.latest(for: now).open
            let fromPhotos = myCaptureDates.filter { $0 < open }.max()
            let fromDays = exposureDays.first { $0.captureDate < open }?.captureDate
            return [fromPhotos, fromDays].compactMap { $0 }.max()
        case .rest, .first:
            return nil
        }
    }

    private var developContent: HomeDevelopCard.Content {
        switch state {
        case .rest: return .rest
        case .first: return .first
        case .dawn:
            guard let at = developCapture else { return .rest }
            return .developed(capturedAt: at)
        case .night, .deciding, .ready, .opened, .more:
            guard let at = developCapture else { return .first }
            return .developing(capturedAt: at, isNight: state.isNight)
        }
    }

    private var developDay: ExposureDay? {
        guard let at = developCapture else { return nil }
        let key = ExposureDayStore.dayKey(for: at)
        return exposureDays.first { $0.dayKey == key }
    }

    private var developTones: [Color] {
        let tones = developDay?.toneHexes.map { Color(hex: $0) } ?? []
        return tones.count >= 3 ? tones : DevelopProgress.defaultTones
    }

    // MARK: - 昨日を見る

    private func groupItems(_ scope: YesterdayScope) -> [YesterdayItem] {
        let target: [LaterGroup]
        switch scope {
        case .group(let id): target = userGroups.filter { $0.id == id }
        default: target = userGroups
        }
        let items = YesterdayItem.collect(
            from: target,
            myRecordName: CloudKitManager.current?.currentUserRecordName ?? currentUser?.cloudKitUserRecordName,
            myProfileID: currentUser?.id,
            blocked: Set(blockedUsers.map(\.blockedCloudKitUserRecordName)),
            now: now
        )
        return scope == .mine ? items.filter(\.isMine) : items
    }

    private var yesterdayItems: [YesterdayItem]? {
        if yesterdayScope == .mondo {
            return nil
        }
        var items = groupItems(yesterdayScope)
        if items.isEmpty, syncStatus == .failed, yesterdayScope != .mine { return nil }
        // 層の「昨日のみんな」から押した1枚から、ひらく
        if let lead = yesterdayLeadID, let index = items.firstIndex(where: { $0.id == lead }) {
            items.insert(items.remove(at: index), at: 0)
        }
        return items
    }

    private var mondoImageLoader: ((YesterdayItem) async -> UIImage?)? {
        guard yesterdayScope == .mondo else { return nil }
        return { item in await mondoImage(item) }
    }

    private func retryYesterday() {
        Task {
            if yesterdayScope == .mondo { await loadMondoForViewer() } else { await refreshAllGroups() }
        }
    }

    private var yesterdayViewer: some View {
        YesterdayViewer(
            items: yesterdayItems,
            scope: yesterdayScope,
            groups: sharedGroups,
            haptics: haptics,
            onScopeChange: changeYesterdayScope,
            onRetry: retryYesterday,
            onClose: closeYesterday,
            totalCount: yesterdayScope == .mondo ? WorldCountStore.shared.count : nil,
            remoteImage: mondoImageLoader,
            everyoneHasPhotos: !groupItems(.everyone).isEmpty,
            isReloading: yesterdayScope == .mondo && mondoLoad == .loading,
            showsTodayCard: filmUsed > 0
        )
    }

    /// ビューアを開くときの範囲:自分が0枚で、みんなに写真があるなら、はじめから「みんな」(空の画面に着地させない)
    private func openingScope(_ requested: YesterdayScope) -> YesterdayScope {
        guard requested == .mine, groupItems(.mine).isEmpty, !groupItems(.everyone).isEmpty else { return requested }
        return .everyone
    }

    /// 範囲をかえる。Mondo は、そのとき取りに行く
    private func changeYesterdayScope(_ scope: YesterdayScope) {
        withAnimation(.easeInOut(duration: 0.4)) { yesterdayScope = scope }
        if scope == .mondo, mondoLoad != .loading { Task { await loadMondoForViewer() } }
    }

    private func loadMondoForViewer() async {
        mondoLoad = .loading
        let dayKey = ExposureDayStore.dayKey(for: DailyWindow.yesterday(for: now).open)
        do {
            let summary = try await MondoService.shared.fetchDay(dayKey: dayKey, blocked: MondoService.blockedMondoIDs(blockedUsers))
            WorldCountStore.shared.record(summary)
            mondoLoad = .loaded(Array(summary.entries.prefix(MondoConfig.maxCards)))
        } catch {
            // 取得の失敗・集計がまだ:空の画面(エラーコードや英語は出さない)
            mondoLoad = .failed
        }
    }

    private func mondoImage(_ item: YesterdayItem) async -> UIImage? {
        guard case .loaded(let entries) = mondoLoad, let entry = entries.first(where: { $0.id == item.id }) else { return nil }
        if let full = await MondoService.shared.fullImage(for: entry) { return full }
        return await MondoService.shared.thumbnail(for: entry)
    }

    /// 画面の中身(型チェックを軽くするため、修飾子の列 body とは分けている)
    private var rootStack: some View {
        // グループの絞りこみは重い(全グループ × メンバー)。毎フレーム動く TimelineView の中で
        // 何度も計算しないよう、ここで1回だけ求める。
        let sharedGroups = self.sharedGroups
        let groupSummaries = GroupRingMath.summaries(for: sharedGroups, now: now, blocked: Set(blockedUsers.map(\.blockedCloudKitUserRecordName)))
        let canCreateGroup = sharedGroups.count < GroupMembershipPolicy.maxGroupsPerUser
        return ZStack {
            (isChicHome && screen == .home ? palette.bg : Color.black).ignoresSafeArea()

            if rendersToday {
            TimelineView(.animation(paused: launchClock == nil && sparkleStart == nil)) { context in
            HomeViewSwitch(
                state: state,
                now: now,
                light: WorldCountStore.shared.light,
                developContent: developContent,
                developTexture: developTexture,
                shotsToday: filmUsed,
                tones: developTones,
                openedTones: DevelopProgress.defaultTones,
                groupSummaries: groupSummaries,
                canCreateGroup: canCreateGroup,
                isCovered: isHomeCovered,
                holdModel: holdModel,
                avatarImage: currentUser?.profileImageData.flatMap(UIImage.init(data:)),
                avatarSeed: currentUser?.id,
                showsAvatarBadge: !avatarBadgePending.isEmpty,
                onOpenProfile: onOpenProfile,
                onOpenMe: onOpenMe,
                avatarSwitch: avatarSwitch,
                avatarName: currentUser?.name ?? "",
                onDevelopTap: { developPage = 0; showingDevelopSheet = true },
                onSelectGroup: { id in openChat(id) },
                onCreateGroup: { gateIntro(.trip) { newGroupPrefill = nil; showingNewGroup = true } },
                onJoinGroup: {
                    NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.scan)
                },
                onAddGroup: { showingAddGroupSheet = true },
                arrivingGroupID: arrivingGroupID,
                launch: launchFrame(at: context.date),
                sparkle: sparkle(at: context.date),
                onOrbTap: tapOrb,
                onOpenYesterday: { openYesterday(scope: .mine) },
                isDiving: isDivingToMondo,
                layerData: layerData(sharedGroups: sharedGroups),
                layerActions: layerActions(sharedGroups: sharedGroups),
                todayShots: todayShots,
                onOpenShot: { index in
                    developPage = index
                    showingDevelopSheet = true
                },
                v17: v17Data(sharedGroups: sharedGroups),
                v17Actions: v17Actions(sharedGroups: sharedGroups),
                groups: sharedGroups,
                onOpenChat: { id in openChat(id) },
                onReplyPhoto: { id, photo in
                    chatReply = photo
                    openChat(id)
                }
            )
            }
            .opacity(homeOpacity)
            .allowsHitTesting(screen == .home && !isMoonAnimating && launchClock == nil && irisMode == nil)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "撮影画面をひらく") { openCameraFromAccessibility() }
            }

            // 撮影後の Home(v5)。撮影画面などの下にも残しておく(もどったとき、画面の位置を保つ)
            if rendersV5 {
                HomeV5Container(
                    state: state,
                    now: now,
                    haptics: haptics,
                    shotsToday: filmUsed,
                    currentUser: currentUser,
                    sharedGroups: sharedGroups,
                    canCreateGroup: canCreateGroup,
                    avatarImage: currentUser?.profileImageData.flatMap(UIImage.init(data:)),
                    showsAvatarBadge: !avatarBadgePending.isEmpty,
                    isCovered: isHomeCovered,
                    shotEvent: shotEvent,
                    onOpenProfile: onOpenProfile,
                    onOpenMe: onOpenMe,
                    onOpenGroupSheet: { id in openChat(id) },
                    onAddGroup: { showingAddGroupSheet = true },
                    onCreateGroup: { prefill in
                        gateIntro(.trip) { newGroupPrefill = prefill; showingNewGroup = true }
                    },
                    onJoinGroup: {
                        NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.scan)
                    },
                    locked: yesterdayLocked,
                    avatarSwitch: avatarSwitch,
                    friendsData: layerData(sharedGroups: sharedGroups),
                    friendsActions: layerActions(sharedGroups: sharedGroups),
                    onInviteFriend: { gateIntro(.friends) { showingFriendsHub = true } }
                )
                .opacity(v5Opacity * (irisMode == .fade ? irisFade : 1))
                // カメラの絞り:アバターの中心から広がる円の中だけ、昨日のホームを見せる
                .clipShape(IrisClip(active: irisMode == .circle, center: irisCenterLocal, radius: irisRadius))
                .allowsHitTesting(screen == .home && launchClock == nil && v5Opacity > 0.99 && irisMode == nil)
                .accessibilityElement(children: .contain)
                .accessibilityAction(named: "撮影画面をひらく") { openCameraFromAccessibility() }
                // 切りかえ中だけ、今日のホームの上に重ねる(ふだんは宣言の順のまま)
                .zIndex(irisMode == nil ? 0 : 1)

                if irisMode == .circle {
                    IrisRing(center: irisCenterLocal, radius: irisRadius)
                        .zIndex(2)
                }
            }

            switch screen {
            case .home:
                EmptyView()
            case .shoot:
                // 撮影画面は、下の drawerLayer(左から出てくる引き出し)
                EmptyView()
            case .yesterday:
                yesterdayViewer
                .transition(.opacity)
            case .mondo:
                Color.black.ignoresSafeArea()
                    .transition(.opacity)
            case .decide:
                decideView
                    .transition(.opacity)
            }

            if rendersToday {
            // 月のうしろの、画面の下から黒へのフェード(月の下半分は黒へ溶ける)。白 × シックのホームでは出さない
            LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                .frame(height: 120)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .opacity(screen == .home && !isChicHome ? bottomFadeOpacity : 0)
                .allowsHitTesting(false)
                .ignoresSafeArea()

            // 月は画面の下端からの距離で置くため、セーフエリアを含む全画面の座標で配置する。
            GeometryReader { proxy in
                TimelineView(.animation(paused: launchClock == nil)) { context in
                    let frame = launchFrame(at: context.date)
                    moonLayer(size: proxy.size, launch: frame)
                        .offset(y: frame.moonOffset)
                        .opacity(frame.moonOpacity * (isDivingToMondo || UIFlag.v64 ? 0 : 1))
                        .allowsHitTesting(!UIFlag.v64)
                        .animation(.easeOut(duration: 0.32), value: isDivingToMondo)
                }
                .onAppear { screenSize = proxy.size }
                .onChange(of: proxy.size) { _, size in screenSize = size }
                moonHintAnchor(size: proxy.size)
            }
            .ignoresSafeArea()

            // 月の下端の黒(月の下半分を黒へ溶かす)
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: 40)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .opacity(screen == .home && !isChicHome ? bottomFadeOpacity : 0)
                .allowsHitTesting(false)
                .ignoresSafeArea()

            // 【D】撮ったあとの 現像の画面(全画面・黒)。保存を 待つ あいだは 黒い幕だけ
            if revealCover || revealRequest != nil {
                ZStack {
                    Color.black.ignoresSafeArea()
                    if serverRevealWaiting, revealRequest == nil {
                        // F-C-04:サーバーの 返事を 待って いる あいだ(最大8秒)。撮った チェキの ぼかし + 1行(動きは 不透明度だけ)
                        RevealWaitCurtainV14(blur: revealWaitThumb.flatMap { t in
                            V64Images.image(key: t.key, data: t.data, maxPixel: 96).map { V64Images.blurred(key: t.key, source: $0, radius: 10) }
                        })
                        .transition(.opacity)
                    }
                    if let request = revealRequest {
                        ReleaseRevealV89View(image: request.image, ordinal: request.ordinal, count: request.count, tag: request.tag, time: request.time,
                                             place: request.place, playsReveal: request.playsReveal,
                                             noFriends: revealNoFriends) { outcome in      // F-B-07
                            finishReveal(request, outcome: outcome)
                        }
                        .id(request.id)
                        .transition(.opacity)
                    }
                }
                .transition(.opacity)
                .zIndex(9)
            }

            // v143:のせた 後の 帯(6秒で 消える・×でも 消せる)
            if let band = postedBand {
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        Label("のせた", systemImage: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white)
                        Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 18)
                        Button { LTHaptics.play(.tap); postedBand = nil; shareCardRequest = band } label: {
                            HStack(spacing: 4) { Text("ストーリーにも"); Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)) }
                                .font(.system(size: 15, weight: .heavy)).foregroundStyle(.white).frame(minHeight: 44)
                        }.buttonStyle(.plain)
                        Button { LTHaptics.play(.tap); withAnimation(.easeIn(duration: 0.2)) { postedBand = nil } } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.8)).frame(width: 44, height: 44)
                        }.accessibilityLabel("とじる")
                    }
                    .padding(.leading, 18).padding(.trailing, 2).frame(height: 48).ltGlass(in: Capsule(), interactive: true)
                    .padding(.bottom, 168)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(8)
            }

            // v18.2:撮ったチェキが、物干しへ とぶ
            if let shotFlight {
                ShotFlightOverlay(handOff: shotFlight.handOff, start: shotFlight.start, reduceMotion: reduceMotion) {
                    shotLanded(shotFlight.handOff)
                }
                .id(shotFlight.handOff.id)
                .zIndex(5)
            }

            // ひらく瞬間の、画面をおおうオレンジの光
            GeometryReader { proxy in
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "FFE2C2"), HomePalette.orange, Color(hex: "C2603A")], center: .center, startRadius: 0, endRadius: 60))
                    .frame(width: 120, height: 120)
                    .scaleEffect(openLightScale)
                    .position(x: proxy.size.width / 2, y: proxy.size.height - MoonLayout.visibleHeight / 2)
                    .opacity(openLightOpacity)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            }

            // 撮影画面。月のタップでひらく。
            if screen == .shoot {
                CaptureFlow(
                    onCancel: {
                        // 月のふくらみの途中でも、戻るはかならず反応させる
                        isMoonAnimating = false
                        MusicPlayback.shared.fadeOut()   // v89:Home へ もどったら 止める
                        shrinkMoonBack()
                    },
                    onFinish: { photo, tags, place, shotIndex in
                        // 写真が返った時点で1回だけ。保存だけ行う(見せる動きとは つなげない)
                        saveCapturedShot(photo: photo, tags: tags, place: place, shotIndex: shotIndex)
                    },
                    onShot: { handOff in MusicPlayback.shared.fadeOut(); landShot(handOff) },
                    onCaptureFailed: {
                        FilmCounter.shared.refundLast(reason: "noPhoto")   // 撮れなかった:数えない
                        FilmLanding.shared.pending = nil
                        presentToast("撮れませんでした。もう一度", kind: .error)
                    },
                    onFinishVideo: { video, tags, place, _ in saveCapturedVideo(video, tags: tags, place: place) }
                )
                .transition(
                    !usesV5Home ? .opacity.combined(with: .scale(scale: 1.06))
                        : (reduceMotion ? .opacity : .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 1.06)),
                            removal: .move(edge: .leading)
                        ))
                )
                .zIndex(10)
            }

            // 起動アニメーション中:画面のどこかをタップしたら、200msで最後へ(Homeの操作は終わるまで無効)
            if launchClock != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture(perform: skipLaunch)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("起動のアニメーションを飛ばす")
                    .zIndex(20)
            }

            // 切りかえたあとの小さなチップ(アバターの下に1.1秒)
            if let chip = switchChip, !showsHomeMenu {
                HomeSwitchChip(avatarImage: currentUser?.profileImageData.flatMap(UIImage.init(data:)), avatarSeed: currentUser?.id, kind: chip)
                    .position(x: min(max(irisCenterLocal.x, 80), max(80, rootFrame.width - 80)), y: irisCenterLocal.y + 22 + 36)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .allowsHitTesting(false)
                    .zIndex(17)
            }

            // 長押しのメニュー(アバターの下・右そろえ)
            if showsHomeMenu {
                HomeSwitchMenu(
                    current: homeKind,
                    avatarCenter: avatarCenter,
                    onPick: pickHomeFromMenu,
                    onClose: { withAnimation(.easeOut(duration: 0.15)) { showsHomeMenu = false } }
                )
                .transition(.opacity)
                .zIndex(18)
            }

            // Reduce Motion の起動(黒 → Home の250msフェード)
            if launchFadeOpacity > 0 {
                Color.black
                    .ignoresSafeArea()
                    .opacity(launchFadeOpacity)
                    .allowsHitTesting(false)
                    .zIndex(21)
            }

            if isShowingExposureVeil {
                Color.black
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if firstLightOpacity > 0 {
                FirstShotLight(progress: firstLightProgress)
                    .opacity(firstLightOpacity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(22)
            }

            if let item = toastCenter.item {
                // F-G-08:置き場所の 決まり(Home は 今日の フィルムの バーの 上に 重ねる ・ 撮って招待 と タブには かけない)。押すと とじる ・ ボタンは ライム
                LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, LTToastRules.homeBottom)
                    .ignoresSafeArea(edges: .bottom)        // 下の バーは 画面の 下から はかる(ホームバーの ある 機種でも 同じ 所)
                    .id(item.id)
                    .transition(.opacity)
                    // v47:部屋・グループ作成の上でも かくれない
                    .zIndex(100)
            }

            if let group = tripHome {
                TripRoomV143Host(
                    group: group, me: currentUser, unread: tripHomeData(group).unread,
                    onClose: { withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) { tripHome = nil } },
                    onShoot: { tripHome = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { CaptureRequestStore.shared.pendingRequestID = UUID() } },
                    onChat: { withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) { chatGroup = group } },
                    onInvite: { sheetGroup = group },
                    onSettings: { settingsGroup = group }
                )
                .transition(.move(edge: .trailing))
                .zIndex(8)
            }

            if let group = chatGroup, !group.isPersonalSpace {
                // v129:Trip の チャット = TripChatV129View(送れる チャット)
                TripChatV129View(
                    group: group,
                    onClose: { withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) { chatGroup = nil } },
                    initialReply: chatReply
                )
                .onDisappear { chatReply = nil }
                .transition(.move(edge: .trailing))
                .zIndex(9)
            } else if let group = chatGroup {
                GroupChatRoomView(
                    group: group,
                    friends: layerData(sharedGroups: sharedGroups).friends,
                    onClose: { withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) { chatGroup = nil } },
                    onOpenGroupSheet: { sheetGroup = group },
                    initialReply: chatReply
                )
                .onDisappear { chatReply = nil }
                .transition(.move(edge: .trailing))
                .zIndex(9)
            }

            if let group = sheetGroup {
                BottomSheetContainer(topInset: 150, onClose: { LayerHaptics.soft(); sheetGroup = nil }) {
                    GroupSheet(
                        group: group,
                        summary: groupSummaries.first { $0.id == group.id }
                            ?? GroupRingMath.summaries(for: [group], now: now)[0],
                        state: state,
                        haptics: haptics,
                        onClose: { sheetGroup = nil },
                        onOpen: { openYesterday(scope: .group(group.id)) },
                        onView: { viewYesterday(scope: .group(group.id)) },
                        onSettings: { settingsGroup = group },
                        onShowQR: { url in
                            let s = groupSummaries.first { $0.id == group.id }
                            withAnimation(.easeOut(duration: 0.25)) { inviteQR = (group, url, s?.auraIndex ?? 0, s?.memberCount ?? 1) }
                        }
                    )
                }
                .id(group.id)
                .zIndex(10)
            }

            Color.clear
                .fullScreenCover(isPresented: Binding(get: { settingsGroup != nil }, set: { if !$0 { settingsGroup = nil } })) {
                    // v58 §5:TRIP SETTINGS。見た目は New trip と 同じ ウィザード。
                    // 保存(なまえ・表紙)・ぬける・おわるの 本物の 処理は、今までと 同じ 呼び出しに まかせる(ここでは 新しく 作らない)。
                    if let group = settingsGroup, UIFlag.v64 {
                        // v106 §5:編集は 1枚の シート(新しく つくる 流れは そのまま)
                        TripSettingsV106Sheet(
                            group: group,
                            isHost: GroupLeaveService.isHost(group, currentUserRecordName: CloudKitManager.current?.currentUserRecordName ?? currentUser?.cloudKitUserRecordName),
                            onInvite: { settingsGroup = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sheetGroup = group } },
                            onLeave: {
                                guard let user = currentUser else { return }
                                settingsGroup = nil
                                leavingGroup = group
                                withAnimation(.easeOut(duration: 0.25)) { leaveSnapshot = LeaveSnapshot(group: group, user: user) }
                            },
                            onEnd: {
                                guard let user = currentUser else { return }
                                settingsGroup = nil
                                leavingGroup = group
                                isEndingTrip = true
                                withAnimation(.easeOut(duration: 0.25)) { leaveSnapshot = LeaveSnapshot(group: group, user: user) }
                            },
                            onClose: { settingsGroup = nil }
                        )
                    } else if let group = settingsGroup {
                        NewGroupFlowView(
                            friends: layerData(sharedGroups: sharedGroups).friends.filter { !$0.isMe }.map {
                                GroupCreateFriend(id: $0.id, name: $0.name, avatarData: $0.avatarData, seed: $0.seed)
                            },
                            onCreated: { _ in },
                            onClose: { settingsGroup = nil },
                            existingGroup: group,
                            onLeaveRequested: {
                                guard let user = currentUser else { return }
                                settingsGroup = nil
                                leavingGroup = group
                                withAnimation(.easeOut(duration: 0.25)) { leaveSnapshot = LeaveSnapshot(group: group, user: user) }
                            },
                            onEndTripRequested: {
                                // v58 §5:「Trip をおわる」。GroupLeaveOverlay の 演出を 再利用し、
                                // 実際の 処理は GroupLeaveService.endTrip(CKShare + 合言葉レコードの 削除。
                                // 写真/ゾーン自体は 消さない。7日の 自然消滅に まかせる)。
                                guard let user = currentUser else { return }
                                settingsGroup = nil
                                leavingGroup = group
                                isEndingTrip = true
                                withAnimation(.easeOut(duration: 0.25)) { leaveSnapshot = LeaveSnapshot(group: group, user: user) }
                            }
                        )
                    }
                }

            if let snapshot = leaveSnapshot {
                GroupLeaveOverlay(snapshot: snapshot, haptics: haptics, perform: {
                    guard let group = leavingGroup, let user = currentUser else { throw GroupLeaveService.LeaveError.notReady }
                    if isEndingTrip {
                        try await GroupLeaveService.endTrip(group, user: user, context: context)
                    } else {
                        try await GroupLeaveService.leave(group, user: user, context: context)
                    }
                }, onCancel: {
                    withAnimation(.easeOut(duration: 0.25)) { leaveSnapshot = nil }
                    leavingGroup = nil
                    isEndingTrip = false
                }, onHome: {
                    // Home へ:そのグループは列から小さくなって消え、右のグループが左へ寄る
                    settingsGroup = nil
                    sheetGroup = nil
                    leavingGroup = nil
                    let wasEnding = isEndingTrip
                    isEndingTrip = false
                    withAnimation(.easeOut(duration: 0.3)) { leaveSnapshot = nil }
                    presentToast(wasEnding ? "『\(snapshot.name)』をおわりました" : "『\(snapshot.name)』から抜けました", kind: .success)
                }, isEndingTrip: isEndingTrip)
                .transition(.opacity)
                .zIndex(40)
            }

            if let ended = endedGroup {
                GroupEndedView(ended: ended) {
                    withAnimation(.easeOut(duration: 0.3)) { endedGroup = nil }
                    showNextEndedGroup()
                }
                .transition(.opacity)
                .zIndex(41)
            }

            if let inviteQR {
                InviteQROverlay(group: inviteQR.group, url: inviteQR.url, auraIndex: inviteQR.aura, memberCount: inviteQR.memberCount) {
                    withAnimation(.easeOut(duration: 0.25)) { self.inviteQR = nil }
                }
                .transition(.opacity)
                .zIndex(30)
            }

            if showingDevelopSheet, let at = developCapture {
                BottomSheetContainer(
                    topInset: 100,
                    fill: AnyShapeStyle(LinearGradient(colors: [Color(hex: "1B1B1F"), Color(hex: "0C0C0E")], startPoint: .top, endPoint: .bottom)),
                    onClose: { showingDevelopSheet = false }
                ) {
                    if state != .dawn && !todayShots.isEmpty {
                        // v14 ⑧:今日撮った枚数ぶん(1〜3枚)をめくれる。撮った枠からは、その枚数目で開く
                        DevelopPager(shots: todayShots, now: now, startIndex: developPage, onClose: { showingDevelopSheet = false })
                    } else {
                        DevelopSheet(
                            capturedAt: at,
                            isDeveloped: state == .dawn,
                            now: now,
                            texture: developTexture,
                            tones: developTones,
                            haptics: haptics
                        )
                    }
                }
                .zIndex(10)
            }
        }
    }

    private var lifecycleLayer: some View {
        rootStack
        // 【B】保存できた 自分の写真の 時刻(ひらく判定 OwnReveal に 使う)。保存に 成功した 写真だけが ここに 入る
        .task(id: myCaptureDates.count) { OwnShotLedger.shared.update(myCaptureDates) }
        .onAppear {
            AppLaunchTiming.reportHomeDisplayedIfNeeded()
            haptics.prepare()
            showNextEndedGroup()
            now = clock()
            reconcileFilm()
            openYesterdayForGroupHome()
            beginLaunchIfNeeded()
        }
        .task(id: currentUser?.id) {
            // 層:2日より古いノックを消す・送りそこねた👍を送る
            await LampGroupSync.flush(groups: sharedGroups)
        }
        .task(id: currentUser?.id) {
            // 前回、保存しきれなかった1枚(撮影後に時間切れ・アプリ終了)を、もう一度保存する
            await retryPendingShots()
        }
        .task(id: now) {
            // 世界の光:昨日の数を1回だけ取りに行く(その日の窓の間はキャッシュ)。ネットワークは待たない
            await WorldCountStore.shared.refreshIfNeeded(now: now, blocked: MondoService.blockedMondoIDs(blockedUsers))
        }
        .task(id: developDay?.dayKey) {
            guard let day = developDay else {
                developTexture = nil
                return
            }
            developTexture = await DevelopTexture.make(from: day.thumbnailData, key: "develop-\(day.dayKey)")
        }
        .task {
            #if DEBUG
            Task { await debugShowToast() }
            #endif
            // 時刻は1分ごと(分の変わり目)に進める。9:00・24:00ちょうどで状態が切りかわる。
            while !Task.isCancelled {
                let seconds = Calendar.current.component(.second, from: clock())
                try? await Task.sleep(for: .seconds(Double(60 - seconds) + 0.05))
                guard !Task.isCancelled else { return }
                updateNow()
            }
        }
        .task {
            // Homeが見えている間だけ同期する。
            while !Task.isCancelled {
                if selectedMainTabIndex == Self.homeTabIndex {
                    await refreshAllGroups()
                }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // バックグラウンドから戻った時・時計を変えた時は時間が経っている可能性があるため再計算する。
            if phase == .background { wasInBackground = true }
            if phase == .active {
                updateNow()
                showNextEndedGroup()
                syncWidget()
                // Mondo:送れなかった公開を、もう一度送る
                Task { await MondoService.shared.retryPending(context: context) }
                // ウォーム起動:アニメーションなし。光だけ0.4秒きらめく。
                if wasInBackground, launchClock == nil, !reduceMotion {
                    sparkleStart = Date()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { sparkleStart = nil }
                }
                wasInBackground = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            updateNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            updateNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: MondoNotice.name)) { note in
            // 静かに知らせる(触覚なし・理由は細かく言わない)
            if let text = note.userInfo?["text"] as? String { presentToast(text, kind: LTToastAction.kind(of: note)) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .groupEnded)) { _ in
            showNextEndedGroup()
        }
        .onReceive(NotificationCenter.default.publisher(for: .groupJoined)) { note in
            guard let id = note.object as? UUID else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                arrivingGroupID = id
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { arrivingGroupID = nil }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .homeToastRequested)) { note in
            // 小さなお知らせ(触覚なし)。種類(エラー ・ 成功)は userInfo["kind"](LTToastAction.home)
            if let text = note.object as? String {
                let kind = LTToastAction.kind(of: note)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { presentToast(text, kind: kind) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openGroupRequested)) { note in
            // 招待リンクをひらいた人が、すでにメンバーだった:そのグループの画面へ
            guard let id = note.object as? UUID, let group = sharedGroups.first(where: { $0.id == id }) else { return }
            if screen == .home { sheetGroup = group }
        }
        .onReceive(NotificationCenter.default.publisher(for: .replayLaunchAnimation)) { note in
            replayLaunch(note)
        }
        .onChange(of: state) { old, new in
            if case .ready = new { holdModel.reset() }
            openYesterdayForGroupHome()
            reportDevelopFinishedIfNeeded()
            // 9:00 をまたいだ:決めないままの昨日の1枚は、静かに消す(お知らせなし)
            YesterdayPostStore.pruneUndecided(context: context, cloudKitManager: CloudKitManager.current, now: clock())
            if screen == .decide, !isFinishingDecision, !isDeciding(new) {
                closeDecision(toast: nil)
            }
        }
        // Homeの上に昨日のビューア・撮影・シートなどが重なっている間は、端のスワイプでもProfileを開かない
        // (その画面で始めた横の動きは、その画面のもの)
        .preference(key: HomeNoSwipeRegionKey.self, value: isHomeCovered ? [CGRect.infinite] : [])
        .onGeometryChange(for: CGSize.self) { $0.size } action: { rootSize = $0 }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rootFrame = $0 }
        .onChange(of: state.usesGroupHome) { _, shot in
            // 撮ったら、手で選んだ分は外す(今日のホームで撮ったときは、これまでどおり昨日のホームへ)
            if shot { pickedOnDay = ""; pickedKindRaw = "" }
        }
        .onChange(of: screen) { _, value in
            if value != .home, showsHomeMenu { showsHomeMenu = false }
        }
    }

    /// F-A-10:Home 以外(撮影 ・ きのう ・ 決める)か、ひらく 演出が 出て いる
    private var launchPromptBusy: Bool { screen != .home || revealCover || revealRequest != nil }

    var body: some View {
        entryLayer
        .modifier(LaunchPromptBusyV170(reason: "today", busy: launchPromptBusy))   // F-A-10:撮影 ・ ひらく 演出 など その場の 全画面の 間は 起動の お願いを 出さない
        // 追加シートの間、後ろのHomeを暗く(黒55%)
        .overlay {
            Color.black.opacity(showingAddGroupSheet ? 0.55 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.3), value: showingAddGroupSheet)
        }
        .sheet(isPresented: $showingAddGroupSheet, onDismiss: { LayerHaptics.soft() }) {
            GroupAddSheet(
                groupCount: sharedGroups.count,
                onJoin: { chooseFromAddSheet { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.scan) } },
                onCreate: { chooseFromAddSheet { newGroupPrefill = nil; showingNewGroup = true } }
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { addSheetHeight = $0 }
            .presentationDetents([.height(addSheetHeight)])
            // 背景・文字・アイコンは、すべて Palette(昼:白 / 夜:#1C1C1F)から。すりガラス+白い文字はやめる
            .presentationBackground(palette.groupAdd.sheet)
            .presentationCornerRadius(34)
            .presentationDragIndicator(.hidden)
            .environment(\.palette, palette)
            .environment(\.colorScheme, palette.isNight ? .dark : .light)
        }
        .fullScreenCover(item: $shareCardRequest) { r in
            ShareCardScreenV134(image: r.image, captured: r.captureDate, tag: r.tag) { shareCardRequest = nil }
        }
        .fullScreenCover(item: $introRequest) { req in
            IntroStoryView(kind: req.kind, shotToday: FilmCounter.shared.used > 0) { pressed in
                introRequest = nil
                finishIntro(req, pressedAction: pressed)
            }
            .environment(\.palette, palette)
        }
        .onReceive(NotificationCenter.default.publisher(for: IntroStore.requested)) { note in
            guard let r = note.object as? IntroRequest, introRequest == nil, screen == .home, !isHomeCovered else { return }
            introRequest = r
        }
        .fullScreenCover(isPresented: $showingFriendsHub) {
            FriendsV68View(
                myName: currentUser?.name ?? "",
                myAvatarData: currentUser?.profileImageData,
                friends: layerData(sharedGroups: sharedGroups).friends,
                groups: sharedGroups,
                onClose: { showingFriendsHub = false },
                onOpenInviteToGroup: {
                    showingFriendsHub = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { newGroupPrefill = nil; showingNewGroup = true }
                }
            )
        }
        .fullScreenCover(isPresented: $showingNewGroup) {
            if UIFlag.v64 {
                TripNewV143View(
                    friends: layerData(sharedGroups: sharedGroups).friends.filter { !$0.isMe }.map {
                        GroupCreateFriend(id: $0.id, name: $0.name, avatarData: $0.avatarData, seed: $0.seed)
                    },
                    myAvatar: currentUser?.profileImageData.flatMap { UIImage(data: $0) },
                    onCreated: { name in
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { presentToast("「\(name)」をつくりました", kind: .success) }
                    },
                    onOpenTrip: { id in openChat(id) },
                    onClose: { showingNewGroup = false }
                )
            } else {
            NewGroupFlowView(
                initialName: newGroupPrefill,
                friends: layerData(sharedGroups: sharedGroups).friends.filter { !$0.isMe }.map {
                    GroupCreateFriend(id: $0.id, name: $0.name, avatarData: $0.avatarData, seed: $0.seed)
                },
                onCreated: { name in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { presentToast("「\(name)」をつくりました", kind: .success) }
                }
            ) { showingNewGroup = false }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { tripPass != nil }, set: { if !$0 { tripPass = nil } })) {
            if let pass = tripPass { TripPassView(data: pass, newlyMade: false, onStart: { tripPass = nil }, onClose: { tripPass = nil }) }
        }
        // ウィジェット:撮影・昨日をひらく・日付が変わる(状態が変わる)たびに、値を書いて更新
        .onAppear { syncWidget() }
        .onChange(of: hintBlocked, initial: true) { _, blocked in HintCenter.shared.setBlocked("today", blocked) }
        // v23:通知(「新しいメッセージが あります」)を タップ → その 部屋
        .onReceive(NotificationCenter.default.publisher(for: .chatNotificationTapped)) { note in
            if let id = note.object as? UUID { openChat(id) }
        }
        // v23:7日を すぎた メッセージの 掃除
        .task { await GroupChatStore.shared.prune(groups: sharedGroups) }
        .task { await DirectMessages.pruneOwnExpired() }
        // 友だち写真(DEBUG の API モード):あとから ひらく。Today / Home に いる 時だけ 出す(DM・プロフィール などの とちゅうでは 出さない)
        .task {
            guard SocialBackend.isAPI else { return }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "debugServerReveal") { serverRevealForce = true }       // シミュレーター確認用:起動引数 -debugServerReveal YES
            #endif
            serverRevealPending = true
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active, SocialBackend.isAPI { serverRevealPending = true } }
        .onReceive(NotificationCenter.default.publisher(for: .lattagShotOnServer)) { _ in if SocialBackend.isAPI { serverRevealPending = true } }
        .onReceive(NotificationCenter.default.publisher(for: .lattagRevealCheck)) { note in
            guard SocialBackend.isAPI else { return }
            serverRevealForce = (note.userInfo?["force"] as? Bool) == true
            serverRevealPending = true
        }
        .task(id: serverRevealPending) { await serverRevealLoop() }
        .task { await refreshBumpFriends() }
        .onReceive(NotificationCenter.default.publisher(for: .lattagFriendsChanged)) { _ in Task { await refreshBumpFriends() } }
        .task {
            // v21:途中で止まった RETRO-8 の書き出しを、つづきから
            RetroExportQueue.context = context
            RetroExportQueue.run()
        }
        .onReceive(NotificationCenter.default.publisher(for: .bumpFriendsChanged)) { _ in
            bumpFriends = BumpFriendStore.cached
            Task { await refreshBumpFriends() }
        }
        .onChange(of: state) { _, _ in syncWidget() }
        .onChange(of: openedWindowKey) { _, _ in syncWidget() }
        .onChange(of: widgetPhotoCount) { _, _ in syncWidget() }
        .onChange(of: myCaptureDates.count) { _, _ in
            reconcileFilm()
            syncWidget()
        }
        .onChange(of: captureRequest.pendingRequestID) { _, newValue in
            guard newValue != nil else { return }
            captureRequest.pendingRequestID = nil
            guard screen == .home else { return }
            if homeState(at: clock()).canShoot {
                if refuseIfFilmEmpty() { return }
                if usesV5Home { openShootV5() } else { expandMoon(to: .shoot) }
            } else if usesV5Home {
                // もう撮れない・時間外:カードで知らせる
                showCameraDenied(deniedDecision(for: homeState(at: clock())), feedback: true)
            }
        }
        // v47:ライブパネルの「develop」から、今日撮ったこまの現像シートを開く
        .onChange(of: developRequest.pendingRequestID) { _, newValue in
            guard newValue != nil else { return }
            developRequest.pendingRequestID = nil
            developPage = developRequest.startIndex
            showingDevelopSheet = true
        }
    }

    // MARK: - 今日 / 昨日 の切りかえ

    /// アバターの中心(このビューの座標)。まだ測れていないときは、右上の角に近い場所
    private var irisCenterLocal: CGPoint {
        if avatarCenter == .zero { return CGPoint(x: max(0, rootFrame.width - 42), y: 70) }
        return CGPoint(x: avatarCenter.x - rootFrame.minX, y: avatarCenter.y - rootFrame.minY)
    }

    private func presentHomeMenu() {
        guard !isSwitchingHome, screen == .home, launchClock == nil, !isMoonAnimating, !isHomeCovered else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { showsHomeMenu = true }
    }

    /// メニューの行をタップ:とじて、0.12秒あとに切りかえる
    private func pickHomeFromMenu(_ kind: HomeKind) {
        withAnimation(.easeOut(duration: 0.15)) { showsHomeMenu = false }
        guard kind != homeKind else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { switchHome(to: kind) }
    }

    /// 手でホームを切りかえる(その日だけ有効)。切りかえ中のタップは無視する。
    /// 昨日のホームは円(カメラの絞り)で 0.6 秒、もどるときは 0.55 秒。視差効果を減らす が入っているときは、0.2秒のクロスフェードだけ。
    private func switchHome(to target: HomeKind) {
        guard !isSwitchingHome, target != homeKind, screen == .home, launchClock == nil, !isMoonAnimating else { return }
        isSwitchingHome = true
        showsHomeMenu = false
        switchChip = nil
        avatarFlipToken &+= 1

        func commit() {
            pickedOnDay = DailyWindow.key(for: clock())
            pickedKindRaw = target.rawValue
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        let diagonal = max(1, hypot(rootFrame.width, rootFrame.height))
        let duration: Double

        if reduceMotion {
            duration = 0.2
            withTransaction(instant) {
                irisFade = target == .yesterday ? 0 : 1
                irisMode = .fade
                commit()
            }
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: duration)) { irisFade = target == .yesterday ? 1 : 0 }
            }
        } else if target == .yesterday {
            duration = 0.6
            withTransaction(instant) {
                irisRadius = 0
                irisMode = .circle
                commit()
            }
            DispatchQueue.main.async {
                withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: duration)) { irisRadius = diagonal }
            }
        } else {
            duration = 0.55
            withTransaction(instant) {
                irisRadius = diagonal
                irisMode = .circle
                commit()
            }
            DispatchQueue.main.async {
                withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: duration)) { irisRadius = 0 }
            }
        }

        // 切りかえた直後:カチッ(rigid)→ 0.04秒あとにふわっ(soft)。F-Z-08:形は 前の まま、入口だけ Haptics.play
        Haptics.play(.homeSwitch)

        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.03) {
            withTransaction(instant) {
                irisMode = nil
                irisFade = 1
                irisRadius = 0
            }
            isSwitchingHome = false
            showSwitchChip(target)
            AccessibilityNotification.Announcement("\(target.title)のホーム").post()
        }
    }

    /// 切りかえたあと、アバターの下に小さなチップを1.1秒だけ出す
    private func showSwitchChip(_ kind: HomeKind) {
        chipGeneration += 1
        let generation = chipGeneration
        withAnimation(.easeOut(duration: 0.2)) { switchChip = kind }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            guard generation == chipGeneration else { return }
            withAnimation(.easeOut(duration: 0.25)) { switchChip = nil }
        }
    }

    // MARK: - 起動アニメーション

    private func launchFrame(at date: Date) -> LaunchFrame {
        guard let launchClock else { return .finished }
        return LaunchFrame.at(launchClock.t(at: date), kind: launchClock.kind)
    }

    private func sparkle(at date: Date) -> Double {
        guard let sparkleStart else { return 0 }
        let u = date.timeIntervalSince(sparkleStart) / 0.4
        return u >= 1 ? 0 : sin(.pi * max(0, u))
    }

    /// コールドスタートの最初の1回だけ。ネットワークは待たず、前回の値(端末内のデータ)でそのまま進める。
    private func beginLaunchIfNeeded() {
        guard LaunchCoordinator.beginColdLaunchIfNeeded(now: clock()) != nil else { return }
        // v72 B:オープニングは アプリの いちばん 上(LaterApp)で 流す。終わると `.openingFinished`
    }

    /// v20 までの起動アニメーション(いまは使わない。デバッグの再生用に残す)
    private func beginLegacyLaunch(kind: LaunchKind) {
        // 撮影後の Home(v5)は、起動アニメーションを使わない(MONDO / GROUP が静かに出る)
        if homeState(at: clock()).usesGroupHome { return }
        if reduceMotion {
            launchFadeOpacity = 1
            withAnimation(.easeOut(duration: 0.25)) { launchFadeOpacity = 0 }
            return
        }
        let speed: Double = ProcessInfo.processInfo.isLowPowerModeEnabled ? 2 : 1
        let clock = LaunchClock(kind: kind, start: Date(), speed: speed)
        // 起動では触覚を鳴らさない(撮る・ひらく・えらぶ、のためにとっておく)
        launchClock = clock
        scheduleLaunchEnd(clock)
    }

    /// デバッグ:設定メニューから、種類・速さ・止める時刻を指定して再生しなおす。
    private func replayLaunch(_ note: Notification) {
        guard let raw = note.userInfo?["kind"] as? String, let kind = LaunchKind(rawValue: raw) else { return }
        var clock = LaunchClock(kind: kind, start: Date(), speed: note.userInfo?["speed"] as? Double ?? 1)
        clock.frozenT = note.userInfo?["frozenT"] as? Double
        haptics.cancelHold()
        launchClock = clock
        scheduleLaunchEnd(clock)
    }

    private func scheduleLaunchEnd(_ clock: LaunchClock) {
        let remaining = clock.remaining(at: Date())
        guard remaining.isFinite else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining + 0.02) {
            guard launchClock == clock, clock.isFinished(at: Date()) else { return }
            launchClock = nil
        }
    }

    /// タップで、すぐ最後へ(200ms)。進行中の触覚はすぐ止める。
    private func skipLaunch() {
        guard var clock = launchClock, clock.skip == nil else { return }
        let now = Date()
        clock.skip = (now, clock.t(at: now))
        launchClock = clock
        haptics.cancelHold()
        scheduleLaunchEnd(clock)
    }

    private func updateNow() {
        FilmCounter.shared.refresh()   // 9:00 をまたいだら、のこりを 3 にもどす
        withAnimation(.easeInOut(duration: 0.5)) { now = clock() }
    }

    /// 現像ずみ(dawn)になったら、アバターの白い点を点ける(その1枚につき1度)。
    private func reportDevelopFinishedIfNeeded() {
        guard case .developed(let at) = developContent else { return }
        let key = String(Int(at.timeIntervalSince1970))
        guard key != avatarBadgeAcknowledged, key != avatarBadgePending else { return }
        avatarBadgePending = key
    }

    // MARK: - 月

    private func moonLayer(size: CGSize, launch: LaunchFrame) -> some View {
        let plan = state.moonPlan(yesterday: yesterdayLight)
        return HomeMoon(
            mode: moonMode(for: plan),
            screenSize: size,
            holdModel: holdModel,
            haptics: haptics,
            textOpacity: moonTextOpacity,
            isInteractive: screen == .home && !isMoonAnimating,
            onTap: {
                HintCenter.shared.touched(.first)
                HintCenter.shared.touched(.unlock)
                // 押した瞬間の時刻で判定しなおす(表示中の状態が古い可能性があるため)。
                let current = homeState(at: clock()).moonPlan(yesterday: yesterdayLight)
                switch current {
                case .shoot:
                    // のこりがなければ、ひらかない(触覚+「今日は、ここまで」)
                    if !refuseIfFilmEmpty() { expandMoon(to: .shoot) }
                case .decide:
                    Haptics.play(.tick)  // v17:ごく軽く1回
                    openRevealChoice()
                case .review: viewYesterday(scope: .everyone)
                case .open, .locked: updateNow()
                }
            },
            onHoldComplete: { openYesterday(scope: .everyone) },
            onDimTap: {
                if FilmCounter.shared.remaining == 0 && !state.isNight {
                    Haptics.play(.warn)
                    presentToast("今日は、ここまで")
                } else if case .locked(let title, _) = plan { presentLockedToast(title) }
            },
            launchGlowOpacity: launch.moonGlowOpacity,
            launchGlowScale: launch.moonGlowScale,
            chic: isChicHome,
            restful: FilmCounter.shared.remaining == 0 && !state.isNight
        )
        .id(plan)
        .scaleEffect(moonScale, anchor: .center)
        .position(MoonLayout.center(in: size))
        .opacity(moonOpacity)
        .allowsHitTesting(screen == .home && !isMoonAnimating && launchClock == nil)
    }

    // MARK: はじめての 合図(月の「今日を撮る」)

    /// 月の 見えている ところ(画面の 下)に 合図を つける。見た目だけ(タップは 月が 受ける)
    private func moonHintAnchor(size: CGSize) -> some View {
        let key: FirstHintKey = HomeFirstDay.isInitial(now: now) ? .first : .unlock
        let width = MoonLayout.diameter(screenWidth: size.width) * 0.6
        return Color.clear
            .frame(width: width, height: MoonLayout.visibleHeight - 22)
            .firstHint(key, eligible: moonHintEligible && key != .unlock, edge: .top, shape: .capsule, onDark: palette.isNight, gap: 14)     // v165:「撮ると、きのうが 1枚 ひらく」は 昔の 仕組みの 名残なので 出さない(.unlock は のこす)
            .position(x: size.width / 2, y: size.height - MoonLayout.visibleHeight / 2 - 6)
            .allowsHitTesting(false)
    }

    /// 今日 まだ 0枚で、月が「今日を撮る」のとき(Home が 前面・起動の 動きが おわった)
    private var moonHintEligible: Bool {
        guard screen == .home, !isHomeCovered, launchClock == nil, !isMoonAnimating, irisMode == nil, !usesV5Home, !isDivingToMondo else { return false }
        guard filmUsed == 0, FilmCounter.shared.remaining > 0 else { return false }
        if case .shoot = state.moonPlan(yesterday: yesterdayLight) { return true }
        return false
    }

    /// 合図を 出さない 間(シート・グループ作成・現像画面・トースト)
    private var hintBlocked: Bool {
        showingNewGroup || sheetGroup != nil || showingDevelopSheet || showingAddGroupSheet || showingFriendsHub || chatGroup != nil
            || revealRequest != nil || revealCover || toastCenter.item?.seconds != nil     // 自分で 消える 知らせ だけ 待つ(VoiceOver の ボタンつきは 待たない)
    }

    private func moonMode(for plan: HomeState.MoonPlan) -> HomeMoon.Mode {
        switch plan {
        case .locked(let title, let subtitle):
            // 3枚撮った昼:「今日は おしまい」(うすく。押すと warn)
            if FilmCounter.shared.remaining == 0 && !state.isNight {
                return .dim(title: TodayFilmRules.moonTitle(shots: filmUsed), subtitle: TodayFilmRules.moonSubtitle(shots: filmUsed))
            }
            return .dim(title: title, subtitle: subtitle)
        case .shoot:
            // のこりが 0 なら、うすく(押すと warn +「今日は、ここまで」)
            if FilmCounter.shared.remaining == 0 {
                return .dim(title: TodayFilmRules.moonTitle(shots: filmUsed), subtitle: TodayFilmRules.moonSubtitle(shots: filmUsed))
            }
            // v14:0枚「今日を 撮る」/ 1〜2枚「もう 1枚 撮る ・ のこり Nこま」
            return .tap(title: TodayFilmRules.moonTitle(shots: filmUsed), subtitle: TodayFilmRules.moonSubtitle(shots: filmUsed), tone: .warm)
        case .decide: return .tap(title: "昨日の1枚を選ぶ", subtitle: "タップ", tone: .decide)
        case .open: return .hold
        case .review: return .tap(title: "昨日をもう一度見る", subtitle: "タップ", tone: .cool)
        }
    }

    /// 月がふくらんで、タグの画面になる(760ms・cubic-bezier(0.62, 0, 0.28, 1)・約22倍)。
    /// ふくらみきる直前(約700ms)でタグ画面を出し、白い円は520msで消える。触覚なし。
    private func expandMoon(to target: Screen) {
        guard !isMoonAnimating, screen == .home else { return }
        isMoonAnimating = true
        let token = UUID()
        moonToken = token

        if reduceMotion {
            shootEntranceDelay = nil
            withAnimation(.easeInOut(duration: 0.25)) {
                screen = target
                homeOpacity = 0
                moonOpacity = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { isMoonAnimating = false }
            return
        }

        let fullScale = MoonLayout.fullScale(in: screenSize)
        withAnimation(.easeOut(duration: 0.42)) { homeOpacity = 0 }
        withAnimation(.easeOut(duration: 0.3)) { bottomFadeOpacity = 0 }
        withAnimation(.easeOut(duration: 0.2)) { moonTextOpacity = 0 }
        withAnimation(.timingCurve(0.62, 0, 0.28, 1, duration: 0.76)) { moonScale = fullScale }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            guard moonToken == token else { return }
            shootEntranceDelay = 0.05
            // 画面の切りかえは、アニメーションに乗せない(月を消すアニメーションの進みに、タグ画面の表示を
            // まかせると、進まなかったときに月のグラデだけが残る)。タグ画面は黒い地で、すぐ月の上に出る。
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { screen = target }
            withAnimation(.easeOut(duration: 0.52)) { moonOpacity = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.22) { if moonToken == token { isMoonAnimating = false } }
    }

    /// 長押しが1.2秒に達した:ひらいた記録を残し、オレンジの光が画面をおおって(700ms・約22倍)、
    /// その下から昨日を見る画面が出る。光は約600msで消える。
    private func openYesterday(scope: YesterdayScope) {
        openedWindowKey = DailyWindow.key(for: clock())
        yesterdayScope = openingScope(scope)
        sheetGroup = nil
        guard !isMoonAnimating else { return }
        isMoonAnimating = true

        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.25)) {
                screen = .yesterday
                homeOpacity = 0
                moonOpacity = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { isMoonAnimating = false }
            return
        }

        openLightScale = 0.4
        openLightOpacity = 1
        withAnimation(.timingCurve(0.6, 0, 0.3, 1, duration: 0.7)) { openLightScale = 22 }
        withAnimation(.easeOut(duration: 0.3)) { moonTextOpacity = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                screen = .yesterday
                homeOpacity = 0
                moonOpacity = 0
                bottomFadeOpacity = 0
            }
            withAnimation(.easeOut(duration: 0.6)) { openLightOpacity = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
            openLightScale = 0.01
            isMoonAnimating = false
        }
    }

    /// opened:昨日をもう一度見る(タップ)
    private func viewYesterday(scope: YesterdayScope) {
        yesterdayScope = openingScope(scope)
        sheetGroup = nil
        expandMoon(to: .yesterday)
    }

    private func closeYesterday() {
        holdModel.reset()
        yesterdayLeadID = nil
        shrinkMoonBack()
    }

    /// 「×」で、月が縮んでHomeに戻る(640ms)。入力中のタグは下書きとして残る。
    private func shrinkMoonBack() {
        guard !isMoonAnimating, screen != .home else { return }
        let token = UUID()
        moonToken = token
        if usesV5Home {
            // 撮影後の Home:撮影画面が左へ引っこむ(視差効果を減らす が入っているときは、フェード)
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            // v22 A:0.3秒で おわる(前は spring 0.45)
            withAnimation(HomeReturnMotion.v5(reduceMotion: reduceMotion)) { screen = .home }
            HomeReturnMotion.markStarted()
            return
        }
        isMoonAnimating = true
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)

        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.25)) {
                screen = .home
                homeOpacity = 1
                moonOpacity = 1
                moonScale = 1
                moonTextOpacity = 1
                bottomFadeOpacity = 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { isMoonAnimating = false }
            return
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            moonScale = MoonLayout.fullScale(in: screenSize)
            moonOpacity = 1
            moonTextOpacity = 0
            screen = .home
        }
        // v22 A:ぜんぶ 0.3秒で おわる(前は 月 0.64秒・文字 〜0.8秒)
        let m = HomeReturnMotion.moon
        withAnimation(.timingCurve(0.3, 0, 0.2, 1, duration: m.scale)) { moonScale = 1 }
        withAnimation(.easeOut(duration: m.homeDuration).delay(m.homeDelay)) { homeOpacity = 1 }
        withAnimation(.easeOut(duration: m.bottomDuration).delay(m.bottomDelay)) { bottomFadeOpacity = 1 }
        withAnimation(.easeOut(duration: m.textDuration).delay(m.textDelay)) { moonTextOpacity = 1 }
        HomeReturnMotion.markStarted()
        DispatchQueue.main.asyncAfter(deadline: .now() + m.total + 0.02) { if moonToken == token { isMoonAnimating = false } }
    }

    /// 複数グループをまたぐ画面なので、Private/Shared両DBの変更をまとめて取り込む。
    private func refreshAllGroups() async {
        guard let cloudKitManager = CloudKitManager.current else {
            if syncStatus == .loading { syncStatus = .failed }
            return
        }
        let ok = await cloudKitManager.fetchAllChangesNow()
        // 一度でも取れていれば、そのあとの一時的な失敗では「失敗」にしない。
        if ok { syncStatus = .ok } else if syncStatus != .ok { syncStatus = .failed }
        await cloudKitManager.resendOwnUnlockedPhotosIfNeeded()
    }

    // MARK: - 撮影した1枚の保存

    private func saveExposure(imageData: Data, exposureStart: Date, tags: [String], locationName: String?, extras: ExposureDayStore.Extras? = nil, music: MusicPick? = nil) -> Bool {
        guard let user = currentUser else { return false }
        do {
            try DailyExposureStore.save(
                imageData: imageData,
                captureDate: exposureStart,
                tags: tags,
                locationName: locationName,
                user: user,
                groups: userGroups,
                context: context,
                dayExtras: extras,
                music: music
            )
            return true
        } catch {
            print("[PhotoSave Error] 撮影した1枚の保存に失敗: \(error)")
            return false
        }
    }

    /// 新しい撮影の流れ(CaptureFlow)で撮れた1枚を保存する(onFinish。アバターに届いた瞬間に1回だけ)。
    /// 重い処理(JPEG・縮小・色)は、写真が返った時点からメインの外で始まっている(ShotEncoder)。
    /// 端末への保存(SwiftData)が先。CloudKit への送信は DailyExposureStore の中で裏のキューへ。画面は送信を待たない。
    /// 保存しきれなかったときのために、先にファイルへおいておき(PendingShotStore)、次の起動で再試行する。
    private func saveCapturedShot(photo: UIImage, tags: [String], place: String?, shotIndex: Int) {
        let captureDate = Date()
        let music = MusicDraft.load()   // v22 L-4:撮ったときの 1曲
        LastShotCaption.record(tags: tags, music: music)   // v98:次の 1枚は 空から
        markRevealBaseline()
        let background = BackgroundTaskBox.begin(name: "later.saveShot")
        shotSaveTask = Task { @MainActor in
            defer { background.end() }
            guard let encoded = await ShotEncoder.encoded(for: photo) else {
                print("[PhotoSave Error] 撮った1枚を、保存の形にできませんでした")
                FilmCounter.shared.refundLast(reason: "encodeFailed")   // 保存できなかった:数えない
                lastSaveOK = false
                return false
            }
            CaptureSignpost.mark("encoded")
            if let thumb = encoded.thumbnailData { revealWaitThumb = ("revealWait-\(captureDate.timeIntervalSince1970)", thumb) }   // F-C-04:待つ 幕の ぼかし用
            let meta = PendingShotStore.Meta(id: UUID(), captureDate: captureDate, tags: tags, place: place, music: music, filmVersion: encoded.filmVersion)
            let data = encoded.imageData
            let wrote = await Task.detached(priority: .userInitiated) { PendingShotStore.write(imageData: data, meta: meta) }.value
            let extras = ExposureDayStore.Extras(colorHex: encoded.colorHex, thumbnailData: encoded.thumbnailData, toneHexes: encoded.toneHexes, filmVersion: encoded.filmVersion)
            let ok = saveExposure(imageData: data, exposureStart: captureDate, tags: tags, locationName: place, extras: extras, music: music)
            CaptureSignpost.mark("saved", ok ? "ok" : "failed")   // ③ 写真が返る → 保存
            lastSaveOK = ok
            if ok, wrote {
                let id = meta.id
                Task.detached(priority: .utility) { PendingShotStore.remove(id) }
            }
            if !ok, !wrote {
                // 保存も、あとで保存する ための 書き置きも できなかった:数えない
                FilmCounter.shared.refundLast(reason: "saveFailed")
                presentToast("写真を、保存できませんでした", kind: .error)
            } else if !ok {
                presentToast("写真は、あとで保存します")   // ユーザーは止めない(次の起動で再試行)
            }
            return ok
        }
    }

    /// v20:録った動画を保存する(ポスター = 最初のコマ・加工ずみ JPEG を image に、本体は端末のファイル → CloudKit の video)
    private func saveCapturedVideo(_ video: RecordedVideo, tags: [String], place: String?) {
        let captureDate = Date()
        let music = MusicDraft.load()   // v22 L-4
        LastShotCaption.record(tags: tags, music: music)
        markRevealBaseline()
        Task { @MainActor in
            // もとの ふつう映像を置く(RETRO-8 は裏で書き出す。終わったら入れかわって、もとは消える)
            guard let name = try? LaterVideoStore.adopt(video.url, prefix: LaterVideoStore.rawPrefix) else {
                FilmCounter.shared.refundLast(reason: "videoSaveFailed")   // 保存できなかった:数えない
                lastSaveOK = false
                presentToast("動画を、保存できませんでした", kind: .error)
                FilmLanding.shared.pending = nil
                return
            }
            let poster = video.poster
            let made = await Task.detached(priority: .userInitiated) { ShotEncoder.dayExtras(from: poster) }.value
            let extras = ExposureDayStore.Extras(colorHex: made.colorHex, thumbnailData: made.thumbnailData, toneHexes: made.toneHexes)
            if let thumb = made.thumbnailData { revealWaitThumb = ("revealWait-\(captureDate.timeIntervalSince1970)", thumb) }   // F-C-04
            guard let user = currentUser else { return }
            do {
                try DailyExposureStore.save(
                    imageData: poster,
                    captureDate: captureDate,
                    tags: tags,
                    locationName: place,
                    user: user,
                    groups: userGroups,
                    context: context,
                    dayExtras: extras,
                    video: (name, video.duration),
                    music: music
                )
                lastSaveOK = true
                RetroExportQueue.context = context
                RetroExportQueue.enqueue(.init(rawName: name, captureDate: captureDate, velocities: video.velocities))
            } catch {
                LaterVideoStore.deleteLocal(name)
                FilmLanding.shared.pending = nil
                FilmCounter.shared.refundLast(reason: "videoSaveFailed")   // 保存できなかった:数えない
                lastSaveOK = false
                presentToast("動画を、保存できませんでした", kind: .error)
            }
        }
    }

    /// v18.2:撮ったチェキを引きついで、毎回ホームへもどる(確認の画面・文字は出さない)。
    /// 今日の film まで自動でスクロールし、物干しの空きこまへ とばす(ShotFlightOverlay)
    private func landShot(_ handOff: ShotHandOff) {
        // 【D】この 1枚の 保存で、前日の 次の 1枚が ひらく はずなら、保存の 成功を 待って 現像の画面へ
        let baseline = revealBaseline ?? currentRevealBaseline()
        revealBaseline = nil   // 1枚ごとに 使いきる(前の 1枚の 値を 使いまわさない)
        if revealRequest == nil, pendingHandOff == nil, baseline.opened < baseline.total {
            pendingHandOff = handOff
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { revealCover = true }
            withAnimation(.easeOut(duration: 0.2)) {
                screen = .home
                moonScale = 1
                moonOpacity = 1
                moonTextOpacity = 1
                homeOpacity = 1
                bottomFadeOpacity = 1
            }
            now = clock()
            Task { @MainActor in await waitForReveal(baseline: baseline) }
            return
        }
        startLanding(handOff)
    }

    /// 保存の 成功を 待つ(最大3秒・止まらない)。ひらいたら 現像の画面、だめなら そのまま ホームへ
    private func waitForReveal(baseline: (opened: Int, total: Int)) async {
        if SocialBackend.isAPI { await waitForServerReveal(); return }      // ひらく 写真は サーバーが 選んだ 1枚だけ
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if lastSaveOK == false { break }
            let opened = OwnReveal.openedYesterdayCount(now: clock())
            if opened > baseline.opened, let request = revealTarget(ordinal: opened, playsReveal: true) {
                withAnimation(.easeOut(duration: 0.25)) { revealRequest = request }
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        // 保存に 失敗・時間切れ:現像の画面は 出さずに ホームへ(今までどおり)
        withAnimation(.easeOut(duration: 0.25)) { revealCover = false }
        if let handOff = pendingHandOff {
            pendingHandOff = nil
            startLanding(handOff)
        }
    }

    // MARK: 友だち写真(lattag-server・DEBUG の API モードだけ)

    /// 撮った 直後:保存した 1枚が サーバーに 届くのを 最大8秒 待つ(待って いる 間は 撮った チェキの ぼかし)。届いたら サーバーが 選んだ 1枚を ひらく。
    /// F-C-04:電波が ない 時は 待たずに「電波がもどったらひらきます」。電波なし ・ 失敗 ・ 画像が とれない 時は あとで ひらく
    /// (今日の フィルムの バーに「1枚、ひらく準備中」)。画像は 5秒で 打ち切る。幕の 出入りは VoiceOver に 知らせる
    private func waitForServerReveal() async {
        withAnimation(.easeOut(duration: 0.2)) { serverRevealWaiting = true }
        AccessibilityNotification.Announcement("撮った1枚を届けています").post()
        var result: LattagReveal.OpenResult = .offline
        var online = true
        var saveUnknown = false
        let start = Date()
        loop: while true {
            online = LattagShotSync.isOnline
            let onServer = LattagShotSync.latestClientID.map { LattagShotSync.isOnServer($0) } ?? false
            switch RevealPrepRules.waitStep(online: online, saveOK: lastSaveOK, onServer: onServer, elapsed: Date().timeIntervalSince(start)) {
            case .saveFailed: result = .nothing; break loop
            case .saveUnknown: result = .nothing; saveUnknown = true; break loop       // 保存の 結果が まだ:「準備中」に しない(あとで 見る だけ)
            case .offlineNow, .timedOut: result = .offline; break loop
            case .open: result = await LattagReveal.open(); break loop
            case .wait: try? await Task.sleep(for: .milliseconds(250))
            }
        }
        if saveUnknown { serverRevealPending = true }
        var announce: String?
        switch result {
        case .opened(let o):
            if let request = await serverRevealRequest(o) {
                LattagRevealStatus.shared.clear()
                withAnimation(.easeOut(duration: 0.2)) { serverRevealWaiting = false }
                withAnimation(.easeOut(duration: 0.25)) { revealRequest = request }
                return
            }
            // ひらいたが 画像が とれない:この 1枚を のこして、あとで 画像だけ とりなおす(回数に 上限)
            online = LattagShotSync.isOnline
            serverRevealOwed = OwedRevealV14(opened: o, tries: online ? 1 : 0, openedAt: Date())
            markRevealPreparing(offline: !online)
            serverRevealPending = true
            announce = LattagRevealStatus.shared.line
        case .offline:
            // 8.4:トーストに しない。今日の フィルムの バーと 読み上げだけ
            online = online && LattagShotSync.isOnline
            markRevealPreparing(offline: !online)
            serverRevealPending = true                       // 届いたら(または 電波が もどったら)あとから ひらく
            announce = LattagRevealStatus.shared.line
        case .failed:
            serverRevealFailedTries = 1
            markRevealPreparing(offline: false)
            serverRevealPending = true
            announce = LattagRevealStatus.shared.line
        case .nothing, .tooEarly: break
        }
        withAnimation(.easeOut(duration: 0.2)) { serverRevealWaiting = false }
        withAnimation(.easeOut(duration: 0.25)) { revealCover = false }
        revealWaitThumb = nil
        AccessibilityNotification.Announcement(announce ?? "ホームにもどりました").post()
        if let handOff = pendingHandOff { pendingHandOff = nil; startLanding(handOff) }
    }

    /// サーバーが 選んだ 1枚 → ひらく 画面の 入力。端末に 写真が あれば それを(なければ サーバーの 画像)
    private func serverRevealRequest(_ o: LattagReveal.Opened) async -> RevealRequest? {
        let local = o.captureMs.flatMap { ms in yesterdayOwnPhotos(at: clock()).first { abs($0.captureDate.timeIntervalSince1970 - ms / 1000) < 1.5 } }
        var image: UIImage? = local.flatMap { UIImage(data: $0.imageData) }
        if image == nil, let u = o.imageURL { image = await LattagReveal.fetchImage(u) }      // F-C-04:5秒で 打ち切る
        guard image != nil else { return nil }
        let date = local?.captureDate ?? o.takenAt ?? Date()
        let ordinal = max(1, LattagOpenState.today(clock()).count)
        let total = OwnReveal.distinct(yesterdayOwnPhotos(at: clock()).map(\.captureDate)).count
        let f = DateFormatter(); f.dateFormat = "HH:mm"; f.timeZone = TimeZone(identifier: "Asia/Tokyo")
        return RevealRequest(captureDate: date, image: image, tiny: local?.mosaicTiny ?? local.map { MosaicRenderer.makeTiny(from: $0.imageData) } ?? nil,
                             key: "reveal-\(o.serverID)", ordinal: ordinal, playsReveal: true, count: max(ordinal, total),
                             tag: local?.tags.first ?? o.tags.first, time: f.string(from: date), place: local?.locationName ?? o.place, serverID: o.serverID)
    }

    /// Today か Home の 画面に いる 時だけ(DM・プロフィール・設定 などの シート / 別タブ / 撮影中 では 出さない)
    private var canPresentServerReveal: Bool {
        UIApplication.shared.applicationState == .active && selectedMainTabIndex == Self.homeTabIndex && screen == .home && !isHomeCovered && !hintBlocked
            && shotFlight == nil && pendingHandOff == nil && launchClock == nil && !TopPresentation.hasPresentedModal
    }

    /// あとから ひらく:出せる 画面に なる まで 待つ(出せない 間は 1秒ごとに 見るだけ)。ひらけない(サーバーが 「なし」)なら やめる
    private func serverRevealLoop() async {
        guard SocialBackend.isAPI, serverRevealPending else { return }
        while !Task.isCancelled, serverRevealPending {
            guard canPresentServerReveal else {
                #if DEBUG
                print("[ServerReveal] まだ 出さない:scene=\(UIApplication.shared.applicationState == .active) tab=\(selectedMainTabIndex == Self.homeTabIndex) home=\(screen == .home) covered=\(isHomeCovered) hint=\(hintBlocked) flight=\(shotFlight != nil) handoff=\(pendingHandOff != nil) launch=\(launchClock != nil) modal=\(TopPresentation.hasPresentedModal)")
                #endif
                try? await Task.sleep(for: .seconds(1)); continue
            }
            // F-C-04:ひらいたのに 画像が とれなかった 1枚が あれば、open() を くり返さず 画像だけ とりなおす。
            // 署名つきの URL は 10分で 切れるので 毎回 新しい URL を もらう。電波が ある 時に 6回 だめ ・ 日を またいだら あきらめる
            // (写真は サーバーでは ひらいて いて、きのうの 画面に 出る)
            if var owed = serverRevealOwed {
                if RevealPrepRules.dropsOwed(tries: owed.tries, openedAt: owed.openedAt, now: Date()) { stopServerReveal(); return }
                guard LattagShotSync.isOnline else { markRevealPreparing(offline: true); try? await Task.sleep(for: .seconds(5)); continue }
                if let fresh = await LattagReveal.freshImageURL(serverID: owed.opened.serverID, takenAt: owed.opened.takenAt) { owed.opened.imageURL = fresh }
                if let request = await serverRevealRequest(owed.opened) {
                    serverRevealOwed = nil
                    LattagRevealStatus.shared.clear()
                    withAnimation(.easeOut(duration: 0.25)) { revealCover = true; revealRequest = request }
                    serverRevealPending = false
                    return
                }
                owed.tries += 1
                serverRevealOwed = owed
                markRevealPreparing(offline: false)
                try? await Task.sleep(for: .seconds(RevealPrepRules.owedRetryDelay(afterTries: owed.tries))); continue
            }
            if !serverRevealForce, LattagReveal.owedHint(now: clock()) <= 0 { stopServerReveal(); return }
            let opened = await LattagReveal.open()
            #if DEBUG
            print("[ServerReveal] open() の 結果:\(opened)")
            #endif
            switch opened {
            case .opened(let o):
                serverRevealForce = false
                serverRevealFailedTries = 0
                guard let request = await serverRevealRequest(o) else {
                    // F-C-04:画像が とれない。だまって 捨てずに、あとで 画像だけ とりなおす(回数に 上限)
                    let online = LattagShotSync.isOnline
                    serverRevealOwed = OwedRevealV14(opened: o, tries: online ? 1 : 0, openedAt: Date())
                    markRevealPreparing(offline: !online)
                    try? await Task.sleep(for: .seconds(RevealPrepRules.owedRetryDelay(afterTries: 1))); continue
                }
                LattagRevealStatus.shared.clear()
                withAnimation(.easeOut(duration: 0.25)) { revealCover = true; revealRequest = request }
                serverRevealPending = false          // 出した。おわったら(finishReveal)また 見る
                return
            case .offline:
                if LattagRevealStatus.shared.preparing > 0 { markRevealPreparing(offline: !LattagShotSync.isOnline) }
                try? await Task.sleep(for: .seconds(5))
            case .failed where LattagRevealStatus.shared.preparing > 0 && serverRevealFailedTries < RevealPrepRules.failedMaxTries:
                // F-C-04:撮った 1枚の 分は 少し 間を あけて もう一度(3回まで。だめなら バーを 消して、つぎの 起動に まかせる)
                serverRevealFailedTries += 1
                markRevealPreparing(offline: false)
                try? await Task.sleep(for: .seconds(RevealPrepRules.failedRetryDelay(afterTries: serverRevealFailedTries)))
            case .nothing, .tooEarly, .failed:
                stopServerReveal(); return
            }
        }
    }

    /// F-C-04:「N枚、ひらく準備中」を 本当の 枚数で 出す(まだ ひらける はずの 枚数 + 画像が まだの 1枚)
    private func markRevealPreparing(offline: Bool) {
        LattagRevealStatus.shared.mark(count: RevealPrepRules.preparingCount(owedHint: LattagReveal.owedHint(now: clock()), hasOwedImage: serverRevealOwed != nil), offline: offline)
    }

    /// F-C-04:あとから ひらくのを やめる(バーの「ひらく準備中」も 消す)。つぎは 起動 ・ 前に 出た 時に また 見る
    private func stopServerReveal() {
        serverRevealOwed = nil
        serverRevealFailedTries = 0
        LattagRevealStatus.shared.clear()
        serverRevealForce = false
        serverRevealPending = false
    }

    /// 前日の N枚目(撮った順)
    private func revealTarget(ordinal: Int, playsReveal: Bool) -> RevealRequest? {
        let photos = yesterdayOwnPhotos(at: clock()).sorted { $0.captureDate < $1.captureDate }
        let dates = OwnReveal.distinct(photos.map(\.captureDate))
        guard ordinal >= 1, ordinal <= dates.count else { return nil }
        let target = dates[ordinal - 1]
        guard let photo = photos.first(where: { abs($0.captureDate.timeIntervalSince(target)) < 1 }) else { return nil }
        return RevealRequest(captureDate: photo.captureDate, image: UIImage(data: photo.imageData), tiny: photo.mosaicTiny ?? MosaicRenderer.makeTiny(from: photo.imageData),
                             key: "reveal-\(Int(target.timeIntervalSinceReferenceDate))", ordinal: ordinal, playsReveal: playsReveal,
                             count: dates.count, tag: photo.tags.first, time: { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: photo.captureDate) }(), place: photo.locationName)
    }

    /// 月の「昨日の1枚を選ぶ」:ひらいていて まだ 決めていない 1枚の、投稿の 選択から
    private func openRevealChoice() {
        guard revealRequest == nil else { return }
        let dates = OwnReveal.distinct(yesterdayOwnPhotos(at: clock()).map(\.captureDate))
        guard let target = openedUndeclined(at: clock()).filter({ !$0.isPosted }).min(by: { $0.captureDate < $1.captureDate }),
              let index = dates.firstIndex(where: { abs($0.timeIntervalSince(target.captureDate)) < 1 }),
              let request = revealTarget(ordinal: index + 1, playsReveal: false) else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            revealCover = true
            revealRequest = request
        }
    }

    /// 現像の画面を 閉じる(1回だけ)。選んだ 1枚の 写し(グループごと)だけを 投稿する / しない
    private func showPostedBand(_ request: RevealRequest) {
        LTHaptics.play(.success)
        withAnimation(.easeOut(duration: 0.25)) { postedBand = request }
        let id = request.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if postedBand?.id == id { withAnimation(.easeIn(duration: 0.25)) { postedBand = nil } }
        }
    }

    private func finishReveal(_ request: RevealRequest, outcome: YesterdayRevealView.Outcome) {
        guard revealRequest?.id == request.id else { return }
        let copies = yesterdayOwnPhotos(at: clock()).filter { abs($0.captureDate.timeIntervalSince(request.captureDate)) < 1 && !$0.isPosted }
        switch outcome {
        case .posted:
            if let currentUser, !copies.isEmpty { YesterdayPostStore.post(copies, user: currentUser, context: context) }
            else if let sid = request.serverID { LattagReveal.sync(.post, serverID: sid) }     // 端末に 写真が ない(サーバーだけ)
            // v143:のせたら すぐ Home。下に 小さい ガラスの 帯「✓ のせた ｜ ストーリーにも ›」を 6秒 出す(ストーリーは サブ)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showPostedBand(request) }
        case .deleted:
            let all = yesterdayOwnPhotos(at: clock()).filter { abs($0.captureDate.timeIntervalSince(request.captureDate)) < 1 }
            if all.isEmpty, let sid = request.serverID { LattagReveal.sync(.delete, serverID: sid) } else { YesterdayPostStore.deleteOwn(all, context: context) }
        case .skipped:
            if copies.isEmpty, let sid = request.serverID { LattagReveal.sync(.privateShot, serverID: sid) } else { YesterdayPostStore.skip(copies, context: context) }
        case .later:
            break   // まだ 決めていない(月に「昨日の1枚を選ぶ」)
        }
        withAnimation(.easeOut(duration: 0.3)) {
            revealRequest = nil
            revealCover = false
        }
        if SocialBackend.isAPI, outcome != .later { serverRevealPending = true }     // まだ ひらける 枚数が のこって いれば つづけて
        now = clock()
        if let handOff = pendingHandOff {
            pendingHandOff = nil
            startLanding(handOff)   // ホームに もどった 瞬間:soft → チェキが カードへ
        } else {
            Haptics.play(.soft)
        }
    }

    private func startLanding(_ handOff: ShotHandOff) {
        let landing = FilmLanding.shared
        landing.pending = (handOff.index, handOff.isVideo, handOff.duration)
        landing.scrollToken &+= 1
        shotFlight = (handOff, Date())
        withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.3)) {
            screen = .home
            moonScale = 1
            moonOpacity = 1
            moonTextOpacity = 1
            homeOpacity = 1
            bottomFadeOpacity = 1
        }
        now = clock()
        Haptics.play(.soft)
        // 1.08 秒:チェキが送られる(ジーッ)
        DispatchQueue.main.asyncAfter(deadline: .now() + ShotTiming.flyStart - ShotTiming.handOff) {
            ejectRamp.start()
            ejectRamp.update(0.4)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { ejectRamp.stop() }
        }
    }

    /// 保存を 始める 前の「前日の ひらいた数 / 前日の 枚数」を 覚える(この 1枚で 次の 1枚が ひらくか)
    private func markRevealBaseline() {
        revealBaseline = currentRevealBaseline()
        lastSaveOK = nil
    }

    private func currentRevealBaseline() -> (opened: Int, total: Int) {
        let date = clock()
        let total = OwnReveal.distinct(yesterdayOwnPhotos(at: date).map(\.captureDate)).count
        return (OwnReveal.openedYesterdayCount(now: date), total)
    }

    /// テープでとまった(トン)。3こめなら、3枚が順にゆれて success
    private func shotLanded(_ handOff: ShotHandOff) {
        Haptics.play(.land)
        let landing = FilmLanding.shared
        landing.landedIndex = handOff.index
        landing.landedToken &+= 1
        shotFlight = nil
        if handOff.index >= FilmRoll.shotsPerDay - 1 {
            for i in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + Double(i) * 0.22) {
                    landing.landedIndex = i
                    landing.landedToken &+= 1
                    Haptics.play(.tick, gap: 0)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) { Haptics.play(.success) }
        }
    }

    /// 前回、保存しきれなかった1枚を保存する(期限切れ・すでに保存ずみのものは捨てる)
    private func retryPendingShots() async {
        guard currentUser != nil else { return }
        let items = await Task.detached(priority: .utility) { PendingShotStore.loadAll() }.value
        for item in items {
            let date = item.meta.captureDate
            if DailyExposureRules.isExpired(capturedAt: date) || myCaptureDates.contains(date) {
                PendingShotStore.remove(item.meta.id)
                continue
            }
            let data = item.imageData
            let extras = await Task.detached(priority: .utility) { ShotEncoder.dayExtras(from: data) }.value
            let ok = saveExposure(imageData: data, exposureStart: date, tags: item.meta.tags, locationName: item.meta.place,
                                  extras: ExposureDayStore.Extras(colorHex: extras.colorHex, thumbnailData: extras.thumbnailData, toneHexes: extras.toneHexes, filmVersion: item.meta.filmVersion),
                                  music: item.meta.music)
            if ok { PendingShotStore.remove(item.meta.id) }
        }
    }

    /// 「預けました」を見せ終えた。黒い幕を残したまま撮影画面を外してHomeに戻し(状態は ready)、
    /// 幕をゆっくり(0.6秒)フェードさせる。Homeにもどった瞬間に、ごく軽く1回。
    private func finishExposure(allowsDecision: Bool = true) {
        if allowsDecision, isDeciding(homeState(at: clock())) {
            finishExposureIntoDecision()
            return
        }
        // その日の最初の1枚:月の中心から光が広がり、光の下で2画面に切りかわる(2枚目以降は光なし)
        if filmUsed == 1, !reduceMotion {
            playFirstShotLight()
            return
        }
        shotEvent = ShotEvent()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isShowingExposureVeil = true
            screen = .home
            moonScale = 1
            moonOpacity = 1
            moonTextOpacity = 1
            homeOpacity = 1
            bottomFadeOpacity = 1
            now = clock()
        }
        Haptics.play(.soft)  // v17:もどる
        withAnimation(.easeOut(duration: 0.6).delay(0.05)) {
            isShowingExposureVeil = false
        }
    }

    /// 最初の1枚の瞬間:光が0.76秒で広がる → 光が着いた瞬間に軽く1回・下で2画面に切りかえ、
    /// 2画面が0.6秒でフェードイン・光が0.6秒でフェードアウト。「消灯まで」の時刻は同じ関数(DailyWindow)のまま。
    private func playFirstShotLight() {
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) {
            v5Opacity = 0
            firstLightProgress = 0
            firstLightOpacity = 1
        }
        withAnimation(.easeIn(duration: 0.76)) { firstLightProgress = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.76) {
            Haptics.play(.oldSoft)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                screen = .home
                moonScale = 1
                moonOpacity = 1
                moonTextOpacity = 1
                homeOpacity = 1
                bottomFadeOpacity = 1
                now = clock()
            }
            shotEvent = ShotEvent()
            withAnimation(.easeOut(duration: 0.6)) {
                v5Opacity = 1
                firstLightOpacity = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { firstLightProgress = 0 }
            }
        }
    }

    // MARK: - グループが終わった

    /// 終わったグループを、1つずつ「このグループは、終わりました。」で知らせる(見逃してもよい)
    private func showNextEndedGroup() {
        guard endedGroup == nil, leaveSnapshot == nil, let next = EndedGroupsStore.popFirst() else { return }
        if sheetGroup?.id == next.groupID { sheetGroup = nil }
        if settingsGroup?.id == next.groupID { settingsGroup = nil }
        withAnimation(.easeOut(duration: 0.3)) { endedGroup = next }
    }

    // MARK: - 昨日の1枚を、投稿するか選ぶ

    private func isDeciding(_ state: HomeState) -> Bool {
        if case .deciding = state { return true }
        return false
    }

    /// 「預けました」のあと、そのまま解禁へ(昨日の自分の1枚がある日だけ)
    private func finishExposureIntoDecision() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isShowingExposureVeil = true
            now = clock()
            homeOpacity = 0
            moonOpacity = 0
            bottomFadeOpacity = 0
        }
        openDecision(playsUnlock: unlockPlayedWindowKey != DailyWindow.key(for: clock()))
        withAnimation(.easeOut(duration: 0.6).delay(0.05)) {
            isShowingExposureVeil = false
        }
    }

    /// 選ぶ画面を開く。解禁は、その窓で一度だけ見せる
    private func openDecision(playsUnlock: Bool) {
        let key = DailyWindow.key(for: clock())
        decidePlaysUnlock = playsUnlock && unlockPlayedWindowKey != key
        unlockPlayedWindowKey = key
        isFinishingDecision = false
        sheetGroup = nil
        let photos = yesterdayOwnPhotos(at: clock())
        guard let first = photos.first else {
            closeDecision(toast: nil)
            return
        }
        decideSnapshot = DecideSnapshot(
            image: UIImage(data: first.imageData),
            capturedAt: first.captureDate,
            groups: shareGroups(of: photos),
            showsMondo: MondoService.isPublic,
            totalCount: photos.count,
            tag: first.tags.first
        )
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            screen = .decide
            homeOpacity = 0
            moonOpacity = 0
            bottomFadeOpacity = 0
        }
    }

    @ViewBuilder
    private var decideView: some View {
        if let snapshot = decideSnapshot {
            UnlockPostView(
                image: snapshot.image,
                capturedAt: snapshot.capturedAt,
                groups: snapshot.groups,
                showsMondo: snapshot.showsMondo,
                totalCount: snapshot.totalCount,
                tag: snapshot.tag,
                playsUnlock: decidePlaysUnlock,
                haptics: haptics,
                onDecide: decide,
                onFinished: { outcome in
                    let summary = ProfileShot.shareSummary(groups: snapshot.groups, isOnMondo: snapshot.showsMondo)
                    let text = outcome == .posted
                        ? (summary.isEmpty ? "投稿しました" : "投稿しました\n" + summary)
                        : "消しました\n昨日の1枚"
                    closeDecision(toast: text)
                }
            )
        } else {
            Color.black.ignoresSafeArea()
        }
    }

    /// その1枚が届くグループ(MEを除く)
    private func shareGroups(of photos: [LaterPhoto]) -> [ProfileShareGroup] {
        var seen = Set<UUID>()
        return photos.compactMap { photo in
            guard let id = photo.groupID, seen.insert(id).inserted,
                  let group = userGroups.first(where: { $0.id == id }), !group.isPersonalSpace else { return nil }
            return ProfileShareGroup(name: group.name, otherMemberCount: group.members.filter { $0.id != currentUser?.id }.count)
        }
    }

    private func decide(_ outcome: UnlockPostView.Outcome) {
        isFinishingDecision = true
        // 押した瞬間の写真で処理する(9:00 をまたいで、すでに消えている場合は何もしない)
        let photos = yesterdayOwnPhotos(at: clock()).filter { !$0.isPosted }
        guard !photos.isEmpty else { return }
        switch outcome {
        case .posted:
            if let currentUser { YesterdayPostStore.post(photos, user: currentUser, context: context) }
        case .skipped:
            YesterdayPostStore.skip(photos, context: context)
        }
    }

    /// Homeへもどる(ready)。選んだときだけ、小さなお知らせ+ごく軽く1回(昨日がひらける)
    private func closeDecision(toast: String?) {
        withAnimation(.easeOut(duration: 0.4)) {
            screen = .home
            homeOpacity = 1
            moonOpacity = 1
            moonScale = 1
            moonTextOpacity = 1
            bottomFadeOpacity = 1
            now = clock()
        }
        isFinishingDecision = false
        decideSnapshot = nil
        if let toast {
            Haptics.play(.tick)  // v17:ごく軽く1回
            presentToast(toast)
        }
    }

    // MARK: - Mondo(光の球から入る)

    // MARK: - 撮影画面をひらく(VoiceOver)

    /// 撮影画面を下へ120pt以上・左へ110pt以上払ったら閉じる。下のシャッターまわり(長押し1.5秒)では始めない
    private var closeShootSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard screen == .shoot else { return }
                let reservedBottom: CGFloat = 260
                guard value.startLocation.y < max(0, rootSize.height - reservedBottom) else { return }
                let isLeft = value.translation.width < -CameraOpenRule.swipeLeftToClose
                    && abs(value.translation.height) < abs(value.translation.width)
                let isDown = value.translation.height > CameraOpenRule.swipeDownToClose
                    && abs(value.translation.width) < abs(value.translation.height)
                guard isLeft || isDown else { return }
                shrinkMoonBack()
            }
    }

    private func dismissTabsCoach() {
        UserDefaults.standard.set(true, forKey: "coach.tabs.v1")
        v5Signals.isShowingCoach = false
    }

    /// はじめての説明・使い方カードが出ていれば閉じる(そのまま撮影画面へ)
    private func dismissIntroCards() {
        if v5Signals.isShowingGuide {
            UserDefaults.standard.set(true, forKey: FirstGuide.seenKey)
            v5Signals.isShowingGuide = false
        }
        if v5Signals.isShowingCoach { dismissTabsCoach() }
    }

    /// 撮影画面をひらく要求を受けない状態:撮影画面・別の画面・シート・全画面カバー・ビューア・詳細・入力中など
    private func deniedDecision(for state: HomeState) -> CameraOpenRule.Decision {
        state.isNight ? .deniedNight : .deniedShotsUsed
    }

    /// 撮れないとき:エラーの触覚+中央のカードを1.6秒。VoiceOver には読み上げる
    private func showCameraDenied(_ decision: CameraOpenRule.Decision, feedback: Bool) {
        guard let copy = CameraOpenRule.deniedCopy(decision) else { return }
        if feedback {
            Haptics.play(.oldError)   // F-Z-08:前の システムの error の まま。入口だけ Haptics.play
        }
        cameraDeniedGeneration += 1
        let generation = cameraDeniedGeneration
        withAnimation(.easeOut(duration: 0.2)) { cameraDenied = copy }
        if UIAccessibility.isVoiceOverRunning, let spoken = CameraOpenRule.deniedSpoken(decision) {
            UIAccessibility.post(notification: .announcement, argument: spoken)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + CameraOpenRule.deniedCardSeconds) {
            guard generation == cameraDeniedGeneration else { return }
            withAnimation(.easeOut(duration: 0.25)) { cameraDenied = nil }
        }
    }

    /// VoiceOver の「撮影画面をひらく」。撮れるときはひらき、撮れないときは理由を読む(連打の間隔は見ない)
    private func openCameraFromAccessibility() {
        guard screen == .home, !isHomeCovered, !isMoonAnimating, launchClock == nil else { return }
        let state = homeState(at: clock())
        guard CameraOpenRule.canOpen(canShoot: state.canShoot, shotsToday: filmUsed) else {
            showCameraDenied(deniedDecision(for: state), feedback: false)
            return
        }
        dismissIntroCards()
        if usesV5Home { openShootV5() } else { expandMoon(to: .shoot) }
    }

    /// ことわりのカードの層
    private var cameraDeniedOverlay: some View {
        ZStack {
            if let denied = cameraDenied {
                CameraDeniedCard(title: denied.title, detail: denied.detail)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }

    /// 画面の土台(ことわりのカード)
    private var entryLayer: some View {
        lifecycleLayer
            .background(Color.black.ignoresSafeArea())
            .overlay { cameraDeniedOverlay }
    }

    /// 撮影後の Home(v5)から撮影画面へ。
    /// 触覚「トトン」・撮影画面は scale 1.06 → 1・フェードイン(0.55秒)。
    /// Reduce Motion のときは、0.2秒のフェード。
    private func openShootV5() {
        guard !isMoonAnimating, screen == .home else { return }
        haptics.playPattern(HomeHapticPattern.openShoot)
        shootEntranceDelay = nil
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.55)) { screen = .shoot }
    }

    /// 撮影後の Home(v5)に入ったら、昨日をひらいたことにする(月の長押しは、もうない)
    private func openYesterdayForGroupHome() {
        guard case .ready = homeState(at: clock()) else { return }
        openedWindowKey = DailyWindow.key(for: clock())
    }

    private func tapOrb() {
        guard screen == .home, !isMoonAnimating, launchClock == nil else { return }
        switch homeState(at: clock()).mondoGate {
        case .enter:
            diveIntoMondo()
        case .locked(let title, let message):
            Haptics.play(.double)  // v17:まだできないこと
            presentToast(title + "\n" + message, actionLabel: "撮る") {
                CaptureRequestStore.shared.pendingRequestID = UUID()
            }
        }
    }

    /// 光の球に吸い込まれる(合計 約0.9秒)。球は720msで5.5倍にふくらんで消え、ほかは320msで消える。
    /// 560msの時点で、次の画面(ようこそ or Mondo トップ)が下から静かに出る。途中のタップは無視する。
    private func diveIntoMondo() {
        isMoonAnimating = true
        Haptics.play(.click)  // v17:Mondo へ
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.3)) {
                screen = .mondo
                homeOpacity = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { isMoonAnimating = false }
            return
        }
        isDivingToMondo = true
        withAnimation(.easeOut(duration: 0.3)) { bottomFadeOpacity = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.56) {
            screen = .mondo
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            homeOpacity = 0
            isMoonAnimating = false
        }
    }

    /// 戻る(‹):Mondo をフェードアウト → Home が 500ms で 0 → 1。ダイブで消した要素は元にもどす。
    private func closeMondo() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { isDivingToMondo = false }
        mondoInitialTag = nil
        withAnimation(.easeOut(duration: 0.3)) { screen = .home }
        withAnimation(.easeOut(duration: 0.5)) {
            homeOpacity = 1
            bottomFadeOpacity = 1
        }
    }

    // MARK: - 下へつづく層(HomeLayerModel / HomeLayerViews)

    /// 層の中身。今日のホームを描くときだけ、1回だけ組み立てる
    private func layerData(sharedGroups: [LaterGroup]) -> HomeLayerData {
        let state = self.state
        return HomeLayerBuilder.make(
            state: state,
            now: now,
            shotsToday: filmUsed,
            me: currentUser,
            myRecordName: CloudKitManager.current?.currentUserRecordName ?? currentUser?.cloudKitUserRecordName,
            groups: sharedGroups,
            exposureDays: exposureDays,
            blocked: Set(blockedUsers.map(\.blockedCloudKitUserRecordName)),
            words: WorldWordsStore.words(now: now),
            picks: AnnouncedPickStore.shared.picks
        )
    }

    // MARK: - v17 の区画

    private func v17Data(sharedGroups: [LaterGroup]) -> HomeV17Data {
        let current = clock()
        let layer = layerData(sharedGroups: sharedGroups)
        let words = WorldWordsStore.entries(now: current)
        let window = DailyWindow.latest(for: current)
        var durations: [Date: Double] = [:]
        for photo in currentUser?.photos ?? [] where photo.isVideo && photo.captureDate >= window.open && photo.captureDate < window.close {
            durations[photo.captureDate] = photo.durationSeconds
        }
        return HomeV17Data(
            shots: todayShots.map(\.takenAt),
            videoDurations: durations,
            words: words.words,
            countries: words.countries,
            friends: HomeV17Rules.friends(
                group: layer.friends,
                bump: bumpFriends,
                counts: HomeV17Rules.shotCounts(groups: sharedGroups, now: current),
                myID: CloudKitManager.current?.currentUserRecordName
            )
        )
    }

    private func v17Actions(sharedGroups: [LaterGroup]) -> HomeV17Actions {
        let layer = layerActions(sharedGroups: sharedGroups)
        return HomeV17Actions(
            toast: { presentToast($0) },
            shoot: {
                // 月と同じく、タグ画面(撮影の流れ)へ
                guard screen == .home, !isMoonAnimating, homeState(at: clock()).canShoot else { return }
                if refuseIfFilmEmpty() { return }
                expandMoon(to: .shoot)
            },
            openMondo: {
                // v47:Mondo の タブを 強制して、昨日のホームへ(前回 Groups を 見ていても Mondo が ひらく)
                UserDefaults.standard.set("mondo", forKey: "homeV5LastTab")
                switchHome(to: .yesterday)
            },
            openFriends: { gateIntro(.friends) { showingFriendsHub = true } },
            openWord: { openMondoWord($0) }
        )
    }

    /// QR などで つながった人を読みなおす
    private func refreshBumpFriends() async {
        let list = await FriendCloud.connections()
        bumpFriends = list
    }

    private func layerActions(sharedGroups: [LaterGroup]) -> HomeLayerActions {
        HomeLayerActions(
            toast: { presentToast($0) },
            toastError: { presentToast($0, kind: .error) },
            openYesterdayPhoto: { groupID, itemID in openYesterdayFromLayer(groupID: groupID, itemID: itemID) },
            openWord: { openMondoWord($0) },
            shoot: {
                // フィルムの「+ きょう撮る」:撮影の流れをひらく
                CaptureRequestStore.shared.pendingRequestID = UUID()
            },
            openFriends: { gateIntro(.friends) { showingFriendsHub = true } },
            inviteLink: { id in
                guard let group = sharedGroups.first(where: { $0.id == id }) else { return nil }
                return try? await GroupInviteService.link(for: group, context: context)
            },
            createGroup: {
                gateIntro(.trip) { newGroupPrefill = nil; showingNewGroup = true }
            },
            flushThumbs: { await LampGroupSync.flush(groups: sharedGroups) }
        )
    }

    /// 層の「昨日のみんな」の1枚:今あるビューア(そのグループの範囲)を、その写真からひらく
    private func openYesterdayFromLayer(groupID: UUID, itemID: String) {
        guard screen == .home, !isMoonAnimating else { return }
        LayerHaptics.light()
        yesterdayLeadID = itemID
        yesterdayScope = .group(groupID)
        sheetGroup = nil
        expandMoon(to: .yesterday)
    }

    /// 層の「昨日の世界のことば」:Mondo のことばページをひらく(玉へのダイブではなく、静かにフェード)
    private func openMondoWord(_ tag: String) {
        guard screen == .home, !isMoonAnimating, launchClock == nil else { return }
        mondoInitialTag = tag
        isMoonAnimating = true
        withAnimation(.easeInOut(duration: 0.3)) {
            screen = .mondo
            homeOpacity = 0
            bottomFadeOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { isMoonAnimating = false }
    }

    // MARK: - ロック中の月のお知らせ

    /// やわらかく2回(強さ0.4・鋭さ0.2、間90ms)+ 2.3秒だけお知らせ。
    private func presentLockedToast(_ text: String) {
        Haptics.play(.double)  // v17:まだできないこと
        presentToast(text)
    }

    /// ウィジェットに渡す値(写真そのもの・他の人の名前は渡さない)
    private func syncWidget() {
        let current = clock()
        LaterWidgetBridge.update(
            captureDates: myCaptureDates,
            hasYesterday: HomeState.yesterdayPhotoCount(in: userGroups, now: current) > 0,
            openedYesterday: openedWindowKey == DailyWindow.key(for: current),
            now: current
        )
        // v96:新しい ウィジェット(App Group の WidgetSnapshot.json + 小さな 画像)
        WidgetSnapshotWriter.write(.init(
            now: current,
            shots: filmUsed,
            limit: FilmCounter.shared.limit,
            me: currentUser,
            myRecordName: CloudKitManager.current?.currentUserRecordName ?? currentUser?.cloudKitUserRecordName,
            friends: layerData(sharedGroups: sharedGroups).friends,
            groups: sharedGroups
        ))
    }

    /// v96:Friendの 写真が 同期で ふえた / へった 時に ウィジェットを 書きなおす
    private var widgetPhotoCount: Int { sharedGroups.reduce(0) { $0 + $1.photos.count } }

    /// Homeの上に別の画面・シートが重なっているか
    private var isHomeCovered: Bool {
        screen != .home || showingNewGroup || sheetGroup != nil || showingDevelopSheet || showingAddGroupSheet || chatGroup != nil
    }

    /// v83:Trip を つくる とき 表紙に えらべる 写真(自分の 最近の 写真)
    private func tripCoverCandidates() -> [UIImage?] {
        let mine = (currentUser?.photos ?? []).sorted { $0.captureDate > $1.captureDate }.prefix(6)
        return mine.map { V64Images.image(key: "tc\($0.id)", data: $0.imageData, maxPixel: 360) }
    }

    /// v83:パス(QR + KEY)を あとから ひらく(本物の リンクと 合言葉)
    private func openTripPass(_ group: LaterGroup) {
        Task { @MainActor in
            let link = (try? await GroupInviteService.link(for: group, context: context)).flatMap { InviteConfig.shareURL(from: $0) ?? $0 }
            let key = (try? await GroupInviteService.passphrase(for: group, context: context)) ?? ""
            let d = tripHomeData(group)
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.dateFormat = "MMM dd"
            tripPass = TripPassData(name: group.name, sub: d.sub, from: f.string(from: group.creationDate).uppercased(), to: f.string(from: Date()).uppercased(), days: d.dayNumber, key: key, link: link?.absoluteString ?? "", cover: d.cover, members: d.members.map(\.avatar), names: d.members.map(\.name))
        }
    }

    /// v83:Trip の ホームの 中身(今ある グループの データから)
    private func tripHomeData(_ group: LaterGroup) -> TripRoomData {
        let cal = Calendar.current
        let start = cal.startOfDay(for: group.creationDate)
        let today = cal.startOfDay(for: Date())
        let dayNo = max(1, (cal.dateComponents([.day], from: start, to: today).day ?? 0) + 1)
        let df = DateFormatter(); df.locale = Locale(identifier: "ja_JP"); df.dateFormat = "MM/dd(E)"
        let sd = DateFormatter(); sd.dateFormat = "MM/dd"
        let members = group.members.map { m in TripRoomData.Member(id: m.id.uuidString, name: m.name, avatar: m.profileImageData.flatMap { UIImage(data: $0) }) }
        let todays = group.photos.filter { cal.isDate($0.captureDate, inSameDayAs: Date()) }
        var data = TripRoomData(name: group.name, sub: "\(sd.string(from: group.creationDate)) から ・ \(members.count)人", dayNumber: dayNo, dayTotal: nil, colorIndex: group.tripColor,
                                cover: group.iconImageData.flatMap { UIImage(data: $0) }, members: members, shotsToday: min(23, todays.count),
                                shooters: Array(Set(todays.compactMap { $0.owner?.id.uuidString })).compactMap { id in members.first { $0.id == id } })
        for i in 0..<min(dayNo, 7) {
            guard let d = cal.date(byAdding: .day, value: i, to: start) else { continue }
            let ps = group.photos.filter { cal.isDate($0.captureDate, inSameDayAs: d) }.sorted { $0.captureDate < $1.captureDate }
            let isToday = cal.isDate(d, inSameDayAs: Date())
            data.days.append(.init(id: "d\(i)", number: i + 1, date: df.string(from: d), opened: ps.count, photos: ps.prefix(8).map { V64Images.image(key: "th\($0.id)", data: $0.imageData, maxPixel: 240) }, isToday: isToday))
        }
        data.days.reverse()
        data.members = members
        // v106 §4-2:さいごの 1行の カプセル + 未読の 数(部屋と 同じ 共有ゾーンの GroupChatMessage)
        let blocked = Set(blockedUsers.map(\.blockedCloudKitUserRecordName))
        let me = CloudKitManager.current?.currentUserRecordName ?? currentUser?.cloudKitUserRecordName
        let store = GroupChatStore.shared
        if let last = store.last(group.id, blocked: blocked), last.kind != .system {
            let who = group.members.first { ($0.cloudKitUserRecordName ?? "local_\($0.id.uuidString)") == last.senderId }?.name ?? "だれか"
            let sender = group.members.first { ($0.cloudKitUserRecordName ?? "local_\($0.id.uuidString)") == last.senderId }
            let face = sender.map { TripRoomData.Member(id: $0.id.uuidString, name: $0.name, avatar: $0.profileImageData.flatMap { UIImage(data: $0) }) }
            data.chat = .init(name: last.senderId == me ? "あなた" : who, text: last.kind == .sticker ? "ステッカー" : (last.kind == .photoReply ? "写真" : last.text), face: face)
        }
        // v129:Trip の 未読 = 自分の lastReadAt より 後の 相手の メッセージ(TripReadStore)。古い lastSeen は 個人スペース用
        data.unread = group.isPersonalSpace ? store.unreadCount(group.id, me: me, blocked: blocked)
            : TripReadStore.shared.unread(group.id, me: me, messages: store.visible(group.id, blocked: blocked))
        return data
    }

    /// v23:グループの 行を タップ → 部屋が 右から 入る
    private func openChat(_ id: UUID) {
        guard let group = sharedGroups.first(where: { $0.id == id }) else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.88)) {
            // v83:Trip を ひらく = いつも ホーム。チャットは ホームの 右下から
            if UIFlag.v64 && !group.isPersonalSpace { tripHome = group } else { chatGroup = group }
        }
    }

    /// 追加シートで選んだ:ごく軽く1回(えらぶ)→ シートを閉じてから、いつもの画面へ
    private func chooseFromAddSheet(_ open: @escaping () -> Void) {
        Haptics.play(.tick)  // v17:ごく軽く1回(えらぶ)
        showingAddGroupSheet = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: open)
    }

    /// v99:まだ 見て いない 説明が あれば 先に 見せて、スキップ ・ 最後の ボタンの あと もとの 画面へ そのまま 進む
    private func gateIntro(_ kind: IntroKind, _ go: @escaping () -> Void) {
        if IntroStore.seen(kind) || introRequest != nil || screen != .home { go(); return }
        introRequest = IntroRequest(kind: kind, then: go)
    }

    private func finishIntro(_ req: IntroRequest, pressedAction: Bool) {
        let d = UserDefaults.standard
        // とじた あと:ページの ? が 2回 ぷくっ + 1回目 だけ トースト
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            NotificationCenter.default.post(name: Notification.Name("introClosedPulse"), object: nil)
            if !d.bool(forKey: IntroStore.dismissedOnce) { d.set(true, forKey: IntroStore.dismissedOnce); presentToast("?をおすと、もう一度見られます") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            if let then = req.then { then(); return }
            guard pressedAction else { return }
            switch req.kind {
            case .friends:
                showingFriendsHub = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { NotificationCenter.default.post(name: .friendsSearchFocus, object: nil) }
            case .trip: newGroupPrefill = nil; showingNewGroup = true
            }
        }
    }

    #if DEBUG
    /// DEBUG `-debugToast error|note|button`:Home の 知らせ(LTToast)を 出して 撮る
    private func debugShowToast() async {
        guard let k = UserDefaults.standard.string(forKey: "debugToast") else { return }
        try? await Task.sleep(for: .seconds(1.5))
        switch k {
        case "error": presentToast(LTCopy.toastSendFailed, kind: .error)
        case "button": presentToast("?をおすと、もう一度見られます", actionLabel: "撮る") {}
        default: presentToast(LTCopy.friendBecame(name: "ようこ"))
        }
    }
    #endif

    /// F-G-08:Home の 知らせは 1つの 部品(LTToast)。成功 ・ ふつうは 2.5秒、エラーは 6秒、ボタンつきは VoiceOver の 時 消さない。読み上げ つき。
    /// 振動は 呼ぶ 側(1つの 動作に 1つ)。ひらく 準備中の 1行は トーストに せず LattagRevealStatus(バー)が 持つ
    private func presentToast(_ text: String, kind: LTToastKind = .note, actionLabel: String? = nil, action: (() -> Void)? = nil) {
        toastCenter.show(text, kind: kind, button: actionLabel.map { LTToastButton(label: $0, run: action ?? {}) })
    }
}

// MARK: - 画面状態

/// 画面中央のアクション要素(撮影ボタンが置かれる場所)の状態。GroupStatusPresenter.state(for:)と
/// 「個人の撮影上限に達しているか」の組み合わせで決まる。実際の描画分岐は
/// TodayShootingView側で行うため、
/// ここでは概念を明示するためのenumとして定義するに留める。
enum CaptureActionState: Equatable {
    case capture              // 撮影中・撮影可能
    case captureLimitReached  // 撮影中・個人の上限(GroupUnlockPolicy.individualMaximumPhotoCount)に到達済み
    case vote                 // 投票中
    case result                // 終了後
}

/// 【D】現像の画面に 出す 前日の 1枚
struct RevealRequest: Identifiable {
    let id = UUID()
    let captureDate: Date
    let image: UIImage?
    let tiny: Data?
    let key: String
    let ordinal: Int
    let playsReveal: Bool
    var count: Int = 1
    var tag: String? = nil
    var time: String = ""
    var place: String? = nil
    /// サーバー(lattag-server)の 撮影 ID。端末に 対応する 写真が ない 時の「のせる」などに 使う(API モードだけ)
    var serverID: String? = nil
}


// MARK: - 撮影画面 → ホームの 動き(v22 A:0.3秒以内)

enum HomeReturnMotion {
    struct Moon {
        let scale: Double
        let homeDelay: Double
        let homeDuration: Double
        let bottomDelay: Double
        let bottomDuration: Double
        let textDelay: Double
        let textDuration: Double

        /// いちばん おそく おわる 動き
        var total: Double {
            max(scale, homeDelay + homeDuration, bottomDelay + bottomDuration, textDelay + textDuration)
        }
    }

    /// 月が ちぢんで もどる(ホームが うすく 出て、下の 帯・月の 文字の 順)
    static let moon = Moon(scale: 0.3, homeDelay: 0.06, homeDuration: 0.24, bottomDelay: 0.1, bottomDuration: 0.2, textDelay: 0.14, textDuration: 0.16)

    /// 撮影後の ホーム(撮影画面が 左へ 引っこむ)
    static func v5(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.25) : .smooth(duration: 0.3)
    }

    static var settleTime: Double { moon.total }

    @MainActor
    static func markStarted() {
        BackTiming.mark("③ホームへの 切りかえの開始", on: .backToHome)
        NextFrame.after { BackTiming.mark("⑤ホームの 最初の コマ", on: .backToHome) }
        DispatchQueue.main.asyncAfter(deadline: .now() + settleTime) { BackTiming.mark("⑦動きが おわる", on: .backToHome) }
    }
}

/// F-C-04:ひらいたが 画像が とれなかった 1枚(とりなおした 回数 ・ ひらいた 時刻)
struct OwedRevealV14 {
    var opened: LattagReveal.Opened
    var tries: Int
    let openedAt: Date
}

/// F-C-04:撮った 直後、ひらく 1枚を 待つ 間の 幕。撮った チェキの ぼかし(小さな 絵を 1回だけ ぼかして 引きのばす)+「届けています」。
/// 動きは 不透明度だけ(Reduce Motion では 止める)
struct RevealWaitCurtainV14: View {
    let blur: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        VStack(spacing: 22) {
            ChekiFrame(caption: "") {
                ZStack {
                    LTColor.surface2
                    if let blur { Image(uiImage: blur).resizable().scaledToFill().transition(.opacity) }
                }
                .animation(.easeOut(duration: 0.3), value: blur != nil)
            }
            .frame(width: 200)
            .opacity(dim ? 0.55 : 1)
            Text("届けています…").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("撮った1枚を届けています。しばらくお待ちください")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
        }
        .onDisappear { dim = false }
    }
}
