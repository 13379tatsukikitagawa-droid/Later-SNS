import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// v19 ME の決めごと
@MainActor
struct V19Tests {
    @Test func えらぶは1日1枚で移る() {
        let saved = MEPickStore.picks
        defer { MEPickStore.picks = saved }
        MEPickStore.picks = [:]
        MEPickStore.set(day: "2026-11-04", shotID: "a", imageData: nil)
        MEPickStore.set(day: "2026-11-04", shotID: "b", imageData: nil)
        #expect(MEPickStore.pick(day: "2026-11-04") == "b")
        #expect(MEPickStore.picks.count == 1)
        MEPickStore.set(day: "2024-01-01", shotID: "old", imageData: nil)
        MEPickStore.prune(now: Date())
        #expect(MEPickStore.pick(day: "2024-01-01") == nil)
    }

}
