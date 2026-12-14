import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// S118I:QR を 読んだ ・ /u/<ID> ・ /i/<コード> の 人の ページ(PersonPageS118)。
// 前は 下からの 小さな カードに 小さく「申請する」だけ → 大きな アイコンの 写真 ・ 大きな 名前 ・ 大きな 主ボタン(全画面)。

@MainActor
struct PersonPageS118Tests {

    // MARK: 関係 → 主ボタン

    @Test("関係 → 主ボタン:友だちに追加 / 承認(追加)は ライムで 押せる ・ 申請中 / 友だち は 灰で 押せない ・ 自分 = 自分の QR")
    func primaryMapping() {
        let none = PersonPageRulesS118.primary(.none)
        #expect(none.title == LTCopy.publicRequestFriend && none.kind == .lime && none.enabled)
        let incoming = PersonPageRulesS118.primary(.incoming)
        #expect(incoming.title == LTCopy.actionApprove && incoming.kind == .lime && incoming.enabled)
        let requested = PersonPageRulesS118.primary(.requested)
        #expect(requested.title == LTCopy.actionRequested && requested.kind == .gray && !requested.enabled)
        let friend = PersonPageRulesS118.primary(.friend)
        #expect(friend.title == LTCopy.wordFriend && friend.kind == .gray && !friend.enabled)
        let mine = PersonPageRulesS118.primary(.mine)
        #expect(mine.title == LTCopy.s57LinkShowMine && mine.enabled)
        // ライムは 押せる 時 だけ
        for r in [PersonPageRulesS118.Relation.none, .incoming, .requested, .friend, .mine] {
            let p = PersonPageRulesS118.primary(r)
            #expect((p.kind == .lime) == p.enabled, "\(r)")
            #expect(!p.title.isEmpty && !p.systemImage.isEmpty)
        }
    }

    @Test("サーバーの 関係 → ページの 関係(手元で 友だちなら 友だち)")
    func relationFromServer() {
        #expect(PersonPageRulesS118.relation(server: "friend") == .friend)
        #expect(PersonPageRulesS118.relation(server: "requested") == .requested)
        #expect(PersonPageRulesS118.relation(server: "incoming") == .incoming)
        #expect(PersonPageRulesS118.relation(server: "me") == .mine)
        #expect(PersonPageRulesS118.relation(server: "none") == .none)
        #expect(PersonPageRulesS118.relation(server: nil) == .none)
        #expect(PersonPageRulesS118.relation(server: "none", isFriendLocally: true) == .friend)
    }

    @Test("申請を 送った あと:おたがいに 申請 = 友だち ・ 申請だけ = 申請中(リンクの 画面と 同じ)")
    func relationAfterSend() {
        #expect(PersonPageRulesS118.relation(after: .friends) == .friend)
        #expect(PersonPageRulesS118.relation(after: .requested) == .requested)
        #expect(FriendLinkSheetV108.phase(approved: false, outcome: .requested) == .sent)
        #expect(FriendLinkSheetV108.phase(approved: false, outcome: .friends) == .connected)
    }

    // MARK: 共通の 友だち

    @Test("共通の 友だち:名前は 2人 まで ・ 空は 飛ばす ・ 数は 出さない")
    func mutualLine() {
        #expect(PersonPageRulesS118.mutualLine([]) == nil)
        #expect(PersonPageRulesS118.mutualLine(["  ", ""]) == nil)
        #expect(PersonPageRulesS118.mutualLine(["ようこ"]) == LTCopy.s110SuggestMutualOne(a: "ようこ"))
        #expect(PersonPageRulesS118.mutualLine(["ようこ", " ", "れな", "あや"]) == LTCopy.s110SuggestMutualTwo(a: "ようこ", b: "れな"))
        let three = PersonPageRulesS118.mutualLine(["a", "b", "c"]) ?? ""
        #expect(!three.contains("c") && !three.contains("3"))
    }

    // MARK: 大きさ

    @Test("写真は 大きい:幅 390 で 高さ 400 以上 ・ 画面の 56% まで(SE でも 名前と ボタンが 入る)")
    func heroSize() {
        let h16 = PersonPageRulesS118.heroHeight(width: 393, screenHeight: 852)
        #expect(h16 >= 400 && h16 <= 852 * 0.56 + 0.5)
        let se = PersonPageRulesS118.heroHeight(width: 375, screenHeight: 667)
        #expect(se <= 667 * 0.56 + 0.5 && se >= 300)
        #expect(PersonPageRulesS118.nameSize >= 34)
        #expect(PrimaryButtonSize.hero.height >= 56)
    }

    // MARK: 入口は 1つの 部品

    @Test("QR ・ /u/<ID> ・ /i/<コード> は 同じ PersonPageS118(全画面)・ 前の 小さな カードは のこさない")
    func entryPointsUseOnePage() throws {
        for f in ["Today/FriendQRScanView.swift", "Today/V64/FriendLinkSheetV108.swift", "Today/V153/InviteLinkSheetV153.swift"] {
            guard let s = Stage57Source.code(f) else { return }
            #expect(s.contains("PersonPageS118("), "\(f)")
            #expect(!s.contains("LinkPersonCardV153"), "\(f)")
            #expect(!s.contains("sheetFitsContent") && !s.contains(".ltSheet("), "\(f):中身の 高さの シートに しない")
            #expect(!s.contains("rotationEffect"), "\(f):写真を 傾けない")
        }
        guard let qr = Stage57Source.code("Today/FriendQRScanView.swift"), let app = Stage57Source.code("App/Views/LaterApp.swift"),
              let page = Stage57Source.code("Today/V153/InviteLinkSheetV153.swift") else { return }
        #expect(qr.contains(".fullScreenCover(item: Binding(get: { showsCard ? found : nil }"))
        #expect(!qr.contains("private var card:") && !qr.contains("\"QRから\""))
        #expect(app.contains(".fullScreenCover(isPresented: Binding(get: { inviteCode != nil }"))
        #expect(app.contains(".fullScreenCover(isPresented: Binding(get: { friendLinkHandle != nil }"))
        #expect(!page.contains("struct LinkPersonCardV153"))
        // 動きは scale ・ offset ・ opacity だけ ・ 視差効果を減らす を 見る ・ 主ボタンは hero(高さ 62)
        #expect(page.contains("accessibilityReduceMotion") && page.contains("LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion)"))
        #expect(page.contains("PrimaryButtonStyle(kind: p.kind, size: .hero"))
        #expect(!page.contains(".blur(radius:"))
    }
}
