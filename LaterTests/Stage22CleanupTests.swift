import Testing
import SwiftUI
import UIKit
@testable import Later_再度

/// 段階22:みがき4(全体の 片づけ)
@MainActor
struct Stage22CleanupTests {
    private static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private static func source(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }

    // MARK: F-Z-22 くり返しの 動きは 部品を 通す

    /// くり返しの 動きを じかに 書いて よいのは 部品の ファイルだけ
    static let loopComponentFile = "DesignSystem/PausesWhenHidden.swift"

    @Test("TimelineView(.animation) と repeatForever を じかに 書かない(PausableTimeline ・ loopWhileVisible ・ repeatingAnimation を 使う)")
    func noDirectLoops() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where path != Self.loopComponentFile {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                if code.contains("repeatForever") || code.contains("TimelineView(.animation") { hits.append("\(path):\(i + 1)") }
            }
        }
        #expect(hits.isEmpty, "くり返しの 動きを じかに 書いて いる(部品を 通す): \(hits.prefix(20))")
    }

    @Test("grep の 目:じかに 書いた 物は 見つかる ・ コメントは 見ない")
    func loopDetectorSelfCheck() {
        let bad = #"withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { on = true }"#
        #expect(Stage03aSource.codePart(bad).contains("repeatForever"))
        #expect(Stage03aSource.isCommentLine("// repeatForever は 使わない"))
        #expect(Stage03aSource.codePart(#"TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in"#).contains("TimelineView(.animation"))
    }

    @Test("部品は 裏 ・ 画面の 外 ・ 視差効果を 減らす で 止まる")
    func componentRules() {
        // 時計(PausableTimeline)
        #expect(!PausableTimelineRules.paused(false, stopsForReduceMotion: true, reduceMotion: false, scenePhase: .active, visible: true))
        #expect(PausableTimelineRules.paused(false, stopsForReduceMotion: true, reduceMotion: true, scenePhase: .active, visible: true))
        #expect(PausableTimelineRules.paused(false, stopsForReduceMotion: true, reduceMotion: false, scenePhase: .background, visible: true))
        #expect(PausableTimelineRules.paused(false, stopsForReduceMotion: true, reduceMotion: false, scenePhase: .active, visible: false))
        #expect(PausableTimelineRules.paused(true, stopsForReduceMotion: false, reduceMotion: false, scenePhase: .active, visible: true))
        // 押して いる 間の 進み(stopsForReduceMotion = false)は 視差効果を 減らす でも 進む。裏では 止まる
        #expect(!PausableTimelineRules.paused(false, stopsForReduceMotion: false, reduceMotion: true, scenePhase: .active, visible: true))
        #expect(PausableTimelineRules.paused(false, stopsForReduceMotion: false, reduceMotion: true, scenePhase: .inactive, visible: true))
        // 呼吸 ・ 点滅(loopWhileVisible ・ repeatingAnimation)
        #expect(PausableTimelineRules.loops(active: true, reduceMotion: false, scenePhase: .active, visible: true))
        #expect(!PausableTimelineRules.loops(active: false, reduceMotion: false, scenePhase: .active, visible: true))
        #expect(!PausableTimelineRules.loops(active: true, reduceMotion: true, scenePhase: .active, visible: true))
        #expect(!PausableTimelineRules.loops(active: true, reduceMotion: false, scenePhase: .background, visible: true))
        #expect(!PausableTimelineRules.loops(active: true, reduceMotion: false, scenePhase: .active, visible: false))
    }

    @Test("名前の 出た 所(QR を 読む 画面の 点 ・ 絞りの アイコン)は 部品を 通る")
    func namedSitesUseComponents() {
        guard let scan = Self.source("Today/FriendQRScanView.swift"), let aperture = Self.source("Camera/Views/ApertureLogoView.swift") else { return }
        #expect(scan.contains(".loopWhileVisible(.easeInOut(duration: 0.9), value: $on)"))
        #expect(aperture.contains(".loopWhileVisible(.easeInOut(duration: 2.6), value: $isPulsing, active: isAnimated)"))
    }

    // MARK: F-Z-20 ・ 古い DEBUG の 画面を 消した

    @Test("使われない 招待の 画面 ・ 古い 画面は のこって いない")
    func oldScreensAreGone() {
        guard Stage03aSource.available else { return }
        for gone in ["Today/V134/EmptyFriendsV134.swift", "Today/V134/HashDiveV143.swift", "Today/V64/DevelopV64View.swift", "Today/V64/ProfileEditV88View.swift"] {
            #expect(!FileManager.default.fileExists(atPath: Self.root.appendingPathComponent(gone).path), "\(gone) が のこって いる")
        }
        let decls = ["struct InviteV134View", "enum LinkInviteGenerator", "struct HomeV64View", "struct TripNewV83View", "struct TripRoomView",
                     "struct SettingsV87Sheet", "struct EmptyFriendsV134", "struct ZeroFriendsHomeV156", "struct DevelopV64View", "struct ProfileEditV88View"]
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            for line in lines where !Stage03aSource.isCommentLine(line) {
                for d in decls where Stage03aSource.codePart(line).contains(d) { found.append("\(path): \(d)") }
                if Stage03aSource.codePart(line).contains("later.app/") { found.append("\(path): later.app") }   // 持って いない ドメイン
            }
        }
        #expect(found.isEmpty, "\(found)")
        // DEBUG の 道も 外した
        if let router = Self.source("Debug/DebugRouter.swift") {
            for r in ["invite", "home", "trip", "triphome", "settings", "develop", "profileedit"] {
                #expect(!router.contains("case \"\(r)\":"), "DEBUG の 道 \(r) が のこって いる")
            }
        }
        // showInvite(true に する 所が なかった)も ない
        if let host = Self.source("Today/V64/HomeV64Host.swift") { #expect(!host.contains("showInvite ") && !host.contains("$showInvite)")) }
    }

    @Test("招待カードの ストーリーには すぐ友だちの 文を 入れない(決まり5)")
    func inviteCardStoryHasNoDirectLink() {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        #expect(InviteCardRulesV136.storyItems(image: nil, storyText: nil) == nil)
        let a = InviteCardRulesV136.storyItems(image: img, storyText: nil)
        #expect(a?.count == 1 && a?.first is UIImage)
        let b = InviteCardRulesV136.storyItems(image: img, storyText: "申請の リンク")
        #expect(b?.count == 2 && (b?.last as? String) == "申請の リンク")
        if let sheet = Self.source("Today/V134/InviteCardSheetV136.swift") {
            #expect(!sheet.contains("shareItems = [img, text]"))
            #expect(sheet.contains("InviteCardRulesV136.storyItems(image: img, storyText: storyText)"))   // 段階26:絵は LTExportImage で 作る
        }
        if let host = Self.source("Today/V64/HomeV64Host.swift") {
            #expect(host.contains("a.openInviteCard = { openShare { showInviteCard = true } }"))
            #expect(host.contains("storyText: SocialBackend.isAPI ? preparedShare?.storyText : myShareText"))
        }
    }

    // MARK: F-Z-17 作り物の 用語

    @Test("作り物の 用語(ISO ・ EXP ・ DEV)を 画面に 出さない")
    func noFakeFilmJargon() {
        guard Stage03aSource.available else { return }
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                let c = Stage03aSource.codePart(line)
                for w in ["\"ISO ", "ISO 400", "\"EXP\"", "\"DEV\"", "・ EXP", "・ DEV"] where c.contains(w) { found.append("\(path):\(i + 1) \(w)") }
            }
        }
        #expect(found.isEmpty, "\(found)")
    }

    // MARK: F-G-13 危険の 赤

    @Test("危険の 赤は LTColor.danger 1つ")
    func dangerRedIsOne() {
        let c = UIColor(LTColor.danger)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(Int((r * 255).rounded()) == 0xFF && Int((g * 255).rounded()) == 0x5A && Int((b * 255).rounded()) == 0x5A)
        guard Stage03aSource.available else { return }
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where path != "DesignSystem/LTTheme.swift" {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                // 録画中の 赤い 点(ShutterIconV94)は 危険の 色では ない ので のぞく
                if code.contains("FF5A5A") || (code.contains("FF453A") && path != "Today/V64/ShutterIconV94.swift") { found.append("\(path):\(i + 1)") }
            }
        }
        #expect(found.isEmpty, "生の 危険の 赤: \(found)")
        if let settings = Self.source("Today/V134/SettingsV143.swift") { #expect(settings.contains("Text(\"ログアウト\").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.danger)")) }
    }

    // MARK: F-Z-23 コントラストを上げる

    private static func rgba(_ color: Color, high: Bool) -> [Int] {
        let ui = UIColor(color).resolvedColor(with: UITraitCollection(accessibilityContrast: high ? .high : .normal))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b, a].map { Int(($0 * 255).rounded()) }
    }

    @Test("コントラストを上げる:字は 1段 濃く ・ ink3 は ink2 に ・ ふちの 線は 白 40% 以上")
    func highContrastValues() {
        // ふつうの 時は 前と 同じ 値
        #expect(Self.rgba(LTColor.ink2, high: false) == [0xA3, 0xA3, 0xAB, 255])
        #expect(Self.rgba(LTColor.ink3, high: false) == [0x66, 0x66, 0x6E, 255])
        #expect(Self.rgba(LTColor.ink, high: false) == [0xF5, 0xF5, 0xF7, 255])
        #expect(Self.rgba(LTColor.hairline, high: false)[3] == Int((0.08 * 255).rounded()))
        // コントラストを上げる
        #expect(Self.rgba(LTColor.ink3, high: true) == Self.rgba(LTColor.ink2, high: false))
        #expect(Self.rgba(LTColor.ink2, high: true)[0] > 0xA3)
        #expect(Self.rgba(LTColor.ink, high: true) == [255, 255, 255, 255])
        #expect(Self.rgba(LTColor.hairline, high: true)[3] >= Int((0.40 * 255).rounded()))
        #expect(Self.rgba(LTColor.hairline2, high: true)[3] >= Int((0.40 * 255).rounded()))
        #expect(Self.rgba(LTColor.ink2OnPhoto, high: true)[3] > Self.rgba(LTColor.ink2OnPhoto, high: false)[3])
    }

    // MARK: F-G-12 お知らせの 空の 文 ・ 初回設定の 通知の 段

    @Test("お知らせの 空の 画面は 来る 物だけ(9:00 の 知らせは ここに 来ない)")
    func inboxEmptyLinesAreTrue() {
        #expect(InboxRulesV136.comingLines == ["Friend申請", "Tripの招待"])
        #expect(!InboxRulesV136.comingLines.contains { $0.contains("9:00") })
        #expect(InboxRulesV136.emptyTitle == "まだ通知はありません")
    }

    @Test("初回設定の 通知の 段は 実際に 来る 物に 合わせる(朝 ・ ラストコール ・ 友だち ・ Trip)")
    func onboardingNotifyLineMatches() {
        let s = LTCopy.onboardingNotifySub
        #expect(s.contains("9:00") && s.contains("ラストコール") && s.contains("友だち") && s.contains("Trip"))
        #expect(!s.contains("だけ"))
        for w in ["なかま", "リクエスト", "こま"] { #expect(!s.contains(w)) }
    }
}
