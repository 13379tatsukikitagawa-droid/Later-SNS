import Testing
import Foundation
@testable import Later_再度

/// 段階10:ストーリーと 読み上げ(F-B-10 ・ F-B-11 ・ F-B-09 ・ F-A-08 ・ F-G-07)
struct Stage10VoiceOverTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ h: Int, _ m: Int, day: Int = 10) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }

    @Test("残り時間の 読み上げは「7時間5分」(分は 切りすて・1分 未満は 1分)")
    func spokenDuration() {
        #expect(HomeV134Rules.spokenDuration(7 * 3600 + 5 * 60 + 30) == "7時間5分")
        #expect(HomeV134Rules.spokenDuration(2 * 3600) == "2時間")
        #expect(HomeV134Rules.spokenDuration(5 * 60 + 59) == "5分")
        #expect(HomeV134Rules.spokenDuration(20) == "1分")
        #expect(HomeV134Rules.spokenDuration(0) == "0分")
        #expect(HomeV134Rules.spokenDuration(-30) == "0分")
    }

    @Test("進みは「3枚中1枚」と 読む(「1/3」を 読ませない)")
    func spokenProgress() {
        #expect(HomeV134Rules.spokenProgress(0, of: 3) == "3枚中1枚")
        #expect(HomeV134Rules.spokenProgress(1, of: 3) == "3枚中2枚")
        #expect(LTCopy.a11yProgress(total: "7", n: "2") == "7枚中2枚")
    }

    @Test("今日の フィルムの バー:名前は 見えて いる 字から・値は「あと7時間5分。3枚中1枚」(0枚は 残り時間 だけ)")
    func filmBarValue() {
        let now = at(16, 55)
        let one = HomeV134Rules.filmStatus(shots: 1, now: now, calendar: cal)
        #expect(HomeV134Rules.filmAccessibilityValue(one, shots: 1, now: now) == "あと16時間5分。3枚中1枚")
        let zero = HomeV134Rules.filmStatus(shots: 0, now: now, calendar: cal)
        #expect(HomeV134Rules.filmAccessibilityValue(zero, shots: 0, now: now) == "あと7時間5分")
        let label = HomeV134Rules.filmAccessibilityLabel(one, waiting: 0, cause: .later, dropLine: nil)
        #expect(label.hasPrefix("今日のフィルム。"))
        #expect(!label.contains("/"))
    }

    @Test("バーの Hint は ひらく 先に あわせる(0枚 = シート ・ 1枚 以上 = 現像中)")
    func filmBarHint() {
        #expect(HomeV134Rules.filmBarHint(HomeV134Rules.filmBarRoute(shotCount: 0)) == "残り時間と、撮るボタンをひらく")
        #expect(HomeV134Rules.filmBarHint(HomeV134Rules.filmBarRoute(shotCount: 2)) == "今日撮った写真を見る")
    }

    @Test("友だちの カードの 値「16時間20分待った。3枚中2枚」・まだの 写真・1枚 だけ")
    func cardValue() {
        let shot = at(16, 40, day: 9)                     // あくる日の 9:00 まで 16時間20分
        #expect(HomeV134Rules.cardSpokenValue(index: 1, count: 3, captured: shot, opened: true, calendar: cal) == "16時間20分待った。3枚中2枚")
        #expect(HomeV134Rules.cardSpokenValue(index: 0, count: 1, captured: shot, opened: true, calendar: cal) == "16時間20分待った")
        #expect(HomeV134Rules.cardSpokenValue(index: 2, count: 3, captured: shot, opened: false, calendar: cal) == "まだひらいていません。3枚中3枚")
    }

    @Test("ID の 段:説明は いつも 出す 1行・電波なしは「電波をたしかめて、もう一度」と 読む")
    func handleCopy() {
        #expect(LTCopy.handleHint == "友だちがさがす時に使う・14日ごとに変えられる")
        #expect(HandleField.blockedReason(.unknown, text: "yui") == LTCopy.handleOffline)
        #expect(HandleField.resultSpoken(.unknown, text: "yui") == "電波をたしかめて、もう一度")
        #expect(HandleField.resultSpoken(.ok, text: "yui") == "@yuiはつかえます")
        #expect(HandleField.resultSpoken(.taken, text: "yui") == "@yuiは、もうつかわれています")
        #expect(HandleField.resultSpoken(.invalid(.tooShort), text: "y") == nil)   // 入力の とちゅうは 読まない
    }

    @Test("夜の 招待の 1行は 消した(段階78:9:00 の 字を 重ねない ・ 封筒 だけ)")
    func nightInviteLine() {
        #expect(LTCopy.table["night.invite.line"] == nil)
        #expect(LTCopy.tableEN["night.invite.line"] == nil)
    }

    @Test("通知:許可が ない 時は スイッチの 列を 出さない・まだ 決めて いない 人に「オフ」と 言わない")
    func notifRules() {
        #expect(NotifSettingsRulesV170.showsSwitches(.on))
        #expect(!NotifSettingsRulesV170.showsSwitches(.unset))
        #expect(!NotifSettingsRulesV170.showsSwitches(.off))
        #expect(InboxRulesV136.permissionCard(.unset)?.title == "通知はまだ決めていません")
        #expect(InboxRulesV136.permissionCard(.off)?.title == "通知がオフになっています")
    }

    @Test("新しい 読み上げの 文に 使わない 言葉と わかち書きが ない")
    func newCopyIsClean() {
        let lines = [LTCopy.a11yFilmHintDevelop, LTCopy.a11yFilmHintSheet, LTCopy.a11yPhotoLocked, LTCopy.handleHint, LTCopy.handleOffline, LTCopy.notifUndecided]
        for l in lines {
            #expect(!l.contains(" "))
            for w in ["Friend", "なかま", "リクエスト", "こま"] { #expect(!l.contains(w)) }
        }
    }
}
