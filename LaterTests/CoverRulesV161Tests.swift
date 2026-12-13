import Testing
import Foundation
import UIKit
@testable import Later_再度

@Suite struct CoverRulesV161Tests {
    @Test func sizesFollowSpec() {
        #expect(CoverRulesV161.coverHeight == 540 && CoverRulesV161.avatarSize == 100 && CoverRulesV161.ringSize == 160)
        #expect(CoverRulesV161.ringRadius == 62 && CoverRulesV161.blockOverlap == 204)
    }
    /// F-E-04:輪の 大きさは 置かれた 幅から(390 以上は 160・せまい 画面は 小さく)。名前と @ID の 列は 輪の 左だけ
    @Test("プロフィール:輪の 大きさと 字の 列の あき")
    func ringFitsWidth() {
        #expect(CoverRulesV161.ringDiameter(width: 0) == 160)              // まだ 測って いない
        #expect(CoverRulesV161.ringDiameter(width: 393) == 160 && CoverRulesV161.ringDiameter(width: 440) == 160)
        #expect(CoverRulesV161.ringDiameter(width: 375) < 160 && CoverRulesV161.ringDiameter(width: 320) >= 128)
        for w in [CGFloat(375), 393, 402, 440] {
            let d = CoverRulesV161.ringDiameter(width: w)
            // 字の 列の 右はし(左の 余白 20 + 列の 幅)は 輪の 左はしより 8pt 以上 手前
            let textRight = w - 20 - CoverRulesV161.textReserve(ringDiameter: d)
            let ringLeft = CoverRulesV161.ringOuterLeft(width: w, ringDiameter: d)
            #expect(abs(ringLeft - textRight - 8) < 0.01)
        }
        // k = 1:写真は 右から 38pt(v161)・ガラスの 輪の 左はしは 右から 38 + 100 + 30 = 168
        #expect(abs(CoverRulesV161.ringOuterLeft(width: 390, ringDiameter: 160) - (390 - 168)) < 0.01)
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
        #expect(CoverRulesV161.isPast(scrollY: 231) && !CoverRulesV161.isPast(scrollY: 230))     // 段階100:540 - 310(名前の 列が 消えきる 所)
    }
    @Test func ringTextFollowsSpec() {                                                     // 段階57:@ID は 名前の 下に 1回 だけ(輪に くりかえさない)
        let t = CoverRulesV161.ringText()
        #expect(t == String(repeating: "LATTAG • 9:00 • ", count: 3))
        #expect(!t.contains("@") && !t.contains("SINCE") && t.count <= 56)                  // 段階54:SINCE は 消した
    }
    @Test func ringAnglesAndRotation() {
        let a = CoverRulesV161.ringAngles(count: 4)
        #expect(a == [-90, 0, 90, 180])                                                    // 9時から 時計まわり・上が 0°
        // S116A:輪は まわさない(くり返しの 動きなし)・ 名前の 絵文字 ・ えんぴつも 傾けない
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        if let src = try? String(contentsOf: root.appendingPathComponent("Today/V161/ProfileCoverV161.swift"), encoding: .utf8) {
            #expect(!src.contains("ringRotation") && !src.contains("rotationEffect(.degrees(10))") && !src.contains("rotationEffect(.degrees(4))"))
        }
    }
    @Test func emojisAreTheSixOnly() {
        #expect(CoverRulesV161.emojis == ["🌙", "🫧", "🍋", "📷", "🎧", "🌷"])
        for e in CoverRulesV161.emojis + [""] { #expect(CoverRulesV161.isValidEmoji(e)) }
        for e in ["🔥", "abc", "🌙🌙"] { #expect(!CoverRulesV161.isValidEmoji(e)) }
    }
    @Test func statsAndLabels() {
        #expect(CoverRulesV161.myStats(shots: 38, waitedHours: 412) == [.init(value: "38", label: "First Take"), .init(value: "412", label: "待った", unit: LTCopy.s54UnitH)])   // S104:「のこした」は なくした   // 段階57:日本語
        #expect(CoverRulesV161.friendStats(isFriend: false, shots: 3, trips: 2).isEmpty)       // Friend でない 人には 出さない
        #expect(CoverRulesV161.friendStats(isFriend: true, shots: 31, trips: nil).map(\.label) == ["First Take"])     // S117F
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let d = cal.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        #expect(CoverRulesV161.stamp(d, calendar: cal) == "'26 11 01" && CoverRulesV161.sinceLabel(d, calendar: cal) == "2026年11月から")
    }
}
