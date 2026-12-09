import Foundation
import Intents
import UserNotifications

/// 段階82:1対1(DM)の 通知を iOS の 通信通知(Communication Notifications)に する 決まり。
/// アプリと 通知の 拡張(LattagNotificationService)で 同じ ファイルを 使う(アプリ側は テストする ため)。
///  - サーバー(lattag-server push.ts)は kind = "dm" ・ fromUid ・ senderName ・ senderAvatar(10分の 署名つき URL)・
///    題 = 相手の 名前 ・ 本文 = メッセージ(200字まで ・ 写真は「写真」)・ mutable-content: 1 ・ thread-id = dm.<相手の uid> を 送る
///  - 拡張は 相手の 顔を とって INSendMessageIntent(送り主 = INPerson + INImage)を 作り、`content.updating(from:)` で 通知を 作りかえる
///    → ほかの メッセージアプリと 同じく 左に 相手の 顔 ・ 題に 名前 ・ 本文に メッセージ
///  - 顔が とれない(電波なし ・ URL の 期限切れ)時は 前に とった 顔(拡張の Caches)・ それも 無ければ 顔 なしの 通信通知
///  - 押した 時の 行き先(fromUid → その 人との 1対1)は userInfo の まま(FriendPushRouteV170)
nonisolated enum DMNotificationContent {
    struct Sender: Equatable {
        let uid: String
        let name: String
        let avatarURL: URL?
    }

    /// 顔の 画像の 上限(これより 大きい 物は 使わない)
    static let maxAvatarBytes = 2_000_000
    /// 顔を とりに 行く 時間(拡張の 持ち時間 約 30秒 より ずっと 短く)
    static let avatarTimeout: TimeInterval = 8

    /// DM の 通知の 送り主(DM で なければ nil)
    static func sender(from userInfo: [AnyHashable: Any]) -> Sender? {
        guard userInfo["kind"] as? String == "dm", let uid = userInfo["fromUid"] as? String, !uid.isEmpty else { return nil }
        let name = (userInfo["senderName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let url = (userInfo["senderAvatar"] as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
        return Sender(uid: uid, name: name, avatarURL: url)
    }

    /// 会話の 印(相手ごとに まとめる ・ サーバーの thread-id と 同じ)
    static func conversationID(_ sender: Sender) -> String { "dm." + sender.uid }

    /// 送り主の 名前(サーバーの 名前 → 通知の 題 → 「Lattag」)
    static func displayName(_ sender: Sender, title: String) -> String {
        if !sender.name.isEmpty { return sender.name }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Lattag" : t
    }

    /// 通信通知の もと(1対1 なので 受け手 ・ グループ名 なし)
    static func intent(sender: Sender, title: String, body: String, avatar: Data?) -> INSendMessageIntent {
        let image = avatar.map { INImage(imageData: $0) }
        let person = INPerson(personHandle: INPersonHandle(value: sender.uid, type: .unknown), nameComponents: nil,
                              displayName: displayName(sender, title: title), image: image, contactIdentifier: nil, customIdentifier: sender.uid)
        let intent = INSendMessageIntent(recipients: nil, outgoingMessageType: .outgoingMessageText, content: body, speakableGroupName: nil,
                                         conversationIdentifier: conversationID(sender), serviceName: nil, sender: person, attachments: nil)
        if let image { intent.setImage(image, forParameterNamed: \.sender) }
        return intent
    }

    // MARK: 顔(拡張の Caches に のこす)

    /// 顔を 置く 所(拡張 ・ アプリ それぞれの Caches。iCloud の バックアップに 入らない)
    static func cacheDirectory() -> URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("dm-avatars", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func cacheFile(_ uid: String, in dir: URL) -> URL {
        dir.appendingPathComponent(uid.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" } + ".img")
    }

    /// 画像として 使えるか(JPEG ・ PNG の 頭 ・ 大きさ)
    static func looksLikeImage(_ d: Data) -> Bool {
        guard d.count > 8, d.count <= maxAvatarBytes else { return false }
        let b = [UInt8](d.prefix(4))
        return (b[0] == 0xff && b[1] == 0xd8) || (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47)
    }

    /// 顔の 画像:URL から とる(とれたら 置く)→ だめなら 前に 置いた 物 → 無ければ nil
    static func avatarData(for sender: Sender, cacheDir: URL, session: URLSession = .shared) async -> Data? {
        let file = cacheFile(sender.uid, in: cacheDir)
        if let url = sender.avatarURL {
            var req = URLRequest(url: url)
            req.timeoutInterval = avatarTimeout
            if let (d, r) = try? await session.data(for: req), (r as? HTTPURLResponse)?.statusCode == 200, looksLikeImage(d) {
                try? d.write(to: file, options: .atomic)
                return d
            }
        }
        if let d = try? Data(contentsOf: file), looksLikeImage(d) { return d }
        return nil
    }

    /// 通知を 通信通知に 作りかえる(できなければ 元の まま)。拡張から 呼ぶ
    static func communicationContent(_ content: UNNotificationContent, sender: Sender, avatar: Data?) async -> UNNotificationContent {
        let intent = intent(sender: sender, title: content.title, body: content.body, avatar: avatar)
        let interaction = INInteraction(intent: intent, response: nil)
        interaction.direction = .incoming
        try? await interaction.donate()
        return (try? content.updating(from: intent)) ?? content
    }
}
