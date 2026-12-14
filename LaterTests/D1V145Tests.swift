import Testing
import SwiftUI
@testable import Later_再度

struct D1V145Tests {
    @Test func stepsPerHour() {
        let shot = Date(timeIntervalSince1970: 1_700_000_000)
        let opens = shot.addingTimeInterval(20.5 * 3600)
        let a = DevelopStep(shotAt: shot, opensAt: opens, now: shot.addingTimeInterval(3 * 3600 + 5))
        #expect(a.total == 21 && a.done == 3)
        let b = DevelopStep(shotAt: shot, opensAt: opens, now: shot.addingTimeInterval(3 * 3600 + 3000))
        #expect(b.done == 3)                                    // 1時間のうちは 変わらない
        #expect(a.latentT <= Develop.latentMax + 1e-9)
        let last = DevelopStep(shotAt: shot, opensAt: opens, now: opens)
        #expect(abs(last.latentT - Develop.latentMax) < 1e-9 || last.latentT <= Develop.latentMax)
    }

    @Test func revealTimeline() {
        #expect(RevealTiming.state(at: 0.35, reduceMotion: false).phase == .wave)
        #expect(RevealTiming.state(at: 1.0, reduceMotion: false).phase == .milky)
        let mid = RevealTiming.state(at: 6.5, reduceMotion: false)
        #expect(mid.phase == .develop && mid.t > 0.4 && mid.t < 0.6)
        #expect(abs(RevealTiming.state(at: 11, reduceMotion: false).t - 1) < 1e-9)
        #expect(RevealTiming.state(at: 71, reduceMotion: false).t > 1.1)
        #expect(RevealTiming.state(at: 0.2, reduceMotion: true).phase == .milky)
        #expect(RevealTiming.doneAt(reduceMotion: true) == 2.3)
        // あたためる:8倍で 11秒の 進みが 1.5秒 以内
        #expect(RevealTiming.doneAt(reduceMotion: false) / RevealTiming.warmRate <= 1.5)
    }

    @Test func clockRate() {
        let c = RevealClock(); let t0 = Date(); c.start(at: t0)
        c.setRate(8, at: t0.addingTimeInterval(1))
        #expect(abs(c.value(at: t0.addingTimeInterval(2)) - 9) < 1e-6)
    }

    @Test func emergeDarkFirst() {
        #expect(Develop.emerge(y: 0.1, t: 0.3) > Develop.emerge(y: 0.9, t: 0.3))
        let veilOnly = Develop.develop(SIMD3(0.2, 0.4, 0.6), t: 0)
        #expect(abs(veilOnly.x - Develop.veil.x) < 1e-5)
    }

    @Test func latentGridFromPhotoAndSmooth() throws {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 160))
        let img = r.image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 120, height: 80)); UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 80, width: 120, height: 80)) }
        let g = try #require(LatentGrid(photo: img.cgImage!))
        #expect(g.rgb.count == 48 * 3)
        #expect(g.rgb[0] > 0.9 && g.rgb[2] < 0.1)               // 上は 赤
        #expect(g.rgb[(7 * 6) * 3 + 2] > 0.9)                    // 下は 青
        #expect(g.smoothImage() != nil)
        let id = "test-\(UUID().uuidString)"
        try LatentStore.save(g, id: id)
        #expect(LatentStore.load(id: id) == g)
        LatentStore.remove(id: id)
        #expect(LatentStore.load(id: id) == nil)
    }
}

struct D2V145Tests {
    @Test func keyIsFileSafe() {
        #expect(LatentKey.sanitize("_abc.DEF|123.45/x") == "_abc_DEF_123_45_x")
    }

    @Test func gridFromJPEGData() throws {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400))
        let data = r.jpegData(withCompressionQuality: 0.9) { c in UIColor.green.setFill(); c.fill(CGRect(x: 0, y: 0, width: 300, height: 400)) }
        let g = try #require(LatentGrid(imageData: data))
        #expect(g.rgb.count == 144 && g.rgb[1] > 0.8 && g.rgb[0] < 0.3)
    }

    @Test func sweepKeepsOnlyListed() throws {
        let g = try #require(LatentGrid(imageData: UIGraphicsImageRenderer(size: CGSize(width: 30, height: 40)).jpegData(withCompressionQuality: 1) { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 30, height: 40)) }))
        let a = "sweepA-\(UUID().uuidString)", b = "sweepB-\(UUID().uuidString)"
        try LatentStore.save(g, id: a); try LatentStore.save(g, id: b)
        // 他の テストの ファイルを 消さない ように、keeping に 今ある 全部 + a を 入れる
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("latent")
        var keep = Set((try FileManager.default.contentsOfDirectory(atPath: dir.path)).map { String($0.dropLast(5)) }); keep.remove(b)
        LatentStore.sweep(keeping: keep)
        #expect(LatentStore.load(id: a) != nil && LatentStore.load(id: b) == nil)
        LatentStore.remove(id: a)
    }
}

struct D3V145Tests {
    @Test func remainingAndNight() {
        let cal = Calendar.current
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let night = cal.date(bySettingHour: 3, minute: 0, second: 0, of: Date())!
        #expect(DevelopingBuilderV145.remaining(shotCount: 1, now: noon) == TodayFilmRules.frameCount - 1)
        #expect(DevelopingBuilderV145.remaining(shotCount: 1, now: night) == 0)
    }

    @Test func latentNeverExceedsCap() {
        let shot = Date(timeIntervalSince1970: 1_700_000_000)
        for h in stride(from: 0.0, through: 24.0, by: 1.0) {
            let s = DevelopStep(shotAt: shot, opensAt: shot.addingTimeInterval(24 * 3600), now: shot.addingTimeInterval(h * 3600))
            #expect(s.latentT <= Develop.latentMax + 1e-9)
        }
    }
}

struct D5V145Tests {
    @Test func ahapShipsAndParses() throws {
        let url = try #require(Bundle.main.url(forResource: "DevelopReveal", withExtension: "ahap"))
        let obj = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        #expect((obj?["Pattern"] as? [Any])?.count == 4)
    }

    @Test func reducedMotionRateAlignsShadowAndColor() {
        // 2.24秒から rate 3.26:影(4.20 → 1.96 先)= 0.6秒 ・ 色(6.81 → 4.57 先)= 1.4秒
        let r = Double(RevealHapticsV145.reducedRate), o = RevealHapticsV145.reducedOffset
        #expect(abs((4.20 - o) / r - 0.6) < 0.01)
        #expect(abs((6.81 - o) / r - 1.4) < 0.01)
    }

    @Test func warmRateEightTimes() {
        #expect(RevealTiming.warmRate == 8)
        #expect(RevealTiming.endAt(reduceMotion: false) == 71)
    }
}
