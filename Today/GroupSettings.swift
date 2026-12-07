import CloudKit
import Network
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

extension Notification.Name {
    /// 参加していたグループが終わった(共有ゾーンが消えた)
    static let groupEnded = Notification.Name("groupEnded")
}

// MARK: - 端末に持つ記録

/// 「抜けている最中」(PendingLeave)。アプリが落ちても、次の起動で続きから実行する。
enum PendingLeaveStore {
    private static let key = "pendingGroupLeaves"

    static var all: [String: Date] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Date]) ?? [:]
    }

    static func contains(_ groupID: UUID) -> Bool { all[groupID.uuidString] != nil }

    static func begin(_ groupID: UUID, at date: Date = Date()) {
        var value = all
        value[groupID.uuidString] = date
        UserDefaults.standard.set(value, forKey: key)
    }

    static func finish(_ groupID: UUID) {
        var value = all
        value[groupID.uuidString] = nil
        UserDefaults.standard.set(value, forKey: key)
    }
}

/// 段階44:作成者が「おわる」した Trip の ゾーン(作成者の 私有DB)。端末から 消した あと 裏で ゾーンごと 消す。
/// 失敗したら ここに のこり、次の 起動で もう一度。消すのは 自分の Trip の ゾーン(`group-<UUID>`)だけ(ME / Recap の ゾーンには さわらない)。
enum EndedTripZoneStore {
    private static let key = "endedTripZonesToDelete"

    /// 自分が 持ち主の Trip の ゾーンか(名前が `group-<UUID>` ・ 持ち主が 自分)。groupID を 渡すと その Trip の ゾーン 名と 一致する ことも 見る
    static func isOwnTripZone(_ zoneID: CKRecordZone.ID, me: String?, groupID: UUID? = nil) -> Bool {
        guard let me, !me.isEmpty, zoneID.ownerName == me || zoneID.ownerName == CKCurrentUserDefaultName else { return false }
        guard zoneID.zoneName != CKRecordZone.ID.defaultZoneName else { return false }
        if let groupID { return zoneID.zoneName == CloudKitZoneNaming.groupZoneName(groupID: groupID) }
        let prefix = "group-"
        guard zoneID.zoneName.hasPrefix(prefix) else { return false }
        return UUID(uuidString: String(zoneID.zoneName.dropFirst(prefix.count))) != nil
    }

    static var all: [CKRecordZone.ID] {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap { v in
            let parts = v.split(separator: "|", maxSplits: 1).map(String.init)
            return parts.count == 2 ? CKRecordZone.ID(zoneName: parts[1], ownerName: parts[0]) : nil
        }
    }

    static func add(_ zoneID: CKRecordZone.ID) {
        var list = UserDefaults.standard.stringArray(forKey: key) ?? []
        let v = LeftGroupsStore.key(for: zoneID)
        if !list.contains(v) { list.append(v) }
        UserDefaults.standard.set(list, forKey: key)
    }

    static func remove(_ zoneID: CKRecordZone.ID) {
        let v = LeftGroupsStore.key(for: zoneID)
        UserDefaults.standard.set((UserDefaults.standard.stringArray(forKey: key) ?? []).filter { $0 != v }, forKey: key)
    }

    /// 消した 結果で 待ちから 外すか(成功 ・ もう 無い = 外す。ほかの エラー = のこして 次の 起動で もう一度)
    static func isDone(_ error: Error?) -> Bool {
        guard let error else { return true }
        if let ck = error as? CKError, ck.code == .zoneNotFound || ck.code == .unknownItem { return true }
        return false
    }
}

/// 抜けたグループのゾーン。オーナー(作った人)は共有から外れられないので、同期で届いても取りこまない。
enum LeftGroupsStore {
    private static let key = "leftGroupZones"

    static func key(for zoneID: CKRecordZone.ID) -> String { "\(zoneID.ownerName)|\(zoneID.zoneName)" }

    static func contains(_ zoneID: CKRecordZone.ID) -> Bool {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(key(for: zoneID))
    }

    static func add(_ zoneID: CKRecordZone.ID) {
        var list = UserDefaults.standard.stringArray(forKey: key) ?? []
        let value = key(for: zoneID)
        if !list.contains(value) { list.append(value) }
        UserDefaults.standard.set(list, forKey: key)
    }
}

/// 終わったグループ(共有ゾーンが消えた)。次に開いたとき、その1回だけ「終わりました」を出す。
enum EndedGroupsStore {
    struct Ended: Codable, Equatable {
        let groupID: UUID
        let name: String
        let colorIndex: Int
    }

    private static let key = "endedGroupsToShow"

    static var pending: [Ended] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Ended].self, from: data)) ?? []
    }

    static func add(_ ended: Ended) {
        var list = pending
        guard !list.contains(where: { $0.groupID == ended.groupID }) else { return }
        list.append(ended)
        save(list)
    }

    static func popFirst() -> Ended? {
        var list = pending
        guard !list.isEmpty else { return nil }
        let first = list.removeFirst()
        save(list)
        return first
    }

    private static func save(_ list: [Ended]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: key)
    }
}

/// 「〇〇さんが、抜けました。」の記録(MemberEvent)を、端末に写して持つ。寿命は7日。一度見たら出さない。
enum MemberEventStore {
    struct Event: Codable, Equatable, Identifiable {
        let id: String
        let groupID: UUID
        let memberName: String
        let eventAt: Date
    }

    static let lifetime: TimeInterval = 7 * 86_400
    private static let eventsKey = "memberEvents"
    private static let seenKey = "seenMemberEventIDs"

    static var all: [Event] {
        guard let data = UserDefaults.standard.data(forKey: eventsKey) else { return [] }
        return (try? JSONDecoder().decode([Event].self, from: data)) ?? []
    }

    static func add(_ event: Event) {
        var list = all.filter { $0.id != event.id }
        list.append(event)
        save(list)
    }

    static func remove(id: String) {
        save(all.filter { $0.id != id })
    }

    /// まだ見ていない・7日以内のお知らせ(新しい順)
    static func unseen(groupID: UUID, now: Date = Date(), seen: Set<String>? = nil) -> [Event] {
        let seenIDs = seen ?? Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? [])
        return all
            .filter { $0.groupID == groupID && !seenIDs.contains($0.id) && now.timeIntervalSince($0.eventAt) < lifetime }
            .sorted { $0.eventAt > $1.eventAt }
    }

    static func markSeen(_ ids: [String]) {
        var seen = UserDefaults.standard.stringArray(forKey: seenKey) ?? []
        for id in ids where !seen.contains(id) { seen.append(id) }
        UserDefaults.standard.set(seen, forKey: seenKey)
    }

    /// 7日より古いもの(端末の写し)。サーバー側の削除に使う
    static func expired(now: Date = Date()) -> [Event] {
        all.filter { now.timeIntervalSince($0.eventAt) >= lifetime }
    }

    private static func save(_ list: [Event]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: eventsKey)
    }

    /// 受けとった MemberEvent のレコード → 写し
    static func event(from record: CKRecord, groupID: UUID) -> Event? {
        guard record["eventType"] as? String == "left",
              let name = record["memberName"] as? String,
              let at = record["eventAt"] as? Date else { return nil }
        return Event(id: record.recordID.recordName, groupID: groupID, memberName: name, eventAt: at)
    }
}

/// つながっているか。F-G-04:電波の 見張りは アプリで これ 1つ
/// (Trip を 抜ける 前の 確認 ・ 写真の 送りなおし ・ Home の「オフライン」の 帯)。
/// かわった 時は main で `ConnectivityMonitor.changed`(userInfo["online"]: Bool)を 知らせる
nonisolated final class ConnectivityMonitor: @unchecked Sendable {
    static let shared = ConnectivityMonitor()
    static let changed = Notification.Name("lattagConnectivityChanged")
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var online = true

    var isOnline: Bool { lock.lock(); defer { lock.unlock() }; return online }

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let now = path.status == .satisfied
            self.lock.lock(); let was = self.online; self.online = now; self.lock.unlock()
            guard now != was else { return }
            DispatchQueue.main.async { NotificationCenter.default.post(name: Self.changed, object: nil, userInfo: ["online": now]) }
        }
        monitor.start(queue: DispatchQueue(label: "later.connectivity"))
    }
}

// MARK: - 名前・写真を変える(保存)

enum GroupEditRules {
    /// 「保存」を出すか:名前・写真(大きさ・色あい・位置を含む)・色の、どれかが元と違う。名前が空なら出さない
    static func canSave(originalName: String, name: String, photoChanged: Bool, colorChanged: Bool) -> Bool {
        let final = GroupNameRules.finalize(name)
        guard !final.isEmpty else { return false }
        return final != originalName || photoChanged || colorChanged
    }
}

@MainActor
enum GroupSettingsService {
    enum SaveError: Error { case offline, notReady }

    /// 名前と顔を保存する。メンバー全員が書ける(共有は readWrite)。競合は同期の仕組みが、あとの保存を勝ちにして送りなおす。
    /// 送信はデリゲートのコールバックの外で(sendPendingChangesNow)。
    static func save(group: LaterGroup, name: String, iconData: Data??, colorIndex: Int?, tripStart: Date?? = nil, tripEnd: Date?? = nil, tripColor: Int? = nil, context: ModelContext) async throws {
        guard ConnectivityMonitor.shared.isOnline else { throw SaveError.offline }
        guard let cloudKitManager = CloudKitManager.current else { throw SaveError.notReady }
        group.name = GroupNameRules.finalize(name)
        if let iconData { group.iconImageData = iconData }
        if let colorIndex { group.colorIndex = colorIndex }
        if let tripStart { group.tripStart = tripStart }
        if let tripEnd { group.tripEnd = tripEnd }
        if let tripColor { group.tripColor = tripColor }
        try? context.save()
        cloudKitManager.markForUpload(group: group)
        await cloudKitManager.sendPendingChangesNow()
    }
}

// MARK: - 抜ける

@MainActor
enum GroupLeaveService {
    enum Kind: Equatable {
        /// 通常のメンバー(ホストの場合は、ホスト役を次の人へ渡してグループは続く)
        case member
        /// 最後の1人:グループが消える
        case lastOne
    }

    enum LeaveError: Error, Equatable {
        case offline
        case notReady
        case failed
    }

    static func kind(for group: LaterGroup, user: UserProfile) -> Kind {
        group.members.contains { $0.id != user.id } ? .member : .lastOne
    }

    /// v58 §5:「Trip を おわる」を 出せるのは、作成者(= ゾーンの 実所有者)だけ。
    /// 肩書き(ownerCloudKitUserRecordName。抜けるたびに 次の人へ 引き継がれる)だけでなく、
    /// ゾーンの 本当の 持ち主(zoneID.ownerName。不変)とも 一致している ことを 確かめる
    /// (endTrip は 私有DBの CKShare を 消すので、本当の 持ち主本人の 端末からしか 呼べない)。
    static func isHost(_ group: LaterGroup, currentUserRecordName: String?) -> Bool {
        guard let currentUserRecordName else { return false }
        return group.ownerCloudKitUserRecordName == currentUserRecordName
            && group.cachedZoneID?.ownerName == currentUserRecordName
    }

    /// 抜ける。この順で実行し、途中で失敗したら PendingLeave を残して、次の起動で続きから実行する。
    /// 1 PendingLeave → 2 自分の投稿を消す → 3「抜けた」記録 → 4 自分のプロフィール(+ホスト役を渡す)
    /// → 5 共有から外れる → 6 端末の片づけ → 7 PendingLeave を消す
    static func leave(_ group: LaterGroup, user: UserProfile, context: ModelContext) async throws {
        guard ConnectivityMonitor.shared.isOnline else { throw LeaveError.offline }
        guard let cloudKitManager = CloudKitManager.current else { throw LeaveError.notReady }
        let sharing = GroupSharingService(container: cloudKitManager.container, modelContext: context, cloudKitManager: cloudKitManager)
        let isHost = group.ownerCloudKitUserRecordName != nil && group.ownerCloudKitUserRecordName == user.cloudKitUserRecordName
        let kind = kind(for: group, user: user)
        let zoneID = group.cachedZoneID
        let isZoneOwner = zoneID?.ownerName == cloudKitManager.currentUserRecordName

        PendingLeaveStore.begin(group.id)
        leaveLog("開始 group=\(group.id.uuidString.prefix(8)) kind=\(kind) isHost=\(isHost) isZoneOwner=\(isZoneOwner) zone=\(zoneID?.zoneName.prefix(12) ?? "nil") owner=\(zoneID?.ownerName.prefix(10) ?? "nil")")
        do {
            if (kind == .lastOne && isZoneOwner) || zoneID == nil {
                // 最後の1人:ゾーンごと消える(投稿も一緒に消える)
                try await leaveStep("1 ゾーンごと削除") { try await sharing.leaveGroup(group, currentUser: user, isHost: isHost) }
            } else if let zoneID {
                let isOwner = zoneID.ownerName == cloudKitManager.currentUserRecordName
                let database = isOwner ? cloudKitManager.container.privateCloudDatabase : cloudKitManager.container.sharedCloudDatabase
                leaveLog("DB=\(isOwner ? "private" : "shared")")
                try await leaveStep("2 自分の投稿を消す") { try await deleteOwnPosts(in: group, user: user, zoneID: zoneID, database: database, context: context) }
                try await leaveStep("3 left イベント") { try await writeLeftEvent(group: group, user: user, zoneID: zoneID, database: database) }
                // 自分のプロフィールを消す(ホストならホスト役を次の人へ渡して、送る)
                try await leaveStep("4 自分のプロフィール") { try await sharing.leaveGroup(group, currentUser: user, isHost: isHost) }
                if isHost { await cloudKitManager.sendPendingChangesNow() }
                if isOwner {
                    // 作った人は共有から外れられない(ゾーンは残る)。同期で届いても取りこまない
                    LeftGroupsStore.add(zoneID)
                } else {
                    // 参加者は、shared DB からゾーンを消すと、共有から外れる
                    do {
                        try await leaveStep("5 shared DB からゾーン削除") { _ = try await cloudKitManager.container.sharedCloudDatabase.modifyRecordZones(saving: [], deleting: [zoneID]) }
                    } catch let error as CKError where error.code == .zoneNotFound || error.code == .unknownItem {
                        // すでに外れている
                    }
                    LeftGroupsStore.add(zoneID)
                }
            }
        } catch {
            print("[GroupLeave] 抜ける途中で失敗(次の起動で続きから): \(error)")
            leaveLog("失敗 \(describe(error))")
            throw LeaveError.failed
        }
        await SocialClient.leaveTripMembership(group)   // v111:チャット通知の 宛先から はずれる
        // 端末の片づけ(写真は cascade で消える)
        context.delete(group)
        try? context.save()
        PendingLeaveStore.finish(group.id)
    }

    // MARK: [Leave] ログ(原因の 特定用。Xcode の コンソールで「[Leave]」で 絞る)
    private static func leaveLog(_ s: String) { print("[Leave] \(s)") }

    private static func describe(_ error: Error) -> String {
        guard let ck = error as? CKError else { return "\(type(of: error)) \(error)" }
        var out = "CKError code=\(ck.code.rawValue)(\(ck.code)) \(ck.localizedDescription)"
        if let partial = ck.partialErrorsByItemID {
            for (id, e) in partial {
                let c = (e as? CKError).map { "\($0.code.rawValue)(\($0.code))" } ?? "\(e)"
                out += "\n    partial \(String(describing: id).prefix(60)) → \(c)"
            }
        }
        if let retry = ck.retryAfterSeconds { out += " retryAfter=\(retry)" }
        return out
    }

    private static func leaveStep(_ name: String, _ body: () async throws -> Void) async throws {
        leaveLog("▶ \(name)")
        do { try await body(); leaveLog("✓ \(name)") }
        catch { leaveLog("✗ \(name) \(describe(error))"); throw error }
    }

    /// v58 §5:「Trip を おわる」(作成者だけ)。共有と 合言葉を 消し、端末から 消して、ゾーン(写真)を 裏で 消す(段階44)。
    static func endTrip(_ group: LaterGroup, user: UserProfile, context: ModelContext) async throws {
        guard ConnectivityMonitor.shared.isOnline else { throw LeaveError.offline }
        guard let cloudKitManager = CloudKitManager.current else { throw LeaveError.notReady }
        let sharing = GroupSharingService(container: cloudKitManager.container, modelContext: context, cloudKitManager: cloudKitManager)
        do {
            try await sharing.endTrip(group, hostProfile: user)
        } catch {
            print("[GroupSync] endTrip 失敗: \(error)")
            throw LeaveError.failed
        }
        // 段階44:おわった Trip は 作成者の 一覧からも 消える(v106「Home から 消える」)。
        // ゾーンは 私有DBに のこる(写真は 7日の 決まりの まま)ので、同期で 届いても 取りこまない しるしを 先に 置く
        let zoneID = group.cachedZoneID
        if let zoneID { LeftGroupsStore.add(zoneID) }
        // おわった Trip は もう 使わない:作成者の 私有DB の ゾーン(写真 ・ 共有)ごと 裏で 消す。自分の Trip の ゾーン だけ
        if let zoneID, EndedTripZoneStore.isOwnTripZone(zoneID, me: cloudKitManager.currentUserRecordName, groupID: group.id) {
            EndedTripZoneStore.add(zoneID)
        }
        await SocialClient.leaveTripMembership(group)
        context.delete(group)
        try? context.save()
        Task { await deleteEndedTripZones() }
    }

    /// 段階44:おわった Trip の ゾーンを 消す(起動の 時にも 呼ぶ ・ 失敗は のこして 次の 起動で もう一度)
    static func deleteEndedTripZones() async {
        guard let cloudKitManager = CloudKitManager.current, ConnectivityMonitor.shared.isOnline else { return }
        let me = cloudKitManager.currentUserRecordName
        for zoneID in EndedTripZoneStore.all {
            guard EndedTripZoneStore.isOwnTripZone(zoneID, me: me) else {
                EndedTripZoneStore.remove(zoneID)   // 自分の Trip の ゾーン では ない:消さずに 待ちから 外す
                continue
            }
            var failure: Error?
            do { _ = try await cloudKitManager.container.privateCloudDatabase.modifyRecordZones(saving: [], deleting: [zoneID]) }
            catch { failure = error; leaveLog("おわった Trip の ゾーン削除 失敗(次の 起動で もう一度) \(describe(error))") }
            if EndedTripZoneStore.isDone(failure) { EndedTripZoneStore.remove(zoneID) }
        }
    }

    /// 自分の投稿を、このグループの共有ゾーンから消す(7日で消すときと同じ範囲:写真本体・タグ・場所・参照)
    private static func deleteOwnPosts(in group: LaterGroup, user: UserProfile, zoneID: CKRecordZone.ID, database: CKDatabase, context: ModelContext) async throws {
        let myRecordName = CloudKitManager.current?.currentUserRecordName
        let mine = group.photos.filter { photo in
            photo.owner?.id == user.id || (myRecordName != nil && photo.authorCloudKitUserRecordName == myRecordName)
        }
        let ids = mine.compactMap { $0.ckRecordName }.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }
        if !ids.isEmpty {
            let (_, results) = try await database.modifyRecords(saving: [], deleting: ids)
            for (_, result) in results {
                if case .failure(let error) = result, let ck = error as? CKError, ck.code != .unknownItem { throw error }
            }
        }
        for photo in mine { context.delete(photo) }
        try? context.save()
    }

    /// 「抜けた」記録(MemberEvent)を1件。共有から外れる前に書く(外れたあとは書けない)
    private static func writeLeftEvent(group: LaterGroup, user: UserProfile, zoneID: CKRecordZone.ID, database: CKDatabase) async throws {
        let record = CKRecord(recordType: AppRecordType.memberEvent, recordID: CKRecord.ID(recordName: "memberevent_\(UUID().uuidString)", zoneID: zoneID))
        record["eventType"] = "left"
        record["memberId"] = user.id.uuidString
        record["memberName"] = String(user.name.prefix(24))
        record["eventAt"] = Date()
        if let groupRecordName = group.ckRecordName {
            record["groupRef"] = CKRecord.Reference(recordID: CKRecord.ID(recordName: groupRecordName, zoneID: zoneID), action: .none)
        }
        let (saved, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        for (_, r) in saved { if case .failure(let e) = r { leaveLog("  left イベントの 保存で 個別に 失敗 \(describe(e))(先へ 進む)") } }
    }

    /// 起動のとき:抜けている最中で止まったものを、続きから(二重には実行しない)
    static func resumePending(context: ModelContext) async {
        guard let user = UserProfile.current(from: (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []) else { return }
        for (idString, _) in PendingLeaveStore.all {
            guard let id = UUID(uuidString: idString) else { continue }
            guard let group = (try? context.fetch(FetchDescriptor<LaterGroup>()))?.first(where: { $0.id == id }) else {
                PendingLeaveStore.finish(id)
                continue
            }
            try? await leave(group, user: user, context: context)
        }
    }

    /// 7日より古い「抜けた」記録を消す(だれかの端末が行えばよい。競合は無視)
    static func pruneMemberEvents(context: ModelContext) async {
        guard let cloudKitManager = CloudKitManager.current else { return }
        let groups = (try? context.fetch(FetchDescriptor<LaterGroup>())) ?? []
        for event in MemberEventStore.expired() {
            MemberEventStore.remove(id: event.id)
            guard let zoneID = groups.first(where: { $0.id == event.groupID })?.cachedZoneID else { continue }
            let isOwner = zoneID.ownerName == cloudKitManager.currentUserRecordName
            let database = isOwner ? cloudKitManager.container.privateCloudDatabase : cloudKitManager.container.sharedCloudDatabase
            _ = try? await database.deleteRecord(withID: CKRecord.ID(recordName: event.id, zoneID: zoneID))
        }
    }
}

// MARK: - 設定画面
