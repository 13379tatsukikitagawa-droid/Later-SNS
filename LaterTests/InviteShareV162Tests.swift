import Testing
import Foundation
import UIKit
@testable import Later_再度

/// v162:共有文・QR・アプリ内の QR 読み取りが、古い `/u/<handle>`(firebaseapp.com)ではなく 招待リンク `/i/<コード>` に なる
struct InviteShareV162Tests {
    private let code = "Kx7Qm2pLx9R4"

    @Test func 共有文は_名前が待ってる_1行と_リンクだけ() throws {
        let link = URL(string: "https://lattag.app/i/\(code)")!
        let t = ShareTextV108.friend(name: "ゆい", link: link)
        #expect(t == "ゆいが Lattag で待ってる\nhttps://lattag.app/i/\(code)")                  // 1行 + 改行 1つ + リンク
        #expect(!t.contains("\n\n") && !t.contains("タップで") && !t.contains("openExternalBrowser"))
        #expect(!t.contains("9:00") && !t.contains("あした"))                                  // 日付・時刻は 文に 書かない
        #expect(!t.contains("firebaseapp.com") && !t.contains("/u/") && !t.contains("workers.dev"))
        print("【共有文の例】\n" + t + "\n")
    }

    @Test func openExternalBrowser_は_1回だけ_ほかの引数は_のこす() {
        let u = URL(string: "https://lattag.app/i/\(code)")!
        let a = ShareTextV108.withExternalBrowser(u)
        #expect(a.absoluteString == "https://lattag.app/i/\(code)?openExternalBrowser=1")
        #expect(ShareTextV108.withExternalBrowser(a) == a)                                    // 2回 かけても 同じ
        #expect(ShareTextV108.withExternalBrowser(URL(string: "https://lattag.app/i/\(code)?x=1")!).absoluteString == "https://lattag.app/i/\(code)?x=1&openExternalBrowser=1")
    }

    @Test func 共有文の_リンクは_アプリが_そのまま_読める() throws {
        let host = try #require(AppLinks.inviteHost)                                          // Debug は dev・Release は lattag.app
        let link = try #require(AppLinks.inviteURL(code: code))
        let text = ShareTextV108.friend(name: "ゆい", link: link)
        #expect(AppLinks.parse(text: text) == .invite(code: code))                            // 貼りつけた 文からも コードを 取れる
        #expect(link.host == host && link.path == "/i/\(code)")
    }

    @Test func アプリ内の_QR_読み取りは_招待リンクを_読める() throws {
        let link = try #require(AppLinks.inviteURL(code: code))
        #expect(FriendQRScanView.inviteCode(from: link) == code)
        #expect(FriendQRScanView.inviteCode(from: URL(string: "lattag://i/\(code)")!) == code)
        #expect(FriendQRScanView.handle(from: link) == nil)                                   // 人の ID としては 扱わない
        #expect(FriendQRScanView.inviteCode(from: URL(string: "https://evil.example/i/\(code)")!) == nil)
        #expect(FriendQRScanView.inviteCode(from: URL(string: "https://\(link.host!)/i/short")!) == nil)
        // 前から ある QR(/u/<ID>)は そのまま 読める
        #expect(FriendQRScanView.handle(from: URL(string: "https://later-app-f2606.firebaseapp.com/u/yui_0612")!) == "yui_0612")
        #expect(FriendQRScanView.inviteCode(from: URL(string: "https://later-app-f2606.firebaseapp.com/u/yui_0612")!) == nil)
    }

    @Test func 招待リンクの_QR_は_読める() throws {
        let link = try #require(AppLinks.inviteURL(code: code)).absoluteString               // QR には ?openExternalBrowser を つけない
        let img = try #require(QRImage.make(link))
        #expect(StyledQRTests.read(try #require(img.cgImage)) == link)
        #expect(!link.contains("openExternalBrowser"))
    }

    @Test func 招待リンクの_おぼえは_ログアウトで_消える() {
        LattagInvite.clearCache()
        #expect(LattagInvite.cachedLink == nil)
        #expect(FriendRules.linkFailedMessage.contains("リンクを 作れませんでした"))
    }

    /// Release の 共有・QR・ストーリーの コードが 古い firebaseapp.com / later-social の リンクを 新しく 作らない
    @Test func 共有の_入口の_ソースは_古い_リンクを_作らない() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent("Later 再度.xcodeproj").path) else { return }
        // API モードの 分岐(isAPI)の あと、古い friendURL / shareLink に 落ちて いない ことを 見る(落ちる のは isAPI で ない 版だけ)
        for f in ["Today/V64/ProfileV82View.swift", "Today/V64/FriendsV68View.swift", "Today/V64/SelfQRChekiV92View.swift"] {
            let text = try String(contentsOf: root.appendingPathComponent(f), encoding: .utf8)
            #expect(!text.contains("FriendRules.shareItem(myName"), "\(f) に 古い shareItem が のこって いる")
        }
        let qr = try String(contentsOf: root.appendingPathComponent("Today/V64/SelfQRChekiV92View.swift"), encoding: .utf8)
        #expect(qr.contains("SocialBackend.isAPI") && qr.contains("LattagInvite.myLink"))
    }
}
