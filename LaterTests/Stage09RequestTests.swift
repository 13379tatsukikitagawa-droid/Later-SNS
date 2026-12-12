import Testing
import Foundation
@testable import Later_再度

// 段階9(申請・承認・つながった瞬間):F-D-08 ・ F-D-10 ・ F-D-11 ・ F-D-15 ・ F-F-09 ・ F-G-05

/// F-D-08:断るは 4秒 もどせて、もどされなければ そこで はじめて 送る
@MainActor
struct Stage09DeclineUndoTests {
    @Test("断る:4秒の あとで 1回 だけ 送る(成功で true)")
    func declineSendsAfterWindow() async {
        let u = DeclineUndoV170()
        var waited: [TimeInterval] = []
        u.wait = { waited.append($0) }
        var sent = 0
        let r = await u.decline("a") { sent += 1; return true }
        #expect(r == true)
        #expect(sent == 1)
        #expect(waited == [DeclineUndoV170.window])
        #expect(DeclineUndoV170.window == 4)
        #expect(!u.isDeclining("a"))
    }

    @Test("断る:もどせる 間に［元にもどす］→ 送らない")
    func undoCancelsSend() async {
        let u = DeclineUndoV170()
        u.wait = { _ in #expect(u.canUndo("a")); #expect(u.undo("a")) }      // 4秒の 間に 押した
        var sent = 0
        let r = await u.decline("a") { sent += 1; return true }
        #expect(r == nil)
        #expect(sent == 0)
        #expect(!u.isDeclining("a"))
    }

    @Test("断る:送って いる 間は もどせない ・ 2回目は 送らない")
    func noUndoWhileSending() async {
        let u = DeclineUndoV170()
        u.wait = { _ in }
        var sent = 0
        let r = await u.decline("a") {
            #expect(u.isDeclining("a")); #expect(!u.canUndo("a")); #expect(!u.undo("a"))
            #expect(await u.decline("a") { sent += 100; return true } == nil)   // 2回目
            sent += 1; return true
        }
        #expect(r == true)
        #expect(sent == 1)
    }

    @Test("断る:送れなかったら false(行は 元に もどる)")
    func failureRestores() async {
        let u = DeclineUndoV170()
        u.wait = { _ in }
        let r = await u.decline("a") { false }
        #expect(r == false)
        #expect(!u.isDeclining("a"))
        #expect(!u.canUndo("a"))
    }

    @Test("ほかの 行の［元にもどす］は べつ")
    func rowsAreIndependent() async {
        let u = DeclineUndoV170()
        u.wait = { _ in #expect(!u.undo("b")) }
        let r = await u.decline("a") { true }
        #expect(r == true)
    }
}

/// F-D-08 ・ F-D-10 ・ F-G-05:言葉(表から 出す ・ 使わない 言葉なし ・ わかち書き なし)
struct Stage09CopyTests {
    @Test("申請の 行の 言葉")
    func requestRowCopy() {
        #expect(LTCopy.actionApprove == "追加")          // 2026-12-12:来た リクエストへの 返事も「追加」(BeReal 型)
        #expect(LTCopy.actionDecline == "断る")
        #expect(LTCopy.actionUndo == "元にもどす")
        #expect(LTCopy.friendRequestDeclineNote == "相手には知らされません")
    }

    @Test("招待リンクの 言葉は v170 どおり")
    func inviteCopy() {
        #expect(InviteLinkRulesV170.how(story: false, name: "たつき") == "追加すると、たつきにリクエストが届きます。\nたつきも追加したら友だちです")   // 段階79:LINE ・ QR も 申請
        #expect(InviteLinkRulesV170.how(story: true, name: "たつき") == "追加すると、たつきにリクエストが届きます。\nたつきも追加したら友だちです")
        #expect(InviteLinkRulesV170.button(story: true) == "追加")
        #expect(InviteLinkRulesV170.button(story: false) == "追加")
        #expect(LTCopy.inviteLinkRequested(name: "たつき") == "たつきにリクエストを送りました")
        #expect(LTCopy.joinedLine(name: "たつき") == "たつきの写真は、投稿した時から見られる")
        #expect(LTCopy.friendBecame(name: "たつき") == "たつきと友だちになりました")
        #expect(LTCopy.inviteLinkUnusable == "このリンクは使えません")
        #expect(LTCopy.inviteLinkOwn == "これはあなたのリンクです")
        #expect(LTCopy.actionSearchByID == "@IDでさがす")
        #expect(LTCopy.actionStart == "はじめる")
    }

    @Test("段階9の 文に 使わない 言葉 ・ 空白が ない")
    func noBannedWords() {
        let texts = [LTCopy.actionUndo, LTCopy.actionStart, LTCopy.actionClose, LTCopy.actionRetry, LTCopy.actionSearchByID,
                     LTCopy.friendRequestDeclineNote, LTCopy.friendRequestDeclineUndoA11y(name: "な"), LTCopy.friendBecameShort,
                     LTCopy.inviteLinkJoin, LTCopy.inviteLinkHowDirect, LTCopy.inviteLinkHowStory(name: "な"), LTCopy.inviteLinkRequested(name: "な"),
                     LTCopy.inviteLinkRequestedSub, LTCopy.inviteLinkUnusable, LTCopy.inviteLinkOwn, LTCopy.inviteLinkLimited, LTCopy.inviteLinkFailed,
                     LTCopy.joinedLine(name: "な")]
        for t in texts {
            for banned in ["Friend", "なかま", "申請", "こま"] { #expect(!t.contains(banned), "\(t)") }
            #expect(!t.contains(" ") && !t.contains("　"), "\(t)")
        }
    }
}

/// F-D-10 ・ F-D-11 ・ F-G-05:招待リンクの 決まり
struct Stage09InviteLinkTests {
    @Test("自分の リンクは プレビューの @ID で 見分ける")
    func ownLink() {
        #expect(InviteLinkRulesV170.isOwn(previewHandle: "tatsuki_1204", myHandle: "@Tatsuki_1204"))
        #expect(!InviteLinkRulesV170.isOwn(previewHandle: "yui", myHandle: "tatsuki"))
        #expect(!InviteLinkRulesV170.isOwn(previewHandle: "yui", myHandle: ""))
        #expect(!InviteLinkRulesV170.isOwn(previewHandle: "", myHandle: ""))
    }

    @Test("［はじめる］:9:00〜24:00 は カメラ ・ 夜は 9:00から撮れる")
    func startByTime() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        func at(_ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: h, minute: m))! }
        #expect(InviteLinkRulesV170.start(now: at(8, 59), calendar: cal) == .night)
        #expect(InviteLinkRulesV170.start(now: at(0, 5), calendar: cal) == .night)
        #expect(InviteLinkRulesV170.start(now: at(9, 0), calendar: cal) == .camera)
        #expect(InviteLinkRulesV170.start(now: at(23, 59), calendar: cal) == .camera)
    }

    @Test("振動:申請だけ = 軽い tap ・ 友だち = friend ・ だめ = warning(1つの 動作に 1つ)")
    func hapticByResult() {
        #expect(InviteLinkRulesV170.haptic(.requested) == .tap)
        #expect(InviteLinkRulesV170.haptic(.friends) == .friend)
        #expect(InviteLinkRulesV170.haptic(.failed) == .warning)
        #expect(InviteLinkRulesV170.haptic(.notFound) == .warning)
        #expect(LTHaptics.kind(for: .tap) != LTHaptics.kind(for: .friend))
    }

    @Test("joined の 全画面は 1つの リンクで 1回 だけ")
    func joinedOnce() {
        let d = UserDefaults(suiteName: "stage09.joined.\(UUID().uuidString)")!
        #expect(InviteLinkRulesV170.takeJoined(code: "abcdefabcdef", defaults: d))
        #expect(!InviteLinkRulesV170.takeJoined(code: "abcdefabcdef", defaults: d))
        #expect(InviteLinkRulesV170.takeJoined(code: "zzzzzzzzzzzz", defaults: d))
    }
}

/// F-F-09 ・ F-D-11:通知を 押した 時の 行き先
@MainActor
struct Stage09PushRouteTests {
    @Test("申請 → お知らせの その 行 ・ 友だちに なった → その 人の プロフィール")
    func routes() {
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "request", "fromUid": "U1"]) == .inbox(fromUID: "U1"))
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "accepted", "fromUid": "U2"]) == .profile(uid: "U2"))
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "invite_accepted", "fromUid": "U3"]) == .profile(uid: "U3"))
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "dm", "fromUid": "U4"]) == .chat(uid: "U4"))     // 段階81:1対1 が 来た → その 人との 1対1
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "dm"]) == nil)
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "request"]) == nil)                 // 古い サーバー(uid なし)
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "request", "fromUid": ""]) == nil)
        #expect(FriendPushRouteV170.route(userInfo: ["tripId": "x"]) == nil)
    }

    @Test("人の 通知か(押した 時 ・ 出た 時に 取りなおす)")
    func personPush() {
        for k in ["request", "accepted", "invite_accepted", "dm"] { #expect(FriendPushRouteV170.isPersonPush(["kind": k])) }
        #expect(!FriendPushRouteV170.isPersonPush(["kind": "test"]))
        #expect(!FriendPushRouteV170.isPersonPush(["tripId": "x"]))
    }

    @Test("行き先は Home が 1回 だけ 受けとる")
    func deliverOnce() {
        _ = FriendPushInboxV170.take()
        FriendPushInboxV170.deliver(.inbox(fromUID: "U1"))
        #expect(FriendPushInboxV170.take() == .inbox(fromUID: "U1"))
        #expect(FriendPushInboxV170.take() == nil)
    }
}

/// F-D-15:共通の 友だちは 顔だけ(数は 出さない)
@MainActor
struct Stage09MutualTests {
    @Test("申請に 共通の 友だちを のこす(サーバーの 名前と uid)")
    func requestKeepsMutual() {
        let r = FriendRequests.Request(id: "r", fromUserID: "u", toUserID: "", fromName: "ゆい", createdAt: Date(),
                                       mutual: [.init(uid: "m1", handle: "", name: "ようこ", avatarUrl: nil)])
        let faces = r.mutual.map(MutualFriendsV152.Face.from)
        #expect(faces.map(\.id) == ["m1"])
        #expect(faces.map(\.name) == ["ようこ"])
        #expect(FriendRequests.Request(id: "r", fromUserID: "u", toUserID: "", fromName: "x", createdAt: Date()).mutual.isEmpty)
    }

    @Test("プロフィールの 共通の 友だちは サーバーの 答えで 置きかわる(空なら 空)")
    func profileMutualReplaced() {
        let store = PeopleStoreV147.shared
        let id = "stage09-\(UUID().uuidString)"
        store.upsert(PersonV147(id: id, name: "ゆい", relation: .incoming))
        store.setMutual(id, [.init(id: "m1", name: "ようこ", avatar: nil)])
        #expect(store.person(id)?.mutual.map(\.id) == ["m1"])
        store.upsert(PersonV147(id: id, name: "ゆい", relation: .incoming))      // ほかの 所からの upsert では 消えない
        #expect(store.person(id)?.mutual.count == 1)
        store.setMutual(id, [])
        #expect(store.person(id)?.mutual.isEmpty == true)
    }
}

/// 段階9 の なおし:種類は 同じ 返事から ・ 古い 順で のこす ・ ちがう 人を 閉じない ・ 通知の 行き先は 閉じきって から
@MainActor
struct Stage09FixRoundTests {
    @Test("リンクの 種類は 同じ 返事から 読む(わからない 時は nil = しっぱいの 画面)")
    func linkKind() {
        #expect(LattagInvite.kind("story") == .story)
        #expect(LattagInvite.kind("direct") == .direct)
        #expect(LattagInvite.kind(nil) == nil)
        #expect(LattagInvite.kind("weird") == nil)
    }

    @Test("joined の しるしは 新しい 50件 ・ いちばん 古い 物から 落ちる")
    func joinedKeepsNewest() {
        let d = UserDefaults(suiteName: "stage09.joined50.\(UUID().uuidString)")!
        for i in 0..<51 { #expect(InviteLinkRulesV170.takeJoined(code: "code\(i)", defaults: d)) }
        let kept = d.stringArray(forKey: InviteLinkRulesV170.joinedKey) ?? []
        #expect(kept.count == 50)
        #expect(kept.first == "code1")
        #expect(kept.last == "code50")
        #expect(!InviteLinkRulesV170.takeJoined(code: "code50", defaults: d))
        #expect(InviteLinkRulesV170.takeJoined(code: "code0", defaults: d))     // 落ちた 物は また 出る
    }

    @Test("おそく 返った 断るは、いま 出て いる その 人の 時 だけ 閉じる")
    func lateDeclineClosesOnlySame() {
        #expect(FriendProfileRulesV170.closesAfterDecline(declined: "u1", shown: "u1"))
        #expect(!FriendProfileRulesV170.closesAfterDecline(declined: "u1", shown: "u2"))
        #expect(!FriendProfileRulesV170.closesAfterDecline(declined: "", shown: ""))
    }

    @Test("通知の 行き先:何か 出て いる 間は 待つ ・ 待ちきれない 時は のこす")
    func pushTiming() {
        #expect(FriendPushTimingV170.next(presented: false, attempt: 0) == .show)
        #expect(FriendPushTimingV170.next(presented: true, attempt: 0) == .wait)
        #expect(FriendPushTimingV170.next(presented: true, attempt: FriendPushTimingV170.maxTries) == .keep)
        #expect(FriendPushTimingV170.next(presented: false, attempt: FriendPushTimingV170.maxTries) == .show)
    }

    @Test("通知を 出して いる 間も 行き先は のこる(take まで)")
    func pushPendingUntilTaken() {
        FriendPushInboxV170.deliver(.profile(uid: "u9"))
        #expect(FriendPushInboxV170.pending == .profile(uid: "u9"))
        #expect(FriendPushInboxV170.pending == .profile(uid: "u9"))
        #expect(FriendPushInboxV170.take() == .profile(uid: "u9"))
        #expect(FriendPushInboxV170.pending == nil)
    }

    @Test("前に 出た 時の 取りなおしは 30秒に 1回")
    func activeRefreshThrottle() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        #expect(FriendPushTimingV170.refreshDue(last: .distantPast, now: t))
        #expect(!FriendPushTimingV170.refreshDue(last: t, now: t.addingTimeInterval(10)))
        #expect(FriendPushTimingV170.refreshDue(last: t, now: t.addingTimeInterval(30)))
    }
}
