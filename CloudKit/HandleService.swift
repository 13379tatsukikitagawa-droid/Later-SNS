import CloudKit
import Foundation

// v94 B:ID(@ユーザー名)。きまり(純粋)と、CloudKit Public DB での 予約(同じ ID を ふせぐ)。
// 注意:この アプリの Friend / ディレクトリは CloudKit。Firebase は 認証だけ なので、`usernames` の かわりに
// Public DB の `UserHandle` レコード(recordName = handle_<id>)を ifServerRecordUnchanged で 作って 重ならない ように する。

enum HandleRules {
    static let minLength = 3, maxLength = 20
    static let reservedWords = ["lattag", "admin", "support", "official", "help", "team", "null", "root", "staff", "api", "www"]
    static let changeIntervalDays = 14

    enum Problem: Equatable {
        case tooShort, tooLong, badChar, dotEdge, doubleDot, allDigits, reserved
        var message: String {
            switch self {
            case .tooShort: return String(localized: "\(HandleRules.minLength)文字 以上")
            case .tooLong: return String(localized: "\(HandleRules.maxLength)文字 まで")
            case .badChar: return String(localized: "英小文字 ・ 数字 ・ _ ・ . だけ")
            case .dotEdge: return String(localized: ". で はじまる / おわる のは だめ")
            case .doubleDot: return String(localized: ".. は つかえません")
            case .allDigits: return String(localized: "数字 だけは つかえません")
            case .reserved: return String(localized: "この ID は つかえません")
            }
        }
    }

    /// 全角 → 半角 ・ 大文字 → 小文字 ・ 使えない 字は のぞく(入力 中に かける)
    static func normalize(_ raw: String) -> String {
        let half = raw.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? raw
        return String(half.lowercased().unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "." }.map(Character.init))
    }

    static func validate(_ h: String) -> Problem? {
        if h.count < minLength { return .tooShort }
        if h.count > maxLength { return .tooLong }
        if h.unicodeScalars.contains(where: { !(("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == ".") }) { return .badChar }
        if h.hasPrefix(".") || h.hasSuffix(".") { return .dotEdge }
        if h.contains("..") { return .doubleDot }
        if h.allSatisfy(\.isNumber) { return .allDigits }
        if reservedWords.contains(h) || h.hasPrefix("lattag") { return .reserved }
        return nil
    }

    /// 名前を ローマ字に して 候補を 3つ(例 ゆい → yui_1118)
    static func suggestions(fromName name: String, now: Date = Date(), salt: Int = 0) -> [String] {
        let latin = (name.applyingTransform(.toLatin, reverse: false) ?? name).applyingTransform(.stripDiacritics, reverse: false) ?? name
        var base = normalize(latin.replacingOccurrences(of: " ", with: ""))
        base = base.replacingOccurrences(of: ".", with: "_")
        if base.count < 2 { base = "user" }
        base = String(base.prefix(12))
        let f = DateFormatter(); f.dateFormat = "MMdd"; f.locale = Locale(identifier: "en_US_POSIX")
        let md = f.string(from: now)
        var out = ["\(base)_\(md)", "\(base)\(10 + (abs(salt) * 7 + 23) % 90)", "\(base)_\((abs(salt) * 13 + 4) % 100)"]
        out = out.map { String($0.prefix(maxLength)) }.filter { validate($0) == nil }
        return Array(NSOrderedSet(array: out)) as? [String] ?? out
    }

    /// 段階77:@ID の 頭(うしろの 数字 と _ . を 外す)。例 tatsuki_1209 → tatsuki。2文字 未満は 空
    static func stem(_ h: String) -> String {
        var s = Substring(normalize(h))
        while let c = s.last, c.isNumber || c == "_" || c == "." { s = s.dropLast() }
        return s.count >= 2 ? String(s) : ""
    }

    /// 段階77:名前から 候補を ふやす(suggestions を salt を かえて 何回か)。きまり違反 ・ 同じ 物は のぞく。先頭は suggestions(fromName:) の 先頭と 同じ
    static func candidates(fromName name: String, now: Date = Date(), count: Int = 9) -> [String] {
        var out: [String] = []
        for salt in 0..<(count * 3) where out.count < count {
            for c in suggestions(fromName: name, now: now, salt: salt) where !out.contains(c) { out.append(c) }
        }
        return Array(out.prefix(count))
    }

    /// 段階77:使われて いた @ID の かわりの 候補(たしかめる 前)。名前の 頭から 作る(前は 打った @ID から 作って「tatsuki_1209_1209」の ように 数が 2重に なった)。
    /// nameSuggestions = 名前から 作った 候補(HandleField の suggestions)。その 頭 → 打った @ID の 頭 の 順。taken は のぞく
    static func alternatives(taken: String, nameSuggestions: [String], now: Date = Date(), limit: Int = 12) -> [String] {
        let h = normalize(taken)
        var bases: [String] = []
        for b in [nameSuggestions.first.map(stem) ?? "", stem(h)] where !b.isEmpty && !bases.contains(b) { bases.append(b) }
        if bases.isEmpty { bases = ["user"] }
        var out: [String] = []
        for c in nameSuggestions.map(normalize) + bases.flatMap({ candidates(fromName: $0, now: now) })
        where c != h && validate(c) == nil && !out.contains(c) { out.append(c) }
        return Array(out.prefix(limit))
    }

    /// 前回の 変更から 14日 たったか(のこり 日数。0 なら かえられる)
    static func daysUntilChange(lastChange: Date?, now: Date = Date()) -> Int {
        guard let lastChange else { return 0 }
        let passed = Calendar.current.dateComponents([.day], from: lastChange, to: now).day ?? 0
        return max(0, changeIntervalDays - passed)
    }
}

enum HandleService {
    enum Availability: Equatable {
        case ok, mine, taken, invalid(HandleRules.Problem), unknown
    }

    private static var db: CKDatabase { CKContainer(identifier: CloudKitManager.containerIdentifier).publicCloudDatabase }
    private static func recordID(_ h: String) -> CKRecord.ID { CKRecord.ID(recordName: "handle_\(h)") }
    private static var cache: [String: Availability] = [:]
    private static let lastChangeKey = "handle.changedAt", claimedKey = "handle.claimed"

    /// いま 自分が ID を きめて あるか(まだなら ID を きめる シートを 出す)
    static var hasClaimed: Bool { UserDefaults.standard.bool(forKey: claimedKey) }
    static var lastChange: Date? { UserDefaults.standard.object(forKey: lastChangeKey) as? Date }

    /// 段階77:先へ 進めるか。使える(.ok / .mine)か、たしかめが 時間切れ ・ 電波なし だった 時(.unknown + checked)。
    /// 時間切れ でも 止めない:とる 時(claim)に 公開DB で かぶりを たしかめる(同じ ID は .taken で もどる)
    static func canSubmit(_ state: Availability, checked: Bool) -> Bool {
        switch state {
        case .ok, .mine: return true
        case .unknown: return checked
        case .taken, .invalid: return false
        }
    }

    /// 段階77:たしかめに かける 時間の 上限(前は 上限なしで、シミュレータでは 約10秒 待った)。こえたら .unknown(押すと もう一度)
    static let checkTimeout: Duration = .seconds(6)

    /// 公開DB の 記録を 読んだ 結果(CKRecord を 外へ 出さない)
    enum Lookup: Sendable, Equatable { case found(owner: String?, released: Date?), missing, failed }

    static func check(_ raw: String, ownerKey: String, timeout: Duration = checkTimeout) async -> Availability {
        let h = HandleRules.normalize(raw)
        if let p = HandleRules.validate(h) { return .invalid(p) }
        if let c = cache[h] { return c }
        let found = await LTTimeout.run(timeout, fallback: Lookup.failed) { await lookup(h) }
        guard let result = availability(found, ownerKey: ownerKey) else { return .unknown }     // 電波なし ・ 時間切れは 覚えない
        cache[h] = result
        return result
    }

    /// 読んだ 結果 → 使えるか(failed = nil)
    static func availability(_ found: Lookup, ownerKey: String, now: Date = Date()) -> Availability? {
        switch found {
        case .found(let owner, let released):
            return owner == ownerKey && released == nil ? .mine : ((released.map { $0 < now } ?? false) ? .ok : .taken)
        case .missing: return .ok
        case .failed: return nil
        }
    }

    private static func lookup(_ h: String) async -> Lookup {
        do {
            let rec = try await db.record(for: recordID(h))
            return .found(owner: rec["ownerKey"] as? String, released: rec["releasedAt"] as? Date)
        } catch let e as CKError where e.code == .unknownItem {
            return .missing
        } catch {
            return .failed
        }
    }

    /// 段階77:候補を いっしょに たしかめて、使える(.ok / .mine)物を 並びの 順に limit まで。
    /// 前の 方が きまった 時点で 残りを 止める(全部 そろうのを 待たない)。電波なし ・ 時間切れの 候補は 出さない
    static func freeAmong(_ pool: [String], ownerKey: String, limit: Int = 3, timeout: Duration = checkTimeout) async -> [String] {
        let list = Array(NSOrderedSet(array: pool.map(HandleRules.normalize).filter { HandleRules.validate($0) == nil }).compactMap { $0 as? String }.prefix(12))
        guard !list.isEmpty, limit > 0 else { return [] }
        let picked: [Int] = await withTaskGroup(of: (Int, Availability).self) { g in
            for (i, h) in list.enumerated() { g.addTask { (i, await check(h, ownerKey: ownerKey, timeout: timeout)) } }
            var results = [Availability?](repeating: nil, count: list.count)
            for await (i, r) in g {
                results[i] = r
                if let done = pickFree(results, limit: limit) { g.cancelAll(); return done }
            }
            return pickFree(results, limit: limit) ?? []
        }
        return picked.map { list[$0] }
    }

    /// 前から 見て、使える 物が limit こ そろったか(まだ 答えが ない 物の 前で 止まる = nil)。全部 そろえば 見つかった 分
    static func pickFree(_ results: [Availability?], limit: Int) -> [Int]? {
        var out: [Int] = []
        for (i, r) in results.enumerated() {
            guard let r else { return nil }
            if r == .ok || r == .mine { out.append(i); if out.count == limit { return out } }
        }
        return out
    }

    /// 予約して ID を かえる。同じ ID は だれかが 先に とって いたら taken
    @discardableResult
    /// はじめての 設定で @ID を 決めなおした 時に 外す 前の @ID(今の @ID が 空 ・ 同じ なら nil)
    static func setupPrevious(current: String, new: String) -> String? {
        let c = HandleRules.normalize(current)
        return c.isEmpty || c == HandleRules.normalize(new) ? nil : c
    }

    /// 前の @ID を いつまで とれなく するか。はじめての 設定(初回の 確保)は すぐ 外す ・ 変更は 14日
    static func previousReleaseDate(initialSetup: Bool, now: Date = Date()) -> Date {
        initialSetup ? now : (Calendar.current.date(byAdding: .day, value: HandleRules.changeIntervalDays, to: now) ?? now)
    }

    /// initialSetup = はじめての 設定の 中(前の @ID は すぐ 外し、14日ルールの lastChange は 書かない)
    static func claim(_ raw: String, ownerKey: String, previous: String?, initialSetup: Bool = false) async -> Availability {
        let h = HandleRules.normalize(raw)
        if let p = HandleRules.validate(h) { return .invalid(p) }
        let id = recordID(h)
        do {
            let rec: CKRecord
            if let existing = try? await db.record(for: id) {
                let owner = existing["ownerKey"] as? String
                let released = existing["releasedAt"] as? Date
                if owner == ownerKey && released == nil {
                    if initialSetup { markClaimed(changed: false); await release(previous, except: h, ownerKey: ownerKey, initialSetup: true) }
                    else { markClaimed() }
                    return .mine
                }
                guard let released, released < Date() else { return .taken }
                rec = existing
            } else { rec = CKRecord(recordType: "UserHandle", recordID: id) }
            rec["ownerKey"] = ownerKey
            rec["claimedAt"] = Date()
            rec["releasedAt"] = nil
            let (saved, _) = try await db.modifyRecords(saving: [rec], deleting: [], savePolicy: .ifServerRecordUnchanged)
            if case .failure = saved[id] { cache[h] = .taken; return .taken }
            cache[h] = .mine
            // 前の ID は 14日間 だれも とれない(はじめての 設定の 中は すぐ 外す)
            await release(previous, except: h, ownerKey: ownerKey, initialSetup: initialSetup)
            markClaimed(changed: !initialSetup && previous != nil && previous != h)
            return .mine
        } catch {
            return .unknown
        }
    }

    private static func release(_ previous: String?, except h: String, ownerKey: String, initialSetup: Bool) async {
        guard let previous, previous != h, let old = try? await db.record(for: recordID(previous)), (old["ownerKey"] as? String) == ownerKey,
              old["releasedAt"] as? Date == nil else { return }
        old["releasedAt"] = previousReleaseDate(initialSetup: initialSetup)
        _ = try? await db.modifyRecords(saving: [old], deleting: [], savePolicy: .changedKeys)
        cache[previous] = nil
    }

    private static func markClaimed(changed: Bool = true) {
        UserDefaults.standard.set(true, forKey: claimedKey)
        if changed { UserDefaults.standard.set(Date(), forKey: lastChangeKey) }
    }

    /// 段階50:消して よい @ID の 記録か(持ち主が 自分の もの だけ。ほかの 人が 取りなおした 後の 記録は 消さない)
    static func canDelete(recordOwner: String?, ownerKey: String) -> Bool { !ownerKey.isEmpty && recordOwner == ownerKey }

    /// 段階50(退会):公開DB の 自分の @ID(handle_<id>)を 消し、端末の 控えも もどす。無い ・ 他人の 記録は 何も しない
    static func deleteOwned(_ raw: String, ownerKey: String) async {
        let h = HandleRules.normalize(raw)
        if HandleRules.validate(h) == nil, let rec = try? await db.record(for: recordID(h)), canDelete(recordOwner: rec["ownerKey"] as? String, ownerKey: ownerKey) {
            _ = try? await db.deleteRecord(withID: rec.recordID)
        }
        cache[h] = nil
        UserDefaults.standard.removeObject(forKey: claimedKey)
        UserDefaults.standard.removeObject(forKey: lastChangeKey)
    }
}

/// 段階77:async の 処理に 時間の 上限を つける(こえたら fallback。処理は 止める ・ 呼んだ 側の 取り消しでも すぐ もどる)
nonisolated enum LTTimeout {
    static func run<T: Sendable>(_ timeout: Duration, fallback: T, _ op: @escaping @Sendable () async -> T) async -> T {
        let box = LTTimeoutBox<T>()
        let work = Task { let v = await op(); box.finish(v) }
        let timer = Task { try? await Task.sleep(for: timeout); if box.finish(fallback) { work.cancel() } }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { box.wait($0) }
        } onCancel: {
            if box.finish(fallback) { work.cancel(); timer.cancel() }
        }
    }
}

/// 1回 だけ 答えを わたす 箱(先に 来た 答えが 勝つ)
nonisolated final class LTTimeoutBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?
    private var value: T?
    private var done = false

    func wait(_ c: CheckedContinuation<T, Never>) {
        lock.lock()
        if let value { lock.unlock(); c.resume(returning: value); return }
        continuation = c
        lock.unlock()
    }

    /// はじめての 答え なら true
    @discardableResult func finish(_ v: T) -> Bool {
        lock.lock()
        guard !done else { lock.unlock(); return false }
        done = true
        if let c = continuation { continuation = nil; lock.unlock(); c.resume(returning: v) } else { value = v; lock.unlock() }
        return true
    }
}
