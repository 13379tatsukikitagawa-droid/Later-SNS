import Foundation
import Testing
import UIKit
@testable import Later_再度

/// 段階4:約束を 守る(友だち前・人の 数・裏口・通知の オフ)
@MainActor
struct PromiseRulesV170Tests {
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        tokyo.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    // MARK: F-D-03 行き先ごとの リンク

    private let x = UIActivity.ActivityType("com.atebits.Tweetie2.ShareExtension")

    @Test("メッセージ・LINE・AirDrop・コピーは すぐ友だち、ほかは 申請の リンク")
    func shareTargetsSplitDirectAndStory() {
        for t: UIActivity.ActivityType in [.message, .airDrop, .copyToPasteboard, ShareTargetRulesV170.lineActivity] { #expect(ShareTargetRulesV170.isDirect(t)) }
        for t: UIActivity.ActivityType in [.mail, x, UIActivity.ActivityType("com.burbn.instagram.shareextension"), UIActivity.ActivityType("com.burbn.barcelona.ShareExtension")] {
            #expect(!ShareTargetRulesV170.isDirect(t))
        }
        #expect(!ShareTargetRulesV170.isDirect(nil))        // わからない 時は 申請(安全な 方)
    }

    @Test func shareItemGivesStoryLinkToSNSAndTitleIsV164() {
        let direct = URL(string: "https://lattag.app/i/AAAAAAAAAAAA")!, story = URL(string: "https://lattag.app/i/BBBBBBBBBBBB")!
        let item = LattagShareItem.friendInvite(name: "たつき", direct: direct, story: story)
        #expect(item.title == ShareCardRulesV164.friendTitle(name: "たつき"))
        #expect(item.text(for: .message).contains(direct.absoluteString))
        #expect(item.text(for: ShareTargetRulesV170.lineActivity).contains(direct.absoluteString))
        #expect(item.text(for: x).contains(story.absoluteString))
        #expect(!item.text(for: x).contains(direct.absoluteString))
        #expect(item.text(for: nil).contains(story.absoluteString))
        // Trip など 分けない 物は 今までどおり
        let trip = LattagShareItem.trip(text: "t https://x.example/t/k", groupName: "旅")
        #expect(trip.text(for: x) == trip.text)
    }

    // MARK: F-E-02 アイコンの 候補

    @Test("アイコンの 候補は ひらいた 写真だけ。今日の 分と まだの 分は 鍵")
    func iconPicksFollowOwnReveal() {
        let y = [date(20, 10), date(20, 13)]
        let today = date(21, 11)
        let old = date(18, 15)
        let photos = [("old", old), ("y0", y[0]), ("y1", y[1]), ("t", today), ("t-copy", today)].map { (id: $0.0, takenAt: $0.1) }
        let now = date(21, 12)
        let picks = ProfileRevealRulesV170.iconPicks(photos, now: now, ownCaptureDates: [old] + y + [today], calendar: tokyo)
        #expect(picks.map(\.id) == ["t", "y1", "y0", "old"])                  // 同じ 1枚の 写しは 1つ・新しい 順
        #expect(picks.first { $0.id == "t" }?.locked == true)                  // 今日の 分(9:00 まで)
        #expect(picks.first { $0.id == "y0" }?.locked == false)                // S118M:きのうの First Take(1枚目)は 9:00 から ひらく
        #expect(picks.first { $0.id == "y1" }?.locked == false)                // 今日 1枚 撮った → のこりの 1枚も ひらく
        #expect(picks.first { $0.id == "old" }?.locked == false)
        // 今日 まだ 撮って いない:きのうの 分は First Take の ほかは 鍵
        let none = ProfileRevealRulesV170.iconPicks(photos.filter { $0.id.first != "t" }, now: now, ownCaptureDates: [old] + y, calendar: tokyo)
        #expect(none.filter(\.locked).map(\.id) == ["y1"])
        // 9:00 まえ(夜):きのうの 分は ぜんぶ 鍵(First Take も まだ)
        let night = ProfileRevealRulesV170.iconPicks(photos.filter { $0.id.first == "y" }, now: date(21, 3), ownCaptureDates: y, calendar: tokyo)
        #expect(night.filter(\.locked).map(\.id) == ["y1", "y0"])
    }

    @Test func iconPicksKeepRoomForOpenedPhotos() {
        let now = date(21, 12)
        let todays = (0..<3).map { (id: "t\($0)", takenAt: date(21, 9, 10 + $0)) }
        let olds = (0..<10).map { (id: "o\($0)", takenAt: date(10, 10 + $0)) }
        let picks = ProfileRevealRulesV170.iconPicks(todays + olds, now: now, ownCaptureDates: (todays + olds).map(\.takenAt), calendar: tokyo)
        #expect(picks.count == 8)
        #expect(picks.filter(\.locked).count == 3)
        #expect(picks.filter { !$0.locked }.count == 5)
    }

    // MARK: F-E-05 プロフィールの 日

    @Test("プロフィールの 日も OwnReveal:9:00 まえは きのうは 鍵 ・ 9:00 から First Take ・ 撮ると のこりも(S118M)")
    func profileDayFollowsOwnReveal() {
        let y = [date(20, 10), date(20, 13)]
        let now = date(21, 12)
        #expect(ProfileRevealRulesV170.isLockedDay(y, now: date(21, 3), ownCaptureDates: y, calendar: tokyo))           // 夜は 鍵
        #expect(!ProfileRevealRulesV170.isLockedDay(y, now: now, ownCaptureDates: y, calendar: tokyo))                  // 9:00 から First Take
        #expect(ProfileRevealRulesV170.openDates(y, now: now, ownCaptureDates: y, calendar: tokyo) == [y[0]])
        let shot = y + [date(21, 11)]
        #expect(ProfileRevealRulesV170.openDates(y, now: now, ownCaptureDates: shot, calendar: tokyo) == y)
        #expect(!ProfileRevealRulesV170.isLockedDay([], now: now, calendar: tokyo))
        #expect(ProfileRevealRulesV170.lockedNote == "1枚撮ると開く")
    }

    // MARK: F-E-01 カバー

    @Test func coverOnlyForFriendsAndMeAndOnlyPostedCandidates() {
        #expect(!CoverVisibilityRulesV170.showsCoverPhoto(isMe: false, isFriend: false))
        #expect(CoverVisibilityRulesV170.showsCoverPhoto(isMe: false, isFriend: true))
        #expect(CoverVisibilityRulesV170.showsCoverPhoto(isMe: true, isFriend: false))
        let now = date(21, 12), old = date(15, 10)
        #expect(CoverVisibilityRulesV170.isCoverCandidate(isPosted: true, takenAt: old, now: now, calendar: tokyo))
        #expect(!CoverVisibilityRulesV170.isCoverCandidate(isPosted: false, takenAt: old, now: now, calendar: tokyo))      // 自分だけ・のせて いない
        #expect(!CoverVisibilityRulesV170.isCoverCandidate(isPosted: true, takenAt: date(21, 11), now: now, calendar: tokyo))   // 今日の 分
    }

    @Test func coverRejectedIsReadFromServerReply() {
        #expect(LattagFriends.coverSyncResult(Data(#"{"ok":true,"coverRejected":true}"#.utf8)) == .coverRejected)
        #expect(LattagFriends.coverSyncResult(Data(#"{"ok":true}"#.utf8)) == .saved)
    }

    // MARK: F-G-02 通知の スイッチ

    @Test("効く スイッチだけ 出す:Trip の 招待・チャットは 出さない")
    func onlyWorkingSwitchesAreShown() {
        #expect(NotifSwitchRulesV170.visibleRows(isAPI: true, dmEnabled: true) == [.friendRequest, .friendAccepted, .dm, .newFollower, .friendPost, .opened, .lastcall])
        #expect(NotifSwitchRulesV170.visibleRows(isAPI: false) == [.opened, .lastcall])
        #expect(NotifSwitchRulesV170.merge(remoteUpdatedAt: nil) == .pushLocal)          // サーバーが まだ 知らない → 端末の 値を 上げる
        #expect(NotifSwitchRulesV170.merge(remoteUpdatedAt: "2026-12-01T00:00:00.000Z") == .adoptRemote)
    }

    @Test func prefsReadOldSavedValuesAndServerReply() throws {
        let old = try JSONDecoder().decode(NotifPrefs.self, from: Data(#"{"friend_request":false,"friend_accepted":true,"trip_invite":true,"trip_chat":false,"opened":true,"lastcall":true}"#.utf8))
        #expect(old.friend_request == false && old.trip_chat == false && old.lastcall == true)
        #expect(old.dm == true)                                                       // 前の 版の 値でも 読める(dm は 初期値)
        let server = try JSONDecoder().decode(NotifPrefs.self, from: Data(#"{"friend_request":true,"friend_accepted":false,"dm":false,"trip_invite":true,"trip_chat":true,"opened":true,"lastcall":false,"updatedAt":null}"#.utf8))
        #expect(server.dm == false && server.friend_accepted == false)
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(server)) as? [String: Any]
        #expect(Set(body?.keys.map { $0 } ?? []) == ["friend_request", "friend_accepted", "dm", "new_follower", "trip_invite", "trip_chat", "opened", "lastcall", "friend_post"])   // 段階47:new_follower ・ 段階91:friend_post
    }

    @Test("story が direct と 同じ(kind を 知らない サーバー)なら 分けない = 共有しない")
    func sameStoryAndDirectIsNoSplit() {
        let a = URL(string: "https://lattag.app/i/AAAAAAAAAAAA")!, b = URL(string: "https://lattag.app/i/BBBBBBBBBBBB")!
        #expect(LattagInvite.validSplit(direct: a, story: a) == nil)
        #expect(LattagInvite.validSplit(direct: a, story: b)?.story == b)
    }

    @Test("鍵の 1行は OwnReveal の 状態と 時刻から(夜は 9:00 の あと)")
    func lockedLineFollowsStatusAndClock() {
        let day = date(21, 12), night = date(22, 3)
        #expect(ProfileRevealRulesV170.note(for: .open, now: day, calendar: tokyo) == nil)
        #expect(ProfileRevealRulesV170.note(for: .developing, now: day, calendar: tokyo) == "9:00に開く")
        #expect(ProfileRevealRulesV170.note(for: .waiting(shots: 1), now: day, calendar: tokyo) == "1枚撮ると開く")
        #expect(ProfileRevealRulesV170.note(for: .waiting(shots: 1), now: night, calendar: tokyo) == "9:00の後、1枚撮ると開く")
        // 昼:きのうの 2枚目 から(今日 0枚)は「1枚撮ると開く」(1枚目 = First Take は 9:00 から 開いて いる ・ S118M)
        let y = [date(20, 10), date(20, 15)]
        #expect(ProfileRevealRulesV170.dayNote([y[1]], now: day, ownCaptureDates: y, calendar: tokyo) == "1枚撮ると開く")
        #expect(ProfileRevealRulesV170.dayNote(y, now: day, ownCaptureDates: y, calendar: tokyo) == nil)
        // 夜 3:00:前の 日の 昼の 写真は 現像中(撮っても ひらかない)
        let lastDay = [date(21, 15)]
        #expect(ProfileRevealRulesV170.dayNote(lastDay, now: night, ownCaptureDates: lastDay, calendar: tokyo) == "9:00に開く")
        // 鍵の 四角も 同じ 1行
        let picks = ProfileRevealRulesV170.iconPicks([(id: "t", takenAt: date(21, 11))], now: day, ownCaptureDates: [date(21, 11)], calendar: tokyo)
        #expect(picks.first?.note == "9:00に開く")
    }

    @Test("届いて いない 通知の 変更は サーバーの 値で 上書きしない")
    func pendingPrefsAreNotOverwritten() {
        #expect(NotifSwitchRulesV170.merge(remoteUpdatedAt: "2026-12-01T00:00:00.000Z", localPending: true) == .pushLocal)
        let saved = NotifPrefsStore.load()
        defer { NotifPrefsStore.save(saved); NotifPrefsStore.markUploaded(generation: NotifPrefsStore.pendingGeneration) }
        var p = NotifPrefs(); p.friend_request = false
        let g1 = NotifPrefsStore.saveLocalChange(p)
        #expect(NotifPrefsStore.hasPending)
        let g2 = NotifPrefsStore.saveLocalChange(p)
        NotifPrefsStore.markUploaded(generation: g1)                  // 古い 送信の 成功では 消えない
        #expect(NotifPrefsStore.hasPending)
        NotifPrefsStore.markUploaded(generation: g2)
        #expect(!NotifPrefsStore.hasPending)
        #expect(NotifPrefsStore.load().friend_request == false)
    }

    // MARK: F-D-07 連絡先:照合の 画面(ContactFinderV143)ごと 消した(段階31 ・ Stage31MondoCleanupTests)

    // MARK: F-G-03

    @Test func regenerateCopy() {
        #expect(InviteRegenRulesV170.rowTitle == "招待リンクを作り直す")
        for t in [InviteRegenRulesV170.confirmTitle, InviteRegenRulesV170.confirmMessage, InviteRegenRulesV170.doneNote, InviteRegenRulesV170.failedNote, InviteRegenRulesV170.busyNote, ProfileRevealRulesV170.nightNote, CoverVisibilityRulesV170.rejectedNote] { #expect(!t.contains(" ")) }   // 新しい 字に 空白を 入れない
        #expect(InviteRegenRulesV170.confirmMessage == "前のリンクは使えなくなります。今の友達はそのまま")
    }
}
