import Testing
import Foundation
@testable import Later_再度

// 段階54:文言(report 2-2 ・ 5章 2-B)。
// ・9:00 の 1文:自分の 写真は「あしたの9:00から、1枚撮るたびに1枚ひらく」(サーバーの /v1/shots/open と 同じ)。
//   友だちの 写真は 持ち主が のせた 時に 見える(見る 人が 撮ったかは 見ない ・ final-report 4d)。Trip は 9:00 に みんなで ひらく(別の きまり)
// ・のこり時間は「19時間59分」、1時間を 切ったら「59:12」。時刻は H:mm(12時間制の 端末でも)。区切りは「・」
// ・押す 物の 字は 日本語。SINCE ・「現像」・「Friend」を 画面に 出さない
// ・わかち書きの 見張りは 画面に 出る 全部の 文(Swift ・ 表 ・ Localizable の ja ・ InfoPlist の ja)

enum Stage54Scan {
    private static let jaChar = #"[぀-ヺ㐀-鿿]"#

    /// 画面に 出る 文(コメント ・ 記録の 行を のぞく)。(パス, 行番号, 文)
    static func shownLiterals() -> [(path: String, line: Int, text: String)] {
        var out: [(String, Int, String)] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) && !CopyScan.logMarks.contains(where: { line.contains($0) }) {
                for lit in CopyScan.literals(Stage03aSource.codePart(line)) { out.append((path, i + 1, lit)) }
            }
        }
        return out
    }
    static func isJapanese(_ s: String) -> Bool { CopyScan.has(jaChar, s) }
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// xcstrings の ja の 値(キー → 値)
    static func catalogJa(_ file: String) -> [String: String] {
        guard let data = try? Data(contentsOf: Stage03aSource.root.appendingPathComponent(file)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = json["strings"] as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (k, v) in strings {
            if let ja = ((((v as? [String: Any])?["localizations"] as? [String: Any])?["ja"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String { out[k] = ja }
        }
        return out
    }
}

@MainActor
struct Stage54CopyTests {
    // MARK: 1. 9:00 の 1文

    @Test("9:00 の 1文:長い 形と 短い 形(撮らないと ひらかない ことを 言う)")
    func nineRule() {
        #expect(LTCopy.s54RuleOpen == "あしたの9:00から、1枚撮るたびに1枚ひらく")
        #expect(LTCopy.s54RuleShort == "撮るとひらく")
        #expect(LTCopy.filmDoneAfter == LTCopy.s54RuleOpen)
        for s in [LTCopy.zeroSub, LTCopy.zeroSubShot, LTCopy.zeroChekiA11ySealed, LTCopy.onboardingFinishFirstShot,
                  LTCopy.filmSubShot, LTCopy.filmSubShotShort, LTCopy.notYetDevelop, LTCopy.s54LandingPhotoA11y, LTCopy.s54DevelopingA11y(time: "9:12"),
                  LTCopy.s54WidgetToday, LTCopy.s54LiveYesterday, LTCopy.s54LiveYesterdayA11y] {
            #expect(s.contains(LTCopy.s54RuleShort), "\(s)")
        }
        #expect(LTCopy.onboardingSigninKicker.contains("撮るとひらき") && LTCopy.onboardingSigninKicker.contains("友だち"))
        // Today の 月(夜 ・ 3枚 撮った あと ・ はじめての 日)も 撮ると ひらく と 言う
        #expect(TodayFilmRules.moonTitle(shots: 3).contains(LTCopy.s54RuleShort))
        if case .locked(let t, _) = HomeState.night.moonPlan(yesterday: .count(3)) { #expect(t.contains(LTCopy.s54RuleShort), "\(t)") } else { Issue.record("夜は月をロックする") }
        #expect(LTCopy.morningSub.contains("撮るたびに") && !LTCopy.morningSub.hasSuffix("ます。"))
    }

    @Test("表の 文:「同時に」と 9:00 に ひとりでに ひらく 言い方を しない(Trip の 部屋 だけは 9:00 に みんなで ひらく)")
    func tableDoesNotPromiseAutoOpen() {
        for (k, v) in LTCopy.table {
            #expect(!v.contains("同時に"), "\(k): \(v)")
            if v.contains("9:00にひらく") || v.contains("9:00にひらき") { #expect(k.hasPrefix("trip."), "\(k): \(v)") }
        }
        // 友だちの 写真は のせた 時から(見る 人が 撮ったかは 見ない ・ サーバーの /feed は 友だちに なった 時から 今日 のせた 分を 返す)。
        // だから「のせた」を 言う 文に「あした」を 付けない(友だちに なった 直後の 1行も)
        #expect(LTCopy.joinedLine(name: "ゆい") == "ゆいの写真は、のせた時から見られる")
        #expect(LTCopy.s54RuleFriend.contains("のせた時から"))
        for (k, v) in LTCopy.table where v.contains("のせた") {
            #expect(!v.contains("あした") && !v.contains("9:00から"), "\(k): \(v)")
        }
        // 外へ 送る 文(共有の 文 ・ ストーリーの 画像)も「9:00に いっしょに ひらく / 見る」と 言わない
        let share = ShareTextV108.friend(name: "ゆい", handle: "yui_0612") ?? ""
        for s in [share, LTCopy.s54ShareStory] {
            #expect(!s.contains("9:00に") && !s.contains("いっしょにひら") && !s.contains("いっしょに見"), "\(s)")
        }
        if let story = Stage54Scan.text("Today/V134/InviteCardSheetV136.swift") {
            #expect(!story.contains("いっしょに見よう"))
        }
        #expect(LTCopy.publicRecentLocked == "9:00から見られる")
    }

    @Test("0人 Home の 見出しは 変えない(下の 1行 だけ 直す)")
    func zeroHeadingKept() {
        #expect(LTCopy.zeroHeadingLead == "Open it" && LTCopy.zeroHeadingEm == "together.")
        #expect(ZeroFriendsStateV172.sub(.ready) == "今日の1枚は、あしたの9:00から、撮るとひらく。")
        #expect(ZeroFriendsStateV172.sub(.sealed) == "この1枚は、あしたの9:00から、撮るとひらく。")
    }

    // MARK: 2. のこり時間 ・ 時刻

    @Test("のこり時間は 1つの 形:「19時間59分」・ ちょうど「1時間」・ 1時間を 切ったら「59:12」")
    func remainingShape() {
        #expect(LTCopy.remaining(19 * 3600 + 59 * 60 + 40) == "19時間59分")
        #expect(LTCopy.remaining(3600) == "1時間")
        #expect(LTCopy.remaining(3599) == "59:59")
        #expect(LTCopy.remaining(59 * 60 + 12) == "59:12")
        #expect(LTCopy.remaining(5) == "0:05")
        #expect(LTCopy.remaining(-30) == "0:00")
        #expect(HomeV134Rules.countdownText(remaining: 19 * 3600 + 59 * 60) == "19時間59分")
        #expect(HomeV134Rules.countdownParts(remaining: 19 * 3600 + 59 * 60) == .init(hours: 19, minutes: 59))
        #expect(HomeV134Rules.countdownParts(remaining: 3599) == nil)
        #expect(TeaserStoreV152.remaining(until: Date(timeIntervalSince1970: 20 * 3600 + 29 * 60 + 10), now: Date(timeIntervalSince1970: 0)) == "20時間29分")
    }

    @Test("時刻は H:mm(先頭の 0 なし ・ 24時間 ・「午前」を 出さない)")
    func clockShape() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let d = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 9, minute: 5))!
        let e = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 16, minute: 42))!
        let tk = TimeZone(identifier: "Asia/Tokyo")!
        #expect(LTCopy.clock(d, timeZone: tk) == "9:05")
        #expect(LTCopy.clock(e, timeZone: tk) == "16:42")
        #expect(HomeV134Rules.clock(e).range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) != nil)
        #expect(LTCopy.s54ShotAt(time: "9:05") == "9:05に撮った")
    }

    @Test("時刻 ・ のこり時間の 書き方を 画面の コードに ふやさない(HH:mm ・ 時:分 の のこり ・ 19H 59M)")
    func noOtherTimeFormats() {
        guard Stage03aSource.available else { return }
        // のこす 所:同時に うごく 段階の Home(古い 入口)・ 撮った 直後の 秒まで(飾り)・ シェアカードと Recap の「待った」(v164 の 見本)
        let allowHHmm: Set<String> = ["Today/V64/HomeV64Host.swift", "Camera/Views/CaptureAfterShotView.swift"]
        let allowHM: Set<String> = ["Today/V134/HomeV134Rules.swift", "Today/V152/RecapV152.swift"]
        var bad: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            let code = lines.filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
            if code.contains("dateFormat = \"HH:mm") && !allowHHmm.contains(path) { bad.append("\(path) HH:mm") }
            if code.contains("\"%dH %02dM\"") && !allowHM.contains(path) { bad.append("\(path) %dH %02dM") }
            if code.contains(".formatted(.dateTime.hour().minute())") && path.hasPrefix("Today/V145") { bad.append("\(path) 端末まかせの 時刻") }
        }
        #expect(bad.isEmpty, "\(bad.sorted())")
    }

    // MARK: 3. 英語 ・ SINCE ・ 現像 ・ Friend

    @Test("プロフィール:SINCE を 出さない ・ 押す 四角は 日本語")
    func profileWords() {
        let me = CoverRulesV161.ringText(isMe: true, handle: "tatsuki", sinceYear: 2026)
        let other = CoverRulesV161.ringText(isMe: false, handle: "yoko", sinceYear: 2026)
        #expect(!me.contains("SINCE") && !other.contains("SINCE"))
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        #expect(CoverRulesV161.sinceLabel(cal.date(from: DateComponents(year: 2026, month: 9, day: 3))!, calendar: cal) == "2026年9月から")
        #expect([LTCopy.s54ProfileEdit, LTCopy.s54ProfileShare, LTCopy.s54ProfileScan] == ["編集", "送る", "読む"])
        guard let head = Stage54Scan.text("Today/V149/ProfileHeadV149.swift") else { return }
        let code = head.split(separator: "\n").map(String.init).filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
        for w in ["\"EDIT\"", "\"SHARE\"", "\"SCAN\"", "\"SINCE\""] { #expect(!code.contains(w), "\(w)") }
    }

    @Test("予告:SEALED ・ OPENS ・ Sealed / Guess を 出さない")
    func teaserWords() {
        guard let t = Stage54Scan.text("Today/V152/TeaserV152.swift") else { return }
        for w in ["SEALED", "\"OPENS\"", "\"Sealed\"", "\"Guess\"", "%dH"] { #expect(!t.contains(w), "\(w)") }
        #expect(LTCopy.s54TeaserSealed == "かくす" && LTCopy.s54TeaserGuess == "あてっこ")
    }

    @Test("画面の 文に「Friend」「現像」「·」を ふやさない(のこりは 古い 画面と 同時に うごく 段階の ファイル だけ)")
    func noOldWords() {
        guard Stage03aSource.available else { return }
        // 古い 画面(段階60 で 消す ・ ウィジェットの バンドルに 入って いない Later* も)と、同時に うごく 段階(s50 ・ s51)の ファイル
        let allowGenzo: Set<String> = ["LaterWidget/LaterLiveActivity.swift", "LaterWidget/LaterWidgetAccessory.swift", "LaterWidget/LaterWidgetTimeline.swift",
                                       "LaterWidget/LaterWidgets.swift", "Onboarding/OnboardingModel.swift", "Onboarding/OnboardingV2Views.swift",
                                       "Onboarding/WidgetSetupFlow.swift", "Today/DevelopPager.swift", "Today/DevelopSheet.swift"]
        let allowFriend: Set<String> = ["Today/V64/FriendCardV82Sheet.swift", "Today/V64/FriendsV68View.swift", "Today/V64/HomeV64Host.swift"]
        let allowDot: Set<String> = ["Today/V134/StoryV134.swift", "Today/V164/ShareCardViewsV164.swift"]
        var bad: [String] = []
        for (path, line, text) in Stage54Scan.shownLiterals() where Stage54Scan.isJapanese(text) {
            if text.contains("現像") && !allowGenzo.contains(path) { bad.append("\(path):\(line) 現像") }
            if CopyScan.has(#"(?<![A-Za-z.])Friend(?![A-Za-z])"#, text) && !allowFriend.contains(path) { bad.append("\(path):\(line) Friend") }
            if text.contains("·") && !allowDot.contains(path) { bad.append("\(path):\(line) ·") }
        }
        #expect(bad.isEmpty, "\(bad.sorted().prefix(12))")
        for (k, v) in LTCopy.table { #expect(!v.contains("現像") && !CopyScan.has(#"Friend(?![A-Za-z])"#, v), "\(k)") }
    }

    @Test("ウィジェットは 9:00 に ひとりでに ひらくと 言わない")
    func widgetsDoNotLie() {
        guard Stage03aSource.available else { return }
        for p in ["LaterWidget/LattagWidgetsSmall.swift", "LaterWidget/LattagWidgetsMid.swift", "LaterWidget/LattagWidgetsLock.swift",
                  "LaterWidget/LattagLiveViews.swift", "Shared/LattagWidgetSnapshot.swift", "Shared/LattagLiveAttributes.swift"] {
            guard let t = Stage54Scan.text(p) else { continue }
            #expect(!t.contains("\"9:00にひらく\"") && !t.contains("\"あしたの9:00にひらく\"") && !t.contains("9:00ひらく\""), "\(p)")
            // 過去形も 同じ(きのうの 写真は 9:00 に ひとりでに ひらいた のでは なく、撮って ひらいた)
            let code = t.split(separator: "\n").map(String.init).filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
            #expect(!code.contains("9:00にひらいた") && !code.contains("9:00にひらき"), "\(p)")
        }
        #expect(LTCopy.s54WidgetYesterdayLine == "きのうの写真" && LTCopy.s54WidgetYesterdayDesc == "友だちがのせた、きのうの写真")
        #expect(WidgetCopy.text(.tomorrow) == LTCopy.filmSubShot && WidgetCopy.text(.beforeNine) == LTCopy.notYetDevelop)
    }

    // MARK: 4. わかち書きの 見張りを 画面に 出る 全部の 文へ

    @Test("わかち書き:Swift の 文は のこりの ファイル(CopyBaseline)だけ ・ それ 以外は 0")
    func wakachiOnlyInBaseline() throws {
        guard Stage03aSource.available else { return }
        let base = try CopyScan.baseline()
        let over = CopyScan.counts().filter { $0.value.wakachi > (base[$0.key]?.wakachi ?? 0) }.map(\.key).sorted()
        #expect(over.isEmpty, "\(over)")
        // 段階54 で つめた 主な 画面は 0 の まま
        let counts = CopyScan.counts()
        for p in ["Today/V145/DevelopingView.swift", "Today/V64/ReleaseRevealV89View.swift", "Today/V152/TeaserV152.swift", "Today/V64/TripChatV129.swift",
                  "Today/V64/TripSettingsV106.swift", "Today/V64/SelfQRChekiV92View.swift", "LaterWidget/LattagWidgetsMid.swift", "LaterWidget/LattagLiveViews.swift",
                  "CloudKit/LattagAPI.swift", "Today/V64/HandleChangeSheetV94.swift", "Today/FriendQRScanView.swift"] {
            #expect((counts[p]?.wakachi ?? 0) == 0, "\(p)")
        }
        // のこりの 合計は ふやさない(段階54 の あと 43)
        #expect(base.values.reduce(0) { $0 + $1.wakachi } <= 43)
    }

    @Test("わかち書き:Localizable の ja(コードが 使う キー)と InfoPlist の ja にも ない")
    func wakachiInCatalogs() {
        guard Stage03aSource.available else { return }
        let info = Stage54Scan.catalogJa("InfoPlist.xcstrings").filter { CopyScan.has(CopyScan.wakachi, $0.value) }.map(\.key)
        #expect(info.isEmpty, "\(info)")
        let ja = Stage54Scan.catalogJa("Localizable.xcstrings").filter { CopyScan.has(CopyScan.wakachi, $0.value) }
        let used = Set(Stage54Scan.shownLiterals().map(\.text))
        let bad = ja.keys.filter { used.contains($0) }.sorted()
        #expect(bad.isEmpty, "\(bad)")
    }
}
