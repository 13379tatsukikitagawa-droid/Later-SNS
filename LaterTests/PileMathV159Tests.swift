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
        #expect(PileScrimV162.stops.map(\.at) == [0, 0.24, 0.66, 0.86, 1] && PileScrimV162.stops.map(\.opacity) == [0.5, 0, 0, 0.55, 1])
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let late = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 59))!
        #expect(CoverRulesV161.stamp(PileScrimV162.tomorrow(late, calendar: cal), calendar: cal) == "'27 01 01")   // あしたの 日付(年を またぐ)
        let after = cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 0, minute: 1))!
        #expect(CoverRulesV161.stamp(PileScrimV162.tomorrow(after, calendar: cal), calendar: cal) == "'27 01 02")  // 0:00 を すぎたら 次の 日
        #expect(PileScrimV162.caption == "9:00、だれと見る？")
    }

    /// F-B-03 / F-Z-10:舞台の 高さと 通知の 見本の 位置は 置かれた 大きさから。見本は チェキの テープより 上・3つの 招待は バーより 上
    @Test("0人の Home:舞台の 高さと 見本の 位置")
    func zeroLayoutFitsVisibleHeight() {
        let half = HeroSpecV169.paperH / 2, cta = ShotButtonSpecV158.height
        // iPhone 16(見える 高さ 約 712・上の 安全域 59)・Pro Max(約 816・62)
        for (visible, top) in [(CGFloat(712), CGFloat(59)), (816, 62), (690, 50)] {
            let l = PileMathV159.zeroLayout(visibleHeight: visible, safeTop: top, heroHalfHeight: half, ctaHeight: cta)
            #expect(l.stageHeight + PileMathV159.belowStage(ctaHeight: cta) <= visible + 0.5)     // タイルの 下が バーの 上
            #expect(l.noticeTop >= top + 50)                                                       // 見本は 上の バーの 下
            if visible >= 712 {
                #expect(l.noticeClearsHero)                                                         // 見本が 9:00 の テープに かぶらない
                #expect(l.stageHeight >= PileMathV159.stageHeight)                                  // 舞台は 470 より 小さく しない
                // LOCKED 4:チェキより 下(チェキ → ［撮って招待］の あき)は v169 の 470 の 時と 同じ。足すのは チェキより 上 だけ
                let heroBottom = l.heroCenterY + half
                #expect(abs((l.stageHeight - heroBottom) - (470 - (470 * 0.54 + half))) < 0.01)
                #expect(abs(l.stageHeight - 470 - l.delta) < 0.01)
            }
        }
        // まだ 測って いない(0)= 470 以上で、見本が テープより 上に なる 高さ
        let unknown = PileMathV159.zeroLayout(visibleHeight: 0, safeTop: 59, heroHalfHeight: half, ctaHeight: cta)
        #expect(unknown.noticeClearsHero && unknown.stageHeight >= 470)
        // 見本が もともと テープより 上に ある(上の 安全域が 小さい)= delta 0 で 470 の まま
        let fits = PileMathV159.zeroLayout(visibleHeight: 712, safeTop: 0.5, heroHalfHeight: half, ctaHeight: cta)
        #expect(fits.delta == 0 || fits.stageHeight == 470 + fits.delta)
        // iPhone 16:+40 前後
        let i16 = PileMathV159.zeroLayout(visibleHeight: 712, safeTop: 59, heroHalfHeight: half, ctaHeight: cta)
        #expect(i16.delta >= 38 && i16.delta <= 42 && i16.stageHeight == 470 + i16.delta)
        // とても 低い 画面でも 最小 360
        #expect(PileMathV159.zeroLayout(visibleHeight: 400, safeTop: 20, heroHalfHeight: half, ctaHeight: cta).stageHeight == PileMathV159.minStageHeight)
    }
}
