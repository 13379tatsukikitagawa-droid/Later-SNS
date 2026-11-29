import SwiftUI
import SwiftData

// v143 Phase 4:Trip の QR の 中身(決定 2026-11-28)。
// 1. Worker の 短い リンク https://<workerHost>/t/<トークン>(期限つき・24時間。開く たびに のばす)→ 誤り訂正 H
// 2. 作れない 時(オフライン・サインイン前)は 長い later://join?shareUrl=… → 誤り訂正 M(点が 細かく なりすぎない ように)
// 持ち主の 承認は 足さない(参加は 今の 確認シート → 参加の 流れ)。

enum TripLinkV143 {
    struct Resolved: Equatable {
        var text: String
        var correction: LattagQR.Correction
        var isShort: Bool
    }

    private static func tokenKey(_ id: UUID) -> String { "tripQRToken.v143.\(id.uuidString)" }

    static func shortURL(token: String) -> String { "https://\(AppLinks.workerHost)/t/\(token)" }

    /// 作る(または のばす)。短い リンクが 作れなければ 長い リンク。どちらも 作れなければ nil
    @MainActor
    static func resolve(group: LaterGroup, me: UserProfile?, context: ModelContext) async -> Resolved? {
        if let key = try? await GroupInviteService.passphrase(for: group, context: context) {
            if let token = UserDefaults.standard.string(forKey: tokenKey(group.id)), await SocialClient.extendTripLink(token: token) {
                return .init(text: shortURL(token: token), correction: .h, isShort: true)
            }
            let f = DateFormatter(); f.dateFormat = "M/d"
            let dates = [group.tripStart, group.tripEnd].compactMap { $0 }.map { f.string(from: $0) }.joined(separator: "〜")
            if let token = await SocialClient.createTripLink(key: key, groupName: group.name, fromName: me?.name ?? "", dates: dates, members: group.members.count) {
                UserDefaults.standard.set(token, forKey: tokenKey(group.id))
                return .init(text: shortURL(token: token), correction: .h, isShort: true)
            }
        }
        if let url = try? await GroupInviteService.link(for: group, context: context) {
            let long = InviteConfig.shareURL(from: url) ?? url
            return .init(text: long.absoluteString, correction: .m, isShort: false)
        }
        return nil
    }

    /// 読みとった 短い リンク(/t/<トークン>)から 参加できる CKShare の URL を 引く。
    /// 古い 形(トークンが そのまま 合言葉)も 受ける
    static func shareURL(fromScanned code: String) async -> URL? {
        guard let token = TripKeyLink.key(from: code) else { return nil }
        let key = await SocialClient.resolveTripLink(token: token)?.key ?? token
        return try? await GroupInviteService.resolve(passphrase: key, timeout: 10)
    }
}
