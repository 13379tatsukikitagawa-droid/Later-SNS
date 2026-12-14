import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

// S118H(ユーザー:「アプリ内の 文字の 行間 ・ 書体は BeReal と 全く 同じ 形に。日本語の 部分 全て」)
// BeReal の 日本語 画面を シミュレータで 測った 値(LTText)を ピンで 止める

@MainActor
private func png(_ view: some View) -> (size: CGSize, data: Data) {
    let r = ImageRenderer(content: view.fixedSize().environment(\.dynamicTypeSize, .large))
    r.scale = 2
    guard let img = r.uiImage, let d = img.pngData() else { return (.zero, Data()) }
    return (img.size, d)
}

@MainActor
@Suite struct S118TypeRolesTests {
    static let ja = "時間通りに投稿できるように通知を\nオンにしてね。Lattag 12"

    @Test("役割の 大きさ ・ 太さは BeReal の 実測(本文 15 ・ 補足 13 ・ 見出し 17 ・ 切りかえ 16 ・ 名前 14 ・ ボタン 15 / 13 ・ タブ 10)")
    func roleValues() {
        let want: [(LTText, CGFloat, Font.Weight)] = [
            (.body, 15, .regular), (.caption, 13, .regular), (.title, 17, .bold), (.segment, 16, .bold),
            (.name, 14, .semibold), (.button, 15, .bold), (.buttonSmall, 13, .bold), (.tabLabel, 10, .bold),
        ]
        #expect(LTText.all.count == want.count)
        for (r, size, weight) in want {
            #expect(r.size == size, "\(r) の 大きさ")
            #expect(r.weight == weight, "\(r) の 太さ")
        }
        #expect(LTText.heading(28).size == 28 && LTText.heading(28).weight == .bold)
    }

    @Test("行間 0(システムの まま)・ 字間 0 ・ 2番目の 字は ink2")
    func spacingAndInk() {
        #expect(LTText.lineSpacing == 0)
        #expect(LTText.tracking == 0)
        #expect(LTText.secondaryInk == LTColor.ink2)
    }

    @Test("日本語の 太さは 2段(heavy ・ black → bold、medium 以下 → regular、semibold ・ bold は そのまま)")
    func weightCap() {
        #expect(LTFont.jaWeight(.black) == .bold)
        #expect(LTFont.jaWeight(.heavy) == .bold)
        #expect(LTFont.jaWeight(.bold) == .bold)
        #expect(LTFont.jaWeight(.semibold) == .semibold)
        #expect(LTFont.jaWeight(.medium) == .regular)
        #expect(LTFont.jaWeight(.regular) == .regular)
        #expect(LTFont.jaWeight(.light) == .regular)
        LTTypeScale.$override.withValue(.large) {
            #expect(LTFont.ui(15, weight: .heavy) == Font.system(size: 15, weight: .bold, design: .default))
            #expect(LTFont.latin(15, weight: .heavy) == Font.system(size: 15, weight: .heavy, design: .default))
        }
    }

    @Test(".ltText は システム書体 ・ 行間 0 と 画素まで 同じ(BeReal と 同じ 字)")
    func modifierMatchesSystem() {
        LTTypeScale.$override.withValue(.large) {
            for role in LTText.all {
                let a = png(Text(Self.ja).ltText(role))
                let b = png(Text(Self.ja).font(.system(size: role.size, weight: role.weight)).lineSpacing(0))
                #expect(a.size == b.size, "\(role) \(a.size) / \(b.size)")
                #expect(a.data == b.data, "\(role) の 見た目が ちがう")
            }
        }
    }

    @Test("親の lineSpacing を ltText が 0 に もどす(日本語の 行の 間は いつも BeReal と 同じ)")
    func resetsInheritedSpacing() {
        LTTypeScale.$override.withValue(.large) {
            let plain = png(Text(Self.ja).ltText(.body)).size
            let inside = png(VStack { Text(Self.ja).ltText(.body) }.lineSpacing(8)).size
            #expect(plain == inside)
        }
    }

    @Test("明朝の 入口(mincho)は 角ゴの 太字(大きく しない)")
    func minchoIsGothicBold() {
        #expect(LTFont.mincho(20) == Font.system(size: 20, weight: .bold))
        #expect(Typo.mincho(20) == LTFont.mincho(20))
        #expect(LGFont.mincho(20) == LTFont.mincho(20))
    }

    @Test("文字サイズ AX2 で 役割の 字も 大きく なる")
    func rolesScale() {
        let normal = LTTypeScale.$override.withValue(.large) { png(Text(Self.ja).ltText(.caption)).size }
        let r = ImageRenderer(content: Text(Self.ja).ltText(.caption).fixedSize().environment(\.dynamicTypeSize, .accessibility2))
        r.scale = 2
        let big = r.uiImage?.size ?? .zero
        #expect(big.height > normal.height * 1.4)
    }
}

/// S118H:試しに 直した 画面(Home ・ Friends ・ お知らせ ・ 設定)に 明朝 ・ セリフ ・ 足した 行間が のこって いない
@Suite struct S118TypePilotSourceTests {
    static let pilot = [
        "Today/V134/HomeV134View.swift", "Today/V134/HomeV134Cards.swift", "Today/V172/ZeroFriendsHomeS116.swift",
        "Today/V64/FriendsV68View.swift", "Today/V64/InboxV108View.swift", "Today/V134/SettingsV143.swift",
        "DesignSystem/LTButtons.swift", "DesignSystem/LTComponents.swift", "DesignSystem/LTStates.swift", "DesignSystem/LTToast.swift",
        // S118T1:Today/V64(英語の 小さな 札に 字間 + heavy が のこる IntroScenesV99 は 入れない)
        "Today/V64/BoardingGateV111.swift", "Today/V64/ChatListS87View.swift", "Today/V64/DirectMessageView.swift",
        "Today/V64/FriendCardV82Sheet.swift", "Today/V64/HandleField.swift", "Today/V64/IconPickerV81Sheet.swift",
        "Today/V64/IntroStoryV99.swift", "Today/V64/MemoriesPrintS104.swift", "Today/V64/MemoriesS87View.swift",
        "Today/V64/NotificationsV111.swift", "Today/V64/ReleaseRevealV89View.swift", "Today/V64/SelfQRChekiV92View.swift",
        "Today/V64/TripChatV129.swift", "Today/V64/TripSeatsV98.swift", "Today/V64/TripSettingsV106.swift",
        "Today/V64/WidgetHowToV104.swift", "Today/V64/WidgetOfferV104.swift",
        "Today/V64/HandleChangeSheetV94.swift", "Today/V64/MEV86View.swift", "Today/V64/RecapPlayerV86View.swift", "Today/V64/TripHubView.swift",
    ]

    @Test("試しの 画面:mincho ・ serif ・ Typo.title ・ lineSpacing ・ 日本語の heavy が ない")
    func pilotClean() throws {
        guard Stage03aSource.available else { return }
        for path in Self.pilot {
            let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
            let code = text.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart)
            for bad in ["mincho(", "LTFont.serif(", "Typo.title(", ".lineSpacing(", "LTFont.ui(13.5", "weight: .heavy)).tracking"] {
                #expect(!code.contains { $0.contains(bad) }, "\(path) に \(bad)")
            }
        }
    }
}
