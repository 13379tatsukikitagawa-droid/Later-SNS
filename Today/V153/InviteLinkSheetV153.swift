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
    @State private var shownHandle = ""                 // S118I:申請の あとも @ID を 出す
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
                joined(name).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                page                        // S118I:前の 中身の 高さの カードは やめ、全画面の 人の ページ(QR ・ /u/<ID> と 同じ)
            }
        }
        .background(LTColor.bg.ignoresSafeArea())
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

    // MARK: S118I:人の ページ

    /// 招待した 人(顔 ・ 名前 ・ @ID ・ 押すと どう なるかの 1行 ・ 大きな 主ボタン)。人が 出せない 時は 同じ 全画面の 案内
    @ViewBuilder private var page: some View {
        switch phase {
        case .ready(let name, let handle, let story):
            PersonPageS118(name: name, handle: handle, image: face, mutualNames: PersonPageRulesS118.cachedMutualNames(handle: handle),
                           line: InviteLinkRulesV170.how(story: story, name: name), onClose: { dismiss() }) {
                PersonPagePrimaryS118(relation: .none, busy: busy) { Task { await accept(name: name) } }
            }
        case .own(let name, let handle):
            PersonPageS118(name: name, handle: handle, image: face, line: LTCopy.inviteLinkOwn, onClose: { dismiss() }) { EmptyView() }
        case .friends(let name):                                          // もう joined を 見た リンク
            PersonPageS118(name: name, handle: shownHandle, image: face, title: LTCopy.friendBecame(name: name), onClose: { dismiss() }) {
                PersonPagePrimaryS118(relation: .friend)
            }
        case .requested(let name):
            PersonPageS118(name: name, handle: shownHandle, image: face, title: LTCopy.inviteLinkRequested(name: name), line: LTCopy.inviteLinkRequestedSub, onClose: { dismiss() }) {
                PersonPagePrimaryS118(relation: .requested)
            }
        case .loading, .joined:
            PersonPageShellS118(onClose: { dismiss() }) { LTSpinner() }
        case .unusable:
            PersonPageShellS118(onClose: { dismiss() }) {
                Image("AppIconShare").resizable().scaledToFit().frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 72 * 0.224, style: .continuous)).accessibilityHidden(true)
                LinkSheetTextV153.title(LTCopy.inviteLinkUnusable).padding(.top, 6)
                PrimaryButton(title: LTCopy.actionSearchByID, size: .hero) { after = .search; dismiss() }.padding(.top, 14)
            }
        case .limited:
            PersonPageShellS118(onClose: { dismiss() }) { LinkSheetTextV153.title(LTCopy.inviteLinkLimited) }
        case .failed:
            PersonPageShellS118(onClose: { dismiss() }) {
                LinkSheetTextV153.title(LTCopy.inviteLinkFailed)
                PrimaryButton(title: LTCopy.actionRetry, kind: .gray, size: .hero) { Task { await load() } }.padding(.top, 8)
            }
        }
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
        if let debugPhase {
            #if DEBUG
            if !UserDefaults.standard.bool(forKey: "debugPersonNoPhoto") { face = SampleData.iconSample("d") }    // 見本どり:顔の 写真(`-debugPersonNoPhoto YES` = 頭文字)
            if case .ready(_, let h, _) = debugPhase { shownHandle = h }
            #endif
            phase = debugPhase; return
        }
        phase = .loading
        switch await LattagInvite.preview(code: code) {
        case .found(let n, let h, let kind):
            if InviteLinkRulesV170.isOwn(previewHandle: h, myHandle: me?.username ?? "") { phase = .own(name: n, handle: h); return }   // F-G-05:自分の リンク
            // LOCKED 5:種類は 同じ 返事から。わからない 時は「すぐ友だち」と 書かず［もう一度］
            guard let kind else { phase = .failed; return }
            phase = .ready(name: n, handle: h, story: kind == .story); shownHandle = h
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
            Task { await FriendFeedStore.shared.refreshRoster(announce: false); await FriendFeedStore.shared.refresh("招待を受けた") }       // v165:Friends に すぐ 出す(あとで もう一度 知らせない)
        case .requested: phase = .requested(name: name)
        case .notFound: phase = .unusable
        case .rateLimited: phase = .limited
        case .failed: phase = .failed
        }
    }
}

// MARK: - S118I:人の ページ(QR を 読んだ ・ /u/<ID> ・ /i/<コード> で 同じ 1枚)

/// S118I(ユーザー:「QR を 読んだ 時の 友だちの 所が 下から ちょっとの 欄で 小さく『申請する』だけ。アイコンの 写真を 大きく、
/// 自分の プロフィールの 写真 みたいな 形に」)。前の 小さな カード(LinkPersonCardV153 ・ QR の シートの カード)は 消した。
/// 形:上いっぱいの アイコンの 写真(まっすぐ ・ 傾けない ・ 下で 黒に とける)→ 大きな 名前 ・ @ID → 共通の 友だち(名前 2人 まで ・ 数は 出さない)
/// → 押すと どう なるかの 1行 → 下に 大きな 主ボタン 1つ(高さ 62 ・ いつも 見える)。左上に とじる(44pt)。
enum PersonPageRulesS118 {
    /// 相手との 関係(主ボタンの 字と 色を 決める)
    enum Relation: Equatable { case none, incoming, requested, friend, mine }

    /// 主ボタン:字 ・ 色(ライムは 押せる 時 だけ)・ 押せるか ・ 印
    struct Primary: Equatable {
        let title: String
        let kind: PrimaryButtonKind
        let enabled: Bool
        let systemImage: String
    }

    /// 関係 → 主ボタン。友だちに追加 / 追加(承認 ・ ライム)・ 申請中 / 友だち(灰 ・ 押せない)・ 自分 = 自分の QR を 見せる
    static func primary(_ r: Relation) -> Primary {
        switch r {
        case .none: return Primary(title: LTCopy.publicRequestFriend, kind: .lime, enabled: true, systemImage: "person.badge.plus")
        case .incoming: return Primary(title: LTCopy.actionApprove, kind: .lime, enabled: true, systemImage: "person.badge.plus")
        case .requested: return Primary(title: LTCopy.actionRequested, kind: .gray, enabled: false, systemImage: "checkmark")
        case .friend: return Primary(title: LTCopy.wordFriend, kind: .gray, enabled: false, systemImage: "person.2.fill")
        case .mine: return Primary(title: LTCopy.s57LinkShowMine, kind: .lime, enabled: true, systemImage: "qrcode")
        }
    }

    /// サーバーの 関係(friend / requested / incoming / me / none)+ 手元の 友だち → 関係
    static func relation(server: String?, isFriendLocally: Bool = false) -> Relation {
        if isFriendLocally { return .friend }
        switch server {
        case "friend": return .friend
        case "requested": return .requested
        case "incoming": return .incoming
        case "me": return .mine
        default: return .none
        }
    }

    /// 申請を 送った あと(おたがいに 申請 → すぐ 友だち)
    static func relation(after o: FriendRequests.SendOutcome) -> Relation { o == .friends ? .friend : .requested }

    /// 写真の 高さ:幅 × 1.12(縦長)。画面の 56% まで(せまい 画面でも 名前 ・ ボタンが 1画面に 入る)
    static let heroAspect: CGFloat = 1.12
    static let heroMaxShare: CGFloat = 0.56
    static func heroHeight(width: CGFloat, screenHeight: CGFloat) -> CGFloat {
        max(0, min(width * heroAspect, screenHeight * heroMaxShare)).rounded()
    }

    /// 名前の 大きさ(太字 ・ 長い 名前は 1行に 入る まで 縮める)
    static let nameSize: CGFloat = 40
    static let nameMinScale: CGFloat = 0.55

    /// 共通の 友だち:名前は 2人 まで ・ 空の 名前は 飛ばす ・ 数は 出さない(S110 の 決まりと 同じ 文)
    static func mutualLine(_ names: [String]) -> String? {
        let n = Array(names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(FriendSuggestRulesS73.mutualNamesMax))
        switch n.count {
        case 0: return nil
        case 1: return LTCopy.s110SuggestMutualOne(a: n[0])
        default: return LTCopy.s110SuggestMutualTwo(a: n[0], b: n[1])
        }
    }

    /// 来て いる 申請の 控え(RosterCache)に ある 共通の 友だちの 名前(uid か @ID で さがす)。無ければ 空
    @MainActor static func cachedMutualNames(uid: String? = nil, handle: String? = nil) -> [String] {
        let h = handle.map(HandleRules.normalize) ?? ""
        guard let reqs = RosterCache.load()?.requests else { return [] }
        let hit = reqs.first { r in (uid.map { !$0.isEmpty && r.person.uid == $0 } ?? false) || (!h.isEmpty && HandleRules.normalize(r.person.handle) == h) }
        return hit?.mutual.map(\.name) ?? []
    }

    /// 出る 動き:写真は 1.04 → 1 ・ 字と ボタンは 下から 14pt(視差効果を減らす では 不透明度 だけ)
    static let heroFromScale: CGFloat = 1.04
    static let rise: CGFloat = 14
}

/// S118I:人の ページ。主ボタンは 呼ぶ 側(`action`)が 置く(申請 ・ 承認の 通信は 今の まま)。
/// 主ボタンの 形は `PersonPagePrimaryS118`(関係 → 字 ・ 色)か `PrimaryButtonStyle(kind:size: .hero)`
struct PersonPageS118<Action: View>: View {
    let name: String
    var handle: String = ""
    /// 頭文字の 色の もと(相手の uid。無ければ @ID ・ 名前)
    var avatarKey: String = ""
    var image: UIImage? = nil
    var mutualNames: [String] = []
    /// 名前の 下の 太字 1文(「〇〇と友だちになりました」など)
    var title: String? = nil
    /// 押すと どう なるかの 1行
    var line: String? = nil
    var onClose: () -> Void
    @ViewBuilder var action: () -> Action

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var key: String { LTAvatarRules.key(name: name, id: avatarKey.isEmpty ? handle : avatarKey) }

    var body: some View {
        GeometryReader { g in
            let screenH = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
            let heroH = PersonPageRulesS118.heroHeight(width: g.size.width, screenHeight: screenH)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        hero(width: g.size.width, height: heroH + g.safeAreaInsets.top)
                        identity.padding(.horizontal, 24).padding(.bottom, 6)
                    }
                    .frame(width: g.size.width, height: heroH + g.safeAreaInsets.top)
                    details.padding(.horizontal, 24).padding(.top, 14)
                        .opacity(shown ? 1 : 0).offset(y: shown || reduceMotion ? 0 : PersonPageRulesS118.rise)
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .ignoresSafeArea(edges: .top)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                action()
                    .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8)
                    .frame(maxWidth: .infinity)
                    .background(LTColor.bg.ignoresSafeArea(edges: .bottom))
                    .opacity(shown ? 1 : 0).offset(y: shown || reduceMotion ? 0 : PersonPageRulesS118.rise)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("personPage.action")
            }
            .overlay(alignment: .topLeading) {
                CoverGlassButtonV161(symbol: "chevron.down", label: LTCopy.actionClose) { Haptics.play(.tick); onClose() }
                    .padding(.horizontal, 16).padding(.top, 4)
                    .accessibilityIdentifier("personPage.close")
            }
        }
        .background(LTColor.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("personPage")
        .onAppear { withAnimation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion)) { shown = true } }
    }

    // MARK: 写真(上いっぱい ・ 時計の 裏まで ・ まっすぐ)

    private func hero(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: width, height: height).clipped()
            } else {                                                                // 写真が ない:その 人の 色 + 大きな 頭文字(アイコンの 丸と 同じ 色)
                LinearGradient(colors: [LTAvatarRules.color(for: key), LTAvatarRules.color(for: key).opacity(0.7)],
                               startPoint: UnitPoint(x: 0.18, y: 0.08), endPoint: UnitPoint(x: 0.82, y: 0.92))
                    .background(LTColor.bg)
                Text(LTAvatarRules.initial(name)).font(LTFont.fixed(220, weight: .bold)).foregroundStyle(.white.opacity(0.28))   // 飾りの字(写真の ない 写真の 場所の 地 ・ 名前は 下に 大きく 出す)
                    .lineLimit(1).minimumScaleFactor(0.3).frame(width: width).padding(.bottom, height * 0.12)
            }
        }
        .frame(width: width, height: height)
        // 下は 写真 そのものを 透明に して 黒に とかす(境目の 線を 出さない ・ プロフィールの カバーと 同じ)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.62),
                                     .init(color: .black.opacity(0.55), location: 0.82), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        // 上の とじる ・ 下の 名前を 読みやすく(黒の かげ ・ 下は 0)
        .overlay(LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .clear, location: 0.2),
                                        .init(color: .clear, location: 0.55), .init(color: .black.opacity(0.35), location: 0.86), .init(color: .clear, location: 1)],
                                startPoint: .top, endPoint: .bottom).allowsHitTesting(false))
        .scaleEffect(shown || reduceMotion ? 1 : PersonPageRulesS118.heroFromScale, anchor: .top)
        .opacity(shown ? 1 : 0)
        .accessibilityHidden(true)
    }

    // MARK: 名前 ・ @ID(写真の 下の はし)

    private var identity: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(LTFont.fixed(PersonPageRulesS118.nameSize, weight: .bold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(PersonPageRulesS118.nameMinScale)
                .shadow(color: .black.opacity(0.35), radius: 12, y: 2)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("personPage.name")
            if !handle.isEmpty {
                Text("@\(handle)").font(LTFont.ui(16, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1).truncationMode(.middle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(shown ? 1 : 0).offset(y: shown || reduceMotion ? 0 : PersonPageRulesS118.rise)
    }

    // MARK: 共通の 友だち ・ 1文 ・ 1行

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let m = PersonPageRulesS118.mutualLine(mutualNames) {
                Label(m, systemImage: "person.2.fill").labelStyle(.titleAndIcon)
                    .font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            if let title {
                Text(title).font(LTFont.ui(19, weight: .bold)).foregroundStyle(LTColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let line {
                Text(line).font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// S118I:人の ページの 主ボタン(関係 → 字 ・ 色 ・ 印)。押せない 時(申請中 ・ 友だち)は 灰で 止める。
/// 送る 通信は 呼ぶ 側(`perform`)・ 返事を 待つ 間は くるくる(字は 消す ・ 形は のこす)
struct PersonPagePrimaryS118: View {
    let relation: PersonPageRulesS118.Relation
    var busy = false
    var action: () -> Void = {}

    var body: some View {
        let p = PersonPageRulesS118.primary(relation)
        Button(action: action) {
            Label(p.title, systemImage: p.systemImage).opacity(busy ? 0 : 1)
                .overlay { if busy { ProgressView().controlSize(.small).tint(PrimaryButtonStyle.ink(p.kind)).accessibilityHidden(true) } }
                .contentTransition(.opacity)
        }
        .buttonStyle(PrimaryButtonStyle(kind: p.kind, size: .hero, haptic: nil))
        .disabled(!p.enabled || busy)
        .accessibilityLabel(p.title)
        .accessibilityIdentifier("personPage.primary")
    }
}

/// S118I:人が まだ 出せない 時(読みこみ中 ・ 見つからない ・ 使えない リンク ・ つながらない)も 同じ 全画面(左上に とじる)
struct PersonPageShellS118<Content: View>: View {
    var onClose: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 12) { content() }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                CoverGlassButtonV161(symbol: "chevron.down", label: LTCopy.actionClose) { Haptics.play(.tick); onClose() }
                    .padding(.horizontal, 16).padding(.top, 4)
                    .accessibilityIdentifier("personPage.close")
            }
            .background(LTColor.bg.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("personPage")
    }
}

/// 全画面の 字の 形(題 ・ 1行)。2つの リンクの 画面で 同じ
enum LinkSheetTextV153 {
    static func title(_ t: String) -> some View {
        Text(t).font(LTFont.ui(19, weight: .bold)).foregroundStyle(LTColor.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
    static func line(_ t: String) -> some View {
        Text(t).font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
}
