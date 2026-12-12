import Testing
import Foundation
@testable import Later_再度

// 段階3b:文字列表は 1つ(F-Z-05)・知らせは 1つの 部品(F-G-08)・文の きまりの 見方(F-Z-14)

/// 文の 目(lattag-server/test/copy.test.ts と 同じ 決まり)
enum CopyScan {
    /// 使わない 言葉(質問11 で 「友だち」に きめた)。「こま」は「ここまで」「こまかい」「こまった」を 外す
    /// 2026-12-12:BeReal と 同じ「友だちリクエスト」を 使う ので「リクエスト」は 外した(「申請」は 表の テスト ・ 画面の 字の テストで 見る)
    static let banned = #"なかま|(?<!こ)こま(?![かっるりられろせすし])"#
    private static let ja = #"[\u3040-\u30FF\u3400-\u9FFF\uFF66-\uFF9F々〆]"#
    /// わかち書き:日本語の あいだ(と 日本語と 英数字の あいだ)の 空白
    static let wakachi = "\(ja)[ \\u3000]+(?:\(ja)|[A-Za-z0-9])|[A-Za-z0-9][ \\u3000]+\(ja)"
    /// 記録 ・ 止める 所の 文は 画面に 出ないので 見ない
    static let logMarks = ["print(", "NSLog(", "os_log(", "debugPrint(", "AuthLog.", "logger.", "Logger(", "assert(", "assertionFailure(", "fatalError(", "precondition"]

    static func has(_ pattern: String, _ s: String) -> Bool { !Stage03aSource.matches(pattern, in: s).isEmpty }

    /// 行の 中の 文字列(" と " の あいだ)
    static func literals(_ code: String) -> [String] {
        var out: [String] = [], cur = "", inStr = false
        let it = Array(code)
        var i = 0
        while i < it.count {
            let c = it[i]
            if c == "\\" && inStr, i + 1 < it.count { cur.append(c); cur.append(it[i + 1]); i += 2; continue }
            if c == "\"" {
                if inStr { out.append(cur); cur = "" }
                inStr.toggle(); i += 1; continue
            }
            if inStr { cur.append(c) }
            i += 1
        }
        return out
    }

    /// Localizable.xcstrings の 日本語に 使わない 言葉が ある キー(コードの 文字列が この キーなら 数える)
    static func catalogBannedKeys() -> Set<String> {
        let url = Stage03aSource.root.appendingPathComponent("Localizable.xcstrings")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = json["strings"] as? [String: Any] else { return [] }
        var out: Set<String> = []
        for (key, v) in strings {
            let value = (((v as? [String: Any])?["localizations"] as? [String: Any])?["ja"] as? [String: Any]).flatMap { ($0["stringUnit"] as? [String: Any])?["value"] as? String } ?? ""
            if has(banned, value) { out.insert(key) }
        }
        return out
    }

    /// ファイルごとの (使わない 言葉, わかち書き) の 数
    static func counts() -> [String: (banned: Int, wakachi: Int)] {
        let bad = catalogBannedKeys()
        var out: [String: (Int, Int)] = [:]
        for (path, lines) in Stage03aSource.swiftFiles() {
            var b = 0, w = 0
            for line in lines where !Stage03aSource.isCommentLine(line) && !logMarks.contains(where: { line.contains($0) }) {
                for lit in literals(Stage03aSource.codePart(line)) {
                    if has(banned, lit) || bad.contains(lit) { b += 1 }
                    if has(wakachi, lit) { w += 1 }
                }
            }
            if b > 0 || w > 0 { out[path] = (b, w) }
        }
        return out
    }

    static func baseline() throws -> [String: (banned: Int, wakachi: Int)] {
        let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent("LaterTests/CopyBaseline.txt"), encoding: .utf8)
        var out: [String: (Int, Int)] = [:]
        for line in text.components(separatedBy: "\n") where !line.hasPrefix("#") && !line.isEmpty {
            let p = line.components(separatedBy: "\t")
            if p.count == 3, let b = Int(p[1]), let w = Int(p[2]) { out[p[0]] = (b, w) }
        }
        return out
    }
}

@MainActor
struct Stage03bCopyTests {
    // MARK: 表は 1つ

    @Test("アプリの 表(Shared/LTCopy.swift)は サーバーの 表(copy.ja.json)と 同じ")
    func swiftTableMatchesJSON() throws {
        guard Stage03aSource.available else { return }
        let data = try Data(contentsOf: Stage03aSource.root.appendingPathComponent("lattag-server/src/copy.ja.json"))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var table: [String: String] = [:]
        for (k, v) in json where !k.hasPrefix("_") { table[k] = v as? String }
        #expect(table == LTCopy.table, "表が ずれた:python3 -I scripts/gen_copy.py で 作りなおす")
    }

    @Test("表の 文:使わない 言葉と わかち書きが ない")
    func tableHasNoBannedWordsOrSpacing() {
        let banned = LTCopy.table.filter { CopyScan.has(CopyScan.banned, $0.value) }.map(\.key).sorted()
        let spaced = LTCopy.table.filter { CopyScan.has(CopyScan.wakachi, $0.value) }.map { "\($0.key): \($0.value)" }.sorted()
        #expect(banned.isEmpty, "使わない 言葉: \(banned)")
        #expect(spaced.isEmpty, "わかち書き: \(spaced)")
    }

    @Test("表の 文:せかさない ・ 人の 数を 出さない(DESIGN_SPEC 0.4)")
    func tableFollowsCopyRules() {
        for (k, v) in LTCopy.table {
            #expect(!v.contains("早く") && !v.contains("まだ？") && !v.contains("まだ?"), "せかす 文: \(k)")
            #expect(!CopyScan.has(#"\{[a-zA-Z]+\}人"#, v) && !CopyScan.has(#"[0-9]+人"#, v), "人の 数: \(k)")
        }
    }

    @Test("差しこみは 1回だけ(名前の 中の {name} を もう一度 ひらかない)")
    func substitutionIsSinglePass() {
        #expect(LTCopy.friendBecame(name: "ゆい") == "ゆいと友だちになりました")
        #expect(LTCopy.friendBecame(name: "{name}") == "{name}と友だちになりました")
        #expect(LTCopy.text("no.such.key") == "no.such.key")
    }

    @Test("呼び方は「友だち」・ボタンは 追加 → リクエスト済み ・ 来た リクエストも 追加(2026-12-12 BeReal 型)")
    func friendWords() {
        #expect(LTCopy.wordFriend == "友だち")
        #expect(LTCopy.actionRequest == "追加")
        #expect(LTCopy.actionRequested == "リクエスト済み")
        #expect(LTCopy.actionApprove == "追加")
        #expect(LTCopy.friendRequests == "友だちリクエスト")
        #expect(LTCopy.friendRequestSub(ago: "3分前") == "リクエスト・3分前")
        #expect(LTCopy.table.values.allSatisfy { !$0.contains("申請") })
    }

    // MARK: コードの 文

    @Test("目の テスト:わかち書きと 使わない 言葉の 見つけ方")
    func detectorSelfCheck() {
        for s in ["Apple で つづける", "長押しで 撮る", "9:00 に ひらく", "あと 10分"] { #expect(CopyScan.has(CopyScan.wakachi, s), "\(s)") }
        for s in ["Appleでつづける", "きのうの投稿はここまで · 次は、あしたの9:00", "GOOD MORNING", "1/3 · 9:00"] { #expect(!CopyScan.has(CopyScan.wakachi, s), "\(s)") }
        for s in ["3こま", "のこり2こま", "なかまと"] { #expect(CopyScan.has(CopyScan.banned, s), "\(s)") }
        for s in ["今日は、ここまで", "こまかい", "こまった"] { #expect(!CopyScan.has(CopyScan.banned, s), "\(s)") }
        #expect(CopyScan.literals(#"Text("a \(b) c").x("d") // "e""#) == [#"a \(b) c"#, "d", "e"])
    }

    @Test("新しい 文に 使わない 言葉(なかま ・ こま)と わかち書きを 足さない(のこりは CopyBaseline.txt の 数まで)")
    func codeCopyOnlyShrinks() throws {
        guard Stage03aSource.available else { return }
        let base = try CopyScan.baseline()
        var over: [String] = []
        for (path, c) in CopyScan.counts() {
            let b = base[path] ?? (0, 0)
            if c.banned > b.banned { over.append("\(path) 使わない言葉 \(c.banned) > \(b.banned)") }
            if c.wakachi > b.wakachi { over.append("\(path) わかち書き \(c.wakachi) > \(b.wakachi)") }
        }
        #expect(over.isEmpty, "文が ふえた(LTCopy の 表へ ・ つめて 書く): \(over.sorted().prefix(10))")
    }

    @Test("直した 画面には 使わない 言葉と わかち書きが もう ない")
    func fixedScreensAreClean() {
        guard Stage03aSource.available else { return }
        let counts = CopyScan.counts()
        let clean = ["Today/V165/FriendActionV165.swift", "DesignSystem/LTToast.swift",
                     "Shared/LTCopy.swift", "Today/V134/MorningNightV134.swift", "Today/CameraOpenRule.swift", "Today/V64/DirectMessageView.swift"]
        for p in clean { #expect(counts[p] == nil, "\(p): \(String(describing: counts[p]))") }
    }

    // MARK: 9:00 の まわりの 文(うそを 言わない)

    @Test("フィルムの バー:送れて いない 時は 短い 形も ある(「…」に しない)・ひらけない 時は バーに のこす")
    func filmSubLine() {
        let now = Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date())!
        let s = HomeV134Rules.filmStatus(shots: 1, now: now)
        let later = HomeV134Rules.filmSubLine(s, pending: true, cause: .later, revealSub: nil)
        #expect(later.full == ShotUploadRules.pendingSub(.later))
        #expect(later.short == "あとで送ります")
        let off = HomeV134Rules.filmSubLine(s, pending: false, cause: .later, revealSub: RevealPrepRules.sub(offline: true))
        #expect(off.full == "電波がもどったらひらきます" && off.full == LTCopy.revealOffline)   // 段階14 の RevealPrepRules と 表が 同じ
        #expect(HomeV134Rules.filmAccessibilityLabel(s, waiting: 0, cause: .later, dropLine: "x", revealLine: RevealPrepRules.line(1, offline: true)).hasSuffix("電波がもどったらひらきます"))
        let plain = HomeV134Rules.filmSubLine(s, pending: false, cause: .later, revealSub: nil)
        #expect(plain.full == LTCopy.filmSubShot && plain.short == LTCopy.filmSubShotShort)
        #expect(plain.full.count >= plain.short.count)
    }

    @Test("夜の 文:きのう 撮って いない 日に「きのう撮った1枚」と 言わない")
    func nightLeadDoesNotLie() {
        // 段階7(F-B-05):夜の 文は 数を 言わない 形に した(撮った 日 =「1枚撮るたびに1枚ひらく」)。読み上げは HomeV134Rules.nightSpoken
        #expect(!LTCopy.nightLeadZero.contains("{count}") && !LTCopy.nightLeadShot.contains("{count}"))
        #expect(!LTCopy.nightLeadZero.contains("きのう") && !HomeV134Rules.nightSpoken(shots: 0, now: Date(), target: Date().addingTimeInterval(3600)).contains("きのう"))
    }

    @Test("撮れない 時の 文は 表から(枚 ・ 撮れる)")
    func cameraDeniedCopy() {
        #expect(CameraOpenRule.deniedCopy(.deniedShotsUsed)?.title == LTCopy.cameraDeniedUsedTitle)
        #expect(CameraOpenRule.deniedSpoken(.deniedNight) == LTCopy.cameraDeniedNightSpoken)
        #expect(CameraOpenRule.deniedCopy(.deniedShotsUsed)?.detail.contains("枚") == true)
    }
}

// MARK: - F-G-08 知らせの 部品は 1つ

@MainActor
struct Stage03bToastTests {
    @Test("出すと 読み上げる(改行は 句点で ・ ボタンの 名前も)")
    func announcesOnShow() {
        let c = LTToastCenter()
        var spoken: [String] = []
        c.announce = { spoken.append($0) }
        c.after = { _, _ in }
        c.show("送れませんでした", kind: .error)
        c.show("1行目\n2行目", kind: .note, button: LTToastButton(label: "撮る", run: {}))
        #expect(spoken == ["送れませんでした", "1行目。2行目。撮る"])
    }

    @Test("時間:ふつう ・ 成功 2.5秒 ・ エラー 6秒 ・ ボタンつきは 6秒(VoiceOver では 消さない)")
    func durations() {
        #expect(LTToastRules.seconds(kind: .note, hasButton: false, voiceOver: false) == 2.5)
        #expect(LTToastRules.seconds(kind: .success, hasButton: false, voiceOver: true) == 2.5)
        #expect(LTToastRules.seconds(kind: .error, hasButton: false, voiceOver: false) == 6)
        #expect(LTToastRules.seconds(kind: .note, hasButton: true, voiceOver: false) == 6)
        #expect(LTToastRules.seconds(kind: .note, hasButton: true, voiceOver: true) == nil)
    }

    @Test("時間が きたら 消える ・ 新しい 知らせは 古い 時計で 消えない")
    func autoDismiss() {
        let c = LTToastCenter()
        c.announce = { _ in }
        var timers: [(TimeInterval, @MainActor () -> Void)] = []
        c.after = { s, f in timers.append((s, f)) }
        c.show("a", kind: .error)
        #expect(timers.first?.0 == 6)
        c.show("b")
        timers[0].1()                                   // 古い 時計
        #expect(c.item?.text == "b")
        timers[1].1()
        #expect(c.item == nil)
    }

    @Test("ボタンを 押すと とじて から 動く")
    func pressRunsButton() {
        let c = LTToastCenter()
        c.announce = { _ in }
        c.after = { _, _ in }
        var ran = false
        c.show("x", button: LTToastButton(label: "撮る", run: { ran = true }))
        c.press()
        #expect(ran)
        #expect(c.item == nil)
    }

    @Test("Home への 入口は 種類を つけて 送る")
    func homeActionCarriesKind() {
        final class Box: @unchecked Sendable { var got: [LTToastKind] = [] }
        let box = Box()
        let token = NotificationCenter.default.addObserver(forName: .homeToastRequested, object: nil, queue: nil) { box.got.append(LTToastAction.kind(of: $0)) }
        defer { NotificationCenter.default.removeObserver(token) }
        LTToastAction.home("e", kind: .error)
        LTToastAction.home("s", kind: .success)
        LTToastAction.home("n")
        #expect(box.got == [.error, .success, .note])
    }

    @Test("自分で トーストを 持つ 画面を ふやさない(LTToast へ ・ のこりは へらす だけ)")
    func ownToastStatesOnlyShrink() {
        guard Stage03aSource.available else { return }
        // まだ 自分の トーストを 持つ 所(段階で LTToast へ うつす)。ここに 無い ファイルで 作ったら 落ちる
        let legacy: Set<String> = Self.legacyToastFiles
        var found: Set<String> = []
        for (path, lines) in Stage03aSource.swiftFiles() where path != "DesignSystem/LTToast.swift" {
            if lines.contains(where: { !Stage03aSource.isCommentLine($0) && CopyScan.has(#"@State\s+(?:private\s+)?var\s+\w*[tT]oast\w*\s*:\s*String\?"#, $0) }) { found.insert(path) }
        }
        #expect(found.subtracting(legacy).isEmpty, "新しい 自前の トースト: \(found.subtracting(legacy).sorted())")
    }

    /// 3b で うつした:Home(TodayView)・Friends ・ さがす ・ Friends の シート ・ 通知 ・ QR を 読む ・ 撮影 ・ 新しい Trip ・ Trip の 部屋 ・ Trip の チャット ・ 初回設定。
    /// のこり(Trip の 外側 ・ プロフィール ・ 共有 ・ QR の チェキ ・ 古い 画面 ・ DEBUG の 確認画面)は 次の 段階で うつす(DESIGN_SPEC 8.4)
    static let legacyToastFiles: Set<String> = [
        "Today/GroupChatRoom.swift", "Today/GroupSettings.swift", "Today/V134/ProfileV143.swift", "Today/V134/ShareInviteV134.swift",
        "Today/V134/TripPhotoViewerV143.swift", "Today/V134/TripQRSheetV143.swift", "Today/V134/TripRecapV143.swift",
        "Today/V134/TripRoomV143Host.swift", "Today/V152/RecapV152.swift",
        "Today/V165/FriendNoticeV165.swift", "Today/V64/ProfileEditV88View.swift", "Today/V64/ProfileV82View.swift",
        "Today/V64/RecapPlayerV86View.swift", "Today/V64/SelfQRChekiV92View.swift",
        "Today/V64/TripSettingsV106.swift", "Today/V64/WidgetOfferV104.swift", "Today/VerticalPhotoViewer.swift",
    ]
}
