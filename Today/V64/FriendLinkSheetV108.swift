import SwiftUI

/// v108 §5-4:`/u/<ID>` を ひらいた 時の 人の ページ(S118I:全画面 ・ PersonPageS118)。申請 ボタン(相手から もう 申請が 来て いれば 承認)。自分の ID なら 自分の QR。
/// F-D-02:申請・承認は 共通の 部品(FriendActionButtonV165)。返事が 来て 受けられて から 表示を 変える ・ 失敗は そのまま + warn +「送れませんでした」
struct FriendLinkSheetV108: View {
    let handle: String
    let myName: String
    let myUsername: String
    var onShowMine: () -> Void = {}
    #if DEBUG
    /// 見本どり 用(本番は nil):さがさずに この 人を 出す。送る は サーバーへ 行かず 0.8秒 後に `-debugFriendAction ok` の 時 だけ 受けられる
    var debugSample: DebugSample? = nil
    /// relation:nil = ふつう ・ "friend" / "requested" / "me" / "missing" / "failed" / "loading" ・ photo = 顔の 写真 ・ mutual = 共通の 友だちの 名前
    struct DebugSample { var name: String; var incoming: Bool; var relation: String? = nil; var photo = true; var mutual: [String] = [] }
    #endif
    @Environment(\.dismiss) private var dismiss
    @State private var profile: UserDirectoryService.DirectoryProfile?
    @State private var incoming: FriendRequests.Request?
    @State private var toastCenter = LTToastCenter()
    @State private var state: Phase = .loading
    @State private var sendOutcome: FriendRequests.SendOutcome?   // 申請の 返事(おたがいに 申請 → すぐ 友だち)
    enum Phase: Equatable { case loading, ready, sent, connected, missing, mine, failed }
    /// 段階79:相手から もう 申請が 来て いる(一覧を 読めなくても サーバーの 関係で わかる)→ ボタンは「承認」
    private var approves: Bool { incoming != nil || profile?.relation == "incoming" }

    /// S118I:前の 中身の 高さの カードを やめ、全画面の 人の ページ(QR ・ /i/<コード> と 同じ PersonPageS118)
    var body: some View {
        Group {
            switch state {
            case .loading:
                PersonPageShellS118(onClose: { dismiss() }) { LTSpinner() }
            case .failed:                                                     // 段階79:つながらない 時は「見つからない」に しない(リンクを なくさない ・ もう一度)
                PersonPageShellS118(onClose: { dismiss() }) {
                    LinkSheetTextV153.title(LTCopy.inviteLinkFailed)
                    PrimaryButton(title: LTCopy.actionRetry, size: .hero) { Task { state = .loading; await load() } }.padding(.top, 8)
                }
            case .missing:
                PersonPageShellS118(onClose: { dismiss() }) {
                    Image(systemName: "person.crop.circle.badge.questionmark").font(LTFont.fixed(48, weight: .regular)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
                    LinkSheetTextV153.title(LTCopy.s57LinkMissing).padding(.top, 4)
                    LinkSheetTextV153.line(LTCopy.s57LinkMissingSub)
                }
            default:
                PersonPageS118(name: profile?.name ?? (state == .mine ? myName : handle), handle: handle, avatarKey: profile?.cloudKitUserRecordName ?? "",
                               image: profile?.avatarData.flatMap(UIImage.init(data:)), mutualNames: mutualNames, line: howLine, onClose: { dismiss() }) { action }
            }
        }
        .preferredColorScheme(.dark)
        .friendActionNoticeHostV165(center: toastCenter)   // F-D-02:送れなかった 時の 1行(ページの 中)
        .task { await load() }
    }

    /// 段階79:相手から もう 申請が 来て いる(一覧を 読めなくても サーバーの 関係で わかる)
    private var relation: PersonPageRulesS118.Relation {
        switch state {
        case .mine: return .mine
        case .sent: return .requested
        case .connected: return .friend
        default: return approves ? .incoming : .none
        }
    }

    /// 共通の 友だち(来た 申請に ある 時 だけ ・ 名前 2人 まで)
    private var mutualNames: [String] {
        #if DEBUG
        if let m = debugSample?.mutual, !m.isEmpty { return m }
        #endif
        if let m = incoming?.mutual, !m.isEmpty { return m.map(\.name) }
        return PersonPageRulesS118.cachedMutualNames(uid: profile?.cloudKitUserRecordName, handle: handle)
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
            PersonPagePrimaryS118(relation: .mine) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onShowMine() } }
        case .sent, .connected:
            PersonPagePrimaryS118(relation: relation)                                                         // 申請中 ・ 友だち(F-Z-05 ・ 7.3)
        default:
            // 振動は 前の まま(押した 時 .pop ・ 成功は Haptics .success)。前に 2つめに 鳴って いた .click は なくした(2重に 鳴らさない)
            let p = PersonPageRulesS118.primary(relation)
            FriendActionButtonV165(title: p.title, pressHaptic: .pop, perform: { await send() },
                                   onSuccess: { withAnimation(LTMotion.card) { state = FriendLinkSheetV108.phase(approved: incoming != nil, outcome: sendOutcome) } },
                                   successHaptic: { if incoming == nil, sendOutcome == .friends { LTHaptics.play(.friend) } else { Haptics.play(.success) } }) { busy in
                Label(p.title, systemImage: p.systemImage).opacity(busy ? 0 : 1)
            }
            .buttonStyle(PrimaryButtonStyle(kind: p.kind, size: .hero, haptic: nil))
            .accessibilityIdentifier("personPage.primary")
        }
    }

    private func load() async {
        #if DEBUG
        if let s = debugSample {
            switch s.relation {
            case "missing": state = .missing; return
            case "failed": state = .failed; return
            case "loading": return
            case "me": state = .mine; return
            default: break
            }
            profile = .init(id: UUID(), name: s.name, username: handle, bio: "", avatarData: s.photo ? SampleData.iconSample("d")?.jpegData(compressionQuality: 0.85) : nil, cloudKitUserRecordName: "debug-\(handle)")
            let mutual = s.mutual.enumerated().map { RosterCache.Person(uid: "debug-m\($0.offset)", handle: "", name: $0.element) }
            if s.incoming { incoming = FriendRequests.Request(id: "debug-r", fromUserID: "debug-\(handle)", toUserID: "me", fromName: s.name, createdAt: Date(), fromUsername: handle, mutual: mutual) }
            state = s.relation == "friend" ? .connected : (s.relation == "requested" ? .sent : .ready); return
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
