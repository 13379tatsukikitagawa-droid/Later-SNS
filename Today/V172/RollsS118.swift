import SwiftUI
import UIKit
import LinkPresentation

// S118K:フィルム1本(Roll of 24)と フラッシュバック。サーバーは 使わない(自分の 写真 = 端末 + iCloud の ME から 数える)。
//  - 自分が 撮った 24枚で フィルムが 1本 おわる。日にち では なく 枚数で 進むので、休んでも へらない ・ 0 に もどらない(連続記録の 数は 出さない)。
//  - おわった 1本は 次の 9:00(24枚目の 写真が ひらく 時刻 = PhotoDevelop)に 6 × 4 の ベタ焼きとして 1回 だけ ひらく。あとは Memories の「フィルム」の 列。
//  - コマの 写真は Home と 同じ 決まり(OwnReveal:きのうの 分は 1枚 撮ると 1枚 ひらく)。まだの コマは 鍵の まま(ぬけ道に しない)。
//  - 1本に 入った コマは 決まったら 動かない(あとで 写真を 消しても 本の 数は へらない ・ 消した コマは 空の マス)。
//  - フラッシュバック:1年前 → 1か月前 → 1週間前 の きょう に 自分の ひらいた 写真が あれば、Memories の 上に 1枚 だけ。

/// 1本に 入った コマの 時刻(決まったら 動かさない)と、どこまで ひらく 演出を 見せたか
struct RollLedgerS118: Codable, Equatable {
    /// おわった 本(古い 順)。1本 = 24コマの 撮った 時刻(timeIntervalSinceReferenceDate ・ 古い 順)
    var rolls: [[Double]] = []
    /// ひらく 演出を 見せた 本の 数(この 番号より 前の 本は もう 見せた)
    var revealedThrough = 0
    /// はじめて 数えた(前から 写真が ある 人に、たまった 本を 1度に 何本も 見せない)
    var initialized = false
}

enum RollRulesS118 {
    static let framesPerRoll = 24
    static let columns = 6
    static let rows = 4

    /// 同じ 1枚(グループごとの 写し)は 1つに ・ 古い 順(OwnReveal と 同じ)
    static func distinct(_ captures: [Date]) -> [Double] {
        OwnReveal.distinct(captures).map(\.timeIntervalSinceReferenceDate)
    }

    /// まだ 本に 入って いない 撮った 時刻(さいごの 本の さいごの コマ より あと)
    static func loose(_ ledger: RollLedgerS118, captures: [Date]) -> [Double] {
        let all = distinct(captures)
        guard let after = ledger.rolls.last?.last else { return all }
        return all.filter { $0 > after + 0.5 }
    }

    /// 撮った 時刻から 本を 決める(決まった 本は 動かさない)。はじめての 時は、もう ひらける 本の うち 新しい 1本 だけを 見せる
    static func synced(_ ledger: RollLedgerS118, captures: [Date], now: Date, calendar: Calendar = .current) -> RollLedgerS118 {
        var out = ledger
        var rest = loose(ledger, captures: captures)
        while rest.count >= framesPerRoll {
            out.rolls.append(Array(rest.prefix(framesPerRoll)))
            rest.removeFirst(framesPerRoll)
        }
        if !out.initialized {
            out.initialized = true
            let ready = out.rolls.indices.filter { isReady(out.rolls[$0], now: now, calendar: calendar) }
            out.revealedThrough = max(0, ready.last ?? 0)
        }
        return out
    }

    /// いまの 本の コマ数(0〜23)。へらない(本に なったら 0 から 次の 本)
    static func progress(_ ledger: RollLedgerS118, captures: [Date]) -> Int {
        min(framesPerRoll - 1, loose(ledger, captures: captures).count)
    }

    /// 本が ひらく 時刻 = 24枚目の 写真が ひらく 9:00
    static func readyAt(_ roll: [Double], calendar: Calendar = .current) -> Date? {
        guard let last = roll.last else { return nil }
        return PhotoDevelop.developDate(takenAt: Date(timeIntervalSinceReferenceDate: last), calendar: calendar)
    }

    static func isReady(_ roll: [Double], now: Date, calendar: Calendar = .current) -> Bool {
        guard roll.count == framesPerRoll, let at = readyAt(roll, calendar: calendar) else { return false }
        return now >= at
    }

    /// いま ひらく 演出を 見せる 本(番号 0〜)。見せて いない 本の うち、ひらける 新しい 1本
    static func pendingReveal(_ ledger: RollLedgerS118, now: Date, calendar: Calendar = .current) -> Int? {
        guard ledger.revealedThrough < ledger.rolls.count else { return nil }
        return (ledger.revealedThrough..<ledger.rolls.count).last { isReady(ledger.rolls[$0], now: now, calendar: calendar) }
    }

    /// 見せた(この 本と それより 前の 本は もう 見せない)
    static func markRevealed(_ ledger: RollLedgerS118, index: Int) -> RollLedgerS118 {
        var out = ledger
        out.revealedThrough = max(out.revealedThrough, min(index + 1, out.rolls.count))
        return out
    }

    /// つぎに 本が ひらく 時刻(見せて いない ・ まだ ひらかない 本の うち いちばん 早い)。この 時刻に もう一度 見る
    static func nextReadyAt(_ ledger: RollLedgerS118, now: Date, calendar: Calendar = .current) -> Date? {
        guard ledger.revealedThrough < ledger.rolls.count else { return nil }
        return ledger.rolls[ledger.revealedThrough...].compactMap { readyAt($0, calendar: calendar) }.filter { $0 > now }.min()
    }

    /// 期間の 字(「11月20日〜12月13日」・ "Nov 20 – Dec 13")
    static func rangeLabel(_ roll: [Double]) -> String {
        guard let a = roll.first, let b = roll.last else { return "" }
        let f = DateIntervalFormatter()
        f.locale = LTLang.locale
        f.dateTemplate = "MMMd"
        return f.string(from: Date(timeIntervalSinceReferenceDate: a), to: Date(timeIntervalSinceReferenceDate: b))
    }

    /// 本の 題(英語の 大見出し ・ 1から)
    static func title(number: Int) -> String { "Roll \(number)" }
}

// MARK: - 端末に のこす(本人ごと)

@MainActor @Observable
final class RollStoreS118 {
    static let shared = RollStoreS118()
    private static let keyPrefix = "rollLedger.s118"

    private(set) var ledger = RollLedgerS118()
    @ObservationIgnored private var owner: String?

    static func key(owner: String) -> String { "\(keyPrefix).\(owner)" }

    /// のこした 記録を 読む だけ(画面を 組み立てる 間に 呼ぶ ・ 書かない)
    static func stored(owner: String) -> RollLedgerS118 {
        UserDefaults.standard.data(forKey: key(owner: owner)).flatMap { try? JSONDecoder().decode(RollLedgerS118.self, from: $0) } ?? RollLedgerS118()
    }

    /// この 人の 記録を 読む(人が 変わったら 読みなおす)
    func load(owner: String) {
        guard owner != self.owner else { return }
        self.owner = owner
        ledger = Self.stored(owner: owner)
    }

    /// 撮った 時刻で 本を 決めて のこす(変わった 時 だけ 書く)
    @discardableResult
    func sync(owner: String, captures: [Date], now: Date = Date()) -> RollLedgerS118 {
        load(owner: owner)
        let next = RollRulesS118.synced(ledger, captures: captures, now: now)
        save(next)
        return next
    }

    func markRevealed(_ index: Int) { save(RollRulesS118.markRevealed(ledger, index: index)) }

    private func save(_ next: RollLedgerS118) {
        guard next != ledger else { return }
        ledger = next
        if let owner, let data = try? JSONEncoder().encode(next) { UserDefaults.standard.set(data, forKey: Self.key(owner: owner)) }
    }

    #if DEBUG
    /// DEBUG の 見本 ・ テスト用
    func debugSet(_ l: RollLedgerS118, owner: String) { self.owner = owner; ledger = RollLedgerS118(); save(l) }
    #endif
}

// MARK: - 画面に 出す 形

/// ベタ焼きの 1コマ
struct RollFrameS118: Identifiable {
    enum State { case open, sealed, missing }
    /// 1〜24
    let id: Int
    var state: State
    var captured: Date?
    /// まだ ひらかない コマを 押した 時の 1行(OwnReveal と 同じ 文)
    var note: String? = nil
    var isVideo = false
    var photoID: UUID? = nil
    /// 押すと ひらく ビューアの 1枚(ひらいた コマ だけ)
    var print: MemoryPrintS104? = nil
    /// 小さな 絵(見える 時に 読む ・ カレンダーと 同じ キャッシュ)
    var thumb: @MainActor () -> UIImage? = { nil }
    /// 書き出し 用の 大きめの 絵
    var full: @MainActor () -> UIImage? = { nil }
}

/// 1本(ベタ焼き 1枚)
struct RollS118: Identifiable {
    /// 0〜(id) ・ 題は number(1〜)
    let id: Int
    var number: Int { id + 1 }
    var frames: [RollFrameS118]
    var range: String
    /// 24枚目が ひらく 9:00 を すぎた
    var isReady: Bool
    var sealedCount: Int { frames.filter { $0.state == .sealed }.count }
    /// コマが ぜんぶ ひらいた(書き出せる)
    var isComplete: Bool { isReady && sealedCount == 0 }
    /// まだの コマの 1行(いちばん 早い まだの コマ)
    var sealedNote: String? { frames.first { $0.state == .sealed }?.note }
}

/// Memories の「フィルム」の 列
struct RollShelfS118 {
    /// いまの 本の 番号(1〜)と コマ数(0〜23)
    var currentNumber: Int
    var currentFrames: Int
    /// おわった 本(新しい 順)
    var rolls: [RollS118]
    var isEmpty: Bool { rolls.isEmpty && currentFrames == 0 }
}

@MainActor
enum RollBuildS118 {
    /// 本の コマ(端末の 写真と 時刻で つなぐ ・ 1秒 以内 = 同じ 1枚)
    static func roll(_ index: Int, ledger: RollLedgerS118, photos: [LaterPhoto], now: Date = Date(), calendar: Calendar = .current) -> RollS118? {
        guard ledger.rolls.indices.contains(index) else { return nil }
        let times = ledger.rolls[index]
        let ready = RollRulesS118.isReady(times, now: now, calendar: calendar)
        let byTime = Dictionary(photos.map { (Int($0.captureDate.timeIntervalSinceReferenceDate.rounded()), $0) }, uniquingKeysWith: { a, _ in a })
        let frames: [RollFrameS118] = times.enumerated().map { i, t in
            let at = Date(timeIntervalSinceReferenceDate: t)
            let k = Int(t.rounded())
            guard let p = byTime[k] ?? byTime[k - 1] ?? byTime[k + 1] else { return RollFrameS118(id: i + 1, state: .missing, captured: at) }
            let status = OwnReveal.status(takenAt: at, now: now, calendar: calendar)
            guard ready, status.isOpen else {
                let note = ready ? (ProfileRevealRulesV170.note(for: status, now: now, calendar: calendar) ?? ProfileRevealRulesV170.lockedNote) : ProfileRevealRulesV170.developingNote
                return RollFrameS118(id: i + 1, state: .sealed, captured: at, note: note)
            }
            let key = "pc\(p.id)"
            return RollFrameS118(id: i + 1, state: .open, captured: at, isVideo: p.isVideo, photoID: p.id, print: MemoriesPrintRulesS104.print(p, cal: calendar, eagerThumb: false),
                                 thumb: { [weak p] in p.flatMap { V64Images.image(key: key, data: $0.imageData, maxPixel: 300) } },
                                 full: { [weak p] in p.flatMap { V64Images.image(key: key, data: $0.imageData, maxPixel: 480) } })
        }
        return RollS118(id: index, frames: frames, range: RollRulesS118.rangeLabel(times), isReady: ready)
    }

    static func shelf(ledger: RollLedgerS118, photos: [LaterPhoto], now: Date = Date(), calendar: Calendar = .current) -> RollShelfS118 {
        let captures = photos.map(\.captureDate)
        let rolls = ledger.rolls.indices.reversed().compactMap { roll($0, ledger: ledger, photos: photos, now: now, calendar: calendar) }
        return RollShelfS118(currentNumber: ledger.rolls.count + 1, currentFrames: RollRulesS118.progress(ledger, captures: captures), rolls: rolls)
    }
}

// MARK: - フラッシュバック(1年前 ・ 1か月前 ・ 1週間前 の きょう)

enum FlashbackRulesS118 {
    enum Kind: CaseIterable {
        case year, month, week
        var label: String {
            switch self {
            case .year: return String(localized: "1年前のきょう")
            case .month: return String(localized: "1か月前のきょう")
            case .week: return String(localized: "1週間前のきょう")
            }
        }
        var component: (Calendar.Component, Int) {
            switch self {
            case .year: return (.year, -1)
            case .month: return (.month, -1)
            case .week: return (.day, -7)
            }
        }
    }

    /// 出す 1つ(古い 方が 先:1年前 → 1か月前 → 1週間前)。その 日に ひらいた 自分の 写真が ある 時 だけ。写真は その 日 さいごの 1枚
    static func pick(_ captures: [Date], now: Date, isOpen: (Date) -> Bool, calendar: Calendar = .current) -> (kind: Kind, taken: Date)? {
        let today = calendar.startOfDay(for: now)
        for k in Kind.allCases {
            let (c, v) = k.component
            guard let day = calendar.date(byAdding: c, value: v, to: today) else { continue }
            let hit = captures.filter { calendar.isDate($0, inSameDayAs: day) && isOpen($0) }.max()
            if let hit { return (k, hit) }
        }
        return nil
    }
}

/// Memories の 上の フラッシュバックの 1枚
struct FlashbackS118 {
    var kind: FlashbackRulesS118.Kind
    var taken: Date
    var image: @MainActor () -> UIImage?
    var photoID: String? = nil
}

// MARK: - 共有(ベタ焼きの 絵 ・ 共有シートの 左上は Lattag の アイコン)

final class RollShareItemS118: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String
    init(image: UIImage, title: String) { self.image = image; self.title = title }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { image }
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { image }
    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String { title }
    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let m = LPLinkMetadata()
        m.title = title
        m.imageProvider = NSItemProvider(object: image)
        if let icon = UIImage(named: "AppIconShare") { m.iconProvider = NSItemProvider(object: icon) }
        return m
    }
}
