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
