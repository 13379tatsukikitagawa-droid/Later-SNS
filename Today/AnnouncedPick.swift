import SwiftUI
import UIKit

// 発表された一枚(世界の一枚・グループの一枚)の見た目。
// 集計の方法(DailyPick の作成・9:00 の集計)はまだ決まっていないので、ここは「ローカルの仮の状態」。
// 何も入っていない間は、MONDO のカードも GROUP のタイルも出さない(初日・灯ゼロの日と同じ)。

/// 発表された一枚(画面に出すぶんだけ)
struct AnnouncedPick: Equatable, Identifiable {
    /// 撮影日 yyyy-MM-dd
    let day: String
    /// `world` またはグループの recordName
    let scope: String
    let photoRecordName: String
    let tags: [String]
    let source: ViewerPage.Source
    /// グループの一枚:撮った人の丸
    var authorSeed: UUID?
    var authorImage: Data?

    var id: String { "\(day)|\(scope)" }
    var isWorld: Bool { scope == LampScope.world }
}

/// 発表された一枚の置き場(ローカルの仮)。DailyPick が決まったら、ここへ流しこむ。
/// 今は何も入っていない(DailyPick も 9:00 の集計も、まだ作っていない)。
@MainActor
@Observable
final class AnnouncedPickStore {
    static let shared = AnnouncedPickStore()

    private static let seenKey = "calendarSeenDay"

    /// 発表ずみの一枚(世界とグループ。日付ごと)
    var picks: [AnnouncedPick] = []
    private var seenRevision = 0

    /// その日の世界の一枚。なければ nil(カードを出さない)
    func world(day: String) -> AnnouncedPick? {
        picks.first { $0.day == day && $0.isWorld }
    }

    /// その日のグループの一枚(グループの recordName ごと)。なければタイルを出さない
    func group(day: String, scope: String) -> AnnouncedPick? {
        picks.first { $0.day == day && $0.scope == scope }
    }

    /// その日のグループの一枚の数(カレンダーの下の点)
    func groupPicks(day: String) -> [AnnouncedPick] {
        picks.filter { $0.day == day && !$0.isWorld }
    }

    /// 新しい一枚があって、まだカレンダーを開いていないか(ボタンの橙の点)
    var hasUnseen: Bool {
        _ = seenRevision
        guard let latest = picks.filter(\.isWorld).map(\.day).max() else { return false }
        return latest > (UserDefaults.standard.string(forKey: Self.seenKey) ?? "")
    }

    /// カレンダーを開いた。橙の点を消す
    func markSeen() {
        guard let latest = picks.map(\.day).max() else { return }
        UserDefaults.standard.set(latest, forKey: Self.seenKey)
        seenRevision += 1
    }
}

// MARK: - 写真
