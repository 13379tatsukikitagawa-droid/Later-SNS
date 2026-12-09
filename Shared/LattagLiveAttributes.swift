import Foundation
#if canImport(ActivityKit)
import ActivityKit
import AppIntents

// P40(v97):ライブ アクティビティ = フィルム(夜)→ ラストコール → 朝の 部。PROMPT_v97.md。
// 秒は `Text(timerInterval:)` が 自動で 動かす(アプリから 毎秒 送らない)。画像は ActivityKit の 中身(4KB)に 入れず、
// App Group の ぼかし 画像の ファイル名 だけ 入れる。Friendの 本物の 写真は 出さない。

struct LattagLiveAttributes: ActivityAttributes {
    enum Phase: String, Codable, Hashable { case film, lastCall, done, opening, opened
        /// v134:1枚目を 撮った 瞬間から、あした 9:00 まで(あかりが つくまで)
        case waiting }

    struct ContentState: Codable, Hashable {
        var phase: Phase
        /// 今日 撮った こま(0...3)
        var shotsTaken: Int
        /// 24:00(夜)か 9:00(朝)
        var endsAt: Date
        /// 撮った こまの ぼかし(App Group の w/<name>)
        var frameThumbs: [String]
        /// 朝の 部:きのう 撮った Friendが いるか(F-F-05:0 = いない ・ 1 = いる。人数は 入れない ・ `LattagLiveCopy.friendFlag`)
        var friendCount: Int
        /// 現像の 進み(%)。F-F-08 で 画面には 出さない(古い 中身の 読みこみの ため のこす)
        var devPercent: Int
        /// v134:最初に 撮った 時刻(`.waiting` の 進みの はじまり ・「撮った 22:14」)
        var shotAt: Date? = nil
    }

    /// "2026-11-18"
    var dayKey: String
}

/// 「撮る」ボタン(島 ・ ラストコール)。アプリを ひらいて 撮影へ
struct OpenCameraIntent: AppIntent {
    static var title: LocalizedStringResource = "撮る"
    static var description = IntentDescription("Lattagをひらいて撮影へ")
    static var openAppWhenRun: Bool = true

    static let flagKey = "live.openCamera"

    func perform() async throws -> some IntentResult {
        UserDefaults(suiteName: LattagShared.appGroup)?.set(Date().timeIntervalSince1970, forKey: Self.flagKey)
        return .result()
    }
}

/// F-F-03:9:00 を すぎた 時の 形(ロック画面 ・ Dynamic Island ・ 朝の 部で 同じ)。
/// 待つ形(.waiting)と 朝の 部(.opening)は 9:00(endsAt = staleDate)で stale に なる。stale の 時に「0:00」「9:00まで」を 出さない
enum LattagLiveCopy {
    static let openedTitle = String(localized: "9:00になりました")
    static let openedSub = String(localized: "1枚撮るとひらく")

    /// F-F-05:ライブ アクティビティに 入れるのは 友だちが いるか だけ(人数は 端末の 外へも 出さない)
    static func friendFlag(_ people: Int) -> Int { people > 0 ? 1 : 0 }

    /// F-F-08:のこりの 枚数(単位は 枚)
    static func remainingText(shotsTaken: Int) -> String { String(localized: "のこり\(max(0, 3 - shotsTaken))枚") }

    /// F-F-07:1つの 形を 1つの 読み上げに(数は 枚数 だけ ・ 人の 数は 読まない)
    static func speech(_ s: LattagLiveAttributes.ContentState, stale: Bool) -> String {
        let left = max(0, 3 - s.shotsTaken)
        switch s.phase {
        case .lastCall: return String(localized: "Lattag。ラストコール。24:00まで。のこり\(left)枚")
        case .waiting, .opening, .opened:
            if showsOpened(phase: s.phase, isStale: stale) { return "Lattag。\(openedTitle)。\(openedSub)" }
            if s.phase == .opened { return String(localized: "Lattag。きのうの写真がひらいた") }
            if s.phase == .opening { return "Lattag。" + LTCopy.s54LiveYesterdayA11y + (s.friendCount > 0 ? String(localized: "。友だちのきのうも") : "") }
            guard let at = s.shotAt else { return String(localized: "Lattag。9:00まで") }
            return String(localized: "Lattag。9:00まで。") + LTCopy.s54ShotAt(time: LTCopy.clock(at))
        default: return String(localized: "Lattag。今日のフィルム。24:00まで。のこり\(left)枚")
        }
    }

    /// 段階59 レビュー:札の 字は 形ごとに 1つ(ロック画面 ・ 島で 同じ)。撮り終わり(.done)と 待つ形は 札を 出さない
    /// (前は 島の 右上が .opening / .done でも「撮影中」に なって いた)
    static func badge(_ phase: LattagLiveAttributes.Phase) -> String? {
        switch phase {
        case .film: return LTCopy.s59LiveBadgeFilm
        case .lastCall: return LTCopy.s59LiveBadgeLastCall
        case .opening: return LTCopy.s59LiveBadgeOpening
        case .opened: return LTCopy.s59LiveBadgeOpen
        case .done, .waiting: return nil
        }
    }

    /// 9:00 を すぎた 形を 出すか。`isStale` は ctx.isStale(または 描いた 時刻が endsAt を すぎた)
    static func showsOpened(phase: LattagLiveAttributes.Phase, isStale: Bool) -> Bool {
        isStale && (phase == .waiting || phase == .opening)
    }

    /// stale か(staleDate が ない 時も、描いた 時刻が endsAt を すぎて いれば stale と みる)
    static func isStale(contextStale: Bool, endsAt: Date, now: Date) -> Bool { contextStale || now >= endsAt }

    /// 押した 時の 行き先。9:00 を すぎたら カメラ(1枚 撮ると ひらく)・待つ 間 / ひらいた 後は きのう ・ それ以外は 撮る
    static func link(phase: LattagLiveAttributes.Phase, isStale: Bool) -> URL {
        if showsOpened(phase: phase, isStale: isStale) { return LattagShared.Link.shoot }
        return phase == .opened || phase == .waiting ? LattagShared.Link.yesterday() : LattagShared.Link.shoot
    }
}

enum LattagLiveClock {
    /// 夜の 始まり(23:00)・ ラストコール(23:50)・ 消灯(24:00)・ 朝の 部(8:30)・ ひらく(9:00)
    static func nightStart(_ now: Date, calendar: Calendar = .current) -> Date { at(23, 0, now, calendar) }
    static func lastCall(_ now: Date, calendar: Calendar = .current) -> Date { at(23, 50, now, calendar) }
    static func lightsOut(_ now: Date, calendar: Calendar = .current) -> Date { at(24, 0, now, calendar) }
    static func morningStart(_ now: Date, calendar: Calendar = .current) -> Date { at(8, 30, now, calendar) }
    static func opens(_ now: Date, calendar: Calendar = .current) -> Date { at(9, 0, now, calendar) }

    private static func at(_ h: Int, _ m: Int, _ now: Date, _ c: Calendar) -> Date {
        c.date(byAdding: .minute, value: h * 60 + m, to: c.startOfDay(for: now)) ?? now
    }

    /// v134:1枚でも 撮ったら あした 9:00 まで 待つ(ライブ アクティビティ)
    static func isWaiting(shots: Int, now: Date, opensAt: Date) -> Bool { shots >= 1 && now < opensAt }

    /// 今 出す べき 形(出さない 時間帯は nil)
    static func phase(now: Date, shots: Int, shotYesterday: Bool, night: Bool, morning: Bool, calendar: Calendar = .current) -> LattagLiveAttributes.Phase? {
        if night, shots < 3 {
            if now >= lastCall(now, calendar: calendar), now < lightsOut(now, calendar: calendar) { return .lastCall }
            if now >= nightStart(now, calendar: calendar), now < lastCall(now, calendar: calendar) { return .film }
        }
        if morning, shotYesterday {
            if now >= morningStart(now, calendar: calendar), now < opens(now, calendar: calendar) { return .opening }
        }
        return nil
    }
}
#endif
