import UIKit
import Foundation

// F-F-09 ・ F-D-11(段階9):lattag-server の 通知を 押した 時の 行き先。
//  request(申請が 来た)→ お知らせの その 人の 行(［承認する］)
//  accepted ・ invite_accepted(友だちに なった)→ その 人の プロフィール
//  dm(1対1 が 来た)→ その 人との 1対1(段階81)
//  サーバーは 通知に 相手の uid(fromUid)を 入れる。古い サーバーの 通知(fromUid なし)は 行き先なし。

enum FriendPushRouteV170: Equatable {
    case inbox(fromUID: String)
    case profile(uid: String)
    /// 段階81:DM の 通知 → その 人との 1対1
    case chat(uid: String)

    /// 通知の 中身 → 行き先(なければ nil)
    static func route(userInfo: [AnyHashable: Any]) -> FriendPushRouteV170? {
        guard let kind = userInfo["kind"] as? String, let uid = userInfo["fromUid"] as? String, !uid.isEmpty else { return nil }
        switch kind {
        case "request", "trip_invite": return .inbox(fromUID: uid)          // 段階80:Trip に 招待された → お知らせ(Trip の 行)
        case "accepted", "invite_accepted", "follow": return .profile(uid: uid)      // 段階47:フォローされた → その 人の プロフィール
        case "dm": return .chat(uid: uid)                                   // 段階81:1対1 が 来た → その 人との 1対1
        case "post": return .profile(uid: uid)                              // 段階91:友だちが のせた → その 人の プロフィール(のせた 1枚)
        case "comment", "deco": return .inbox(fromUID: uid)                // 段階91:自分の 投稿への コメント → お知らせ ・ 段階109:デコられた も 同じ
        default: return nil
        }
    }

    /// lattag-server の 人の 通知(取りなおしは 押した 時 ・ 画面に 出た 時に する。裏では 起こさない)
    static func isPersonPush(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard let kind = userInfo["kind"] as? String else { return false }
        return ["request", "accepted", "invite_accepted", "dm", "follow", "trip_invite", "post", "comment", "deco"].contains(kind)
    }
}

/// 段階81:DM の 通知の 決まり(画面を 持たない ・ テストする)
enum FriendPushRulesS81 {
    /// 通知を 押した 時、ひらいて いる 1対1 を 閉じるか(同じ 人 なら 閉じない ・ ほかの 行き先 なら 閉じる)
    static func closesChat(open: String?, route: FriendPushRouteV170?) -> Bool {
        guard let open, !open.isEmpty, let route else { return false }
        if case .chat(let uid) = route { return uid != open }
        return true
    }
    /// 押した DM の 通知の 人と、もう 1対1 を ひらいて いる
    static func isAlreadyOpen(route: FriendPushRouteV170?, openWith: String?) -> Bool {
        guard case .chat(let uid) = route, let openWith else { return false }
        return uid == openWith
    }
    /// アプリを 使って いる 間に 来た 通知を 画面の 上に 出すか:その 人との 1対1 を ひらいて いる 間の DM は 出さない(画面に もう 出る)
    static func presentsInForeground(userInfo: [AnyHashable: Any], openWith: String?) -> Bool {
        guard userInfo["kind"] as? String == "dm", let from = userInfo["fromUid"] as? String, let openWith else { return true }
        return from != openWith
    }
}

/// 押した 通知の 行き先を Home に わたす(Home が まだ ない 起動 直後は おぼえて おき、Home が ひらいたら 使う)
@MainActor
enum FriendPushInboxV170 {
    private(set) static var pending: FriendPushRouteV170?

    static func deliver(_ r: FriendPushRouteV170) {
        pending = r
        NotificationCenter.default.post(name: .friendPushOpenedV170, object: nil)
    }

    /// Home が 受けとる(1回 だけ)
    static func take() -> FriendPushRouteV170? {
        defer { pending = nil }
        return pending
    }
}

/// F-F-09:通知の 行き先を 出す 時(前の 画面が 閉じきるのを 待つ ・ 出せるまで 行き先は のこす)
enum FriendPushTimingV170 {
    static let step: TimeInterval = 0.45                 // この ファイルの ほかの 所と 同じ(閉じる 動きの 時間)
    static let maxTries = 8                              // 約 3.6秒 待って も 上に 何か ある 時は のこして、次に 前に 出た 時に もう一度
    static let activeRefreshGap: TimeInterval = 30       // 前に 出た 時の 取りなおしは 30秒に 1回 まで
    enum Step: Equatable { case show, wait, keep }

    static func next(presented: Bool, attempt: Int) -> Step {
        if !presented { return .show }
        return attempt < maxTries ? .wait : .keep
    }

    static func refreshDue(last: Date, now: Date) -> Bool { now.timeIntervalSince(last) >= activeRefreshGap }

    /// いま 何かの シート / 全画面が 出て いる(閉じる 途中も 出て いる と 数える)
    @MainActor static var somethingPresented: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for s in scenes where s.activationState != .unattached {
            for w in s.windows where w.windowLevel == .normal && !w.isHidden {
                if w.rootViewController?.presentedViewController != nil { return true }
            }
        }
        return false
    }
}

extension Notification.Name {
    /// F-F-09:友だちの 通知を 押した(行き先は FriendPushInboxV170.take())
    static let friendPushOpenedV170 = Notification.Name("friendPushOpenedV170")
    /// F-G-05:使えない 招待リンクから［@IDでさがす］
    static let openFriendSearchV170 = Notification.Name("openFriendSearchV170")
}
