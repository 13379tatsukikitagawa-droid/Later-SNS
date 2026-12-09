import SwiftUI
import PhotosUI
import Photos
import SwiftData

// 段階22:古い Trip を つくる 画面(TripNewV83View ・ DEBUG の `trip` だけ)は 消した。今は TripNewV143。
// のこりは TripNewV143 が 使う 下書き(TripDraft)と 保存の しくみ(TripCreator)だけ。
// 段階60:古い グループの 作成 / 設定の 画面(NewGroupFlowView)も 消した。そこに あった 招待リンク ・ 招待の 記録 ・ 友だちの 形は ここへ。

struct TripDraft: Equatable {
    var name = ""
    var start = Date()
    var end = Calendar.current.date(byAdding: .day, value: 2, to: Date()) ?? Date()
    var invited: Set<String> = []
    var coverIndex = 0
    var days: Int { max(1, (Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: start), to: Calendar.current.startOfDay(for: end)).day ?? 0) + 1) }
}

// MARK: - 作る(LaterGroup + 共有)

enum TripCreator {
    struct Made { let name: String; let key: String; let link: String; var groupID: UUID? = nil; var invitesFailed = false }   // 段階80:えらんだ 友だちに 送れなかった
    enum Result { case success(Made), failure(String) }

    @MainActor static func create(draft: TripDraft, cover: UIImage?, friends: [GroupCreateFriend], context: ModelContext, user: UserProfile?) async -> Result {
        guard let user else { return .failure(String(localized: "自分のプロフィールがまだ読めていません")) }
        guard let cloud = CloudKitManager.current else { return .failure(String(localized: "iCloudにまだつながっていません")) }
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        let group = LaterGroup(name: name, host: user, autoGenerateMission: false, isPrivate: true)
        group.memberLimit = GroupMembershipPolicy.maxMembersPerGroup
        group.colorIndex = GroupPalette.index(forName: name)
        group.faceStyle = GroupFaceStyle.aura
        group.showsInitial = true
        // v110:日にちと 色(作った 順に pink → sky → sun → lime)
        let cal = Calendar.current
        group.tripStart = cal.startOfDay(for: draft.start)
        group.tripEnd = cal.startOfDay(for: draft.end)
        group.tripColor = TripHubRules.nextColor(existing: (try? context.fetch(FetchDescriptor<LaterGroup>())) ?? [])
        if let data = cover?.jpegData(compressionQuality: 0.8) { group.iconImageData = data }
        group.joinedAt = Date()
        _ = group.addMember(user)
        context.insert(group)
        let service = GroupSharingService(container: cloud.container, modelContext: context, cloudKitManager: cloud)
        do { try await service.createGroup(group, hostProfile: user) }
        catch GroupSharingError.quotaExceeded(groupCreatedWithoutImages: true) { }
        catch {
            context.delete(group); try? context.save()
            return .failure(GroupCreateFailureText.reason(for: error))
        }
        var link = await makeLink(for: group, context: context)
        if link == nil { try? await Task.sleep(for: .seconds(1)); link = await makeLink(for: group, context: context) }
        guard let link else { return .failure(lastLinkFailureReason ?? String(localized: "リンクをつくれませんでした")) }
        let share = InviteConfig.shareURL(from: link) ?? link
        let key = (try? await GroupInviteService.passphrase(for: group, context: context)) ?? ""
        // 段階80:えらんだ 人へ 招待。サーバーの 友だち(uid)は Worker(KEY を 登録 した あと)・ CloudKit の 人は 招待カード
        let picked = TripFriendInviteRulesS80.split(invited: draft.invited, friends: friends)
        var invitesFailed = false
        if !picked.server.isEmpty {
            let sent = TripInviteAPI.enabled ? await TripInviteAPI.sendToFriends(tripID: SocialClient.tripID(group), uids: picked.server) : nil
            invitesFailed = TripFriendInviteRulesS80.failed(requested: picked.server, sent: sent)
        }
        if !picked.cloud.isEmpty, FriendCloud.cardsAvailable {
            let ok = await FriendCloud.sendInvites(to: picked.cloud, groupName: group.name, memberCount: group.members.count, shareURL: link, myName: user.name)
            if ok { GroupInviteSentStore.add(picked.cloud, to: group.id) } else { invitesFailed = true }
        }
        return .success(Made(name: name, key: key, link: share.absoluteString, groupID: group.id, invitesFailed: invitesFailed))
    }

    /// 最後に リンクを つくれなかった 理由(リンクの画面に 出す)
    @MainActor static var lastLinkFailureReason: String?

    /// 招待リンクを つくる。失敗は 黙らせない(開発用の詳細を のこす)
    @MainActor static func makeLink(for group: LaterGroup, context: ModelContext) async -> URL? {
        lastLinkFailureReason = nil
        do {
            return try await GroupInviteService.link(for: group, context: context)
        } catch {
            CloudDiagnostics.record("招待リンクをつくる", CloudDiagnostics.report(error) + "\n(\(String(describing: error)))")
            lastLinkFailureReason = GroupCreateFailureText.reason(for: error)
            return nil
        }
    }
}

/// Friendを えらんで 送った 招待カード(端末の中だけ。ホームの「招待中 N人」に 使う)。
/// 本人が「入る」を 押して メンバーに なるまでは、数に 入れない
enum GroupInviteSentStore {
    private static let key = "groupInviteSent.v1"

    static func ids(for groupID: UUID, defaults: UserDefaults = .standard) -> [String] {
        (defaults.dictionary(forKey: key) as? [String: [String]])?[groupID.uuidString] ?? []
    }

    static func add(_ ids: [String], to groupID: UUID, defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: key) as? [String: [String]] ?? [:]
        var list = all[groupID.uuidString] ?? []
        for id in ids where !list.contains(id) { list.append(id) }
        all[groupID.uuidString] = list
        defaults.set(all, forKey: key)
    }

    /// まだ 入っていない 招待の 数(招待中)。だれも 招待して いなければ 0
    static func pendingCount(for group: LaterGroup, defaults: UserDefaults = .standard) -> Int {
        let joined = Set(group.members.compactMap(\.cloudKitUserRecordName))
        return ids(for: group.id, defaults: defaults).filter { !joined.contains($0) }.count
    }
}

/// Trip を つくる 時に えらべる 友だち。id は CloudKit の ユーザー名(招待カードの あて先)か、
/// 段階80:サーバーの 友だちの uid(`viaServer` ・ Worker の Trip の 招待の あて先)
struct GroupCreateFriend: Identifiable, Equatable {
    let id: String
    let name: String
    let avatarData: Data?
    let seed: UUID
    /// 段階80:サーバーの 友だちの アイコン(FeedImageCache の 読みおわった 物)
    var avatar: UIImage? = nil
    var viaServer = false

    var initial: String { String(name.trimmingCharacters(in: .whitespaces).prefix(1)) }
    var colors: [Color] { LayerAvatar.colors(seed) }
}
