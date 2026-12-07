import Foundation
import CloudKit

/// P07:Friendと 1対1 の チャット。CloudKit の 公開DB に 宣言ずみの `DirectMessage`(Later.ckdb)を つかう。
enum DirectMessages {
    static let recordType = "DirectMessage"

    /// 2026-12-01:公開DB の DirectMessage は 誰でも 読める 設定の ため、新しい DM を 公開DB に 書かない。
    /// 入口(ボタン)も 隠す。Worker(D1)へ 移す とき に 見直す。コードは のこす。
    static let isEnabled = false

    /// 消えるまでの 日数(画面の「7日で きえます」)
    static let lifetime: TimeInterval = 7 * 86_400

    /// 期限を すぎた ものか(純粋な 決まり)
    static func isExpired(createdAt: Date, now: Date = Date()) -> Bool { now.timeIntervalSince(createdAt) > lifetime }

    struct Message: Identifiable, Equatable {
        let id: String
        let senderID: String
        let text: String
        let createdAt: Date
    }

    /// 2人で 同じ 部屋の ID(順番に よらない)
    static func conversationID(_ a: String, _ b: String) -> String { [a, b].sorted().joined(separator: "__") }

    /// 古い 順に ならべる(同時刻は id で 安定させる)
    static func ordered(_ m: [Message]) -> [Message] { m.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) } }

    /// 送れる 文字か(空白だけ ・ 長すぎは だめ)
    static func clean(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t.count > 500 ? nil : t
    }

    /// 段階51:送った あとの 下書き。**送れて から 消す**(失敗は そのまま のこす = だまって 消さない)。
    /// 送って いる 間に 書き足した 時は、書き足した 分を 消さない(送った 文と 同じ 時 だけ 空に する)
    static func draftAfterSend(current: String, sent: String, delivered: Bool) -> String {
        guard delivered else { return current }
        return clean(current) == sent ? "" : current
    }

    @MainActor private static var database: CKDatabase? { CloudKitManager.current?.container.publicCloudDatabase }
    @MainActor static var me: String? { CloudKitManager.current?.currentUserRecordName }

    @MainActor static func fetch(with other: String) async -> [Message] {
        guard isEnabled, let database, let me else { return [] }
        let q = CKQuery(recordType: recordType, predicate: NSPredicate(format: "conversationID == %@", conversationID(me, other)))
        guard let (results, _) = try? await database.records(matching: q, resultsLimit: 200) else { return [] }
        let list: [Message] = results.compactMap { try? $0.1.get() }.compactMap { r in
            guard let s = r["senderID"] as? String, let t = r["text"] as? String else { return nil }
            return Message(id: r.recordID.recordName, senderID: s, text: t, createdAt: r["createdAt"] as? Date ?? .distantPast)
        }
        return ordered(list)
    }

    @MainActor static func send(_ text: String, to other: String) async -> Message? {
        guard isEnabled, let database, let me, let t = clean(text) else { return nil }
        let id = "dm_\(UUID().uuidString)"
        let record = CKRecord(recordType: recordType, recordID: CKRecord.ID(recordName: id))
        record["conversationID"] = conversationID(me, other)
        record["senderID"] = me
        record["receiverID"] = other
        record["text"] = t
        record["createdAt"] = Date()
        do { _ = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys) }
        catch { print("[DirectMessages] send failed: \(error)"); return nil }
        return Message(id: id, senderID: me, text: t, createdAt: Date())
    }

    /// 起動時:**自分が 送った** 7日より 古い DM を 公開DB から 消す(作った 本人しか 消せない)。
    /// `isEnabled` が オフでも 動かす(すでに 書いた DM を 片づける ため)。ログインや CloudKit の 準備が まだなら 少し 待つ。
    @MainActor static func pruneOwnExpired(now: Date = Date()) async {
        for _ in 0..<5 where database == nil || me == nil { try? await Task.sleep(for: .seconds(2)) }
        guard let database, let me else { return }
        let cutoff = now.addingTimeInterval(-lifetime)
        let q = CKQuery(recordType: recordType, predicate: NSPredicate(format: "senderID == %@ AND createdAt < %@", me, cutoff as NSDate))
        guard let (results, _) = try? await database.records(matching: q, resultsLimit: 200) else { return }
        let ids = results.compactMap { id, result -> CKRecord.ID? in
            guard let r = try? result.get(), r["senderID"] as? String == me, isExpired(createdAt: r["createdAt"] as? Date ?? .distantFuture, now: now) else { return nil }
            return id
        }
        guard !ids.isEmpty else { return }
        do { _ = try await database.modifyRecords(saving: [], deleting: ids); print("[DirectMessages] pruned \(ids.count)") }
        catch { print("[DirectMessages] prune failed: \(error)") }
    }
}
