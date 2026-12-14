import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// v22:Home の ことば・初回・現像ビューの ルール
@MainActor
struct HomeV22Tests {
    @Test func 初回ははじめての9時まで() {
        let defaults = UserDefaults(suiteName: "HomeV22Tests.\(UUID().uuidString)")!
        let cal = Calendar.current
        let day = cal.startOfDay(for: Date())
        let opened = cal.date(bySettingHour: 15, minute: 0, second: 0, of: day)!
        #expect(HomeFirstDay.isInitial(now: opened, defaults: defaults))
        let nextMorning = cal.date(byAdding: .hour, value: 18, to: opened)!.addingTimeInterval(60)
        #expect(!HomeFirstDay.isInitial(now: nextMorning, defaults: defaults))
    }

}
