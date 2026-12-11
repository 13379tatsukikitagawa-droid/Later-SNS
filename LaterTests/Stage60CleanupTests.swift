import SwiftUI
import Testing
@testable import Later_再度

/// 段階60(report 3-F):古い 画面の 片づけ。呼ぶ 所が 0 の 画面を 消し、まだ 出る 3つの 画面(解禁の 選ぶ 画面 ・ 招待に 入る 画面 ・ Trip の 作成)を トークンと 共通の 部品に そろえた
@MainActor
struct Stage60CleanupTests {
    /// アプリの ソース(Debug ・ テストを のぞく)に もう 無い 宣言
    static let removedDeclarations = [
        "struct NewGroupFlowView", "struct WidgetSetupFlow", "struct UsageGuideV105", "struct DevelopingV143View",
        "struct TagScreen:", "struct ProfileV82View", "struct ProfileTripRow", "struct ScreenFrameColorSheet", "enum ScreenFrameStore",
        "enum LGColor", "struct LGPressableStyle", "enum LGMotion", "struct LGButtonStyle", "struct SettingsMenuView",
        "struct YesterdayV64View", "struct TopBar", "struct ProfileEditScreen", "struct GlassFill",
        "struct MinimalSplashView", "struct PrivacyPolicyView", "isSplashActive",
        // 段階78:Friends の 画面は 1つ(FriendsV68View)。前の Home の Friends シートと そこへの 道
        "struct FriendsSheetV134", "FriendsSheetV134(", "openFriendsSheetV147", "showFriendsSheet", "friendsSeg",
        // 段階81:呼ぶ 所が 0 の 画面 ・ 部品(テスト ・ Debug から しか 呼ばれて いなかった 物)
        "struct LaterDayView", "struct DayRing", "struct OnboardingWelcomeView", "struct DevelopRevealRenderer", "struct OnboardingTagChips",
        "struct OnboardingTagCount", "struct OnboardingTagInputField", "struct FirstGuideView", "struct ShootGuideReplayView", "struct DoubleRingIcon",
        "struct FeedEndV106", "struct FilmCanArt", "struct FilmPips", "struct PendingBlurRowV153", "struct FriendFeedDebugV153",
        "struct MarqueeFlow", "class MarqueeFlowMotion", "struct MarqueeFlowWidthKey", "enum InstaxShareFrame", "struct GlassCapsule", "struct GlassRect",
        "enum OnboardingTuning", "enum TapConsumption", "struct V5Backdrop",
    ]

    @Test func 消した_画面は_もう_ない() {
        guard Stage03aSource.available else { return }
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            for line in lines where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                for d in Self.removedDeclarations where code.range(of: NSRegularExpression.escapedPattern(for: d) + #"(?![A-Za-z0-9_])"#, options: .regularExpression) != nil {
                    found.append("\(path): \(d)")
                }
            }
        }
        #expect(found.isEmpty, "\(found)")
    }

    @Test func 消した_ファイルは_もう_ない() {
        guard Stage03aSource.available else { return }
        for f in ["Group/Views/NewGroupFlowView.swift", "Settings/SettingsMenuView.swift", "Profile/Views/ProfileEditScreen.swift",
                  "Onboarding/WidgetSetupFlow.swift", "Today/V64/UsageGuideV105.swift", "Today/V64/ScreenFrameV112.swift",
                  "Today/V64/TopBar.swift", "Today/V64/FriendsTabV110.swift",
                  "DesignSystem/LGColor.swift", "DesignSystem/LGMotion.swift", "DesignSystem/LGPressable.swift",
                  // 段階62:出す 道の 無い スプラッシュ ・ 文章を アプリに 持つ 前の 規約 ・ 使わない グラデ
                  "Theme/MinimalSplashView.swift", "Settings/PrivacyPolicyView.swift", "Theme/AppTheme.swift",
                  "Today/V134/FriendsSheetV134.swift"] {
            #expect(!FileManager.default.fileExists(atPath: Stage03aSource.root.appendingPathComponent(f).path), "\(f)")
        }
    }

    /// まだ 出る 画面は 生の 色 ・ 生の 字 ・ 古い ボタンの 形 を 使わない
    @Test func 解禁と_招待の_画面は_トークンと_共通の_部品() throws {
        guard Stage03aSource.available else { return }
        for f in ["Today/UnlockPostView.swift", "Today/GroupJoinFlow.swift"] {
            let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent(f), encoding: .utf8)
            let code = text.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
            #expect(!code.contains("Color(hex:"), "\(f) に 生の 色")
            #expect(!code.contains(".system(size:"), "\(f) に 生の 字")
            #expect(!code.contains("PressScaleStyle") && !code.contains("SquishButtonStyle"), "\(f) に 古い ボタンの 形")
            #expect(!code.contains(".spring(response:"), "\(f) に 生の ばね")
            #expect(code.contains("PrimaryButton"), "\(f) が 共通の 主ボタンを 使って いない")
        }
        let join = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/GroupJoinFlow.swift"), encoding: .utf8)
        #expect(join.contains("LTCloseButton(") && join.contains("LTSpinner()") && join.contains(".ltSheet("))
        #expect(!join.contains("\"INVITATION\""))
        let unlock = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/UnlockPostView.swift"), encoding: .utf8)
        #expect(!unlock.contains("Post to group") && !unlock.contains("Keep it to me") && !unlock.contains("SHAKE TO DEVELOP"))
    }

    /// ボタンの 言葉は ひらいた 画面(ReleaseRevealV89View)と 同じ
    @Test func 解禁の_ボタンは_のせる_と_自分だけ() {
        #expect(LTCopy.s60UnlockPost == "投稿する")
        #expect(LTCopy.s60UnlockKeep == "自分だけ")
        #expect(LTCopy.s60UnlockCount(n: "3") == "きのう・1/3")
        for t in [LTCopy.s60UnlockShake, LTCopy.s60UnlockKeepShaking, LTCopy.s60JoinInvitation] {
            #expect(!t.contains(" ") && !t.contains("現像") && !t.contains("こま"))
        }
    }

    /// 「自分だけ」を 押した あとの お知らせは「消しました」に しない(YesterdayPostStore.skip は 端末に のこし、共有の 写しだけ 外す)
    @Test func 自分だけの_あとの_お知らせは_消したと_言わない() throws {
        #expect(LTCopy.s60UnlockKeptToast.contains("自分だけ"))
        #expect(!LTCopy.s60UnlockKeptToast.contains("消"))
        guard Stage03aSource.available else { return }
        let today = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/TodayView.swift"), encoding: .utf8)
        #expect(!today.contains("\"消しました\\n昨日の1枚\""))
        #expect(today.contains("LTCopy.s60UnlockKeptToast"))
    }

    /// 前は 画面の フレームの 印を 借りて いた「オープニングが 終わったか」
    @Test func オープニングの_印は_専用() {
        let before = OpeningGateV170.finished
        defer { OpeningGateV170.finished = before }
        OpeningGateV170.finished = false
        #expect(OpeningGateV170.finished == false)
        OpeningGateV170.finished = true
        #expect(OpeningGateV170.finished)
    }

    /// Trip の 招待リンクを 作る 入口は TripCreator に 1つ(消した NewGroupFlowView から うつした)
    @Test func Tripの_リンクを_作る_入口は_TripCreator() throws {
        guard Stage03aSource.available else { return }
        let room = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/GroupChatRoom.swift"), encoding: .utf8)
        #expect(room.contains("TripCreator.makeLink("))
        #expect(!room.contains("NewGroupFlowView"))
    }

    /// 禁止の 緑の 名前は もう 無い
    @Test func 禁止の_緑の_名前は_ない() {
        guard Stage03aSource.available else { return }
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            for line in lines where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                if code.range(of: #"LaterColor\.(film|filmLight|filmPale|liveGreen)\b|Darkroom\.(orange|paleGreen)\b"#, options: .regularExpression) != nil { found.append(path) }
            }
        }
        #expect(found.isEmpty, "\(found)")
    }

    /// 段階62:使わない 緑(前の 別名 neonGreen ・ limeGreen ・ brandLightGreen ・ 前の Later の 緑の パレット)は もう 無い。
    /// のこりの 緑は 名前の ない 所も 0(禁止の 緑の のこり = 0 ファイル)
    @Test func 使わない_緑は_消した() throws {
        #expect(Stage03aColorTests.greenLegacyFiles.isEmpty)
        guard Stage03aSource.available else { return }
        let colors = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Theme/AppColors.swift"), encoding: .utf8)
        let code = colors.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
        for name in ["neonGreen", "limeGreen", "brandLightGreen", "laterAccent", "laterBackground", "corkboardCTAText"] {
            #expect(!code.contains("static let \(name)"), "\(name) が のこって いる")
        }
        let me = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/V64/MEV86View.swift"), encoding: .utf8)
        #expect(!me.contains("3BD35A"))
    }
}
