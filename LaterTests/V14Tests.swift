import Foundation
import SwiftUI
import Testing
@testable import Later_再度

/// v14:テーマの時刻 / 今日のフィルム / ためて つつく / 現像ページャー / 触覚 / 地球儀の回転 / カレンダー / Friend / チェキ フィード
@MainActor
struct V14Tests {
    private let calendar = Calendar.current

    private func date(_ dayOffset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        // 特別な日(0:00〜9:00 も 撮れる日など)に かからない、ふつうの日を 基準にする
        let base = calendar.date(from: DateComponents(year: 2026, month: 10, day: 20))!
        let day = calendar.date(byAdding: .day, value: dayOffset, to: base)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    // MARK: 1 テーマ

    @Test func 黒は21時から9時まで_撮影の有無に関係ない() {
        #expect(!ThemeClock.isNight(date(0, 16, 30)))
        #expect(ThemeClock.isNight(date(0, 22)))
        #expect(ThemeClock.isNight(date(0, 21)))
        #expect(!ThemeClock.isNight(date(0, 9)))
        #expect(ThemeClock.nightStartHour == 21 && ThemeClock.dayStartHour == 9)
        // 撮影したかどうかで、今日のホームを切りかえない
        for state in [HomeState.first, .dawn, .ready(shotAt: Date()), .opened(shotAt: Date()), .more(shotAt: Date(), remaining: 1), .night, .rest] {
            #expect(state.usesChicHome)
        }
        // 撮影の「おやすみ時間」は 0:00〜8:59 のまま(21時台は黒いが撮れる)
        #expect(!CaptureClock.isRestTime(date(0, 22)))
        #expect(CaptureClock.isRestTime(date(0, 6)))
    }

    // MARK: ⓪ 今日のフィルム

    private func shot(_ id: String, _ at: Date) -> TodayShot { TodayShot(id: id, takenAt: at, city: "渋谷区") }

    @Test func チェキ枠は_撮った分_次_あとで() {
        let frames = TodayFilmRules.frames(shots: [shot("a", date(0, 10))], canShoot: true)
        #expect(frames.count == 3)
        if case .shot(_, 0) = frames[0] {} else { Issue.record("1つ目は撮った枠") }
        #expect(frames[1] == .next(index: 1))
        #expect(frames[2] == .later(index: 2))
        let none = TodayFilmRules.frames(shots: [], canShoot: false)
        #expect(none.allSatisfy { if case .later = $0 { return true } else { return false } })
        #expect((0..<3).allSatisfy { TodayFilmRules.tilt(index: $0) == 0 })      // S116A:写真の 枠は 傾けない
    }

    @Test func 月のことばと_あと何時間() {
        #expect(TodayFilmRules.moonTitle(shots: 0) == "今日を撮る")
        #expect(TodayFilmRules.moonTitle(shots: 1) == "もう1枚撮る")
        #expect(TodayFilmRules.moonSubtitle(shots: 1) == "●●○  のこり2枚")
        #expect(TodayFilmRules.moonTitle(shots: 3) == "あしたの9:00から、撮るとひらく")   // 段階54
        #expect(TodayFilmRules.moonSubtitle(shots: 3) == "今日は、ここまで")
        let r = TodayFilmRules.remaining(now: date(0, 16, 30))
        #expect(r.hours == 16 && r.minutes == 30)
        #expect(TodayFilmRules.nextRevealDate(after: date(0, 16, 30)) == date(1, 9))
    }

    @Test func 朝焼けアーチの太陽() {
        #expect(TodayFilmRules.archProgress(shots: [], now: Date()) == nil)
        let p = TodayFilmRules.archProgress(shots: [shot("a", date(0, 9))], now: date(0, 21))!
        #expect(abs(p - 0.5) < 0.001)
    }

    // MARK: ⑧ 現像ページャー

    @Test func 現像ページャー_しきい値と端() {
        let next = DevelopPagerRules.page(after: 0, drag: -80, count: 3)
        #expect(next.page == 1 && !next.hitEnd)
        let end = DevelopPagerRules.page(after: 2, drag: -80, count: 3)
        #expect(end.page == 2 && end.hitEnd)
        let first = DevelopPagerRules.page(after: 0, drag: 80, count: 3)
        #expect(first.page == 0 && first.hitEnd)
        let stay = DevelopPagerRules.page(after: 1, drag: 40, count: 3)
        #expect(stay.page == 1 && !stay.hitEnd)
        let look = DevelopPagerRules.look(index: 1, peek: 0)
        #expect(look.blur == 8 && look.saturation == 0.5 && look.fog == 0.58)
        // のぞいても、完全には見せない
        let peek = DevelopPagerRules.look(index: 2, peek: 1)
        #expect(peek.blur >= 3 && peek.fog >= 0.2)
    }

    // MARK: 2 触覚

    @Test func heartは長押しで520msから190msへ() {
        #expect(abs(Haptics.heartInterval(progress: 0) - 0.52) < 0.0001)
        #expect(abs(Haptics.heartInterval(progress: 1) - 0.19) < 0.0001)
        #expect(Haptics.Tuning.gaps[.tick] == 0.055 && Haptics.Tuning.gaps[.pop] == 0.09)
        #expect(Haptics.Tuning.scrollGap == 0.07)
        #expect(SquishCurve.keys[1].x == 1.07 && SquishCurve.keys[1].y == 0.9)
    }

    // MARK: ⑦ カレンダー

    // MARK: ⑤ Friend

    @Test func Friendは12人まで_相手が12人でもつながれない() {
        #expect(FriendRules.maxFriends == 12)
        #expect(FriendRules.canConnect(myCount: 11, theirCount: 3))
        #expect(!FriendRules.canConnect(myCount: 12, theirCount: 3))
        #expect(!FriendRules.canConnect(myCount: 3, theirCount: 12))
        #expect(FriendRules.fullMessage == "友だちは12人まで")
        #expect(FriendRules.isMutual(mine: ["b"], theirs: ["b"], other: "b"))
        #expect(!FriendRules.isMutual(mine: ["b"], theirs: [], other: "b"))
        let url = FriendRules.link(recordName: "_abc")
        #expect(FriendRules.recordName(from: url) == "_abc")
    }

    @Test func 招待カードは_入るを押すまでpending() throws {
        let defaults = try #require(UserDefaults(suiteName: "V14-\(UUID().uuidString)"))
        #expect(InviteCardStore.status("x", defaults: defaults) == .pending)
        InviteCardStore.set(.accepted, for: "x", defaults: defaults)
        #expect(InviteCardStore.status("x", defaults: defaults) == .accepted)
    }

    // MARK: ⑥ チェキ フィード

    @Test func 手書きフォントが入っている() {
        #expect(UIFont(name: ChekiFont.handName, size: 20) != nil)
    }
}
