import CloudKit
import Foundation

/// Mondo(v110 で なくした)の のこり:前に 公開した 自分の 写真(Public DB の MondoPhoto)を 消す ことだけ。
///
/// 公開 ・ 取得 ・ 通報 ・ ブロック ・ 画像の キャッシュは もう ない。データは 消さない 方針だが、
/// 退会の とき(`AccountDeletionService`)と 自分の 写真を 消す とき(`YesterdayPostStore` の delete)は、
/// 前に 出した 自分の 1枚も 取り下げる(LaterTests/Stage31MondoCleanupTests が 見張る)。
@MainActor
final class MondoService {
    static let shared = MondoService()

    static let publicKey = "mondoPublic"

    /// 前の「Mondo に 出す」設定(退会の とき オフに もどす だけ。読む 画面は もう ない)
    static var isPublic: Bool {
        get { UserDefaults.standard.object(forKey: publicKey) as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: publicKey) }
    }

    private var database: CKDatabase {
        CKContainer(identifier: CloudKitManager.containerIdentifier).publicCloudDatabase
    }

    // MARK: - 取り下げ

    /// 公開した 自分の 分を、すべて 消す(退会の とき)
    func withdrawAll() async {
        let names = MondoLocalStore.published
        guard !names.isEmpty else { return }
        await withdraw(names)
    }

    func withdraw(_ recordNames: [String]) async {
        let ids = recordNames.map { CKRecord.ID(recordName: $0) }
        do {
            _ = try await database.modifyRecords(saving: [], deleting: ids)
            MondoLocalStore.removePublished(recordNames)
        } catch {
            // すでに 消えて いる ものは、記録から 外す
            if let ck = error as? CKError, ck.code == .partialFailure || ck.code == .unknownItem {
                MondoLocalStore.removePublished(recordNames)
            }
            print("[Mondo] 取り下げに失敗: \(error)")
        }
    }
}
