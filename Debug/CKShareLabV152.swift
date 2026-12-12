#if DEBUG
import SwiftUI
internal import Combine
import CloudKit
import UIKit

// ★ 2台の 実機(または 実機 + シミュレーター)で CKShare の 権限を 確かめる 小さな プロトタイプ(DEBUG だけ・Release には 入らない)。
// 調べること:
//   1. userRecordID で 参加者を 足せるか(`CKFetchShareParticipantsOperation` に userRecordID の LookupInfo)
//   2. 公開権限を .readWrite → .none に かえても 今の メンバーが 残るか
//   3. .none に した あと、古い リンクで 入れなく なるか
// ・使うのは 専用の ゾーン「ShareLab-xxxx」と、既に ある 記録の 型 LaterGroup の 1件だけ。**スキーマは 変えない**(Development 環境の 試験データ)。終わったら「ゾーンを 消す」。
// ・起動:Xcode の スキームの Arguments に `-debugRoute cksharelab` を 足して Run(2台 とも 同じ ビルド = Development)。手順は docs/ck-share-lab.md
// ・Trip の 本物の データには さわらない。AppDelegate の 共有の 受けいれ(LaterApp)とも 別の 経路(この 画面の 中で CKAcceptSharesOperation を 呼ぶ)

@MainActor
final class CKShareLabModel: ObservableObject {
    @Published var log: [String] = []
    @Published var shareURL = ""
    @Published var inputURL = ""
    @Published var inputRecordName = ""
    @Published var inputEmail = ""
    @Published var myRecordName = "(未取得)"

    private let container = CKContainer(identifier: CloudKitManager.containerIdentifier)
    private var privateDB: CKDatabase { container.privateCloudDatabase }
    private var sharedDB: CKDatabase { container.sharedCloudDatabase }
    private var zoneID: CKRecordZone.ID? {
        get { UserDefaults.standard.string(forKey: "cksharelab.zone").map { CKRecordZone.ID(zoneName: $0, ownerName: CKCurrentUserDefaultName) } }
        set { UserDefaults.standard.set(newValue?.zoneName, forKey: "cksharelab.zone") }
    }
    private var rootID: CKRecord.ID? { zoneID.map { CKRecord.ID(recordName: "labroot", zoneID: $0) } }
    private var joinedMeta: CKShare.Metadata?

    func say(_ s: String) { log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(s)", at: 0); print("[CKShareLab] \(s)") }

    // 共通
    func loadMe() async {
        do { myRecordName = try await container.userRecordID().recordName; say("私の userRecordName = \(myRecordName)") }
        catch { say("userRecordID 失敗:\(error.localizedDescription)(iCloud に サインイン してる?)") }
    }

    // ---- 持ち主(A)----
    func makeShare() async {
        let zone = CKRecordZone.ID(zoneName: "ShareLab-\(UUID().uuidString.prefix(6))", ownerName: CKCurrentUserDefaultName)
        do {
            _ = try await privateDB.modifyRecordZones(saving: [CKRecordZone(zoneID: zone)], deleting: [])
            let root = CKRecord(recordType: "LaterGroup", recordID: CKRecord.ID(recordName: "labroot", zoneID: zone))
            root["name"] = "ShareLab"
            let share = CKShare(rootRecord: root)
            share.publicPermission = .readWrite                         // いまの Trip と 同じ
            share[CKShare.SystemFieldKey.title] = "ShareLab"
            let (results, _) = try await privateDB.modifyRecords(saving: [root, share], deleting: [])
            for (_, r) in results { if case .failure(let e) = r { say("保存 失敗:\(e)"); return } }
            zoneID = zone
            let saved = try await privateDB.record(for: share.recordID) as? CKShare
            shareURL = saved?.url?.absoluteString ?? "(URL なし)"
            say("① 共有を 作った(publicPermission = .readWrite)。URL を B に 送る:\(shareURL)")
        } catch { say("共有を 作れない:\(error)") }
    }

    private func fetchMyShare() async throws -> CKShare {
        guard let rootID else { throw NSError(domain: "lab", code: 1, userInfo: [NSLocalizedDescriptionKey: "先に 共有を 作る"]) }
        let root = try await privateDB.record(for: rootID)
        guard let ref = root.share, let share = try await privateDB.record(for: ref.recordID) as? CKShare else { throw NSError(domain: "lab", code: 2, userInfo: [NSLocalizedDescriptionKey: "CKShare が ない"]) }
        return share
    }

    func setPermission(_ p: CKShare.ParticipantPermission, name: String) async {
        do {
            let share = try await fetchMyShare()
            share.publicPermission = p
            let (results, _) = try await privateDB.modifyRecords(saving: [share], deleting: [], savePolicy: .ifServerRecordUnchanged)
            for (_, r) in results { if case .failure(let e) = r { say("権限の 変更 失敗:\(e)"); return } }
            say("② publicPermission を \(name) に かえた")
            await refreshParticipants()
        } catch { say("権限の 変更 失敗:\(error)") }
    }

    func refreshParticipants() async {
        do {
            let share = try await fetchMyShare()
            say("publicPermission = \(share.publicPermission.rawValue)(0 unknown / 1 none / 2 readOnly / 3 readWrite)")
            for p in share.participants {
                let id = p.userIdentity.userRecordID?.recordName ?? "(なし)"
                say("  参加者 role=\(p.role.rawValue) 状態=\(p.acceptanceStatus.rawValue)(1 pending / 2 accepted / 3 removed) 権限=\(p.permission.rawValue) userRecordName=\(id)")
            }
        } catch { say("参加者の 取得 失敗:\(error)") }
    }

    /// 1. 参加者を 足す(userRecordID で。入らなければ メールで ためす)
    func addParticipant(byRecordName name: String?, email: String?) async {
        do {
            let share = try await fetchMyShare()
            let info: CKUserIdentity.LookupInfo
            if let name, !name.isEmpty { info = CKUserIdentity.LookupInfo(userRecordID: CKRecord.ID(recordName: name)) }
            else if let email, !email.isEmpty { info = CKUserIdentity.LookupInfo(emailAddress: email) }
            else { say("userRecordName か メールを 入れて"); return }
            let participants: [CKShare.Participant] = try await withCheckedThrowingContinuation { cont in
                var found: [CKShare.Participant] = []
                let op = CKFetchShareParticipantsOperation(userIdentityLookupInfos: [info])
                op.perShareParticipantResultBlock = { _, result in if case .success(let p) = result { found.append(p) } }
                op.fetchShareParticipantsResultBlock = { result in
                    switch result { case .success: cont.resume(returning: found); case .failure(let e): cont.resume(throwing: e) }
                }
                container.add(op)
            }
            guard let p = participants.first else { say("③ 参加者が 見つからない(lookup は 通ったが 0件)"); return }
            say("lookup 成功:状態=\(p.acceptanceStatus.rawValue) userRecordName=\(p.userIdentity.userRecordID?.recordName ?? "なし")")
            p.permission = .readWrite
            share.addParticipant(p)
            let (results, _) = try await privateDB.modifyRecords(saving: [share], deleting: [], savePolicy: .ifServerRecordUnchanged)
            for (_, r) in results { if case .failure(let e) = r { say("参加者を 足す 保存 失敗:\(e)"); return } }
            say("③ 参加者を 足した(あとは B が URL を 受けいれる)")
            await refreshParticipants()
        } catch { say("③ 参加者を 足せない:\(error)") }
    }

    func deleteZone() async {
        guard let zoneID else { return }
        do { _ = try await privateDB.modifyRecordZones(saving: [], deleting: [zoneID]); self.zoneID = nil; shareURL = ""; say("ゾーンを 消した") }
        catch { say("ゾーンを 消せない:\(error)") }
    }

    // ---- 入る 側(B)----
    func accept() async {
        guard let url = URL(string: inputURL.trimmingCharacters(in: .whitespacesAndNewlines)) else { say("URL が 正しくない"); return }
        do {
            let meta: CKShare.Metadata = try await withCheckedThrowingContinuation { cont in
                var got: CKShare.Metadata?
                let op = CKFetchShareMetadataOperation(shareURLs: [url])
                op.shouldFetchRootRecord = false
                op.perShareMetadataResultBlock = { _, result in if case .success(let m) = result { got = m } }
                op.fetchShareMetadataResultBlock = { result in
                    switch result { case .success: if let got { cont.resume(returning: got) } else { cont.resume(throwing: NSError(domain: "lab", code: 3, userInfo: [NSLocalizedDescriptionKey: "metadata が 空"])) }
                    case .failure(let e): cont.resume(throwing: e) }
                }
                container.add(op)
            }
            say("metadata:participantStatus=\(meta.participantStatus.rawValue) permission=\(meta.participantPermission.rawValue) publicPermission=\(meta.share.publicPermission.rawValue)")
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                let op = CKAcceptSharesOperation(shareMetadatas: [meta])
                op.perShareResultBlock = { _, result in if case .failure(let e) = result { cont.resume(throwing: e); op.cancel() } }
                op.acceptSharesResultBlock = { result in if case .failure(let e) = result { cont.resume(throwing: e) } else { cont.resume(returning: ()) } }
                container.add(op)
            }
            joinedMeta = meta
            say("④ 受けいれた(参加できた)")
            await readRoot()
        } catch { say("④ 受けいれ 失敗(入れない):\(error)") }
    }

    func readRoot() async {
        guard let id = joinedMeta?.hierarchicalRootRecordID ?? joinedMeta?.rootRecordID else { say("まだ 参加して いない"); return }
        do { let r = try await sharedDB.record(for: id); say("共有の 中身を 読めた:name=\(r["name"] as? String ?? "?")") }
        catch { say("共有の 中身を 読めない:\(error)") }
    }

    func leave() async {
        guard let zone = joinedMeta?.rootRecordID.zoneID else { say("参加して いない"); return }
        do { _ = try await sharedDB.modifyRecordZones(saving: [], deleting: [zone]); joinedMeta = nil; say("⑤ 抜けた(この ゾーンの 共有を 手ばなした)") }
        catch { say("抜けられない:\(error)") }
    }
}

struct CKShareLabView: View {
    @StateObject private var m = CKShareLabModel()
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("CKShare ラボ(DEBUG)").font(.title2.bold())
                Text("私: \(m.myRecordName)").font(.footnote.monospaced()).textSelection(.enabled)
                Group {
                    Text("持ち主(A)").font(.headline)
                    btn("1 共有を 作る(.readWrite)") { await m.makeShare() }
                    if !m.shareURL.isEmpty {
                        Text(m.shareURL).font(.caption2.monospaced()).textSelection(.enabled)
                        Button("URL を コピー") { UIPasteboard.general.string = m.shareURL }
                    }
                    btn("参加者を 見る") { await m.refreshParticipants() }
                    btn("2 公開権限を .none に") { await m.setPermission(.none, name: ".none") }
                    btn("(戻す)公開権限を .readWrite に") { await m.setPermission(.readWrite, name: ".readWrite") }
                    TextField("B の userRecordName", text: $m.inputRecordName).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                    TextField("(だめなら)B の Apple ID メール", text: $m.inputEmail).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                    btn("3 B を 参加者に 足す") { await m.addParticipant(byRecordName: m.inputRecordName, email: m.inputEmail) }
                    btn("ゾーンを 消す(あとかたづけ)") { await m.deleteZone() }
                }
                Divider()
                Group {
                    Text("入る 人(B)").font(.headline)
                    TextField("A の 共有 URL", text: $m.inputURL).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                    btn("4 URL で 参加する") { await m.accept() }
                    btn("中身を 読む") { await m.readRoot() }
                    btn("5 抜ける") { await m.leave() }
                }
                Divider()
                Button("ログを コピー") { UIPasteboard.general.string = m.log.reversed().joined(separator: "\n") }
                ForEach(Array(m.log.enumerated()), id: \.offset) { _, l in Text(l).font(.caption.monospaced()).textSelection(.enabled) }
            }.padding(16)
        }
        .background(Color(white: 0.08)).preferredColorScheme(.dark)
        .task { await m.loadMe() }
    }
    private func btn(_ t: String, _ f: @escaping () async -> Void) -> some View {
        Button { Task { await f() } } label: { Text(t).frame(maxWidth: .infinity).padding(10).background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10)) }
    }
}
#endif
