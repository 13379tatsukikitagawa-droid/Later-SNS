import SwiftUI
import SwiftData

// v143 Phase 5:設定(見本 64)と 困ったときは(見本 65)。
// 設定:振動(オン・オフ。オフで 全部 止まる)・通知・場所(いつもの 設定)/ ブロックした人 ・ 困ったときは。
// その下に アカウント(利用規約 ・ プライバシー ・ 言語 ・ ログアウト ・ アカウントを 消す)。ストア審査で 必要な 入口なので 残す。
// 中の 仕組み(通知の 設定 ・ ブロックの 一覧 ・ アカウント削除)は 今の 画面を そのまま 使う。

enum HelpRulesV143 {
    struct Item: Identifiable { let id: Int; let q: String; let a: String }

    /// よくある 質問(開くと 答え)。報告の 扱いの 「何時間以内」は まだ 決まって いない ので 書かない
    static let faq: [Item] = [
        .init(id: 4, q: LTCopy.s117FaqQ, a: LTCopy.s117FaqA),                                         // S117F:Lattag の 合言葉(1回きり ・ 撮りなおしなし)を 先に
        .init(id: 0, q: String(localized: "どうして、すぐに見られないの?"), a: LTCopy.faqWaitA),     // 段階7(F-Z-06):撮るとひらく ・ 24:00の 決まり
        .init(id: 1, q: String(localized: "投稿した写真を消したい"), a: String(localized: "プロフィールのカレンダーで日をひらいて消せます。友だちがいる時は、Homeの「あなたのきのう」からも消せます。")),
        .init(id: 2, q: String(localized: "Tripに、あとから人を追加したい"), a: String(localized: "Tripの右上のQRを見せるか、「追加」からリンクを送ります。QRは、Tripごとにちがいます。")),
        .init(id: 3, q: String(localized: "いやな写真やメッセージがある"), a: String(localized: "投稿の「…」から報告できます。Lattagのチームが確認します。ブロックすると、おたがいの写真が見えなくなります。")),
    ]
}

struct SettingsV143Sheet: View {
    var name: String
    var username: String
    var avatar: UIImage?
    var blockedCount: Int
    var groupCount: Int = 0
    var onEdit: () -> Void = {}
    var onPhoto: () -> Void = {}
    var onClose: () -> Void = {}
    var onLoggedOut: () -> Void = {}

    @AppStorage("appleUserID") private var appleUserID = ""
    @AppStorage("appleFullName") private var appleFullName = ""
    @AppStorage("firebaseUID") private var firebaseUID = ""
    @AppStorage("firebaseEmail") private var firebaseEmail = ""
    @AppStorage("currentProfileID") private var currentProfileID = ""
    @AppStorage("isSetupCompleted") private var isSetupCompleted = false
    @State private var hapticsOn = AppHapticsSetting.level != .off
    @State private var showsNotif = false
    @State private var showsPlace = false
    @State private var showsBlocked = false
    @State private var showsHelp = false
    @State private var showsAbout = false               // S114:Lattagについて(プロモーション動画)
    @State private var showsContact = false            // 段階50:問い合わせ(1枚の シート)
    @State private var toast = LTToastCenter()
    @State private var legal: LegalLink?
    @State private var confirmLogout = false
    @State private var showsDelete = false
    @State private var confirmRegen = false            // F-G-03
    @State private var regenBusy = false
    @State private var showsReconnect = false          // F-A-14(段階19)
    @StateObject private var placeProvider = CapturePlaceProvider()
    // 段階47:鍵 / 公開(初期は 鍵)・ フォロワー / フォロー中 の 一覧(数は 出さない)
    @State private var myVisibility = MyVisibilityS47.shared
    @State private var showsVisibility = false
    @State private var followList: FollowListS47.Mode?
    @State private var showsWidgets = false            // 段階59:通知の 下の「ウィジェット」
    @State private var findByName = NameSearchSettingV83.local   // 質問28 = B:「名前で 見つかる」(初期 オン ・ サーバーと そろえる)

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // 段階59:題は 今の 書体(DisplayTitle)・ とじるは 部品(シートの 右上)。S116E:Apple の Large Title(SF Pro Bold 34)
                HStack(alignment: .center) {
                    DisplayTitle(text: "Settings", size: 52).accessibilityLabel(LTCopy.s59SettingsTitle)
                    Spacer()
                    LTCloseButton { onClose() }
                }.padding(.top, 16)
                // F-A-14(段階19):つなぎなおしが 要る 人には いちばん 上に 同じ 行(つなぐ まで いつでも)。段階59:注意の 印つき ・ 自分の 行の 上
                if AppleReconnectRulesV19.showsSettingsRow(needsReconnect: needsReconnect) {
                    group {
                        row(LTCopy.reconnectTitle, LTCopy.reconnectLead, systemImage: "exclamationmark.circle", danger: true) { LTHaptics.play(.sheet); showsReconnect = true }
                            .accessibilityIdentifier("settings.appleReconnect")
                    }.padding(.top, SettingsLookS116.groupGap)
                }
                // 段階59:いちばん 上に 自分(写真 ・ 名前 ・ @ID)。押すと 編集
                group { meRow }.padding(.top, SettingsLookS116.groupGap)
                group {
                    // F-G-09:行 全体で 切りかえる。Toggle には「振動」の 名前(見た目は 隠す)。S116E:説明の 2行目は 読み上げ だけ(見た目は 1行)
                    Button { setHaptics(!hapticsOn) } label: {
                        HStack(spacing: SettingsLookS116.iconGap) {
                            SettingsIconS116(symbol: "iphone.radiowaves.left.and.right")
                            Text("振動").font(SettingsLookS116.titleFont).foregroundStyle(LTColor.ink)
                            Spacer(minLength: 8)
                            Toggle("振動", isOn: Binding(get: { hapticsOn }, set: { setHaptics($0) }))
                                .labelsHidden().toggleStyle(V87Toggle()).allowsHitTesting(false)
                        }.padding(.horizontal, SettingsLookS116.rowInset).frame(minHeight: SettingsLookS116.rowHeight).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("振動")
                    .accessibilityValue(hapticsOn ? "オン" : "オフ")
                    .accessibilityHint(LTCopy.s59SettingsHapticsSub)
                    .accessibilityAddTraits(.isToggle)
                    .accessibilityIdentifier("settings.haptics")
                    divider
                    row(LTCopy.s59NotifTitle, nil, systemImage: "bell.fill", hint: NotifSwitchRulesV170.settingsSubtitle(isAPI: SocialBackend.isAPI)) { LTHaptics.play(.sheet); showsNotif = true }   // F-G-02:効く スイッチだけ
                    divider
                    // 段階59:ウィジェットの 入口(通知の 下)。案内の シートは 何度でも ひらける
                    row(LTCopy.s59SettingsWidget, nil, systemImage: "square.grid.2x2.fill", hint: LTCopy.s59SettingsWidgetSub) { LTHaptics.play(.sheet); showsWidgets = true }
                        .accessibilityIdentifier("settings.widgets")
                    divider
                    row(String(localized: "場所"), nil, systemImage: "location.fill", hint: String(localized: "写真につける場所の、いつもの設定")) { LTHaptics.play(.sheet); placeProvider.request(); showsPlace = true }
                }.padding(.top, SettingsLookS116.groupGap)
                if SocialBackend.isAPI {
                    group {
                        row(LTCopy.publicSettingsTitle, myVisibility.isPublic ? LTCopy.publicSettingsSubPublic : LTCopy.publicSettingsSubPrivate, systemImage: myVisibility.isPublic ? "globe" : "lock.fill") { LTHaptics.play(.sheet); showsVisibility = true }
                            .accessibilityIdentifier("settings.visibility")
                        if myVisibility.isPublic {                              // フォロワーは 公開垢 だけ(鍵に すると 全員 外れる)
                            divider
                            row(LTCopy.publicFollowers, nil, systemImage: "person.2.fill", hint: LTCopy.publicFollowersSub) { LTHaptics.play(.sheet); followList = .followers }
                        }
                        divider
                        row(LTCopy.publicFollowing, nil, systemImage: "person.crop.circle.badge.checkmark", hint: LTCopy.publicFollowingSub) { LTHaptics.play(.sheet); followList = .following }
                        divider
                        findByNameRow
                    }.padding(.top, SettingsLookS116.groupGap)
                    .task { if let v = await LattagFriends.discoverable() { findByName = v; NameSearchSettingV83.local = v } }   // サーバーの 値に そろえる
                    footer(LTCopy.searchFindByNameSub)                         // S116E:スイッチの 説明は 板の 下の 小さな 字(Apple の 設定と 同じ)
                }
                group {
                    row(LTCopy.s50BlockedTitle, nil, systemImage: "hand.raised.fill", hint: LTCopy.s50BlockedRowSub) { LTHaptics.play(.sheet); showsBlocked = true }
                        .accessibilityIdentifier("settings.blocked")
                    divider
                    if SocialBackend.isAPI {                                   // F-G-03:すぐ友だちの リンクを 止めて 作りなおす(確かめて から)
                        row(InviteRegenRulesV170.rowTitle, regenBusy ? InviteRegenRulesV170.busyNote : nil, systemImage: "link", hint: String(localized: "前のリンクは使えなくなります")) { guard !regenBusy else { return }; LTHaptics.play(.warning); confirmRegen = true }
                        divider
                    }
                    row(LTCopy.s114AboutTitle, nil, systemImage: "play.rectangle.fill", hint: LTCopy.s114AboutWatch) { LTHaptics.play(.sheet); showsAbout = true }   // S114:Lattagについて(動画)
                        .accessibilityIdentifier("settings.about")
                    divider
                    row(String(localized: "困ったときは"), nil, systemImage: "questionmark.circle.fill", hint: String(localized: "よくある質問")) { LTHaptics.play(.sheet); showsHelp = true }
                    divider
                    row(LTCopy.s50ContactRow, nil, systemImage: "envelope.fill", hint: LTCopy.s50ContactRowSub) { LTHaptics.play(.sheet); showsContact = true }   // 段階50(審査 1.2):アプリの 中の 問い合わせ先
                        .accessibilityIdentifier("settings.contact")
                }.padding(.top, SettingsLookS116.groupGap)
                group {
                    row(String(localized: "利用規約"), nil, systemImage: "doc.text.fill") { LTHaptics.play(.sheet); legal = .terms }
                    divider
                    row(String(localized: "プライバシー"), nil, systemImage: "lock.shield.fill") { LTHaptics.play(.sheet); legal = .privacy }
                    divider
                    HStack(spacing: SettingsLookS116.iconGap) {
                        SettingsIconS116(symbol: "globe")
                        Text("言語").font(SettingsLookS116.titleFont).foregroundStyle(LTColor.ink)
                        Spacer()
                        HStack(spacing: 0) { seg("日本語", on: !AppLanguage.isEnglish); seg("English", on: AppLanguage.isEnglish) }.padding(2).background(Color.white.opacity(0.08), in: Capsule())
                    }.padding(.horizontal, SettingsLookS116.rowInset).frame(minHeight: SettingsLookS116.rowHeight)
                }.padding(.top, SettingsLookS116.groupGap)
                // S116E:ログアウトは 1行の 板の まん中に 赤い 字(Apple の「サインアウト」と 同じ)
                group {
                    Button { LTHaptics.play(.warning); confirmLogout = true } label: {
                        Text("ログアウト").font(LTFont.ui(17, weight: .regular)).foregroundStyle(LTColor.danger).frame(maxWidth: .infinity).frame(minHeight: SettingsLookS116.rowHeight).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.padding(.top, SettingsLookS116.groupGap)
                Button { LTHaptics.play(.tap); showsDelete = true } label: {
                    Text("アカウントを消す").font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 48)
                }.buttonStyle(.plain).padding(.top, 8)
                Text("Lattag \(Self.version)").font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 2).padding(.bottom, 40)
            }.padding(.horizontal, 16)
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .ltToastHost(.underBar, center: toast)
        .sheet(isPresented: $showsNotif) { NotifSettingsV111View(onClose: { showsNotif = false }).ltSheet() }     // CLAUDE v104:中身の 高さ
        .sheet(isPresented: $showsWidgets) { WidgetGuideV96Sheet(firstTime: false) { showsWidgets = false } }
        .sheet(isPresented: $showsPlace) {
            PlaceSheetV143(provider: placeProvider) { showsPlace = false }
                .ltSheet()   // S107:中身の 高さ(v104)
        }
        .sheet(isPresented: $showsBlocked) {                       // 段階50:API モードは サーバーの 一覧(GET /v1/blocks)・ 解除は DELETE
            BlockedListS50 { showsBlocked = false }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
        .sheet(isPresented: $showsContact) {
            ContactSheetS50 { toast.show(LTCopy.s50ContactSent, kind: .success) }
        }
        .sheet(isPresented: $showsVisibility) {
            VisibilitySheetS47(current: myVisibility.value, onDone: { myVisibility.set($0) })
                .sheetFitsContent(allowsLarge: false, background: LTColor.sheet).presentationCornerRadius(LTRadius.sheet)
        }
        .sheet(item: Binding(get: { followList.map(FollowListItemS47.init) }, set: { followList = $0?.mode })) { item in
            FollowListS47(mode: item.mode) { followList = nil }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
        .task { if SocialBackend.isAPI { await myVisibility.refresh() } }
        .sheet(isPresented: $showsReconnect) { AppleReconnectSheet() }
        .sheet(isPresented: $showsHelp) {
            HelpSheetV143(onClose: { showsHelp = false }, onContact: { showsHelp = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showsContact = true } })
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
        .sheet(isPresented: $showsAbout) { AboutLattagCardS114 { showsAbout = false }.ltSheet() }
        .legalSheet($legal)
        .sheet(isPresented: $showsDelete) { AccountDeletionView(groupCount: groupCount, onDeleted: { signOutState(); onLoggedOut() }) }
        .confirmationDialog(InviteRegenRulesV170.confirmTitle, isPresented: $confirmRegen, titleVisibility: .visible) {
            Button(InviteRegenRulesV170.confirmButton, role: .destructive) { regenerateInvite() }
            Button("やめる", role: .cancel) {}
        } message: { Text(InviteRegenRulesV170.confirmMessage) }
        .confirmationDialog(LTCopy.s59SettingsLogoutTitle, isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("ログアウト", role: .destructive) { signOutState(); onLoggedOut() }
            Button("やめる", role: .cancel) {}
        } message: { Text(LTCopy.s59SettingsLogoutBody) }
    }

    /// F-G-03:招待リンクを 作りなおす。返事の あとで 1行(成功 = success・失敗 = warning)
    private func regenerateInvite() {
        guard !regenBusy else { return }
        regenBusy = true
        Task { @MainActor in
            let u = await LattagInvite.regenerate()
            regenBusy = false
            LTHaptics.play(u != nil ? .success : .warning)
            // 段階59:知らせは 共通の トースト(読み上げも 部品が する)
            toast.show(u != nil ? InviteRegenRulesV170.doneNote : InviteRegenRulesV170.failedNote, kind: u != nil ? .success : .error)
        }
    }

    /// 「名前で 見つかる」の 行(振動の 行と 同じ 形 ・ 行 全体で 切りかえる)。オフでも @ID ぴったり では 見つかる
    private var findByNameRow: some View {
        Button { setFindByName(!findByName) } label: {
            HStack(spacing: SettingsLookS116.iconGap) {
                SettingsIconS116(symbol: "magnifyingglass")
                Text(LTCopy.searchFindByName).font(SettingsLookS116.titleFont).foregroundStyle(LTColor.ink)
                Spacer(minLength: 8)
                Toggle(LTCopy.searchFindByName, isOn: Binding(get: { findByName }, set: { setFindByName($0) }))
                    .labelsHidden().toggleStyle(V87Toggle()).allowsHitTesting(false)
            }.padding(.horizontal, SettingsLookS116.rowInset).frame(minHeight: SettingsLookS116.rowHeight).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.searchFindByName)
        .accessibilityValue(findByName ? "オン" : "オフ")
        .accessibilityHint(LTCopy.searchFindByNameSub)
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("settings.findByName")
    }

    /// 先に 切りかえて サーバーへ。送れなければ もどして 知らせる
    private func setFindByName(_ on: Bool) {
        let before = findByName
        findByName = on; NameSearchSettingV83.local = on
        LTHaptics.play(.tap)
        Task { @MainActor in
            guard !(await LattagFriends.setDiscoverable(on)) else { return }
            findByName = before; NameSearchSettingV83.local = before
            LTHaptics.play(.warning)
            toast.show(LTCopy.s59ShareSaveFailed, kind: .error)
        }
    }

    /// F-G-09:オンに もどした 時は いつも「しっかり」(ひかえめ だと さわる 段も 確認も 鳴らない)。
    private func setHaptics(_ on: Bool) {
        hapticsOn = on
        AppHapticsSetting.level = AppHapticsSetting.levelAfterSwitch(on: on)
        if on { LTHaptics.play(.tap) }
    }

    private static var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    /// S116E:Apple の 設定と 同じ 板(塗り 1色 ・ ふちの 線 なし ・ 角丸 24)
    private func group<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0, content: c).background(SettingsLookS116.cell, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
    }
    /// 行の 区切り:字の 頭から 右へ(印の 下には 引かない ・ Apple の 一覧と 同じ)
    private var divider: some View { Rectangle().fill(LTColor.hairline2).frame(height: 0.5).padding(.leading, SettingsLookS116.dividerInset) }
    /// 板の 下の 小さな 説明(Apple の 設定の フッター)
    private func footer(_ t: String) -> some View {
        Text(t).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, SettingsLookS116.rowInset).padding(.top, 8)
    }

    /// 段階59:自分の 行(丸い 写真 48 ・ 名前 ・ @ID ・ >)。押すと プロフィールの 編集
    private var meRow: some View {
        Button { LTHaptics.play(.sheet); onEdit() } label: {
            HStack(spacing: 14) {
                LTAvatar(name: name, id: username, image: avatar, size: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name.isEmpty ? Brand.name : name).font(LTFont.ui(20, weight: .semibold)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
                    Text(username.isEmpty ? LTCopy.s59SettingsNoHandle : "@\(username)").font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1)
                }
                Spacer(minLength: 8)
                SettingsChevronS116()
            }
            .padding(.horizontal, SettingsLookS116.rowInset).padding(.vertical, 12).frame(minHeight: 84).contentShape(Rectangle())
        }
        .buttonStyle(LTPressStyle(.button, haptic: nil))
        .accessibilityLabel(username.isEmpty ? name : "\(name)、@\(username)")           // ボタンが 中の 字を まとめる(要素を 2つに しない)
        .accessibilityHint(LTCopy.s59SettingsMeHint)
        .accessibilityIdentifier("settings.me")
    }

    /// S116E:1行(左に 印の 小さな 板 ・ 題 17 ・ 状態の 2行目は ある 時 だけ ・ 右に >)。説明は 読み上げの ヒントに 回す(画面の 字を へらす)
    private func row(_ title: String, _ sub: String?, systemImage: String, danger: Bool = false, hint: String? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: SettingsLookS116.iconGap) {
                SettingsIconS116(symbol: systemImage, tint: danger ? LTColor.danger : LTColor.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(SettingsLookS116.titleFont).foregroundStyle(LTColor.ink).fixedSize(horizontal: false, vertical: true)
                    if let sub { Text(sub).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                SettingsChevronS116()
            }
            .padding(.horizontal, SettingsLookS116.rowInset).padding(.vertical, sub == nil ? 0 : 8)
            .frame(minHeight: SettingsLookS116.rowHeight).contentShape(Rectangle())
        }
        .buttonStyle(LTPressStyle(.button, haptic: nil))
        .accessibilityHint(hint ?? "")
    }

    private func seg(_ t: String, on: Bool) -> some View {
        Button { LTHaptics.play(.select); if !on { AppLanguage.openSystemSettings() } } label: {
            Text(t).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(on ? LTColor.bg : LTColor.ink2).padding(.horizontal, 14).frame(height: 32).background(on ? Color.white : .clear, in: Capsule())
                .frame(minHeight: LTSpacing.minTap).contentShape(Capsule())
        }.buttonStyle(.plain)
    }

 
    /// F-A-14:appleUserID ・ firebaseUID(AppStorage)が 変わると 行も 消える
    private var needsReconnect: Bool { !appleUserID.isEmpty && firebaseUID.isEmpty && AppleFirebaseAuth.needsReconnect }

    private func signOutState() {
        LattagAccount.signOutCleanup()          // lattag-server:この 端末の 通知を 止め、Friend・写真の 控えを 消す(API モードだけ)
        MyVisibilityS47.reset()                 // 段階47:次の 人は 鍵から
        appleUserID = ""; appleFullName = ""; firebaseUID = ""; firebaseEmail = ""; currentProfileID = ""; isSetupCompleted = false
    }
}

/// S116E:設定の 見た目(Apple の 設定の 一覧:板 1色 ・ 行 52 ・ 左に 角丸の 印 ・ 区切りは 字の 頭から)
enum SettingsLookS116 {
    static let rowHeight: CGFloat = 52
    static let rowInset: CGFloat = 16
    static let iconSize: CGFloat = 30
    static let iconGap: CGFloat = 14
    static let groupGap: CGFloat = 24
    static var dividerInset: CGFloat { rowInset + iconSize + iconGap }
    static let cell = LTColor.surface3
    static var titleFont: Font { LTFont.ui(17, weight: .regular) }
}

/// S116E:行の 左の 印(白 14% の 角丸の 板 + 白い SF Symbol。iOS の 色を 使わない 単色の 印)
struct SettingsIconS116: View {
    let symbol: String
    var tint: Color = LTColor.ink
    var body: some View {
        Image(systemName: symbol).font(LTFont.fixed(15, weight: .semibold)).foregroundStyle(tint)
            .frame(width: SettingsLookS116.iconSize, height: SettingsLookS116.iconSize)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// S116E:行の 右の >(Apple の 一覧と 同じ 細い 灰)
struct SettingsChevronS116: View {
    var body: some View {
        Image(systemName: "chevron.right").font(LTFont.fixed(14, weight: .semibold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
    }
}

/// 「名前で 見つかる」の 端末の 控え(CloudKit の UserDirectory も 同じ キーを 読む ・ 初期 オン = v94)
enum NameSearchSettingV83 {
    static let key = "privacy.discoverableByName"
    static var local: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

struct HelpSheetV143: View {
    var onClose: () -> Void
    /// 段階50:問い合わせの シートへ(設定が ひらく)
    var onContact: () -> Void = {}
    @State private var open: Int? = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    DisplayTitle(text: "Help", size: 52)
                    Spacer()
                    LTCloseButton { onClose() }
                }.padding(.top, 16).padding(.bottom, 6)
                ForEach(HelpRulesV143.faq) { item in
                    let on = open == item.id
                    VStack(alignment: .leading, spacing: 10) {
                        Button { LTHaptics.play(.select); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { open = on ? nil : item.id } } label: {
                            HStack {
                                Text(item.q).font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(LTColor.ink3)
                                    .rotationEffect(.degrees(on ? 180 : 0))
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                        if on { Text(item.a).font(LTFont.ui(15, weight: .regular)).foregroundStyle(LTColor.ink2).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12).background(SettingsLookS116.cell, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
                }
                // 段階50:アプリの 中の 問い合わせ(メールは 使わない ・ Worker に 送る)
                Button { LTHaptics.play(.tap); onContact() } label: {
                    HStack(spacing: 8) { Image(systemName: "paperplane"); Text(LTCopy.s50ContactHelpButton) }.font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.ink)
                        .frame(maxWidth: .infinity).frame(height: 56).background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
                }.buttonStyle(LTPressStyle(.button, haptic: nil)).padding(.top, 6)
                .accessibilityIdentifier("help.contact")
            }.padding(.horizontal, 16).padding(.bottom, 30)
        }
        .preferredColorScheme(.dark)
    }
}
