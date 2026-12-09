//
//  AppDelegate.swift
//  Later 再度
//
//  グループ作成者が発行したCKShareの招待リンク(Messages/Mail/AirDropなどで共有した
//  https://www.icloud.com/share/... のURL)を別ユーザーが直接タップした際、
//  iOSはこのアプリをCloudKit共有の参加者として起動し、この委譲メソッドで
//  CKShare.Metadataを渡してくる。このアプリは単一ウィンドウ構成(明示的な
//  UIWindowSceneDelegateを持たない)ため、UIApplicationDelegate側で受け取る。

import UIKit
import CloudKit
import UserNotifications
import FirebaseAuth

/// 通知の 登録の 確認用ログ。Debug ビルドでは 常に 出す。Release でも 起動引数 `-logAPNs YES` を 付けると 出る
/// (Xcode の スキームの Run が Release の 時でも 使える)。トークンは 秘密では ないが、ログ以外には 出さない
/// Firebase の プロキシ(自動の 受けわたし)を 切って いる 時は、Auth に APNs の 結果を 手で わたす。
/// プロキシが オンの 時は Firebase が 自分で 受けとるので 二重に わたさない。
enum FirebaseProxyBridge {
    static var proxyDisabled: Bool { (Bundle.main.object(forInfoDictionaryKey: "FirebaseAppDelegateProxyEnabled") as? Bool) == false }
    static var active: Bool { proxyDisabled && FirebaseConfigurator.isConfigured }
    static func token(_ d: Data) { if active { Auth.auth().setAPNSToken(d, type: .unknown); AuthLog.say("APNs トークンを Firebase Auth に 手で わたした") } }
    static func push(_ u: [AnyHashable: Any]) -> Bool { active && Auth.auth().canHandleNotification(u) }
    static func url(_ u: URL) -> Bool { active && Auth.auth().canHandle(u) }
}

/// サインインの 流れの ログ(Debug は 常に。Release は 起動引数 `-logAuth YES`)
enum AuthLog {
    static var enabled: Bool {
        #if DEBUG
        return true
        #else
        return UserDefaults.standard.bool(forKey: "logAuth")
        #endif
    }
    static func say(_ s: String) { if enabled { print("[Auth] \(s)") } }
}

enum APNsLog {
    static var enabled: Bool {
        #if DEBUG
        return true
        #else
        return UserDefaults.standard.bool(forKey: "logAPNs")
        #endif
    }
    static func say(_ s: String) { if enabled { print("[APNs] \(s)") } }
    /// 結果の どちらも 返らない 時の 見はり(10秒 / 30秒)。前に もらった トークンが あれば それも 出す
    static var gotResult = false

    /// 実機に 入った アプリの 中の provisioning profile から aps-environment を 読んで 出す(署名が 本当に 入っているかの 確認)
    static func reportEmbeddedEntitlement() {
        guard enabled else { return }
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let a = text.range(of: "<key>aps-environment</key>") else {
            print("[APNs] 実機の アプリに aps-environment が 見つからない(embedded.mobileprovision なし / 値なし)→ Push の Capability が 署名に 入っていない")
            return
        }
        let tail = text[a.upperBound...].prefix(80)
        let v = tail.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: "\t", with: "")
        print("[APNs] 実機の アプリの profile:aps-environment 付近 = \(v.prefix(40))  / isRegistered=\(UIApplication.shared.isRegisteredForRemoteNotifications)")
    }

    /// 起動直後の 1回だけだと apsd に 届かない 場合に そなえ、アクティブに なった 時と 3秒後に もう1回 呼ぶ
    static func registerAgain(_ why: String) {
        DispatchQueue.main.async {
            UIApplication.shared.registerForRemoteNotifications()
            say("もう1回registerForRemoteNotifications()(\(why))isRegistered=\(UIApplication.shared.isRegisteredForRemoteNotifications)")
        }
    }
    static func watchdog() {
        guard enabled else { return }
        for sec in [10.0, 30.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + sec) {
                guard !gotResult else { return }
                let old = UserDefaults.standard.string(forKey: "apnsTokenHex")
                print("[APNs] \(Int(sec))秒 たっても 登録の 結果が 返らない(ネットワーク / VPN / 機内モード / APNs への 接続を 確認)。前に 保存した トークン:\(old ?? "なし")")
            }
        }
    }

    /// 通知の 許可の 状態を 理由つきで 出す(許可の ダイアログは 起動時には 出さない 作り:Friend申請・Trip の はじめてで 聞く)
    static func reportAuthorization() {
        guard enabled else { return }
        UNUserNotificationCenter.current().getNotificationSettings { st in
            let why: String
            switch st.authorizationStatus {
            case .notDetermined: why = "まだ聞いていない(起動時には聞かない。友だち申請をはじめて送る / 受ける、Tripをはじめて作る / 入る時にシートを出してから聞く)"
            case .denied: why = "拒否されている(設定 → Lattag → 通知でオンにできる)"
            case .authorized: why = "許可ずみ"
            case .provisional: why = "仮の許可"
            case .ephemeral: why = "一時的な許可"
            @unknown default: why = "不明"
            }
            print("[APNs] 通知の 許可:\(why)(トークンの 登録は 許可が なくても 行われる)")
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // GoogleService-Info.plistが無い間はFirebase Authenticationを安全にスキップする
        // (FirebaseConfigurator参照)。
        FirebaseConfigurator.configureIfPossible()
        Task { @MainActor in LattagShotSync.start() }       // 友だち写真:アップロード待ちの 列の 送りなおし(API モードだけ)
        // v72:通知 ・ リンクから 開いた 起動は オープニングの 短い 版
        if launchOptions?[.url] != nil || launchOptions?[.remoteNotification] != nil || launchOptions?[.shortcutItem] != nil { OpeningLaunch.short = true }

        // CKSubscription(グループの共有DB)からのサイレントプッシュを受け取るために必要。
        application.registerForRemoteNotifications()
        APNsLog.say("registerForRemoteNotifications()を呼んだ(起動直後)。結果は数秒以内に下に出る")
        APNsLog.reportAuthorization()
        APNsLog.watchdog()
        APNsLog.reportEmbeddedEntitlement()
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            if !APNsLog.gotResult { APNsLog.registerAgain("didBecomeActive") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if !APNsLog.gotResult { APNsLog.registerAgain("3秒後") } }

        // 撮影通知(PhotoNotificationService)のCKQuerySubscription(ユーザーに見える
        // アラート付きPush)をフォアグラウンドでもバナー表示するため、また通知タップを
        // 拾うために必要。UNUserNotificationCenterのdelegateは1つしか持てないため、確実に起動時に
        // 生きているAppDelegate自身に持たせる。
        UNUserNotificationCenter.current().delegate = self
        RecapNotifier.cancelWeekly()          // F-F-02:前の 版が 予約した 毎週の Recap 通知を 消す(もう 予約しない)
        // v111 §8-1:許可は 起動のたびには 聞かない。はじめて Friend申請を 送った / 受けた 時、
        // はじめて Trip を 作った / 入った 時に、先に Lattag の シート(NotifAskSheetV111)を 出してから 聞く。
        // (上の registerForRemoteNotifications は 許可を 聞かないので 毎回 呼んで よい)

        // 期限切れ写真の片付け(第7章)。アプリを開かなくても、iOSのバックグラウンド更新の
        // タイミングで定期的に実行されるようにする(BGTaskSchedulerの要件上、起動完了前に登録する)。
        BackgroundMaintenance.register()
        BackgroundMaintenance.schedule()

        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // v129 D:いま ひらいて いる Trip の 部屋の チャット通知は 出さない
        let userInfo = notification.request.content.userInfo
        // F-F-09:人の 通知は 裏で アプリを 起こさない(content-available なし)。画面に 出た 時に 取りなおす
        if SocialBackend.isAPI, FriendPushRouteV170.isPersonPush(userInfo) { Task { @MainActor in await FriendFeedStore.shared.refresh("通知が来た") } }
        if SocialBackend.isAPI, userInfo["kind"] as? String == "dm" { Task { @MainActor in await DirectMessageInbox.shared.refresh() } }      // 段階81:吹き出しの 点
        DispatchQueue.main.async {
            // 段階81:その 人との 1対1 を ひらいて いる 間の DM は 上に 出さない(画面に 5秒 以内に 出る)
            if TripChatPushRules.shouldPresentInForeground(userInfo: userInfo, openRoom: GroupChatStore.shared.openRoom),
               FriendPushRulesS81.presentsInForeground(userInfo: userInfo, openWith: DirectMessages.openWith) {
                completionHandler([.banner, .sound, .badge])
            } else {
                completionHandler([])
            }
        }
    }

    // 通知タップ時。撮影通知(PhotoNotificationService)は、タップした瞬間に該当
    // グループへ遷移させたいためGroupSelectionStoreを直接更新する。
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        handlePhotoNotificationTapIfNeeded(userInfo: userInfo)
        // v23:チャットの 通知(端末で 出した ローカル通知)→ その 部屋を ひらく
        if let raw = userInfo["chatGroup"] as? String, let groupID = UUID(uuidString: raw) {
            Task { @MainActor in NotificationCenter.default.post(name: .chatNotificationTapped, object: groupID) }
        } else if let groupID = TripChatPushRules.groupID(fromPush: userInfo) {
            // v129 D:Worker の Trip チャット通知(tripId つき)→ その 部屋を ひらく
            Task { @MainActor in NotificationCenter.default.post(name: .chatNotificationTapped, object: groupID) }
        } else if SocialBackend.isAPI, FriendPushRouteV170.isPersonPush(userInfo) {
            // F-F-09:押した 時に 取りなおし、申請 → お知らせの その 行 / 友だちに なった → その 人の プロフィール
            let route = FriendPushRouteV170.route(userInfo: userInfo)
            Task { @MainActor in
                if let route { FriendPushInboxV170.deliver(route) }
                await FriendFeedStore.shared.refresh("通知を押した")
            }
        }
        completionHandler()
    }

    /// 撮影通知(PhotoNotificationService)をタップした場合、desiredKeysでペイロードへ
    /// 含めておいたgroupIDStringから遷移先グループを特定する。SwiftDataへ問い合わせず
    /// ペイロードだけから解決できるため、AppDelegateはModelContextを持たなくてよい。
    private func handlePhotoNotificationTapIfNeeded(userInfo: [AnyHashable: Any]) {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification,
              notification.subscriptionID?.hasPrefix("photocaptured-") == true,
              let groupIDString = notification.recordFields?["groupIDString"] as? String,
              let groupID = UUID(uuidString: groupIDString) else { return }

        Task { @MainActor in
            GroupSelectionStore.shared.selectedGroupID = groupID
            NotificationCenter.default.post(name: .photoNotificationTapped, object: nil)
        }
    }

    // 後方互換のため残す。SwiftUIのシーンベースライフサイクルではiOSは基本的に
    // windowScene(_:userDidAcceptCloudKitShareWith:)(SceneDelegate側)を呼ぶため、
    // 実際の受け口はSceneDelegateに寄せている。
    /// F-G-01:裏で 送って いた 写真の 1歩が 終わった 時、システムが アプリを 裏で 起こす(次の 歩みを わたして から 返す)
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        guard identifier == LattagBackgroundUpload.identifier else { completionHandler(); return }
        LattagBackgroundUpload.shared.attach(systemCompletion: completionHandler)
    }

    func application(_ application: UIApplication, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        print("[CKShare Accept] application(_:userDidAcceptCloudKitShareWith:) 受信(AppDelegate経路, 後方互換)")
        Task { @MainActor in
            ShareInviteInbox.shared.receive(cloudKitShareMetadata)
        }
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    // v108 (2):APNs の 端末トークン。Worker に 登録するのは 切りかえの スイッチが オンの とき(LaterApp)
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        APNsLog.gotResult = true
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(hex, forKey: "apnsTokenHex")
        FirebaseProxyBridge.token(deviceToken)
        APNsLog.say("device token: \(hex)")      // サーバーの 通知テスト(lattag-server の /admin/push-test)に 使う
        if SocialBackend.isAPI { Task { await LattagAccount.registerDevice() } }        // lattag-server(Debug = development ・ Release = production)
        else if SocialFlag.useWorker { Task { await SocialClient.registerDevice(tokenHex: hex) } }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        APNsLog.gotResult = true
        APNsLog.say("登録に失敗:\(error.localizedDescription)(実機か? Push NotificationsのCapability・署名・ネットワークを確認)")
    }

    /// CKSubscriptionによるプッシュを受けて、CloudKitManagerに即座にfetchさせる。
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        if FirebaseProxyBridge.push(userInfo) { return .noData }   // Firebase Auth 自身の 確認用 プッシュ
        // v108 (2):Worker からの 通知(`kind` つき)→ 裏で Friendを 反映
        // v129 D:Trip の チャット通知 → 裏で 同期(メッセージを 先に 取りこむ)
        if TripChatPushRules.groupID(fromPush: userInfo) != nil {
            await CloudKitManager.current?.handleRemoteNotification()
            return .newData
        }
        if SocialBackend.isAPI, userInfo["kind"] != nil {          // lattag-server の 通知(申請が 来た・Friend に なった・招待から Friend)→ 取りなおす
            await FriendFeedStore.shared.refresh("通知")
            return .newData
        }
        if SocialFlag.useWorker, userInfo["kind"] != nil {
            await FriendRequestBridgeV108.handlePush()
            return .newData
        }
        // v108 つなぎ:Friend申請の 通知 → 裏で 同期(A → B の Friendship を すぐ つくる)
        if let n = CKNotification(fromRemoteNotificationDictionary: userInfo), FriendRequestBridgeV108.isBridgeNotification(subscriptionID: n.subscriptionID) {
            await FriendRequestBridgeV108.handlePush()
            return .newData
        }
        await CloudKitManager.current?.handleRemoteNotification()
        return .newData
    }
}

extension Notification.Name {
    /// v23:チャットの 通知を タップした(object = グループの UUID)
    static let chatNotificationTapped = Notification.Name("chatNotificationTapped")
    /// 撮影通知(PhotoNotificationService)をタップした時に発行される。MainTabViewが
    /// これを監視してHomeタブへ切り替える。GroupSelectionStore.selectedGroupIDの更新は
    /// この通知より前に完了している。
    static let photoNotificationTapped = Notification.Name("photoNotificationTapped")
    /// World画面(モーダル)のボトムナビでプロフィールアイコンをタップした時に発行される。
    /// World自身はモーダルを閉じるだけで、MainTabViewがこれを監視してプロフィールタブへ
    /// 切り替える(World側からは選択中タブの状態を直接操作できないため)。
    static let switchToProfileTabRequested = Notification.Name("switchToProfileTabRequested")
}
