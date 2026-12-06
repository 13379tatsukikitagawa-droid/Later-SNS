import SwiftUI

// F-D-08(段階9):申請の 行は この 1つの 部品(お知らせ・Friends シート)。相手の プロフィールも 同じ 並びと 同じ「断る」の 動き。
//  右はしに ライムの［承認する］、その 左に 字の［断る］。
//  断る → 4秒 その場で「相手には知らされません」と［元にもどす］→ 取り消されなければ そこで はじめて サーバーへ 送る。
//  送れなかったら 行を もどして「送れませんでした」(warn)。承認は FriendActionButtonV165(返事の あとで 表示と 振動)。
//  共通の 友だちは 顔だけ(MutualFriendsV152・数は 出さない)(F-D-15)。

/// 断るの「元にもどす」の 間を 持つ。画面から 切りはなして テストする(LaterTests/Stage09RequestTests)
@MainActor @Observable
final class DeclineUndoV170 {
    /// もどせる 間(秒)
    static let window: TimeInterval = 4
    /// もどせる 間の 行
    private(set) var pending: Set<String> = []
    /// もどせる 間が すぎて 送って いる 行(もう もどせない)
    private(set) var sending: Set<String> = []
    private var tokens: [String: UUID] = [:]
    /// 待ち(本番は Task.sleep。テストで 差しかえる)
    @ObservationIgnored var wait: (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }

    /// 断る(のこり 4秒 は もどせる)。返り値:nil = もどした / 2回目 ・ true = 送れた ・ false = 送れなかった
    @discardableResult
    func decline(_ id: String, send: () async -> Bool) async -> Bool? {
        guard !isDeclining(id) else { return nil }
        let token = UUID()
        tokens[id] = token
        pending.insert(id)
        await wait(Self.window)
        guard tokens[id] == token, pending.contains(id) else { return nil }      // もどされた
        pending.remove(id); sending.insert(id)
        let ok = await send()
        sending.remove(id); tokens[id] = nil
        return ok
    }

    /// 元にもどす(送る 前だけ)。もどせたら true
    @discardableResult
    func undo(_ id: String) -> Bool {
        guard pending.contains(id) else { return false }
        pending.remove(id); tokens[id] = nil
        return true
    }

    func isDeclining(_ id: String) -> Bool { pending.contains(id) || sending.contains(id) }
    func canUndo(_ id: String) -> Bool { pending.contains(id) }
}

/// 申請の 行(1つの 部品)
struct FriendRequestRowV170: View {
    let id: String
    let name: String
    /// @ID(@ は つけない。空なら 出さない)
    var handle: String = ""
    /// 「申請・3h」など(空なら 出さない)
    var sub: String = ""
    var avatar: UIImage? = nil
    var mutual: [MutualFriendsV152.Face] = []
    var avatarSize: CGFloat = 44
    /// 友だちに なった あと(お知らせは 1秒ほど のこして 履歴へ)
    var done = false
    /// 承認を 送る(サーバーが 受けたら true)
    let approve: () async -> Bool
    var onApproved: () -> Void = {}
    /// 断るを 送る(もどせる 間の あと。受けたら true)
    let decline: () async -> Bool
    var onDeclined: () -> Void = {}
    /// 行を 押した 時(プロフィール)。nil = 押せない
    var onOpenProfile: (() -> Void)? = nil
    /// 承認の 返事を 待つ 間 true(呼ぶ 側で プロフィールを ひらく を 止める)
    var onBusyChange: (Bool) -> Void = { _ in }

    @State private var undo = DeclineUndoV170()
    @State private var approving = false
    @Environment(\.ltToast) private var toast

    private var declining: Bool { undo.isDeclining(id) }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 12) {
                RequestAvatarV152(name: name, id: id, image: avatar, size: avatarSize)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if declining {
                        Text(LTCopy.friendRequestDeclineNote).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    } else if done {
                        Text(LTCopy.friendBecameShort).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.lime).lineLimit(1)
                    } else {
                        if !handle.isEmpty { Text("@\(handle)").font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2).lineLimit(1) }
                        if !sub.isEmpty { Text(sub).font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2).lineLimit(1) }
                        MutualFriendsV152(faces: mutual).padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .opacity(declining ? 0.6 : 1)
            .contentShape(Rectangle())
            .onTapGesture { if let onOpenProfile, !declining, !approving, !done { LTHaptics.play(.tap); onOpenProfile() } }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(onOpenProfile == nil || declining || done ? [] : .isButton)
            trailing
        }
        .animation(.easeOut(duration: 0.2), value: declining)
    }

    @ViewBuilder private var trailing: some View {
        if done {
            Image(systemName: "checkmark").font(.system(size: 15, weight: .black)).foregroundStyle(LTColor.limeInk)
                .frame(width: 40, height: 40).background(LTColor.lime, in: Circle())
                .transition(.scale(scale: 0.3).combined(with: .opacity))
                .accessibilityHidden(true)
        } else if declining {
            Button {
                if undo.undo(id) { LTHaptics.play(.tap) }
            } label: {
                Text(LTCopy.actionUndo).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(LTColor.surface2, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(HVPress(scale: 0.95))
            .disabled(!undo.canUndo(id))
            .accessibilityHint(LTCopy.friendRequestDeclineNote)
        } else {
            HStack(spacing: 4) {
                Button {
                    guard !approving else { return }                     // 承認の 返事を 待つ 間は 断らない(承認と 断るを 両方 送らない)
                    LTHaptics.play(.tap)
                    UIAccessibility.post(notification: .announcement, argument: LTCopy.friendRequestDeclineUndoA11y(name: name))
                    Task {
                        guard let ok = await undo.decline(id, send: decline) else { return }
                        if ok { onDeclined() }
                        else { Haptics.play(.warn); toast(FriendActionV165.failedText, kind: .error) }      // 行は もどる(元のまま)
                    }
                } label: {
                    Text(LTCopy.actionDecline).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(approving)
                .accessibilityLabel(LTCopy.friendRequestDeclineA11y(name: name))
                .accessibilityHint(LTCopy.friendRequestDeclineNote)
                // 振動は 押した 時 なし ・ 友だちに なれたら .friend(返事の あと 1回)
                FriendActionButtonV165(title: LTCopy.actionApprove, perform: approve, onSuccess: onApproved,
                                       successHaptic: { LTHaptics.play(.friend) },
                                       onBusyChange: { approving = $0; onBusyChange($0) }) { busy in
                    Text(LTCopy.actionApprove).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                        .lineLimit(1).fixedSize().opacity(busy ? 0 : 1)
                        .padding(.horizontal, 16).frame(minWidth: 64, minHeight: 44)
                        .background(LTColor.lime, in: Capsule())
                }
                .buttonStyle(HVPress(scale: 0.95))
            }
        }
    }
}

extension MutualFriendsV152.Face {
    /// F-D-15:サーバーの 共通の 友だち → 顔。アイコンは 読みおわって いる 物だけ(なければ 頭文字 + 人の 色)
    @MainActor static func from(_ p: RosterCache.Person) -> Self {
        .init(id: p.uid, name: p.name, avatar: p.avatarUrl.flatMap { _ in FeedImageCache.cached(FriendFeedStore.avatarKey(p)) })
    }
}
