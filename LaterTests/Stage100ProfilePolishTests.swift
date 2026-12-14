import Foundation
import Testing
@testable import Later_再度

/// 段階100:プロフィールの 仕上げ(自分 ・ 友だち ・ 友だち前)。
/// ・名前は セリフ ・ @ID は ゴシック(Space Mono なし)・ 名前の 上の オレンジの 日付スタンプ なし
/// ・タグは フィードと 同じ 白い 字(FeedTagV97)・ 数字は セリフ + 細い 縦線
/// ・自分の ボタンは 高さ 44 の 1列(編集 ・ 送る = ライム ・ QR ・ 読む)
/// ・見出しは Today ・ Pinned ・ Memories の 1つの 部品(同じ 大きさ ・ 同じ 間)
/// ・輪と 名前の 列は 上の ボタンの 下に もぐる 前に うすく 消える(不透明度 だけ)
@MainActor
struct Stage100ProfilePolishTests {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private func code(_ rel: String) throws -> String { try String(contentsOf: root.appendingPathComponent(rel), encoding: .utf8) }

    @Test("頭:セリフの 名前 ・ ゴシックの @ID ・ 白い タグ ・ オレンジの スタンプ なし")
    func head() throws {
        let s = try code("Today/V161/ProfileCoverV161.swift")
        #expect(s.contains(".ltText(.heading(CoverRulesV161.nameSize))"))
        #expect(!s.contains("LTFont.ui(44, weight: .heavy)"))
        #expect(!s.contains("stampView") && !s.contains("CoverRulesV161.stamp("))
        #expect(!s.contains("Text(\"@\\(model.handle)\").font(LTFont.stamp"))
        #expect(s.contains("FeedTagV97(text: t)") && !s.contains("TagHashColor.display"))
        #expect(s.contains(".ltText(.heading(30), monospacedDigit: true)") && !s.contains("LTFont.display(34)"))
        let chip = try code("Today/V147/FriendProfileV147.swift")
        #expect(chip.contains("var body: some View { FeedTagV97(text: text) }"))
    }

    @Test("自分の ボタンは 44pt の 1列 ・ ライムは 送る だけ")
    func actionRow() throws {
        #expect(ProfileActionRulesS100.height >= 44)
        let s = try code("Today/V149/ProfileHeadV149.swift")
        #expect(!s.contains(".frame(height: 80)"))
        #expect(s.components(separatedBy: "lime: true").count == 2)
        #expect(s.contains("TileV149(\"QR\", \"qrcode\", iconOnly: true") && s.contains("TileV149(LTCopy.s54ProfileScan, \"viewfinder\", iconOnly: true"))
    }

    @Test("見出しは 1つの 部品(Today ・ Pinned ・ Memories)・ 今日の カードの 中に「今日の写真」を 2重に 出さない")
    func sectionHeads() throws {
        #expect(SectionHeadRulesS100.top == 32 && SectionHeadRulesS100.bottom == 12)
        let me = try code("Today/V134/ProfileV143.swift")
        #expect(me.contains("SectionHeadV148(title: \"Today\")") && me.contains("SectionHeadV148(title: \"Memories\""))
        #expect(me.contains("RecapEntryV152(onOpen: onRecap, asRow: true)") && me.contains("asRow: true, action:"))
        let friend = try code("Today/V147/FriendProfileV147.swift")
        #expect(friend.contains("SectionHeadV148(title: \"Today\")"))
        let row = try code("Today/V147/FriendTodayCardS92.swift")
        #expect(!row.contains("Text(LTCopy.s92TodayTitle)"))
    }

    @Test("輪と 名前の 列は 上の ボタンの 前で 消える")
    func fade() {
        #expect(CoverRulesV161.fade(scrollY: 0, from: CoverRulesV161.ringFadeFrom) == 1)
        #expect(CoverRulesV161.fade(scrollY: -80, from: CoverRulesV161.ringFadeFrom) == 1)
        #expect(CoverRulesV161.fade(scrollY: CoverRulesV161.ringFadeFrom + CoverRulesV161.fadeLength, from: CoverRulesV161.ringFadeFrom) == 0)
        #expect(CoverRulesV161.fade(scrollY: 600, from: CoverRulesV161.textFadeFrom) == 0)
        // 名前の 列が 消えきる 所で ちょうど 上の 帯(@ID)が 出る(すきま なし)
        #expect(CoverRulesV161.textFadeFrom + CoverRulesV161.fadeLength == CoverRulesV161.coverHeight - CoverRulesV161.barRevealBefore)
        #expect(CoverRulesV161.ringFadeFrom + CoverRulesV161.fadeLength <= CoverRulesV161.coverHeight - CoverRulesV161.barRevealBefore)
    }

    @Test("友だち前は Pinned を 出さない(鍵は 今日の カードに 1回 だけ)")
    func strangerLockOnce() throws {
        let s = try code("Today/V147/FriendProfileV147.swift")
        #expect(!s.contains("GhostPrintsV147"))
        #expect(s.contains("if p.isFriend {\n                            SectionHeadV148(title: \"Pinned\""))
    }

    @Test("出る 動きは 1回 ・ 視差を へらす では 動かない")
    func entrance() throws {
        #expect(ProfileEntranceRulesS100.rise > 0 && ProfileEntranceRulesS100.rise <= 16)
        let me = try code("Today/V134/ProfileV143.swift")
        #expect(me.contains("offset(y: shown || reduceMotion ? 0 : ProfileEntranceRulesS100.rise)"))
        let friend = try code("Today/V147/FriendProfileV147.swift")
        #expect(friend.contains("offset(y: appeared || reduceMotion ? 0 : ProfileEntranceRulesS100.rise)"))
    }
}
