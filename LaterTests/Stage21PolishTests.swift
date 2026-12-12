import Testing
import SwiftUI
import CoreImage
@testable import Later_再度

/// 段階21:みがき3(友だち ・ プロフィール ・ Trip)
@MainActor
struct Stage21PolishTests {
    private static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private static func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }

    // MARK: F-D-18 トーストは 送った 時 だけ

    @Test func 送った時だけトースト() {
        #expect(InviteSentRulesV21.toast(completed: true) == LTCopy.inviteSentToast)
        #expect(InviteSentRulesV21.toast(completed: false) == nil)
        #expect(LTCopy.inviteSentToast == "送りました。来たら知らせます")
    }

    @Test func 招待の共有シートはトーストの決まりを通る() {
        for f in ["Today/V64/HomeV64Host.swift", "Today/V134/InviteCardSheetV136.swift", "Today/V64/SelfQRChekiV92View.swift"] {
            #expect(Self.source(f).contains("InviteSentRulesV21.toast(completed: done)"), "\(f)")
        }
    }

    // MARK: F-D-19 自分の QR

    @Test func 自分のQRの飾りは1つでヒントは13pt() {
        #expect(SelfQRDecorRulesV21.profileDecor == [.lensBadge])
        #expect(SelfQRDecorRulesV21.hintSize >= 13)
    }

    /// 今の StyledQRTests と 同じ やり方(シミュレーターでは CIDetector)。自分の QR の 紙 + 点の 色の まま 読める
    @Test func 自分のQRが読める() {
        let link = "https://\(AppLinks.inviteHost ?? "lattag.app")/i/AbCd3fGh9JkL"
        guard let m = QRMatrix.make(link) else { Issue.record("no matrix"); return }
        let view = StyledQRView(matrix: m, progress: 1).padding(24).background(LTColor.paper)
        let r = ImageRenderer(content: view); r.scale = 4
        #expect(r.uiImage?.cgImage.flatMap(StyledQRTests.read) == link)
    }

    // MARK: F-D-20 SMS の 文

    @Test func SMSの文はv164の1か所から() {
        let link = "https://lattag.app/i/AbCd3fGh9JkL"
        let text = ContactInviteRulesV144.message(name: "ゆい", link: link)
        #expect(text == ShareCardRulesV164.friendText(name: "ゆい", link: URL(string: link)!))
        #expect(text.contains("ゆい"))
        #expect(!text.contains("Friendになろう"))
        #expect(ContactInviteRulesV144.message(name: "", link: link).hasSuffix(link))
        #expect(ContactInviteRulesV144.message(name: "ゆい", link: "") == "")
    }

    @Test func SMSはすぐ友だちのリンクを読む() {
        let s = Self.source("Today/V134/ContactInviteV144.swift")
        #expect(s.contains("LattagInvite.myLink(timeout:"))
        #expect(!s.contains("storyLink"))
    }

    // MARK: F-E-10 申請の 取り消しは 確認の あと

    @Test func 申請中を押しても取り消さない() async {
        let flow = RequestCancelFlowV21()
        var sent: [String] = []
        flow.tap("yoko")
        #expect(flow.confirming == "yoko")
        #expect(sent.isEmpty)
        flow.dismiss()
        #expect(flow.confirming == nil)
        #expect(sent.isEmpty)
        flow.tap("yoko")
        let ok = await flow.confirm("yoko") { id in sent.append(id); return true }
        #expect(ok == true)
        #expect(sent == ["yoko"])
        #expect(flow.confirming == nil)
        #expect(!flow.busy)
    }

    @Test func 取り消しの失敗はそのまま返す() async {
        let flow = RequestCancelFlowV21()
        flow.tap("yoko")
        let ok = await flow.confirm("yoko") { _ in false }
        #expect(ok == false)
    }

    @Test func 申請中のボタンは確認ダイアログを通る() {
        let s = Self.source("Today/V147/FriendProfileV147.swift")
        #expect(s.contains("cancelFlow.tap(p.id)"))
        #expect(s.contains("confirmationDialog(LTCopy.friendRequestCancelTitle"))
        #expect(!s.contains("actions.cancelRequest(p.id); store.setRelation(p.id, .none)"))
        #expect(LTCopy.friendRequestCancelTitle == "リクエストを取り消しますか")
    }

    // MARK: F-E-11 0人の Friends ボタン

    @Test func 友だち0人ではFriendsを置かない() {
        #expect(!FriendsEntryRulesV21.shows(friendCount: 0))
        #expect(FriendsEntryRulesV21.shows(friendCount: 1))
        #expect(!Self.source("Today/V147/MyPinsV147.swift").contains(".opacity(friends.isEmpty ? 0 : 1)"))
    }

    // MARK: F-E-12 文字の 輪が 裏で 止まる

    @Test func 文字の輪は裏で止まる() {
        #expect(PausableTimelineRules.paused(reduceMotion: false, scenePhase: .background, visible: true))
        #expect(PausableTimelineRules.paused(reduceMotion: false, scenePhase: .inactive, visible: true))
        #expect(PausableTimelineRules.paused(reduceMotion: false, scenePhase: .active, visible: false))
        #expect(PausableTimelineRules.paused(reduceMotion: true, scenePhase: .active, visible: true))
        #expect(!PausableTimelineRules.paused(reduceMotion: false, scenePhase: .active, visible: true))
        let s = Self.source("Today/V161/ProfileCoverV161.swift")
        #expect(s.contains("PausableTimeline(minimumInterval: 1 / 30)"))
        #expect(!s.contains("TimelineView("))
        #expect(!s.contains(".ultraThinMaterial"))
        #expect(!CoverGlassV161Plate.usesMaterial)
    }

    // MARK: F-F-14 Trip の チャット

    @Test func 自分の吹き出しはライムでなく急かす言葉もない() {
        #expect(!TripChatRules.mineBubbleIsLime)
        #expect(TripChatRules.quickPhrases.contains("いっしょに撮ろ"))
        #expect(!TripChatRules.quickPhrases.contains { $0.replacingOccurrences(of: " ", with: "").contains("はよ") })
        #expect(!Self.source("Today/V64/TripChatV129.swift").contains("mine ? HV.lime"))
    }

    // MARK: F-F-15 発券

    @Test func 発券の失敗は次に押すまでのこる() {
        var f = TripIssueFailureV21()
        f.failed("つくれませんでした")
        #expect(f.message == "つくれませんでした")
        f.pressBegan()
        #expect(f.message == nil)
        #expect(TripIssueFailureV21.notifAskDelay(reduceMotion: false) >= 0.6)
    }

    @Test func 通知のおすすめは演出のあと() {
        let s = Self.source("Today/V134/TripNewV143.swift")
        guard let run = s.range(of: "await seq.run("), let ask = s.range(of: "NotifAskCenter.post(.trip)") else { Issue.record("not found"); return }
        #expect(run.lowerBound < ask.lowerBound)
    }

    // MARK: F-F-20 通知の 行

    @Test func 通知のメニューと行は同じ字() {
        #expect(LTCopy.tripChatNotifyRow == "このTripのチャットの通知")
        // 段階58:部屋の「…」は 設定 ・ 追加 ・ Recap ・ ぬける の 4つ(通知の 行は 設定を ひらく だけ だったので 設定の 中 1か所に)
        #expect(!Self.source("Today/V134/TripRoomV143.swift").contains("このTripのチャットの通知"))
        #expect(Self.source("Today/V64/TripSettingsV106.swift").contains("LTCopy.tripChatNotifyRow"))
        #expect(!Self.source("Today/V134/TripRoomV143.swift").contains("このTripの通知をオフ"))
    }

    // MARK: F-F-21 おわった Trip の 札

    @Test func おわったTripの札は44pt以上のボタンかライムでない札() {
        let ok = (TripEndedBadgeV21.isButton && TripEndedBadgeV21.height >= 44) || !TripEndedBadgeV21.usesLime
        #expect(ok)
        #expect(TripEndedBadgeV21.textSize >= 12)
        #expect(!Self.source("Today/V64/TripHubView.swift").contains("background(LTColor.lime, in: Capsule()).padding(10)"))
    }

    // MARK: 段階18 の のこり:1人の Trip の 部屋

    @Test func 搭乗の画面は12pt以上で使わない言葉がない() {
        let s = Self.source("Today/V64/TripSeatsV98.swift")
        #expect(!s.contains("なかま"))
        #expect(!s.contains("Typo.label(8)"))
        #expect(!s.contains("Typo.label(9.5)"))
        #expect(!s.contains("Typo.ui(600, 11)"))
        #expect(LTCopy.tripBoardingTitle == "友だちをのせよう")
        #expect(!LTCopy.tripBoardingLinkNote.contains(" "))
    }
}
