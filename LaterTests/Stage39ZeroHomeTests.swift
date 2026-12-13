import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階39:友だち 0人の Home。v172 C2「封筒 + 封蝋」は S116(ユーザーの 決定 2026-12-13)で 消して「Lattagにいる人」に

private enum Stage39Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

struct Stage39ZeroSourceTests {
    @Test("S116:封筒は 消した(部品 ・ 振動 ・ 見本どりの 印も)。0人の Home は「Lattagにいる人」")
    func envelopeGone() throws {
        guard let home = Stage39Source.text("Today/V134/HomeV134View.swift"),
              let zero = Stage39Source.text("Today/V172/ZeroFriendsHomeS116.swift") else { return }
        #expect(Stage39Source.text("Today/V172/ZeroEnvelopeS112.swift") == nil)
        #expect(Stage39Source.text("Today/V172/ZeroFriendsHomeV172.swift") == nil)
        #expect(Stage39Source.text("Today/V172/ZeroSuggestCardS110.swift") == nil)
        for gone in ["ZeroEnvelopeV172", "ZeroFriendsHomeV172", "ZeroSuggestCardS110", "nightEnvelopeK", "zeroState"] { #expect(!home.contains(gone), "\(gone)") }
        #expect(home.contains("ZeroFriendsHomeS116(inboxCount: input.inboxCount"))
        for gone in ["Envelope", "envelope", "rotationEffect", "rotation3DEffect", "GlassTilt", "debugEnvelopeStage"] { #expect(!zero.contains(gone), "\(gone)") }
        for bad in ["repeatForever", "TimelineView", "PhaseAnimator", "keyframeAnimator", "UIScreen.main", ".shadow("] { #expect(!zero.contains(bad), "\(bad)") }
        for gone in ["ZeroFriendsHomeV159", "PileStageV159", "InviteShotButtonV169", "ZeroFriendsInviteTilesV170", "ZeroFriendsSuggestionsV159", "StoryInviteSheetHostV170", "debugZeroState"] {
            #expect(!home.contains(gone), "\(gone)")
        }
        for path in ["Today/V159/ZeroFriendsHomeV159.swift", "Today/V159/PileStageV159.swift", "Today/V159/PileMathV159.swift", "Today/V169/HeroAndCTAV169.swift", "Today/V152/ZeroFriendsHomeV156.swift"] {
            #expect(Stage39Source.text(path) == nil, "\(path)")
        }
        // 夜も 招待は ぼかしの 外の ボタン 1つ(封筒 ・ IDでさがす は 出さない)
        #expect(home.contains("accessibilityIdentifier(\"home.zero.nightInvite\")"))
        #expect(!home.contains("IDでさがす"))
    }

    @Test("S116:ライムは 招待の 丸 1つ ・ 人数は 出さない ・ 押せる 物は 44pt 以上")
    func zeroRules() throws {
        guard let zero = Stage39Source.text("Today/V172/ZeroFriendsHomeS116.swift") else { return }
        #expect(zero.components(separatedBy: "LTColor.lime ").count - 1 + zero.components(separatedBy: "LTColor.lime,").count - 1 + zero.components(separatedBy: "LTColor.lime)").count - 1 == 1)
        #expect(!zero.contains("\\(people.items.count") && !zero.contains("\\(rows.count") && !zero.contains("\\(suggest.items.count"))
        #expect(ZeroFriendsRulesS116.rowHeight >= LTSpacing.minTap && ZeroFriendsRulesS116.avatar >= 40)
        #expect(ZeroFriendsRulesS116.margin == 16)
    }

    @Test("よぶ シート:4行(LINE ・ QR ・ リンク = 申請が届く ・ ストーリー = 承認してから)+ あとで(段階79:どれも 申請制)")
    func inviteSheet() {
        #expect(LTCopy.inviteSheetTitle == "友だちをよぶ")
        #expect([LTCopy.inviteSheetLine, LTCopy.inviteSheetQr, LTCopy.inviteSheetLink, LTCopy.inviteSheetStory] == ["LINEで送る", "QRを見せる", "リンクをコピー", "ストーリーに貼る"])
        #expect(LTCopy.inviteSheetDirect == "リクエストが届く" && LTCopy.inviteSheetApprove == "追加してから")
        guard let sheet = Stage39Source.text("Today/V134/InviteCardSheetV136.swift"), let host = Stage39Source.text("Today/V64/HomeV64Host.swift") else { return }
        #expect(sheet.contains("ShareTargetRow(target: .story, title: LTCopy.inviteSheetStory, note: LTCopy.inviteSheetApprove"))   // 段階59:共有先の 部品
        #expect(sheet.contains("UIPasteboard.general.string = text"))                                         // リンク = direct の 文
        #expect(sheet.contains("InviteCardRulesV136.storyItems(image: img, storyText: storyText)"))          // ストーリー = story の リンク
        #expect(!sheet.contains("写真を変える"))
        #expect(host.contains("onShowQR: { showInviteCard = false"))
        #expect(host.contains("InviteCardSheetV136(") && host.contains(".ltSheet(extra: SheetFitsContent.floatingBottomInset)"))   // 段階78:浮いた シートは ホームバーの ぶんを 足さない                           // 段階59:シートの 形は 1つ
    }
}
