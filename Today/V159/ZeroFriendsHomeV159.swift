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

    enum Next: Equatable { case camera, inviteCard }
    /// 段階8(F-D-05 の 行き止まりだけ):今日 撮りきった 日は カメラが ひらかず「今日は、ここまで」で 終わる ので、
    /// 同じ 演出の あと 今の 招待カード(LINEで送る ・ ストーリー ・ コピー)を ひらく。撮った あとの 招待シートは 決めてほしいこと 5 の 答えまで 作らない
    static func next(remaining: Int) -> Next { remaining <= 0 ? .inviteCard : .camera }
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
    @State private var visibleHeight: CGFloat = 0    // F-B-03:スクロールの 見える 高さ(下の バーの 上まで)。測る まで 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // F-B-13:見えて いない 時は 舞台と 光を 止める(アプリが 裏・Host の シートや 全画面の 下・ほかの タブ・スクロールで 外)
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.homeCoveredV169) private var covered
    @State private var appeared = false
    @State private var stageOnScreen = true
    @State private var ctaOnScreen = true

    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private func live(onScreen: Bool) -> Bool {
        StageMotionRulesV169.isLive(isActive: isActive, sceneActive: scenePhase == .active, covered: covered, appeared: appeared, onScreen: onScreen)
    }
    private var shownName: String { (me?.name.isEmpty == false ? me?.name : nil) ?? myName }

    var body: some View {
        VStack(spacing: 0) {
            if let partners = sentPartners {
                ZeroFriendsSentV156(partners: partners, onMore: { shootToInvite() }, onResend: {}).padding(.top, safeTop + 56)
            } else {
                let l = layout
                PileStageV159(myName: shownName, isActive: live(onScreen: stageOnScreen), snapped: snapped, stageHeight: l.stageHeight, noticeTop: l.noticeTop,
                              delta: l.delta, heroCenterY: l.heroCenterY) { shootToInvite() }
                    .onScrollVisibilityChange(threshold: 0.01) { stageOnScreen = $0 }
                InviteShotButtonV169 { shootToInvite() }.padding(.horizontal, 16).padding(.top, 12)        // v169:磨いた ［撮って招待］
                    .environment(\.stageMotionLiveV169, live(onScreen: ctaOnScreen))
                    .onScrollVisibilityChange(threshold: 0.01) { ctaOnScreen = $0 }
            }
            ZeroFriendsInviteTilesV170(actions: actions).padding(.horizontal, 16).padding(.top, 12)
            ZeroFriendsSuggestionsV159(actions: actions, myName: shownName).padding(.top, 26)
            ZeroFriendsInviteTilesV170.idSearchButton(actions).padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
        .background {
            // F-B-03 / F-Z-10:UIScreen を 読まず、入って いる スクロールの 見える 高さを 測る(安全域と 下の バーを のぞいた 高さ)
            Color.clear.containerRelativeFrame(.vertical)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                    var t = Transaction(); t.disablesAnimations = true                  // はじめて 測った 時に 舞台が 動いて 見えない ように
                    withTransaction(t) { visibleHeight = h }
                }
                .hidden().allowsHitTesting(false)
        }
    }

    /// F-B-03:舞台の 高さと 見本の 位置。iOS 18〜25 の 自作の バーは スクロールの 上に 重なる ので、その 分も 引く
    private var layout: PileMathV159.ZeroLayout {
        var visible = visibleHeight
        if #unavailable(iOS 26.0), visible > 0 { visible -= HomeV134Rules.bottomBarInset(safeBottom: 0) - 10 }
        return PileMathV159.zeroLayout(visibleHeight: visible, safeTop: safeTop, heroHalfHeight: HeroSpecV169.paperH / 2, ctaHeight: ShotButtonSpecV158.height)
    }

    // MARK: 撮って招待(押した時:舞台が 1.5倍に ひろがって きえる・白い フラッシュ・0.62秒後に カメラ)

    private func shootToInvite() {
        guard !snapped else { return }
        // 振動は ShotButton が 鳴らす。「だれ？」を 直接 押した 時は ここで 同じ 振動
        snapped = true
        DispatchQueue.main.asyncAfter(deadline: .now() + ZeroFriendsFlowV159.cameraDelay) {
            switch ZeroFriendsFlowV159.next(remaining: FilmCounter.shared.remaining) {
            case .camera: actions.shoot()
            case .inviteCard: actions.openInviteCard()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + ZeroFriendsFlowV159.resetAfter) { withAnimation(.easeOut(duration: 0.3)) { snapped = false } }
    }
}

/// ストーリーに 貼る シートの 中身(リンク)。シートは Home の 根(StoryInviteSheetHostV170)が 出す。
/// 夜の 層の タイルから ひらいても、9:00 で 層が 消えた 時に シートが 閉じない(F-B-09)
@MainActor @Observable
final class StoryInviteSheetV170 {
    static let shared = StoryInviteSheetV170()
    /// nil = 閉じて いる。v165b:ストーリーに 貼る リンクは 申請制(LINE などの リンク・QR とは べつ)
    var link: String?
}

/// Home の 根に 1つ 置く(.background)。ストーリーに 貼る シートを 出す
struct StoryInviteSheetHostV170: View {
    @Query private var profiles: [UserProfile]
    @State private var center = StoryInviteSheetV170.shared

    private var handle: String { HandleRules.normalize(UserProfile.current(from: profiles)?.username ?? "") }

    var body: some View {
        Color.clear
            .sheet(isPresented: Binding(get: { center.link != nil }, set: { if !$0 { center.link = nil } })) {
                StoryShareSheetV157(handle: handle, link: center.link ?? "", onClose: { center.link = nil })
                    .sheetFitsContent(allowsLarge: false, background: LTColor.sheet).presentationCornerRadius(LTRadius.sheet)   // F-Z-19
            }
            .accessibilityHidden(true)
    }
}

/// 0人 Home の 3つの 招待(ストーリーに貼る・リンクを送る・QRを見せる)。F-B-09:夜(0:00〜9:00)も ぼかしの 外で 同じ 物を 出す
struct ZeroFriendsInviteTilesV170: View {
    var actions: YesterdayV64Actions

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 段階6:大きな 文字では 3つを 縦に ならべる(横に つめて 字を 切らない)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            tile("ストーリーに貼る", systemImage: "plus.rectangle.portrait") {
                LTHaptics.tap()
                // v162:招待リンク(`/i/<コード>`)を 用意して から シートを ひらく(作れなければ 古い リンクに 落とさず メッセージ)
                Task { @MainActor in
                    var link = actions.inviteLink()
                    if SocialBackend.isAPI {
                        guard let u = await LattagInvite.storyLink(timeout: 5) else { LTHaptics.play(.warning); actions.toastError(FriendRules.linkFailedMessage); return }
                        link = u.absoluteString
                    }
                    StoryInviteSheetV170.shared.link = link
                }
            }
            tile("リンクを送る", systemImage: "link") { LTHaptics.tap(); actions.shareLink() }
            tile("QRを見せる", systemImage: "qrcode") { LTHaptics.tap(); actions.showQR() }
        }
    }

    private func tile(_ title: String, systemImage: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: systemImage).font(LTFont.fixed(20, weight: .medium)).foregroundStyle(.white)
                Text(title).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.vertical, 10).frame(maxWidth: .infinity).frame(minHeight: 70)
            .background(LinearGradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.025)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hair))
            .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.13), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.95)).accessibilityLabel(title)
    }

    /// ［IDでさがす］(0人 Home の いちばん 下 ・ 夜の 招待の 下)
    static func idSearchButton(_ actions: YesterdayV64Actions) -> some View {
        Button { LTHaptics.tap(); actions.searchByID() } label: {
            Text("IDでさがす").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 16).frame(minHeight: 44)
        }.buttonStyle(.plain)
    }
}

// MARK: 知りあいかも(連絡先の 許可は ここで はじめて)

/// F-D-07:古い later-social への 問いあわせと 照合は 止めた(ContactDiscoveryRulesV143.serverMatching)。
/// 行は 起きる ことの とおり「連絡先から招待」。押した 時に はじめて 連絡先の 許可を 聞き、招待の 一覧を ひらく(v169)。
/// 見出し「知りあいかも」を のこすか かくすかは 未決定(決めてほしいこと 20)なので 今の まま
struct ZeroFriendsSuggestionsV159: View {
    var actions: YesterdayV64Actions
    var myName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("知りあいかも").font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                Text("連絡先から").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1)
            }.padding(.horizontal, 20)
            findRow
                .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hair))
                .padding(.horizontal, 12)
        }
    }

    private var findRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.plus").font(LTFont.fixed(20, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
                .accessibilityHidden(true)
            Text("連絡先から招待").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.85)
                .accessibilityHidden(true)                                                              // ボタンが 同じ 名前を 読む(2回 読まない)
            Spacer()
            Button { askContacts() } label: {
                Text(CNContactStore.authorizationStatus(for: .contacts) == .notDetermined ? "許可する" : "ひらく").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                    .lineLimit(1).padding(.horizontal, 14).frame(minHeight: 36).background(LTColor.lime, in: Capsule())
            }.buttonStyle(PressScaleV147()).frame(minHeight: 44)
            .accessibilityLabel("連絡先から招待")
        }.padding(.horizontal, 14).frame(minHeight: 64)
    }

    private func askContacts() {
        LTHaptics.tap()
        Task {
            if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
                let ok = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false     // 許可は ここで はじめて 聞く
                guard ok else { return }
            }
            actions.openContacts()                                                              // 招待の 一覧(照合は しない)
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
            Text("あしたの9:00、\nいっしょにひらこう").font(LTFont.fixed(14, weight: .heavy)).foregroundStyle(LTColor.paperInk).multilineTextAlignment(.center)
            Text("lattag.app").font(LTFont.fixed(11, weight: .heavy)).foregroundStyle(.white)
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
    @Environment(\.ltToast) private var toast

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
                .fixedSize(horizontal: false, vertical: true)
            // F-D-09:見た 人に 何が 見えるか と、承認するまで 友だちに ならない こと(アイコンの 所は 決めてほしいこと 2 の 答えまで 今の まま)
            Text(LTCopy.inviteStorySheetNote).font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).padding(.horizontal, 28).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: "ストーリーに共有") { share() }.padding(.horizontal, 16).padding(.top, 14)
            Button { LTHaptics.tap(); onClose() } label: { Text("あとで").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(minHeight: 44).padding(.horizontal, 16) }.buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems { ShareSheet(activityItems: shareItems) { done in
                if done { LTHaptics.play(.success); NotifAskCenter.inviteSent(); onClose() }
                if let t = InviteSentRulesV21.toast(completed: done) { toast(t, kind: .success) }          // F-D-18:送れた 時 だけ 1回(シートを 閉じた 先の 知らせ)
            }.presentationDetents([.medium, .large]) }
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
