import Foundation
import Testing
import UIKit
import SwiftUI
import Intents
@testable import Later_再度

/// 段階91:人から 来る 通知は ぜんぶ 相手の 顔 + 名前 + 本文の 通信通知(DM と 同じ 形)。Trip の チャットは グループの 会話
@MainActor
struct Stage91FriendNotificationTests {
    private let avatar = "https://api.test/m/a?e=1&s=2"

    @Test("lt.* の 通知:種類 ・ 送り主 ・ 会話の 印 ・ グループ名。https で ない 顔は 使わない ・ 人で ない 通知は nil")
    func parseLT() {
        for kind in ["request", "accepted", "invite_accepted", "follow", "trip_invite", "dm", "post", "comment", "sticker"] {
            let i = FriendNotificationContent.info(from: ["kind": kind, "fromUid": "U1", "lt.kind": kind, "lt.from": "U1", "lt.name": " あおい ", "lt.avatar": avatar, "lt.thread": "p.U1"])
            #expect(i == .init(kind: kind, sender: .init(uid: "U1", name: "あおい", avatarURL: URL(string: avatar)), conversationID: "p.U1", groupName: nil), "\(kind)")
        }
        let noThread = FriendNotificationContent.info(from: ["lt.kind": "post", "lt.from": "U1", "lt.avatar": "http://x/a"])
        #expect(noThread?.conversationID == "p.U1")
        #expect(noThread?.sender.avatarURL == nil)
        #expect(FriendNotificationContent.info(from: ["lt.kind": "dm", "lt.from": "U1"])?.conversationID == "dm.U1")
        #expect(FriendNotificationContent.info(from: ["lt.kind": "post", "lt.from": "U1", "lt.group": " 夏の旅 "])?.groupName == "夏の旅")
        #expect(FriendNotificationContent.info(from: ["lt.kind": "post"]) == nil)
        #expect(FriendNotificationContent.info(from: ["kind": "night_digest"]) == nil)
        #expect(FriendNotificationContent.info(from: ["kind": "request", "fromUid": "U1"]) == nil, "lt.* の ない 古い 申請は さわらない")
        // 段階82 の DM(lt.* なし)も 今までどおり
        let old = FriendNotificationContent.info(from: ["kind": "dm", "fromUid": "U9", "senderName": "れな", "senderAvatar": avatar])
        #expect(old == .init(kind: "dm", sender: .init(uid: "U9", name: "れな", avatarURL: URL(string: avatar)), conversationID: "dm.U9", groupName: nil))
    }

    @Test("グループの 会話:グループ名 ・ 受け手 2人(自分 + 送り主)・ 会話の 印。1対1 は 受け手 なし")
    func groupIntent() throws {
        let face = try #require(FriendNotificationContent.initialsImage(name: "あおい", key: "U1"))
        let info = FriendNotificationContent.Info(kind: "trip_chat", sender: .init(uid: "U1", name: "あおい", avatarURL: nil), conversationID: "trip.x", groupName: "夏の旅")
        let i = FriendNotificationContent.intent(info: info, title: "あおい", body: "ついた!", avatar: face)
        #expect(i.speakableGroupName?.spokenPhrase == "夏の旅")
        #expect(i.recipients?.count == 2)
        #expect(i.recipients?.first?.isMe == true)
        #expect(i.conversationIdentifier == "trip.x")
        #expect(i.sender?.displayName == "あおい" && i.sender?.image != nil)
        #expect(i.content == "ついた!")
        let one = FriendNotificationContent.intent(info: .init(kind: "post", sender: info.sender, conversationID: "p.U1", groupName: nil), title: "", body: "写真をのせました", avatar: nil)
        #expect(one.speakableGroupName == nil && (one.recipients ?? []).isEmpty)
    }

    @Test("顔が 無い 時:名前の 1文字 + 色(LTAvatar と 同じ 色の 番号)の PNG ・ 名前 なしは「?」")
    func initials() throws {
        let png = try #require(FriendNotificationContent.initialsImage(name: "あおい", key: "U1"))
        #expect(FriendNotificationContent.looksLikeImage(png))
        let img = try #require(UIImage(data: png))
        #expect(img.size == CGSize(width: 120, height: 120))
        #expect(FriendNotificationContent.initial(of: " yui") == "Y")
        #expect(FriendNotificationContent.initial(of: "  ") == "?")
        for key in ["U1", "abc", "ゆい", ""] {
            #expect(FriendNotificationContent.initialsColorIndex(for: key) == LTAvatarRules.colorIndex(for: key), "\(key)")
        }
        #expect(FriendNotificationContent.initialsPalette.count == LTColor.frameInitials.count)
        // 拡張の 色は LTColor.frameInitials と 同じ 値(拡張は LTColor を 持てない ので 数で 書く)
        for (hex, c) in zip(FriendNotificationContent.initialsPalette, LTColor.frameInitials) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
            let got = (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8) | UInt32((b * 255).rounded())
            #expect(got == hex, "\(String(hex, radix: 16))")
        }
    }

    @Test("顔:URL も 前の 物も 無い → 頭文字の 丸(人に 見える)")
    func faceFallback() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s91-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let info = FriendNotificationContent.Info(kind: "post", sender: .init(uid: "U1", name: "", avatarURL: nil), conversationID: "p.U1", groupName: nil)
        let d = try #require(await FriendNotificationContent.face(for: info, title: "あおい", cacheDir: dir))
        #expect(d.prefix(4) == Data([0x89, 0x50, 0x4e, 0x47]))
    }

    @Test("押した 時の 行き先:投稿 → その 人 ・ コメント / ステッカー → お知らせ ・ 人の 通知に 入る")
    func routes() {
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "post", "fromUid": "U1"]) == .profile(uid: "U1"))
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "comment", "fromUid": "U1"]) == .inbox(fromUID: "U1"))
        #expect(FriendPushRouteV170.route(userInfo: ["kind": "sticker", "fromUid": "U1"]) == .inbox(fromUID: "U1"))
        for k in ["post", "comment", "sticker", "trip_invite"] { #expect(FriendPushRouteV170.isPersonPush(["kind": k]), "\(k)") }
    }

    @Test("Trip の チャットの 端末の 通知:本文は 字(200字まで)・ ステッカー ・ 写真は ことば ・ Trip ごとの 会話 ・ グループ名")
    func tripChat() {
        let g = UUID()
        func m(_ kind: ChatMessage.Kind, _ text: String = "") -> ChatMessage {
            ChatMessage(id: "c", groupID: g, senderId: "_rec1", kind: kind, text: text, sentAt: Date(), expiresAt: Date().addingTimeInterval(60))
        }
        #expect(TripChatNotificationS91.body(m(.text, " ついた! ")) == "ついた!")
        #expect(TripChatNotificationS91.body(m(.text, String(repeating: "あ", count: 500))).count == 200)
        #expect(TripChatNotificationS91.body(m(.sticker)) == String(localized: "ステッカー"))
        #expect(TripChatNotificationS91.body(m(.photo)) == String(localized: "写真"))
        let info = TripChatNotificationS91.info(message: m(.text, "x"), senderName: "あおい", tripName: " 夏の旅 ")
        #expect(info.groupName == "夏の旅")
        #expect(info.conversationID == "trip." + g.uuidString.lowercased())
        #expect(info.sender.uid == "_rec1" && info.sender.name == "あおい")
        #expect(TripChatNotificationS91.info(message: m(.text, "x"), senderName: "a", tripName: "").groupName == "Trip")
        #expect(TripChatNotificationS91.face(nil) == nil)
    }

    @Test("設定:友だちの 投稿の スイッチ(初期 オン ・ 古い 保存 値も 読める ・ API の 時だけ 出す)")
    func prefsRow() throws {
        #expect(NotifPrefs().friend_post)
        let old = try JSONDecoder().decode(NotifPrefs.self, from: Data(#"{"dm":false}"#.utf8))
        #expect(old.friend_post && !old.dm)
        #expect(NotifSwitchRulesV170.visibleRows(isAPI: true).contains(.friendPost))
        #expect(!NotifSwitchRulesV170.visibleRows(isAPI: false).contains(.friendPost))
        #expect(!LTCopy.s91NotifFriendPost.isEmpty && LTCopy.tableEN["s91_notif.friendPost"] != nil)
    }
}
