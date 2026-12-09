import UserNotifications

/// 段階82:通知の 拡張。DM(kind = "dm")の 通知だけ 相手の 顔 + 名前 + 本文の 通信通知に 作りかえる(決まりは DMNotificationContent)。
/// ほかの 通知は さわらない。時間切れ(serviceExtensionTimeWillExpire)の 時は 元の 通知(名前 + 本文)を そのまま 出す
final class NotificationService: UNNotificationServiceExtension {
    private let lock = NSLock()
    private var handler: ((UNNotificationContent) -> Void)?
    private var original: UNNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        let content = request.content
        lock.lock(); handler = contentHandler; original = content; lock.unlock()
        guard let sender = DMNotificationContent.sender(from: content.userInfo) else { finish(content); return }
        Task {
            let avatar = await DMNotificationContent.avatarData(for: sender, cacheDir: DMNotificationContent.cacheDirectory())
            let updated = await DMNotificationContent.communicationContent(content, sender: sender, avatar: avatar)
            self.finish(updated)
        }
    }

    override func serviceExtensionTimeWillExpire() {
        lock.lock(); let c = original; lock.unlock()
        if let c { finish(c) }
    }

    /// 1回 だけ 返す
    private func finish(_ content: UNNotificationContent) {
        lock.lock(); let h = handler; handler = nil; lock.unlock()
        h?(content)
    }
}
