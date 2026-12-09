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

    @Test func ミルク色の膜はだんだんうすく() {
        let order: [OBStep] = [.signin, .name, .tag, .fr, .nt, .go]
        let values = order.map { OB.milk($0) }
        #expect(values == values.sorted(by: >))
        #expect(OB.milk(.go) == 0 && OB.milk(.signin) == 1)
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

    /// F-A-01:縦の 並びは 置かれた 高さから。844pt で 見本の あき・高い 画面では 上に 多く 足す・低い 画面は 小さく・打って いる 間は 小さな チェキ
    @Test("初回設定:縦の あきは 画面の 高さから")
    func onboardingLayoutFromHeight() {
        let ref = OBLayout.metrics(step: .signin, height: 844, mode: .full)
        #expect(ref.top == 30 && ref.mid == 30 && ref.chekiSlot == 216 && ref.headerTop == 52 && ref.headingScale == 1)
        // 2026-12-09:サインインは チェキ + 見出しを 1つの かたまりに して まんなかへ(上の あきと 見出しの 下の あきを 同じに 分ける)。
        // Pro Max でも チェキと 見出しは はなれない(のびた 分は かたまりの 上と 下へ)
        #expect(OBLayout.centersHero(.signin) && !OBLayout.centersHero(.name))
        let tall = OBLayout.metrics(step: .signin, height: 956, mode: .full)
        #expect(tall.mid - ref.mid <= 10)
        let low = OBLayout.metrics(step: .name, height: 667, mode: .full)           // SE:1段 小さく
        #expect(low.chekiSlot < 216 && low.headingScale < 1 && low.top >= low.minTop && low.mid >= low.minMid)
        let typing = OBLayout.metrics(step: .name, height: 500, mode: .small)
        #expect(typing.chekiSlot == 216 * 0.4 && typing.chekiScale == 0.4)
        #expect(OBLayout.metrics(step: .tag, height: 500, mode: .hidden).chekiSlot == 0)
    }

    /// 2026-12-08:名前の 段は 上の チェキ = アイコンの 写真を えらぶ ボタン(下の アイコンの 行は 消した)
    @Test("名前の 段:チェキを 押すと アイコンの 写真(タグの 段は これまで どおり 写真)・ 写すと 膜が うすく なる")
    func chekiPicksIcon() throws {
        #expect(OBChekiPress.of(.name) == .icon && OBChekiPress.of(.tag) == .photo)
        for s in [OBStep.signin, .id, .fr, .nt, .go] { #expect(OBChekiPress.of(s) == nil, "\(s)") }
        #expect(OBChekiPress.icon.label == LTCopy.onboardingNameIconPick && LTCopy.onboardingNameIconPick == "アイコンの写真をえらぶ")
        // 現像:アイコンが 写ると 膜が うすく なる(あとの 段の 方が うすい 時は そちら)
        #expect(OB.milk(.name, developed: true) < OB.milk(.name) && OB.milk(.name, developed: false) == OB.milk(.name))
        #expect(OB.milk(.go, developed: true) == OB.milk(.go))
        // 右下の 丸:ふつうは 30pt の まま ・ 打って いる 間の 小さな チェキ(0.4)でも 約 18pt
        #expect(OBChekiPick.counterScale(1) == 1 && OBChekiPick.counterScale(0.78) == 1)
        let small = 30 * 0.4 * OBChekiPick.counterScale(0.4)
        #expect(small >= 17 && small <= 19)
        guard Stage03aSource.available else { return }
        let view = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Onboarding/V64/OnboardingV64View.swift"), encoding: .utf8)
        #expect(!view.contains("iconRow") && !view.contains("タップしてえらぶ"))     // 古い 行は のこさない
        #expect(view.contains("IconPickerV81Sheet(") && view.contains("profile.profileImageData = iconData"))   // えらぶ シート と 保存は 前と 同じ
        #expect(view.contains(".accessibilityIdentifier(\"ob.cheki\")"))
    }
}
