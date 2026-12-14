import Testing
import Foundation
@testable import Later_再度

private enum Stage29Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
}

/// 段階29:① おたがいに 申請 → すぐ 友だち を どの 入口でも「申請中」と 言わない ② はじめての 設定の @ID の 決めなおしを 14日に 数えない ③ お知らせの 許可の 文を 設定と そろえる
@MainActor
struct Stage29ReviewFixesTests {

    // MARK: 1. 申請の 結果

    @Test("申請の 結果を すてる 入口が のこって いない(FriendRequests.send( は もう ない)")
    func noBoolSendLeft() {
        guard Stage03aSource.available else { return }
        let hits = Stage03aSource.swiftFiles().flatMap { f in
            f.lines.enumerated().filter { Stage03aSource.codePart($0.element).contains("FriendRequests.send(") }.map { "\(f.path):\($0.offset + 1)" }
        }
        #expect(hits.isEmpty, "\(hits)")
    }

    @Test("リンクの カード:承認 ・ おたがいに 申請 = 友だち ・ 申請だけ = 申請中")
    func linkSheetPhase() {
        #expect(FriendLinkSheetV108.phase(approved: true, outcome: nil) == .connected)
        #expect(FriendLinkSheetV108.phase(approved: false, outcome: .friends) == .connected)
        #expect(FriendLinkSheetV108.phase(approved: false, outcome: .requested) == .sent)
    }

    @Test("QR ・ リンク ・ 招待の 申請は sendOutcome を 見て 友だちなら .friend")
    func callersUseOutcome() {
        let files = ["Today/FriendQRScanView.swift", "Today/V64/FriendLinkSheetV108.swift", "Today/GroupJoinFlow.swift"]
        for path in files {
            guard let s = Stage29Source.text(path) else { return }
            #expect(s.contains("FriendRequests.sendOutcome("), "\(path)")
            #expect(s.contains("LTHaptics.play(.friend)"), "\(path)")
        }
        guard let qr = Stage29Source.text("Today/FriendQRScanView.swift"),
              let join = Stage29Source.text("Today/GroupJoinFlow.swift"),
              let onboarding = Stage29Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        #expect(qr.contains("if o == .friends { becameFriend = true }"))          // S118I:人の ページの 主ボタンは 関係(友だち / 申請中)から
        #expect(qr.contains("if isFriend || becameFriend { return .friend }"))
        #expect(join.contains("sendOutcome == .friends ? LTCopy.wordFriend : LTCopy.actionRequested"))
        #expect(onboarding.contains("FriendRequests.sendOutcome(to: rn"))
    }

    // MARK: 2. はじめての 設定の @ID

    @Test("設定の とちゅうの PATCH は setup: true(規約の 版は 送らない ・ 名前 ・ @ID ・ タグは 送る)")
    func setupPatchBody() {
        let b = LattagAccount.setupPatchBody(handle: "yoko", name: "ようこ", tags: ["カフェ"])
        #expect(b["setup"] as? Bool == true)
        #expect(b["terms_version"] == nil)
        #expect(b["handle"] as? String == "yoko")
        #expect(b["display_name"] as? String == "ようこ")
        #expect((b["tags"] as? [[String: String]])?.first?["t"] == "カフェ")
        // 設定の あとの 変更(changeHandle)・ 登録(POST)には 付けない
        #expect(LattagAccount.body(handle: "yoko", name: "ようこ", tags: [])["setup"] == nil)
    }

    // MARK: 3. お知らせの 許可の 文

    @Test("お知らせの 許可の カードは 設定の 画面と 同じ 文(9:00 の 知らせを 言わない)")
    func permissionBody() {
        #expect(LTCopy.notifPermissionBody == "オンにすると、友だちリクエストやTripの招待をすぐ受けとれます")
        #expect(InboxRulesV136.permissionCard(.unset)?.body == LTCopy.notifPermissionBody)
        #expect(InboxRulesV136.permissionCard(.off)?.body == LTCopy.notifPermissionBody)
        // 段階59:設定の 通知の カードは「通知がオフです」+ 9:00 と 申請(設定には 9:00 の スイッチが ある ので 言って よい)
        #expect(NotifSettingsRulesS59.card(.unset).title == LTCopy.s59NotifOffTitle)
        guard Stage03aSource.available else { return }
        let stale = Stage03aSource.swiftFiles().filter { $0.lines.contains { $0.contains("9:00に写真がひらいたときと") } }.map(\.path)
        #expect(stale.isEmpty, "\(stale)")
    }
}
