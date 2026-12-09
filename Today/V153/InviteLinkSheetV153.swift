import SwiftUI
import SwiftData

// 招待リンク(/i/<コード>)を ひらいた 時の シート(段階9:F-D-10 ・ F-D-11 ・ F-G-05)。
//  受ける 前:アイコン(段階79:かならず 出す ・ 無ければ 頭文字)・ 名前 ・ @ID ・ 押すと どう なるかの 1行(v170)・ ライムの ボタン。
//   段階79:LINE ・ QR の リンクも ストーリーの リンクも「申請すると、〇〇に届きます。〇〇が承認したら友だちです」(承認で 友だち)。
//  申請だけ =「〇〇に申請を送りました」(軽い tap)。友だちに なった = v170 の joined(2人の 顔 ・「あしたの9:00、〇〇の写真もひらきます」・［はじめる］)を
//   1回 だけ 全画面で(振動は 今の .friend = success ・ 2人の 顔が 寄る 動きは 決めてほしいこと 18 の ④ の あと)。
//  ［はじめる］:9:00〜24:00 は カメラ、夜は「9:00から撮れる」を 出して 閉じる。
//  使えない リンク(期限切れ ・ 回数 いっぱい ・ 止めた)= アプリの 印 ・「このリンクは使えません」・ ライムの［@IDでさがす］・ 字の［とじる］。
//  自分の リンクは プレビューの @ID で 見分けて「これはあなたのリンクです」(押させない)。シートは 中身の 高さ。

/// 段階66:友だちに なった 画面の 自分の 丸(LaterTests/Stage66BrushUpTests)
enum InviteLinkRulesS66 {
    /// プロフィールの 名前(前後の 空白を のぞく)。空なら はじめの 設定で 入れた 名前
    static func myName(profile: String?, stored: String) -> String {
        let p = (profile ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return p.isEmpty ? stored.trimmingCharacters(in: .whitespacesAndNewlines) : p
    }
}

/// 画面から 切りはなした 決まり(LaterTests/Stage09RequestTests)
enum InviteLinkRulesV170 {
    /// プレビューの @ID が 自分の @ID(自分の リンク)
    static func isOwn(previewHandle: String, myHandle: String) -> Bool {
        let a = HandleRules.normalize(previewHandle), b = HandleRules.normalize(myHandle)
        return !a.isEmpty && a == b
    }
    /// 押すと どう なるかの 1行(v170)。段階79:LINE ・ QR の リンクも 申請制 → 種類に かかわらず 申請の 文(「すぐ友だち」と 言わない)
    static func how(story: Bool, name: String) -> String { LTCopy.inviteLinkHowStory(name: name) }
    /// 主ボタンの 字(段階79:どちらも「申請する」)
    static func button(story: Bool) -> String { LTCopy.actionRequest }

    /// 段階79:リンクの カードの 顔(プレビューの アイコン ・ 絵が かわれば キーも かわる)。無い ・ 取れない 時は nil(頭文字)
    static func avatar(code: String, handle: String) async -> UIImage? {
        guard let u = LattagInvite.previewAvatarURL(code: code) else { return nil }
        return await FeedImageCache.fetch(key: FriendFeedStore.avatarKey(.init(uid: "i\(handle)", handle: handle, name: "", avatarUrl: u.absoluteString)), url: u)
    }

    enum Start: Equatable { case camera, night }
    /// ［はじめる］の 行き先:9:00〜24:00 = カメラ ・ 夜 =「9:00から撮れる」
    static func start(now: Date, calendar: Calendar = .current) -> Start { DailyWindow.isNight(now, calendar: calendar) ? .night : .camera }

    /// F-D-11:joined の 全画面は 1つの リンクで 1回 だけ(同じ リンクを また ひらいた 時は 1行の カード)
    static let joinedKey = "inviteJoinedShownV170"
    static func takeJoined(code: String, defaults: UserDefaults = .standard) -> Bool {
        var shown = defaults.stringArray(forKey: joinedKey) ?? []          // 古い 順の 列(新しい 50件を のこす)
        guard !shown.contains(code) else { return false }
        shown.append(code)
        defaults.set(Array(shown.suffix(50)), forKey: joinedKey)
        return true
    }

    /// 受けた 結果の 振動(1つの 動作に 1つ)。申請だけ = 軽い tap ・ 友だち = friend(success)・ だめ = warning
    static func haptic(_ r: LattagInvite.AcceptResult) -> LTHaptics.Moment {
        switch r {
        case .friends: return .friend
        case .requested: return .tap
        case .notFound, .rateLimited, .failed: return .warning
        }
    }
}

struct InviteLinkSheetV153: View {
    let code: String
    /// DEBUG の 見本どり 用(サーバーに 聞かずに この 形を 出す)。本番は nil
    var debugPhase: Phase? = nil
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [UserProfile]
    @State private var phase: Phase = .loading
    @State private var busy = false
    @State private var face: UIImage?                   // 段階79:招待した 人の アイコン(無ければ 頭文字)
    @State private var after: After = .none
    enum Phase: Equatable { case loading, ready(name: String, handle: String, story: Bool), own(name: String, handle: String), joined(name: String), friends(name: String), requested(name: String), unusable, limited, failed }
    /// 閉じた あとに する こと(閉じてから 次を ひらく)
    enum After { case none, camera, search }

    private var me: UserProfile? { UserProfile.current(from: profiles) }
    /// 段階66:自分の 丸の 名前(プロフィールが まだ 無い ・ 名前が 空の 時は はじめの 設定で 入れた 名前。空の 丸に しない)
    @AppStorage("userName") private var storedName: String = ""
    private var myName: String { InviteLinkRulesS66.myName(profile: me?.name, stored: storedName) }

    var body: some View {
        Group {
            if case .joined(let name) = phase {
                joined(name).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).ltSheet(fit: false)
            } else {
                card.ltSheet()              // F-Z-19 ・ 段階57:シートの 形は 共通の 1つ(中身の 高さ ・ 地 ・ 角丸 ・ つまみ)
            }
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await load() }
        .onDisappear {
            switch after {
            case .camera: CaptureRequestStore.shared.pendingRequestID = UUID()                       // 撮る 画面へ(撮れるかは CameraOpenRule が 見る)
            case .search: NotificationCenter.default.post(name: .openFriendSearchV170, object: nil)   // Home の @ID で さがす
            case .none: break
            }
        }
    }

    private var isJoined: Bool { if case .joined = phase { return true } else { return false } }

    // MARK: 中身の 高さの カード

    /// 段階57:中身は /u/<ID> の シート(FriendLinkSheetV108)と 同じ LinkPersonCardV153(顔 ・ 名前 ・ @ID ・ 1行 ・ ライム 1つ ・ とじる)
    private var card: some View {
        VStack(spacing: 10) {
            switch phase {
            case .loading:
                LTSpinner().frame(height: 120)
            case .ready(let name, let handle, let story):
                LinkPersonCardV153(name: name, handle: handle, image: face, line: InviteLinkRulesV170.how(story: story, name: name)) {
                    Button { Task { await accept(name: name) } } label: {
                        Text(InviteLinkRulesV170.button(story: story)).opacity(busy ? 0 : 1)
                            .overlay { if busy { ProgressView().tint(LTColor.limeInk).accessibilityHidden(true) } }
                    }
                    .buttonStyle(PrimaryButtonStyle(kind: .lime, haptic: nil)).disabled(busy)
                    .accessibilityLabel(InviteLinkRulesV170.button(story: story))
                }
            case .own(let name, let handle):
                LinkPersonCardV153(name: name, handle: handle, image: face, line: LTCopy.inviteLinkOwn) { EmptyView() }
            case .friends(let name):                                          // もう joined を 見た リンク
                LinkPersonCardV153(name: name, image: face, title: LTCopy.friendBecame(name: name)) { EmptyView() }
            case .requested(let name):
                LinkPersonCardV153(name: name, image: face, title: LTCopy.inviteLinkRequested(name: name), line: LTCopy.inviteLinkRequestedSub) { EmptyView() }
            case .unusable:
                Image("AppIconShare").resizable().scaledToFit().frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 64 * 0.224, style: .continuous)).accessibilityHidden(true)
                LinkSheetTextV153.title(LTCopy.inviteLinkUnusable).padding(.top, 6)
                PrimaryButton(title: LTCopy.actionSearchByID) { after = .search; dismiss() }.padding(.top, 14)
            case .limited:
                LinkSheetTextV153.title(LTCopy.inviteLinkLimited).padding(.top, 12)
            case .failed:
                LinkSheetTextV153.title(LTCopy.inviteLinkFailed).padding(.top, 12)
                PrimaryButton(title: LTCopy.actionRetry, kind: .gray) { Task { await load() } }.padding(.top, 8)
            case .joined:
                EmptyView()
            }
            LinkSheetTextV153.close { dismiss() }
        }
        .padding(.top, 22).padding(.horizontal, 24).padding(.bottom, 12)
    }

    // MARK: v170 の joined(リンクで 入った 側 ・ 1回 だけ)

    private func joined(_ name: String) -> some View {
        let night = InviteLinkRulesV170.start(now: Date()) == .night
        return VStack(spacing: 0) {
            Spacer(minLength: 24)
            HStack(spacing: -18) {                                            // 2人の 顔(寄る 動きは 決めてほしいこと 18 の ④ の あと)
                ringed(LTAvatar(name: myName, id: "me", image: me?.profileImageData.flatMap { UIImage(data: $0) }, size: 96))
                ringed(LTAvatar(name: name, id: name, image: face, size: 96))
            }
            .accessibilityHidden(true)
            Text(LTCopy.friendBecame(name: name)).font(LTFont.ui(24, weight: .black)).foregroundStyle(LTColor.ink)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 26)
            Text(LTCopy.joinedLine(name: name)).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            if night {
                Text(LTCopy.filmSubNight).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.top, 6)
            }
            Spacer(minLength: 24)
            PrimaryButton(title: LTCopy.actionStart) {
                after = night ? .none : .camera                                // 夜は 閉じる だけ(「9:00から撮れる」は 上に 出して いる)
                dismiss()
            }
            .accessibilityHint(night ? LTCopy.filmSubNight : "")
        }
        .padding(.horizontal, 28).padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RadialGradient(stops: [.init(color: LTColor.lime.opacity(0.14), location: 0), .init(color: LTColor.bg, location: 0.75)],
                                   center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 420).ignoresSafeArea())
        .accessibilityElement(children: .contain)
    }

    private func ringed(_ v: some View) -> some View {
        v.padding(4).background(LTColor.bg, in: Circle()).padding(2).background(LTColor.lime, in: Circle())
    }

    // MARK: データ

    private func load() async {
        if let debugPhase { phase = debugPhase; return }
        phase = .loading
        switch await LattagInvite.preview(code: code) {
        case .found(let n, let h, let kind):
            if InviteLinkRulesV170.isOwn(previewHandle: h, myHandle: me?.username ?? "") { phase = .own(name: n, handle: h); return }   // F-G-05:自分の リンク
            // LOCKED 5:種類は 同じ 返事から。わからない 時は「すぐ友だち」と 書かず［もう一度］
            guard let kind else { phase = .failed; return }
            phase = .ready(name: n, handle: h, story: kind == .story)
            Task { let img = await InviteLinkRulesV170.avatar(code: code, handle: h); withAnimation(.easeOut(duration: 0.25)) { face = img } }   // 段階79:顔は あとから
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "debugAutoAcceptInvite") { await accept(name: n) }        // 確認用:起動引数 -debugAutoAcceptInvite YES
            #endif
        case .notFound: phase = .unusable
        case .failed: phase = .failed
        }
    }

    private func accept(name: String) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        let r = await LattagInvite.accept(code: code)
        LTHaptics.play(InviteLinkRulesV170.haptic(r))                          // 返事の あとに 1回
        switch r {
        case .friends:
            if InviteLinkRulesV170.takeJoined(code: code) { withAnimation(.easeOut(duration: 0.3)) { phase = .joined(name: name) } }
            else { phase = .friends(name: name) }
            Task { await FriendFeedStore.shared.refreshRoster(announce: false); await FriendFeedStore.shared.refresh("招待をうけた") }       // v165:Friends に すぐ 出す(あとで もう一度 知らせない)
        case .requested: phase = .requested(name: name)
        case .notFound: phase = .unusable
        case .rateLimited: phase = .limited
        case .failed: phase = .failed
        }
    }
}

// MARK: - 段階57:リンクを ひらいた 時の シートの 中身(/u/<ID> の FriendLinkSheetV108 と /i/<コード> の InviteLinkSheetV153 で 1つ)

/// 人の カード:顔(写真 か 頭文字 ・ LTAvatar 84)・ 名前 ・ @ID ・ 共通の 友だちの 顔 ・ 1行(押すと どう なるか)・ 主ボタン 1つ(ライム)。
/// title が あれば 名前の かわりに 1文(「〇〇と友だちになりました」など)
struct LinkPersonCardV153<Action: View>: View {
    let name: String
    var id: String = ""
    var handle: String = ""
    var image: UIImage? = nil
    var mutual: [MutualFriendsV152.Face] = []
    var title: String? = nil
    var line: String? = nil
    @ViewBuilder var action: () -> Action

    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 6) {
                LTAvatar(name: name, id: id.isEmpty ? (handle.isEmpty ? name : handle) : id, image: image, size: 84)
                if let title {
                    LinkSheetTextV153.title(title).padding(.top, 6)
                } else {
                    Text(name).font(LTFont.ui(22, weight: .black)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 6)
                    if !handle.isEmpty { Text("@\(handle)").font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1) }
                }
                if !mutual.isEmpty { MutualFriendsV152(faces: mutual).padding(.top, 4) }
            }
            .accessibilityElement(children: .combine)
            if let line { LinkSheetTextV153.line(line).padding(.top, 6) }
            action().padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
    }
}

/// シートの 字の 形(題 ・ 1行 ・ 下の［とじる］)。2つの リンクの シートで 同じ
enum LinkSheetTextV153 {
    static func title(_ t: String) -> some View {
        Text(t).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
    static func line(_ t: String) -> some View {
        Text(t).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
    static func close(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LTCopy.actionClose).font(LTFont.ui(15, weight: .bold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
        }.buttonStyle(.lt(.button))
    }
}
