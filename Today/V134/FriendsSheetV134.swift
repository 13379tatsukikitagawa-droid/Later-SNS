import SwiftUI

// v134 Phase 2:Friendシート(見本 27)。申請 | 友だち | さがす。QRを見せる ・ リンクで呼ぶ。
// 人数の 数字は 出さない(申請の 数だけ)。F-D-08:「友だちの数は、どこにも出ません。」の 文は 消した。

struct FriendsSheetV134: View {
    var input: YesterdayV64Input
    var actions: YesterdayV64Actions
    var startSeg = 0
    var onClose: () -> Void
    @State private var seg: Int
    init(input: YesterdayV64Input, actions: YesterdayV64Actions, startSeg: Int = 0, onClose: @escaping () -> Void) { self.input = input; self.actions = actions; self.startSeg = startSeg; self.onClose = onClose; _seg = State(initialValue: startSeg) }
    private var _unusedSeg: Int { 0 }
    @State private var showContacts = false
    @State private var profileID: String?          // v147 S5:その 人の プロフィール(もどると この シートの 同じ タブ)
    @State private var dismissed: Set<String> = []
    @State private var approving: Set<String> = []        // F-D-02:承認の 返事を 待って いる 行(その 間は × と プロフィールを ひらく を 止める)

    private var requests: [YesterdayV64Input.Request] { input.requestItems.filter { !dismissed.contains($0.id) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    DisplayTitle(text: "Friends", size: 52)
                    Spacer()
                    Button { LTHaptics.play(.tap); onClose() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                    }.accessibilityLabel("閉じる")
                }.padding(.top, 22)
                segment.padding(.top, 16)
                HStack(spacing: 12) {
                    bigButton("qrcode", String(localized: "QRを見せる")) { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { actions.showQR() } }
                    bigButton("link", String(localized: "リンクで追加")) { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { actions.shareLink() } }
                }.padding(.top, 16)
                // v144 F6 A:連絡先から 招待する(説明 → 許可 → 招待)。閉じたら この シートに もどる
                Button { LTHaptics.play(.sheet); showContacts = true } label: { ContactsRowV147() }
                    .buttonStyle(PressShrinkStyle()).padding(.top, 12)
                Group {
                    switch seg {
                    case 0: requestList
                    case 1: friendList
                    default: searchPane
                    }
                }.padding(.top, 22)
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .friendActionNoticeHostV165()                       // F-D-02 ・ F-G-08:承認が 送れなかった 時の 1行(シートの いちばん 上に 入れて 中身を ずらす)
        .friendProfileCoverV147(id: $profileID)
        .appleReconnectOnFriendsOpen()                      // F-A-14(段階19):つなぎなおしが 要る 人に、ひらいた 時 1回
        .onAppear {
            for f in input.friendList { PeopleStoreV147.shared.upsert(PersonV147(id: f.id, name: f.name, avatar: f.avatar, relation: .friend)) }
            for r in input.requestItems { PeopleStoreV147.shared.upsert(PersonV147(id: r.id, name: r.name, relation: .incoming)) }
        }
        .sheet(isPresented: $showContacts) {
            ContactInviteV144View(link: actions.inviteLink(), onSearchID: { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { actions.searchByID() } },
                                  onShowQR: { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { actions.showQR() } }) { showContacts = false }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
    }

    private var segment: some View {
        HStack(spacing: 0) {
            ForEach(Array([LTCopy.friendRequests, LTCopy.wordFriend, String(localized: "さがす")].enumerated()), id: \.offset) { i, t in
                Button { if seg != i { LTHaptics.play(.select); withAnimation(.easeOut(duration: 0.18)) { seg = i } } } label: {
                    HStack(spacing: 6) {
                        Text(t).font(LTFont.ui(16, weight: .heavy))
                        if i == 0, !requests.isEmpty { Text("\(requests.count)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 7).frame(height: 20).background(LTColor.badge, in: Capsule()) }
                    }
                    .foregroundStyle(seg == i ? LTColor.limeInk : LTColor.ink2).frame(maxWidth: .infinity).frame(height: 44)
                    .background(seg == i ? Color.white : .clear, in: Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(seg == i ? [.isSelected] : [])
            }
        }.padding(4).background(LTColor.surface2, in: Capsule())
    }

    private func bigButton(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button { LTHaptics.play(.tap); action() } label: {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 26, weight: .medium)).foregroundStyle(.white)
                Text(title).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity).frame(height: 96)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        }.buttonStyle(HVPress(scale: 0.96))
    }

    private func row(name: String, sub: String, avatar: UIImage?, profile: String? = nil, request: YesterdayV64Input.Request? = nil, trailing: some View) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
            if let request { RequestAvatarV152(name: request.name, id: request.id, image: request.avatar, size: 44) }
            else {
                Group { if let a = avatar { Image(uiImage: a).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(name, id: profile ?? "")).overlay(Text(String(name.prefix(1))).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white)) } }
                    .frame(width: 44, height: 44).clipShape(Circle())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                if !sub.isEmpty { Text(sub).font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2).lineLimit(2) }
                if let request { MutualFriendsV152(faces: request.mutual).padding(.top, 2) }
            }
            Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { if let profile { LTHaptics.play(.tap); profileID = profile } }
            .accessibilityAddTraits(profile == nil ? [] : .isButton)
            Spacer(minLength: 6)
            trailing
        }.padding(.vertical, 8)
    }

    private var requestList: some View {
        VStack(alignment: .leading, spacing: 4) {
            // F-G-04:読めなかった 時は「ありません」と 言わず、前に 読めた 分の 上に［もう一度］
            if input.requestsFailed { LoadFailedBarV170 { actions.reloadRequests() }.padding(.bottom, 6) }
            if requests.isEmpty {
                if LoadStateRulesV170.showsEmpty(isEmpty: true, failed: input.requestsFailed) {
                    Text(LTCopy.friendRequestsEmpty).font(LTFont.ui(14)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 12)
                }
            } else {
                Text(LTCopy.friendRequests).font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)
                ForEach(requests) { r in
                    // F-D-08:申請の 行は 1つの 部品(右はしに［承認する］・その 左に［断る］= 4秒 もどせる)。F-D-15:共通の 友だちの 顔
                    FriendRequestRowV170(id: r.id, name: r.name, sub: r.sub, avatar: r.avatar, mutual: r.mutual,
                                         approve: { await actions.approve(r.id) }, onApproved: { dismissed.insert(r.id) },
                                         decline: { await actions.declineRequest(r.id) }, onDeclined: { dismissed.insert(r.id) },
                                         onOpenProfile: approving.contains(r.id) ? nil : { profileID = r.id },
                                         onBusyChange: { setApproving(r.id, $0) }, primary: r.id == PersonRowRules.limeID(requests.map(\.id)))
                        .padding(.vertical, 8)
                }
            }
        }
    }

    /// F-D-02:承認の 返事を 待つ 間(FriendActionButtonV165 の onBusyChange)
    private func setApproving(_ id: String, _ on: Bool) {
        if on { approving.insert(id) } else { approving.remove(id) }
    }

    private var friendList: some View {
        VStack(alignment: .leading, spacing: 4) {
            if input.friendList.isEmpty {
                Text("まだ、友だちがいません").font(LTFont.ui(14)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 12)
            }
            ForEach(input.friendList) { f in
                row(name: f.name, sub: "", avatar: f.avatar, profile: f.id, trailing: Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(LTColor.ink3).frame(width: 44, height: 44))
            }
        }
    }

    private var searchPane: some View {
        VStack(spacing: 14) {
            Text("IDで、友だちをさがせます").font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)
            Button { LTHaptics.play(.tap); onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { actions.searchByID() } } label: {
                HStack(spacing: 8) { Image(systemName: "magnifyingglass"); Text("IDでさがす") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 56).background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            }.buttonStyle(HVPress(scale: 0.97))
            Button { LTHaptics.play(.tap); onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { actions.scanQR() } } label: {
                HStack(spacing: 8) { Image(systemName: "qrcode.viewfinder"); Text("QRを読む") }.font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 56).background(LTColor.surface2, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            }.buttonStyle(HVPress(scale: 0.97))
        }
    }
}

/// 「連絡先から」の 1行(Friends シートと Home の 0人で 共通)。連絡先は 招待を 送る ためだけ(v144 F6)なので、「Lattagに いる 人を さがす」とは 書かない
struct ContactsRowV147: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.badge.plus").font(LTFont.fixed(18, weight: .semibold)).foregroundStyle(.white).frame(width: 48, height: 48).background(LTColor.surface3, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("連絡先から招待").font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                Text("連絡先の人に、招待を送る").font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
            Spacer()
            Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3)
        }
        .padding(.horizontal, 14).frame(minHeight: 76).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
    }
}
