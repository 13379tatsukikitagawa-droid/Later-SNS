import SwiftUI
import SwiftData

// v143 Phase 4:Trip の QR の 中身(決定 2026-11-28)。
// 1. 短い リンク https://<招待リンクの ドメイン>/t/<KEY>(F-F-19:lattag-server。KEY の 期限は サーバーの trip_invites)→ 誤り訂正 H
// 2. 作れない 時(オフライン・サインイン前)は 長い later://join?shareUrl=… → 誤り訂正 M(点が 細かく なりすぎない ように)
// 持ち主の 承認は 足さない(参加は 今の 確認シート → 参加の 流れ)。

enum TripLinkV143 {
    struct Resolved: Equatable {
        var text: String
        var correction: LattagQR.Correction
        var isShort: Bool
    }

    /// F-F-19:短い リンク = lattag-server の /t/<KEY>(later-social の トークンは 作らない)
    static func shortURL(token: String) -> String { AppLinks.tripLink(key: token) }

    /// 短い リンク(KEY が あれば)。KEY が とれなければ 長い リンク。どちらも 作れなければ nil
    @MainActor
    static func resolve(group: LaterGroup, me: UserProfile?, context: ModelContext) async -> Resolved? {
        _ = me
        if let key = try? await GroupInviteService.passphrase(for: group, context: context) {
            return .init(text: shortURL(token: key), correction: .h, isShort: true)
        }
        if let url = try? await GroupInviteService.link(for: group, context: context) {
            let long = InviteConfig.shareURL(from: url) ?? url
            return .init(text: long.absoluteString, correction: .m, isShort: false)
        }
        return nil
    }

    /// 読みとった 短い リンク(/t/<KEY> ・ 前の 版の /t/<トークン>)から 参加できる CKShare の URL を 引く
    static func shareURL(fromScanned code: String) async -> URL? {
        guard let token = TripKeyLink.key(from: code) else { return nil }
        let key = await key(forToken: token).key
        return try? await GroupInviteService.resolve(passphrase: key, timeout: 10)
    }

    struct TokenKey: Equatable { var key: String; var groupName: String?; var fromName: String? }

    /// リンクの 中身 → KEY。KEY の 形なら そのまま。そうで なければ 前の 版が 送った later-social の トークン として 1回だけ 引く(読むだけ)
    @MainActor
    static func key(forToken token: String) async -> TokenKey {
        if needsLegacyResolve(token) == false { return .init(key: token) }
        if let w = await SocialClient.resolveTripLink(token: token) { return .init(key: w.key, groupName: w.groupName, fromName: w.fromName) }
        return .init(key: token)
    }

    /// 前の 版の トークンか(KEY の 形では ない)
    @MainActor
    static func needsLegacyResolve(_ token: String) -> Bool {
        !GroupInviteService.isPassphrase(GroupInviteService.normalizePassphrase(token))
    }
}
