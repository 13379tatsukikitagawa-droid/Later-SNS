import SwiftUI
import SwiftData
import CloudKit

@main
struct LaterApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // 起動時刻をアプリコード内で可能な限り早く記録する(AppLaunchTiming.processStartは
        // static letなので、ここで最初にアクセスした瞬間の時刻が記録される)。
        _ = AppLaunchTiming.processStart
        #if DEBUG
        // 段階22:UI テスト用。前の テストが のこした「初回設定を 終えた」しるしを 消して はじめる(-debugFreshOnboarding)。
        // 起動引数で NO を 渡すと アプリが 書いても 引数の 値の ままに なり、終わった 時の 動き(onChange)が 見られない ため
        // S114:removeObject では 消えない(前の 起動で plist に 書かれた 値が この プロセスの 中で のこり、2回目から
        // 貼りつけの シートが 出なかった)。アプリの 領域に false を 書く(アプリが あとで true を 書ける)
        if ProcessInfo.processInfo.arguments.contains("-debugFreshOnboarding") {
            for k in DebugFreshOnboardingS114.keys { UserDefaults.standard.set(false, forKey: k) }
        }
        #endif
    }

    // SwiftData自身のCloudKit自動同期は使わない(CloudKitManagerでCKRecord/CKShareを
    // 直接扱っているため)。entitlementsにiCloudコンテナがあると、指定しない限り
    // SwiftDataが自動でCloudKitミラーリングを有効化しようとし、起動時にクラッシュしうる。
    static let sharedModelContainer: ModelContainer = {
        let token = PerformanceSignpost.begin("App.ModelContainerInit")
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        // 入れなおした直後は Application Support がまだ無く、CoreData が作る前に
        // 「Failed to stat path ... default.store」などの長い診断ログ(約1000行)を出す。害はないが、
        // 調査のじゃまになるので、先にフォルダを作っておく。
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        }
        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            // ここの所要時間がデータ蓄積量(端末内のLaterPhoto/LaterGroup件数)と共に
            // 伸びていないかを確認するための計測(要調査項目3)。
            PerformanceSignpost.end("App.ModelContainerInit", token)
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView().preferredColorScheme(.dark)      // v152:アプリ全体を ダークに 固定(昼も 白に しない)
                .modifier(LTTypeScaleSync())              // 段階26:上限の 内側で 環境の 文字サイズを 読み、LTFont.ui の もとに する
                .dynamicTypeSize(...LTTypeScale.maxSize)   // 段階6(F-Z-02):本文 ・ ボタンは accessibility2 まで 大きく なる
        }
        .modelContainer(Self.sharedModelContainer)
    } // ← Scene を閉じるカッコ
} // ← App を閉じるカッコ


struct RootView: View {
    /// 既存のスプラッシュは、サインイン済みの起動でだけ出す。未サインイン(=新規)の起動では、
    /// 初回設定(OnboardingFlowView)の開幕がスプラッシュの代わりになる。
    /// 段階62:前の 1秒の スプラッシュ(MinimalSplashView)は 出す 道が 無かったので 消した。起動の 絵は OpeningV72View
    /// v72 B:アプリを 起動した とき だけ(戻った ときは 出さない)。起動画面と 同じ 絵から はじまる
    @State private var opening: (variant: OpeningVariant, start: Date)? = RootView.initialOpening()
    @State private var openingRevealed = false
    /// F-A-09:Home の 寄り(1.25 → 1 ・ 0 → 1)。オープニングが「ひらく」に 入ったら 1回の アニメーションで true に する(毎コマ 書かない)
    @State private var homeZoomed = false
    @State private var cloudKitManager: CloudKitManager?
    @State private var sharedProfile: UserProfile?
    @State private var showingSharedProfile = false
    @State private var friendLinkHandle: String?   // v108:/u/<ID> を ひらいた
    @State private var showHandleConflict = false   // サーバーで @ID が かぶった →「@ID を かえて ください」
    @State private var inviteCode: String?          // 招待リンク(/i/<コード>)を ひらいた(DEBUG の API モードだけ)
    @State private var groupJoinAlertTitle = ""
    @State private var groupJoinAlertMessage = ""
    @State private var showingGroupJoinAlert = false
    @State private var isProcessingGroupJoin = false
    @State private var lastJoinedGroupName = ""
    /// 入るための画面(招待リンク・QR・合言葉)。どれから来ても、同じ「招待を受ける」画面に着く
    @State private var joinFlow: JoinFlowRequest?
    /// ログイン・初回設定の前にひらいた招待。終わったら、同じ招待にもどる
    @AppStorage("pendingInviteLink") private var pendingInviteLink: String = ""
    /// 初回設定のあと、一度だけ「招待されて来ましたか?」(コピーしたリンクを貼りつけて続きから)
    @AppStorage("invitePastePromptShown") private var invitePastePromptShown = false
    @State private var showingInvitePaste = false

    @AppStorage("photosTaken") private var photosTaken: Int = 0
    @AppStorage("photosTakenLastResetDate") private var lastResetDate: String = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var themeClock = ThemeClock()
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]
    @Query private var groups: [LaterGroup]

    private var userGroups: [LaterGroup] {
        guard let user = UserProfile.current(from: profiles) else { return [] }
        return groups.filter { $0.members.contains(where: { $0.id == user.id }) }
    }

    // 🎯 メインのセットアップ完了フラグ（初期値：false）
    @AppStorage("isSetupCompleted") private var isSetupCompleted: Bool = false
    @AppStorage(OnboardingStorage.completedKey) private var onboardingCompleted = false
    // Sign in with Apple 済みかどうか
    @AppStorage("appleUserID") private var appleUserID: String = ""
    // メールのマジックリンク(Firebase Authentication)でサインイン済みかどうか。
    // Sign in with Appleとは独立した、もう一つのサインイン手段(EmailSignInView参照)。
    @AppStorage("firebaseUID") private var firebaseUID: String = ""
    // 初回起動・ウェルカムオンボーディング(WelcomeOnboardingView)を見たかどうか。
    // 事前アンケートゲート画面よりさらに前、アプリの一番最初に一度だけ表示する。
    @AppStorage("hasSeenWelcomeOnboarding") private var hasSeenWelcomeOnboarding: Bool = false
    // 事前アンケートゲート画面への回答有無(自己申告制)。プロフィール設定画面より前に表示する。
    @AppStorage("hasCompletedSurvey") private var hasCompletedSurvey: Bool = false
    // プロフィール設定完了(OnboardingViewの「Laterをはじめる」)直後、Later紹介サイトへの
    // 導線画面(LaterAboutIntroView)を見た/スキップしたかどうか。
    @AppStorage("hasSeenAboutLaterIntro") private var hasSeenAboutLaterIntro: Bool = false

    /// 初回設定で撮ったプロフィール画像は、次の9:00を過ぎたら現像(反映)する。
    private func developProfilePhotoIfDue() {
        guard let user = UserProfile.current(from: profiles) else { return }
        ProfilePhotoDevelopment.promoteIfDue(user, context: modelContext)
    }

    /// 写真は7日で削除されるため、削除される前に「預けた日々」の記録を作っておく。
    private func backfillExposureDays() {
        guard let user = UserProfile.current(from: profiles) else { return }
        ExposureDayStore.backfill(for: user, context: modelContext)
    }

    /// Sign in with Apple・メールのマジックリンクいずれかでサインイン済みかどうか。
    /// 以降のゲート判定(appleUserID.isEmptyだけを見ていた箇所)は全てこちらに揃える。
    private var isSignedIn: Bool {
        !appleUserID.isEmpty || !firebaseUID.isEmpty
    }

    private func resetIfNeeded() {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale.current
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        let todayKey = formatter.string(from: Date())
        if lastResetDate != todayKey {
            photosTaken = 0
            lastResetDate = todayKey
        }
    }

    /// この機能追加より前にオンボーディング済みだったユーザーにも、個人用スペース「ME」を
    /// 遡って付与する。ensurePersonalSpaceは冪等なので、何度呼んでも重複作成しない。
    private func ensurePersonalSpaceForCurrentUser() {
        guard isSignedIn, let user = UserProfile.current(from: profiles) else { return }
        LaterGroup.ensurePersonalSpace(for: user, context: modelContext)
        try? modelContext.save()
    }

    /// アンケートゲート画面の追加より前からプロフィール設定が完了していた既存ユーザーには
    /// ゲート画面を出さない。isSetupCompletedが既にtrueなら、そのままhasCompletedSurveyも
    /// trueとして扱う(表示分岐自体もisSetupCompleted済みならゲートを素通りするが、
    /// フラグの実態も合わせておくことで以降の判定が常に正しい状態になる)。
    private func ensureSurveyCompletedForExistingUser() {
        guard isSetupCompleted, !hasCompletedSurvey else { return }
        hasCompletedSurvey = true
    }

    /// WelcomeOnboardingViewの追加より前からプロフィール設定が完了していた既存ユーザーには、
    /// 次回起動時に突然この画面を出さない(ensureSurveyCompletedForExistingUserと同じ方針)。
    private func ensureWelcomeSeenForExistingUser() {
        guard isSetupCompleted, !hasSeenWelcomeOnboarding else { return }
        hasSeenWelcomeOnboarding = true
    }

    /// LaterAboutIntroViewの追加より前からプロフィール設定が完了していた既存ユーザーには、
    /// 次回起動時に突然この画面を出さない(ensureSurveyCompletedForExistingUserと同じ方針)。
    private func ensureAboutLaterIntroSeenForExistingUser() {
        guard isSetupCompleted, !hasSeenAboutLaterIntro else { return }
        hasSeenAboutLaterIntro = true
    }

    /// S104:自分の 写真(ME)は ずっと のこす。期限が ある のは Trip の 写真 と 自分の でない 写真 だけ。
    /// それを CloudKit にも 消すと 伝えて から 端末から 消す(判定は PhotoExpiryMaintenance)。
    private func pruneExpiredPhotos() {
        backfillExposureDays()
        PhotoExpiryMaintenance.pruneExpired(context: modelContext, cloudKitManager: cloudKitManager)
        LatentService.sweep(context: modelContext)       // v145:もう ない 写真の 気配を 消す
        LatentService.backfillRecent(context: modelContext)   // v148 S4:気配が ない 最近の 写真に 1回だけ 作る
    }


    /// F-A-09:Home を 動かさずに すぐ 出す(寄りの アニメーションを 止める)
    private func showHomeAtOnce() {
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { homeZoomed = true }
    }

    private static func initialOpening() -> (variant: OpeningVariant, start: Date)? {
        #if DEBUG
        // 状態を 直接 開く 起動(-debugRoute)では 出さない
        if ProcessInfo.processInfo.arguments.contains("-debugRoute") || ProcessInfo.processInfo.arguments.contains("-debugOnbStep") { return nil }
        #endif
        return OpeningSettings.variant(reduceMotion: UIAccessibility.isReduceMotionEnabled).map { ($0, Date()) }
    }

    var body: some View {
        ZStack {
            // メインコンテンツ
            ZStack {
                // 初回設定の最後(ようこそ)の間は、Home を裏で用意しておく。
                // 最後に # の レンズの 穴を ぬけて、本物の Home が 見える(同じ位置なので作りなおされない)。
                if isSetupCompleted || OnboardingRuntime.shared.finishing {   // v144 F1-4:ログアウト中に Home を 用意しない
                    MainNavigationView().launchPromptHostV170().aboutLattagHostS114()   // F-A-10:起動の 時の お願いは 1つの 順番待ち(S114:「Lattagについて」の 帯は その あと)
                        // レンズを ぬける 間は 1.08 → 1 で 落ち着く(OBEnterRulesV143。完了の 後は 1 の まま)
                        .scaleEffect(OBEnterRulesV143.homeZoom(finishing: OnboardingRuntime.shared.finishing, settled: OnboardingRuntime.shared.homeSettled))
                }
                if !isSetupCompleted && (opening == nil || openingRevealed) {
                    // 新規ユーザーの初回設定 v2(開幕・はじめる・ニックネーム・Laterの一日・
                    // 仕組みの問題・最初の1枚・預けました)。既存ユーザー(isSetupCompleted済み)は通らない。
                    OnboardingV64View()
                }
            }
            .scaleEffect(opening == nil || homeZoomed ? 1 : OP72.homeFrom)
            .opacity(opening == nil || homeZoomed ? 1 : 0)   // v105:Home が 0 → 1 で 出る(1.25 → 1 と 同じ 動き)

            if let opening {
                OpeningV72View(variant: opening.variant, start: opening.start, fadeOut: !isSetupCompleted,
                               onReveal: { animates in
                                   openingRevealed = true
                                   if animates {
                                       // 「ひらく」から 200ms あとに 460ms で 寄る(OP72.homeStart ・ homeDur ・ 曲線は 前と 同じ)
                                       withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: OP72.homeDur / 1000).delay((OP72.homeStart - OP72.openStart) / 1000)) { homeZoomed = true }
                                   } else {
                                       showHomeAtOnce()      // フェード ・ ひらく 前に 終わった:前と 同じく すぐ(寄らない)
                                   }
                               }) {
                    showHomeAtOnce()
                    self.opening = nil
                    NotificationCenter.default.post(name: .openingFinished, object: nil)
                }
                .zIndex(100)
            }

            if isProcessingGroupJoin {
                groupJoinProgressOverlay
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openingFinished)) { _ in OpeningGateV170.finished = true }
        .onAppear {
            if opening == nil {
                // オープニングを 出さない(設定オフ)とき:Home の 登場だけ 流す
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { NotificationCenter.default.post(name: .openingFinished, object: nil) }
            }
            // 初回起動(初回設定がまだ)は、起動アニメーションではなくオンボーディング。
            if !isSetupCompleted { LaunchCoordinator.hasPlayedInProcess = true }
            // v143:画面の まわりの 色の ふち(v112 の フレーム)は 出さない。土台は 真っ黒(重ねる 窓を つけない)
            #if DEBUG
            DebugMenuInstaller.install()  // 3本指 長押しで 状態メニュー
            DebugRouter.runLaunchRoute()
            #endif
            resetIfNeeded()
            ensurePersonalSpaceForCurrentUser()
            ensureWelcomeSeenForExistingUser()
            ensureSurveyCompletedForExistingUser()
            ensureAboutLaterIntroSeenForExistingUser()
            developProfilePhotoIfDue()
            backfillExposureDays()
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            print("[PermPerf] App scenePhase \(oldPhase) → \(newPhase) setup=\(isSetupCompleted) onboarded=\(onboardingCompleted)")
            if newPhase == .active {
                resetIfNeeded()
                developProfilePhotoIfDue()
            }
            if newPhase == .active, isSignedIn {
                if !SocialBackend.isAPI { Task { await SocialClient.refreshConfig() } }   // v111:前に 来た 時にも リモート設定(lattag-server の 版は 古い Worker に つながない)
                Task { await cloudKitManager?.handleRemoteNotification() }
                Task { await cloudKitManager?.resendOwnUnlockedPhotosIfNeeded() }
                Task { await LegacyKeptImport.restoreOnLaunch() }   // S104:前の 版で のこした 1枚の 写しが ない 日だけ 戻す(起動ごとに 1回 ・ 消さない)
                ensurePersonalSpaceForCurrentUser()
            }
            if newPhase == .background {
                // 次にアプリを開かなくても、iOSのバックグラウンド更新のタイミングで
                // 期限切れ写真の片付け(BackgroundMaintenance)が走るよう申請し直す。
                BackgroundMaintenance.schedule()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            resetIfNeeded()
            pruneExpiredPhotos()
        }
        .task(id: appleUserID) {
            // P47 A:Firebase の 入った まま なら uid を ひろう。前から Apple の 人は 起動の とき 1回 だけ「つなぎなおす」
            AppleFirebaseAuth.adoptExistingSession()
            guard isSetupCompleted, AppleFirebaseAuth.needsReconnect, !AppleFirebaseAuth.snoozed else { return }
            // F-A-10:起動の 時の 順番待ちへ(招待 → ID → Apple → 通知 ・ 1回の 起動で 1つ)。スヌーズは 本当に 出した 時に 書く
            LaunchPromptQueueV170.shared.request(.apple)
        }
        .task(id: firebaseUID) {
            guard !SocialBackend.isAPI else { return }       // lattag-server を 使う 版は 古い Worker(later-social)には つながない
            // v111:リモート設定を 先に 読む(読めない 時は 前回の 値)
            if !firebaseUID.isEmpty { await SocialClient.refreshConfig() }
            // v108 (2):Worker へ(切りかえの スイッチが オンの とき だけ)。ID ・ 名前の 登録 → 端末トークン → Friendの 移行(1回)
            guard SocialFlag.useWorker, !firebaseUID.isEmpty, isSetupCompleted else { return }
            let me = UserProfile.current(from: (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? [])
            let rn = CloudKitManager.current?.currentUserRecordName
            await SocialClient.registerMe(handle: HandleRules.normalize(me?.username ?? ""), name: me?.name ?? "", recordName: rn)
            if let hex = UserDefaults.standard.string(forKey: "apnsTokenHex") { await SocialClient.registerDevice(tokenHex: hex) }
            // v111:入って いる Trip を 自分で 登録(チャット通知の 宛先)
            for g in (try? modelContext.fetch(FetchDescriptor<LaterGroup>())) ?? [] { await SocialClient.joinTripMembership(g) }
            if let rn { await SocialClient.migrateLegacyFriendsOnce(recordName: rn) }
        }
        .task(id: appleUserID + firebaseUID) {
            // Sign in with Apple・メールのマジックリンクいずれかの完了後に
            // 一度だけCloudKitManagerを起動する。
            guard isSignedIn else { return }
            if cloudKitManager == nil {
                cloudKitManager = CloudKitManager(modelContext: modelContext)
            }
            await cloudKitManager?.start()
            // 抜けている最中に止まったグループを、続きから(二重には実行しない)
            await GroupLeaveService.resumePending(context: modelContext)
            // 段階44:おわった Trip の ゾーンで 消しのこした 物を もう一度
            await GroupLeaveService.deleteEndedTripZones()
            await cloudKitManager?.resendOwnUnlockedPhotosIfNeeded()
            await ModerationService.refreshBlockedUsersIfNeeded(modelContext: modelContext)
            pruneExpiredPhotos()
        }
        .onReceive(ShareInviteInbox.shared.$pendingMetadata) { metadata in
            guard let metadata else { return }
            // 参加は、招待された人が「入る」を押したときだけ。OS から 招待を 受け取っても、すぐには 参加しない。
            // 招待の URL が わかるときは、later://join と 同じ「招待を受ける」画面(長押しで 入る)へ
            if let shareURL = metadata.share.url {
                ShareInviteInbox.shared.pendingMetadata = nil
                handleInviteLink(shareURL)
                return
            }
            Task {
                // OSがCKShare招待を直接受け入れた場合(userDidAcceptCloudKitShareWith経由、
                // 招待リンクの本来の主経路)。これまでこの経路には成功/失敗どちらの
                // 画面フィードバックも無く、コンソールログのみだったため、他の経路
                // (later://join / 素のicloud.com URL)と同じアラートを表示するようにする。
                withAnimation { isProcessingGroupJoin = true }
                let failureReason = await acceptSharedInvite(metadata: metadata)
                withAnimation { isProcessingGroupJoin = false }
                if let failureReason {
                    presentGroupJoinAlert(title: String(localized: "参加できませんでした"), message: failureReason)
                } else {
                    presentGroupJoinAlert(title: String(localized: "参加しました"), message: String(localized: "「\(lastJoinedGroupName)」に参加しました！"))
                }
            }
        }
        .onOpenURL { url in
            #if DEBUG
            if DebugRouter.handle(url) { return }
            #endif
            if FirebaseProxyBridge.url(url) { AuthLog.say("URL を Firebase Auth が 処理した"); return }
            // v96 ウィジェット:lattag://shoot ・ develop ・ friends ・ yesterday?f= ・ mondo ・ trip/<id>
            if let route = WidgetRouteStore.route(from: url) {
                NotificationCenter.default.post(name: .photoNotificationTapped, object: nil)
                if route == .shoot {
                    // 撮る:のこりが あれば 撮影の 入口(later://widget/U と 同じ)。なければ Home
                    if FilmCounter.shared.remaining > 0 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { CaptureRequestStore.shared.pendingRequestID = UUID() }
                    }
                } else {
                    WidgetRouteStore.shared.pending = route
                }
                return
            }
            // ウィジェット・コントロール・ライブアクティビティ:later://widget/<U|R|D|M>
            // U → 撮影へ(タグ選び)/ R → Home(月を長押しで昨日をひらく)/ D・M → Home
            if Brand.isOurScheme(url), url.host == "widget" {
                NotificationCenter.default.post(name: .photoNotificationTapped, object: nil)
                if url.lastPathComponent == LaterWidgetPhase.U.rawValue {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        CaptureRequestStore.shared.pendingRequestID = UUID()
                    }
                }
                return
            }
            // 招待リンク(/i/<コード>):カードを 出す。ログイン前は 控えて おいて、あとで 出す
            if case .invite(let code)? = AppLinks.parse(url) { handleInviteCode(code); return }
            // v108 §5-4:/u/<ID>(どの ドメインでも)→ その 人の カード。ログイン前は 相手を 控えて おく
            if case .friend(let h)? = AppLinks.parse(url) {
                handleFriendLink(handle: h)
                return
            }
            // Friendリンク(lattag://friend?u=…):相手を 控えて おく(初回設定の「Friendを さがす」で 申請の 行に 出る)
            if let friend = FriendRules.recordName(from: url) {
                UserDefaults.standard.set(friend, forKey: "pendingFriendRecordName")
                NotificationCenter.default.post(name: .friendLinkOpened, object: friend)
                return
            }
            // v98 / v109:Trip の リンク(/t/<トークン または KEY>)→ お知らせの Trip タブ(参加の まえに 1回 たしかめる)
            if case .trip(let token)? = AppLinks.parse(url) {
                handleTripLink(token: token)
                return
            }
            // 招待リンク(later://join)・素の CKShare URL(LINE などから、OS の受け入れ経路が動かなかったとき)
            if let shareURL = InviteConfig.shareURL(from: url) {
                handleInviteLink(shareURL)
            } else {
                handleIncomingProfileLink(url)
            }
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            // Universal Link経由でCKShare URLが渡ってきた場合の保険。CKShare URLは
            // Appleのicloud.comドメインのため通常この経路は使われないはずだが、
            // OSの挙動差異に備えて同じ処理へフォールバックできるようにしておく。
            guard let url = activity.webpageURL else { return }
            print("[Group Join] onContinueUserActivity(BrowsingWeb)受信: \(url.absoluteString)")
            // CKShare の URL を 先に 判定 → つぎに /u /t(v109)
            if let shareURL = InviteConfig.shareURL(from: url) {
                handleInviteLink(shareURL)
            } else if let link = AppLinks.parse(url) {
                handleWebLink(link)
            }
        }
        .fullScreenCover(isPresented: Binding(get: { inviteCode != nil }, set: { if !$0 { inviteCode = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showPendingFriendLinkIfReady() } } })) {   // S118I:全画面の 人の ページ
            if let c = inviteCode { InviteLinkSheetV153(code: c).accessibilityElement(children: .contain).accessibilityIdentifier("inviteLinkSheet") }   // F-Z-13:UI テストで 着いたかを 見る
        }
        .onChange(of: isSetupCompleted) { _, done in if done { showPendingInviteIfReady() } }
        // 本番の lattag-server:サインインと 初回設定の あとで 名前・@ID を 登録(Friend・写真・通知の 前提)。かぶったら @ID を かえて もらう
        .task(id: "\(firebaseUID)|\(isSetupCompleted)") {
            guard SocialBackend.isAPI, !firebaseUID.isEmpty, isSetupCompleted else { return }
            await LattagAccount.ensureRegistered()
            await LattagAccount.registerDevice()
            if LattagAccount.handleConflict { presentHandleConflict() }
            await FriendFeedStore.shared.syncMyAvatarNow()          // 段階79:登録が すんだら アイコンを すぐ のせる(サーバーに 無い ・ 古ければ 送る)
        }
        .onReceive(NotificationCenter.default.publisher(for: .lattagHandleConflict)) { _ in presentHandleConflict() }
        .onReceive(NotificationCenter.default.publisher(for: .lattagInviteScanned)) { n in if let c = n.object as? String { handleInviteCode(c) } }     // v162:アプリ内の QR 読み取りで 招待リンクを 読んだ
        .sheet(isPresented: $showHandleConflict) {
            HandleChangeHost(forced: true, conflict: true) { _ in showHandleConflict = false }
        }
        .task {
            if !isSetupCompleted { OBFilmPanel.prewarm() }      // 段階26:はじめての 設定の 壁の 板 12枚と 膜を 裏で 先に 焼く
            #if DEBUG
            if let c = UserDefaults.standard.string(forKey: "debugInviteCode"), !c.isEmpty { handleInviteCode(c) }   // シミュレーター確認用:起動引数 -debugInviteCode <コード>
            #endif
            try? await Task.sleep(for: .seconds(1)); showPendingInviteIfReady()
        }
        .fullScreenCover(isPresented: Binding(get: { friendLinkHandle != nil }, set: { if !$0 { friendLinkHandle = nil } })) {   // S118I:全画面の 人の ページ
            if let h = friendLinkHandle {
                let me = UserProfile.current(from: (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? [])
                FriendLinkSheetV108(handle: h, myName: me?.name ?? "", myUsername: me?.username ?? "")
            }
        }
        .sheet(isPresented: $showingSharedProfile) {
            if let sharedProfile {
                UserDetailView(user: sharedProfile)
            }
        }
        .fullScreenCover(item: $joinFlow) { request in
            JoinFlowView(start: request.start) { joinFlow = nil }
                .interactiveDismissDisabled()
        }
        .sheet(isPresented: $showingInvitePaste) {
            InvitePasteSheet { shareURL in
                showingInvitePaste = false
                LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold)   // F-A-10:貼りつけ → 招待 の すきまで お願いを 出さない
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { handleInviteLink(shareURL) }
            } onWebLink: { link in
                showingInvitePaste = false
                LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { handleWebLink(link) }
            } onTripCode: {
                showingInvitePaste = false
                LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { joinFlow = JoinFlowRequest(start: .passphrase) }
            } onDismiss: {
                showingInvitePaste = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .joinFlowRequested)) { note in
            joinFlow = JoinFlowRequest(start: note.object as? JoinFlowStart ?? .scan)
        }
        .onChange(of: isSetupCompleted) { _, completed in
            guard completed else { return }
            LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.afterSetupHold)   // F-A-10:招待(貼りつけ ・ 控えた 招待)を お願いより 先に
            if let shareURL = URL(string: pendingInviteLink) {
                pendingInviteLink = ""
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { handleInviteLink(shareURL) }   // (afterSetupHold の 2秒が この すきまも 守る)
            } else if !invitePastePromptShown {
                invitePastePromptShown = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { showingInvitePaste = true }
            }
        }
        .alert(groupJoinAlertTitle, isPresented: $showingGroupJoinAlert) {
            Button("OK") {}
        } message: {
            Text(groupJoinAlertMessage)
        }
        // アプリ全体の外観は、時刻(昼/夜)で決める唯一の場所。他の画面では preferredColorScheme を使わない。
        // v147 S2:アプリは 一日中 黒(11/26 に 決めた「基本は 黒」)。9:00 で 明るい テーマに 切りかえる 処理は 止める(昼の 白テーマの コードは 消さずに 使わない)
        .background(Palette.for(.night).bg.ignoresSafeArea())
        .environment(themeClock)
        .environment(\.palette, Palette.for(.night))
        .preferredColorScheme(.dark)
        .modifier(FriendProfileEnvV147())        // v147 S5:どの 画面からでも その 人の プロフィールを 開ける
        .onAppear { themeClock.start() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                themeClock.refresh()
                NotifScheduleV170.refreshSoon()     // 段階7:朝 ・ ラストコールを 先の 7日 ぶん 作りなおす
                LattagLive.startObserving()
                LattagLive.sync(snapshot: WidgetSnapshot.load())
                if LattagLive.consumeOpenCamera() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { CaptureRequestStore.shared.pendingRequestID = UUID() } }
            }
        }
    }

    /// laterapp://user?id=...&name=... 形式のリンク(ProfileViewのシェア/MyQRCodeViewの
    /// QRコードと共通のフォーマット)を受け取る。既知のUserProfileがあればそれを、
    /// 無ければ名前だけの仮プロフィールをその場で作成してプロフィール詳細画面を即座に開き、
    /// 裏でUserDirectoryService(Public DB)から本当のユーザー名・アイコンを取得できれば
    /// 上書きする(相手が一度もプロフィールを保存/編集していない場合は取得できないまま)。
    /// v108:ログイン前 / 初回設定の 前は 相手の 記録名を 控える(はじめての 設定の「Friendを さがす」で 出る)
    private func handleWebLink(_ link: AppLinks.Link) {
        switch link {
        case .friend(let h): handleFriendLink(handle: h)
        case .trip(let t): handleTripLink(token: t)
        case .invite(let c): handleInviteCode(c)
        }
    }

    /// 招待リンク:サインインと 初回設定の あとで 出す(その前は 控えて おく。初回設定の 友だちの 段でも 1タップで つながれる)。
    /// 控えると 貼りつけシート(「招待されて、来ましたか?」)は 出さない(LattagInvitePending.set)
    private func handleInviteCode(_ code: String) {
        LattagInvitePending.set(code)
        showPendingInviteIfReady()
    }
    /// 段階79:控えた `/u/<ID>` の カードを 出す(招待コードの シートと かさねない ・ お願いの シートの あと)
    private func showPendingFriendLinkIfReady() {
        guard isSignedIn, isSetupCompleted, SocialBackend.isAPI, inviteCode == nil, friendLinkHandle == nil, let h = FriendLinkPendingS79.take() else { return }
        LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold)
        LaunchPromptQueueV170.shared.presentAfterPrompt { friendLinkHandle = h }
    }
    private func showPendingInviteIfReady() {
        guard isSignedIn, isSetupCompleted, SocialBackend.isAPI, let code = LattagInvitePending.code else { showPendingFriendLinkIfReady(); return }
        LattagInvitePending.clear()
        LaunchPromptQueueV170.shared.hold(seconds: LaunchPromptRulesV170.handOffHold)       // 段階8(F-A-05):招待の シートを お願いより 先に
        LaunchPromptQueueV170.shared.presentAfterPrompt { inviteCode = code }                // お願いの シートが 出て いる 間は 閉じた あとで
    }

    /// 「@ID を かえて ください」。お願いの シートが 出て いる 間は 閉じた あとで(その 間に 直って いれば 出さない)
    private func presentHandleConflict() {
        let q = LaunchPromptQueueV170.shared
        if q.current == nil { showHandleConflict = true; return }
        q.presentAfterPrompt { if LattagAccount.handleConflict { showHandleConflict = true } }
    }

    /// v109 §3-2:おぼえて おいて、お知らせの Trip タブを ひらく(ログイン前 ・ 設定の とちゅうは あとで)
    private func handleTripLink(token: String) {
        TripLinkInbox.set(token)
        guard isSignedIn, isSetupCompleted else { return }
        NotificationCenter.default.post(name: .tripLinkOpened, object: nil)
    }

    private func handleFriendLink(handle: String) {
        guard isSignedIn, isSetupCompleted else {
            // 段階79:サーバーの 友だち(API)は @ID を 控えて、設定が すんだら カードを 出す(申請 → 承認。リンクを なくさない)
            if SocialBackend.isAPI { FriendLinkPendingS79.set(handle); return }
            Task {
                if let rn = await UserDirectoryService.searchUsers(handle).first(where: { $0.kind == .exact })?.profile.cloudKitUserRecordName {
                    UserDefaults.standard.set(rn, forKey: "pendingFriendRecordName")
                    NotificationCenter.default.post(name: .friendLinkOpened, object: rn)
                }
            }
            return
        }
        friendLinkHandle = handle
    }

    private func handleIncomingProfileLink(_ url: URL) {
        guard let parsed = QRCodeGenerator.parseUserQRData(url.absoluteString),
              let id = UUID(uuidString: parsed.id) else { return }

        let profile: UserProfile
        if let existing = (try? modelContext.fetch(FetchDescriptor<UserProfile>()))?.first(where: { $0.id == id }) {
            profile = existing
        } else {
            let placeholder = UserProfile(name: parsed.name, username: "")
            placeholder.id = id
            modelContext.insert(placeholder)
            try? modelContext.save()
            profile = placeholder
        }
        sharedProfile = profile
        showingSharedProfile = true

        Task {
            guard let directoryProfile = await UserDirectoryService.fetchProfile(id: id) else { return }
            if !directoryProfile.name.isEmpty { profile.name = directoryProfile.name }
            if !directoryProfile.username.isEmpty { profile.username = directoryProfile.username }
            if !directoryProfile.bio.isEmpty { profile.bio = directoryProfile.bio }
            if let avatarData = directoryProfile.avatarData { profile.profileImageData = avatarData }
            try? modelContext.save()
        }
    }

    /// 招待リンクをタップして起動した際にAppDelegate/SceneDelegateが受け取ったCKShare.Metadataを
    /// 受け入れる。GroupSharingService.acceptShare自体が、rootRecordのピンポイント直接フェッチ→
    /// ゾーン全体フェッチ→(それでも反映されない場合の)プレースホルダー作成、の3段構えで
    /// 「returnする時点で必ずローカルにグループが存在する」ことを保証しているため、
    /// ここではポーリング/リトライを一切行わず1回だけ確認する。
    /// 参加に成功した場合はGroupSelectionStore/lastJoinedGroupNameを更新し、呼び出し側が
    /// Home画面への反映とグループ名入りの成功メッセージを組み立てられるようにする。
    /// 戻り値はnilなら成功、文字列なら失敗理由(呼び出し側がそのままアラートに表示できる)。
    /// acceptShare自体が失敗した(iCloud未ログイン・期限切れ等)場合を除き、
    /// 「反映に時間がかかっています」のようなタイムアウト文言は返さない。
    @discardableResult
    private func acceptSharedInvite(metadata: CKShare.Metadata) async -> String? {
        guard let cloudKitManager else {
            print("[CKShare Accept] acceptSharedInvite中断: cloudKitManagerが未初期化")
            return String(localized: "iCloudへの接続が完了していません。しばらくしてから再度お試しください。")
        }
        let sharingService = GroupSharingService(container: cloudKitManager.container, modelContext: modelContext, cloudKitManager: cloudKitManager)
        do {
            try await sharingService.acceptShare(metadata: metadata)
        } catch {
            // GroupSharingError.acceptFailed(underlying:)はLocalizedErrorとして、
            // iCloud未ログイン・期限切れなど実際のCKErrorの説明を含んだ文言を返す。
            let reason = error.localizedDescription
            print("[CKShare Accept] RootView.acceptSharedInvite: 受諾失敗 \(reason)")
            ShareInviteInbox.shared.pendingMetadata = nil
            return reason
        }
        ShareInviteInbox.shared.pendingMetadata = nil

        let rootRecordName = metadata.hierarchicalRootRecordID?.recordName
        if let rootRecordName,
           let user = UserProfile.current(from: profiles),
           let group = (try? modelContext.fetch(FetchDescriptor<LaterGroup>()))?.first(where: { $0.ckRecordName == rootRecordName }) {
            if !group.isMember(user) {
                _ = group.addMember(user)
            }
            // uploadOwnProfile自体が内部でCKSyncEngineへの送信を強制するため、
            // ここで別途sendPendingChangesNow()を呼ぶ必要はない。
            await sharingService.uploadOwnProfile(user, to: group)
            print("[CKShare Accept] RootView.acceptSharedInvite: グループ「\(group.name)」への参加完了")
            GroupSelectionStore.shared.selectedGroupID = group.id
            lastJoinedGroupName = group.name
            return nil
        }

        // acceptShare自体は成功しているため、ここに来るのは極めて稀(rootRecordIDが
        // 取れなかった等)。それでもタイムアウトアラートは出さず、成功として扱う
        // (バックグラウンドの同期が追いつき次第、画面には自動的に反映される)。
        print("[CKShare Accept] RootView.acceptSharedInvite: ローカルへの反映を確認できなかったが、成功として扱う(rootRecordName=\(rootRecordName ?? "nil"))")
        lastJoinedGroupName = (metadata.share[CKShare.SystemFieldKey.title] as? String) ?? String(localized: "グループ")
        return nil
    }

    /// 招待リンク・QR・合言葉から来た CKShare の URL → 招待を受ける画面
    private func handleInviteLink(_ shareURL: URL) {
        guard isSignedIn, isSetupCompleted else {
            // ログイン・初回設定のあとで、同じ招待にもどる
            pendingInviteLink = shareURL.absoluteString
            return
        }
        invitePastePromptShown = true
        joinFlow = JoinFlowRequest(start: .link(shareURL))
    }

    private func presentGroupJoinAlert(title: String, message: String) {
        groupJoinAlertTitle = title
        groupJoinAlertMessage = message
        showingGroupJoinAlert = true
    }

    /// 招待の受諾〜グループ反映の間、画面全体に薄く重ねるローディング表示。
    private var groupJoinProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.2)
                Text("グループに参加しています…")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.1, green: 0.1, blue: 0.12).opacity(0.95))
            )
        }
        .transition(.opacity)
    }
}
// MARK: - 🎬 プレビュー

#Preview("メインアプリ") {
    RootView()
        .modelContainer(for: [LaterPhoto.self, LaterGroup.self, UserProfile.self])
}



