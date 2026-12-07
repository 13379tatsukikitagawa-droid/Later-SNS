import SwiftUI
import PhotosUI
import Photos
import SwiftData

// 段階22:古い Trip を つくる 画面(TripNewV83View ・ DEBUG の `trip` だけ)は 消した。今は TripNewV143。
// のこりは TripNewV143 が 使う 下書き(TripDraft)と 保存の しくみ(TripCreator)だけ。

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
    struct Made { let name: String; let key: String; let link: String; var groupID: UUID? = nil }
    enum Result { case success(Made), failure(String) }

    @MainActor static func create(draft: TripDraft, cover: UIImage?, friends: [GroupCreateFriend], context: ModelContext, user: UserProfile?) async -> Result {
        guard let user else { return .failure("自分の プロフィールが まだ 読めていません") }
        guard let cloud = CloudKitManager.current else { return .failure("iCloud に まだ つながっていません") }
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
        var link = await NewGroupFlowView.makeLink(for: group, context: context)
        if link == nil { try? await Task.sleep(for: .seconds(1)); link = await NewGroupFlowView.makeLink(for: group, context: context) }
        guard let link else { return .failure(NewGroupFlowView.lastLinkFailureReason ?? "リンクを つくれませんでした") }
        let share = InviteConfig.shareURL(from: link) ?? link
        let key = (try? await GroupInviteService.passphrase(for: group, context: context)) ?? ""
        if !draft.invited.isEmpty, FriendCloud.cardsAvailable {
            let ok = await FriendCloud.sendInvites(to: Array(draft.invited), groupName: group.name, memberCount: group.members.count, shareURL: link, myName: user.name)
            if ok { GroupInviteSentStore.add(Array(draft.invited), to: group.id) }
        }
        return .success(Made(name: name, key: key, link: share.absoluteString, groupID: group.id))
    }
}



// MARK: - 候補(あとで サーバーから 季節で 変えられる ように ここに まとめる)

