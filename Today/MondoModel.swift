import Foundation

// Mondo(v110 で なくした)の のこり。画面 ・ 公開 ・ 取得は もう ない。
// のこすのは、前に 公開した 自分の 1枚を 退会 ・ 削除の とき 取り下げる ための 記録(MondoIdentity ・ MondoLocalStore)と、
// 9:00 区切りの 窓(MondoWindow ・ WorldWordsStore が 読む)と、種つきの 乱数 だけ。

// MARK: - Mondo 用の ID

/// Mondo 専用の ID(iCloud の識別子は出さない)。前に 公開した 1日1枚の レコード名を 作る(取り下げに 使う)。
enum MondoIdentity {
    private static let key = "mondoID"

    static var id: String {
        if let existing = UserDefaults.standard.string(forKey: key) { return existing }
        let new = UUID().uuidString.lowercased()
        UserDefaults.standard.set(new, forKey: key)
        return new
    }

    /// 1日1枚のレコード名(同じ日に撮りなおしはないが、上書きで1枚にする)
    static func recordName(mondoID: String, dayKey: String) -> String {
        "mondo_\(mondoID)_\(dayKey)"
    }
}

// MARK: - 端末だけの記録(公開した自分のレコード)

enum MondoLocalStore {
    private static let publishedKey = "mondoPublishedRecords"

    /// 前に 公開した 自分の レコード名(退会 ・ 削除の とき 取り下げる ため)
    static var published: [String] {
        UserDefaults.standard.stringArray(forKey: publishedKey) ?? []
    }

    static func removePublished(_ names: [String]) {
        UserDefaults.standard.set(published.filter { !names.contains($0) }, forKey: publishedKey)
    }
}

// MARK: - 種つきの 乱数

/// 文字列から決まる乱数(SplitMix64)
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: String) {
        var hash: UInt64 = 1469598103934665603
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        state = hash
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

extension SeededGenerator {
    /// 文字列を 種に した 固定の 乱数で 並べかえる(同じ 種なら 同じ 並び)
    static func shuffle<T>(_ items: [T], seed: String) -> [T] {
        var generator = SeededGenerator(seed: seed)
        return items.shuffled(using: &generator)
    }
}

// MARK: - 窓(9:00 区切り・日本時間に固定)

/// 9:00 区切りの 窓。全員で同じ窓にするため、日本時間に固定する(サーバの「今日」= UTC の日付 = 日本時間の 9:00 区切り、と同じ)。
/// 「昨日」の計算はここだけ(画面ごとに別々に計算しない)。
enum MondoWindow {
    static let timeZone = TimeZone(identifier: "Asia/Tokyo")!
    /// デバッグ:今日の窓を、昨日として読む(あしたを待たずに確かめる)
    static let debugTodayAsYesterdayKey = "mondoDebugTodayAsYesterday"

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// その時刻が属する窓の日付(9:00 開始。0:00〜8:59 は前の日の窓)
    static func dayKey(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date.addingTimeInterval(-9 * 3600))
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// 「昨日」の窓
    static func yesterdayKey(now: Date) -> String {
        #if DEBUG
        if isReadingTodayAsYesterday { return dayKey(for: now) }
        #endif
        return dayKey(for: now.addingTimeInterval(-24 * 3600))
    }

    static var isReadingTodayAsYesterday: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: debugTodayAsYesterdayKey)
        #else
        return false
        #endif
    }
}
