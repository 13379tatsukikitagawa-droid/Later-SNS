import CloudKit
import Foundation
import UIKit

/// 不特定ユーザーへのプロフィール共有(laterapp://リンク/QRコード)のための、
/// Public DB上の最小限の公開ディレクトリ。GroupSharingServiceのGroupInvite
/// (合言葉→共有URLをPublic DBに置く)と同じ方針を、ユーザー単体に適用したもの。
/// グループの共有ゾーン経由の同期(CloudKitManager)とは完全に独立している。
enum UserDirectoryService {
    private static var publicDatabase: CKDatabase {
        CKContainer(identifier: CloudKitManager.containerIdentifier).publicCloudDatabase
    }

    /// 自分のプロフィールを公開ディレクトリへ発行/更新する。プロフィール作成時・編集時に呼ぶ。
    /// savePolicy: .changedKeysで、既存レコードの有無やchangeTagを気にせず上書きできるようにする
    /// (この用途では楽観ロックの衝突検知は不要なため)。
    /// v106 §1:はじめての 設定が おわる まで(`isSetupCompleted` が 立つ まで)は 書かない。
    /// さいごの ながおしが 終わった とき だけ `finishingOnboarding: true` で 書き、`onboardedAt` を 入れる。
    /// 前から いる 人(isSetupCompleted 済み)は、次の 書きこみで 1回だけ `onboardedAt` を あとから 書く。
    static let stampedKey = "directoryOnboardedStamped"
    static func publish(_ profile: UserProfile, finishingOnboarding: Bool = false) async {
        let d = UserDefaults.standard
        guard finishingOnboarding || d.bool(forKey: "isSetupCompleted") else { return }
        let record = profile.toPublicDirectoryRecord()
        let stamp = finishingOnboarding || !d.bool(forKey: stampedKey)
        if stamp { record["onboardedAt"] = Date() }
        do {
            _ = try await publicDatabase.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
            if stamp { d.set(true, forKey: stampedKey) }
        } catch {
            print("UserDirectoryService: failed to publish profile: \(error)")
        }
    }

    struct DirectoryProfile: Identifiable {
        /// userdir_<id>のuuid部分。プレースホルダーのUserProfileを作る際の元情報として使う。
        let id: UUID
        let name: String
        let username: String
        let bio: String
        let avatarData: Data?
        /// このユーザー自身のiCloud上の識別子(CKContainer.userRecordID().recordName)。
        /// DM機能がsenderID/receiverIDとして使うため、旧バージョンで発行されたレコードには
        /// まだ無いことがある(その場合nil)。
        let cloudKitUserRecordName: String?
        /// 「名前で 見つかる」(古い レコードは オン あつかい)
        var discoverable = true
        /// v106:はじめての 設定を さいごまで 終えた 日時(古い レコードは nil)
        var onboardedAt: Date?
        /// サーバーに レコードが できた 日時(前から いる 人の 判定に つかう)
        var createdAt: Date?
        /// lattag-server(API モード)の 関係:friend / requested(こちらから 申請ずみ)/ incoming(相手から 申請が 来ている)/ none
        var relation: String?
    }

    private static let directoryRecordIDPrefix = "userdir_"

    private static func directoryProfile(from record: CKRecord) -> DirectoryProfile? {
        guard record.recordID.recordName.hasPrefix(directoryRecordIDPrefix),
              let id = UUID(uuidString: String(record.recordID.recordName.dropFirst(directoryRecordIDPrefix.count))) else {
            return nil
        }
        let name = record["name"] as? String ?? ""
        let username = record["username"] as? String ?? ""
        let bio = record["bio"] as? String ?? ""
        var avatarData: Data?
        if let asset = record["avatar"] as? CKAsset, let fileURL = asset.fileURL {
            avatarData = try? Data(contentsOf: fileURL)
        }
        let cloudKitUserRecordName = record["cloudKitUserRecordName"] as? String
        var p = DirectoryProfile(id: id, name: name, username: username, bio: bio, avatarData: avatarData, cloudKitUserRecordName: cloudKitUserRecordName)
        if let d = record["discoverableByName"] as? Int64 { p.discoverable = d != 0 }
        p.onboardedAt = record["onboardedAt"] as? Date
        p.createdAt = record.creationDate
        return p
    }

    /// "@ユーザー名"の前方一致でPublic DBの公開ディレクトリを検索する。
    /// "username"にQUERYABLEのインデックスが必要(開発環境では初回save時に自動生成されるが、
    /// 本番デプロイ時は要確認)。
    static func search(usernamePrefix: String) async -> [DirectoryProfile] {
        let trimmed = usernamePrefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if LattagFriends.on { return await apiLookup(trimmed) }

        let predicate = NSPredicate(format: "username BEGINSWITH %@", trimmed)
        let query = CKQuery(recordType: AppRecordType.userDirectory, predicate: predicate)
        do {
            let (results, _) = try await publicDatabase.records(matching: query, resultsLimit: 20)
            return results.compactMap { _, result in
                guard case .success(let record) = result else { return nil }
                return directoryProfile(from: record)
            }
        } catch {
            print("UserDirectoryService: search failed: \(error)")
            return []
        }
    }

    /// lattag-server:@ID の 完全一致で 1人(自分は 出さない)。`cloudKitUserRecordName` には サーバーの uid を 入れる(ID は どちらも 文字列)
    private static func apiLookup(_ raw: String) async -> [DirectoryProfile] {
        if case .hits(let hits) = await apiOutcome(raw) { return hits.map(\.profile) }
        return []
    }

    /// F-D-06:検索の 終わり方。失敗と 自分を 空の 結果に まとめない
    enum SearchOutcome {
        case hits([Hit])
        case notFound
        case mine          // 自分の ID
        case failed        // つながらない・回数の 上限
        case notID         // @ID では ない 字(リンク ・ QR の @ID)/ Friends の 検索欄では 短すぎる 字(英数字 1字)
    }

    /// F-D-06:Friends の 検索欄(キーボードの「検索」を 押した 時だけ)。`myHandle` = 自分の @ID(打った ID と 同じなら 通信しない)
    static func searchOutcome(_ raw: String, blocked: Set<String> = [], myRecordName: String? = nil, myHandle: String = "") async -> SearchOutcome {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return .notFound }
        if !myHandle.isEmpty && HandleRules.normalize(q) == HandleRules.normalize(myHandle) { return .mine }
        if LattagFriends.on { return await apiOutcome(q) }
        let hits = await searchUsers(q, blocked: blocked, myRecordName: myRecordName)
        return hits.isEmpty ? .notFound : .hits(hits)
    }

    /// 質問28 = B(名前でも さがす):Friends の 検索欄。名前 か @ID(API = `GET /v1/users/search` ・ 最大 20人)。
    /// 自分の @ID ぴったりは 通信せず `.mine`。短すぎる(英数字 1字)は `.notID`。0人は `.notFound`
    static func peopleOutcome(_ raw: String, blocked: Set<String> = [], myRecordName: String? = nil, myHandle: String = "") async -> SearchOutcome {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return .notFound }
        if !myHandle.isEmpty && HandleRules.normalize(q) == HandleRules.normalize(myHandle) { return .mine }
        guard PeopleSearchRules.longEnough(q) else { return .notID }
        guard LattagFriends.on else {
            let hits = await searchUsers(q, blocked: blocked, myRecordName: myRecordName)
            return hits.isEmpty ? .notFound : .hits(hits)
        }
        switch await LattagFriends.search(q) {
        case .users(let users):
            let shown = users.filter { $0.relation != "me" && !blocked.contains($0.uid) }
            guard !shown.isEmpty else { return .notFound }
            return .hits(await withTaskGroup(of: (Int, Hit).self) { g in          // 顔は いっしょに 読む(キャッシュ あり)
                for (i, u) in shown.enumerated() { g.addTask { (i, await apiHit(u)) } }
                var out: [(Int, Hit)] = []
                for await x in g { out.append(x) }
                return out.sorted { $0.0 < $1.0 }.map(\.1)
            })
        case .tooShort: return .notID
        case .limited, .failed: return .failed
        }
    }

    /// サーバーの 1人 → 検索の 1行(`cloudKitUserRecordName` = サーバーの uid)
    private static func apiHit(_ u: LattagFriends.User) async -> Hit {
        var data: Data?
        if let s = u.avatarUrl, let url = URL(string: s), let img = await FeedImageCache.fetch(key: FriendFeedStore.avatarKey(.init(uid: u.uid, handle: u.handle, name: u.name, avatarUrl: s)), url: url) { data = img.jpegData(compressionQuality: 0.7) }
        var p = DirectoryProfile(id: LattagFriends.uuid(for: u.uid), name: u.name, username: u.handle, bio: "", avatarData: data, cloudKitUserRecordName: u.uid)
        p.relation = u.relation
        return Hit(profile: p, kind: PeopleSearchRules.kind(match: u.match))
    }

    private static func apiOutcome(_ raw: String) async -> SearchOutcome {
        guard LattagFriends.isIDLike(raw) else { return .notID }
        switch await LattagFriends.lookup(handle: raw) {
        case .found(let u):
            if u.relation == "me" { return .mine }
            var data: Data?
            if let s = u.avatarUrl, let url = URL(string: s), let img = await FeedImageCache.fetch(key: FriendFeedStore.avatarKey(.init(uid: u.uid, handle: u.handle, name: u.name, avatarUrl: s)), url: url) { data = img.jpegData(compressionQuality: 0.7) }
            var p = DirectoryProfile(id: LattagFriends.uuid(for: u.uid), name: u.name, username: u.handle, bio: "", avatarData: data, cloudKitUserRecordName: u.uid)
            p.relation = u.relation
            return .hits([Hit(profile: p, kind: .exact)])
        case .notFound: return .notFound
        case .limited, .failed: return .failed
        }
    }

    struct Hit: Identifiable {
        enum Kind { case exact, idPrefix, name }
        let profile: DirectoryProfile
        let kind: Kind
        var id: UUID { profile.id }
    }

    /// v94 C:ID ぴったり(いつでも)・ ID の 前方一致(2文字 から ・ 6人)・ 名前の 前方一致(8人)。
    /// 前方一致と 名前は 「名前で 見つかる」が オンの 人 だけ。ブロックした 人(blocked)は 出さない
    static func searchUsers(_ raw: String, blocked: Set<String> = [], myRecordName: String? = nil) async -> [Hit] {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        if LattagFriends.on { return await apiLookup(q).map { Hit(profile: $0, kind: .exact) } }      // @ID の 完全一致だけ
        var out: [Hit] = []
        var seen = Set<UUID>()
        func keep(_ p: DirectoryProfile) -> Bool {
            if let rn = p.cloudKitUserRecordName, blocked.contains(rn) || rn == myRecordName { return false }
            return seen.insert(p.id).inserted
        }
        let isIDLike = q.hasPrefix("@") || q.unicodeScalars.allSatisfy { $0.isASCII }
        if isIDLike {
            let h = HandleRules.normalize(q)
            if h.count >= 1 {
                let exact = await search(usernamePrefix: h).filter { $0.username == h }
                for p in exact where keep(p) { out.append(Hit(profile: p, kind: .exact)) }
                if h.count >= 2 {
                    let pre = await search(usernamePrefix: h).filter { $0.username != h && $0.discoverable }
                    for p in pre.prefix(6) where keep(p) { out.append(Hit(profile: p, kind: .idPrefix)) }
                }
            }
        } else {
            let key = DirectoryNameKey.make(q)
            let predicate = NSPredicate(format: "nameSearch BEGINSWITH %@", key)
            let query = CKQuery(recordType: AppRecordType.userDirectory, predicate: predicate)
            if let (results, _) = try? await publicDatabase.records(matching: query, resultsLimit: 20) {
                for (_, r) in results { if case .success(let rec) = r, let p = directoryProfile(from: rec), p.discoverable, keep(p), out.count < 8 { out.append(Hit(profile: p, kind: .name)) } }
            }
        }
        return out
    }

    /// idを指定して、他人が公開しているプロフィール情報を取得する。
    /// 相手がまだ一度もpublish(_:)を呼んでいない(=旧バージョンのまま/未編集)場合はnil。
    static func fetchProfile(id: UUID) async -> DirectoryProfile? {
        let recordID = CKRecord.ID(recordName: "\(directoryRecordIDPrefix)\(id.uuidString)")
        guard let record = try? await publicDatabase.record(for: recordID) else { return nil }
        return directoryProfile(from: record)
    }

    /// v47:FriendのQR/リンク(later://friend?u=<recordName>)から、名前を引く。
    /// "cloudKitUserRecordName"にQUERYABLEのインデックスが必要(開発環境では初回save時に自動生成。
    /// 本番デプロイ時は要確認)。相手が未publishなら nil(つながる処理自体は recordName だけで進められる)。
    static func fetchProfile(cloudKitUserRecordName: String) async -> DirectoryProfile? {
        let predicate = NSPredicate(format: "cloudKitUserRecordName == %@", cloudKitUserRecordName)
        let query = CKQuery(recordType: AppRecordType.userDirectory, predicate: predicate)
        do {
            let (results, _) = try await publicDatabase.records(matching: query, resultsLimit: 1)
            for (_, result) in results {
                if case .success(let record) = result, let profile = directoryProfile(from: record) { return profile }
            }
            return nil
        } catch {
            print("UserDirectoryService: fetchProfile(cloudKitUserRecordName:) failed: \(error)")
            return nil
        }
    }
}


/// 名前の 検索キー:小文字 + カタカナ → ひらがな + 空白なし
enum DirectoryNameKey {
    static func make(_ name: String) -> String {
        let hira = name.applyingTransform(.hiraganaToKatakana, reverse: true) ?? name
        return hira.lowercased().filter { !$0.isWhitespace }
    }
}
