import CloudKit
import Foundation
import SwiftData

/// アカウント削除(App Store審査ガイドライン5.1.1(v)対応)。既存の退出処理
/// (GroupSharingService.leaveGroup)を再利用し、参加中の全グループ(MEを含む)から
/// 退出/削除したのち、Public DBの自分に紐づくレコード(UserDirectory・World Later投稿)を
/// 削除し、最後にローカルのSwiftDataストアを全て消去する。
///
/// 「iCloudアカウント自体」やCloudKitコンテナに残る可能性のあるゴミデータ(例:
/// 既に他メンバーへ配信済みのCKShare参加者側の記録)まで含めた完全な抹消は
/// このアプリの権限では行えないが、Appから作成・公開した自分のデータについては
/// ここで削除できる範囲を全て削除する。
enum AccountDeletionService {
    enum DeletionError: Error {
        case notSignedIn
        case serverFailed      // lattag-server の アカウントを 消せなかった(つながらない など)。端末の データは まだ 消さない
    }

    /// 段階50:退会(Apple の 失効 → サーバー → Firebase の ユーザー → CloudKit と 端末)。順番は AccountDeletionFlowS50。
    /// 失敗は AccountDeletionFlowS50.Failure(どの 段で 止まったか)。端末の データは さいごの 段で だけ 消す
    /// tolerateRevokeFailure = 前の 回が Apple の 失効で 止まった(今回は 失効が だめでも 消す ・ AccountDeletionFlowS50.run)
    static func deleteAccount(modelContext: ModelContext, tolerateRevokeFailure: Bool = false) async throws {
        guard let cloudKitManager = CloudKitManager.current else { throw DeletionError.notSignedIn }
        let profiles = (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? []
        guard UserProfile.current(from: profiles) != nil else { throw DeletionError.notSignedIn }
        let uid = AgeGateS50.uid
        try await AccountDeletionFlowS50.run(AccountDeletionFlowS50.live(cloud: { try await deleteCloudAndLocal(modelContext: modelContext, cloudKitManager: cloudKitManager) }),
                                             tolerateRevokeFailure: tolerateRevokeFailure)
        AgeGateS50.clear(uid: uid)
    }

    /// CloudKit(グループ ・ 公開DB の 名簿と @ID)と 端末の データを 消す(サーバーの アカウントを 消した あと)
    private static func deleteCloudAndLocal(modelContext: ModelContext, cloudKitManager: CloudKitManager) async throws {
        let container = cloudKitManager.container
        let profiles = (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? []
        guard let user = UserProfile.current(from: profiles) else { throw DeletionError.notSignedIn }

        let sharingService = GroupSharingService(container: container, modelContext: modelContext, cloudKitManager: cloudKitManager)
        let groups = (try? modelContext.fetch(FetchDescriptor<LaterGroup>())) ?? []
        for group in groups where group.isMember(user) {
            let isHost = group.ckZoneOwnerName == cloudKitManager.currentUserRecordName
            try? await sharingService.leaveGroup(group, currentUser: user, isHost: isHost)
            modelContext.delete(group)
        }

        // Mondo に並んだ自分の写真を、すべて取り下げる(公開もオフに)。
        await MondoService.shared.withdrawAll()
        await MainActor.run { MondoService.isPublic = false }
        DailyOpenNotification.cancel()
        LastCallNotification.cancel()      // 段階7:1日ずつの ラストコールも 消す

        // Public DBの公開ディレクトリ(検索・QRプロフィール共有用)から自分を消す。
        let directoryRecordID = CKRecord.ID(recordName: "userdir_\(user.id.uuidString)")
        try? await container.publicCloudDatabase.deleteRecord(withID: directoryRecordID)
        // 段階50:公開DB の @ID(handle_<id>)も 消す(自分の もの だけ)
        await HandleService.deleteOwned(user.username, ownerKey: user.id.uuidString)

        // ローカルのSwiftDataストアを全て消去する。
        try? modelContext.delete(model: LaterPhoto.self)
        try? modelContext.delete(model: LaterGroup.self)
        try? modelContext.delete(model: PhotoVote.self)
        try? modelContext.delete(model: BlockedUser.self)
        try? modelContext.delete(model: ExposureDay.self)
        try? modelContext.delete(model: UserProfile.self)
        try? modelContext.save()
        // v99:はじめての 説明(Friends ・ Trip ・ Mondo)の 見た 記録を もどす
        await MainActor.run { IntroStore.resetAll() }
    }
}
