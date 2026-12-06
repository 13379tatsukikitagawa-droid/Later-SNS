import SwiftUI

// v134 Phase 2:Friendシート(見本 27)。リクエスト | Friend | さがす。QRを見せる ・ リンクで呼ぶ。
// 「Friendの数は、どこにも出ません。」= 人数の 数字は 出さない(リクエストの 数だけ)。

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
    @State private var headerHeight: CGFloat = 84          // 「Friends」の 見出し(上の すきま こみ)。失敗の 1行は その 下に 出す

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
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                segment.padding(.top, 16)
                HStack(spacing: 12) {
                    bigButton("qrcode", "QRを見せる") { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { actions.showQR() } }
                    bigButton("link", "リンクで追加") { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { actions.shareLink() } }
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
                Text("Friendの数は、どこにも出ません。").font(LTFont.ui(13)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 34)
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .friendActionNoticeHostV165(top: headerHeight + 8)  // F-D-02:承認が 送れなかった 時の 1行(シートの 中・「Friends」の 見出しの 下)
        .friendProfileCoverV147(id: $profileID)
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
            ForEach(Array(["リクエスト", "Friends", "さがす"].enumerated()), id: \.offset) { i, t in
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
                Group { if let a = avatar { Image(uiImage: a).resizable().scaledToFill() } else { Circle().fill(HomeV134Parts.color(name)).overlay(Text(String(name.prefix(1))).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white)) } }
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
                    Text("いま、リクエストはありません").font(LTFont.ui(14)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 12)
                }
            } else {
                Text("リクエスト").font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)
                ForEach(requests) { r in
                    let waiting = approving.contains(r.id)
                    row(name: r.name, sub: r.sub, avatar: nil, profile: waiting ? nil : r.id, request: r, trailing: HStack(spacing: 10) {
                        // F-D-02:返事が 来て 承認できて から 行を 消す(失敗は そのまま + 1行)。振動は 前の まま(押した 時は なし ・ 成功は LTHaptics .posted)
                        FriendActionButtonV165(title: "承認", perform: { await actions.approve(r.id) }, onSuccess: { dismissed.insert(r.id) },
                                               successHaptic: { LTHaptics.play(.posted) },
                                               onBusyChange: { setApproving(r.id, $0) }) { busy in
                            Text("承認").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.limeInk).opacity(busy ? 0 : 1).padding(.horizontal, 20).frame(height: 44).background(LTColor.lime, in: Capsule())
                        }.buttonStyle(HVPress(scale: 0.95))
                        Button {
                            guard !approving.contains(r.id) else { return }     // 承認の 返事を 待つ 間は 消さない(承認と 削除を 両方 送らない)
                            LTHaptics.play(.tap); actions.dismissRequest(r.id); dismissed.insert(r.id)
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(LTColor.ink3).frame(width: 44, height: 44)
                        }.disabled(waiting).accessibilityLabel("\(r.name)のリクエストを消す")
                    })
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
                Text("まだ、Friendがいません").font(LTFont.ui(14)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 12)
            }
            ForEach(input.friendList) { f in
                row(name: f.name, sub: "", avatar: f.avatar, profile: f.id, trailing: Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(LTColor.ink3).frame(width: 44, height: 44))
            }
        }
    }

    private var searchPane: some View {
        VStack(spacing: 14) {
            Text("IDで、Friendをさがせます").font(LTFont.ui(14)).foregroundStyle(LTColor.ink2)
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
