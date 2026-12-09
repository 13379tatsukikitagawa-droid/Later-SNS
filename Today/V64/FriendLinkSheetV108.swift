import SwiftUI

/// v108 §5-4:`/u/<ID>` を ひらいた 時の カード。申請 ボタン(相手から もう 申請が 来て いれば 承認)。自分の ID なら 自分の QR。
/// F-D-02:申請・承認は 共通の 部品(FriendActionButtonV165)。返事が 来て 受けられて から 表示を 変える ・ 失敗は そのまま + warn +「送れませんでした」
struct FriendLinkSheetV108: View {
    let handle: String
    let myName: String
    let myUsername: String
    var onShowMine: () -> Void = {}
    #if DEBUG
    /// 見本どり 用(本番は nil):さがさずに この 人を 出す。送る は サーバーへ 行かず 0.8秒 後に `-debugFriendAction ok` の 時 だけ 受けられる
    var debugSample: DebugSample? = nil
    struct DebugSample { var name: String; var incoming: Bool }
    #endif
    @Environment(\.dismiss) private var dismiss
    @State private var profile: UserDirectoryService.DirectoryProfile?
    @State private var incoming: FriendRequests.Request?
    @State private var toastCenter = LTToastCenter()
    @State private var state: Phase = .loading
    @State private var sendOutcome: FriendRequests.SendOutcome?   // 申請の 返事(おたがいに 申請 → すぐ 友だち)
    enum Phase { case loading, ready, sent, connected, missing, mine, failed }
    /// 段階79:相手から もう 申請が 来て いる(一覧を 読めなくても サーバーの 関係で わかる)→ ボタンは「承認」
    private var approves: Bool { incoming != nil || profile?.relation == "incoming" }

    /// 段階57:中身は /i/<コード> の シート(InviteLinkSheetV153)と 同じ LinkPersonCardV153(顔 ・ 名前 ・ @ID ・ 1行 ・ ライム 1つ ・ とじる)
    var body: some View {
        VStack(spacing: 10) {
            switch state {
            case .loading: LTSpinner().frame(height: 120)
            case .failed:                                                     // 段階79:つながらない 時は「見つからない」に しない(リンクを なくさない ・ もう一度)
                LinkSheetTextV153.title(LTCopy.inviteLinkFailed).padding(.top, 12)
                PrimaryButton(title: LTCopy.actionRetry) { Task { state = .loading; await load() } }.padding(.top, 14)
            case .missing:
                Image(systemName: "person.crop.circle.badge.questionmark").font(LTFont.fixed(40, weight: .regular)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
                LinkSheetTextV153.title(LTCopy.s57LinkMissing).padding(.top, 6)
                LinkSheetTextV153.line(LTCopy.s57LinkMissingSub)
            default:
                LinkPersonCardV153(name: profile?.name ?? handle, id: profile?.cloudKitUserRecordName ?? "", handle: handle,
                                   image: profile?.avatarData.flatMap(UIImage.init(data:)), line: howLine) { action }
            }
            LinkSheetTextV153.close { dismiss() }
        }
        .padding(.top, 22).padding(.horizontal, 24).padding(.bottom, 12).frame(maxWidth: .infinity)
        .preferredColorScheme(.dark)
        .friendActionNoticeHostV165(center: toastCenter)   // F-D-02:送れなかった 時の 1行(シートの 中)
        // F-G-08:知らせが 出て いる 間は その ぶん のばす(「とじる」を 押し出さない)・ 段階57:シートの 形は 共通の 1つ
        .ltSheet(extra: SheetFitsContent.bottomInset + (toastCenter.item == nil ? 0 : LTToastRules.slotHeight))
        .task { await load() }
    }

    /// 押すと どう なるか(/i/ と 同じ 1行)。自分 ・ 申請中 ・ 友だち は 出さない
    private var howLine: String? {
        switch state {
        case .ready: return approves ? LTCopy.friendRequestReceived : InviteLinkRulesV170.how(story: true, name: profile?.name ?? handle)
        default: return nil
        }
    }

    @ViewBuilder private var action: some View {
        switch state {
        case .mine:
            PrimaryButton(title: LTCopy.s57LinkShowMine, systemImage: "qrcode") { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onShowMine() } }
        case .sent: PrimaryButton(title: LTCopy.actionRequested, kind: .gray, haptic: nil) {}.disabled(true)            // 申請中(F-Z-05 ・ 7.3)
        case .connected: PrimaryButton(title: LTCopy.wordFriend, kind: .gray, haptic: nil) {}.disabled(true)
        default:
            // 振動は 前の まま(押した 時 .pop ・ 成功は Haptics .success)。前に 2つめに 鳴って いた .click は なくした(2重に 鳴らさない)
            let title = approves ? LTCopy.actionApprove : LTCopy.actionRequest
            FriendActionButtonV165(title: title, pressHaptic: .pop, perform: { await send() },
                                   onSuccess: { state = FriendLinkSheetV108.phase(approved: incoming != nil, outcome: sendOutcome) },
                                   successHaptic: { if incoming == nil, sendOutcome == .friends { LTHaptics.play(.friend) } else { Haptics.play(.success) } }) { busy in
                Text(title).opacity(busy ? 0 : 1)
            }
            .buttonStyle(PrimaryButtonStyle(kind: .lime, haptic: nil))
        }
    }

    private func load() async {
        #if DEBUG
        if let s = debugSample {
            profile = .init(id: UUID(), name: s.name, username: handle, bio: "", avatarData: nil, cloudKitUserRecordName: "debug-\(handle)")
            if s.incoming { incoming = FriendRequests.Request(id: "debug-r", fromUserID: "debug-\(handle)", toUserID: "me", fromName: s.name, createdAt: Date(), fromUsername: handle) }
            state = .ready; return
        }
        #endif
        if HandleRules.normalize(myUsername) == handle { state = .mine; return }
        let hit: UserDirectoryService.DirectoryProfile?
        if LattagFriends.on {                                               // 段階79:つながらない ・ 回数の 上限は「見つからない」と 分ける(もう一度 で 読みなおす)
            switch await UserDirectoryService.searchOutcome(handle, myHandle: myUsername) {
            case .hits(let hits): hit = hits.first { $0.kind == .exact }?.profile
            case .mine: state = .mine; return
            case .failed: state = .failed; return
            case .notFound, .notID: hit = nil
            }
        } else {
            hit = await UserDirectoryService.searchUsers(handle).first { $0.kind == .exact }?.profile
        }
        guard let hit, let rn = hit.cloudKitUserRecordName else { state = .missing; return }
        profile = hit
        if hit.relation == "friend" { state = .connected; return }          // lattag-server:もう Friend
        if hit.relation == "requested" { state = .sent; return }            // 申請ずみ
        incoming = await FriendRequests.incoming().first { $0.fromUserID == rn }
        state = .ready
    }

    /// F-D-02:サーバーが 受けたら true(振動・表示・失敗の 1行は FriendActionButtonV165)
    private func send() async -> Bool {
        #if DEBUG
        if debugSample != nil {
            try? await Task.sleep(for: .seconds(0.8))
            return UserDefaults.standard.string(forKey: "debugFriendAction") == "ok"
        }
        #endif
        guard let p = profile, let rn = p.cloudKitUserRecordName else { return false }
        if let r = incoming { return await FriendRequests.respond(to: r, accept: true, myName: myName) }
        sendOutcome = await FriendRequests.sendOutcome(to: rn, toName: p.name, myName: myName, myUsername: myUsername)
        return sendOutcome != nil
    }

    /// 送れた あとの 表示:承認 ・ おたがいに 申請(friends)= 友だち ・ それ以外 = 申請中
    static func phase(approved: Bool, outcome: FriendRequests.SendOutcome?) -> Phase {
        approved || outcome == .friends ? .connected : .sent
    }
}
