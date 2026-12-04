import Testing
import Foundation
import UIKit
@testable import Later_再度

@Suite struct PileMathV159Tests {
    @Test func slotFormula() {
        let s0 = PileMathV159.slot(0)                       // a = -7°, R = 130
        #expect(abs(s0.px - cos(-7 * .pi / 180) * 130) < 0.001)
        #expect(abs(s0.py - sin(-7 * .pi / 180) * 130 * 0.86) < 0.001)
        #expect(s0.rot == -15 && s0.delay == 0)
        let s1 = PileMathV159.slot(1)                       // a = 31.5°, R = 168
        #expect(abs(s1.px - cos(31.5 * .pi / 180) * 168) < 0.001)
        #expect(s1.rot == Double((37 % 31) - 15) && abs(s1.delay - 5 * 11 / 16.0) < 1e-9)
        #expect(PileMathV159.count == 16)
    }
    @Test func flightRange() {
        for i in 0..<16 { for k in 0..<60 {
            let f = PileMathV159.flight(i, time: Double(k) * 0.37)
            #expect(f.z >= -1500 && f.z <= 540 && f.opacity >= 0 && f.opacity <= 1)
            #expect(abs(f.scale - 700 / (700 - f.z)) < 1e-9)
        } }
        let a = PileMathV159.flight(0, time: 0), b = PileMathV159.flight(0, time: 11)
        #expect(abs(a.z - b.z) < 1e-6)                      // 11秒で 1周
    }
    @Test func reduceMotionStill() {
        let f = PileMathV159.still(3)
        #expect(f.z == -1200 + Double((3 * 7) % 16) * 105 && f.opacity == 1)
    }
    @Test func originFollowsFinger() {
        #expect(PileMathV159.origin(finger: nil) == CGPoint(x: 0.5, y: 0.52))
        let o = PileMathV159.origin(finger: CGPoint(x: 1, y: 0))
        #expect(abs(o.x - 0.65) < 1e-9 && abs(o.y - 0.40) < 1e-9)
    }
    @Test func samplesAreBundled() {
        for n in PileSamplesV159.names { #expect(UIImage(named: n) != nil) }
    }

    @Test func v162StageAndHero() {
        #expect(PileMathV159.stageHeight == 470)                                            // 520 → 470
        #expect(PileMathV159.stageHeight(screenHeight: 852) == 470 && PileMathV159.stageHeight(screenHeight: 874) == 470)   // iPhone 16 / 16 Pro は そのまま
        #expect(PileMathV159.stageHeight(screenHeight: 667) == 430 && PileMathV159.stageHeight(screenHeight: 700) == 430)   // SE など 小さい 画面だけ 詰める
        #expect(PileScrimV162.stops.map(\.at) == [0, 0.24, 0.66, 0.86, 1] && PileScrimV162.stops.map(\.opacity) == [0.5, 0, 0, 0.55, 1])
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let late = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 59))!
        #expect(CoverRulesV161.stamp(PileScrimV162.tomorrow(late, calendar: cal), calendar: cal) == "'27 01 01")   // あしたの 日付(年を またぐ)
        let after = cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 0, minute: 1))!
        #expect(CoverRulesV161.stamp(PileScrimV162.tomorrow(after, calendar: cal), calendar: cal) == "'27 01 02")  // 0:00 を すぎたら 次の 日
        #expect(PileScrimV162.caption == "9:00、だれと見る？")
    }
}
