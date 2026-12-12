import Testing
import Foundation
@testable import Later_再度

/// P01 + v134:はじめての設定(v64 の 8手順 + 質問 ・ 理由)と オープニングの 小さな 部品
@MainActor
struct OnboardingV64Tests {
    @Test func 手順のもどり先とページ番号() {
        #expect(OBStep.signin.back == nil && OBStep.name.back == nil && OBStep.q.back == nil)
        // v134:質問 → 理由 → 名前。はじめるから 通知へ もどれる
        #expect(OBStep.why.back == .q && OBStep.go.back == .nt)
        #expect(OBStep.mail.back == .signin && OBStep.sent.back == .mail)
        #expect(OBStep.id.back == .name && OBStep.id.page == 2 && OBStep.tag.back == .id && OBStep.fr.back == .tag && OBStep.nt.back == .fr)
        #expect(OBStep.name.page == 1 && OBStep.tag.page == 3 && OBStep.fr.page == 4 && OBStep.nt.page == 5)   // v144:全5段(ID が 2)
        #expect(OBStep.signin.page == nil && OBStep.go.page == nil)
        #expect(OBProgressRulesS59.filled(.tag) == 3 && OBProgressRulesS59.filled(.go) == OBProgressRulesS59.total)   // 段階59:進みバー 1つ
        // 保存用の 文字は モックの 名前どおり(「in」は Swift の 予約語なので signin)
        #expect(OBStep(rawValue: "in") == .signin && OBStep.allCases.count == 11)
    }

    @Test func 名前から決まる色はいつも同じ() {
        #expect(OB.colorIndex(for: "あや") == OB.colorIndex(for: "あや"))
        for n in ["あや", "Ken", "ゆい", "a", "🙂"] { #expect((0..<OB.palette.count).contains(OB.colorIndex(for: n))) }
    }

    @Test func 名前とタグのきまりはそのまま() {
        #expect(OnboardingRules.validateName("あや").problem == nil)
        #expect(OnboardingRules.validateName("").problem == .empty)
        #expect(OnboardingRules.validateName("0123456789abcdefghijk").problem == .tooLong)   // v144:20文字まで(21文字で 長すぎ)
        #expect(OnboardingRules.normalizedTag("#ねむい") == "ねむい")
        #expect(OnboardingRules.normalizedTag("ねむ い") == nil)
    }

    @Test func 動きの曲線と日付() {
        #expect(OpeningEase.bezier(0.3, 0.9, 0.3, 1, 0) == 0 && OpeningEase.bezier(0.3, 0.9, 0.3, 1, 1) == 1)
        let mid = OpeningEase.bezier(0.2, 0.8, 0.3, 1, 0.5)
        #expect(mid > 0.5 && mid < 1)   // 先に 進んで ゆっくり とまる
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let d = cal.date(from: DateComponents(year: 2026, month: 11, day: 6))!
        #expect(OpeningStyle.shortDate(d) == "11.06")
        #expect(OpeningStyle.shortDate(d, apostrophe: true) == "'26 11 06")
    }

    /// 2026-12-08:名前の 段は 上の 物 = アイコンの 写真を えらぶ ボタン(下の アイコンの 行は 消した)。S114:物は レンズの 丸(OBLensAvatarS114)
    @Test("名前の 段:レンズの 丸を 押すと アイコンの 写真 ・ 写すと 白い 膜が 消える")
    func lensPicksIcon() throws {
        #expect(LTCopy.onboardingNameIconPick == "アイコンの写真をえらぶ")
        guard Stage03aSource.available else { return }
        let view = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Onboarding/V64/OnboardingV64View.swift"), encoding: .utf8)
        #expect(!view.contains("iconRow") && !view.contains("タップしてえらぶ"))     // 古い 行は のこさない
        #expect(view.contains("IconPickerV81Sheet(") && view.contains("profile.profileImageData = iconData"))   // えらぶ シート と 保存は 前と 同じ
        #expect(view.contains(".accessibilityIdentifier(\"ob.cheki\")"))
        #expect(view.contains("OBLensAvatarS114(initial: initial, colors: colors, image: iconImage") && view.contains(".accessibilityLabel(LTCopy.onboardingNameIconPick)"))
        let scenes = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Onboarding/V64/OnboardingS114Scenes.swift"), encoding: .utf8)
        #expect(scenes.contains("{ milk = 0 }"))                                     // 写すと 膜が 消える(不透明度 だけ)
    }
}
