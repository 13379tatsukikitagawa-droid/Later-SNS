import Testing
import Foundation
import UIKit
@testable import Later_再度

// 段階8(招待の 道を つなぐ):F-A-02 ・ F-A-04 ・ F-A-05 ・ F-D-05 ・ F-D-09 ・ F-F-10

private let direct = URL(string: "https://lattag.app/i/AAAAAAAAAAAA")!
private let story = URL(string: "https://lattag.app/i/BBBBBBBBBBBB")!
private let sns = UIActivity.ActivityType("com.burbn.instagram.shareextension")

private func source(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

/// F-A-02 ・ F-A-04:初回設定の［LINEで送る］は direct(すぐ友だち)の リンク・共有シートは 行き先で 分ける
@MainActor
struct Stage08OnboardingLineTests {
    @Test("［LINEで送る］の 文は direct の リンク(story の リンクは 入らない)・共有シートで LINE を えらんだ 時と 同じ")
    func lineTextIsDirect() {
        let t = OnboardingInviteRulesV170.lineText(name: "たつき", direct: direct)
        #expect(t.contains(direct.absoluteString))
        #expect(!t.contains(story.absoluteString))
        let item = LattagShareItem.friendInvite(name: "たつき", direct: direct, story: story)
        #expect(t == item.text(for: ShareTargetRulesV170.lineActivity))
        #expect(InviteCardRulesV136.lineURL(text: t)?.scheme == "line")
    }

    @Test("共有シート:メッセージ・LINE・AirDrop・コピーは direct、ほかの 行き先(SNS・わからない)は 申請の リンク")
    func shareSheetSplitsByTarget() {
        let item = LattagShareItem.friendInvite(name: "たつき", direct: direct, story: story)
        for t: UIActivity.ActivityType in [.message, .airDrop, .copyToPasteboard, ShareTargetRulesV170.lineActivity] {
            #expect(item.text(for: t).contains(direct.absoluteString))
            #expect(!item.text(for: t).contains(story.absoluteString))
        }
        for t: UIActivity.ActivityType? in [sns, .mail, nil] {
            #expect(item.text(for: t).contains(story.absoluteString))
            #expect(!item.text(for: t).contains(direct.absoluteString))
        }
    }

    @Test("主ボタンは ライムの［LINEで送る］・「あとで」は 字だけ(かくさない)・API の 時は ストアの URL に 落とさない")
    func frStageButtons() throws {
        #expect(LTCopy.onboardingInviteLine == "LINEで送る")
        #expect(OnboardingInviteRulesV170.skipTitle(connected: false) == "あとで")
        #expect(OnboardingInviteRulesV170.skipTitle(connected: true) == "つぎへ")
        let src = try source("Onboarding/V64/OnboardingV64View.swift")
        #expect(src.contains("Text(LTCopy.onboardingInviteLine) }\n                            .buttonStyle(OBButtonStyle(kind: .lime))"))
        #expect(src.contains("skipTitle(connected: requestedInvite || codeInvite?.done == true)) }\n                            .buttonStyle(OBButtonStyle(kind: .plain))"))
        let apiLine = try #require(src.split(separator: "\n").first { $0.contains("if SocialBackend.isAPI { return LattagInvite.cachedLink") })
        #expect(!apiLine.contains("storeURL"))
        #expect(src.contains("LattagAccount.registerDuringSetup("))           // F-A-02:友だちの 段の 前に 登録
        #expect(src.contains("FriendRules.warmInviteShare(myName: name, after: 0)"))   // F-F-10:先に 作って おく
    }
}

/// F-A-05:/i/ の コードで 来た 人
@MainActor
struct Stage08CodeInviteTests {
    @Test("プレビューから 行を 作る:direct =「友だちになる」・story =「申請する」・種類が わからない ・ 使えない 時は 行を 出さない")
    func rowFromPreview() {
        let d = OnboardingInviteRulesV170.codeInvite(code: "AAAAAAAAAAAA", preview: .found(name: "ゆい", handle: "yui", kind: .direct))
        #expect(d?.story == false)
        #expect(d?.buttonTitle == LTCopy.inviteLinkJoin)
        let s = OnboardingInviteRulesV170.codeInvite(code: "BBBBBBBBBBBB", preview: .found(name: "ゆい", handle: "yui", kind: .story))
        #expect(s?.story == true)
        #expect(s?.buttonTitle == LTCopy.actionRequest)
        #expect(OnboardingInviteRulesV170.codeInvite(code: "C", preview: .found(name: "ゆい", handle: "yui", kind: nil)) == nil)
        #expect(OnboardingInviteRulesV170.codeInvite(code: "C", preview: .notFound) == nil)
        #expect(OnboardingInviteRulesV170.codeInvite(code: "C", preview: .failed) == nil)
        #expect(LTCopy.onboardingInviteFrom(name: "ゆい") == "ゆいからの招待")
    }

    @Test("1タップの 結果:友だち / 申請中 は 終わり(つぎへ)・使えない は 行を けす・失敗は もう一度 押せる")
    func acceptResults() {
        #expect(OnboardingInviteRulesV170.state(after: .friends) == .friends)
        #expect(OnboardingInviteRulesV170.state(after: .requested) == .requested)
        #expect(OnboardingInviteRulesV170.state(after: .notFound) == nil)
        #expect(OnboardingInviteRulesV170.state(after: .failed) == .ready)
        #expect(OnboardingInviteRulesV170.state(after: .rateLimited) == .ready)
        var inv = OnboardingInviteRulesV170.CodeInvite(code: "A", name: "ゆい", handle: "yui", story: true)
        inv.state = .requested
        #expect(inv.done && inv.buttonTitle == LTCopy.actionRequested)
        inv.state = .friends
        #expect(inv.done && inv.buttonTitle == LTCopy.friendBecameShort)
    }

    @Test("コードを 控えると 貼りつけシートは 出さない・初回設定に 知らせる")
    func pendingSuppressesPaste() async {
        let d = UserDefaults.standard
        let before = d.object(forKey: LattagInvitePending.pastePromptKey)
        d.set(false, forKey: LattagInvitePending.pastePromptKey)
        var got: String?
        let obs = NotificationCenter.default.addObserver(forName: .lattagInvitePending, object: nil, queue: nil) { got = $0.object as? String }
        LattagInvitePending.set("AbCdEfGh2345")
        #expect(d.bool(forKey: LattagInvitePending.pastePromptKey))
        #expect(got == "AbCdEfGh2345")
        #expect(LattagInvitePending.code == "AbCdEfGh2345")
        NotificationCenter.default.removeObserver(obs)
        LattagInvitePending.clear()
        if let before { d.set(before, forKey: LattagInvitePending.pastePromptKey) } else { d.removeObject(forKey: LattagInvitePending.pastePromptKey) }
    }

    @Test("LaterApp の 貼りつけシートの 印と 同じ 名前")
    func sameKeyAsLaterApp() throws {
        let src = try source("App/Views/LaterApp.swift")
        #expect(src.contains("@AppStorage(\"\(LattagInvitePending.pastePromptKey)\")"))
    }
}

/// F-D-05(行き止まり だけ)・F-D-09
@MainActor
struct Stage08ZeroFriendsTests {
    @Test("［撮って招待］:撮れる 日は カメラ・撮りきった 日は 今の 招待カード(「今日は、ここまで」で 終わらない)")
    func shootInviteNext() {
        #expect(ZeroFriendsFlowV159.next(remaining: 3) == .camera)
        #expect(ZeroFriendsFlowV159.next(remaining: 1) == .camera)
        #expect(ZeroFriendsFlowV159.next(remaining: 0) == .inviteCard)
    }

    @Test("ストーリーの シート:見た人に 見える 物と、承認するまで 写真は 見えない 1行・シートは のびた")
    func storySheetNote() {
        #expect(LTCopy.inviteStorySheetNote == "見た人は名前とアイコンを見て申請できます。あなたが承認するまで、写真は見えません")
        #expect(StoryShareSheetV157.sheetHeight >= 600)
    }
}
