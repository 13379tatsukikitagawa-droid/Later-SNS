import Testing
import Foundation
@testable import Later_再度

/// ピンを えらぶ 画面(カレンダーの 思い出の 形):日ごとの マス ・ 月の 見出し ・ 新しい 日が 下 ・ きょうは 鍵 ・ 3枚まで
@MainActor
struct PinPickerCalendarTests {
    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }()
    private func at(_ m: Int, _ d: Int, _ h: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))! }
    private func shot(_ id: String, _ date: Date, open: Bool = true) -> PinPickShotV147 {
        PinPickShotV147(pin: PinnedPhotoV147(id: id, takenAt: date, waited: 0, tags: []), open: open)
    }

    @Test("古い 月が 上 ・ 新しい 日が 下 ・ さいごは きょうの 鍵(写真なし)")
    func ordersOldToNewWithTodayLocked() {
        let now = at(12, 2, 12)
        let shots = [shot("b", at(12, 1, 12)), shot("a", at(11, 29, 12))]
        let ms = PinPickerRulesV147.months(shots, mode: .days, now: now, calendar: cal)
        #expect(ms.map(\.id) == ["2026-11", "2026-12"])
        #expect(ms[0].tiles.map { $0.main?.id } == ["a"])
        #expect(ms[1].tiles.map { $0.main?.id } == ["b", nil])
        #expect(ms[1].tiles.last?.locked == true)
        #expect(PinPickerRulesV147.dayNumber(ms[1].tiles.last!.day, calendar: cal) == "2")
    }

    @Test("日ごと:2枚目は 左上の 小窓 ・ まだ ひらいて いない 物は 出さない / すべて:1枚 1マス")
    func daysUseInsetAndAllSplits() {
        let now = at(12, 5, 12)
        let shots = [shot("x1", at(12, 3, 10)), shot("x2", at(12, 3, 15)), shot("x3", at(12, 3, 20)),
                     shot("y1", at(12, 4, 10)), shot("y2", at(12, 4, 12), open: false)]
        let days = PinPickerRulesV147.months(shots, mode: .days, now: now, calendar: cal).flatMap(\.tiles)
        #expect(days.map { $0.main?.id } == ["x1", "y1", nil])
        #expect(days[0].inset?.id == "x2" && days[1].inset == nil)
        let all = PinPickerRulesV147.months(shots, mode: .all, now: now, calendar: cal).flatMap(\.tiles)
        #expect(all.map { $0.main?.id } == ["x1", "x2", "x3", "y1", nil])
        #expect(PinPickerRulesV147.hasPairs(shots, calendar: cal))
        #expect(!PinPickerRulesV147.hasPairs([shots[3], shots[4]], calendar: cal))       // ひらいた 1枚 だけ → 切りかえは 出さない
    }

    @Test("0:00〜8:59 の 写真は 前の 日 ・ きょう(9:00 から)の 写真は ひらいて いても 鍵")
    func nineAMRule() {
        let now = at(12, 5, 10)
        let shots = [shot("late", at(12, 5, 2)), shot("today", at(12, 5, 9))]
        let tiles = PinPickerRulesV147.months(shots, mode: .all, now: now, calendar: cal).flatMap(\.tiles)
        #expect(tiles.count == 2)
        #expect(tiles[0].main?.id == "late" && PinPickerRulesV147.dayNumber(tiles[0].day, calendar: cal) == "4")
        #expect(tiles[1].locked)
    }

    @Test("えらべるのは ひらいて いて ・ まだ ピンして いない 物 ・ 3枚まで")
    func selectRules() {
        let t = PinPickerRulesV147.Tile(id: "1", day: .now, main: shot("p", .now), inset: nil)
        #expect(PinPickerRulesV147.canSelect(t, pinned: [], pinnedCount: 0))
        #expect(!PinPickerRulesV147.canSelect(t, pinned: ["p"], pinnedCount: 1))
        #expect(!PinPickerRulesV147.canSelect(t, pinned: [], pinnedCount: PinPickerRulesV147.maxPins))
        #expect(!PinPickerRulesV147.canSelect(.init(id: "2", day: .now, main: nil, inset: nil), pinned: [], pinnedCount: 0))
        #expect(PinPickerRulesV147.maxPins == 3 && PinPickerRulesV147.columns == 4 && PinPickerRulesV147.tileRadius == 12)
        #expect(PinPickerRulesV147.months([], mode: .days, now: .now).isEmpty)
    }

    @Test("画面:黒い 1枚(fullScreenCover)・ サムネは 1回 縮めて 置き場 ・ ぼかしを 毎コマ 作らない ・ ライムは「ピンする」1つ")
    func sourceRules() throws {
        guard let src = Stage53Source.text("Today/V147/MyPinsV147.swift") else { return }
        #expect(src.contains(".fullScreenCover(isPresented: $picking)"))
        #expect(!src.contains("presentationDetents([.large])"))
        #expect(src.contains("LayerImageCache.photo(p.imageData, key: \"pinpick-\\(id)\", maxPixel: PinPickerRulesV147.thumbPixel)"))
        #expect(src.contains("OwnReveal.isOpen(takenAt:"))
        #expect(src.contains(".defaultScrollAnchor(.bottom, for: .initialOffset)") && src.contains(".defaultScrollAnchor(.top, for: .alignment)"))   // S116A:新しい 日から ・ 少ない 時は 上に 寄せる
        let picker = src.components(separatedBy: "// MARK: - ピンを えらぶ").last ?? ""
        #expect(!picker.contains(".blur("))
        #expect(picker.components(separatedBy: "LTColor.lime").count == 1)         // ライムの 面は PrimaryButton の 1つ だけ
    }
}
