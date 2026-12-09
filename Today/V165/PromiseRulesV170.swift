import Foundation
import UIKit

// 段階4:約束を 守る(友だち前・人の 数・裏口)。画面に 依存しない きまりだけ。テストは LaterTests/PromiseRulesV170Tests.swift

/// F-D-03(決まり5):共有シートの 行き先で リンクを 分ける。
/// 答えまで(決めてほしいこと 6):メッセージ・LINE・AirDrop・コピーは すぐ友だち(direct)。ほかの 行き先(X・Threads・Instagram など)は 申請の リンク(story)
enum ShareTargetRulesV170 {
    /// LINE の 共有の 行き先(拡張の ID)
    static let lineActivity = UIActivity.ActivityType("jp.naver.line.Share")
    static let directTargets: Set<UIActivity.ActivityType> = [.message, .airDrop, .copyToPasteboard, lineActivity]
    /// 行き先が わからない(nil)時も 申請の リンク(安全な 方)
    static func isDirect(_ type: UIActivity.ActivityType?) -> Bool {
        guard let type else { return false }
        return directTargets.contains(type)
    }
}

/// F-E-02・F-E-05:自分の 写真が「ひらいて いるか」は Home と 同じ OwnReveal で 決める(時計だけで 決めない)
enum ProfileRevealRulesV170 {
    /// まだ ひらかない 物を 押した 時の 1行(F-E-05・F-Z-15)。撮れる 時間で、撮ると ひらく 物
    static let lockedNote = String(localized: "1枚撮るとひらく")
    /// 今日の 分(つぎの 9:00 まで 現像中。撮っても ひらかない)
    static let developingNote = String(localized: "9:00にひらく")
    /// 夜(0:00〜9:00)は 撮れない ので、撮ると ひらく 物も 9:00 の あと
    static let nightNote = String(localized: "9:00のあと、1枚撮るとひらく")

    /// うそを 言わない 1行:OwnReveal の 状態と いまの 時刻で えらぶ(ひらいて いれば nil)
    static func note(for status: OwnReveal.Status, now: Date, calendar: Calendar = .current) -> String? {
        switch status {
        case .open: return nil
        case .developing: return developingNote
        case .waiting: return DailyWindow.isNight(now, calendar: calendar) ? nightNote : lockedNote
        }
    }

    /// 日の 1行:1枚でも 撮れば ひらく 物が あれば その 文、なければ 現像中の 文
    @MainActor
    static func dayNote(_ dates: [Date], now: Date, ownCaptureDates: [Date]? = nil, calendar: Calendar = .current) -> String? {
        let st = dates.map { OwnReveal.status(takenAt: $0, now: now, ownCaptureDates: ownCaptureDates, calendar: calendar) }
        guard !st.contains(.open) else { return nil }
        if let w = st.first(where: { if case .waiting = $0 { return true }; return false }) { return note(for: w, now: now, calendar: calendar) }
        return st.isEmpty ? nil : developingNote
    }

    struct IconPick: Equatable { let id: String; let takenAt: Date; let locked: Bool; var note: String? = nil }

    /// アイコンの 候補:ひらいた 写真だけ 押せる。まだの 写真(今日の 分・きのうの まだの 分)は 鍵の 四角(押せない・写真を 読まない)。
    /// 同じ 1枚(グループごとの 写し)は 1つ。新しい 順に 鍵は 4つまで、全部で `limit` まで
    @MainActor
    static func iconPicks(_ photos: [(id: String, takenAt: Date)], now: Date, ownCaptureDates: [Date]? = nil, limit: Int = 8, calendar: Calendar = .current) -> [IconPick] {
        var seen = Set<Int>()
        let all = photos.sorted { $0.takenAt > $1.takenAt }
            .filter { seen.insert(Int($0.takenAt.timeIntervalSince1970.rounded())).inserted }
            .map { p -> IconPick in
                let st = OwnReveal.status(takenAt: p.takenAt, now: now, ownCaptureDates: ownCaptureDates, calendar: calendar)
                return IconPick(id: p.id, takenAt: p.takenAt, locked: !st.isOpen, note: note(for: st, now: now, calendar: calendar))
            }
        let locked = Array(all.filter(\.locked).prefix(min(4, limit)))
        let open = Array(all.filter { !$0.locked }.prefix(limit - locked.count))
        return (locked + open).sorted { $0.takenAt > $1.takenAt }
    }

    /// その 日の 写真の うち、ひらいて いる 物だけ(古い 順)
    @MainActor
    static func openDates(_ dates: [Date], now: Date, ownCaptureDates: [Date]? = nil, calendar: Calendar = .current) -> [Date] {
        dates.filter { OwnReveal.isOpen(takenAt: $0, now: now, ownCaptureDates: ownCaptureDates, calendar: calendar) }.sorted()
    }

    /// 日の マス:写真が あるのに 1枚も ひらいて いない 日(今日より 前)は 鍵
    @MainActor
    static func isLockedDay(_ dates: [Date], now: Date, ownCaptureDates: [Date]? = nil, calendar: Calendar = .current) -> Bool {
        !dates.isEmpty && openDates(dates, now: now, ownCaptureDates: ownCaptureDates, calendar: calendar).isEmpty
    }
}

/// F-E-01(決まり6):カバーの 写真を 出して よいのは 自分か 友だちの 時だけ。カバーの 候補は のせた(posted)写真だけ
enum CoverVisibilityRulesV170 {
    static func showsCoverPhoto(isMe: Bool, isFriend: Bool) -> Bool { isMe || isFriend }
    @MainActor
    static func isCoverCandidate(isPosted: Bool, takenAt: Date, now: Date, ownCaptureDates: [Date]? = nil, calendar: Calendar = .current) -> Bool {
        isPosted && OwnReveal.isOpen(takenAt: takenAt, now: now, ownCaptureDates: ownCaptureDates, calendar: calendar)
    }
    /// サーバーが カバーを 受けつけなかった(のせて いない 写真)時の 1行
    static let rejectedNote = String(localized: "この写真は、カバーにできません")
}

/// F-G-03:招待リンクを 作りなおす(前の リンクは 止まる。いまの 友だちは そのまま)
enum InviteRegenRulesV170 {
    static let rowTitle = String(localized: "招待リンクを作りなおす")
    static let confirmTitle = String(localized: "招待リンクを作りなおしますか?")
    static let confirmMessage = String(localized: "前のリンクは使えなくなります。いまの友だちはそのまま")
    static let confirmButton = String(localized: "作りなおす")
    static let doneNote = String(localized: "新しいリンクにしました")
    static let failedNote = String(localized: "作りなおせませんでした。電波のよい所でもう一度")
    static let busyNote = String(localized: "作りなおしています")
}
