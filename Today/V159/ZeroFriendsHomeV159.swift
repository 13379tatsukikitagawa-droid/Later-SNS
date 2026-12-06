import SwiftUI
import SwiftData
import Contacts

// v159:Friend が 0人の 時の Home「C 奥から来る」。正解:Reference/v159/DESIGN_SPEC_v159_zero_friends_C.md
// ・上から:舞台(高さ 520pt・画面の いちばん 上から)→ ［撮って招待］(ShotButton・上 12pt)→ 3つの 招待(上 12pt)→ 知りあいかも → ［IDでさがす］
// ・v157 から:3つの 招待・ストーリーの シート・知りあいかも・IDで さがす・撮った あと(sent)・振動。v158 から:ShotButton だけ
// ・人数・「あと◯人」・連続記録・知らない 人の 顔は 出さない。前の ZeroFriendsHomeV156 / EmptyFriendsV134 は 消さずに のこす(いまは 使わない)

enum ZeroFriendsFlowV159 {
    /// ［撮って招待］を 押して から カメラが ひらく まで(舞台が ひろがって きえる 時間)
    static let cameraDelay = 0.62
    /// 舞台を もとに もどす(カメラから もどって 来た とき)
    static let resetAfter = 1.6
}

struct ZeroFriendsHomeV159: View {
    var actions: YesterdayV64Actions
    var myName: String
    var isActive = true
    /// 撮って 送った あと(sent)の 見た目。nil = 撮る前。サーバー側の「写ってるよ」招待が できる まで アプリには 出さない(DEBUG の 確認用だけ)
    var sentPartners: Int? = nil
    var safeTop: CGFloat = 0

    @Query private var profiles: [UserProfile]
    @State private var snapped = false
    @State private var showStory = false
    @State private var storyLinkText = ""          // v165b:ストーリーに 貼る リンクは 申請制(LINE などの リンク・QR とは べつ)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var handle: String { HandleRules.normalize(me?.username ?? "") }
    private var shownName: String { (me?.name.isEmpty == false ? me?.name : nil) ?? myName }

    var body: some View {
        VStack(spacing: 0) {
            if let partners = sentPartners {
                ZeroFriendsSentV156(partners: partners, onMore: { shootToInvite() }, onResend: {}).padding(.top, safeTop + 56)
            } else {
                PileStageV159(myName: shownName, isActive: isActive, snapped: snapped) { shootToInvite() }
                InviteShotButtonV169 { shootToInvite() }.padding(.horizontal, 16).padding(.top, 12)        // v169:磨いた ［撮って招待］
            }
            tiles.padding(.horizontal, 16).padding(.top, 12)
            ZeroFriendsSuggestionsV159(actions: actions, myName: shownName).padding(.top, 26)
            textButton("IDでさがす") { LTHaptics.tap(); actions.searchByID() }.padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $showStory) {
            StoryShareSheetV157(handle: handle, link: storyLinkText.isEmpty ? actions.inviteLink() : storyLinkText, onClose: { showStory = false })
                .presentationDetents([.height(566)]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
    }

    // MARK: 撮って招待(押した時:舞台が 1.5倍に ひろがって きえる・白い フラッシュ・0.62秒後に カメラ)

    private func shootToInvite() {
        guard !snapped else { return }
        // 振動は ShotButton が 鳴らす。「だれ？」を 直接 押した 時は ここで 同じ 振動
        snapped = true
        DispatchQueue.main.asyncAfter(deadline: .now() + ZeroFriendsFlowV159.cameraDelay) { actions.shoot() }
        DispatchQueue.main.asyncAfter(deadline: .now() + ZeroFriendsFlowV159.resetAfter) { withAnimation(.easeOut(duration: 0.3)) { snapped = false } }
    }

    // MARK: 3つの 招待(ストーリーに貼る・リンクを送る・QRを見せる)

    private var tiles: some View {
        HStack(spacing: 8) {
            tile("ストーリーに貼る", systemImage: "plus.rectangle.portrait") {
                LTHaptics.tap()
                // v162:招待リンク(`/i/<コード>`)を 用意して から シートを ひらく(作れなければ 古い リンクに 落とさず メッセージ)
                Task { @MainActor in
                    if SocialBackend.isAPI {
                        guard let u = await LattagInvite.storyLink(timeout: 5) else { LTHaptics.play(.warning); actions.toast(FriendRules.linkFailedMessage); return }
                        storyLinkText = u.absoluteString
                    }
                    showStory = true
                }
            }
            tile("リンクを送る", systemImage: "link") { LTHaptics.tap(); actions.shareLink() }
            tile("QRを見せる", systemImage: "qrcode") { LTHaptics.tap(); actions.showQR() }
        }
    }

    private func tile(_ title: String, systemImage: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: systemImage).font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                Text(title).font(.system(size: 12, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).frame(height: 70)
            .background(LinearGradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.025)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hair))
            .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.13), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.95)).accessibilityLabel(title)
    }

    private func textButton(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(t).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 16).frame(minHeight: 44) }.buttonStyle(.plain)
    }
}

// MARK: 知りあいかも(連絡先の 許可は ここで はじめて)

struct ZeroFriendsSuggestionsV159: View {
    var actions: YesterdayV64Actions
    var myName: String
    @Query private var profiles: [UserProfile]
    @ObservedObject private var contacts = ContactDiscoveryV143.shared
    private var me: UserProfile? { UserProfile.current(from: profiles) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("知りあいかも").font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white)
                Spacer()
                Text("連絡先から").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
            }.padding(.horizontal, 20)
            VStack(spacing: 0) {
                if CNContactStore.authorizationStatus(for: .contacts) == .authorized, !contacts.visibleCandidates.isEmpty {
                    ForEach(Array(contacts.visibleCandidates.prefix(5).enumerated()), id: \.element.id) { i, c in
                        if i > 0 { Rectangle().fill(LTColor.hair).frame(height: 1) }
                        candidateRow(c)
                    }
                } else { findRow }
            }
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hair))
            .padding(.horizontal, 12)
        }
        .task { if CNContactStore.authorizationStatus(for: .contacts) == .authorized { await contacts.search() } }   // 許可ずみの 時だけ(聞かない)
        .environment(\.friendActionNoticeV165) { text in actions.toast(text); AccessibilityNotification.Announcement(text).post() }   // F-D-02:失敗の 1行は Home の トースト + 読み上げ
    }

    private var findRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
            Text("連絡先から見つける").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
            Spacer()
            Button { askContacts() } label: {
                Text(CNContactStore.authorizationStatus(for: .contacts) == .notDetermined ? "許可する" : "ひらく").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                    .padding(.horizontal, 14).frame(height: 36).background(LTColor.lime, in: Capsule())
            }.buttonStyle(PressScaleV147()).frame(minHeight: 44)
        }.padding(.horizontal, 14).frame(minHeight: 64)
    }

    private func candidateRow(_ c: SocialClient.ContactMatch) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                AvatarViewV147(name: c.name, id: c.recordName, image: nil, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.name).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                    Text(c.handle.isEmpty ? "連絡先にいます" : "@\(c.handle) · 連絡先にいます").font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            // F-D-02:返事が 来て 送れて から「申請中」(失敗は「申請する」の まま + 1行)。振動は 前の まま(押した 時は なし ・ 成功は LTHaptics .success)
            FriendActionButtonV165(title: contacts.requested.contains(c.id) ? "申請中" : "申請する", perform: { await send(c) }, onSuccess: { contacts.markRequested(c.id) },
                                   successHaptic: { LTHaptics.play(.success) }) { busy in
                Text(contacts.requested.contains(c.id) ? "申請中" : "申請する").font(LTFont.ui(13, weight: .heavy))
                    .foregroundStyle(contacts.requested.contains(c.id) ? LTColor.ink2 : LTColor.limeInk).opacity(busy ? 0 : 1).padding(.horizontal, 14).frame(height: 36)
                    .background(contacts.requested.contains(c.id) ? LTColor.surface3 : LTColor.lime, in: Capsule())
            }.buttonStyle(PressScaleV147()).frame(minHeight: 44).disabled(contacts.requested.contains(c.id))
            Button { Haptics.play(.oldSelection); contacts.dismiss(c.id) } label: {   // F-Z-08:設定の オフを 通す(手ごたえは 前の UISelection の まま)
                Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(LTColor.ink3).frame(width: 44, height: 44)
            }.accessibilityLabel("\(c.name)をけす")
        }.padding(.horizontal, 14).frame(minHeight: 64)
    }

    /// F-D-02:サーバーが 受けたら true(結果を すてない)
    private func send(_ c: SocialClient.ContactMatch) async -> Bool {
        guard !contacts.requested.contains(c.id) else { return false }
        return await FriendRequests.send(to: c.recordName, toName: c.name, myName: myName, myUsername: me?.username ?? "")
    }

    private func askContacts() {
        LTHaptics.tap()
        Task {
            if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
                let ok = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false     // 許可は ここで はじめて 聞く
                guard ok else { return }
            }
            await contacts.search()
            switch contacts.phase { case .results: break; default: actions.openContacts() }
        }
    }
}

// MARK: ストーリーに貼る(シート・高さ 566pt)

/// ステッカーの 絵(白い 角丸の カード・−3°)。ImageRenderer で PNG に して Instagram などの ストーリーに わたす
struct StoryStickerV157: View {
    var handle: String
    var body: some View {
        VStack(spacing: 8) {
            Image("AppIconShare").resizable().scaledToFit().frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 38 * 0.224, style: .continuous))
            Text("あしたの9:00、\nいっしょにひらこう").font(.system(size: 14, weight: .heavy)).foregroundStyle(LTColor.paperInk).multilineTextAlignment(.center)
            Text("lattag.app").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 12).frame(height: 24).background(Color.black, in: Capsule())
        }
        .padding(.vertical, 14).frame(width: 150).background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .rotationEffect(.degrees(-3))
    }
}

struct StoryShareSheetV157: View {
    var handle: String
    var link: String
    var onClose: () -> Void
    @State private var shareItems: [Any]?

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 36, height: 4).padding(.top, 8)
            ZStack {                                                        // 9:16 の ストーリーの 見本(幅 196pt)
                if let i = PileImagesV159.photo("SampleScene_a") { Image(uiImage: i).resizable().scaledToFill().blur(radius: 6).saturation(0.9) }
                else { LTColor.surface2 }
                Color.black.opacity(0.18)
                StoryStickerV157(handle: handle)
            }
            .frame(width: 196, height: 196 * 16 / 9).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hair2)).padding(.top, 18)
            .accessibilityHidden(true)
            Text("リンクはコピーされます。ストーリーで「リンク」のスタンプに貼ってね").font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).padding(.horizontal, 28).padding(.top, 16)
            PrimaryButton(title: "ストーリーに共有") { share() }.padding(.horizontal, 16).padding(.top, 14)
            Button { LTHaptics.tap(); onClose() } label: { Text("あとで").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(minHeight: 44).padding(.horizontal, 16) }.buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems { ShareSheet(activityItems: shareItems) { done in if done { LTHaptics.play(.success); onClose() } }.presentationDetents([.medium, .large]) }
        }
    }

    /// 招待リンクを コピー → ステッカーの 絵 + リンクを ふつうの 共有シートで わたす(Instagram の ストーリー 直接 共有は Meta の App ID が できてから)
    private func share() {
        LTHaptics.tap()
        UIPasteboard.general.string = link
        var items: [Any] = []
        let r = ImageRenderer(content: StoryStickerV157(handle: handle).padding(8))
        r.scale = 3
        if let png = r.uiImage { items.append(png) }
        items.append(link)
        shareItems = items
    }
}
