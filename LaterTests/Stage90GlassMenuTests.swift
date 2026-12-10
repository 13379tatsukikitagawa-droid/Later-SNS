import Testing
import Foundation
import UIKit
@testable import Later_再度

/// 段階90:お知らせの 右上 = ひらく ガラスの メニュー(LTGlassExpandMenu)+ ×。題は 同じ 列
@MainActor
struct Stage90GlassMenuTests {
    private func item(_ id: String, dot: Bool = false) -> LTGlassExpandMenu.Item {
        .init(id: id, systemImage: "calendar", label: id, dot: dot) {}
    }

    @Test("大きさ:丸は Home の バーと 同じ 46 ・ 押せる 所 52 ・ 帯は 44 以上 ・ 幕は うすく")
    func sizes() {
        #expect(LTGlassExpandRules.size == HomeV134Rules.topBarButton)
        #expect(LTGlassExpandRules.hit >= LTSpacing.minTap && LTGlassExpandRules.hit == 52)
        #expect(LTGlassExpandRules.pillHeight >= LTSpacing.minTap)
        #expect(LTGlassExpandRules.scrim > 0 && LTGlassExpandRules.scrim < 0.7)
    }

    @Test("赤い 点:とじて いる 時だけ 丸に 出す(ひらいたら 帯の 方)")
    func toggleDot() {
        #expect(LTGlassExpandRules.showsToggleDot(items: [item("a"), item("b", dot: true)], expanded: false))
        #expect(!LTGlassExpandRules.showsToggleDot(items: [item("a"), item("b", dot: true)], expanded: true))
        #expect(!LTGlassExpandRules.showsToggleDot(items: [item("a")], expanded: false))
    }

    @Test("部品:iOS 26 は GlassEffectContainer + glassEffectID ・ 前は ltGlass ・ 動きは scale / offset / opacity ・ 視差効果を減らす ・ コツ ・ 読み上げ")
    func componentRules() throws {
        let s = try #require(Stage57Source.code("DesignSystem/LTButtons.swift"))
        let start = try #require(s.range(of: "struct LTGlassExpandMenu: View"))
        let menu = String(s[start.lowerBound...])
        #expect(menu.contains("GlassEffectContainer(spacing:") && menu.contains(".glassEffectID(") && menu.contains(".glassEffect(.regular.interactive()"))
        #expect(menu.contains(".ltGlass(in: Capsule(), interactive: true)") && menu.contains(".ltGlass(in: Circle(), interactive: true)"))
        #expect(menu.contains("accessibilityReduceMotion") && menu.contains(".materialize"))
        #expect(menu.contains("LTHaptics.play(.select)") && menu.contains("LTPressStyle(.icon, haptic: nil)"))
        #expect(menu.contains("LTCopy.s90MenuA11y") && menu.contains("LTCopy.s90MenuOpen") && menu.contains("LTCopy.s90MenuClosed"))
        #expect(menu.contains(".accessibilityAction(.escape)"))
        #expect(!menu.contains(".blur(") && !menu.contains("ultraThinMaterial"))
        #expect(LTCopy.s90MenuA11y == "メニュー")
    }

    @Test("お知らせ:題 ・ メニュー ・ × が 同じ 列 ・ カプセルは もう 使わない ・ 幕は 不透明度 だけ ・ 見本どりの 引数")
    func inboxHeader() throws {
        let s = try #require(Stage57Source.code("Today/V64/InboxV108View.swift"))
        #expect(!s.contains("LTGlassCapsuleIcons("))
        let title = try #require(s.range(of: "DisplayTitle(text: \"Notifications\""))
        let menu = try #require(s.range(of: "LTGlassExpandMenu(items:"))
        let close = try #require(s.range(of: "LTCloseButton(size: InboxRulesS82.topButton) { dismiss() }"))
        #expect(title.lowerBound < menu.lowerBound && menu.lowerBound < close.lowerBound)
        let between = s[title.upperBound..<menu.lowerBound]
        #expect(!between.contains("HStack") && !between.contains("VStack"))      // 同じ HStack の 中
        #expect(s.contains(".zIndex(2)") && s.contains(".overlay { menuScrim }"))
        #expect(s.contains("LTGlassExpandRules.scrim") && s.contains("\"debugInboxMenuOpen\""))
        #expect(s.contains("LTCopy.s87ChatEmptyFind") && s.contains("LTCopy.s87ChatTitle") && s.contains("LTCopy.s87MemoriesOpen"))
    }

    @Test("題の 幅:390pt の 画面で 0.85 より 小さく ならない")
    func titleFits() throws {
        let font = try #require(UIFont(name: "BarlowCondensed-ExtraBold", size: InboxRulesS90.titleSize))
        let w = ("NOTIFICATIONS" as NSString).size(withAttributes: [.font: font]).width
        let room = InboxRulesS90.titleRoom(screenWidth: 390)
        #expect(w * InboxRulesS90.titleMinScale <= room, "題 \(w) / 幅 \(room)")
        #expect(InboxRulesS90.titleMinScale >= 0.85)
    }
}

extension Stage90GlassMenuTests {
    @Test("帯の アイコンの まんなか = 丸の まんなか")
    func iconAligned() {
        let fromRight = (LTGlassExpandRules.hit - LTGlassExpandRules.size) / 2 + LTGlassExpandRules.pillTrailing + LTGlassExpandRules.iconBox / 2
        #expect(fromRight == LTGlassExpandRules.hit / 2)
    }
}
