import Testing
import SwiftUI
@testable import Later_再度

/// S118T3:日本語の 字を BeReal と 同じ 形に(カメラ ・ はじめての 設定 ・ プロフィール ・ 設定 ・ ポップ ・ 部品 ・ 公開 ・ v164 ・ ウィジェット)
@Suite struct S118T3TypeSweepTests {
    @Test("ウィジェットの 日本語の 役割(WText)は アプリの LTText と 同じ 大きさ ・ 太さ")
    func widgetRolesMatchApp() {
        let pairs: [(WText, LTText)] = [(.body, .body), (.caption, .caption), (.title, .title), (.name, .name),
                                         (.button, .button), (.buttonSmall, .buttonSmall), (.heading(22), .heading(22))]
        for (w, a) in pairs {
            #expect(w.size == a.size, "\(w)")
            #expect(w.weight == a.weight, "\(w)")
        }
    }

    @Test("空の 案内(HintStateS107)は BeReal の 役割(題 17 太字 ・ 説明 15 ・ ボタン 15)")
    func hintStateRoles() {
        #expect(HintStateRulesS107.titleSize == LTText.title.size)
        #expect(HintStateRulesS107.messageSize == LTText.body.size)
        #expect(HintStateRulesS107.buttonSize == LTText.button.size)
        #expect(ShotButtonSpecV158.titleSize == LTText.button.size)
    }

    /// 直した ファイル:明朝 ・ セリフ(日本語)・ 足した 行間 ・ heavy + 字間 が のこって いない
    static let swept = [
        "Settings/SafetyS50.swift", "Settings/AccountDeletionView.swift", "Profile/Views/ReportSheet.swift", "Profile/Views/UserDetailView.swift",
        "Today/Public/PublicViewsS47.swift",
        "Onboarding/V64/OnboardingV64View.swift", "Onboarding/V64/OnboardingV64Parts.swift", "Onboarding/V64/OnboardingV143Parts.swift",
        "Onboarding/V64/AppleReconnectSheet.swift", "Onboarding/V64/AboutLattagS114.swift", "Onboarding/V64/OnboardingS114Roll.swift",
        "Pop/PopParts.swift", "Pop/TripPass.swift",
        "DesignSystem/HintStateS107.swift", "DesignSystem/ShotButtonV158.swift", "DesignSystem/LTShareTarget.swift",
        "Camera/Views/TagScreenV134.swift", "Camera/Views/PlaceSheetV143.swift", "Camera/Views/MusicSheet.swift",
        "Camera/Services/CaptureScreenV21.swift", "Camera/Services/VideoModeLayer.swift", "Camera/Views/CaptureFlow.swift",
        "LaterWidget/LattagWidgetsSmall.swift", "LaterWidget/LattagWidgetsMid.swift", "LaterWidget/LattagWidgetsLock.swift",
        "LaterWidget/LattagLiveViews.swift",
    ]

    @Test("直した 画面:mincho ・ serif ・ Typo.title ・ lineSpacing ・ 日本語の heavy + 字間 が ない")
    func sweptClean() throws {
        guard Stage03aSource.available else { return }
        for path in Self.swept {
            let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
            let code = text.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart)
            for bad in ["mincho(", "LTFont.serif(", "Typo.title(", ".lineSpacing(", "LTFont.ui(13.5", "weight: .heavy)).tracking", "Typo.ui(800"] {
                #expect(!code.contains { $0.contains(bad) }, "\(path) に \(bad)")
            }
        }
    }

    @Test("ウィジェットの 日本語は 役割から(medium の 日本語 ・ 明朝の 予備 なし)")
    func widgetsUseRoles() throws {
        guard Stage03aSource.available else { return }
        for path in ["LaterWidget/LattagWidgetsSmall.swift", "LaterWidget/LattagWidgetsMid.swift", "LaterWidget/LattagWidgetsLock.swift", "LaterWidget/LattagLiveViews.swift"] {
            let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
            #expect(text.contains("WFont.ja("), "\(path)")
            #expect(!text.contains("weight: .medium"), "\(path) に medium(日本語 W4)")
        }
        let shared = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Shared/LattagWidgetSnapshot.swift"), encoding: .utf8)
        // WFont の 中 だけ を 見る(App Group へ 書体を 送る しくみ `WidgetSharedFonts` は そのまま)
        let wfont = shared.components(separatedBy: "enum WFont {").last?.components(separatedBy: "enum WidgetSharedFonts").first ?? ""
        #expect(wfont.contains("static func ja("))
        #expect(!wfont.contains("LaterMincho") && !wfont.contains("KleeOne"))
        // ユーザー:飾り 以外は システム書体。ウィジェットの 字は ぜんぶ SF(Barlow ・ Space Mono ・ Inter ・ Instrument Serif の 入口を 消した)
        for face in ["SpaceMono", "Barlow", "Inter-", "InstrumentSerif", "Caveat", "design: .rounded"] {
            #expect(!wfont.contains(face), "WFont に \(face)")
        }
    }

    @Test("大きな 数字 ・ 時計は SF の 太字(ウィジェット ・ ライブ アクティビティ ・ 共有の カード)")
    func bigNumbersAreBoldSF() throws {
        guard Stage03aSource.available else { return }
        func read(_ p: String) throws -> String { try String(contentsOf: Stage03aSource.root.appendingPathComponent(p), encoding: .utf8) }
        let live = try read("LaterWidget/LaterLiveActivity.swift")
        #expect(live.contains("WFont.system(size: 34, weight: .bold)"))
        #expect(!live.contains("design: .rounded"))
        let lock = try read("LaterWidget/LattagWidgetsLock.swift")
        #expect(lock.contains(".font(WFont.system(size: 20, weight: .bold))"))
        let scene = try read("LaterWidget/LaterWidgetScene.swift")
        #expect(!scene.contains("weight: .semibold, design: .rounded"))
        let card = try read("Today/V164/ShareCardViewsV164.swift")
        #expect(!card.contains("SpaceMono") && !card.contains("Barlow"))
        let chat = try read("DesignSystem/ChatKit.swift")
        #expect(!chat.contains("LTFont.serif("))
    }
}
