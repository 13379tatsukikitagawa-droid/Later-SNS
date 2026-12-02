import SwiftUI
import SwiftData
import UIKit

// v147 S6:Friend の プロフィール。頭は 大きな チェキ(ProfileHeroCardV147)+ @ID ・ タグ ・ 関係の 行。数(フォロー・Friend・ピン)は 出さない。
// 3つの 形:Friend(ピンの 舞台)/ Friend でない(ピンは 鍵・[申請])/ 申請が 来ている([承認]→ その 場で ピンが 現像)。
// 見本:design/v147/reference/FriendProfileView.swift 。今の データに ない 物(@ID・タグ・いっしょの Trip・Friend に なった 日)は 出さない。

struct FriendProfileActionsV147 {
    var request: (String) -> Void = { _ in }
    var cancelRequest: (String) -> Void = { _ in }
    var accept: (String) -> Void = { _ in }
    var unfriend: (String) -> Void = { _ in }
    var report: (String) -> Void = { _ in }
    var block: (String) -> Void = { _ in }
    /// v152:「けす」(申請を 消す。相手には 知らせない)
    var decline: (String) -> Void = { _ in }
    var openStory: (String) -> Void = { _ in }
}

struct FriendProfileV147View: View {
    let personID: String
    var hasNewStory = false                 // きのう のせた → 黄緑の 輪
    var hasPendingStory = false             // まだ → 点線
    var actions = FriendProfileActionsV147()
    var onClose: () -> Void

    @State private var store = PeopleStoreV147.shared
    @Namespace private var ns
    @State private var center = 0
    @State private var viewerIndex: Int?
    @State private var scrolled = false
    @State private var showMenu = false
    @State private var stageID = UUID()
    @State private var newAvatar = false
    @State private var showReport = false

    var body: some View {
        content.task(id: personID) { await ProfileLoaderV153.load(personID) }       // サーバーの Friend:プロフィールを 読んで 入れる(API モードだけ)
    }

    @ViewBuilder private var content: some View {
        if let p = store.person(personID) {
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        head(p)
                        relationLine(p).padding(.top, 14)
                        if !p.isFriend { requestButton(p).padding(.top, 18) }
                        SectionHeadV148(title: "Pinned", note: "Friendだけ")
                        pinsArea(p)
                    }
                    .padding(.top, 54).padding(.bottom, 84)
                }
                .scrollIndicators(.hidden)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 325 } action: { _, v in
                    withAnimation(.easeOut(duration: 0.25)) { scrolled = v }      // チェキの 名前が 上の フェードに 入ったら 上に @ID
                }
                topBar(p)
                if let i = viewerIndex, p.isFriend, !p.pins.isEmpty {
                    PinViewerV147(owner: p.id, pins: p.pins, index: Binding(get: { i }, set: { viewerIndex = $0 }), namespace: ns) { close(at: viewerIndex ?? 0) }.zIndex(10)
                }
            }
            .background(LTColor.bg.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showReport) { ReportSheet(targetType: .user, targetID: personID) }
            .sheet(isPresented: $showMenu) {
                FriendMenuSheetV147(person: p, onUnfriend: { actions.unfriend(p.id); store.setRelation(p.id, .none); onClose() }, onReport: { showReport = true },
                                    onBlock: { actions.block(p.id); store.setRelation(p.id, .none); onClose() },
                                    onMute: { let was = MutedFriendsStore.ids.contains(p.id); if was { MutedFriendsStore.unmute(p.id) } else { MutedFriendsStore.mute(p.id) }; if LattagFriends.on { Task { _ = was ? await LattagFriends.unmute(uid: p.id) : await LattagFriends.mute(uid: p.id) } }; LTHaptics.play(.tap) })
                    .presentationDetents([.height(400)]).presentationBackground(Color(hex6: 0x0B0B0D))
            }
            .onAppear {
                let v = p.avatarVersion.map { "\($0.timeIntervalSince1970)" } ?? "v0"
                newAvatar = p.avatar != nil && SeenPinsV147.shared.isNewAvatar(owner: p.id, version: v)
                if newAvatar { SeenPinsV147.shared.markAvatarSeen(owner: p.id, version: v) }
            }
        } else {
            LTColor.bg.ignoresSafeArea()          // 読みこみ中(サーバーの プロフィール)
        }
    }

    /// v152:自分と 同じ 頭(ななめの チェキ・テープ・タグの シール・大きな 名前・SINCE)。テープは Friend = ライム ・ それ以外 = 白
    private func head(_ p: PersonV147) -> some View {
        VStack(spacing: 0) {
            ProfileIdentityV152(name: p.name, initial: p.initial, hue: p.hue, photo: p.avatar, tags: p.tags, since: p.since,
                                tape: p.isFriend ? LTColor.lime : .white, developing: newAvatar, showPhotoChip: false,
                                ring: p.isFriend ? (hasNewStory ? .new : hasPendingStory ? .pending : .none) : .none,
                                onPhoto: p.isFriend && (hasNewStory || hasPendingStory) ? { actions.openStory(p.id) } : nil)
            if let h = p.handle, !h.isEmpty { Text("@\(h)").font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.top, 10) }
        }
    }

    @ViewBuilder private func relationLine(_ p: PersonV147) -> some View {
        HStack(spacing: 8) {
            switch p.relation {
            case .friend:
                Label("Friend", systemImage: "person.2").font(LTFont.ui(12, weight: .heavy)).padding(.horizontal, 9).frame(height: 24)
                    .background(LTColor.surface2, in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.08)))
            case .incoming: Text("あなたに申請しています")
            case .me: EmptyView()
            default: Text("連絡先にいます")
            }
        }
        .font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
    }

    private func requestButton(_ p: PersonV147) -> some View {
        let incoming = p.relation == .incoming, sent = p.relation == .requested
        return HStack(spacing: 10) {
            Button {
                if incoming {
                    actions.accept(p.id); store.setRelation(p.id, .friend); LTHaptics.posted()      // テープが 白 → ライム、ピンが 1枚ずつ
                    stageID = UUID()
                } else if sent { actions.cancelRequest(p.id); store.setRelation(p.id, .none) }
                else { actions.request(p.id); store.setRelation(p.id, .requested); LTHaptics.play(.success) }
            } label: {
                Text(incoming ? "承認" : sent ? "申請ずみ" : "申請").font(LTFont.ui(15, weight: .heavy)).frame(minWidth: incoming ? 120 : 168).frame(height: 44)
                    .foregroundStyle(sent ? LTColor.ink : LTColor.limeInk).background(sent ? LTColor.surface2 : LTColor.lime, in: Capsule())
            }
            .buttonStyle(PressScaleV147()).accessibilityValue(sent ? "申請ずみ" : "")
            if incoming {
                Button { LTHaptics.play(.tap); actions.decline(p.id); store.setRelation(p.id, .none); onClose() } label: {      // 相手には 知らせない
                    Text("けす").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).frame(minWidth: 80).frame(height: 44)
                        .background(LTColor.surface2, in: Capsule())
                }
                .buttonStyle(PressScaleV147()).accessibilityHint("相手には知らされません")
            }
        }
    }

    @ViewBuilder private func pinsArea(_ p: PersonV147) -> some View {
        if !p.isFriend {
            GhostPrintsV147(lock: true, text: "ピンした写真は、Friendだけに見えます")
        } else {
            PinRowV147(owner: p.id, pins: p.pins, editable: false, liftedPinID: viewerIndex.map { p.pins[$0].id }, namespace: ns) { i in
                withAnimation(.spring(duration: 0.5, bounce: 0.1)) { viewerIndex = i }
            }
        }
    }

    private func close(at i: Int) {
        center = i
        withAnimation(.spring(duration: 0.47, bounce: 0.08)) { viewerIndex = nil }
    }

    private func topBar(_ p: PersonV147) -> some View {
        HStack {
            Button { LTHaptics.play(.tap); onClose() } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .background(Color.white.opacity(0.08), in: Circle()).accessibilityLabel("もどる")
            Spacer()
            if let h = p.handle, !h.isEmpty { Text("@\(h)").font(LTFont.ui(15, weight: .heavy)).opacity(scrolled ? 1 : 0) }
            else { Text(p.name).font(LTFont.ui(15, weight: .heavy)).opacity(scrolled ? 1 : 0) }
            Spacer()
            Button { LTHaptics.play(.sheet); showMenu = true } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                .background(Color.white.opacity(0.08), in: Circle()).accessibilityLabel("そのほか")
        }
        .foregroundStyle(LTColor.ink)
        .padding(.horizontal, 16).padding(.top, 2)
        .background(alignment: .top) {
            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 120).ignoresSafeArea().allowsHitTesting(false)
        }
    }
}

// MARK: - 小さな 部品

struct GhostPrintsV147: View {
    var lock: Bool
    var text: String
    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6).fill(Color(hex6: 0x0C0C0D)).frame(width: 72, height: 96).offset(x: -68)
                RoundedRectangle(cornerRadius: 6).fill(Color(hex6: 0x0C0C0D)).frame(width: 72, height: 96).offset(x: 68)
                RoundedRectangle(cornerRadius: 6).fill(Color(hex6: 0x151517)).frame(width: 96, height: 128)
                    .overlay { if lock { Image(systemName: "lock").font(.system(size: 20)).foregroundStyle(LTColor.ink3) } }
                    .background(RoundedRectangle(cornerRadius: 9).fill(.black).padding(-4))
            }
            .frame(width: 208, height: 132)
            Text(text).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
        }
        .padding(.top, 6).padding(.horizontal, 24).accessibilityElement(children: .combine)
    }
}

struct SectionTitleV147: View {
    var text: String; var note: String? = nil
    init(_ text: String, note: String? = nil) { self.text = text; self.note = note }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text.uppercased()).font(LTFont.display(30))
            if let note { Text(note).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink3) }
            Spacer()
        }.padding(.horizontal, 20).padding(.bottom, 12)
    }
}

struct ProfileTagChipV147: View {
    let text: String
    var body: some View { Text("#" + text).font(LTFont.ui(13, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 11).frame(height: 28).background(Color.white.opacity(0.07), in: Capsule()) }
}

/// 右上の「…」:Friend を やめる(相手には 知らされない)/ 報告する / ブロック
struct FriendMenuSheetV147: View {
    let person: PersonV147
    var onUnfriend: () -> Void
    var onReport: () -> Void
    var onBlock: () -> Void
    var onMute: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var ask: Ask?
    enum Ask: Identifiable { case unfriend, block; var id: Self { self } }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                AvatarViewV147(person, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    if let h = person.handle { Text("@\(h)").font(LTFont.ui(12)).foregroundStyle(LTColor.ink3) }
                }
                Spacer()
            }
            VStack(spacing: 0) {
                if person.isFriend { row("person.badge.minus", "Friendをやめる", "相手には知らされません", red: false) { ask = .unfriend } }
                if person.isFriend, let onMute { row(MutedFriendsStore.ids.contains(person.id) ? "speaker.wave.2" : "speaker.slash", MutedFriendsStore.ids.contains(person.id) ? "ミュートをやめる" : "ミュート", "Homeに写真が出なくなります。相手には知らされません", red: false) { dismiss(); onMute() } }
                row("flag", "報告する", "Lattagのチームが確認します", red: true) { dismiss(); onReport() }
                row("nosign", "ブロック", "Friendから外れて、おたがいの写真が見えなくなります", red: true) { ask = .block }
            }
            .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 18))
            Button("やめる") { dismiss() }.font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52)
                .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 18))
        }
        .padding(16)
        .alert(item: $ask) { a in
            switch a {
            case .unfriend:
                Alert(title: Text("\(person.name)とのFriendをやめますか？"), message: Text("おたがいの写真とピンが見えなくなります。相手には知らされません。"),
                      primaryButton: .destructive(Text("やめる")) { dismiss(); onUnfriend() }, secondaryButton: .cancel(Text("もどる")))
            case .block:
                Alert(title: Text("\(person.name)をブロックしますか？"), message: Text("Friendから外れて、おたがいの写真が見えなくなります。あとから設定で解除できます。"),
                      primaryButton: .destructive(Text("ブロック")) { dismiss(); onBlock() }, secondaryButton: .cancel(Text("やめる")))
            }
        }
    }

    private func row(_ icon: String, _ title: String, _ sub: String, red: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 19)).frame(width: 24).foregroundStyle(red ? Color(hex6: 0xFF5A5F) : LTColor.ink2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(red ? Color(hex6: 0xFF5A5F) : LTColor.ink)
                    Text(sub).font(LTFont.ui(12)).foregroundStyle(LTColor.ink3).multilineTextAlignment(.leading)
                }
                Spacer()
            }.padding(.horizontal, 16).frame(minHeight: 56)
        }
    }
}

// MARK: - どの 画面からでも プロフィールを 開ける ように、アプリの 根もとで 作り方を 渡す

/// アプリの 根もと(LaterApp)に 付ける。Trip の 中・シート・通知など Home の 外からも 同じ 作りで 開く
struct FriendProfileEnvV147: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]

    func body(content: Content) -> some View {
        content.environment(\.profileBuilderV147, { id, close in
            let myName = UserProfile.current(from: profiles)?.name ?? ""
            var a = FriendProfileActionsV147()
            a.request = { pid in Task { if let p = PeopleStoreV147.shared.person(pid) { _ = await FriendRequests.send(to: pid, toName: p.name, myName: myName) } } }
            a.accept = { pid in Task { if let r = await FriendRequests.incoming().first(where: { $0.fromUserID == pid || $0.id == pid }) { _ = await FriendRequests.respond(to: r, accept: true, myName: myName) } } }
            a.decline = { pid in Task { if let r = await FriendRequests.incoming().first(where: { $0.fromUserID == pid || $0.id == pid }) { _ = await FriendRequests.respond(to: r, accept: false, myName: myName) } } }
            a.unfriend = { pid in Task { _ = await FriendCloud.disconnect(from: pid) } }
            a.block = { pid in Task {
                if LattagFriends.on { _ = await LattagFriends.block(uid: pid); await FriendFeedStore.shared.refresh("ブロック"); return }
                if let p = PeopleStoreV147.shared.person(pid) { _ = try? await ModerationService.blockUser(cloudKitUserRecordName: pid, displayName: p.name, modelContext: modelContext) } } }
            a.openStory = { pid in close(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .openStoryV147, object: pid) } }
            return AnyView(FriendProfileV147View(personID: id, actions: a, onClose: close))
        })
    }
}
