import Foundation
import Testing
import UIKit
import SwiftUI
import ImageIO
import Intents
@testable import Later_再度

/// 段階82:1対1 の 入力が 送った あとに 空に なる(日本語入力の 変換中も)・ 写真を 送る ・ お知らせの「メッセージ」・ 通信通知
@MainActor
@Suite(.serialized)
struct Stage82DMMediaTests {
    private func code(_ path: String) throws -> String {
        let lines = try #require(Stage03aSource.swiftFiles().first { $0.path == path }, "\(path) が ない").lines
        return lines.filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }

    // MARK: 入力(日本語入力の 変換中)

    /// 画面に 出した 欄に 字を 打つ 用意(キーボードの 入力元に する)
    private func focusedField() throws -> (UITextField, UIWindow) {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 200)
        let field = UITextField(frame: CGRect(x: 10, y: 10, width: 300, height: 44))
        let root = UIViewController()
        root.view.addSubview(field)
        window.rootViewController = root
        window.makeKeyAndVisible()
        #expect(field.becomeFirstResponder(), "欄に 入れない")
        return (field, window)
    }

    @Test("原因:変換中(下線)の 字は 値を 空に しても 欄に のこる → 送る 前に 確定 ・ 空に した 時は 欄も 空に")
    func imeMarkedTextIsCommittedAndCleared() throws {
        let (field, window) = try focusedField()
        defer { field.resignFirstResponder(); window.isHidden = true }
        // キーボードと 同じ 呼び方で 変換中の 字を 作る
        field.setMarkedText("おわこん", selectedRange: NSRange(location: 4, length: 0))
        #expect(field.markedTextRange != nil)
        #expect(ChatIME.activeField() === field, "いま 字を 打って いる 欄が 見つからない")
        // 送る 前:確定して 字を 返す(変換中の 下線は 消える)
        #expect(ChatIME.commit() == "おわこん")
        #expect(field.markedTextRange == nil)
        // 送れた あと:値が 空 → 欄も 空(変換中の 字も のこさない)
        field.setMarkedText("つぎ", selectedRange: NSRange(location: 2, length: 0))
        ChatIME.syncCleared("", focused: true)
        #expect(field.text == "")
        #expect(field.markedTextRange == nil)
        // 値が 空でない ・ 欄に 入って いない 時は さわらない
        field.text = "のこす"
        ChatIME.syncCleared("のこす", focused: true)
        ChatIME.syncCleared("", focused: false)
        #expect(field.text == "のこす")
    }

    @Test("送る 前の 確定は 値に 入る(Binding)・ 欄が 無い 時は 何も しない")
    func commitBeforeSendWritesBinding() throws {
        let (field, window) = try focusedField()
        defer { field.resignFirstResponder(); window.isHidden = true }
        var value = "おわ"
        let binding = Binding(get: { value }, set: { value = $0 })
        field.text = "おわ"
        field.setMarkedText("こん", selectedRange: NSRange(location: 2, length: 0))
        ChatIME.commitBeforeSend(text: binding, focused: true)
        #expect(value == "おわこん")
        field.resignFirstResponder()
        value = "x"
        ChatIME.commitBeforeSend(text: binding, focused: true)
        #expect(value == "x")
    }

    @Test("送れた 時だけ 下書きを 消す(送れなかった 時は のこす ・ 送って いる 間に 足した 字は 消さない)")
    func draftRules() {
        #expect(DirectMessages.draftAfterSend(current: "おわこん", sent: "おわこん", delivered: true) == "")
        #expect(DirectMessages.draftAfterSend(current: "おわこん ", sent: "おわこん", delivered: true) == "")
        #expect(DirectMessages.draftAfterSend(current: "おわこん", sent: "おわこん", delivered: false) == "おわこん")
        #expect(DirectMessages.draftAfterSend(current: "つぎの", sent: "おわこん", delivered: true) == "つぎの")
        // 原因:変換前の 字を 送り、送って いる 間に 変換が 確定すると 値が 変わり 下書きが のこる → 送る 前に 確定する(上の テスト)
        #expect(DirectMessages.draftAfterSend(current: "終わコン", sent: "おわこん", delivered: true) == "終わコン")
    }

    @Test("入力の 部品:送る ボタン ・ キーボードの 送る は 確定してから ・ 値が 空に なったら 欄も 空に(Trip の チャットも 同じ 部品)")
    func inputBarSource() throws {
        guard Stage03aSource.available else { return }
        let kit = try code("DesignSystem/ChatKit.swift")
        #expect(kit.contains("ChatIME.commitBeforeSend(text: $text, focused: focused.wrappedValue)"))
        #expect(kit.contains("Button(action: send)"))
        #expect(kit.contains(".onSubmit(send)"))
        #expect(!kit.contains(".onSubmit(onSend)"))
        #expect(kit.contains("ChatIME.syncCleared(new, focused: focused.wrappedValue)"))
        #expect(try code("Today/V64/TripChatV129.swift").contains("ChatInputBar("))
    }

    // MARK: 写真

    /// GPS 入りの 大きな JPEG(カメラの 写真の 代わり)
    static func photoWithGPS(width: Int = 3000, height: Int = 2000) throws -> Data {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: f).image { c in
            UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: width, height: height))
            UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        }
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil))
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 35.6, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 139.7, kCGImagePropertyGPSLongitudeRef: "E"]
        CGImageDestinationAddImage(dest, try #require(img.cgImage), [kCGImagePropertyGPSDictionary: gps, kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "x"]] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    @Test("送る 写真:長い 辺 1440 ・ Exif ・ 位置情報 なし ・ 上限 未満 ・ 縦横は 縮めた 後の 値")
    func prepareStripsExifAndResizes() throws {
        let raw = try Self.photoWithGPS()
        #expect(ShotImagePrep.hasExif(raw), "元の 写真は Exif 入り(テストの 前提)")
        let p = try #require(DirectMessageImagePrep.prepare(raw))
        #expect(max(p.w, p.h) == 1440)
        #expect(p.w == 1440 && p.h == 960)
        #expect(!ShotImagePrep.hasExif(p.jpeg))
        #expect(p.jpeg.count <= DirectMessageImagePrep.maxBytes)
        let src = try #require(CGImageSourceCreateWithData(p.jpeg as CFData, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        #expect(props[kCGImagePropertyGPSDictionary] == nil, "位置情報が のこって いる")
        #expect(DirectMessageImagePrep.prepare(Data([1, 2, 3])) == nil)
        #expect(DirectMessageImagePrep.cacheKey("ab/c..d") == "p-dm-abcd")
    }

    @Test("写真の 吹き出しの 大きさ:幅 220 ・ 高さ 280 まで ・ 細すぎ / 横長すぎは 止める ・ わからない 時は 4:5")
    func bubbleSize() {
        #expect(ChatImageRules.size(w: 1440, h: 960) == CGSize(width: 220, height: 147))
        #expect(ChatImageRules.size(w: 960, h: 1440) == CGSize(width: 187, height: 280))
        #expect(ChatImageRules.size(w: 100, h: 1000).height == 280)                    // 9:16 で 止める
        #expect(ChatImageRules.size(w: 100, h: 1000).width == 158)
        #expect(ChatImageRules.size(w: 0, h: 0) == CGSize(width: 220, height: 275))
        for s in [ChatImageRules.size(w: 4000, h: 100), ChatImageRules.size(w: 1, h: 1)] { #expect(s.width >= 44 && s.height >= 44) }
    }

    @Test("サーバーの 写真の 1通:image → photo(text は 空)・ ChatKit には 写真の 吹き出し ・ 返事の 分け方")
    func wireAndKinds() throws {
        let json = #"{"messages":[{"id":"m1","from":"them","body":"","createdAt":"2026-12-10T01:00:00.000Z","image":{"url":"https://api.test/m/x?e=1&s=y","w":1440,"h":960}},{"id":"m2","from":"me","body":"やあ","createdAt":"2026-12-10T01:01:00.000Z"}]}"#
        struct R: Decodable { let messages: [DirectMessages.Wire] }
        let r = try JSONDecoder().decode(R.self, from: Data(json.utf8))
        let list = r.messages.map { DirectMessages.message($0, other: "U2") }
        #expect(list[0].photo == DirectMessages.Photo(url: URL(string: "https://api.test/m/x?e=1&s=y"), w: 1440, h: 960))
        #expect(list[0].text.isEmpty && list[0].senderID == "U2")
        #expect(list[1].photo == nil && list[1].senderID == DirectMessages.selfID)
        let chat = DirectMessageRules.chatMessages(list)
        #expect(chat.map(\.kind) == [.photo, .text])
        #expect(DirectMessages.imageSent(status: 404) == .gone)
        #expect(DirectMessages.imageSent(status: 429) == .limited)
        #expect(DirectMessages.imageSent(status: 413) == .rejected)
        #expect(DirectMessages.imageSent(status: 400) == .rejected)
        #expect(DirectMessages.imageSent(status: 500) == .failed)
        #expect(DirectMessages.isLocal(DirectMessages.localID("dm-1")) && !DirectMessages.isLocal("m1"))
        #expect(DirectMessages.cursor([.init(id: DirectMessages.localID("x"), senderID: "me", text: "", createdAt: Date())]) == "", "手元の 1通は 次に 読む 印に しない")
    }

    @Test("写真を 送る 所:印は X-Client-Msg-Id ・ 送れなかったら 同じ 印で もう一度 ・ 1対1 の 入力に 写真の 丸")
    func photoSource() throws {
        guard Stage03aSource.available else { return }
        let img = try code("Today/V64/DirectMessageImages.swift")
        #expect(img.contains("req.setValue(clientID, forHTTPHeaderField: \"X-Client-Msg-Id\")"))
        #expect(img.contains("ShotImagePrep.stripMetadata"))
        let view = try code("Today/V64/DirectMessageView.swift")
        #expect(view.contains("photo: pickPhoto"))
        #expect(view.contains("onRetry: { upload(m.id) }"))
        #expect(view.contains("DirectMessages.sendImage(job.prepared, to: friendID, clientID: job.clientID)"))
    }

    // MARK: お知らせ

    @Test("まだ 読んで いない 1対1:最後が 相手の 時だけ ・ 新しい 順 ・ 写真は「写真」・ ベルの 数に 1人 1つ")
    func inboxChats() throws {
        let d = try #require(UserDefaults(suiteName: "s82.dm.\(UUID().uuidString)"))
        let box = DirectMessageInbox(defaults: d)
        box.apply([
            .init(uid: "a", lastAt: "2026-12-10T01:00:00.000Z", name: "あおい", preview: "おわこん", from: "them"),
            .init(uid: "b", lastAt: "2026-12-10T02:00:00.000Z", name: "べに", preview: "", from: "them", image: true),
            .init(uid: "c", lastAt: "2026-12-10T03:00:00.000Z", name: "ちか", preview: "またね", from: "me"),          // 自分が 最後
        ])
        #expect(box.unreadConversations.map(\.uid) == ["b", "a"])
        #expect(box.unreadCount == 2)
        #expect(box.unreadConversations.first?.previewText == LTCopy.s82ChatPhoto)
        box.markRead("b", stamp: "2026-12-10T02:00:00.000Z")
        #expect(box.unreadConversations.map(\.uid) == ["a"])
        box.forget("a")
        #expect(box.unreadCount == 0 && box.conversations.allSatisfy { $0.uid != "a" })
        // 古い サーバー(from なし)は 相手 と みなす
        box.apply([.init(uid: "z", lastAt: "2026-12-10T04:00:00.000Z")])
        #expect(box.isUnread("z"))
        #expect(InboxRulesS82.badgeCount(requests: 1, tripInvites: 2, unreadChats: 3) == 6)
        #expect(InboxRulesS82.badgeCount(requests: 0, tripInvites: 0, unreadChats: -1) == 0)
    }

    @Test("お知らせ(アクティビティ)の 大きさ:顔 64(BeReal 型 ・ 押すと プロフィール ・ 44 以上)・ 上の 丸は Home の バーと 同じ")
    func inboxSizes() throws {
        // S118H:BeReal の 字(名前 14 semibold ・ 本文 15 ・ 区切り 16)
        #expect(InboxRulesS82.nameSize == LTText.name.size && InboxRulesS82.subSize == LTText.body.size && InboxRulesS82.textSize == LTText.body.size && InboxRulesS82.sectionSize == LTText.segment.size)
        #expect(InboxRulesS82.avatar == 64 && InboxRulesS82.avatar >= LTSpacing.minTap)
        #expect(InboxRulesS82.rowHeight >= InboxRulesS82.avatar && InboxRulesS82.rowGap >= 8)
        #expect(InboxRulesS82.topButton == HomeV134Rules.topBarButton)
        #expect(PersonRowMetrics.inbox.nameSize == LTText.name.size && PersonRowMetrics.inbox.subSize == LTText.body.size)
        #expect(PersonRowMetrics.standard.nameSize == PersonRowRules.nameSize)
        guard Stage03aSource.available else { return }
        let inbox = try code("Today/V64/InboxV108View.swift")
        #expect(inbox.contains("avatar: avatar(req.fromUserID)"))
        #expect(inbox.contains("ActivityFacesS102(faces: a.people.prefix(2)"))          // 2人 以上は 顔を 重ねる
        #expect(inbox.contains("case .friend:\n            openProfile(uid: first.id, name: first.name)"))
        #expect(try code("Today/V64/HomeV64Host.swift").contains("unreadChats: DirectMessageInbox.shared.unreadCount"))
    }

    // MARK: 通信通知

    @Test("DM の 通知の 送り主:kind = dm ・ fromUid ・ 名前 ・ 顔は https だけ ・ ほかの 通知は nil")
    func pushSender() {
        let s = DMNotificationContent.sender(from: ["kind": "dm", "fromUid": "U9", "senderName": " れな ", "senderAvatar": "https://api.test/m/a?e=1&s=2"])
        #expect(s == .init(uid: "U9", name: "れな", avatarURL: URL(string: "https://api.test/m/a?e=1&s=2")))
        #expect(DMNotificationContent.sender(from: ["kind": "dm", "fromUid": "U9", "senderAvatar": "http://x/a"])?.avatarURL == nil)
        #expect(DMNotificationContent.sender(from: ["kind": "request", "fromUid": "U9"]) == nil)
        #expect(DMNotificationContent.sender(from: ["kind": "dm"]) == nil)
        #expect(DMNotificationContent.displayName(.init(uid: "u", name: "", avatarURL: nil), title: "ゆい") == "ゆい")
        #expect(DMNotificationContent.displayName(.init(uid: "u", name: "", avatarURL: nil), title: " ") == "Lattag")
    }

    @Test("通信通知の もと:送り主 = 相手(名前 ・ 顔)・ 本文 ・ 会話は 相手ごと ・ 1対1(受け手 ・ グループ名 なし)")
    func pushIntent() throws {
        let face = try #require(UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }.jpegData(compressionQuality: 0.8))
        let s = DMNotificationContent.Sender(uid: "U9", name: "れな", avatarURL: nil)
        let i = DMNotificationContent.intent(sender: s, title: "れな", body: "おわこん", avatar: face)
        #expect(i.sender?.displayName == "れな")
        #expect(i.sender?.customIdentifier == "U9")
        #expect(i.sender?.image != nil)
        #expect(i.content == "おわこん")
        #expect(i.conversationIdentifier == "dm.U9")
        #expect(i.speakableGroupName == nil && (i.recipients ?? []).isEmpty)
        #expect(DMNotificationContent.intent(sender: s, title: "", body: "x", avatar: nil).sender?.image == nil)
    }

    @Test("顔:とれた 画像は 置く ・ とれない 時は 前に 置いた 物 ・ 画像で ない 物は 使わない")
    func avatarCache() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("s82-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let s = DMNotificationContent.Sender(uid: "U9", name: "れな", avatarURL: nil)
        #expect(await DMNotificationContent.avatarData(for: s, cacheDir: dir) == nil)
        let jpeg = Data([0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0, 0, 0, 0xff, 0xd9])
        try jpeg.write(to: DMNotificationContent.cacheFile("U9", in: dir))
        #expect(await DMNotificationContent.avatarData(for: s, cacheDir: dir) == jpeg)
        #expect(DMNotificationContent.looksLikeImage(jpeg))
        #expect(!DMNotificationContent.looksLikeImage(Data("<html>expired</html>".utf8)))
        #expect(DMNotificationContent.cacheFile("../U9", in: dir).lastPathComponent == "U9.img")
    }

    @Test("通信通知の 準備:アプリに 通信通知の 権限 ・ INSendMessageIntent ・ 通知の 拡張を 入れる")
    func communicationSetup() throws {
        guard Stage03aSource.available else { return }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for f in ["Later 再度.entitlements", "Later 再度.Debug.entitlements"] {
            let e = try String(contentsOf: root.appendingPathComponent(f), encoding: .utf8)
            #expect(e.contains("com.apple.developer.usernotifications.communication"), "\(f)")
        }
        let info = try String(contentsOf: root.appendingPathComponent("Later----Info.plist"), encoding: .utf8)
        #expect(info.contains("<string>INSendMessageIntent</string>"))
        let nse = try String(contentsOf: root.appendingPathComponent("LattagNotificationService/Info.plist"), encoding: .utf8)
        #expect(nse.contains("com.apple.usernotifications.service"))
        let pbx = try String(contentsOf: root.appendingPathComponent("Later 再度.xcodeproj/project.pbxproj"), encoding: .utf8)
        #expect(pbx.contains("PRODUCT_BUNDLE_IDENTIFIER = com.tatsukikitagawa.laternew2.NotificationService;"))
        #expect(pbx.contains("LattagNotificationService.appex in Embed Foundation Extensions"))
    }

    @Test("足した 文は 表に ある ・ 英語も ある ・ わかち書き なし")
    func copyKeys() {
        for k in ["s82_chat.photo", "s82_chat.photo.a11y", "s82_chat.photo.open.a11y", "s82_chat.photo.retry.a11y", "s82_chat.photo.failed",
                  "s82_chat.photo.rejected", "s82_inbox.messages", "s82_inbox.profile.a11y", "s82_inbox.chat.a11y", "push.dmPhoto"] {
            let v = LTCopy.table[k]
            #expect(v != nil, "\(k)")
            if let v { #expect(!CopyScan.has(CopyScan.wakachi, v), "\(k): \(v)") }
            #expect(LTCopy.tableEN[k] != nil, "\(k) の 英語")
        }
    }
}
