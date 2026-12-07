import CloudKit
import Foundation
import Observation
import SwiftUI
import UIKit
import UserNotifications

// 今日のホームの層の、相手に届くもの:ノック(文字なし)と👍(灯)。
// どちらもグループの共有ゾーンに小さなレコードを置く(MemberEvent・Lamp のレコード型を使う)。
// 数・順位・だれが押したかは、どこにも出さない。

// MARK: - 触覚(モックの buzz と同じ文言)

@MainActor
enum LayerHaptics {
    /// v14:中身は Haptics(アプリ全体の辞書)に一本化。ここは今までの呼び名を残すだけ
    static func prepare() { Haptics.prepare() }

    /// カードを押した瞬間・シートをひらく・タグ・Friend = pop
    static func light() { Haptics.play(.pop) }

    /// シートを閉じる・いちばん上/下についた = soft
    static func soft() { Haptics.play(.soft) }

    /// カチ(切りかえ・層に入る・1コマすすむ)= tick
    static func selection() { Haptics.play(.tick, gap: Haptics.Tuning.scrollGap) }

    /// まだ開けないものを押した:やわらかく2回
    static func softDouble() {
        Haptics.play(.soft, gap: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { Haptics.play(.soft, gap: 0) }
    }

    /// 👍 = success
    static func medium() { Haptics.play(.success) }
}

// MARK: - スクロールの「カチ」(鳴らしすぎない)

@MainActor
enum LayerCloud {
    /// グループのゾーンと、書きこむデータベース(自分のゾーンなら private、相手のゾーンなら shared)
    static func target(for group: LaterGroup) -> (zoneID: CKRecordZone.ID, database: CKDatabase, parent: CKRecord.ID?)? {
        guard let manager = CloudKitManager.current, let zoneID = group.cachedZoneID else { return nil }
        let isOwner = zoneID.ownerName == manager.currentUserRecordName || zoneID.ownerName == CKCurrentUserDefaultName
        let database = isOwner ? manager.container.privateCloudDatabase : manager.container.sharedCloudDatabase
        // 階層共有:グループのレコードを親にしないと、参加者に届かない
        let parent = group.ckRecordName.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }
        return (zoneID, database, parent)
    }
}

// MARK: - 古い版が書いた「つつく」の読みすて

/// 「つつく」機能は なくした。古い版が 共有ゾーンに 書いた knock の レコードが 届いても、
/// 何も 知らせず、MemberEventStore にも 入れない(true = ここで 捨てる)。
enum KnockInbox {
    static func handle(record: CKRecord, myRecordName: String?, now: Date = Date()) -> Bool {
        record["eventType"] as? String == "knock"
    }
}

// MARK: - 👍(灯)

/// 灯のうち、グループに置いたものを、そのグループの共有ゾーンへ送る(世界の灯は、ここでは送らない)。
@MainActor
enum LampGroupSync {
    static func flush(groups: [LaterGroup]) async {
        let board = LampBoard.shared
        for change in board.pending {
            guard let group = groups.first(where: { $0.ckRecordName == change.lamp.scope }),
                  let target = LayerCloud.target(for: group) else { continue }
            let recordID = LampRecord.recordID(for: change.lamp, zoneID: target.zoneID)
            do {
                switch change.kind {
                case .save:
                    let record = LampRecord.makeRecord(from: change.lamp, zoneID: target.zoneID)
                    if let parent = target.parent { record.parent = CKRecord.Reference(recordID: parent, action: .none) }
                    _ = try await target.database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
                case .delete:
                    _ = try await target.database.modifyRecords(saving: [], deleting: [recordID])
                }
                board.markSent(change)
            } catch let error as CKError where error.code == .unknownItem {
                board.markSent(change)
            } catch {
                // つながったときに、もう一度(保留のまま残す)
            }
        }
    }
}
