import Testing
import Foundation
import SwiftUI
import UIKit
@testable import Later_再度

// 段階20(みがき2:Home ・ 撮影 ・ 9:00):F-B-18 ・ F-B-19 ・ F-B-20 ・ F-C-10 ・ F-C-11 ・ F-G-11 ・ F-Z-24。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage03aSource と 同じ やり方)。

@Suite("段階20 みがき2")
struct Stage20PolishTests {

    private func source(_ rel: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(rel), encoding: .utf8)
    }

    // MARK: F-G-11 空の 部品 ・ 読みこみ中の 部品

    @Test("空の コマ:行動は 最初の 空きの 1つ だけ ・ のこりは 番号の 丸")
    func emptySlotRules() {
        typealias R = EmptySlotRulesV171
        #expect(R.slots(total: 3, filled: 0, canAct: true) == [.action(0), .number(2), .number(3)])
        #expect(R.slots(total: 3, filled: 1, canAct: true) == [.filled(0), .action(1), .number(3)])
        #expect(R.slots(total: 3, filled: 3, canAct: true) == [.filled(0), .filled(1), .filled(2)])
        #expect(R.slots(total: 3, filled: 0, canAct: false) == [.number(1), .number(2), .number(3)])
        #expect(R.slots(total: 3, filled: 9, canAct: true).count == 3)
        #expect(R.slots(total: 3, filled: -1, canAct: false) == [.number(1), .number(2), .number(3)])
        for filled in 0...3 {
            let actions = R.slots(total: 3, filled: filled, canAct: true).filter { if case .action = $0 { return true } else { return false } }
            #expect(actions.count == (filled < 3 ? 1 : 0))
        }
        #expect(R.showsLine(filled: 0))
        #expect(!R.showsLine(filled: 1))
    }

    @Test("読みこみ中は 5秒で「読みこめませんでした」へ")
    func loadingRules() {
        #expect(LoadingRulesV171.timeout == 5)
        #expect(LoadingRulesV171.phase(elapsed: 0) == .loading)
        #expect(LoadingRulesV171.phase(elapsed: 4.9) == .loading)
        #expect(LoadingRulesV171.phase(elapsed: 5) == .failed)
    }

    @MainActor @Test("空の コマの 形(スナップショット):点線の 枠は 3:4 ・ 番号の 丸の 読み上げ")
    func emptySlotSnapshot() throws {
        let view = EmptySlotFrameV171(number: 2).frame(width: 90).background(LTColor.bg).environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: view)
        r.scale = 1
        let img = try #require(r.uiImage)
        #expect(abs(img.size.width - 90) < 1)
        #expect(abs(img.size.height - 120) < 1)
        #expect(LTCopy.emptySlotA11y(n: "2") == "2枚目。空いています")
        #expect(LTCopy.emptyPinnedLine == "投稿した写真から、3枚まで")
    }

    @Test("今日の フィルム ・ Pinned ・ お知らせは 共通の 部品を 使う")
    func emptyPartsAreUsed() throws {
        guard let cards = source("Today/V134/HomeV134Cards.swift"), let pins = source("Today/V147/ProfileBeRealV148.swift"),
              let inbox = source("Today/V64/InboxV108View.swift") else { return }
        #expect(cards.contains("EmptySlotRulesV171.slots"))
        #expect(pins.contains("EmptySlotRulesV171.slots"))
        #expect(pins.contains("EmptyStateLineV171"))
        #expect(inbox.contains("LoadingSkeletonV171"))
        #expect(!inbox.contains("ProgressView().tint(LTColor.ink).frame(maxWidth: .infinity).padding(.top, 60)"))
    }

    // MARK: F-Z-24 進みの 読み上げ

    @Test("進みの 読み上げは「3枚中1枚」「5段のうち3段目」(数字/数字 を 言わない)")
    func spokenProgress() {
        #expect(HomeV134Rules.spokenProgress(0, of: 3) == "3枚中1枚")
        #expect(HomeV134Rules.spokenStep(2, of: 5) == "5段のうち3段目")
        #expect(HomeV134Rules.spokenScene(0, of: 5) == "5場面のうち1場面目")
        #expect(HomeV134Rules.spokenPage(1, of: 4) == "4ページのうち2ページ目")
        #expect(HomeV134Rules.spokenTripSeats(3, of: 5) == "5人中3人")
        for s in [HomeV134Rules.spokenProgress(1, of: 2), HomeV134Rules.spokenStep(0, of: 4), HomeV134Rules.spokenTripSeats(1, of: 2)] {
            #expect(!s.contains("/"))
        }
    }

    @Test("読み上げ(Label ・ Value ・ Hint)に「数字/数字」を 入れない")
    func noSlashInAccessibility() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        let a11y = "accessibility(Label|Value|Hint)\\("
        let slash = "(\\\\\\([^)]*\\)|[0-9])\\s*/\\s*(\\\\\\(|[0-9])"
        for (path, lines) in Stage03aSource.swiftFiles() {
            for (i, raw) in lines.enumerated() where !Stage03aSource.isCommentLine(raw) {
                let line = Stage03aSource.codePart(raw)
                guard let m = Stage03aSource.matches(a11y, in: line).first else { continue }
                let rest = (line as NSString).substring(from: m.range.location)
                if !Stage03aSource.matches(slash, in: rest).isEmpty { hits.append("\(path):\(i + 1)") }
            }
        }
        #expect(hits.isEmpty, "\(hits)")
    }

    // MARK: F-C-11 # の 色

    @Test("見るだけの # は スタンプの 色 ・ 押せる / えらんだ # は ライム")
    func hashColors() {
        #expect(TagChip(text: "朝").hashColor == LTColor.stamp)
        #expect(TagHashColor.display == LTColor.stamp)
        #expect(TagHashColor.interactive == LTColor.lime)
        #expect(TagHashColor.color(interactive: false) == LTColor.stamp)
        #expect(TagHashColor.color(interactive: true) == LTColor.lime)
    }

    @Test("Home ・ プロフィールの 表示だけの # に 4色 / 灰色を 使わない")
    func hashColorSources() {
        guard let home = source("Today/V134/HomeV134View.swift"), let cover = source("Today/V161/ProfileCoverV161.swift"),
              let theme = source("DesignSystem/LTTheme.swift") else { return }
        #expect(!home.contains("func hashColor"))
        #expect(!cover.contains("Text(\"#\").foregroundStyle(LTColor.ink2)"))
        #expect(!theme.contains("var hashColor: Color = LTColor.tagGray"))
        for f in ["Today/V134/HomeV134Cards.swift", "Today/V134/StoryV134.swift", "Today/V134/MyYesterdayViewerV143.swift"] {
            #expect(!(source(f) ?? "").contains("HomeV134Parts.hashColor"), "\(f)")
        }
    }

    // MARK: F-B-18 ・ F-B-19 ひらく 瞬間

    @Test("ひらく 画面:「1 / 2」は 小さな 字 ・ 上に 待った 時間 ・ 警告は「消す」を えらんだ 時")
    func revealHeader() {
        #expect(ReleaseRevealV89View.ordinalText(ordinal: 1, count: 2) == "1 / 2")
        #expect(ReleaseRevealV89View.ordinalText(ordinal: 0, count: 0) == "1 / 1")
        var c = DateComponents(); c.year = 2026; c.month = 11; c.day = 25; c.hour = 16; c.minute = 40
        let cal = Calendar.current
        let d = cal.date(from: c)!
        #expect(HomeV134Rules.waitedLabel(captured: d, calendar: cal) == "16時間20分待った")
        guard let src = source("Today/V64/ReleaseRevealV89View.swift") else { return }
        #expect(!src.contains("LTFont.display(54)"))
        #expect(src.contains("WaitedBadgeV171(captured:"))
        let warnLines = src.components(separatedBy: "\n").filter { $0.contains("LTHaptics.play(.warning)") }
        #expect(warnLines.count == 1)
        #expect(warnLines.first?.contains("Button(\"消す\"") == true)
    }

    @Test("どの1枚が ひらくかの 1行は はじめて ひらく 時 だけ(1枚の 日は 出さない)")
    func randomHint() {
        #expect(ReleaseRevealV89View.showsRandomHint(seen: false, playsReveal: true, count: 2))
        #expect(!ReleaseRevealV89View.showsRandomHint(seen: true, playsReveal: true, count: 3))
        #expect(!ReleaseRevealV89View.showsRandomHint(seen: false, playsReveal: false, count: 3))
        #expect(!ReleaseRevealV89View.showsRandomHint(seen: false, playsReveal: true, count: 1))
        #expect(LTCopy.revealRandomFirst == "どの1枚がひらくかは、ひらくまでわからない")
    }

    // MARK: F-C-10 3枚 撮り終えた 時

    @Test("3枚目が 着いた 時だけ バーの 題が「ぜんぶ撮った」・ そのあとの シャッターは soft")
    func filmDone() {
        #expect(FilmLanding.isLastSlot(index: 2, limit: 3))
        #expect(!FilmLanding.isLastSlot(index: 1, limit: 3))
        #expect(!FilmLanding.isLastSlot(index: 0, limit: 0))
        #expect(HomeV134Rules.filmBarTitle(fallback: "今日のフィルム 3/3", filmDone: true, shots: 3) == "今日のフィルム、ぜんぶ撮った")
        #expect(HomeV134Rules.filmBarTitle(fallback: "今日のフィルム 2/3", filmDone: true, shots: 2) == "今日のフィルム 2/3")
        #expect(HomeV134Rules.filmBarTitle(fallback: "今日のフィルム 3/3", filmDone: false, shots: 3) == "今日のフィルム 3/3")
        #expect(ShutterRules.refusalHaptic(cameraReady: true, left: 0) == .soft)
        #expect(ShutterRules.refusalHaptic(cameraReady: false, left: 0) == .warn)
        #expect(ShutterRules.refusalHaptic(cameraReady: true, left: 1) == .warn)
        #expect(LTCopy.filmDoneAfter == "あしたの9:00から、1枚撮るたびに1枚ひらく")
        guard let today = source("Today/TodayView.swift"), let cap = source("Camera/Services/CaptureScreenV21.swift") else { return }
        #expect(today.contains("landing.showFilmDone()"))
        #expect(!today.contains("DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) { Haptics.play(.success) }"))
        #expect(cap.contains("show(LTCopy.filmDoneAfter)"))
    }

    // MARK: F-B-20［撮って招待］の 振動の 入口

    @Test("［撮って招待］は 押した 瞬間に Haptics.play(.invitePress)(medium の まま ・ 設定と 間引きに 従う)")
    func invitePressHaptic() {
        #expect(Haptics.Kind.invitePress.keepsOldStrength)
        #expect(!Haptics.Kind.invitePress.isTouchTier)
        guard let src = source("Today/V172/ZeroFriendsHomeV172.swift") else { return }   // v172 の ライムの ボタン(LimeCTAPressV172)
        #expect(src.contains("if pressed { Haptics.play(.invitePress) }"))
        #expect(!src.contains("UIImpactFeedbackGenerator"))
    }
}
