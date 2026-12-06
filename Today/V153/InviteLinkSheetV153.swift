import SwiftUI
import SwiftData

// 招待リンク(/i/<コード>)を ひらいた 時の シート(段階9:F-D-10 ・ F-D-11 ・ F-G-05)。
//  受ける 前:頭文字の 丸(アイコンは 決めてほしいこと 2 の 答えまで 出さない)・ 名前 ・ @ID ・ 押すと どう なるかの 1行(v170)・ ライムの ボタン。
//   LINE ・ QR の リンク =「押すと、すぐ友だちになります」/ ストーリーの リンク =「申請すると、〇〇に届きます。〇〇が承認したら友だちです」。
//  申請だけ =「〇〇に申請を送りました」(軽い tap)。友だちに なった = v170 の joined(2人の 顔 ・「あしたの9:00、〇〇の写真もひらきます」・［はじめる］)を
//   1回 だけ 全画面で(振動は 今の .friend = success ・ 2人の 顔が 寄る 動きは 決めてほしいこと 18 の ④ の あと)。
//  ［はじめる］:9:00〜24:00 は カメラ、夜は「9:00から撮れる」を 出して 閉じる。
//  使えない リンク(期限切れ ・ 回数 いっぱい ・ 止めた)= アプリの 印 ・「このリンクは使えません」・ ライムの［@IDでさがす］・ 字の［とじる］。
//  自分の リンクは プレビューの @ID で 見分けて「これはあなたのリンクです」(押させない)。シートは 中身の 高さ。

/// 画面から 切りはなした 決まり(LaterTests/Stage09RequestTests)
enum InviteLinkRulesV170 {
    /// プレビューの @ID が 自分の @ID(自分の リンク)
    static func isOwn(previewHandle: String, myHandle: String) -> Bool {
        let a = HandleRules.normalize(previewHandle), b = HandleRules.normalize(myHandle)
        return !a.isEmpty && a == b
    }
    /// 押すと どう なるかの 1行(v170)
    static func how(story: Bool, name: String) -> String { story ? LTCopy.inviteLinkHowStory(name: name) : LTCopy.inviteLinkHowDirect }
    /// 主ボタンの 字
    static func button(story: Bool) -> String { story ? LTCopy.actionRequest : LTCopy.inviteLinkJoin }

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
    @State private var height: CGFloat = 320
    @State private var after: After = .none
    enum Phase: Equatable { case loading, ready(name: String, handle: String, story: Bool), own(name: String, handle: String), joined(name: String), friends(name: String), requested(name: String), unusable, limited, failed }
    /// 閉じた あとに する こと(閉じてから 次を ひらく)
    enum After { case none, camera, search }

    private var me: UserProfile? { UserProfile.current(from: profiles) }

    var body: some View {
        Group {
            if case .joined(let name) = phase { joined(name) }
            else { card.fixedSize(horizontal: false, vertical: true).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(LTColor.sheet.ignoresSafeArea())
        .presentationDetents(isJoined ? [.large] : [.height(max(height, 200))])
        .presentationCornerRadius(LTRadius.sheet)
        .presentationDragIndicator(.hidden)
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

    private var card: some View {
        VStack(spacing: 0) {
            Capsule().fill(.white.opacity(0.2)).frame(width: 36, height: 4).padding(.top, 8)
            VStack(spacing: 10) {
                switch phase {
                case .loading:
                    ProgressView().tint(LTColor.ink).frame(height: 120)
                case .ready(let name, let handle, let story):
                    person(name, handle: handle)
                    line(InviteLinkRulesV170.how(story: story, name: name)).padding(.top, 6)
                    Button { Task { await accept(name: name) } } label: { PopButtonLabel(title: InviteLinkRulesV170.button(story: story), busy: busy) }
                        .buttonStyle(PopPressStyle()).frame(minHeight: 44).disabled(busy)
                        .overlay { if busy { ProgressView().tint(LTColor.limeInk).accessibilityHidden(true) } }
                        .accessibilityLabel(InviteLinkRulesV170.button(story: story))
                        .padding(.top, 14)
                case .own(let name, let handle):
                    person(name, handle: handle)
                    line(LTCopy.inviteLinkOwn).padding(.top, 6)
                case .friends(let name):                                          // もう joined を 見た リンク
                    AvatarViewV147(name: name, id: name, image: nil, size: 84).accessibilityHidden(true)
                    title(LTCopy.friendBecame(name: name)).padding(.top, 6)
                case .requested(let name):
                    AvatarViewV147(name: name, id: name, image: nil, size: 84).accessibilityHidden(true)
                    title(LTCopy.inviteLinkRequested(name: name)).padding(.top, 6)
                    line(LTCopy.inviteLinkRequestedSub)
                case .unusable:
                    Image("AppIconShare").resizable().scaledToFit().frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 64 * 0.224, style: .continuous)).accessibilityHidden(true)
                    title(LTCopy.inviteLinkUnusable).padding(.top, 6)
                    Button { LTHaptics.play(.tap); after = .search; dismiss() } label: { PopButtonLabel(title: LTCopy.actionSearchByID) }
                        .buttonStyle(PopPressStyle()).frame(minHeight: 44).padding(.top, 14)
                case .limited:
                    title(LTCopy.inviteLinkLimited).padding(.top, 12)
                case .failed:
                    title(LTCopy.inviteLinkFailed).padding(.top, 12)
                    Button { LTHaptics.play(.tap); Task { await load() } } label: {
                        Text(LTCopy.actionRetry).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                            .padding(.horizontal, 26).frame(minHeight: 44).background(LTColor.surface3, in: Capsule())
                            .overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
                    }.buttonStyle(PressShrinkStyle())
                case .joined:
                    EmptyView()
                }
                Button { LTHaptics.play(.tap); dismiss() } label: {
                    Text(LTCopy.actionClose).font(LTFont.ui(15, weight: .bold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            .padding(.top, 22)
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
    }

    /// 受ける 前の 人:頭文字の 丸(決めてほしいこと 2 の 答えまで アイコンは 出さない)・ 名前 ・ @ID
    private func person(_ name: String, handle: String) -> some View {
        VStack(spacing: 6) {
            AvatarViewV147(name: name, id: handle, image: nil, size: 84).accessibilityHidden(true)
            Text(name).font(LTFont.ui(22, weight: .black)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 6)
            if !handle.isEmpty { Text("@\(handle)").font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1) }
        }
        .accessibilityElement(children: .combine)
    }
    private func title(_ t: String) -> some View {
        Text(t).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
    private func line(_ t: String) -> some View {
        Text(t).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: v170 の joined(リンクで 入った 側 ・ 1回 だけ)

    private func joined(_ name: String) -> some View {
        let night = InviteLinkRulesV170.start(now: Date()) == .night
        return VStack(spacing: 0) {
            Spacer(minLength: 24)
            HStack(spacing: -18) {                                            // 2人の 顔(寄る 動きは 決めてほしいこと 18 の ④ の あと)
                ringed(AvatarViewV147(name: me?.name ?? "", id: "me", image: me?.profileImageData.flatMap { UIImage(data: $0) }, size: 96))
                ringed(AvatarViewV147(name: name, id: name, image: nil, size: 96))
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
            Button {
                LTHaptics.play(.tap)
                after = night ? .none : .camera                                // 夜は 閉じる だけ(「9:00から撮れる」は 上に 出して いる)
                dismiss()
            } label: { PopButtonLabel(title: LTCopy.actionStart) }
                .buttonStyle(PopPressStyle()).frame(minHeight: 44)
                .accessibilityHint(night ? LTCopy.filmSubNight : "")
        }
        .padding(.horizontal, 28).padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RadialGradient(stops: [.init(color: Color(hex6: 0x26310F), location: 0), .init(color: LTColor.bg, location: 0.75)],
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
            Task { await FriendFeedStore.shared.refreshRoster(announce: false); await FriendFeedStore.shared.refresh("招待を うけた") }       // v165:Friends に すぐ 出す(あとで もう一度 知らせない)
        case .requested: phase = .requested(name: name)
        case .notFound: phase = .unusable
        case .rateLimited: phase = .limited
        case .failed: phase = .failed
        }
    }
}
