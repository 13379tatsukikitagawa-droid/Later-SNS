import Testing
import Foundation
import SwiftUI
@testable import Later_再度

/// v164:シェアの 文・カードの きまり・JPEG の 書き出し
struct ShareCardV164Tests {
    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
    private let link = URL(string: "https://lattag.app/i/nWypQaABcdEf")!

    @Test func 送る文_友だち_Trip() {
        #expect(ShareCardRulesV164.friendText(name: "たつき", link: link) == "たつきが Lattag で待ってる\nhttps://lattag.app/i/nWypQaABcdEf")
        #expect(ShareCardRulesV164.friendText(name: "たつき", link: URL(string: link.absoluteString + "?openExternalBrowser=1")!) == "たつきが Lattag で待ってる\nhttps://lattag.app/i/nWypQaABcdEf")   // 付いていても 消す
        #expect(ShareCardRulesV164.friendText(name: "", link: link).hasPrefix("Lattag で待ってる\n"))
        #expect(ShareCardRulesV164.tripText(name: "沖縄", link: URL(string: "https://x.example/t/abc")!) == "「沖縄」の写真、みんなで撮ろう\nhttps://x.example/t/abc")
    }

    @Test func og_の字() {
        #expect(ShareCardRulesV164.friendTitle(name: "たつき") == "たつきから Lattag の招待")
        #expect(ShareCardRulesV164.friendDescription == "撮った写真は、あしたの9:00 にいっしょにひらく。")
        #expect(ShareCardRulesV164.tripTitle(from: "たつき", trip: "沖縄") == "たつきから Trip「沖縄」の招待")
        #expect(ShareCardRulesV164.tripDescription(start: day(2026, 12, 20), end: day(2026, 12, 23)) == "12/20〜12/23 の4日間。撮った写真は次の日の9:00 にひらく。")
        #expect(ShareCardRulesV164.tripDescription(start: day(2026, 12, 12), end: day(2026, 12, 12)) == "12/12 の1日だけ。撮った写真は次の日の9:00 にひらく。")
    }

    @Test func 日付と曜日() {
        #expect(ShareCardRulesV164.lockDateLine(shared: day(2026, 12, 4)) == "12月5日 土曜日")           // シェアした 日の 次の 日
        #expect(ShareCardRulesV164.lockDateLine(shared: day(2026, 12, 31)) == "1月1日 金曜日")
        #expect(ShareCardRulesV164.md(day(2026, 12, 20)) == "12.20" && ShareCardRulesV164.md(day(2027, 3, 5)) == "3.05")
        #expect(ShareCardRulesV164.weekday(day(2026, 12, 20)) == "SUN" && ShareCardRulesV164.weekday(day(2026, 12, 23)) == "WED")
        #expect(ShareCardRulesV164.days(start: day(2026, 12, 20), end: day(2026, 12, 23)) == 4)
        #expect(ShareCardRulesV164.days(start: day(2026, 12, 12), end: day(2026, 12, 12)) == 1)
        #expect(ShareCardRulesV164.days(start: day(2026, 12, 12), end: day(2026, 12, 1)) == 1)         // 終わりが 前なら 1日
    }

    @Test func 名前の_はみだし() {
        #expect(ShareCardRulesV164.notificationName("たつき") == "たつき")
        #expect(ShareCardRulesV164.notificationName("1234567890") == "1234567890")
        #expect(ShareCardRulesV164.notificationName("12345678901") == "1234567890…")
        let short = ShareCardRulesV164.tripNameFit("沖縄")
        #expect(short.text == "沖縄" && short.size == 104)                                              // 最大 104
        let mid = ShareCardRulesV164.tripNameFit("卒業旅行 大阪")
        #expect(mid.size < 104 && mid.size >= 56 && mid.text == "卒業旅行 大阪")
        let long = ShareCardRulesV164.tripNameFit("卒業旅行 大阪 食べ歩きと温泉めぐりの旅")
        #expect(long.size == 56 && long.text.hasSuffix("…"))                                             // 最小でも 入らなければ「…」
        #expect(ShareCardRulesV164.units(long.text) * 56 <= 640)
        #expect(ShareCardRulesV164.fromName("たつき") == "たつき")
        #expect(ShareCardRulesV164.fromName("きたがわたつきひろしのすけくんだよ").hasSuffix("…"))
    }

    @Test func 招待コードを_リンクから_とる() {
        #expect(ShareCardRulesV164.code(from: link) == "nWypQaABcdEf")
        #expect(ShareCardRulesV164.code(from: URL(string: "https://lattag.app/i/short")!) == nil)
        #expect(ShareCardRulesV164.code(from: URL(string: "https://lattag.app/")!) == nil)
    }

    @MainActor @Test func カードは_1200x630_の_JPEG_400KB以下() throws {
        let cards: [(String, AnyView)] = [
            ("lock", AnyView(LockCardV164(name: "たつき", shared: day(2026, 12, 4)))),
            ("fixed", AnyView(LockCardV164(name: nil))),
            ("ticket", AnyView(TicketCardV164(tripName: "沖縄", start: day(2026, 12, 20), end: day(2026, 12, 23), members: 4, fromName: "たつき"))),
            ("ticket1", AnyView(TicketCardV164(tripName: "鎌倉", start: day(2026, 12, 12), end: day(2026, 12, 12), members: 3, fromName: ""))),
        ]
        for (n, v) in cards {
            let d = try #require(ShareCardRendererV164.jpeg(v), "\(n)")
            #expect(d.count <= ShareCardRulesV164.maxBytes && d.count > 20_000, "\(n) \(d.count)")
            #expect(d.prefix(2) == Data([0xFF, 0xD8]))
            #expect(ShareCardRendererV164.pixelSize(of: d) == CGSize(width: 1200, height: 630), "\(n)")
        }
    }
}
