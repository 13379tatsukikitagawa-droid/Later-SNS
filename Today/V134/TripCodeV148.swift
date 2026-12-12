import Foundation
import SwiftData
import CloudKit

// v148 S8:Trip の コード(OSA-7Q2K)。行き先 3文字 + 4文字(0 O 1 I L は 使わない)。
// コードを 作る / 引くのは Worker(POST /v2/trip-code ・ /v2/trip-code/resolve)。ここは 形の そろえ方と 呼び出しだけ。
// 引けたら 「招待リンク」が 返る → 今の「リンクから 参加」(TripLinkV143.shareURL)へ そのまま 渡す(QR を 読んだ 時と 同じ 流れ)。

enum TripCodeV148 {
    /// 4文字目 から 使える 字(Worker と 同じ。0 O 1 I L が 無い)
    static let tailAlphabet: Set<Character> = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    /// アプリが 作る 行き先の 3文字(TRP は 行き先が ない 時)
    static var knownDest: Set<String> { Set(TripShortCode.destinationCode.values).union(["TRP"]) }

    /// 小文字・全角・ハイフン・空白の ちがいを 無視して そろえる。コードの 形で なければ nil。返りは ハイフンなし 7文字(OSA7Q2K)
    static func normalize(_ input: String) -> String? {
        let drop = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-‐‑–—ー_－"))
        let s = input.precomposedStringWithCompatibilityMapping.uppercased().unicodeScalars.filter { !drop.contains($0) }.map(String.init).joined()
        guard s.count == 7 else { return nil }
        let head = s.prefix(3), tail = s.suffix(4)
        guard head.allSatisfy({ $0.isASCII && $0.isLetter }), tail.allSatisfy({ tailAlphabet.contains($0) }) else { return nil }
        return s
    }

    /// 行き先の 3文字が アプリの 知っている もの(= 合言葉の 打ちはじめと まぎらわしくない)
    static func isKnownDest(_ code7: String) -> Bool { knownDest.contains(String(code7.prefix(3))) }

    /// 打っている 途中の 見た目:先頭 3文字が 知っている 行き先なら 大文字にして、4文字目から ハイフンを 入れる(OSA-7Q2K)。
    /// 8文字(ハイフンなし 7文字)まで。それ 以外(meadow95 のような 合言葉)は そのまま 返す
    static func autoFormat(_ input: String) -> String {
        let drop = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-‐‑–—ー_－"))
        let s = input.precomposedStringWithCompatibilityMapping.uppercased().unicodeScalars.filter { !drop.contains($0) }.map(String.init).joined()
        guard s.count >= 4, s.count <= 8, knownDest.contains(String(s.prefix(3))), s.prefix(3).allSatisfy({ $0.isASCII && $0.isLetter }) else { return input }
        let tail = s.dropFirst(3)
        guard tail.allSatisfy({ tailAlphabet.contains($0) }) else { return input }
        return String(s.prefix(3)) + "-" + String(tail.prefix(4))
    }

    static func display(_ code7: String) -> String { code7.count == 7 ? "\(code7.prefix(3))-\(code7.suffix(4))" : code7 }

    // MARK: 作った 人だけ(コードの 作成・作り直し・停止)

    enum Reply: Equatable { case code(String), stopped, notOwner, limited, failed }

    private static func cacheKey(_ id: UUID) -> String { "tripCode.v148.\(id.uuidString)" }
    static func cached(_ id: UUID) -> String? { UserDefaults.standard.string(forKey: cacheKey(id)) }
    private static func remember(_ id: UUID, _ code: String?) {
        if let code { UserDefaults.standard.set(code, forKey: cacheKey(id)) } else { UserDefaults.standard.removeObject(forKey: cacheKey(id)) }
    }

    /// Trip を 作った 人(共有ゾーンの 持ち主)か。ゾーンが まだ 無い Trip は 自分の もの
    static func isMaker(_ group: LaterGroup) -> Bool {
        guard let zone = group.cachedZoneID else { return true }
        guard let me = CloudKitManager.current?.currentUserRecordName else { return false }
        return zone.ownerName == me || zone.ownerName == "__defaultOwner__"
    }

    /// KEY を 作りなおした のに 前の 版の コード(OSA-7Q2K)を 作りなおせなかった Trip。次に QR を ひらいた 時は "create" で なく "regenerate"
    /// ("create" は 前の コードを 新しい KEY に つなぎなおして しまい、前の コードが 生きかえる)
    private static func pendingKey(_ id: UUID) -> String { "tripCode.v148.pendingRegen.\(id.uuidString)" }
    static func needsRegenerate(_ id: UUID) -> Bool { UserDefaults.standard.bool(forKey: pendingKey(id)) }
    private static func setNeedsRegenerate(_ id: UUID, _ on: Bool) {
        if on { UserDefaults.standard.set(true, forKey: pendingKey(id)) } else { UserDefaults.standard.removeObject(forKey: pendingKey(id)) }
    }
    /// QR を ひらいた 時に コードへ 送る action
    static func openAction(_ id: UUID) -> String { needsRegenerate(id) ? "regenerate" : "create" }

    /// Trip の 招待を まるごと 作りなおす(作った 人だけ)。
    /// 1. KEY(lattag-server の /v1/trip-invites/:id/rotate):前の KEY と /t/<前の KEY> の リンク・QR は すぐ 止まる
    /// 2. 前の 版の コード(OSA-7Q2K)も 新しい KEY で 作りなおす(とどかない 時は カードから 消して、次に ひらいた 時に 作りなおす)
    /// 3. `.tripKeyRegenerated`(object = Trip の id)を 流す。ひらいて いる QR は 読みなおす
    @MainActor
    static func regenerateKey(group: LaterGroup, context: ModelContext) async -> TripKeyRegenRules.Outcome {
        guard TripKeyRegenRules.canRegenerate(apiEnabled: TripInviteAPI.enabled, isMaker: isMaker(group)) else { return .notOwner }
        let key: String
        do { key = try await GroupInviteService.regeneratePassphrase(for: group, context: context) }
        catch GroupInviteService.InviteError.notOwner { return .notOwner }
        catch GroupInviteService.InviteError.rateLimited { return .limited }
        catch { return .failed }
        if case .code = await manage("regenerate", group: group, context: context) {
            setNeedsRegenerate(group.id, false)
        } else {
            remember(group.id, nil); setNeedsRegenerate(group.id, true)     // 前の コードは もう 前の KEY を さす ので 出さない
        }
        NotificationCenter.default.post(name: .tripKeyRegenerated, object: group.id)
        return .done(key)
    }

    @MainActor
    static func manage(_ action: String, group: LaterGroup, context: ModelContext) async -> Reply {
        guard isMaker(group), let key = try? await GroupInviteService.passphrase(for: group, context: context) else { return .notOwner }
        let f = DateFormatter(); f.dateFormat = "M/d"
        let dates = [group.tripStart, group.tripEnd].compactMap { $0 }.map { f.string(from: $0) }.joined(separator: "〜")
        var body: [String: Any] = ["action": action, "tripId": SocialClient.tripID(group), "key": key, "groupName": group.name,
                                   "dates": dates, "dest": TripV143Rules.destinationCode(group.name), "members": group.members.count]
        if let end = group.tripEnd { body["endsAt"] = end.timeIntervalSince1970 * 1000 }
        let reply = await SocialClient.tripCodeCall(body)
        switch reply {
        case .code(let c): remember(group.id, c); if action == "regenerate" { setNeedsRegenerate(group.id, false) }
        case .stopped: remember(group.id, nil)
        default: break
        }
        return reply
    }
}

extension Notification.Name {
    /// Trip の KEY を 作りなおした(object = LaterGroup.id)。前の KEY の リンク・QR を 出して いる 画面は 読みなおす
    static let tripKeyRegenerated = Notification.Name("tripKeyRegenerated")
}

/// Trip の 招待コード(KEY)を 作りなおす 決まり と ことば。
/// 作りなおすと 前の KEY ・ /t/<前の KEY> の リンク ・ QR は すぐ 使えなく なる。いまの メンバーは そのまま。
/// 作れるのは Trip を 作った 人 だけ(サーバーも 持ち主 だけを 通す)・ サーバー(lattag-server)に つながる 版 だけ
enum TripKeyRegenRules {
    enum Outcome: Equatable { case done(String), notOwner, limited, failed }

    static let menuTitle = String(localized: "コードを作り直す")
    static let rowTitle = String(localized: "招待コードを作り直す")
    static let rowSub = String(localized: "前のコード・リンク・QRは使えなくなります")
    static let confirmTitle = String(localized: "招待コードを作り直しますか?")
    static let confirmMessage = String(localized: "前のコード・リンク・QRは使えなくなります。いまのメンバーはそのまま")
    static let confirmButton = String(localized: "作り直す")
    static let doneNote = String(localized: "新しいコードにしました")
    static let failedNote = String(localized: "作り直せませんでした。電波のよい所でもう一度")
    static let notOwnerNote = String(localized: "作り直せるのは、Tripを作った人だけです")
    static let limitedNote = String(localized: "しばらくしてから、もう一度")
    static let busyNote = String(localized: "作り直しています")

    static func canRegenerate(apiEnabled: Bool, isMaker: Bool) -> Bool { apiEnabled && isMaker }

    /// 結果の 1行
    static func note(_ o: Outcome) -> String {
        switch o {
        case .done: return doneNote
        case .notOwner: return notOwnerNote
        case .limited: return limitedNote
        case .failed: return failedNote
        }
    }

    /// 次の KEY:今の KEY と ちがう もの(サーバーも 同じ KEY は 409 same_code で ことわる)。`make` は 新しい 長い 形を 1つ 作る
    @MainActor
    static func nextKey(current: String, make: () -> String) -> String {
        let now = GroupInviteService.normalizePassphrase(current)
        for _ in 0..<8 { let k = make(); if k != now { return k } }
        return make()
    }

    /// PUT / rotate の 返事(HTTP の 状態)→ アプリの 結果。409 は code_taken / same_code の どちらも「ほかの KEY で もう一度」
    static func putResult(status: Int) -> TripInviteAPI.PutResult {
        switch status {
        case 200..<300: return .ok
        case 409: return .codeTaken
        case 403: return .notOwner
        case 429: return .limited
        default: return .failed
        }
    }
}

extension SocialClient {
    enum CodeLookup: Equatable { case found(URL), notFound, rateLimited, failed }

    /// コード → 招待リンク。見つからない / 止めた / 席が うまった / 期限切れは ぜんぶ notFound(サーバーが 同じ 返事)
    static func resolveTripCode(_ code: String) async -> CodeLookup {
        do {
            let d = try await call("POST", "/v2/trip-code/resolve", body: ["code": code])
            struct R: Decodable { let link: String }
            if let r = try? JSONDecoder().decode(R.self, from: d), let url = URL(string: r.link) { return .found(url) }
            return .failed
        } catch Failure.http(let status) {
            if status == 429 { return .rateLimited }
            return status == 404 ? .notFound : .failed
        } catch { return .failed }
    }

    static func tripCodeCall(_ body: [String: Any]) async -> TripCodeV148.Reply {
        do {
            let d = try await call("POST", "/v2/trip-code", body: body)
            struct R: Decodable { let code: String?; let stopped: Bool? }
            guard let r = try? JSONDecoder().decode(R.self, from: d) else { return .failed }
            if let c = r.code { return .code(c) }
            return r.stopped == true ? .stopped : .failed
        } catch Failure.http(let status) {
            return status == 403 ? .notOwner : (status == 429 ? .limited : .failed)
        } catch { return .failed }
    }
}
