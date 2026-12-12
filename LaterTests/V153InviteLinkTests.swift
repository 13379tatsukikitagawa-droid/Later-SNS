import Testing
import Foundation
@testable import Later_再度

/// 招待リンク:どの 形の リンクを 受けるか(持って いない ドメインは 受けない)
@MainActor
struct V153InviteLinkTests {
    private let code = "Kx7Qm2pLx9Rt"

    @Test func コードの形は_12文字の英数字() {
        #expect(LattagInvite.isValid(code: code))
        #expect(!LattagInvite.isValid(code: "short"))
        #expect(!LattagInvite.isValid(code: "Kx7Qm2pLx9R/"))
        #expect(!LattagInvite.isValid(code: "Kx7Qm2pLx9Rtt"))
    }

    @Test func サーバーの_ドメインと_アプリの_スキームの_リンクを受ける() throws {
        let host = try #require(AppLinks.inviteHost)                       // Debug は dev の workers.dev
        #expect(AppLinks.parse(URL(string: "https://\(host)/i/\(code)")!) == .invite(code: code))
        #expect(AppLinks.parse(URL(string: "lattag://i/\(code)")!) == .invite(code: code))
        #expect(AppLinks.inviteURL(code: code)?.absoluteString == "https://\(host)/i/\(code)")
    }

    @Test func 持っていない_ドメイン_まちがった_形は_受けない() throws {
        let host = try #require(AppLinks.inviteHost)
        #expect(AppLinks.parse(URL(string: "https://lattag.app/i/\(code)")!) == nil)            // まだ 買って いない ドメイン
        #expect(AppLinks.parse(URL(string: "https://evil.example/i/\(code)")!) == nil)
        #expect(AppLinks.parse(URL(string: "https://\(host)/i/short")!) == nil)
        #expect(AppLinks.parse(URL(string: "https://\(host)/x/\(code)")!) == nil)
        #expect(AppLinks.parse(URL(string: "https://\(host)/i/\(code)/extra")!) == nil)
        #expect(AppLinks.parse(URL(string: "lattag://i/short")!) == nil)
    }

    @Test func 前から_ある_リンクは_そのまま() {
        #expect(AppLinks.parse(URL(string: "https://later-app-f2606.firebaseapp.com/u/yui_0612")!) == .friend(handle: "yui_0612"))
        #expect(AppLinks.parse(URL(string: "https://later-app-f2606.firebaseapp.com/t/maple24")!) == .trip(token: "maple24"))
    }

    @Test func 控えた_コードは_消せる() {
        LattagInvitePending.set(code)
        #expect(LattagInvitePending.code == code)
        LattagInvitePending.clear()
        #expect(LattagInvitePending.code == nil)
    }
}
