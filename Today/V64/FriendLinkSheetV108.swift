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
    enum Phase { case loading, ready, sent, connected, missing, mine }

    var body: some View {
        VStack(spacing: 14) {
            Capsule().fill(.white.opacity(0.2)).frame(width: 36, height: 4).padding(.top, 8)
            switch state {
            case .loading: ProgressView().tint(.white).padding(.vertical, 40)
            case .missing:
                Text("見つかりませんでした").font(Typo.ui(800, 17)).foregroundStyle(.white).padding(.top, 20)
                Text("リンクを もう一度 送って もらって ください").font(Typo.ui(500, 13)).foregroundStyle(HV.gray)
            default:
                let name = profile?.name ?? handle
                Text(String(name.prefix(1))).font(Typo.ui(800, 30)).foregroundStyle(HV.ink).frame(width: 84, height: 84).background(Color(hex: "61DD7A"), in: Circle()).padding(.top, 10)
                Text(name).font(Typo.ui(800, 20)).foregroundStyle(.white)
                Text("@\(handle)").font(Typo.ui(600, 14)).foregroundStyle(HV.gray)
                action
            }
            Button("とじる") { dismiss() }.font(Typo.ui(700, 14)).foregroundStyle(HV.gray).frame(height: 44)
        }
        .padding(.horizontal, 24).padding(.bottom, 16).frame(maxWidth: .infinity)
        .preferredColorScheme(.dark)
        .friendActionNoticeHostV165(center: toastCenter)   // F-D-02:送れなかった 時の 1行(シートの 中)
        // F-G-08:知らせが 出て いる 間は その ぶん のばす(「とじる」を 押し出さない)
        .sheetFitsContent(extra: SheetFitsContent.bottomInset + (toastCenter.item == nil ? 0 : LTToastRules.slotHeight), allowsLarge: false, background: Color(hex: "111113"))   // F-Z-19:中身から
        .task { await load() }
    }

    @ViewBuilder private var action: some View {
        switch state {
        case .mine:
            PopButton(title: "自分の QR を 見る", kind: .lime) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onShowMine() } }.padding(.top, 8)
        case .sent: pill(LTCopy.actionRequested, dim: true)                    // 申請中(F-Z-05 ・ 7.3)
        case .connected: pill(LTCopy.wordFriend, dim: true)
        default:
            // 振動は 前の まま(押した 時 .pop ・ 成功は Haptics .success)。前に 2つめに 鳴って いた .click は なくした(2重に 鳴らさない)
            let title = incoming != nil ? LTCopy.actionApprove : LTCopy.actionRequest
            FriendActionButtonV165(title: title, pressHaptic: .pop, perform: { await send() },
                                   onSuccess: { state = FriendLinkSheetV108.phase(approved: incoming != nil, outcome: sendOutcome) },
                                   successHaptic: { if incoming == nil, sendOutcome == .friends { LTHaptics.play(.friend) } else { Haptics.play(.success) } }) { busy in PopButtonLabel(title: title, busy: busy) }
                .buttonStyle(PopPressStyle()).frame(minHeight: 44).padding(.top, 8)
        }
    }

    private func pill(_ t: String, dim: Bool = false) -> some View {
        Text(t).font(Typo.ui(800, 16)).foregroundStyle(.white.opacity(0.7)).frame(maxWidth: .infinity).frame(height: 50)
            .background(PopColor.raised, in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 1)).padding(.top, 8)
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
        let hit = await UserDirectoryService.searchUsers(handle).first { $0.kind == .exact }?.profile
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
