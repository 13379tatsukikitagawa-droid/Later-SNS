import Testing
import Foundation
import CoreGraphics
@testable import Later_再度

struct Phase3V143Tests {
    @Test func threeRowsAreUniqueAndClean() {
        let rows = TagWords.threeRows(world: ["エモい", "空"], shuffle: { $0 })
        #expect(rows.count == 3)
        let flat = rows.flatMap { $0 }
        #expect(Set(flat).count == flat.count)                      // 段を またいで 重ならない
        #expect(flat.allSatisfy { TagRules.clean($0) == $0 && $0.count <= TagRules.maxLength })
        #expect(rows[0].first == "エモい")                           // 昨日の 世界の ことばは 1段目の 前
    }

    @Test func placeChoiceRoundTrips() {
        for c in [PlaceChoiceV143.city, .region, .none, .words("屋上")] {
            #expect(PlaceChoiceStore.decode(PlaceChoiceStore.encode(c)) == c)
        }
        #expect(PlaceChoiceStore.decode(nil) == .city)
        #expect(PlaceChoiceStore.clean("  いつもの公園いつもの公園いつもの公園  ").count == PlaceChoiceStore.maxWordsLength)
    }

    @Test func focusPullBlurAndRect() {
        #expect(FocusPullRules.hold == 1.0)
        #expect(FocusPullRules.blur(progress: 0) == 0)
        #expect(abs(FocusPullRules.blur(progress: 0.3) - 3) < 0.001)
        #expect(FocusPullRules.blur(progress: 1) == 0)
        let size = CGSize(width: 360, height: 480)
        let start = FocusPullRules.rect(in: size, focus: CGPoint(x: 0.5, y: 0.5), progress: 0)
        #expect(start.minX == 18 && start.width == 324)
        let end = FocusPullRules.rect(in: size, focus: CGPoint(x: 0.5, y: 0.5), progress: 1)
        #expect(abs(end.width - 96) < 0.001 && abs(end.midX - 180) < 0.001)
        #expect(ShutterRules.photoHold == 1.0)
    }

    @Test func developingStageStepsPerHour() {
        let cal = Calendar.current
        let shot = cal.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 9, minute: 12))!
        let open = DevelopingRulesV143.nextOpen(after: shot, calendar: cal)
        #expect(cal.component(.hour, from: open) == 9 && cal.component(.day, from: open) == 27)
        #expect(DevelopingRulesV143.stage(shot: shot, now: shot, calendar: cal) == 0)
        let mid = shot.addingTimeInterval(12 * 3600 + 600)
        let s = DevelopingRulesV143.stage(shot: shot, now: mid, calendar: cal)
        #expect(s > 0.4 && s < 0.6)
        #expect(DevelopingRulesV143.stage(shot: shot, now: open, calendar: cal) == 1)
    }
}
