import SwiftUI
import UIKit
import UserNotifications

// MARK: - 許可の 状態 ・ 6つの スイッチ(v111 §8)

enum NotifPermission {
    case unset, on, off
    static func current() async -> NotifPermission {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        switch s.authorizationStatus {
        case .notDetermined: return .unset
        case .denied: return .off
        default: return .on
        }
    }
}

/// lattag-server の `/v1/prefs` と 同じ 7つ(名前も そろえる)。「9:00 ひらいた」「ラストコール」は 端末の ローカル通知で 同じ 値を 使う。
/// F-G-02:サーバーは 送る 前に 種類ごとの オフを 見る(request → friend_request・accepted / invite_accepted → friend_accepted・dm → dm)
struct NotifPrefs: Codable, Equatable {
    var friend_request = true
    var friend_accepted = true
    var dm = true
    /// 段階47:新しい フォロワー(公開垢 ・ push の follow)。古い サーバーは 返さない(初期 true)
    var new_follower = true
    /// 段階91:友だちの 投稿 ・ コメント ・ ステッカー(push の post / comment / sticker)。古い サーバーは 返さない(初期 true)
    var friend_post = true
    var trip_invite = true
    var trip_chat = true
    var opened = true
    var lastcall = false

    init() {}
    /// 前の 版で 保存した 値(dm が ない)も 読める。ない キーは 初期値
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = NotifPrefs()
        friend_request = try c.decodeIfPresent(Bool.self, forKey: .friend_request) ?? d.friend_request
        friend_accepted = try c.decodeIfPresent(Bool.self, forKey: .friend_accepted) ?? d.friend_accepted
        dm = try c.decodeIfPresent(Bool.self, forKey: .dm) ?? d.dm
        new_follower = try c.decodeIfPresent(Bool.self, forKey: .new_follower) ?? d.new_follower
        friend_post = try c.decodeIfPresent(Bool.self, forKey: .friend_post) ?? d.friend_post
        trip_invite = try c.decodeIfPresent(Bool.self, forKey: .trip_invite) ?? d.trip_invite
        trip_chat = try c.decodeIfPresent(Bool.self, forKey: .trip_chat) ?? d.trip_chat
        opened = try c.decodeIfPresent(Bool.self, forKey: .opened) ?? d.opened
        lastcall = try c.decodeIfPresent(Bool.self, forKey: .lastcall) ?? d.lastcall
    }
}

/// F-G-02:どの スイッチが 本当に 効くか。端末の 2つ(9:00・ラストコール)は いつも。
/// 申請・承認・メッセージは lattag-server が 送る 前に 見るので、API の 時だけ。Trip の 招待・チャットは サーバーが 送らない(CloudKit)ので 出さない
enum NotifSwitchRulesV170 {
    enum Row: CaseIterable { case friendRequest, friendAccepted, dm, newFollower, friendPost, tripInvite, tripChat, opened, lastcall }
    /// 段階51:DM が 閉じて いる 間(DirectMessages.isEnabled == false)は「メッセージ」の スイッチを 出さない(とどかない 機能の 設定を 見せない)
    static func visibleRows(isAPI: Bool, dmEnabled: Bool = DirectMessages.isEnabled) -> [Row] {
        guard isAPI else { return [.opened, .lastcall] }
        return dmEnabled ? [.friendRequest, .friendAccepted, .dm, .newFollower, .friendPost, .opened, .lastcall] : [.friendRequest, .friendAccepted, .newFollower, .friendPost, .opened, .lastcall]
    }
    /// 設定 › 通知 の 行の 説明。出す スイッチと そろえる(DM が 閉じて いる 間は「メッセージ」と 言わない)
    static func settingsSubtitle(isAPI: Bool, dmEnabled: Bool = DirectMessages.isEnabled) -> String {
        guard isAPI else { return String(localized: "9:00と、ラストコール") }
        return dmEnabled ? String(localized: "9:00と、申請・メッセージ") : LTCopy.s51SettingsNotifSub
    }
    /// サーバーの 値を 受けとった 時:一度も 保存されて いない(updatedAt == nil)なら 端末の 値を 上げる。保存ずみなら サーバーの 値を 使う
    /// localPending(端末の 変更が まだ 届いて いない)の 時も 端末の 値を 上げる(サーバーの 古い「オン」で もどさない)
    enum Merge: Equatable { case pushLocal, adoptRemote }
    static func merge(remoteUpdatedAt: String?, localPending: Bool = false) -> Merge { (remoteUpdatedAt == nil || localPending) ? .pushLocal : .adoptRemote }
}

enum NotifPrefsStore {
    private static let key = "notifPrefsV111"
    static func load() -> NotifPrefs {
        guard let d = UserDefaults.standard.data(forKey: key), let p = try? JSONDecoder().decode(NotifPrefs.self, from: d) else { return NotifPrefs() }
        return p
    }
    static func save(_ p: NotifPrefs) {
        if let d = try? JSONEncoder().encode(p) { UserDefaults.standard.set(d, forKey: key) }
    }

    // F-G-02:サーバーに まだ 届いて いない 端末の 変更(届くまで reconcile は サーバーの 値で 上書きしない・次の 機会に また 送る)
    private static let pendingKey = "notifPrefsPendingV170"
    /// 0 = 届いて いない 変更は ない。端末で 変えるたびに 1つ ふえる(古い 送信の 成功で 新しい 変更を 消さない)
    static var pendingGeneration: Int { UserDefaults.standard.integer(forKey: pendingKey) }
    static var hasPending: Bool { pendingGeneration > 0 }
    /// 端末で 変えた:保存して「まだ 届いて いない」に する。返す 値は この 変更の 番号
    @discardableResult static func saveLocalChange(_ p: NotifPrefs) -> Int {
        save(p)
        let g = pendingGeneration + 1
        UserDefaults.standard.set(g, forKey: pendingKey)
        return g
    }
    /// 送れた:その 後に 変更が なければ「届いた」に する
    static func markUploaded(generation g: Int) {
        if pendingGeneration == g { UserDefaults.standard.set(0, forKey: pendingKey) }
    }

    /// 端末で 出す 2つ(朝 9:00 ・ ラストコール)を スイッチの とおりに そろえる(許可が ある 時だけ)。
    /// 段階7:1日ずつ 7日 ぶん 作りなおす(NotifScheduleV170)
    static func applyLocal(_ p: NotifPrefs) async {
        guard await NotifPermission.current() == .on else { return }
        await NotifScheduleV170.refresh(prefs: p)
    }
}

/// ラストコール:23:50(端末の ローカル通知 ・ 初期 オフ)。段階7:その 日 まだ 撮って いない 日だけ、1日ずつ 予約(NotifScheduleV170)
enum LastCallNotification {
    static let identifier = "later.lastcall"
    static func cancel() { Task { await NotifScheduleV170.remove(prefixes: [NotifScheduleV170.lastCallPrefix], plain: [identifier]) } }
    static func schedule() async { await NotifScheduleV170.refresh() }
}

extension SocialClient {
    /// F-G-02:lattag-server の `/v1/prefs`(API の 時だけ。古い later-social には 送らない)。updatedAt は 一度も 保存して いなければ nil
    static func fetchPrefs() async -> (prefs: NotifPrefs, updatedAt: String?)? {
        guard SocialBackend.isAPI, let d = try? await LattagAPI.call("GET", "/v1/prefs"), let p = try? JSONDecoder().decode(NotifPrefs.self, from: d) else { return nil }
        struct T: Decodable { let updatedAt: String? }
        return (p, (try? JSONDecoder().decode(T.self, from: d))?.updatedAt)
    }
    @discardableResult static func savePrefs(_ p: NotifPrefs) async -> Bool {
        guard SocialBackend.isAPI, let d = try? JSONEncoder().encode(p), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return false }
        return (try? await LattagAPI.call("PUT", "/v1/prefs", json: o)) != nil
    }
    /// サーバーと そろえる(設定を ひらいた 時・端末を 登録した 時)。サーバーに まだ 無ければ 端末の 値を 上げる(上書きしない)
    @discardableResult static func reconcilePrefs() async -> NotifPrefs? {
        guard SocialBackend.isAPI else { return nil }
        // 端末に 届いて いない 変更が あれば、サーバーの 値を 見ずに 端末の 値を 送る(ユーザーの オフを もどさない)
        if NotifPrefsStore.hasPending { return await uploadLocalPrefs() }
        guard let r = await fetchPrefs() else { return nil }
        switch NotifSwitchRulesV170.merge(remoteUpdatedAt: r.updatedAt, localPending: NotifPrefsStore.hasPending) {
        case .pushLocal:
            return await uploadLocalPrefs()
        case .adoptRemote:
            NotifPrefsStore.save(r.prefs)
            await NotifPrefsStore.applyLocal(r.prefs)
            return r.prefs
        }
    }
    /// 端末の 値を 送る。送れたら「届いた」に(その あいだに 変わって いれば のこす)
    @discardableResult static func uploadLocalPrefs() async -> NotifPrefs {
        let g = NotifPrefsStore.pendingGeneration
        let local = NotifPrefsStore.load()
        if await savePrefs(local) { NotifPrefsStore.markUploaded(generation: g) }
        return local
    }
    /// テスト通知。lattag-server には テストの 送信が ない ので、API の 時は 端末の 通知(今 ある 道)。古い Worker の 時だけ APNs。戻り値は 画面に 出す ひとこと。
    static func sendTestPush() async -> String {
        if SocialFlag.useWorker && !SocialBackend.isAPI {
            guard let d = try? await call("POST", "/v1/push/test"), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return String(localized: "送れませんでした・もう一度") }
            if (o["sent"] as? Int ?? 0) > 0 { return String(localized: "送りました・すぐ届きます") }
            let reason = (o["reasons"] as? [String])?.first ?? (o["reason"] as? String) ?? ""
            return reason == "no_device" ? String(localized: "このiPhoneがまだ登録されていません") : String(localized: "届きませんでした(\(reason))")
        }
        let content = UNMutableNotificationContent()
        content.title = "Lattag"; content.body = String(localized: "テスト通知です。届いています"); content.sound = .default
        let req = UNNotificationRequest(identifier: "later.test.local", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
        try? await UNUserNotificationCenter.current().add(req)
        return String(localized: "このiPhoneに送りました")
    }
}

/// F-G-07:設定 › お知らせ の 決まり(画面から 切りはなして テスト)
enum NotifSettingsRulesV170 {
    /// スイッチの 列は 許可が ある 時 だけ
    static func showsSwitches(_ p: NotifPermission) -> Bool { p == .on }
}

// MARK: - 許可を 聞く タイミング(§8-1)

enum NotifAskWhy: String, Identifiable, Hashable {
    /// F-A-12:招待を 送った(共有で 送れた ・ QR を 閉じた ・ LINE から もどった)
    case friend, trip, invite
    var id: String { rawValue }
    var line: String {
        switch self {
        case .friend: return LTCopy.notifAskFriendLine
        case .trip: return LTCopy.notifAskTripLine
        case .invite: return LTCopy.notifAskInviteLine
        }
    }
    var sub: String {
        switch self {
        case .friend: return LTCopy.notifAskFriendSub
        case .trip: return LTCopy.notifAskTripSub
        case .invite: return LTCopy.notifAskInviteSub
        }
    }
}

extension Notification.Name { static let notifAskTrigger = Notification.Name("notifAskTrigger") }

/// 通知の おすすめ(F-A-10 ・ F-A-11 ・ F-A-12)。出すのは 起動の 時の 順番待ち(LaunchPromptQueueV170)。
/// 自動で 出すのは 理由ごとに 1回 まで(出した 時に 書く)。「あとで」(下に 引いて 閉じた 時も)から 7日は どの 理由でも 出さない。
@MainActor @Observable
final class NotifAskCenter {
    static let shared = NotifAskCenter()
    /// 「オンにする」を 押した(閉じた 時に「あとで」と 書かない)
    var answered = false
    private let laterKey = "notifAskLaterAt"
    private func askedKey(_ why: NotifAskWhy) -> String { "notifAsked.\(why.rawValue)" }
    /// F-A-12:LINE へ 招待を 送りに 出た(もどった 時に 1回 聞く)
    private let handOffKey = "notifAskInviteHandOff"

    /// はじめて Friend申請を 送った / 受けた 時、はじめて Trip を 作った / 入った 時、招待を 送った 時。
    func trigger(_ why: NotifAskWhy) async {
        guard mayAsk(why) else { return }
        #if DEBUG
        let unset = UserDefaults.standard.bool(forKey: "debugNotifUnset") ? true : await NotifPermission.current() == .unset   // UI テスト:許可を まだ 聞いて いない 事に する
        #else
        let unset = await NotifPermission.current() == .unset
        #endif
        guard unset else { return }
        LaunchPromptQueueV170.shared.request(.notif(why))
    }
    /// 理由ごとに 1回 ・「あとで」から 7日(許可の 状態は trigger が 見る)
    func mayAsk(_ why: NotifAskWhy) -> Bool {
        NotifAskRulesV170.mayAsk(alreadyAsked: UserDefaults.standard.bool(forKey: askedKey(why)),
                                 laterAt: UserDefaults.standard.object(forKey: laterKey) as? Date)
    }
    /// 本当に 出した(この 理由では もう 自動で 出さない)
    func presented(_ why: NotifAskWhy) { UserDefaults.standard.set(true, forKey: askedKey(why)) }
    func later() { UserDefaults.standard.set(Date(), forKey: laterKey) }

    /// 許可を 聞く。許可 = 成功(success)・ことわった = soft と「設定からいつでもオンにできます」の 1行(初回設定と 同じ)
    @discardableResult func accept(feedback: LTToastAction? = nil) async -> DailyOpenNotification.AuthorizationResult {
        let r = await DailyOpenNotification.requestAuthorization(timeout: 20)
        if r == .granted {
            Haptics.play(.success)
            UIApplication.shared.registerForRemoteNotifications()
            await NotifPrefsStore.applyLocal(NotifPrefsStore.load())
            if let hex = UserDefaults.standard.string(forKey: "apnsTokenHex"), SocialFlag.useWorker { await SocialClient.registerDevice(tokenHex: hex) }
        } else if r == .denied {
            Haptics.play(.soft)
            feedback?(LTCopy.notifDeniedHint)
        }
        return r
    }

    /// F-A-12:LINE を ひらいて 招待を 送りに 出た
    func noteInviteHandOff() { UserDefaults.standard.set(true, forKey: handOffKey) }
    /// アプリに もどった:LINE へ 出て いたら 1回 聞く
    func resumeAfterHandOff() {
        guard UserDefaults.standard.bool(forKey: handOffKey) else { return }
        UserDefaults.standard.removeObject(forKey: handOffKey)
        Task { await trigger(.invite) }
    }

    static func post(_ why: NotifAskWhy) { NotificationCenter.default.post(name: .notifAskTrigger, object: why.rawValue) }
    /// F-A-12:招待を 送れた(共有で 送れた ・ QR を 閉じた)
    static func inviteSent() { post(.invite) }
}

/// F-D-18:招待の 共有シートが 閉じた 時の ひとこと。送れた(completed == true)時 だけ 1回。やめた 時は 何も 出さない
/// (Home の 舞台は 変えない。フィルムの バーに 印を のこすかは 質問5 の 答えまで 作らない)
enum InviteSentRulesV21 {
    static func toast(completed: Bool) -> String? { completed ? LTCopy.inviteSentToast : nil }
}

// MARK: - 許可の 前の シート(§8-2)

struct NotifAskSheetV111: View {
    let why: NotifAskWhy
    var onOK: () -> Void
    var onLater: () -> Void
    @State private var swing = false

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "bell.fill").font(.system(size: 34, weight: .bold)).foregroundStyle(Color(hex: "111113"))
                    .frame(width: 76, height: 76).background(PopColor.pink, in: Circle()).overlay(Circle().strokeBorder(.white, lineWidth: 3))
                    .rotationEffect(.degrees(swing ? 12 : -12), anchor: .top)
                Text("1").font(.system(size: 13, weight: .black)).foregroundStyle(Color(hex: "111113")).frame(width: 24, height: 24)
                    .background(PopColor.sun, in: Circle()).overlay(Circle().strokeBorder(.white, lineWidth: 2)).offset(x: 4, y: -2)
            }.padding(.top, 28)
            HStack(spacing: 10) {
                Image("AppIconShare").resizable().scaledToFit().frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 38 * 0.224, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Lattag").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                    Text(LTCopy.friendBecame(name: String(localized: "ようこ"))).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8)   // 見本:本物の 通知と 同じ 文
                }
                Spacer(minLength: 0)
                Text("いま").font(.system(size: 12, weight: .medium)).foregroundStyle(LTColor.ink2)
            }
            .padding(12).background(Color(hex: "2A2A2E"), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 20).accessibilityHidden(true)
            Text(why.line).font(.system(size: 24, weight: .black)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 4)
            Text(why.sub).font(.system(size: 14, weight: .semibold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
                .padding(.bottom, 6)   // F-A-11:シートは 中身の 高さ(Spacer で のばさない)
            PopButton(title: String(localized: "オンにする"), kind: .lime) { onOK() }.padding(.horizontal, 20)
            Button { Haptics.play(.tick); onLater() } label: {
                Text("あとで").font(.system(size: 15, weight: .bold)).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity).frame(height: 44)
            }.buttonStyle(.ltPlain).padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity)
        .background(Color(hex: "151517").ignoresSafeArea())
        .loopWhileVisible(.easeInOut(duration: 0.5), autoreverses: true, value: $swing)
        .onAppear { Haptics.play(.pop) }
    }
}

// MARK: - 設定 › お知らせ(§8-3)

struct NotifSettingsV111View: View {
    var onClose: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var perm: NotifPermission = .unset
    @State private var prefs = NotifPrefsStore.load()
    @State private var toast = LTToastCenter()          // 段階59:知らせは 共通の トースト
    @State private var busy = false
    @State private var localEdits = 0
    /// F-G-07:iOS の ダイアログで 断った 直後(カードの 下に 1行)
    @State private var denied = false

    /// F-G-02:効く スイッチだけ 出す(NotifSwitchRulesV170)。文は 表から(F-Z-05)
    private var rows: [(WritableKeyPath<NotifPrefs, Bool>, String, String)] {
        NotifSwitchRulesV170.visibleRows(isAPI: SocialBackend.isAPI).map { r in
            switch r {
            case .friendRequest: return (\.friend_request, LTCopy.friendRequests, String(localized: "だれかが申請した時"))
            case .friendAccepted: return (\.friend_accepted, String(localized: "\(LTCopy.wordFriend)になった"), String(localized: "相手が承認した時"))
            case .dm: return (\.dm, String(localized: "メッセージ"), String(localized: "友だちから届いた時"))
            case .newFollower: return (\.new_follower, LTCopy.publicPrefNewFollower, LTCopy.publicPrefNewFollowerSub)      // 段階47
            case .friendPost: return (\.friend_post, LTCopy.s91NotifFriendPost, LTCopy.s91NotifFriendPostSub)                // 段階91
            case .tripInvite: return (\.trip_invite, String(localized: "Tripの招待"), String(localized: "Tripによばれた時"))
            case .tripChat: return (\.trip_chat, String(localized: "Tripのチャット"), String(localized: "みんなが書いた時"))
            case .opened: return (\.opened, LTCopy.notifSettingMorningTitle, LTCopy.notifSettingMorningSub)     // 段階7:本当の 送り方(きのう 撮った 日だけ)
            case .lastcall: return (\.lastcall, LTCopy.notifLastCallTitle, LTCopy.notifSettingLastCallSub)
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 段階59:シートの 頭は 部品(題は 設定の 行と 同じ「通知」・ とじるは 右上)
            LTSheetHeader(title: LTCopy.s59NotifTitle, onClose: onClose)
            // 中身の 高さの シート(CLAUDE v104):スクロールは ltSheet() の 側(入りきらない 時 だけ)
            VStack(spacing: 16) {
                permCard
                // F-G-07:許可が ない 時は スイッチの 列を 出さない(オンに 見えて 届かない を なくす)。上の カード だけ
                if NotifSettingsRulesV170.showsSwitches(perm) {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                            toggle(r.0, r.1, r.2)
                            if i < rows.count - 1 { Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, 16) }
                        }
                    }
                    .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
                }
                Text(LTCopy.s59NotifFootnote)
                    .font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
            }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .ltToastHost(.underBar, center: toast)
        .environment(\.colorScheme, .dark)
        .task {                                                                              // F-G-02:lattag-server と そろえる
            await refresh()
            let edits = localEdits
            if let p = await SocialClient.reconcilePrefs(), localEdits == edits { prefs = p }  // とちゅうで 押した スイッチは 上書きしない
        }
        .onChange(of: scenePhase) { _, p in if p == .active { Task { await refresh() } } }
    }

    private var permCard: some View {
        let c = NotifSettingsRulesS59.card(perm)
        return VStack(spacing: 12) {
            HStack(spacing: 14) {
                // 段階59:ベルの 丸は surface3 + 白(ピンクは お知らせの 数の 丸 だけ)
                Image(systemName: perm == .off ? "bell.slash.fill" : "bell.fill").font(LTFont.fixed(22, weight: .bold)).foregroundStyle(LTColor.ink)
                    .frame(width: 52, height: 52).background(LTColor.surface3, in: Circle()).overlay(Circle().strokeBorder(LTColor.hairline2, lineWidth: 1))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.title).font(LTFont.ui(19, weight: .heavy)).foregroundStyle(LTColor.ink)
                    Text(c.body).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            // 段階59:主ボタンは 部品(オンに する ・ 設定を ひらく = ライム 1つ / テスト通知 = 灰)
            PrimaryButton(title: c.button, kind: c.primary ? .lime : .gray, haptic: .tap) { Task { await permAction() } }
                .disabled(busy).accessibilityIdentifier("notif.permission")
            if denied, perm == .off {
                Text(LTCopy.notifDeniedHint).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
    }

    private func toggle(_ kp: WritableKeyPath<NotifPrefs, Bool>, _ title: String, _ sub: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) { Text(title).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink); Text(sub).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2) }
            Spacer()
            Toggle(title, isOn: Binding(get: { prefs[keyPath: kp] }, set: { v in
                guard perm == .on else { LTHaptics.play(.warning); toast.show(LTCopy.s59NotifNeedPermission, kind: .error); return }
                Haptics.play(.click); prefs[keyPath: kp] = v; commit()
            })).labelsHidden().toggleStyle(V87Toggle())
        }.padding(.horizontal, 16).frame(minHeight: 64)
    }

    /// F-G-02:端末に 保存 → サーバーへ。送れなければ「まだ 届いて いない」の まま のこし(次に 設定を ひらいた 時・端末の 登録の 時に 送る)、1行で 知らせる
    private func commit() {
        let p = prefs
        localEdits += 1
        let g = NotifPrefsStore.saveLocalChange(p)
        Task {
            await NotifPrefsStore.applyLocal(p)
            guard SocialBackend.isAPI else { return }
            if await SocialClient.savePrefs(p) { NotifPrefsStore.markUploaded(generation: g) }
            else { toast.show(LTCopy.s59NotifSaveFailed, kind: .error) }
        }
    }

    private func refresh() async { perm = await NotifPermission.current() }

    private func permAction() async {
        busy = true; defer { busy = false }
        switch perm {
        case .unset:
            let r = await DailyOpenNotification.requestAuthorization(timeout: 20)
            await refresh()
            if r == .denied {                                                                   // F-G-07:断った 直後は 直す 道を 1行 出して 読む
                denied = true
                AccessibilityNotification.Announcement(LTCopy.notifDeniedHint).post()
            }
            if r == .granted {
                UIApplication.shared.registerForRemoteNotifications()
                await NotifPrefsStore.applyLocal(prefs)
                if let hex = UserDefaults.standard.string(forKey: "apnsTokenHex"), SocialFlag.useWorker { await SocialClient.registerDevice(tokenHex: hex) }
            }
        case .on:
            toast.show(await SocialClient.sendTestPush())
        case .off:
            if let u = URL(string: UIApplication.openNotificationSettingsURLString) { await UIApplication.shared.open(u) }
        }
    }

}

/// 段階59:通知の 設定の カード(題 ・ 1行 ・ ボタン)。題は 設定の 行と 同じ「通知」で 言う
enum NotifSettingsRulesS59 {
    struct Card: Equatable { let title: String; let body: String; let button: String; let primary: Bool }
    static func card(_ perm: NotifPermission) -> Card {
        switch perm {
        case .unset: return Card(title: LTCopy.s59NotifOffTitle, body: LTCopy.s59NotifOffBody, button: LTCopy.s59NotifTurnOn, primary: true)
        case .on: return Card(title: LTCopy.s59NotifOnTitle, body: LTCopy.s59NotifOnBody, button: LTCopy.s59NotifTest, primary: false)
        case .off: return Card(title: LTCopy.s59NotifOffTitle, body: LTCopy.s59NotifBlockedBody, button: LTCopy.s59NotifOpenSettings, primary: true)
        }
    }
}
