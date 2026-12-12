import Testing
import Foundation
import UIKit
@testable import Later_再度

// 段階15:さがす・予告・送るリンク(F-D-06 ・ F-D-22 ・ F-D-23 ・ F-C-07 ・ F-F-11 ・ F-F-19)。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage03aFixesTests と 同じ やり方)。

private enum Stage15Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

private func hit(_ name: String, _ handle: String) -> UserDirectoryService.Hit {
    .init(profile: .init(id: UUID(), name: name, username: handle, bio: "", avatarData: nil, cloudKitUserRecordName: "uid_" + handle), kind: .exact)
}

// MARK: F-D-06 / F-D-23 本物の 検索欄の 状態

struct Stage15SearchStateTests {
    @Test("欄の字と注意(質問28 = B:名前か@IDでさがす・名前で出ない人も@IDをぜんぶ入れると出ます)")
    func copyMatchesV170() {
        #expect(FriendSearchV170.placeholder == "名前か@IDでさがす")
        #expect(FriendSearchV170.searchNote == "名前で出ない人も、@IDをぜんぶ入れると出ます")
        #expect(FriendSearchV170.notFoundText == "見つかりませんでした。招待リンクを送りましょう")
        #expect(FriendSearchV170.mineTitle == "これはあなたのIDです")
        #expect(FriendSearchV170.failedTitle == "つながりませんでした")
    }

    @Test("打っている間はさがさない(typing)。空にもどるとidle。同じ字は何もしない")
    func typingDoesNotSearch() {
        var s = FriendSearchV170.State()
        let a = s.edit("yu")
        #expect(a && s.phase == .typing)
        let b = s.edit("yu ")                    // 前後の 空白だけの ちがいは 同じ 字
        #expect(!b)
        let c = s.edit("")
        #expect(c && s.phase == .idle)
    }

    @Test("「検索」を押した時だけsearchingになり、空ではさがさない")
    func submitStartsSearch() {
        var s = FriendSearchV170.State()
        let none = s.submit("   ")
        #expect(none == nil)
        s.edit("yui_0412")
        let g = s.submit("yui_0412")
        #expect(g != nil)
        #expect(s.phase == .searching)
        #expect(s.hits.isEmpty)
    }

    @Test("字を変えたら前の結果を消し、古い返事は捨てる")
    func editClearsAndDropsStale() {
        var s = FriendSearchV170.State()
        s.edit("yui")
        let g1 = s.submit("yui")!
        let used = s.finish(.hits([hit("ゆい", "yui")]), generation: g1)
        #expect(used && s.phase == .found && s.hits.count == 1)
        s.edit("yui_0")                                    // 字が 変わった → 結果は 消える
        #expect(s.hits.isEmpty && s.phase == .typing)
        let g2 = s.submit("yui_0")!
        s.edit("yui_04")                                   // さがしている 間に 字が 変わった
        let stale = s.finish(.hits([hit("ゆい", "yui_0")]), generation: g2)
        #expect(!stale && s.phase == .typing && s.hits.isEmpty)
    }

    @Test("失敗・自分・いないは別の状態(空の結果にまとめない)。返事は1回だけ使う")
    func outcomesAreDistinct() {
        func end(_ o: UserDirectoryService.SearchOutcome) -> FriendSearchV170.Phase {
            var s = FriendSearchV170.State(); s.edit("a_user"); let g = s.submit("a_user")!
            let first = s.finish(o, generation: g)
            let second = s.finish(o, generation: g)      // 2回目は 使わない(読みあげも 1回)
            #expect(first && !second)
            return s.phase
        }
        #expect(end(.failed) == .failed)
        #expect(end(.mine) == .mine)
        #expect(end(.notFound) == .notFound)
        #expect(end(.hits([])) == .notFound)
        #expect(end(.notID) == .notID)
        #expect(end(.hits([hit("ゆい", "yui")])) == .found)
    }

    @Test("読みあげは終わった時だけ(さがしている間は読まない)")
    func announcementOnlyWhenDone() {
        #expect(FriendSearchV170.announcement(.searching, hits: []) == nil)
        #expect(FriendSearchV170.announcement(.typing, hits: []) == nil)
        #expect(FriendSearchV170.announcement(.failed, hits: [])?.contains("つながりませんでした") == true)
        #expect(FriendSearchV170.announcement(.mine, hits: []) == "これはあなたのIDです")
        #expect(FriendSearchV170.announcement(.found, hits: [hit("ゆい", "yui_0412")])?.contains("@yui_0412") == true)
    }

    @Test("自分のIDは通信せずに「自分」になる")
    func ownHandleIsMine() async {
        let r = await UserDirectoryService.searchOutcome("@Me_User", myHandle: "me_user")
        if case .mine = r {} else { Issue.record("自分の ID が mine に ならない") }
    }

    @Test("本物の検索欄:「検索」はすぐ・打つ間は0.3秒止まったら・送信中は押せない・古いシートとDEBUGの道は消えた")
    func liveFieldSource() throws {
        guard let v = Stage15Source.text("Today/V64/FriendsV68View.swift"),
              let dbg = Stage15Source.text("Today/V165/FriendNoticeV165.swift") else { return }
        #expect(v.contains(".onSubmit { submitSearch() }"))
        #expect(!v.contains("runSearch"))
        #expect(v.contains("try? await Task.sleep(for: PeopleSearchRules.debounce)"))
        #expect(v.contains(".disabled(busy ||"))
        #expect(!v.contains("FriendIDSearchSheet") && !v.contains("showsID"))
        #expect(!v.contains("名前 か @ID で さがす"))
        #expect(!dbg.contains("FriendIDSearchSheet") && dbg.contains("FriendsV68View("))
    }
}

// MARK: F-C-07 予告カード

struct Stage15TeaserTests {
    @Test("Guessは「リンクから予想」。@IDは小さく入る(なければ出さない)")
    func teaserCopy() {
        #expect(TeaserRulesV152.guessHint == "リンクから予想")
        #expect(TeaserRulesV152.handleLabel("tatsuki") == "@tatsuki")
        #expect(TeaserRulesV152.handleLabel("@tatsuki") == "@tatsuki")
        #expect(TeaserRulesV152.handleLabel("  ") == nil)
        #expect(TeaserRulesV152.stickerNote.contains("リンク"))
    }

    @Test("送る時にストーリー用の招待リンク(申請制)をコピーする")
    func teaserUsesStoryLink() throws {
        guard let t = Stage15Source.text("Today/V152/TeaserV152.swift") else { return }
        #expect(!t.contains("タップして予想"))
        // 段階95:予告は Lattag の ストーリーへ(画像は 作らない)。ほかの アプリへは「リンクをコピー」で ストーリー用の 招待リンク だけ
        #expect(t.contains("splitLinks"))
        #expect(t.contains("UIPasteboard.general.string = links.story.absoluteString"))
        #expect(!t.contains("ShareSheet(") && !t.contains("LTExportImage"))
    }
}

// MARK: F-F-11 / F-F-19 送るリンクの ドメイン

struct Stage15LinkHostTests {
    private static let oldHosts = ["firebaseapp.com", "later-social"]

    @Test("Tripのリンクは招待リンクと同じドメイン(firebaseapp.comとlater-socialで作らない)")
    func tripLinkHost() {
        #expect(AppLinks.tripHost == (AppLinks.inviteHost ?? AppLinks.webHost))
        guard AppLinks.inviteHost != nil else { return }      // 招待リンクの ドメインが ない 設定では 前の まま
        for s in [AppLinks.tripLink(key: "#maple24"), TripLinkV143.shortURL(token: "maple24"), TripKeyLink.url(forKey: "maple24"),
                  AppLinks.tripURL(token: "maple24")?.absoluteString ?? "",
                  ShareTextV108.trip(host: "", name: "大阪", dates: nil, members: nil, key: "maple24")] {
            #expect(!Self.oldHosts.contains { s.contains($0) }, "\(s)")
            #expect(s.contains("/t/maple24"))
        }
    }

    @Test("招待リンクのドメインの /t/<KEY> を受ける・前のリンクも受ける")
    func parsesTripOnInviteHost() {
        #expect(AppLinks.parse(URL(string: "https://later-app-f2606.firebaseapp.com/t/maple24")!) == .trip(token: "maple24"))
        guard let h = AppLinks.inviteHost else { return }
        #expect(AppLinks.parse(URL(string: "https://\(h)/t/maple24")!) == .trip(token: "maple24"))
        #expect(TripKeyLink.key(from: AppLinks.tripLink(key: "maple24")) == "maple24")
        #expect(AppLinks.parse(URL(string: "https://\(h)/x/maple24")!) == nil)
    }

    @Test("新しいTripの「リンクで追加」はv164の文(古いshareMessageではない)")
    func newTripShareText() {
        let link = AppLinks.tripLink(key: "maple24")
        #expect(TripNewShareV143.text(name: "大阪", link: link) == "「大阪」の写真、みんなで撮ろう\n\(link)")
        #expect(TripNewShareV143.text(name: "大阪", link: nil) == "「大阪」の写真、みんなで撮ろう")
        #expect(!TripNewShareV143.text(name: "大阪", link: link).contains("招待されました"))
    }

    @Test("Tripのリンクをlater-socialで作らない・のばさない(前の版のリンクを読むだけはのこす)")
    func noLaterSocialTripCreation() throws {
        for f in ["Today/V134/TripNewV143.swift", "Today/V134/TripLinkV143.swift", "Today/QRScanView.swift", "Today/V64/InboxV108View.swift", "CloudKit/SocialClient.swift"] {
            guard let t = Stage15Source.text(f) else { continue }
            #expect(!t.contains("createTripLink") && !t.contains("extendTripLink"), "\(f)")
        }
        for f in ["Today/V134/TripLinkV143.swift", "Today/QRScanView.swift", "Today/V64/InboxV108View.swift"] {
            guard let t = Stage15Source.text(f) else { continue }
            #expect(!t.contains("AppLinks.workerHost"), "\(f)")       // リンクを 作る 時に later-social の ドメインを 使わない
        }
        if let n = Stage15Source.text("Today/V134/TripNewV143.swift") {
            #expect(!n.contains("AppLinks.workerHost") && !n.contains("InviteConfig.shareMessage"))
        }
        if let i = Stage15Source.text("Today/V64/IntroScenesV99.swift") { #expect(!i.contains("firebaseapp.com/t/")) }
        if let q = Stage15Source.text("Today/FriendQRScanView.swift") { #expect(q.contains("LattagInvite.myLink")) }
        for f in ["Today/QRScanView.swift", "Today/V64/InboxV108View.swift"] {     // 読む 所は 1つの 手伝い(前の 版の トークンも KEY に)
            guard let t = Stage15Source.text(f) else { continue }
            #expect(t.contains("TripLinkV143.key(forToken:"), "\(f)")
        }
    }

    @Test("前の版のlater-socialの /t/<トークン> は受けて、later-socialで読む(KEYの形はそのまま)")
    @MainActor
    func legacyTokenStillResolves() {
        let old = URL(string: "https://\(AppLinks.workerHost)/t/Kx7Qm2pLx9?openExternalBrowser=1")!
        #expect(AppLinks.parse(old) == .trip(token: "Kx7Qm2pLx9"))
        #expect(TripKeyLink.key(from: old.absoluteString) == "Kx7Qm2pLx9")
        #expect(TripLinkV143.needsLegacyResolve("Kx7Qm2pLx9"))          // KEY の 形では ない → later-social に 1回 聞く
        #expect(!TripLinkV143.needsLegacyResolve("maple24"))
        #expect(!TripLinkV143.needsLegacyResolve("hikari-2741"))
        #expect(!TripLinkV143.needsLegacyResolve("peach-meadow-river-3827"))
        #expect(AppLinks.parse(URL(string: "https://later-app-f2606.firebaseapp.com/t/maple24")!) == .trip(token: "maple24"))
        #expect(AppLinks.parse(URL(string: "lattag://t/maple24")!) == .trip(token: "maple24"))   // /t/ の ページの「アプリで開く」
    }

    @Test("予告の共有は行き先でリンクを分ける(メッセージ・LINE・AirDrop・コピー=すぐ友だち/ほか=申請)")
    func teaserSplitsByTarget() {
        let direct = URL(string: "https://lattag.test/i/AAAAAAAAAAAA")!, story = URL(string: "https://lattag.test/i/BBBBBBBBBBBB")!
        let item = LattagShareItem.friendInvite(name: "", direct: direct, story: story)
        #expect(item.text(for: .message).contains(direct.absoluteString))
        #expect(item.text(for: .copyToPasteboard).contains(direct.absoluteString))
        #expect(item.text(for: UIActivity.ActivityType("com.burbn.instagram.shareextension")).contains(story.absoluteString))
        if let t = Stage15Source.text("Today/V152/TeaserV152.swift") { #expect(t.contains("\"/v1/teasers\"")) }      // 段階95:予告は Lattag の ストーリー
    }
}
