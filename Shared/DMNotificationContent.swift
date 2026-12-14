import Foundation
import Intents
import UserNotifications
import UIKit

/// 段階82 → 段階91:人から 来る 通知を iOS の 通信通知(Communication Notifications)に する 決まり。
/// アプリと 通知の 拡張(LattagNotificationService)で 同じ ファイルを 使う(アプリ側は テスト ・ Trip の チャットの 端末の 通知)。
///  - サーバー(lattag-server push.ts の sendFriendPush)は 人の 通知(申請 ・ 承認 ・ フォロー ・ Trip の 招待 ・ DM ・ 投稿 ・ コメント ・ ステッカー)に
///    題 = 相手の 名前 ・ 本文 = 中身 ・ mutable-content: 1 ・ thread-id と、拡張が 読む lt.kind ・ lt.from ・ lt.name ・ lt.avatar(1時間の 署名つき URL)・
///    lt.thread ・ lt.group(グループ名)を 入れる。DM は 古い 版の senderName ・ senderAvatar も(段階82)
///  - 拡張は 相手の 顔を とって INSendMessageIntent(送り主 = INPerson + INImage)を 作り、`content.updating(from:)` で 通知を 作りかえる
///    → ほかの メッセージアプリと 同じく 左に 相手の 顔(右下に 小さな Lattag の アイコン)・ 題に 名前 ・ 本文に 中身
///  - 顔が とれない(電波なし ・ URL の 期限切れ ・ アイコンなし)時は 前に とった 顔(拡張の Caches)・ それも 無ければ 名前の 1文字 + 色の 丸(LTAvatar と 同じ 色)
///  - 押した 時の 行き先は userInfo の まま(kind ・ fromUid → FriendPushRouteV170)
nonisolated enum FriendNotificationContent {
    struct Sender: Equatable {
        let uid: String
        let name: String
        let avatarURL: URL?
    }

    /// 1つの 通知の 中身(だれから ・ 種類 ・ 会話の 印 ・ グループ名)
    struct Info: Equatable {
        let kind: String
        let sender: Sender
        let conversationID: String
        /// グループの 会話(Trip の チャット)の 名前。1対1 は nil
        let groupName: String?
    }

    /// 顔の 画像の 上限(これより 大きい 物は 使わない)
    static let maxAvatarBytes = 2_000_000
    /// 顔を とりに 行く 時間(拡張の 持ち時間 約 30秒 より ずっと 短く)
    static let avatarTimeout: TimeInterval = 8

    private static func text(_ v: Any?) -> String { (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    private static func https(_ v: Any?) -> URL? { (v as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil } }

    /// 通知の 中身(人から で なければ nil)。lt.* が あれば それ、無ければ 段階82 の DM の 形
    static func info(from userInfo: [AnyHashable: Any]) -> Info? {
        let kind = text(userInfo["lt.kind"]), uid = text(userInfo["lt.from"])
        if !kind.isEmpty, !uid.isEmpty {
            let thread = text(userInfo["lt.thread"]), group = text(userInfo["lt.group"])
            return Info(kind: kind, sender: Sender(uid: uid, name: text(userInfo["lt.name"]), avatarURL: https(userInfo["lt.avatar"])),
                        conversationID: thread.isEmpty ? (kind == "dm" ? "dm." + uid : "p." + uid) : thread,
                        groupName: group.isEmpty ? nil : group)
        }
        guard userInfo["kind"] as? String == "dm", let old = userInfo["fromUid"] as? String, !old.isEmpty else { return nil }
        let sender = Sender(uid: old, name: text(userInfo["senderName"]), avatarURL: https(userInfo["senderAvatar"]))
        return Info(kind: "dm", sender: sender, conversationID: conversationID(sender), groupName: nil)
    }

    /// 送り主(人から で なければ nil)
    static func sender(from userInfo: [AnyHashable: Any]) -> Sender? { info(from: userInfo)?.sender }

    /// DM の 会話の 印(相手ごとに まとめる ・ サーバーの thread-id と 同じ)
    static func conversationID(_ sender: Sender) -> String { "dm." + sender.uid }

    /// 送り主の 名前(サーバーの 名前 → 通知の 題 → 「Lattag」)
    static func displayName(_ sender: Sender, title: String) -> String {
        if !sender.name.isEmpty { return sender.name }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Lattag" : t
    }

    /// 通信通知の もと。1対1 は 受け手 ・ グループ名 なし。グループは グループ名 + 受け手 2人(自分 + 送り主)
    static func intent(info: Info, title: String, body: String, avatar: Data?) -> INSendMessageIntent {
        let image = avatar.map { INImage(imageData: $0) }
        let person = INPerson(personHandle: INPersonHandle(value: info.sender.uid, type: .unknown), nameComponents: nil,
                              displayName: displayName(info.sender, title: title), image: image, contactIdentifier: nil, customIdentifier: info.sender.uid)
        var recipients: [INPerson]?
        var group: INSpeakableString?
        if let name = info.groupName {
            group = INSpeakableString(spokenPhrase: name)
            let me = INPerson(personHandle: INPersonHandle(value: "me", type: .unknown), nameComponents: nil, displayName: nil, image: nil,
                              contactIdentifier: nil, customIdentifier: "me", isMe: true)
            recipients = [me, person]
        }
        let intent = INSendMessageIntent(recipients: recipients, outgoingMessageType: .outgoingMessageText, content: body, speakableGroupName: group,
                                         conversationIdentifier: info.conversationID, serviceName: nil, sender: person, attachments: nil)
        if let image { intent.setImage(image, forParameterNamed: \.sender) }
        return intent
    }

    /// 段階82 の DM(1対1)
    static func intent(sender: Sender, title: String, body: String, avatar: Data?) -> INSendMessageIntent {
        intent(info: Info(kind: "dm", sender: sender, conversationID: conversationID(sender), groupName: nil), title: title, body: body, avatar: avatar)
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

    // MARK: 顔が 無い 時(名前の 1文字 + 色の 丸)

    /// 頭文字の 地の 色(LTColor.frameInitials と 同じ 6色)
    static let initialsPalette: [UInt32] = [0x3A5C07, 0xA8225F, 0x2850B8, 0x4A2FB0, 0x7E4A08, 0x1A6B44]

    /// uid から 色の 番号(LTAvatarRules.colorIndex と 同じ FNV-1a)
    static func initialsColorIndex(for key: String) -> Int {
        var h: UInt32 = 2_166_136_261
        for b in key.utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }
        return Int(h % UInt32(initialsPalette.count))
    }

    /// 名前の 1文字(無ければ「?」)
    static func initial(of name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() } ?? "?"
    }

    /// 名前の 1文字 + 色の 四角の PNG(拡張で 描く ・ iOS が 丸く 切る)
    static func initialsImage(name: String, key: String, side: CGFloat = 120) -> Data? {
        let hex = initialsPalette[initialsColorIndex(for: key.isEmpty ? name : key)]
        let color = UIColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        let s = NSAttributedString(string: initial(of: name), attributes: [.font: UIFont.systemFont(ofSize: side * 0.46, weight: .heavy), .foregroundColor: UIColor.white])
        let size = s.size()
        let image = UIGraphicsImageRenderer(bounds: rect, format: format).image { ctx in
            color.setFill()
            ctx.fill(rect)
            s.draw(at: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2))
        }
        return image.pngData()
    }

    /// 顔(とれた 写真 → 前の 写真 → 頭文字の 丸)
    static func face(for info: Info, title: String, cacheDir: URL, session: URLSession = .shared) async -> Data? {
        if let d = await avatarData(for: info.sender, cacheDir: cacheDir, session: session) { return d }
        return initialsImage(name: displayName(info.sender, title: title), key: info.sender.uid)
    }

    /// 通知を 通信通知に 作りかえる(できなければ 元の まま)。拡張 と アプリ(Trip の チャット)から 呼ぶ
    static func communicationContent(_ content: UNNotificationContent, info: Info, avatar: Data?) async -> UNNotificationContent {
        let intent = intent(info: info, title: content.title, body: content.body, avatar: avatar)
        let interaction = INInteraction(intent: intent, response: nil)
        interaction.direction = .incoming
        try? await interaction.donate()
        return (try? content.updating(from: intent)) ?? content
    }

    /// 段階82 の 形(DM)
    static func communicationContent(_ content: UNNotificationContent, sender: Sender, avatar: Data?) async -> UNNotificationContent {
        await communicationContent(content, info: Info(kind: "dm", sender: sender, conversationID: conversationID(sender), groupName: nil), avatar: avatar)
    }
}

/// 段階82 の 名前(テスト ・ 古い 呼び出し)。中身は FriendNotificationContent
typealias DMNotificationContent = FriendNotificationContent
