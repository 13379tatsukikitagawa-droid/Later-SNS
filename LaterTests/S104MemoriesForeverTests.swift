import Foundation
import Testing
@testable import Later_再度

/// S104:自分の 写真は ずっと のこる ・ Memories は チェキの プリントで 見る
@MainActor
struct S104MemoriesForeverTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, _ s: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
    }

    @Test("自分の ME の 写真は 何年 たっても 期限で 消さない ・ Trip と 自分の でない 写真は これまで どおり")
    func ownPhotosNeverExpire() {
        let shot = at(2024, 1, 1), now = at(2026, 12, 12)
        #expect(!PhotoExpiryMaintenance.shouldExpire(capturedAt: shot, tripLastDay: nil, inPersonalSpace: true, isMine: true, pinned: false, now: now, calendar: cal))
        #expect(!PhotoExpiryMaintenance.shouldExpire(capturedAt: shot, tripLastDay: nil, inPersonalSpace: true, isMine: false, pinned: false, now: now, calendar: cal))   // ME の 場所に ある
        #expect(!PhotoExpiryMaintenance.shouldExpire(capturedAt: shot, tripLastDay: nil, inPersonalSpace: false, isMine: true, pinned: false, now: now, calendar: cal))   // 自分が 撮った
        #expect(PhotoExpiryMaintenance.shouldExpire(capturedAt: shot, tripLastDay: nil, inPersonalSpace: false, isMine: false, pinned: false, now: now, calendar: cal))    // 自分の でない
        #expect(PhotoExpiryMaintenance.shouldExpire(capturedAt: shot, tripLastDay: at(2024, 1, 3), inPersonalSpace: false, isMine: true, pinned: false, now: now, calendar: cal))   // Trip の 写真
        #expect(!PhotoExpiryMaintenance.shouldExpire(capturedAt: shot, tripLastDay: at(2024, 1, 3), inPersonalSpace: false, isMine: true, pinned: true, now: now, calendar: cal))   // ピン
        #expect(!PhotoExpiryMaintenance.shouldExpire(capturedAt: at(2026, 12, 10), tripLastDay: nil, inPersonalSpace: false, isMine: false, pinned: false, now: now, calendar: cal))   // 7日 たって いない
    }

    @Test("その日の プリント:ひらいた 物だけ ・ 古い 順 ・ 同じ 秒の 写し(グループごと)は 1枚")
    func openOnDay() {
        let day = at(2026, 12, 10, 0)
        let dates = [at(2026, 12, 10, 21, 0), at(2026, 12, 10, 9, 30), at(2026, 12, 10, 9, 30), at(2026, 12, 11, 8), at(2026, 12, 10, 23, 50)]
        let out = MemoriesPrintRulesS104.openOn(dates, date: { $0 }, day: day, isOpen: { $0 < at(2026, 12, 10, 23) }, cal: cal)
        #expect(out == [at(2026, 12, 10, 9, 30), at(2026, 12, 10, 21, 0)])
    }

    @Test("最近:ひらいた 物 新しい 順 ・ 同じ 秒は 1枚 ・ 上限 12")
    func recentOrder() {
        let base = at(2026, 12, 1)
        let dates = (0..<20).map { base.addingTimeInterval(Double($0) * 3600) } + [base]
        let out = MemoriesPrintRulesS104.recentOpen(dates, date: { $0 }, isOpen: { _ in true })
        #expect(out.count == MemoriesPrintRulesS104.recentLimit)
        #expect(out.first == base.addingTimeInterval(19 * 3600))
        #expect(out == out.sorted(by: >))
        #expect(MemoriesPrintRulesS104.recentOpen(dates, date: { $0 }, isOpen: { $0 < base.addingTimeInterval(3600) }) == [base])
    }

    @Test("プリントの 傾き:-2.2° 〜 2.2° ・ 同じ id は 同じ 角度")
    func tilt() {
        for id in ["a", "b", "legacy-2026-12-01", UUID().uuidString, "dbg-2-1"] {
            let t = MemoriesPrintRulesS104.tilt(id)
            #expect(abs(t) <= 2.2 + 1e-9)
            #expect(t == MemoriesPrintRulesS104.tilt(id))
        }
        #expect(Set(["a", "b", "c", "d", "e", "f", "g"].map(MemoriesPrintRulesS104.tilt)).count > 1)
    }

    @Test("日付の 字:12.10 ・ スタンプ '26 12 10")
    func labels() {
        #expect(MemoriesPrintRulesS104.shortDate(at(2026, 12, 10), cal: cal) == "12.10")
        #expect(MemoriesPrintRulesS104.shortDate(at(2026, 3, 4), cal: cal) == "3.04")
        #expect(MemoriesPrintRulesS104.stamp(at(2026, 12, 10)).hasPrefix("'26 12"))
    }

    @Test("文言:のこる 1行 ・ ビューアの ボタン ・ 1年 / 7日 / のこした の 字は 表に ない")
    func copy() {
        #expect(LTCopy.s104MemoriesForever == "あなたのFirst Takeは、ずっとここにのこります")      // S117F
        #expect([LTCopy.s104ViewerShare, LTCopy.s104ViewerSave, LTCopy.s104ViewerDelete] == ["共有", "保存", "消す"])
        #expect(LTCopy.table["s57_stat.kept"] == nil)
        for (k, v) in LTCopy.table where k.hasPrefix("s104_") { #expect(!v.contains("1年") && !v.contains("7日") && !v.replacingOccurrences(of: "First Take", with: "").contains(" "), "\(k)") }   // S117F:合言葉の 中の 空白は よい
    }

    @Test("ビューア:押せる 所は 44 以上 ・ 動きは 回転 ・ 大きさ ・ ずらし ・ 不透明度 だけ ・ 動画は 今の 1枚 だけ")
    func viewerSource() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        guard let src = try? String(contentsOf: root.appendingPathComponent("Today/V64/MemoriesPrintS104.swift"), encoding: .utf8) else { return }
        #expect(src.contains("frame(width: 76, height: 56)") && src.contains("LTCloseButton(size: 44)"))
        #expect(src.contains("playsVideo: isCur && appeared && !isZoomed"))
        #expect(!src.contains(".blur(") && !src.contains("repeatForever"))
        #expect(src.contains("Task.detached(priority: .userInitiated) { MemoriesPrintRulesS104.decode("))     // 大きな 絵は main の 外
        #expect(src.contains("confirmationDialog(LTCopy.s104ViewerDeleteTitle"))                             // 消す 前に 確認
    }
}
