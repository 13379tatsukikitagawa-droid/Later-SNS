import Testing
import Foundation
import SwiftUI
import UIKit
@testable import Later_再度

// 段階3(土台1)の a:F-Z-08(振動の 入口を 1つ)・ F-Z-03(中身の 字の 濃さ)・ F-Z-07(色の 正は LTColor)。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(BannedWordsV136Tests と 同じ やり方)。

/// ソースを 読む ための 小さな 道具
enum Stage03aSource {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static var available: Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent("Later 再度.xcodeproj").path) }
    /// 見ない 所(デザインの 見本 ・ 古い 参考 ・ サーバー ・ テスト ・ Debug)
    static let skipDirs: Set<String> = [".git", ".claude", ".wrangler", "node_modules", "worktrees", "Design", "Docs", "LaterTests", "LaterUITests",
                                        "server", "lattag-server", "build", "DerivedData", "Reference", "Reference_final", "Debug"]

    /// (リポジトリからの 相対パス, 行)
    static func swiftFiles() -> [(path: String, lines: [String])] {
        let fm = FileManager.default
        let base = root.standardizedFileURL.path
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        var out: [(String, [String])] = []
        for case let url as URL in en {
            if skipDirs.contains(url.lastPathComponent) { en.skipDescendants(); continue }
            guard url.pathExtension == "swift", let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            var rel = url.standardizedFileURL.path
            if rel.hasPrefix(base + "/") { rel.removeFirst(base.count + 1) }
            out.append((rel, text.components(separatedBy: "\n")))
        }
        return out
    }

    /// 行の 後ろの `//` コメントを 取りのぞく(文字列の 中の `//` は のこす)
    static func codePart(_ line: String) -> String {
        var out = "", inStr = false
        let it = Array(line)
        var i = 0
        while i < it.count {
            let c = it[i]
            if c == "\\" && inStr, i + 1 < it.count { out.append(c); out.append(it[i + 1]); i += 2; continue }
            if c == "\"" { inStr.toggle() }
            if !inStr, c == "/", i + 1 < it.count, it[i + 1] == "/" { break }
            out.append(c); i += 1
        }
        return out
    }

    static func isCommentLine(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.hasPrefix("//") || t.hasPrefix("*") || t.hasPrefix("/*")
    }

    static func matches(_ pattern: String, in s: String) -> [NSTextCheckingResult] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length))
    }
}

// MARK: - F-Z-08 振動の 入口は Haptics.play の 1つ

@MainActor
@Suite(.serialized)
struct Stage03aHapticsTests {
    private func setup(_ level: AppHapticsSetting.Level = .strong) {
        AppHapticsSetting.level = level
        Haptics.recordsPlays = true
        Haptics.isMuted = false
        Haptics.resetForTesting()
    }
    private func teardown() { Haptics.recordsPlays = false; Haptics.isMuted = false; AppHapticsSetting.level = .strong; Haptics.resetForTesting() }

    @Test("生の UIFeedbackGenerator は Haptics(ExposureHaptics.swift)の 中だけ")
    func noRawFeedbackGeneratorsOutsideHaptics() {
        guard Stage03aSource.available else { return }
        let raw = #"\b(UIImpactFeedbackGenerator|UISelectionFeedbackGenerator|UINotificationFeedbackGenerator)\b|\.sensoryFeedback\("#
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where path != "Camera/Services/ExposureHaptics.swift" {
            for (n, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                if !Stage03aSource.matches(raw, in: Stage03aSource.codePart(line)).isEmpty { hits.append("\(path):\(n + 1)") }
            }
        }
        #expect(hits.isEmpty, "生の 振動: \(hits.prefix(10))")
    }

    @Test("LTHaptics は 名前の 付けかえ だけ:どの 瞬間も Haptics.play を 1回 通る")
    func everyMomentGoesThroughHapticsPlay() {
        for m in LTHaptics.Moment.allCases {
            setup()
            LTHaptics.play(m)
            #expect(Haptics.playedLog == [LTHaptics.kind(for: m)], "\(m)")
        }
        teardown()
    }

    @Test("成功と warning は 今の 手ごたえ(システムの 通知)の まま Haptics を 通る(CHHaptic に するのは 質問18 の あと)")
    func successAndWarningKeepTheirFeel() {
        for m in [LTHaptics.Moment.success, .posted, .opened, .friend] { #expect(LTHaptics.kind(for: m) == .notifySuccess) }
        #expect(LTHaptics.kind(for: .warning) == .notifyWarning)
        // 2重に 鳴らさない:成功の すぐ あとの 成功は 鳴らない
        setup()
        LTHaptics.play(.success)
        Thread.sleep(forTimeInterval: 0.06)
        LTHaptics.play(.friend)
        #expect(Haptics.playedLog == [.notifySuccess])
        teardown()
    }

    @Test("振動を オフに すると LTHaptics も 鳴らない")
    func offSilencesLTHaptics() {
        setup(.off)
        LTHaptics.play(.friend); LTHaptics.play(.pinned); LTHaptics.hourTick(progress: 0.5)
        #expect(Haptics.playedLog.isEmpty)
        teardown()
    }

    @Test("録画中は LTHaptics も 鳴らない")
    func mutedWhileRecording() {
        setup()
        Haptics.isMuted = true
        LTHaptics.play(.success); LTHaptics.play(.warning); LTHaptics.irisTick(progress: 1)
        #expect(Haptics.playedLog.isEmpty)
        teardown()
    }

    @Test("全体で 40ms に 1回:1つの 動作で 2つ 鳴らさない")
    func globalThrottleCoversEveryEntry() {
        setup()
        LTHaptics.play(.success); LTHaptics.play(.pinned); Haptics.play(.invitePress)
        #expect(Haptics.playedLog == [.notifySuccess])
        teardown()
    }

    @Test("v169［撮って招待］・撮る ボタン・知りあいかもの × も 入口は Haptics.play")
    func movedPressHapticsAreKinds() {
        setup()
        Haptics.play(.invitePress)
        Haptics.resetForTesting()
        Haptics.play(.shotFire)
        #expect(Haptics.playedLog == [.shotFire])
        setup(.off)
        Haptics.play(.sel); Haptics.play(.invitePress)
        #expect(Haptics.playedLog.isEmpty)
        teardown()
    }

    /// 前の 形 ・ 強さの まま 鳴らす 種類(質問18 まで)
    static let keptKinds: [Haptics.Kind] = [.nineAM, .printTicket, .tear, .developingPeek, .enter, .shotFire, .invitePress, .notifySuccess, .notifyWarning,
                                           .homeSwitch, .oldLight, .oldMedium, .oldHeavy, .oldRigid, .oldSoft, .oldSelection, .oldError]

    @Test("前に 倍率なしで 鳴って いた 振動は「ひかえめ」でも 同じ 強さ(倍率なし ・ さわる 段に 入れない)")
    func movedKindsAreUnscaled() {
        #expect(Set(Haptics.Kind.allCases.filter(\.keepsOldStrength)) == Set(Self.keptKinds))
        for k in Self.keptKinds {
            #expect(Haptics.strength(k, intensity: 0.5, level: .normal) == 0.5, "\(k)")
            #expect(Haptics.strength(k, intensity: 1, level: .strong) == 1, "\(k)")
            #expect(!k.isTouchTier, "\(k)")
        }
        // 新しい 種類は 今まで どおり 設定の 倍率つき
        #expect(Haptics.strength(.pop, intensity: 1, level: .normal) == AppHapticsSetting.Level.normal.scale)
        // ひかえめ でも 鳴る(さわる 段で 落とさない)
        setup(.normal)
        Haptics.play(.oldSoft, intensity: 0.3)
        #expect(Haptics.playedLog == [.oldSoft])
        teardown()
    }

    @Test("前の 生の UIKit の 所は 同じ 形 ・ 同じ 強さの 種類で 鳴らす")
    func oldCallSitesReplayTheSameShape() {
        guard Stage03aSource.available else { return }
        let expected: [(String, String)] = [
            ("Profile/Views/ProfileFilmHaptics.swift", "Haptics.play(.oldLight, intensity: 0.5)"),
            ("Profile/Views/ProfileFilmHaptics.swift", "Haptics.play(.oldMedium, intensity: 0.7)"),
            ("Profile/Views/ProfileFilmHaptics.swift", "Haptics.play(.oldRigid, intensity: 0.4)"),
            ("Profile/Views/ProfileFilmHaptics.swift", "Haptics.play(.oldSoft, intensity: 0.3)"),
            ("Profile/Views/ProfileFilmHaptics.swift", "Haptics.play(.oldMedium, intensity: 0.8)"),
            ("Profile/Views/ProfileFilmHaptics.swift", "Haptics.play(.oldHeavy, intensity: 1.0)"),
            ("Theme/HapticsManager.swift", "public static func swipeFeedback() { Haptics.play(.oldLight) }"),
            ("Theme/HapticsManager.swift", "public static func cardChange() { Haptics.play(.oldMedium) }"),
            ("Today/TodayView.swift", "Haptics.play(.homeSwitch)"),
            ("Today/TodayView.swift", "Haptics.play(.oldError)"),
            ("Today/TodayView.swift", "Haptics.play(.oldSoft)"),
            ("Today/HomeV5Chrome.swift", "Haptics.play(.oldMedium)"),
            ("Today/V152/RecapV152.swift", "{ Haptics.play(.oldSoft) } }"),
            ("Today/V152/RecapV152.swift", "if page == 6 { Haptics.play(.oldSoft) }"),
            ("Today/V159/ZeroFriendsHomeV159.swift", "Button { Haptics.play(.oldSelection); contacts.dismiss(c.id) }"),
            ("Camera/Views/ExposureCameraView.swift", "Haptics.play(.oldLight)"),
        ]
        let files = Dictionary(Stage03aSource.swiftFiles().map { ($0.0, $0.1.joined(separator: "\n")) }, uniquingKeysWith: { a, _ in a })
        for (path, needle) in expected { #expect(files[path]?.contains(needle) == true, "\(path): \(needle)") }
    }

    @Test("9:00 の ダイヤル:さいごの コマは 9:00 だけ(1時間の カチと 同じ コマで 鳴らさない)")
    func dialLastFramePlaysOnlyNineAM() {
        #expect(OBDialRulesV143.beat(progress: 1, total: 24, lastHour: 23) == .nineAM)
        #expect(OBDialRulesV143.beat(progress: 1, total: 1, lastHour: 0) == .nineAM)
        let h = OBDialRulesV143.hoursPassed(progress: 0.5, total: 24)
        #expect(OBDialRulesV143.beat(progress: 0.5, total: 24, lastHour: 0) == .hour(h))
        #expect(OBDialRulesV143.beat(progress: 0.5, total: 24, lastHour: h) == .quiet)
        setup()
        OBDialRulesV143.play(OBDialRulesV143.beat(progress: 1, total: 24, lastHour: 23), progress: 1)
        #expect(Haptics.playedLog == [.nineAM])
        teardown()
    }
}

// MARK: - F-Z-03 中身の 字は ink2 以上

@MainActor
struct Stage03aInkTests {
    private static let initPattern = #"\b(Text|TextField|SecureField|Label|Image|Circle|Capsule|Rectangle|RoundedRectangle|Ellipse|HStack|VStack|ZStack|LazyVStack|LazyHStack|Group|Button|Toggle|Link|ShareLink|Menu)\b\s*[\(\{]"#
    private static let texty: Set<String> = ["Text", "TextField", "SecureField", "Label"]
    private static let containers: Set<String> = ["HStack", "VStack", "ZStack", "LazyVStack", "LazyHStack", "Group", "Button", "Link", "ShareLink", "Menu", "Toggle"]
    /// 飾りの 字(線 ・ 地の 頭文字 ・ v169 の 見本など)は 行に この 印を 付けて 外す
    static let decorationMark = "飾りの字"

    private struct Init { let name: String; let location: Int }

    private static func inits(_ s: String) -> [Init] {
        let ns = s as NSString
        return Stage03aSource.matches(initPattern, in: s).map { Init(name: ns.substring(with: $0.range(at: 1)), location: $0.range.location) }
    }

    /// 開いた まま の いちばん 内側の `(` の 位置(文字列の 中は 見ない)
    private static func openParen(_ s: String) -> Int? {
        var stack: [Int] = [], inStr = false
        for (i, c) in Array(s).enumerated() {
            if c == "\"" { inStr.toggle() }
            if inStr { continue }
            if c == "(" { stack.append(i) } else if c == ")", !stack.isEmpty { stack.removeLast() }
        }
        return stack.last
    }

    private static func count(_ ch: Character, _ s: String) -> Int { s.reduce(0) { $0 + ($1 == ch ? 1 : 0) } }

    /// modifier を かけた 相手が 字(Text など)か
    static func isTextReceiver(_ codes: [String], _ n: Int, _ before: String) -> Bool {
        if let op = openParen(before) {
            let inner = String(Array(before)[(op + 1)...])
            guard let last = inits(inner).last else { return false }
            if texty.contains(last.name) { return true }
            if containers.contains(last.name) { return (inner as NSString).substring(from: last.location).contains("Text(") }
            return false
        }
        let st = before.trimmingCharacters(in: .whitespaces)
        if let last = inits(before).last, !(st.hasPrefix(".") || st.hasPrefix("}")) {
            if texty.contains(last.name) { return true }
            if containers.contains(last.name) { return (before as NSString).substring(from: last.location).contains("Text(") }
            return false
        }
        if !(st.isEmpty || st.hasPrefix(".") || st.hasPrefix("}")) { return false }
        var bal = count("{", before) - count("}", before)
        var j = n
        var buf = [before]
        while j > 0 && n - j < 60 {
            j -= 1
            let prev = codes[j]
            buf.insert(prev, at: 0)
            bal += count("{", prev) - count("}", prev)
            let ps = prev.trimmingCharacters(in: .whitespaces)
            if bal >= 0, !ps.isEmpty, !ps.hasPrefix("."), !ps.hasPrefix("}") { break }
        }
        guard let head = inits(buf[0]).first else { return false }
        if texty.contains(head.name) { return true }
        if containers.contains(head.name) { return buf.joined(separator: "\n").contains("Text(") }
        return false
    }

    /// foregroundStyle / foregroundColor の 引数(かっこの 中)
    private static func argument(_ ns: NSString, openAt start: Int) -> String {
        var depth = 0, i = start
        while i < ns.length {
            let c = ns.character(at: i)
            if c == 40 { depth += 1 } else if c == 41 { depth -= 1; if depth == 0 { return ns.substring(with: NSRange(location: start + 1, length: i - start - 1)) } }
            i += 1
        }
        return ns.substring(from: start + 1)
    }

    /// ink3(名前 でも 生の 値 66666E でも)か、白 ・ 黒の 不透明度 0.5 未満
    static func isFaint(_ arg: String) -> Bool {
        if arg.contains("LTColor.ink3") || arg.uppercased().contains("66666E") { return true }
        let ns = arg as NSString
        return Stage03aSource.matches(#"(?:\.white|\.black|Color\.white|Color\.black)\.opacity\(\s*(0?\.\d+|0)\s*\)"#, in: arg)
            .contains { (Double(ns.substring(with: $0.range(at: 1))) ?? 1) < 0.5 }
    }

    @Test("中身の 字に ink3 と 白 ・ 黒の 0.5 未満を 使わない(飾りは 印で 外す)")
    func contentTextIsInk2OrAbove() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            let codes = lines.map(Stage03aSource.codePart)
            for (n, code) in codes.enumerated() {
                if Stage03aSource.isCommentLine(lines[n]) || lines[n].contains(Self.decorationMark) { continue }
                let ns = code as NSString
                for m in Stage03aSource.matches(#"\.(foregroundStyle|foregroundColor)\("#, in: code) {
                    let arg = Self.argument(ns, openAt: m.range.location + m.range.length - 1)
                    guard Self.isFaint(arg) else { continue }
                    if Self.isTextReceiver(codes, n, ns.substring(to: m.range.location)) { hits.append("\(path):\(n + 1)") }
                }
            }
        }
        #expect(hits.isEmpty, "うすい 中身の 字: \(hits.prefix(12))")
    }

    @Test("見つける 道具の 目:Text の ink3 ・ 白45% は だめ、線と 絵は よい")
    func detectorSelfCheck() {
        func bad(_ line: String) -> Bool {
            let ns = line as NSString
            return Stage03aSource.matches(#"\.(foregroundStyle|foregroundColor)\("#, in: line).contains { m in
                Self.isFaint(Self.argument(ns, openAt: m.range.location + m.range.length - 1)) && Self.isTextReceiver([line], 0, ns.substring(to: m.range.location))
            }
        }
        #expect(bad(#"Text("a").font(.x).foregroundStyle(LTColor.ink3)"#))
        #expect(bad(#"Text("a").font(.x).foregroundStyle(Color(hex6: 0x66666E))"#))
        #expect(bad(#"TextField("", text: $t, prompt: Text("p").foregroundColor(.white.opacity(0.45)))"#))
        #expect(bad(#"HStack { Image(systemName: "x"); Text("a") }.foregroundStyle(.white.opacity(0.4))"#))
        #expect(!bad(#"Image(systemName: "chevron.right").foregroundStyle(LTColor.ink3)"#))
        #expect(!bad(#"Text("a").foregroundStyle(LTColor.ink2)"#))
        #expect(!bad(#"Text("a").foregroundStyle(.white.opacity(0.5))"#))
        #expect(!bad(#".background(shape.strokeBorder(style: s).foregroundStyle(.white.opacity(0.3)))"#))
    }

    /// 中身の 字の 色(ink2 ・ 写真の 上の ink2 ・ 紙の 字 ・ 白 85% ・ 初回設定の sub = ink2)
    static let floorInk = #"LTColor\.(?:ink2|ink2OnPhoto|paperInk2|paperLabel)\b|\.white\.opacity\(\s*0?\.85\s*\)|\bOB\.sub\b"#
    /// 字の 大きさ(pt)の 書きかた
    static let fontSize = #"(?:Typo\.ui\(\s*\d+\s*,\s*|Typo\.(?:label|title|mincho|em)\(\s*|LTFont\.(?:ui|display|stamp|hand)\(\s*|Darkroom\.(?:mono|title|dayLabel|time|weekday|italic)\(\s*|LGFont\.mincho\(\s*|WFont\.mono\(\s*|WFont\.inter\(\s*\d+\s*,\s*|\.system\(size:\s*)(\d+(?:\.\d+)?)"#

    /// 中身の 字の 色で 12pt 未満の 字(1行 ごと)。飾りの 字は 印で 外す
    static func smallContentText(_ codes: [String], _ lines: [String], floor: Double = 12) -> [Int] {
        var hits: [Int] = []
        for (n, code) in codes.enumerated() {
            if Stage03aSource.isCommentLine(lines[n]) || lines[n].contains(Self.decorationMark) { continue }
            let ns = code as NSString
            for m in Stage03aSource.matches(#"\.(foregroundStyle|foregroundColor)\("#, in: code) {
                let open = m.range.location + m.range.length - 1
                let arg = Self.argument(ns, openAt: open)
                guard !Stage03aSource.matches(Self.floorInk, in: arg).isEmpty,
                      Self.isTextReceiver(codes, n, ns.substring(to: m.range.location)) else { continue }
                // おなじ 文:鎖の 頭の 行から この 行の 色の あと(つぎの ; まで)
                var head = n
                while head > 0, n - head < 6, codes[head].trimmingCharacters(in: .whitespaces).hasPrefix(".") { head -= 1 }
                var tail = ns.substring(from: open)
                if let semi = tail.firstIndex(of: ";") { tail = String(tail[..<semi]) }
                let before = ns.substring(to: open)
                let stmtStart = before.lastIndex(of: ";").map { String(before[before.index(after: $0)...]) } ?? before
                let stmt = (codes[head..<n] + [stmtStart + tail]).joined(separator: "\n")
                let sns = stmt as NSString
                let small = Stage03aSource.matches(Self.fontSize, in: stmt).contains { f in
                    // Image の 大きさは 数えない(字だけ)
                    if Self.inits(sns.substring(to: f.range.location)).last?.name == "Image" { return false }
                    return (Double(sns.substring(with: f.range(at: 1))) ?? 99) < floor
                }
                if small { hits.append(n + 1); break }
            }
        }
        return hits
    }

    /// のこり(ふやさない ・ 直したら へらす):見えない 古い 画面(段階22)・この 段で 色を 変えて いない 前からの 字
    /// (Home の フィルム ・ Trip の 一覧 ・ プロフィールの 曜日 など。F-Z-03 の つづき)。
    /// ウィジェットと ライブ アクティビティ(LaterWidget/)は 段階17(F-F-07)で 11pt 以上(仕様 2.6)に した ので、のこり 0
    static let smallTextBaseline: [String: Int] = [
        "Camera/Views/ExposureCameraView.swift": 1, "Group/Views/NewGroupFlowView.swift": 2, "Onboarding/V64/OnboardingV134Steps.swift": 1,
        "Profile/Views/ProfileEditScreen.swift": 1, "Today/FriendScreenV48.swift": 2, "Today/HomeDarkroom.swift": 1,
        "Today/V134/EmptyFriendsV134.swift": 1, "Today/V134/HomeV134View.swift": 4, "Today/V134/ProfileV143.swift": 3,
        "Today/V134/TripStubV144.swift": 2, "Today/V145/DevelopingView.swift": 1, "Today/V147/PinStageV147.swift": 1,
        "Today/V147/TripInsideV147.swift": 2, "Today/V149/ProfileHeadV149.swift": 1, "Today/V152/TeaserV152.swift": 2,
        "Today/V152/ZeroFriendsHomeV156.swift": 6, "Today/V159/PileStageV159.swift": 1, "Today/V161/ProfileCoverV161.swift": 1,
        "Today/V64/HomeV64Lower.swift": 1, "Today/V64/MEV86View.swift": 5, "Today/V64/ProfileEditV88View.swift": 1,
        "Today/V64/SettingsV87Sheet.swift": 1, "Today/V64/TripHubView.swift": 3, "Today/V64/YesterdayV64View.swift": 1,
        "Today/YesterdayViewer.swift": 1,
    ]

    @Test("中身の 字(ink2 など)は 12pt 以上(飾りは 印で 外す ・ のこりは 数まで)")
    func contentTextIsAtLeast12pt() {
        guard Stage03aSource.available else { return }
        var over: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            // 仕様 2.6:ウィジェット(LaterWidget/)は 11pt 以上 ・ ほかは 12pt 以上
            let hits = Self.smallContentText(lines.map(Stage03aSource.codePart), lines, floor: path.hasPrefix("LaterWidget/") ? 11 : 12)
            if hits.count > (Self.smallTextBaseline[path] ?? 0) { over.append("\"\(path)\": \(hits.count) \(hits)") }
        }
        #expect(over.isEmpty, "12pt 未満の 中身の 字: \(over)")
    }

    @Test("12pt の 目:中身の 色の 小さい 字は だめ、Image ・ 大きい 字 ・ 飾りは よい")
    func smallTextDetectorSelfCheck() {
        func bad(_ s: String) -> Bool { let l = s.components(separatedBy: "\n"); return !Self.smallContentText(l, l).isEmpty }
        #expect(bad(#"Text("a").font(Typo.label(10)).foregroundStyle(LTColor.ink2)"#))
        #expect(bad(#"Text("a").font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white.opacity(0.85))"#))
        #expect(bad("Text(\"a\")\n    .font(Darkroom.mono(8))\n    .foregroundStyle(LTColor.paperInk2)"))
        #expect(bad(#"HStack { Text("0") }.font(LTFont.stamp(10)).foregroundStyle(LTColor.ink2)"#))
        #expect(!bad(#"Text("a").font(Typo.label(12)).foregroundStyle(LTColor.ink2)"#))
        #expect(!bad(#"Text("a").font(Typo.label(10)).foregroundStyle(HV.lime)"#))
        #expect(!bad(##"HStack { Text("#").foregroundStyle(LTColor.ink2); Image(systemName: "x").font(.system(size: 11)).foregroundStyle(LTColor.ink3) }"##))
        #expect(!bad(#"Image(systemName: "x").font(.system(size: 10)).foregroundStyle(LTColor.ink2)"#))
        #expect(!bad(#"Text("HOLD").font(Typo.label(10)).foregroundStyle(OB.sub)   // 飾りの字"#))
    }

    private static func rgb(_ c: Color) -> (Double, Double, Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
    }
    private static func luminance(_ c: Color) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let (r, g, b) = rgb(c)
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
    static func contrast(_ a: Color, _ b: Color) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test("ink2 は 黒と 面の 上で 4.5:1 以上、ink3 は 届かない(だから 飾りだけ)")
    func inkContrast() {
        for bg in [LTColor.bg, LTColor.surface1, LTColor.surface2, LTColor.surface3] { #expect(Self.contrast(LTColor.ink2, bg) >= 4.5) }
        #expect(Self.contrast(LTColor.ink3, LTColor.bg) < 4.5)
        #expect(Self.contrast(LTColor.paperLabel, LTColor.paper) >= 4.5)
        #expect(Self.contrast(LTColor.paperInk2, LTColor.paper) >= 4.5)
    }

    @Test("規約と プライバシーは 13pt ・ 別々の 44pt の ボタン(マイナスの padding なし)")
    func legalLinksAreSeparateButtons() throws {
        guard Stage03aSource.available else { return }
        let text = try String(contentsOf: Stage03aSource.root.appendingPathComponent("Onboarding/V64/OnboardingV64View.swift"), encoding: .utf8)
        #expect(!text.contains("padding(.vertical, -10)"))
        #expect(text.contains("Button { legalLink = .terms }"))
        #expect(text.contains("Button { legalLink = .privacy }"))
        #expect(text.contains("Text(\"利用規約\").underline().fixedSize().frame(minWidth: 44, minHeight: 44)"))
        #expect(text.contains("Text(\"プライバシー\").underline().fixedSize().frame(minWidth: 44, minHeight: 44)"))
        #expect(text.contains(".font(Typo.ui(500, 13)).foregroundStyle(LTColor.ink2).buttonStyle(.plain)"))
        // ふえた 20pt は 下の 余白(28 → 8)で もどす。画面の 高さで 分けない(F-Z-10:UIScreen.main を 使わない)
        #expect(!text.contains("UIScreen.main.bounds.height < 700"))
        #expect(text.contains("Text(\" に 同意(13歳以上)\").fixedSize()"))
        #expect(!text.contains("Text(\"に 同意(13歳以上)\")"))
    }
}

// MARK: - F-Z-07 色の 正は LTColor

@MainActor
struct Stage03aColorTests {
    /// 生の 色の 書きかた(hex ・ red: ・ white: ・ hue: ・ sRGB ・ ウィジェットの WColor.hex)
    static let rawColor = #"\b(?:UI)?Color\((?:hex6?:|red:|white:|hue:|\.sRGB,)|PaletteHex\(rgb:|#colorLiteral\(|\bWColor\.hex\("#

    private static func hex(_ c: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    @Test("生の 色は LTColor(LTTheme.swift)の ほかで ふやさない(のこりは RawColorBaseline.txt の 数まで)")
    func rawColorsOnlyShrink() throws {
        guard Stage03aSource.available else { return }
        let baselineText = try String(contentsOf: Stage03aSource.root.appendingPathComponent("LaterTests/RawColorBaseline.txt"), encoding: .utf8)
        var baseline: [String: Int] = [:]
        for line in baselineText.components(separatedBy: "\n") where !line.hasPrefix("#") && !line.isEmpty {
            let parts = line.components(separatedBy: "\t")
            if parts.count == 2, let n = Int(parts[1]) { baseline[parts[0]] = n }
        }
        let files = Stage03aSource.swiftFiles()
        #expect(files.count > 100, "ソースが 読めて いない(\(files.count) ファイル)")
        var over: [String] = []
        for (path, lines) in files where path != "DesignSystem/LTTheme.swift" {
            var n = 0
            for line in lines where !Stage03aSource.isCommentLine(line) { n += Stage03aSource.matches(Self.rawColor, in: Stage03aSource.codePart(line)).count }
            if n > (baseline[path] ?? 0) { over.append("\(path): \(n) > \(baseline[path] ?? 0)") }
        }
        #expect(over.isEmpty, "生の 色が ふえた(LTColor の 名前を 使う): \(over.prefix(10))")
    }

    /// 禁止の 緑(#24A03C など)と その 名前が まだ のこる ファイル。ここ 以外で 使ったら 落ちる(へらす だけ)。
    /// 見える 所は ライムに した。のこりは 見えない 古い 画面(段階22 で 片づけ)・初回設定の OB.accent / OB.stamp(F-A-03)・
    /// Home の トースト(F-G-08 ・ 3a の b)・色の 置き場の 定義(LaterColor ・ Darkroom)
    static let greenLegacyFiles: Set<String> = [
        "Group/Views/NewGroupFlowView.swift", "Onboarding/V64/OnboardingV64Intro.swift", "Onboarding/V64/OnboardingV64Parts.swift",
        "Onboarding/V64/OnboardingV64View.swift", "Theme/LaterColor.swift", "Today/FriendScreenV48.swift", "Today/FriendsClockCard.swift",
        "Today/HomeDarkroom.swift", "Today/HomeDevelopViewer.swift",
        "Today/HomeLightsPanel.swift", "Today/HomeMoon.swift", "Today/HomeV22.swift", "Today/HomeV5Group.swift", "Today/LaterHeader.swift",
        "Today/OnThisDaySection.swift", "Today/TodayView.swift", "Today/UnlockPostView.swift",
        "Today/V64/FriendsV68View.swift", "Today/V64/HomeV68Lens.swift", "Today/V64/MEV86View.swift", "Today/V64/TripNewV83View.swift",
    ]

    static let bannedGreens = ["24A03C", "3BD35A", "239E3C", "7EE08F", "24A73E", "28A842", "9ED6A5"]

    /// Color(red:green:blue:) ・ Color(hue:saturation:brightness:) を 16進に なおす(36 / 255 ・ 0x24 / 255 ・ 0.141 の どれでも)
    static func literalHexes(_ s: String) -> [String] {
        let num = #"(0x[0-9A-Fa-f]+|\d+(?:\.\d+)?)\s*(?:/\s*(\d+(?:\.\d+)?))?"#
        let rgb = #"(?:UI)?Color\((?:\.sRGB,\s*)?red:\s*"# + num + #",\s*green:\s*"# + num + #",\s*blue:\s*"# + num
        let hue = #"(?:UI)?Color\(hue:\s*"# + num + #",\s*saturation:\s*"# + num + #",\s*brightness:\s*"# + num
        let ns = s as NSString
        func value(_ m: NSTextCheckingResult, _ i: Int) -> Double {
            let n = ns.substring(with: m.range(at: i))
            let v = n.lowercased().hasPrefix("0x") ? Double(Int(n.dropFirst(2), radix: 16) ?? 0) : (Double(n) ?? 0)
            let d = m.range(at: i + 1)
            return d.location == NSNotFound ? v : v / (Double(ns.substring(with: d)) ?? 1)
        }
        func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
            String(format: "%02X%02X%02X", Int((min(1, max(0, r)) * 255).rounded()), Int((min(1, max(0, g)) * 255).rounded()), Int((min(1, max(0, b)) * 255).rounded()))
        }
        var out = Stage03aSource.matches(rgb, in: s).map { hex(value($0, 1), value($0, 3), value($0, 5)) }
        for m in Stage03aSource.matches(hue, in: s) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(hue: value(m, 1), saturation: value(m, 3), brightness: value(m, 5), alpha: 1).getRed(&r, green: &g, blue: &b, alpha: &a)
            out.append(hex(Double(r), Double(g), Double(b)))
        }
        return out
    }

    /// 禁止の 緑に 近い(各色 ±2 まで ・ 小数の 書きかたの 丸めを ゆるす)
    static func isBannedGreen(_ hex: String) -> Bool {
        func parts(_ h: String) -> [Int] { stride(from: 0, to: 6, by: 2).map { Int(h.dropFirst($0).prefix(2), radix: 16) ?? -99 } }
        let c = parts(hex)
        return Self.bannedGreens.contains { zip(parts($0), c).allSatisfy { abs($0 - $1) <= 2 } }
    }

    @Test("禁止の 緑は 新しい 所で 使わない(hex ・ 名前 ・ red: ・ hue: の どの 書きかたでも ・ LTColor にも ない)")
    func bannedGreensDoNotSpread() {
        guard Stage03aSource.available else { return }
        let green = ##"(?i)(?:0x|"#?)(24A03C|3BD35A|239E3C|7EE08F|24A73E|28A842|9ED6A5)\b|\b(?:LaterColor\.(?:film|filmLight|filmPale|liveGreen)|OB\.(?:accent|stamp)|Darkroom\.(?:orange|paleGreen)|HV\.green|LGColor\.film)\b"##
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where !Self.greenLegacyFiles.contains(path) {
            for (n, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                if !Stage03aSource.matches(green, in: code).isEmpty || Self.literalHexes(code).contains(where: Self.isBannedGreen) { hits.append("\(path):\(n + 1)") }
            }
        }
        #expect(hits.isEmpty, "禁止の 緑: \(hits.prefix(10))")
    }

    @Test("緑の 目:Color(red:) と Color(hue:) の 書きかたも 見つける")
    func greenDetectorSelfCheck() {
        #expect(Self.literalHexes("Color(red: 36 / 255, green: 160 / 255, blue: 60 / 255)") == ["24A03C"])
        #expect(Self.literalHexes("Color(red: 0x24 / 255, green: 0xA0 / 255, blue: 0x3C / 255)") == ["24A03C"])
        #expect(Self.literalHexes("Color(red: 0.137, green: 0.62, blue: 0.235)").contains(where: Self.isBannedGreen))
        #expect(Self.literalHexes("Color(hue: 0.3656, saturation: 0.775, brightness: 0.6275)").contains(where: Self.isBannedGreen))
        #expect(!Self.literalHexes("Color(red: 1, green: 60 / 255, blue: 120 / 255)").contains(where: Self.isBannedGreen))
        #expect(!Self.isBannedGreen("C8F25A"))
    }

    @Test("ほかの 色の 置き場は LTColor の 別名")
    func palettesAliasLTColor() {
        #expect(Self.hex(PopColor.pink) == Self.hex(LTColor.tagPink))
        #expect(Self.hex(PopColor.sky) == Self.hex(LTColor.tagSky))
        #expect(Self.hex(PopColor.sun) == Self.hex(LTColor.tagYellow))
        #expect(Self.hex(PopColor.paper) == Self.hex(LTColor.paper))
        #expect(Self.hex(HV.gray) == Self.hex(LTColor.ink2))
        #expect(Self.hex(HV.ink) == Self.hex(LTColor.paperInk))
        #expect(Self.hex(OB.sub) == Self.hex(LTColor.ink2))
        #expect(Self.hex(LaterColor.stamp) == Self.hex(LTColor.stamp))
        #expect(Self.hex(LaterColor.Night.sub) == Self.hex(LTColor.ink2))
        #expect(Self.hex(LGColor.lime) == Self.hex(LTColor.lime))
    }

    @Test("v169 と v164 の 値は 変えない(名前だけ LTColor)")
    func lockedValuesUnchanged() {
        #expect(Self.hex(LTColor.stamp) == "FF9A3C")
        #expect(Self.hex(LTColor.lime) == "C8F25A")
        #expect(Self.hex(LTColor.limeInk) == "0B0D06")
        #expect(Self.hex(LTColor.chekiInkV169) == "1E1E1A")
        #expect([LTColor.ctaTopV169, LTColor.ctaMidV169, LTColor.ctaBottomV169].map(Self.hex) == ["E6FF9C", "CDF563", "B9E546"])
        #expect(Self.hex(LTColor.cardLimeInkV164) == "1B2400")
        #expect(Self.hex(LTColor.cardBlackV164) == "0B0B0A")
    }
}
