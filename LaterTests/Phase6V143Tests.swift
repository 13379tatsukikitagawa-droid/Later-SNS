import Testing
import Foundation
@testable import Later_再度

struct Phase6V143Tests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }
    private func at(_ h: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: h))! }

    @Test func dialHoursToNine() {
        #expect(OBDialRulesV143.hoursToNine(from: at(20), calendar: cal) == 13)
        #expect(OBDialRulesV143.hoursToNine(from: at(8), calendar: cal) == 1)
        #expect(OBDialRulesV143.hoursToNine(from: at(9), calendar: cal) == 24)
    }

    @Test func dialEaseAndHours() {
        #expect(OBDialRulesV143.ease(0) == 0 && OBDialRulesV143.ease(1) == 1)
        #expect(OBDialRulesV143.ease(0.1) < 0.1)                 // はじめは ゆっくり
        #expect(OBDialRulesV143.ease(0.9) > 0.9)                 // 終わりも ゆっくり(近づく)
        #expect(OBDialRulesV143.hoursPassed(progress: 1, total: 13) == 13)
        #expect(OBDialRulesV143.hoursPassed(progress: 0, total: 13) == 0)
        #expect(OBDialRulesV143.holdSeconds == 2.4 && OBDialRulesV143.rewindSeconds == 0.48)
    }

    @Test func resumeSkipsRemovedSteps() {
        #expect(OnboardingRouter.resume(saved: "q", signedIn: true) == .name)
        #expect(OnboardingRouter.resume(saved: "why", signedIn: true) == .name)
        #expect(OnboardingRouter.resume(saved: "why", signedIn: false) == .signin)
        #expect(OBStep.name.pageLabel == "NAME")
    }
}

struct F1V144Tests {
    @Test func englishOnlyWhenNoJapaneseInPreferred() {
        #expect(AppLanguage.isEnglish(preferred: ["en-JP", "ja-JP"], bundle: ["en"]) == false)      // 英語が 先頭でも 日本語が 入って いれば 日本語
        #expect(AppLanguage.isEnglish(preferred: ["ja-JP"], bundle: ["ja"]) == false)
        #expect(AppLanguage.isEnglish(preferred: ["en-US"], bundle: ["en"]) == true)
    }

    @Test func cityNameAvoidsPrefecture() {
        #expect(CapturePlaceNaming.cityName(locality: "目黒区", subLocality: nil, subAdministrativeArea: nil, administrativeArea: "東京都") == "目黒区")
        // 英語の 端末で 区が「Tokyo」(都道府県と 同じ)で 返る 時は 次の 候補
        #expect(CapturePlaceNaming.cityName(locality: "Tokyo", subLocality: "Meguro", subAdministrativeArea: nil, administrativeArea: "Tokyo") == "Meguro")
        #expect(CapturePlaceNaming.cityName(locality: nil, subLocality: nil, subAdministrativeArea: "横浜市", administrativeArea: "神奈川県") == "横浜市")
        #expect(CapturePlaceNaming.cityName(locality: "Tokyo", subLocality: nil, subAdministrativeArea: nil, administrativeArea: "Tokyo") == "Tokyo")
    }
}

@MainActor
struct F2V144Tests {
    @Test func diveClockStopsWhenStill() {
        let m = HashDiveModel()
        m.reduceMotion = true
        m.appear()
        #expect(m.isClockRunning == false)           // 動かさない 設定:止まって いる 間は 時計を 回さない
        m.disappear()
    }

    @Test func diveClockStopsWhenInactive() {
        let m = HashDiveModel()
        m.reduceMotion = false
        m.appear()
        #expect(m.isClockRunning == true)            // 入ってくる 動きの 間は 回る
        m.setActive(false)
        #expect(m.isClockRunning == false)           // 見えない 間は 止まる
        m.disappear()
    }
}

struct F5V144Tests {
    @Test func fiveStepsWithIdSeparate() {
        #expect(OBStep.name.page == 1 && OBStep.id.page == 2 && OBStep.tag.page == 3 && OBStep.fr.page == 4 && OBStep.nt.page == 5)
        #expect(OBStep.id.pageLabel == "ID" && OBStep.fr.pageLabel == "FRIENDS")
        #expect(OBStep.id.back == .name && OBStep.tag.back == .id)
    }

    @Test func shortStatusWords() {
        #expect(HandleField.short(.tooShort) == "3文字から")
        #expect(HandleField.short(.dotEdge) == "「.」は間だけ" && HandleField.short(.doubleDot) == "「.」は間だけ")
        #expect(HandleField.short(.badChar) == "使えない")
    }
}

struct F6V144Tests {
    @Test func inviteMessageAndFiltering() {
        #expect(ContactInviteRulesV144.message(name: "あやか", link: "https://x/y") == ShareCardRulesV164.friendText(name: "あやか", link: URL(string: "https://x/y")!))   // 段階21(F-D-20):v164 の 1か所から
        let p = [ContactInviteRulesV144.Person(id: "1", name: "あやか", phone: "090"), .init(id: "2", name: "ゆう", phone: " "), .init(id: "3", name: "", phone: "080")]
        #expect(ContactInviteRulesV144.invitable(p).map(\.id) == ["1"])
        #expect(ContactInviteRulesV144.explainLines[0] == "連絡先は、招待を送るためだけに使います")
        #expect(!ContactInviteRulesV144.explainLines.joined().contains("照ら"))
    }
}
