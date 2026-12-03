import Testing
import Foundation
import UIKit
@testable import Later_再度

@Suite struct CoverRulesV161Tests {
    @Test func sizesFollowSpec() {
        #expect(CoverRulesV161.coverHeight == 540 && CoverRulesV161.avatarSize == 100 && CoverRulesV161.ringSize == 160)
        #expect(CoverRulesV161.ringRadius == 62 && CoverRulesV161.ringPeriod == 26 && CoverRulesV161.blockOverlap == 204)
    }
    @Test func maskIsPhotoTransparencyNotBlack() {
        let m = CoverRulesV161.maskStops
        #expect(m.map(\.at) == [0, 0.56, 0.76, 0.90, 1] && m.map(\.opacity) == [1, 1, 0.6, 0.18, 0])
        let s = CoverRulesV161.shadeStops
        #expect(s.last?.opacity == 0 && s.first?.opacity == 0.55)         // かげは 下で 0(黒を ぬって 合わせない)
    }
    @Test func scrollParallaxAndPull() {
        #expect(CoverRulesV161.cover(scrollY: 100).offsetY == 42 && CoverRulesV161.cover(scrollY: 100).scale == 1)
        let pull = CoverRulesV161.cover(scrollY: -76)
        #expect(pull.offsetY == 0 && abs(pull.scale - 1.2) < 1e-9)
        #expect(CoverRulesV161.cover(scrollY: 200, reduceMotion: true) == (0, 1))
        #expect(CoverRulesV161.isPast(scrollY: 391) && !CoverRulesV161.isPast(scrollY: 390))     // 540 - 150
    }
    @Test func ringTextFollowsSpec() {
        let me = CoverRulesV161.ringText(isMe: true, handle: "tatsuki", sinceYear: 2026)
        #expect(me == String(repeating: "@TATSUKI • LATTAG • 9:00 • ", count: 2))
        let other = CoverRulesV161.ringText(isMe: false, handle: "yoko_0918", sinceYear: 2026)
        #expect(other == String(repeating: "@YOKO_0918 • SINCE 2026 • ", count: 2) && other.count <= 56)
        let long = CoverRulesV161.ringText(isMe: false, handle: "a_very_long_handle_20", sinceYear: 2026)
        #expect(long == "@A_VERY_LONG_HANDLE_20 • SINCE 2026 • ")                        // 1回だけ(56字を こえても 1回は 出す)
    }
    @Test func ringAnglesAndRotation() {
        let a = CoverRulesV161.ringAngles(count: 4)
        #expect(a == [-90, 0, 90, 180])                                                    // 9時から 時計まわり・上が 0°
        #expect(CoverRulesV161.ringRotation(time: 13, reduceMotion: false) == 180)
        #expect(CoverRulesV161.ringRotation(time: 13, reduceMotion: true) == 0)             // 動きを 減らす:止める
        #expect(abs(CoverRulesV161.ringRotation(time: 26, reduceMotion: false)) < 1e-9)     // 26秒で 1周
    }
    @Test func emojisAreTheSixOnly() {
        #expect(CoverRulesV161.emojis == ["🌙", "🫧", "🍋", "📷", "🎧", "🌷"])
        for e in CoverRulesV161.emojis + [""] { #expect(CoverRulesV161.isValidEmoji(e)) }
        for e in ["🔥", "abc", "🌙🌙"] { #expect(!CoverRulesV161.isValidEmoji(e)) }
    }
    @Test func statsAndLabels() {
        #expect(CoverRulesV161.myStats(shots: 38, kept: 6, waitedHours: 412) == [.init(value: "38", label: "SHOTS"), .init(value: "6", label: "KEPT"), .init(value: "412", label: "WAITED", unit: "h")])
        #expect(CoverRulesV161.friendStats(isFriend: false, shots: 3, kept: 1, trips: 2).isEmpty)       // Friend でない 人には 出さない
        #expect(CoverRulesV161.friendStats(isFriend: true, shots: 31, kept: 4, trips: nil).map(\.label) == ["SHOTS", "KEPT"])
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let d = cal.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        #expect(CoverRulesV161.stamp(d, calendar: cal) == "'26 11 01" && CoverRulesV161.sinceLabel(d, calendar: cal) == "SINCE NOV 2026")
    }
}
