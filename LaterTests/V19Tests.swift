import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// v19 ME の決めごと
@MainActor
struct V19Tests {
    /// S104:前の 版で のこした 写しは 期限なしで のこる(1年で 消す 処理は なくした)
    @Test func 前の版の写しは古くても消えない() {
        let saved = MEPickStore.picks
        defer { MEPickStore.remove(day: "2024-01-01"); MEPickStore.picks = saved }
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { c in UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }.jpegData(compressionQuality: 0.8)!
        MEPickStore.setPrepared(day: "2024-01-01", shotID: "old", jpeg: jpeg, tags: [])
        let info = MemoriesRulesS87.dayInfo(LampRules.date(fromDayKey: "2024-01-01")!, days: ProfileDayIndexS65(photos: []))
        #expect(MEPickStore.pick(day: "2024-01-01") == "old")
        #expect(info.kind == .photo)
        #expect(MemoriesPrintRulesS104.prints(photos: [], on: LampRules.date(fromDayKey: "2024-01-01")!).map(\.id) == ["legacy-2024-01-01"])
    }

}
