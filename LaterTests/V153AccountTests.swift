import Testing
import Foundation
@testable import Later_再度

/// 本番(Release)のアカウント:登録の本文・端末の種類・@ID の文言・Trip カードを送らない・ログアウトで消える
@MainActor
struct V153AccountTests {
    @Test func 登録の本文は_名前20文字_タグ3つ10文字_規約の版つき() {
        let b = LattagAccount.body(handle: "yui_0612", name: String(repeating: "あ", count: 30), tags: ["朝型", "", "a", "bbbbbbbbbbbbbbbb", "x"])
        #expect(b["handle"] as? String == "yui_0612")
        #expect((b["display_name"] as? String)?.count == 20)
        let tags = b["tags"] as? [[String: String]]
        #expect(tags?.count == 3)
        #expect(tags?.first?["t"] == "朝型")
        #expect(b["terms_version"] as? String == LattagAccount.termsVersion)
        #expect(LattagAccount.termsVersion == "2026-12-01")
    }

    @Test func 名前が空なら_Lattag_に() {
        #expect(LattagAccount.body(handle: "abc", name: "  ", tags: [])["display_name"] as? String == "Lattag")
    }

    @Test func 端末の種類は_署名の_aps_environment_で決める() {
        let dev = "<dict><key>Entitlements</key><dict><key>aps-environment</key>\n\t<string>development</string></dict></dict>"
        let prod = "<dict><key>aps-environment</key><string>production</string></dict>"
        #expect(APNsEnvironment.parse(dev) == "development")
        #expect(APNsEnvironment.parse(prod) == "production")
        #expect(APNsEnvironment.parse("<dict><key>get-task-allow</key><true/></dict>") == nil)
        #expect(APNsEnvironment.parse("<key>aps-environment</key><string>weird</string>") == nil)
        #expect(LattagAccount.deviceEnv == "development")          // テストは シミュレーター
    }

    @Test func API_モードでない_間は_カードは_そのまま() {
        #expect(FriendCloud.cardsAvailable)                       // テストの 中は CloudKit
        #expect(FriendCloud.cardsUnavailableNote.contains("QR"))
    }

    @Test func ログアウトの掃除は_ひらいた記録と控えを消す() {
        UserDefaults.standard.set(true, forKey: SocialBackend.overrideKey)
        defer { UserDefaults.standard.removeObject(forKey: SocialBackend.overrideKey); LattagOpenState.clear() }
        LattagOpenState.record(serverID: "s1", captureMs: 1, at: Date())
        RosterCache.save(.init(friends: [.init(uid: "u", handle: "h", name: "n", avatarUrl: nil)], requests: []))
        LattagInvitePending.set("abcdefghijkl")
        LattagAccount.wipeLocalCaches()
        #expect(LattagOpenState.all.isEmpty)
        #expect(RosterCache.load() == nil)
        #expect(LattagInvitePending.code == nil)
        #expect(FriendFeedStore.shared.posts.isEmpty)
    }
}
