import Testing
import Foundation
@testable import Later_再度

// S107:案内の かたまり(HintStateS107)・ Trip の QR を 読む 画面(友だちと 同じ 部品)・ 場所の シート

@Suite struct HintStateS107Tests {
    private func src(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test("大きさは BeReal の 落ちついた 形(印 28 ・ 題 20 ・ 説明 15)・ 押す 所は 44pt 以上")
    func sizes() {
        #expect(HintStateRulesS107.symbolSize == 28)
        #expect(HintStateRulesS107.titleSize == 20)
        #expect(HintStateRulesS107.messageSize == 15)
        #expect(HintStateRulesS107.buttonHeight <= LTSpacing.minTap)
    }

    @Test("1つの 文を 題 + 説明 に わける(わけられない 時は 題 だけ)")
    func split() {
        let a = HintStateRulesS107.split("見つかりませんでした。招待リンクを送りましょう")
        #expect(a.title == "見つかりませんでした" && a.message == "招待リンクを送りましょう")
        let b = HintStateRulesS107.split("まだ通知はありません")
        #expect(b.title == "まだ通知はありません" && b.message == nil)
        let c = HintStateRulesS107.split("最初のひとことを送ろう。")
        #expect(c.title == "最初のひとことを送ろう。" && c.message == nil)
        let d = HintStateRulesS107.split("No match. Send an invite link")
        #expect(d.title == "No match." && d.message == "Send an invite link")
    }

    @Test("空 ・ 許可が ない 所は HintStateS107 を 使う")
    func sitesUseHint() {
        for (path, needle) in [("Today/V64/ChatListS87View.swift", "HintStateS107("), ("Today/V64/InboxV108View.swift", "HintStateS107("),
                               ("Today/V134/ContactInviteV144.swift", "HintStateS107("), ("Today/V64/FriendsV68View.swift", "HintStateS107("),
                               ("Today/GroupChatRoom.swift", "HintStateS107("), ("Today/V64/TripChatV129.swift", "HintStateS107("),
                               ("Camera/Views/PlaceSheetV143.swift", "HintStateS107("), ("Today/QRScanPartsS107.swift", "HintStateS107(")] {
            guard let s = src(path) else { return }
            #expect(s.contains(needle), "\(path)")
        }
        guard let chats = src("Today/V64/ChatListS87View.swift") else { return }
        #expect(!chats.contains("PrimaryButton(title: LTCopy.s87ChatEmptyFind"), "空の 案内に ライムの 大きな ボタンを 置かない")
        #expect(chats.contains("buttonID: \"chats.find\""))
    }

    @Test("Trip の QR を 読む 画面は 友だちの 読む 画面と 同じ 部品(上の バー ・ わく ・ 状態 ・ 丸い ボタン ・ カメラが ない 時)")
    func tripScannerSharesParts() {
        guard let trip = src("Today/QRScanView.swift"), let friend = src("Today/FriendQRScanView.swift") else { return }
        for part in ["QRScanTopBarS107(", "QRScanLensS107(", "QRScanStatusS107(", "QRScanRoundLabelS107(", "QRScanDeniedS107(", "QRScanLookS107.hint"] {
            #expect(trip.contains(part), "Trip: \(part)")
            #expect(friend.contains(part), "友だち: \(part)")
        }
        #expect(trip.contains("\"TripのQRを読む\"") && trip.contains("\"TripのQRをわくに\""))
        #expect(trip.contains("title: \"KEY\"") && trip.contains("showingPassphrase = true"))           // v98:招待は KEY 1つ(右の ボタン)
        #expect(trip.contains("TripQRChekiHostV147(group:"))                                            // まん中 = いまの Trip の QR
        #expect(!trip.contains("QRをわくに入れる") && !trip.contains("struct ScanBrackets"))           // 前の わく ・ 見出しは 消した
        #expect(trip.contains("InviteConfig.shareURL(from:") && trip.contains("TripKeyLink.key(from: code)"))   // 読む 仕組みは そのまま
    }

    @Test("場所の シート:中身の 高さ(.ltSheet())・ 地図の 絵は 名前から 決まる(位置を 使わない)")
    func placeSheet() {
        for path in ["Camera/Views/TagScreenV134.swift", "Today/V134/SettingsV143.swift"] {
            guard let s = src(path) else { return }
            #expect(s.contains("PlaceSheetV143(provider: placeProvider) { showsPlace = false }\n                .ltSheet()"), "\(path)")
        }
        #expect(PlaceMapArtS107.seed(of: "武蔵野市") == PlaceMapArtS107.seed(of: "武蔵野市"))
        #expect(PlaceMapArtS107.seed(of: "武蔵野市") != PlaceMapArtS107.seed(of: "目黒区"))
        #expect(PlaceMapHeroS107.showsRing(.city) && PlaceMapHeroS107.showsRing(.region))
        #expect(!PlaceMapHeroS107.showsRing(.none) && !PlaceMapHeroS107.showsRing(.words("屋上")))
        #expect(PlaceMapHeroS107.ringScale(.region) > PlaceMapHeroS107.ringScale(.city))
        guard let sheet = src("Camera/Views/PlaceSheetV143.swift") else { return }
        #expect(!sheet.contains("MKMapSnapshotter") && !sheet.contains("CLLocation"))                // 本物の 地図 ・ 位置は 使わない
        #expect(!sheet.contains("ScrollView"))                                                          // スクロールは .ltSheet() に まかせる
    }
}
