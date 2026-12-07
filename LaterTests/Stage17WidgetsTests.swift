import Foundation
import Testing
@testable import Later_再度

// 段階17:ウィジェットと ライブ アクティビティ(F-F-05 人数を 出さない ・ F-F-07 字と 読み上げ ・ F-F-08 作り物の 用語)

private enum Stage17Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
    /// コメントを のぞいた 行
    static func code(_ path: String) -> [String] {
        (text(path) ?? "").components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
    }
    static let widgetFiles = ["LaterWidget/LattagWidgetsSmall.swift", "LaterWidget/LattagWidgetsMid.swift", "LaterWidget/LattagWidgetsLock.swift",
                              "LaterWidget/LattagLiveViews.swift", "LaterWidget/LattagWidgetParts.swift"]
}

struct Stage17WidgetCopyTests {
    static let calendar = Calendar.current
    static let base = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_790_000_000))
    static func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date {
        calendar.date(byAdding: .minute, value: day * 1440 + h * 60 + m, to: base)!
    }

    func model(shots: Int, yesterdayCount: Int, friendsShot: Int = 4, day: Int = 0, h: Int = 12) -> WidgetModel {
        var s = WidgetSnapshot.empty
        s.dayKey = LaterDay.key(for: Self.at(0, 12))
        s.shots = shots
        s.shotTimes = shots > 0 ? [Self.at(0, 10)] : []
        s.friends = (0..<5).map { i in FriendRing(uid: "u\(i)", name: "n\(i)", initial: "n", colorHex: "EE5E9C", shotsToday: i < friendsShot ? 1 : 0, avatar: nil) }
        s.yesterday = yesterdayCount > 0 ? DaySummary(dayKey: "prev", people: 4, count: yesterdayCount, tag: nil, names: ["n0"]) : nil
        return WidgetModel.make(s, now: Self.at(day, h))
    }

    @Test("「1枚撮るとひらく」は 撮って いなくて ひらく 写真が ある 時 だけ")
    func openLineOnlyWhenSomethingOpens() {
        #expect(WidgetCopy.openLine(model(shots: 0, yesterdayCount: 3)) == .shootToOpen)
        #expect(WidgetCopy.openLine(model(shots: 0, yesterdayCount: 0)) == .shootToday)
        #expect(WidgetCopy.openLine(model(shots: 1, yesterdayCount: 0)) == .tomorrow)
        #expect(WidgetCopy.openLine(model(shots: 0, yesterdayCount: 3, h: 3)) == .beforeNine)
        #expect(WidgetCopy.text(.shootToOpen) == "1枚撮るとひらく")
        #expect(WidgetCopy.text(.shootToday) != WidgetCopy.text(.shootToOpen))
    }

    @Test("読み上げは 1つ ・「Lattag。」で 始まる ・ 人の 数を 読まない")
    func speechHasNoPeopleCount() {
        let m = model(shots: 0, yesterdayCount: 3, friendsShot: 4)
        let all = [WidgetCopy.lensSpeech(m), WidgetCopy.until9Speech(m), WidgetCopy.friendLockedSpeech(m),
                   WidgetCopy.friendOpenSpeech(name: "れな", time: "21:12")]
        for s in all {
            #expect(s.hasPrefix("Lattag。"))
            #expect(!s.contains("人が") && !s.contains("4人") && !s.contains("こま"), "\(s)")
        }
        #expect(WidgetCopy.friendLockedSpeech(m).contains("友だち"))
        #expect(!WidgetCopy.friendLockedSpeech(m).contains("4"))
        #expect(WidgetCopy.until9Speech(model(shots: 0, yesterdayCount: 3, h: 2)) == "Lattag。きのうの写真は、9:00から撮るとひらく。あと7時間")
    }

    @Test("0:00〜9:00 は「あしたの9:00」と 言わない(ひらくのは けさの 9:00)")
    func beforeNineIsNotTomorrow() {
        // 0:00〜8:59 は 前の 日の つづき(LaterDay)なので 3枚 撮った まま
        let night = model(shots: 3, yesterdayCount: 3, day: 1, h: 3)
        #expect(night.beforeNine && night.isDone)
        #expect(WidgetCopy.lensSpeech(night) == "Lattag。今日は、ここまで。9:00から、撮るとひらく")
        #expect(WidgetCopy.lensSpeech(model(shots: 3, yesterdayCount: 3, h: 22)).hasSuffix(LTCopy.filmSubShot))
    }

    @Test("読み上げの 残り時間は 切り上げ(1時間ごとの 予約で うそに ならない)")
    func remainingRoundsUp() {
        #expect(WidgetCopy.remaining(7 * 3600) == "あと7時間")
        #expect(WidgetCopy.remaining(6 * 3600 + 60) == "あと7時間")
        #expect(WidgetCopy.remaining(30 * 60) == "あと30分")
        #expect(WidgetCopy.remaining(0) == "あと1分")
    }

    @Test("9:00 まで の ウィジェットは 1時間ごとに 予約(読み上げの 時間を 新しく)")
    func until9IsHourly() {
        let src = Stage17Source.code("LaterWidget/LattagWidgetsSmall.swift").joined(separator: "\n")
        guard !src.isEmpty else { return }
        #expect(src.contains("kind: LattagShared.Kind.until9, provider: LattagProvider(hourly: true)"))
    }
}

struct Stage17LiveCopyTests {
    private func state(_ phase: LattagLiveAttributes.Phase, shots: Int = 2, friends: Int = 1, endsIn: TimeInterval = 600) -> LattagLiveAttributes.ContentState {
        .init(phase: phase, shotsTaken: shots, endsAt: Date().addingTimeInterval(endsIn), frameThumbs: [], friendCount: friends, devPercent: 50,
              shotAt: phase == .waiting ? Date().addingTimeInterval(-3600) : nil)
    }

    @Test("ライブ アクティビティに 入れるのは 友だちが いるか だけ(人数は 入れない)")
    func friendFlagHidesCount() {
        #expect(LattagLiveCopy.friendFlag(0) == 0)
        #expect(LattagLiveCopy.friendFlag(1) == 1)
        #expect(LattagLiveCopy.friendFlag(7) == 1)
    }

    @Test("単位は 枚 ・ 用語(EXP ・ 現像 ・ DEV)と 人数は 読まない")
    func liveSpeech() {
        #expect(LattagLiveCopy.remainingText(shotsTaken: 1) == "のこり2枚")
        #expect(LattagLiveCopy.remainingText(shotsTaken: 5) == "のこり0枚")
        for p in [LattagLiveAttributes.Phase.film, .lastCall, .opening, .opened, .waiting] {
            let s = LattagLiveCopy.speech(state(p, friends: 1), stale: false)
            #expect(s.hasPrefix("Lattag。"))
            for w in ["こま", "人", "EXP", "現像", "DEV", "%"] { #expect(!s.contains(w), "\(p): \(s)") }
        }
        #expect(LattagLiveCopy.speech(state(.waiting, endsIn: -60), stale: true) == "Lattag。9:00になりました。1枚撮るとひらく")
        #expect(LattagLiveCopy.speech(state(.lastCall, shots: 1), stale: false).contains("のこり2枚"))
    }
}

struct Stage17SourceTests {
    @Test("ウィジェットと ライブ アクティビティに 人数の 文 ・ 決めうちの 時刻 ・ 作り物の 用語 ・「こま」が ない")
    func noPeopleCountsOrJargon() {
        for path in Stage17Source.widgetFiles {
            let lines = Stage17Source.code(path)
            guard !lines.isEmpty else { continue }
            for (i, line) in lines.enumerated() {
                for bad in ["人 撮った", "人が まってる", "人が 撮りました", "人の きのう", ".people)人", "friendsShot)人", "friendCount)人",
                            "\"23:51\"", "ISO 400", "/ \\(total)", "yesterday?.count ?? 0)", "m.friends.map(\\.name)", "shot.prefix(", "あした の 朝", " EXP", "\"DEV\"", "現像 \\(", "devPercent)", "こま\"", "\"NEXT\"", "9:00 OPEN", "LIGHTS OUT", "SHOTS"] {
                    #expect(!line.contains(bad), "\(path):\(i + 1) に「\(bad)」")
                }
            }
        }
    }

    @Test("のこる 3つ(レンズ ・ 9:00 まで ・ Friendの 1枚)と ライブ アクティビティは 1つの 読み上げ")
    func oneSpeechLabel() {
        let small = Stage17Source.code("LaterWidget/LattagWidgetsSmall.swift").joined(separator: "\n")
        let live = Stage17Source.code("LaterWidget/LattagLiveViews.swift").joined(separator: "\n")
        guard !small.isEmpty, !live.isEmpty else { return }
        for label in ["WidgetCopy.lensSpeech(", "WidgetCopy.until9Speech(", "WidgetCopy.friendLockedSpeech(", "WidgetCopy.friendOpenSpeech("] {
            #expect(small.contains(".accessibilityLabel(\(label)"), "\(label)")
        }
        #expect(small.components(separatedBy: ".accessibilityElement(children: .ignore)").count - 1 >= 4)
        #expect(live.components(separatedBy: ".accessibilityLabel(LattagLiveCopy.speech(").count - 1 >= 4)
    }

    @Test("島の 小さな 時計は 黒い 字に しない(島は いつも 黒 ・ ラストコールは ライム)")
    func compactTrailingNeverBlack() {
        let live = Stage17Source.code("LaterWidget/LattagLiveViews.swift").joined(separator: "\n")
        guard let start = live.range(of: "} compactTrailing: {"), let end = live.range(of: "} minimal: {") else { return }
        let block = String(live[start.upperBound..<end.lowerBound])
        #expect(!block.contains(".black"), "compactTrailing: \(block)")
        #expect(block.contains("WColor.lime"))
    }

    @Test("フィルムの 残り時間に スタンプの オレンジを 使わない")
    func filmTimerIsWhite() {
        let live = Stage17Source.code("LaterWidget/LattagLiveViews.swift").joined(separator: "\n")
        guard !live.isEmpty else { return }
        #expect(!live.contains("FF7A2F") && !live.contains("wStamp"))
    }
}
