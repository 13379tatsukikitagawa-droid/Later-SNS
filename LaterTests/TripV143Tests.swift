import Testing
import Foundation
import UIKit
import AVFoundation
@testable import Later_再度

struct TripV143Tests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c }
    private func d(_ m: Int, _ day: Int, _ h: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: h))! }

    @Test func daysAndStates() {
        let days = TripV143Rules.days(start: d(11, 25), end: d(11, 27), created: d(11, 1), now: d(11, 26), cal: cal)
        #expect(days.count == 3)
        #expect(TripV143Rules.state(of: days[0], now: d(11, 26), cal: cal) == .opened)
        #expect(TripV143Rules.state(of: days[1], now: d(11, 26), cal: cal) == .today)
        #expect(TripV143Rules.state(of: days[2], now: d(11, 26), cal: cal) == .tomorrow)
        #expect(TripV143Rules.chipSub(day: days[1], now: d(11, 26), cal: cal) == "11.26・きょう")   // 段階58:区切りは s54Sep(「·」は 使わない)
        #expect(TripV143Rules.waitingLine(day: days[2], now: d(11, 26), cal: cal) == "あしたの9:00から撮れる")
    }

    @Test func remainingAndCodes() {
        #expect(TripV143Rules.remaining(shots: 14) == 9)
        #expect(TripV143Rules.remaining(shots: 30) == 0)
        #expect(TripV143Rules.destinationCode("大阪") == "OSA")
        #expect(TripV143Rules.destinationCode("どこか") == "TRP")
        let a = TripV143Rules.code(name: "大阪", id: UUID()), b = TripV143Rules.code(name: "大阪", id: UUID())
        #expect(a.hasPrefix("OSA-") && a.count == 8 && a != b)        // 同じ 行き先でも IDが ちがえば コードが ちがう
    }

    @Test func createFlowRules() {
        #expect(TripNewV143Rules.cleanName("  京都  ") == "京都")
        #expect(TripNewV143Rules.cleanName(String(repeating: "あ", count: 30)).count == TripNewV143Rules.maxName)
        #expect(!TripNewV143Rules.isSelectable(d(11, 20), today: d(11, 26), cal: cal))
        #expect(TripNewV143Rules.isSelectable(d(11, 26, 0), today: d(11, 26), cal: cal))
        var r = TripNewV143Rules.pick(d(11, 25), start: nil, end: nil, cal: cal)
        #expect(r.start != nil && r.end == nil)
        r = TripNewV143Rules.pick(d(11, 27), start: r.start, end: r.end, cal: cal)
        #expect(TripNewV143Rules.dayCount(start: r.start, end: r.end, cal: cal) == 3)
        r = TripNewV143Rules.pick(d(12, 1), start: r.start, end: r.end, cal: cal)          // 選びなおし
        #expect(r.end == nil)
        #expect(TripNewV143Rules.weeks(from: d(11, 26), cal: cal).count == 5)
    }

    @Test func recapScenesAndTimings() {
        let photos = (0..<18).map { RecapPhotoV143(id: "\($0)", image: nil, takenBy: "a", place: "", time: "10:00") }
        let one = RecapSceneV143.build(days: [(1, d(11, 25), photos)], oneDay: true)
        #expect(one.first == .title(count: 18))
        #expect(one.filter { if case .photo = $0 { return true } else { return false } }.count == 6)   // 3枚おきに 最大6枚
        if case .end(let c)? = one.last { #expect(c == 18) } else { Issue.record("last is not end") }
        // 1日ぶんで 約12秒:2.2 + 1.3 + 6×1.1 + 2.3 = 12.4
        #expect(abs(RecapSceneV143.totalSeconds(one) - 12.4) < 0.01)
        let all = RecapSceneV143.build(days: (1...4).map { ($0, d(11, 24 + $0), photos) }, oneDay: false)
        #expect(all.filter { if case .day = $0 { return true } else { return false } }.count == 3)    // Trip ぜんぶ:最大3日
    }

    @Test func tripLinkParsesToToken() {
        let url = URL(string: TripLinkV143.shortURL(token: "abcdEFGH1234"))!
        #expect(AppLinks.parse(url) == .trip(token: "abcdEFGH1234"))
        #expect(TripKeyLink.key(from: url.absoluteString) == "abcdEFGH1234")
    }

    @Test func qrCorrectionLevels() {
        #expect(LattagQR.image(for: TripLinkV143.shortURL(token: "abcdEFGH1234"), correction: .h) != nil)
        let long = "later://join?shareUrl=https://www.icloud.com/share/048QUuOQglIyxDdrKDRVre3wg"
        let m = LattagQR.image(for: long, correction: .m), h = LattagQR.image(for: long, correction: .h)
        #expect(m != nil && h != nil)
        #expect(m!.size.width < h!.size.width)          // M は H より 点が 少ない(細かく なりすぎない)
    }
}

struct RecapVideoV143Tests {
    @Test func frameCountsFollowSceneSeconds() {
        let photos = (0..<18).map { RecapPhotoV143(id: "\($0)", image: nil, takenBy: "a", place: "", time: "10:00") }
        let scenes = RecapSceneV143.build(days: [(1, Date(), photos)], oneDay: true)
        let counts = RecapVideoRulesV143.frameCounts(scenes)
        #expect(counts.last == 0)                                         // おわりは 動画に 入れない
        #expect(counts.first == 66)                                       // 2.2秒 × 30
        #expect(Double(RecapVideoRulesV143.totalFrames(scenes)) / 30 > 12 && Double(RecapVideoRulesV143.totalFrames(scenes)) / 30 < 12.6)
    }

    @MainActor @Test func exportsAPlayableVideo() async throws {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 90, height: 120)).image { c in UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: 90, height: 120)) }
        let photos = (0..<4).map { RecapPhotoV143(id: "\($0)", image: img, takenBy: "あ", place: "目黒区", time: "10:00") }
        let scenes = RecapSceneV143.build(days: [(1, Date(), photos)], oneDay: true)
        let url = await RecapVideoExporterV143.export(scenes: scenes, destCode: "OSA", name: "大阪", range: "11.25 – 11.27", people: 4)
        let u = try #require(url)
        let asset = AVURLAsset(url: u)
        let duration = try await asset.load(.duration).seconds
        #expect(duration > 4 && duration < 12)
        let track = try await asset.loadTracks(withMediaType: .video).first
        #expect(try await track?.load(.naturalSize) == CGSize(width: 1080, height: 1920))
        try? FileManager.default.removeItem(at: u)
    }
}
