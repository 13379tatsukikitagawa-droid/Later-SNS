import Foundation

/// v108 §5:リンクの ドメインと ストアの URL を 1か所に まとめる(独自ドメインに かえる 時は ここだけ)。
enum AppLinks {
    /// いまの 共有リンクの ドメイン(Firebase Hosting)
    static let webHost = "later-app-f2606.firebaseapp.com"
    /// v109:Worker が 返す リンク(ページ ・ OGP ・ AASA)。前の webHost の リンクも ひらく
    static let workerHost = "later-social.later-social.workers.dev"
    static let acceptedHosts: Set<String> = [webHost, workerHost]
    /// 公開前は TestFlight の 公開リンク(あれば)に かえる
    static let storeURL = "https://apps.apple.com/app/id6797838593"

    static func friendURL(handle: String) -> URL? { URL(string: "https://\(webHost)/u/\(handle)?openExternalBrowser=1") }
    static func tripURL(token: String) -> URL? { URL(string: "https://\(webHost)/t/\(token)?openExternalBrowser=1") }

    enum Link: Equatable { case friend(handle: String), trip(token: String), invite(code: String) }

    /// 招待リンク(`/i/<コード>`)を 受ける ドメイン:lattag-server の ドメイン(dev は workers.dev・本番は lattag.app を 買って から)。Release は 空(受けない)
    /// Info.plist の `LattagInviteHost`(ビルド設定 `LATTAG_INVITE_HOST`)。dev は workers.dev・本番は lattag.app(API は api.lattag.app で ちがう ため 別に 持つ)
    static var inviteHost: String? {
        guard LattagAPI.enabled, let h = Bundle.main.object(forInfoDictionaryKey: "LattagInviteHost") as? String, !h.isEmpty else { return nil }
        return h.lowercased()
    }
    static func inviteURL(code: String) -> URL? { inviteHost.flatMap { URL(string: "https://\($0)/i/\(code)") } }

    /// どの ドメインの `/u/<ID>` `/t/<トークン>` も うけとる(持って いない ドメインの リンクは 受けない)
    static func parse(_ url: URL) -> Link? {
        // ページの「アプリで ひらく」:later://u/<ID> ・ later://t/<トークン>
        if Brand.isOurScheme(url), let h = url.host?.lowercased(), h == "u" || h == "t" {
            let id = url.lastPathComponent
            guard !id.isEmpty, id != "/", id.count <= 40 else { return nil }
            if h == "t" { return .trip(token: id) }
            let n = HandleRules.normalize(id)
            return HandleRules.validate(n) == nil ? .friend(handle: n) : nil
        }
        // 招待リンク:lattag://i/<コード> または https://<lattag-server>/i/<コード>
        if Brand.isOurScheme(url), url.host?.lowercased() == "i", LattagAPI.enabled {
            let c = url.lastPathComponent
            return LattagInvite.isValid(code: c) ? .invite(code: c) : nil
        }
        if let host = url.host?.lowercased(), host == inviteHost {
            let p = url.pathComponents.filter { $0 != "/" }
            return (p.count == 2 && p[0] == "i" && LattagInvite.isValid(code: p[1])) ? .invite(code: p[1]) : nil
        }
        guard let host = url.host?.lowercased(), acceptedHosts.contains(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, !parts[1].isEmpty, parts[1].count <= 40 else { return nil }
        switch parts[0] {
        case "u":
            let h = HandleRules.normalize(parts[1])
            return HandleRules.validate(h) == nil ? .friend(handle: h) : nil
        case "t": return .trip(token: parts[1])
        default: return nil
        }
    }

    /// 貼りつけた 文から(`/u/…` `/t/…` の どちらも)
    static func parse(text: String) -> Link? {
        text.split(whereSeparator: { $0.isWhitespace }).lazy.compactMap { URL(string: String($0)) }.compactMap { parse($0) }.first
    }
}
