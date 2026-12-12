import SwiftUI
import SwiftData
import AuthenticationServices
import PhotosUI

/// P01:はじめての設定(モック v64:in → mail → sent → name → tag → fr → nt → go)。
/// 見た目と 流れだけ モックに 合わせ、保存・認証・通知の しくみは これまでの OnboardingFlowView と 同じ もの(UserProfile ・ FirebaseAuthService ・ DailyOpenNotification)を 使う。
struct OnboardingV64View: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(OnboardingStorage.stepKey) private var savedStep: String = ""
    @AppStorage(OnboardingStorage.completedKey) private var onboardingCompleted = false
    @AppStorage("isSetupCompleted") private var isSetupCompleted = false
    @AppStorage("isProfileSetupCompleted") private var isProfileSetupCompleted = false
    @AppStorage("hasSeenWelcomeOnboarding") private var hasSeenWelcomeOnboarding = false
    @AppStorage("hasCompletedSurvey") private var hasCompletedSurvey = false
    @AppStorage("hasSeenAboutLaterIntro") private var hasSeenAboutLaterIntro = false
    @AppStorage("appleUserID") private var appleUserID: String = ""
    @AppStorage("firebaseUID") private var firebaseUID: String = ""
    @AppStorage("firebaseEmail") private var firebaseEmail: String = ""
    @AppStorage("currentProfileID") private var currentProfileID: String = ""
    @AppStorage("userName") private var userName: String = ""
    @AppStorage("userID") private var userID: String = ""

    @Query private var profiles: [UserProfile]

    // 場面
    @State private var step: OBStep = .signin
    @State private var handle = ""
    @State private var handleState: HandleService.Availability = .unknown
    @State private var idShake = 0
    /// 段階77:@ID を 1回でも たしかめ おえたか(.unknown が「まだ」か「電波なし ・ 時間切れ」かを 分ける)
    @State private var handleChecked = false
    /// 段階77:はじめの @ID を えらんで いる 間(使われて いない 物を たしかめて から 入れる)
    @State private var pickingHandle = false
    @State private var started = false
    /// S114:段の 中身の 出し入れ(物 → 入力 → ボタン)と 向き(進む = +1 下から ・ もどる = -1 上から)
    @State private var rollPhase: OBRollRulesS114.Phase = .shown
    @State private var rollDir: CGFloat = 1
    /// S114:左右の フィルムの ふち(巻きあげの 位置 ・ ふちの コマの 番号)
    @State private var railShift: CGFloat = 0
    @State private var railFrame = 0
    /// S113:@ID が とれた 回数(大きな @ID に 消印を 押す)・ はんこの 間は つぎへを 受けない
    @State private var stampGen = 0
    @State private var stamping = false
    @State private var transitioning = false

    // 入力
    @State private var name = ""
    /// v81:アイコン(プロフィール写真)。とばしても よい(1文字 + 色)
    @State private var iconData: Data?
    @State private var showsIcon = false
    /// 2026-12-08:チェキに 写す アイコン(シートが 閉じきってから 入れる = 見て いる 前で 現像する)
    @State private var iconImage: UIImage?
    @State private var pendingIcon: (image: UIImage?, set: Bool) = (nil, false)
    /// タグの 段で 色を えらびなおした(チェキは アイコンで なく 色に もどす)
    @State private var colorChosen = false
    /// チェキを 押した 時に 名前を 打って いた(シートを 閉じたら キーボードを もどす)
    @State private var refocusName = false
    @State private var tags: [String] = []          // 「#」なしで 保存(TagRules と 同じ)
    @State private var customDraft = ""
    @State private var addingTag = false
    @State private var photo: UIImage?
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var email = ""
    @State private var sentAddress = ""
    @State private var invitedBy: String?
    @State private var requestedInvite = false
    @State private var invitedRecord: String?
    @FocusState private var focus: Field?
    enum Field { case name, mail, tag }

    // 状態
    @State private var busy = false
    @State private var toastCenter = LTToastCenter()      // F-G-08:知らせは 1つの 部品(初回設定は 下の ボタンの 上)
    @State private var legalLink: LegalLink?
    @AppStorage("hideEmailOnApple") private var hideEmail = true
    @State private var appleError = false
    @State private var appleGlow = false
    @State private var showingShare = false
    @State private var preparedShare: LattagShareItem?       // F-D-03:API の 時は 行き先で direct / story を 分けた 物だけ
    @State private var shareBusy = false
    @State private var showsContacts = false
    /// 段階8(F-A-04):［LINEで送る］を 押して リンクを 待って いる 間
    @State private var lineBusy = false
    /// 段階8(F-A-02):連絡先の SMS に 入れる direct の リンク(ストアの URL には 落とさない)
    @State private var contactsLink = ""
    /// 段階8(F-A-02):この 設定で サーバーに 登録 / そろえた 名前・@ID・タグ(リンクを 作る 前提)。
    /// 友だちの 段から もどって 変えたら ちがう ので もう一度 送る
    @State private var accountSent: OnboardingSetupAccountRules.Sent?
    /// 段階8(F-A-05):/i/<コード> で 来た 人の 招待(サインインの 直後に 名前で 出し、友だちの 段で 1タップ)
    @State private var codeInvite: OnboardingInviteRulesV170.CodeInvite?
    @State private var codeInviteLoading: String?
    @State private var codeInviteFace: UIImage?            // 段階79:招待した 人の アイコン(無ければ 頭文字)
    @State private var isCheckingAccount = false
    @State private var finishStart: Date?
    /// F-A-07:通知の 許可の 結果(nil = まだ 聞いて いない ・「あとで」)
    @State private var ntResult: DailyOpenNotification.AuthorizationResult?
    /// F-A-01:キーボードが 出て いるか(位置は 計算しない。上に のる 物は safeAreaInset と VStack に まかせる)
    @State private var kbShown = false


    /// 名前を 書くと ハッシュで 決まり、色の 丸で えらびなおせる(モックの OB.col)
    @State private var col = 0
    private var colors: (Color, Color) { OB.palette[col] }
    private var initial: String { name.first.map(String.init) ?? "" }
    /// 名前 / ID を 打って いる 間(キーボードが 出て いる)。物を 小さく して、入力欄を その すぐ 下へ
    private var editing: Bool { (step == .name || step == .id) && kbShown }
    private var validName: Bool { OnboardingRules.validateName(name).problem == nil }

    /// 最後の 演出で # の レンズを ぬける 間:この 画面の 地と 中身を 消して、うしろの Home を レンズの 穴から 見せる
    private var lensOpen: Bool { finishStart != nil && OnboardingRuntime.shared.throughLens }

    /// プリント(タグの 段)に 写す 写真:タグの 段で えらんだ 写真 → アイコン(色を えらびなおしたら 色)
    private var printPhoto: UIImage? { photo ?? (colorChosen ? nil : iconImage) }
    private var printModel: OBPrintS114.Model {
        OBPrintS114.Model(initial: initial, colors: colors, photo: printPhoto, name: name, handle: handle, tags: tags)
    }

    var body: some View {
        ZStack {
            stage.opacity(lensOpen ? 0 : 1)
            if let finishStart {
                OBMorningV143(name: name, start: finishStart, onDone: completeFinish).ignoresSafeArea().transition(.opacity)
            }
            if let item = toastCenter.item {
                LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                    .padding(.horizontal, 24)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 190)
                    .id(item.id)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(OB.bg.opacity(lensOpen ? 0 : 1).ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in kbShown = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in kbShown = false }
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .onAppear(perform: start)
        .onChange(of: appleUserID) { _, _ in handleSignInChange() }
        .onChange(of: firebaseUID) { _, _ in handleSignInChange() }
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .onReceive(NotificationCenter.default.publisher(for: .lattagInvitePending)) { _ in loadCodeInviter(announce: step != .fr) }   // F-A-05:とちゅうで リンクを ひらいた
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .legalSheet($legalLink)
        .sheet(isPresented: $showsIcon, onDismiss: iconSheetClosed) {
            IconPickerV81Sheet(name: name, current: iconImage, recent: [], onSave: { d in
                iconData = d; pendingIcon = (d.flatMap { UIImage(data: $0) }, true)
            }, onClose: { showsIcon = false })
                .ltSheet(fit: false)
        }
        .sheet(isPresented: $showingShare) { ShareSheet(activityItems: shareItems) { _ in } }
        .sheet(isPresented: $showsContacts) {
            ContactInviteV144View(link: contactsLink.isEmpty ? inviteLinkText : contactsLink) { showsContacts = false }         // 閉じたら FRIENDS の 段に もどる
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        }
    }

    // MARK: - 画面(S114:左右に フィルムの ふち ・ 中は 上から 1本の 縦の 列 = 上の 列 → 物 → 入力 → ボタン)

    private var stage: some View {
        ZStack {
            // うしろ(画面 いっぱい ・ キーボードでも 動かない)
            OB.bg.ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { focus = nil }
            HStack(spacing: 0) {
                OBFilmRailS114(shift: railShift, frame: railFrame, leading: true)
                Spacer(minLength: 0)
                OBFilmRailS114(shift: railShift, frame: railFrame, leading: false)
            }
            .ignoresSafeArea()
            // 前(下は キーボード / ホームバーの 上まで)。物の 大きさは 置かれた 箱から 決める(決めうちの 位置 ・ 画面の 高さは 読まない)
            GeometryReader { g in
                VStack(spacing: 0) {
                    topBar.padding(.top, g.safeAreaInsets.top > 24 ? 0 : 12)
                    GeometryReader { box in
                        scene(box.size).frame(width: box.size.width, height: box.size.height)
                    }
                    .obRoll(rollPhase, dir: rollDir, order: 0)
                    inputs
                        .obRoll(rollPhase, dir: rollDir, order: 1)
                    bottomButtons
                        .obRoll(rollPhase, dir: rollDir, order: 2)
                }
                .padding(.horizontal, OBFilmRailS114.width)
                .animation(reduceMotion ? nil : .timingCurve(0.3, 1.1, 0.4, 1, duration: 0.38), value: editing)
            }
        }
    }

    /// 上の 列:サインインは「Lattag」・ ほかは もどる + 進みバー(段階59:進みの 部品は OBProgressV134 の 1つ)
    private var topBar: some View {
        ZStack {
            if let n = OBProgressRulesS59.filled(step) {
                OBProgressV134(filled: n, onBack: step.back.map { b in { go(b, back: true) } }).transition(.opacity)
            } else {
                Text(Brand.name).font(LTFont.fixed(30, weight: .black)).tracking(-0.065 * 30).foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader).transition(.opacity)
            }
        }
        .frame(height: 52)
        .animation(.easeOut(duration: 0.3), value: OBProgressRulesS59.filled(step) == nil)
    }

    // MARK: - 物(段ごとに 1つ)

    @ViewBuilder
    private func scene(_ box: CGSize) -> some View {
        switch step {
        case .signin: signinScene(box)
        case .mail, .sent, .q, .why: EmptyView()   // v104:メールの リンクは やめた / v134:質問と 理由は 流れから 外した
        case .name: nameScene(box)
        case .id:
            OBHandlePosterS114(handle: handle, stamp: stampGen, compact: editing || box.height < 230)
                .padding(.horizontal, 24)
        case .tag: tagScene(box)
        case .fr: envelopeScene(box)
        case .nt: OBLockScreenS114(k: min(1, max(0.5, box.height / 400)))
        case .go: OBShutterGoS114(onFinish: beginFinish, k: min(1, max(0.55, box.height / 470)))
        }
    }

    /// サインイン:ななめの フィルムの 帯(まんなかが あしたの 9:00 の コマ)+ 見出し。低い 画面 ・ 大きな 文字では 見出し だけ
    private func signinScene(_ box: CGSize) -> some View {
        let k = min(1, max(0.62, box.height / 420))
        return ViewThatFits(in: .vertical) {
            VStack(spacing: 18 * k) {
                OBStripHeroS114(k: k)
                signinHeadline(size: 40 * k)
            }
            signinHeadline(size: 34 * k)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 見出し:「昨日を共有する」(明朝)+ 大きな「SNS」(セリフの 斜体 ・ この 画面の 1語)
    private func signinHeadline(size: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text("昨日を共有する").font(LGFont.mincho(size)).foregroundColor(.white)
            Text("SNS").font(Typo.title(size * 2.3, italic: true)).tracking(-0.02 * size * 2.3).foregroundColor(.white)
                .frame(height: size * 2.05)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .ignore).accessibilityLabel("昨日を共有するSNS").accessibilityAddTraits(.isHeader)
    }

    /// 名前:レンズの アイコン(押すと 写真を えらぶ)+ 打った 名前が 大きく 1字ずつ 落ちる
    private func nameScene(_ box: CGSize) -> some View {
        let avatar = min(150, max(60, box.height * (editing ? 0.5 : 0.42)))
        let nameSize = min(66, max(30, box.height * (editing ? 0.26 : 0.19)))
        return VStack(spacing: editing ? 6 : 20) {
            Button(action: pickIcon) {
                OBLensAvatarS114(initial: initial, colors: colors, image: iconImage, size: avatar)
            }
            .buttonStyle(LTPressStyle(.icon, haptic: nil))                        // 押すと しずむ(振動は pickIcon で 1回)
            .accessibilityLabel(LTCopy.onboardingNameIconPick)
            .accessibilityIdentifier("ob.cheki")
            OBKineticNameS114(name: name, maxSize: nameSize, width: box.width - 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// タグ:自分の プリント(押すと 写真を えらぶ)。えらんだ タグが シールに なって 飛んで 貼られる
    private func tagScene(_ box: CGSize) -> some View {
        let natural = OBPrintS114.size
        let k = min(1, max(0.3, (box.height - 16) / natural.height))
        return Button { Haptics.play(.pop); showPhotoPicker = true } label: {
            OBPrintS114(model: printModel, slots: true)
        }
        .buttonStyle(LTPressStyle(.card, haptic: nil))
        .rotationEffect(.degrees(-3))
        .scaleEffect(k)
        .frame(width: natural.width * k, height: natural.height * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(String(localized: "写真をえらぶ"))
        .accessibilityIdentifier("ob.print")
    }

    /// 友だち:Home と 同じ 封筒(差出人 = 自分 ・ 消印 = きょう)。見る だけ
    private func envelopeScene(_ box: CGSize) -> some View {
        let k = min(0.92, max(0.45, min((box.width - 40) / ZeroFriendsLayoutV172.envW, (box.height - 24) / ZeroFriendsLayoutV172.envH)))
        return ZeroEnvelopeLayerV172(inbox: false, name: name, k: k, postmark: ZeroFriendsStateV172.postmark(Date()))
            .frame(width: ZeroFriendsLayoutV172.envW * k, height: ZeroFriendsLayoutV172.envH * k)
            .rotationEffect(.degrees(-2.5))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    private func pickIcon() {
        Haptics.play(.click)
        refocusName = focus == .name
        focus = nil
        showsIcon = true
    }

    /// アイコンの シートが 閉じきった:えらんだ 写真を レンズに 写す(膜が うすく なる = 現像)・ 打って いた なら キーボードを もどす
    private func iconSheetClosed() {
        if pendingIcon.set {
            let img = pendingIcon.image
            pendingIcon = (nil, false)
            colorChosen = false
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.7)) { iconImage = img }
            if img != nil { Haptics.play(.soft) }
        }
        if refocusName, step == .name { refocusName = false; focus = .name }
    }

    // MARK: - 入力(物の 下 ・ 1段に 1行 まで)

    @ViewBuilder
    private var inputs: some View {
        switch step {
        case .signin, .mail, .sent, .q, .why, .go: EmptyView()
        case .name:
            VStack(spacing: 0) {
                nameField
                if !editing {
                    Text("\(Brand.name)でよばれるなまえ").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(OB.sub)
                        .lineLimit(1).minimumScaleFactor(0.75).padding(.top, 10).transition(.opacity)
                }
            }
            .padding(.horizontal, 28).padding(.bottom, 12)
        case .id:
            VStack(spacing: 0) {
                HandleField(text: $handle, ownerKey: idOwnerKey, suggestions: HandleRules.suggestions(fromName: name), autofocus: true, shortStatus: true,
                            hint: LTCopy.handleHint, preparing: pickingHandle) { handleState = $0; handleChecked = true }                               // F-A-08:キーボードが 出て いても 説明は 入力欄の すぐ 下に のこす
                    .modifier(IDFieldShakeV144(count: idShake))
                // 下の 1行(使える 字。キーボードが 出たら 消す)。何に 使うか・変えられるかは 入力欄の すぐ 下(F-A-08)
                if !editing, handleState != .taken {                                                   // 使われてる 時は 候補の 列が ここに 来る
                    Text("半角の英数字と _ . ・3〜20文字").font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.top, 14).transition(.opacity)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 14)
        case .tag:
            VStack(spacing: 0) {
                tagCounter
                swatches.padding(.top, 4)
                OBFlow(spacing: 8, rowSpacing: 2) { chips }
                    .padding(12)
                    .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
                    .padding(.horizontal, 16).padding(.top, 6)
            }
            .padding(.bottom, 14)
        case .fr:
            VStack(spacing: 0) {
                // 段階59:見出しは よぶシートと 同じ「友だちをよぶ」(1行)。下は よぶシートと 同じ 共有先の 行(LINE は 下の 主ボタン)
                Text(LTCopy.s59OnbFrHeading).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.75).accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 12)
                if let codeInvite { codeInviteRow(codeInvite).padding(.bottom, 8) }  // F-A-05:/i/ の コードで 来た(古い /u/ の 行より 先)
                else if let invitedBy { inviteRow(invitedBy).padding(.bottom, 8) }
                // v144 F6 A:連絡先から 招待する(説明の シート → 許可 → 招待)。許可は ボタンを 押した 時に はじめて 聞く
                ShareTargetRow(target: .contacts, title: LTCopy.s59OnbContacts) { openContacts() }      // F-D-07:起きる ことに 合わせる(照合は しない・招待の 一覧)
                    .accessibilityIdentifier("ob.contacts")
                ShareTargetRow(target: .link, title: LTCopy.s59OnbLink, showsDivider: false) { openShare() }
                    .modifier(ShareBusyV164(busy: shareBusy))
                    .accessibilityIdentifier("ob.link")
            }
            .padding(.horizontal, 24).padding(.bottom, 12)
        case .nt:
            // 段階59:9:00 は 上の 見本の 時計 だけ。1行(来る 物:朝 ・ ラストコール ・ 友だち ・ Trip)
            Text(LTCopy.onboardingNotifySub).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
                .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.75)
                .accessibilityLabel(LTCopy.s59OnbNtHeading).accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 28).padding(.bottom, 18)
        }
    }

    /// 名前の 入力欄 + 字数(欄の 下 ・ 右)
    private var nameField: some View {
        VStack(alignment: .trailing, spacing: 0) {
            TextField("", text: $name, prompt: Text("なまえ").foregroundColor(OB.sub.opacity(0.6)))
                .font(Typo.ui(800, 19)).foregroundStyle(.white).tint(OB.accent).multilineTextAlignment(.center)
                .submitLabel(.next).focused($focus, equals: .name)
                .onSubmit { if validName { next() } }
                .onChange(of: name) { _, v in
                    if v.count > OnboardingRules.nameMaxLength { name = String(v.prefix(OnboardingRules.nameMaxLength)) }
                    // F-A-07:打鍵では 鳴らさない
                    col = v.isEmpty ? 0 : OB.colorIndex(for: v)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 20)
                .frame(minHeight: 54)
                .background(LTColor.surface2, in: Capsule())
                .overlay(Capsule().strokeBorder(focus == .name ? Color.white.opacity(0.75) : LTColor.hairline2, lineWidth: 1.5))   // 段階59:ふちは 白(ライムは 主ボタンと ＋ だけ)
            // v106 §2:字数は 欄の 下 ・ 右(上から 4pt)。欄の 中には 置かない
            Text("\(name.count) / \(OnboardingRules.nameMaxLength)").font(Typo.label(12)).foregroundStyle(LTColor.ink2).padding(.top, 4).padding(.trailing, 14).allowsHitTesting(false)
        }
    }

    /// 段階59:タグは 3つ 要る ことを 先に 言う(「3つえらぶ 0/3」・ 数は numericText で 動く)
    private var tagCounter: some View {
        HStack(spacing: 6) {
            Text(LTCopy.s59OnbTagPick)
            Text(verbatim: "\(min(tags.count, OnboardingTagRulesS59.needed))/\(OnboardingTagRulesS59.needed)")
                .monospacedDigit().contentTransition(.numericText(value: Double(tags.count)))
                .foregroundStyle(tags.count == OnboardingTagRulesS59.needed ? LTColor.ink : LTColor.ink2)
        }
        .font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
        .animation(reduceMotion ? nil : LTMotion.tap, value: tags.count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s59OnbTagCount(need: "\(OnboardingTagRulesS59.needed)", n: "\(tags.count)"))
        .accessibilityAddTraits(.isHeader)
    }

    /// プリントの 色(名前の 色 ・ えらびなおせる)+ 写真
    private var swatches: some View {
        HStack(spacing: 0) {
            ForEach(0..<OB.palette.count, id: \.self) { i in
                let on = printPhoto == nil && col == i
                Button { Haptics.play(.sel); pickColor(i) } label: {
                    Circle().fill(LinearGradient(colors: [OB.palette[i].0, OB.palette[i].1], startPoint: UnitPoint(x: 0.15, y: 0), endPoint: UnitPoint(x: 0.85, y: 1)))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(.white, lineWidth: on ? 2.5 : 0).padding(on ? -4 : 0))
                        .scaleEffect(on ? 1.08 : 1)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("色\(i + 1)").accessibilityAddTraits(on ? .isSelected : [])
            }
            Button { Haptics.play(.pop); showPhotoPicker = true } label: {
                Image(systemName: "camera.fill").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(LTColor.surface4, in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: photo != nil ? 2.5 : 0).padding(photo != nil ? -4 : 0))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("写真をえらぶ")
        }
        .frame(maxWidth: .infinity)
        .animation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.3), value: col)
    }

    /// シールの 台紙:貼った シールは はがれて 点線の 穴に なる(プリントに 飛んで いく)。もう一度 押すと もどる
    @ViewBuilder
    private var chips: some View {
        let custom = tags.map { "#" + $0 }.filter { !OB.tags.contains($0) }
        ForEach(OB.tags + custom, id: \.self) { t in
            let on = tags.contains(String(t.dropFirst()))
            Button { toggleTag(String(t.dropFirst())) } label: {
                Text(t).font(Typo.ui(800, 14)).foregroundStyle(on ? LTColor.ink2 : .white)
                    .padding(.horizontal, 14).frame(height: 38)
                    .background(on ? Color.clear : LTColor.surface3, in: Capsule())
                    .overlay(Capsule().strokeBorder(on ? LTColor.hairline2 : Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.4, dash: on ? [4, 4] : [])))
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(OBChipPress())
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        if addingTag {
            ZStack(alignment: .leading) {
                if customDraft.isEmpty { Text("#じぶんで").font(Typo.ui(800, 14)).foregroundStyle(OB.sub.opacity(0.5)) }
                TextField("", text: $customDraft)
                    .font(Typo.ui(800, 14)).foregroundStyle(.white).tint(OB.accent)
                    .focused($focus, equals: .tag).submitLabel(.done).onSubmit(commitCustomTag)
            }
            .padding(.horizontal, 14).frame(width: 120, height: 38)
                .overlay(Capsule().strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
                .frame(minHeight: 44)
        } else {
            Button { Haptics.play(.sel); addingTag = true; focus = .tag } label: {
                Text("+ じぶんで").font(Typo.ui(800, 14)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 38)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1.4))
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(OBChipPress())
        }
    }

    /// F-Z-03:規約 ・ プライバシーの リンク。別々の ボタンで、当たりは それぞれ 幅 ・ 高さ 44pt 以上(「・」の ぶん 間を あける)
    private var legalLinksRow: some View {
        HStack(spacing: 0) {
            Text("つづけると ").fixedSize()
            Button { legalLink = .terms } label: {
                Text("利用規約").underline().fixedSize().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.accessibilityAddTraits(.isLink).accessibilityLabel("利用規約")
            Text(" ・ ").fixedSize()
            Button { legalLink = .privacy } label: {
                Text("プライバシー").underline().fixedSize().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.accessibilityAddTraits(.isLink).accessibilityLabel("プライバシー")
        }
    }

    private func inviteRow(_ n: String) -> some View {
        HStack(spacing: 12) {
            Text(String(n.prefix(1))).font(LTFont.fixed(15, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 40, height: 40).background(LinearGradient(colors: [colors.0, colors.1], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(n).font(Typo.ui(800, 15)).foregroundStyle(.white)
                Text("招待してくれた").font(Typo.ui(500, 12)).foregroundStyle(OB.sub)
            }
            Spacer(minLength: 0)
            Button {
                requestedInvite.toggle(); Haptics.play(requestedInvite ? .pop : .tick)
            } label: {
                Text(requestedInvite ? LTCopy.actionRequested : LTCopy.actionRequest).font(Typo.ui(900, 13))
                    .foregroundStyle(requestedInvite ? OB.sub : LTColor.paperInk).padding(.horizontal, 16).frame(height: 36)
                    .background(requestedInvite ? Color.clear : Color.white, in: Capsule())
                    .overlay(Capsule().strokeBorder(requestedInvite ? OB.line : .clear, lineWidth: 1.2))
                    .frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(10).frame(minHeight: 60)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(LTColor.hairline2, lineWidth: 1.2))
    }

    // MARK: - 下の ボタン(キーボードの 上に のる)

    private var bottomButtons: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .signin:
                    VStack(spacing: 0) {
                        OBAppleCircle(busy: busy, glow: appleGlow, reduceMotion: reduceMotion) { startApple() }
                        // 2026-12-09:下の かたまり = 丸 → 字 → スイッチ → 説明 → 規約(あきは 4 / 22 / 8 / 4 ・ ライムは 丸の 輪と スイッチ だけ)
                        Text("Appleでつづける").font(Typo.ui(800, 15)).tracking(0.3).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 4)
                        HStack(spacing: 10) {
                            Image(systemName: hideEmail ? "eye.slash" : "eye").font(LTFont.fixed(14, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                                .contentTransition(.symbolEffect(.replace)).frame(width: 20)
                            Text("メールはかくす").font(Typo.ui(800, 13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).accessibilityHidden(true)   // スイッチが 同じ 名前を 読む
                            Toggle("メールはかくす", isOn: $hideEmail).labelsHidden().tint(HV.lime).scaleEffect(0.85)
                                .onChange(of: hideEmail) { _, _ in Haptics.play(.sel) }
                        }
                        .padding(.leading, 16).padding(.trailing, 6).frame(minHeight: 44)
                        .background(.white.opacity(0.06), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
                        .padding(.top, 18)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("メールはかくす").accessibilityValue(hideEmail ? "オン" : "オフ")
                        .accessibilityAddTraits(.isButton).accessibilityAction { hideEmail.toggle() }
                        Text(appleError ? "サインインできませんでした。もう一度どうぞ" : (hideEmail ? "Lattagはメールアドレスをうけとりません" : "Appleの画面でメールのあつかいをえらべます"))
                            .font(Typo.ui(500, appleError ? 13 : 12)).foregroundStyle(appleError ? LTColor.danger : OB.sub).multilineTextAlignment(.center).padding(.top, 8).frame(minHeight: 16)   // F-A-01:失敗の 文は 13pt
                        // F-Z-03:規約と プライバシーは 13pt ・ ink2 の 別々の ボタン(幅も 高さも 44pt 以上・マイナスの padding なし)。
                        // 1行に 入らない 幅(SE)では「に同意(13歳以上)」を 2行目に 送る(字は 変えない)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 0) { legalLinksRow; Text("に同意(13歳以上)").fixedSize() }
                            VStack(spacing: 0) { legalLinksRow; Text("に同意(13歳以上)") }   // 字は 1行の 時と 同じ キー
                        }
                        .font(Typo.ui(500, 13)).foregroundStyle(LTColor.ink2).buttonStyle(.ltPlain)
                    }
                    .padding(.bottom, 4)
                case .mail, .sent, .q, .why: EmptyView()
                case .name:
                    Button { next() } label: { Text("つぎへ") }.buttonStyle(OBButtonStyle()).disabled(!validName).padding(.bottom, editing ? 10 : 8)
                case .id:
                    Button { next() } label: { Text("つぎへ") }.buttonStyle(OBButtonStyle()).opacity(HandleService.canSubmit(handleState, checked: handleChecked) && !busy ? 1 : 0.45).padding(.bottom, editing ? 10 : 8)
                case .tag:
                    Button { next() } label: { Text("つぎへ") }.buttonStyle(OBButtonStyle()).opacity(tags.count == 3 ? 1 : 0.45).padding(.bottom, 8)
                case .fr:
                    // F-A-04:やって ほしい［LINEで送る］(direct の リンク)を ライムの 主ボタンに。「あとで」は かくさず 字だけの ボタン
                    VStack(spacing: 10) {
                        Button { Haptics.play(.pop); sendLine() } label: { Text(LTCopy.onboardingInviteLine) }
                            .buttonStyle(OBButtonStyle(kind: .lime)).modifier(ShareBusyV164(busy: lineBusy))
                            .accessibilityIdentifier("obLineSend")
                        Button { next() } label: { Text(OnboardingInviteRulesV170.skipTitle(connected: requestedInvite || codeInvite?.done == true)) }
                            .buttonStyle(OBButtonStyle(kind: .plain))
                    }.padding(.bottom, 4)
                case .nt:
                    VStack(spacing: 10) {
                        Button { allowNotifications() } label: { Text("通知をオンにする") }.buttonStyle(OBButtonStyle())
                        Button { Haptics.play(.soft); ntResult = nil; go(.go) } label: { Text("あとで") }.buttonStyle(OBButtonStyle(kind: .plain))
                    }.padding(.bottom, 4)
                case .go: EmptyView()        // F-A-18:はじめるは # の シャッターの ながおし(OBShutterGoS114)だけ
                }
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - 遷移

    /// S114:フィルムを 1コマ 巻く。中身は 出る(上へ ・ 0.18秒)→ 入る(進む = 下から / もどる = 上から ・ 物 → 入力 → ボタン の 順に 0.07秒ずつ)。
    /// 左右の ふちも 1コマ 動く(F-A-07:振動は 押した 時の 1つ だけ ・ 巻きあげは 鳴らさない)。
    /// 視差効果を減らす では 不透明度 だけ(OBRollRulesS114)。進みの 保存は 前と 同じ(段が かわった 時に 1回)
    private func go(_ s: OBStep, back: Bool = false) {
        guard !transitioning, s != step else { AuthLog.say("go(\(s)) 無視:移動中=\(transitioning) 今の step=\(step)"); return }
        AuthLog.say("go(\(s)) 開始(今は \(step))")
        focus = nil
        transitioning = true
        rollDir = back ? -1 : OBRollRulesS114.direction(from: step, to: s)
        rollPhase = .leaving                                                      // 中の 物が それぞれ 出て いく(obRoll)
        windRails(dir: rollDir)
        DispatchQueue.main.asyncAfter(deadline: .now() + OBRollRulesS114.leaveDuration + 0.02) {
            step = s; savedStep = s.rawValue
            AuthLog.say("7/ step を \(s) に した")
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { rollPhase = .arriving }                         // 入る 側に 置く(動かさない)
            // 新しい 段を 置いた 絵を 1度 出して から 入れる(すぐ だと 置く 前と まとまって、動かずに 出る ことが ある)
            DispatchQueue.main.asyncAfter(deadline: .now() + OBRollRulesS114.arriveGap) { rollPhase = .shown }
            arrive(s)
            DispatchQueue.main.asyncAfter(deadline: .now() + OBRollRulesS114.settleTime(reduceMotion: reduceMotion)) { transitioning = false }
        }
    }

    /// 左右の ふちを 1コマ 動かし、動きおわったら 動かさずに 0 へ もどす(番号を 1つ 進めるので つなぎ目は 見えない)
    private func windRails(dir: CGFloat) {
        let shift = OBRollRulesS114.railShift(dir: dir, reduceMotion: reduceMotion)
        guard shift != 0 else { return }
        withAnimation(.timingCurve(0.55, 0, 0.2, 1, duration: OBRollRulesS114.windDuration)) { railShift = shift }
        DispatchQueue.main.asyncAfter(deadline: .now() + OBRollRulesS114.windDuration + 0.02) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { railShift = 0; railFrame += dir > 0 ? 1 : -1 }
        }
    }

    /// はじめて ひらいた:サインインの 中身が 下から 入る(帯は 右から すべりこむ ・ OBStripHeroS114)
    private func entrance() {
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { rollDir = 1; rollPhase = .arriving }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { rollPhase = .shown }
    }

    private func arrive(_ s: OBStep) {
        // F-A-07:着いた 時の 振動は .go の 成功 1回 だけ(通知を 許可した 時)。.nt に 着いた 時は 押した 時の click だけ
        if s == .id { prefillHandle() }                                                                 // 再開した 時も 最初の ID を 入れる(たしかめて から)
        if s == .fr { loadInviter(); prepareInvites() }
        if OnboardingFeedbackRulesV170.arrivalSuccess(step: s, notification: ntResult) { Haptics.play(.success) }
        if s == .name || s == .mail {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { if step == s { focus = (s == .name ? .name : .mail) } }
        }
    }

    /// 「つぎへ」。F-A-07:入力を 確かめてから click か warning の 1つ だけ 鳴らす
    private func next() {
        guard !stamping else { return }                                          // S114:@ID の はんこを 見せて いる 間
        let idOK = HandleService.canSubmit(handleState, checked: handleChecked) && !busy
        if OnboardingFeedbackRulesV170.next(step: step, nameOK: validName, idOK: idOK, tagCount: tags.count) == .click { Haptics.play(.click) }
        switch step {
        case .name:
            // v144 F5:ID は 名前と 別の 段。名前から 作った ID を 最初に 入れて おく(自分で 書きかえたら 名前に ついて いかない)
            guard validName else { LTHaptics.play(.warning); return }
            confirmName()
            prefillHandle()                                                                            // 段階77:使われて いない 物を えらんで から 入れる
            go(.id)
        case .id:
            // v144 F5:使える ID に なるまで 進めない(押したら .warning + 欄が 横に ゆれる。文字の エラーは 出さない)
            // 段階77:たしかめが 時間切れ(電波なし)でも 押せる。とる 時(claim)に 公開DB で かぶりを たしかめる
            guard HandleService.canSubmit(handleState, checked: handleChecked), !busy else {
                LTHaptics.play(.warning); idShake += 1
                AccessibilityNotification.Announcement(HandleField.blockedReason(busy ? .ok : handleState, text: handle)).post()   // F-G-08:理由も 読む
                return
            }
            confirmHandle()
        case .tag:
            // v144 F1-4:TAG は 3つ そろうまで 進めない(押したら .warning)
            guard tags.count == 3 else { LTHaptics.play(.warning); say(String(localized: "タグを3つえらんでください"), .error); return }
            confirmTags(); go(.fr)
        case .fr: sendFriendRequest(); go(.nt)
        default: break
        }
    }

    // MARK: - 開始・再開

    private func start() {
        guard !started else { return }
        started = true
        name = UserProfile.current(from: profiles)?.name ?? userName
        // v144 F1-4:サインインして いる 人で、最後まで 終えた 人だけ Home へ(ログアウト中は サインインから)
        if onboardingCompleted, !appleUserID.isEmpty || !firebaseUID.isEmpty { markCompleted(); return }
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "debugOnbStep") {
            UserDefaults.standard.removeObject(forKey: "debugOnbStep")   // 1回だけ(起動引数の ときは 残る)
            if let inv = UserDefaults.standard.string(forKey: "debugInvite") { invitedBy = inv }
            if let n = UserDefaults.standard.string(forKey: "debugName") { name = n }
            if raw == "intro" { entrance(); return }                      // はじめて ひらいた 時の 入り
            if raw == "finish" { beginFinish(); return }   // うしろに Home も 用意する(レンズの 穴から 見える)
            if let s = OBStep(rawValue: raw) {
                step = s; railFrame = OBRollRulesS114.frameNumber(s); arrive(s)
                // S113:見本どり 用(-debugOnbGo tag = 2.5秒後に その段へ ・ -debugOnbStamp YES = 2.5秒後に @ID の はんこ)
                if let g = UserDefaults.standard.string(forKey: "debugOnbGo").flatMap(OBStep.init(rawValue:)) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { go(g, back: OBRollRulesS114.direction(from: s, to: g) < 0) }
                }
                if let demo = UserDefaults.standard.string(forKey: "debugOnbDemo") { runDebugDemo(demo) }
                if UserDefaults.standard.bool(forKey: "debugOnbStamp") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        stampGen += 1
                    }
                }
                return
            }
        }
        #endif
        if let resumed = resumeStep() { step = resumed; railFrame = OBRollRulesS114.frameNumber(resumed); arrive(resumed); if resumed == .signin { handleSignInChange() }; return }
        entrance()
    }

    #if DEBUG
    /// 見本どり(-debugOnbDemo type | tags | hold):2.5秒後に 名前を 1字ずつ 打つ / タグを 3つ 貼る / シャッターを 1.3秒 おす
    private func runDebugDemo(_ demo: String) {
        func at(_ t: Double, _ work: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5 + t, execute: work) }
        switch demo {
        case "type":
            let full = name; name = ""
            for (i, c) in full.enumerated() { at(Double(i) * 0.45) { name.append(c) } }
        case "tags":
            for (i, t) in ["ねむい", "カフェ", "音楽"].enumerated() { at(Double(i) * 0.9) { toggleTag(t) } }
        case "hold":
            at(0) { NotificationCenter.default.post(name: .obDebugHoldS114, object: 1.3) }
        default: break
        }
    }
    #endif

    private func resumeStep() -> OBStep? {
        let signedIn = !appleUserID.isEmpty || !firebaseUID.isEmpty
        return OnboardingRouter.resume(saved: savedStep, signedIn: signedIn)
    }

    // MARK: - サインイン(しくみは これまでと 同じ)

    private func appleDone(_ result: Result<ASAuthorization, Error>, nonce: String) {
        switch result {
        case .success(let authorization):
            AuthLog.say("0/4 Apple の 画面から 結果が 返った(成功)")
            // P47 A:Firebase にも のせる(失敗しても 入れる。あとで「つなぎなおす」で 直る)
            if let cred = authorization.credential as? ASAuthorizationAppleIDCredential {
                Task { @MainActor in
                    do { firebaseUID = try await AppleFirebaseAuth.signIn(cred, rawNonce: nonce) }
                    catch { print("[AppleFirebase] failed: \(FirebaseAuthService.debugLabel(for: error))") }
                    // 前の サインインと 同じ 値が のこって いると onChange が 動かない → 値の 変化に たよらず 直接 判定する
                    AuthLog.say("4.5/ Firebase の 結果が 出た → 画面の 判定を 直接 実行する")
                    handleSignInChange()
                }
            }
            if let message = AppleSignInView.applySignIn(result, modelContext: modelContext) {
                print("[AppleSignIn] 結果の保存に失敗: \(message)")
                Haptics.play(.warn); say(OnboardingCopy.appleSignInFailed)
            } else {
                Haptics.play(.success); withAnimation(.easeOut(duration: 0.46)) { appleGlow = true }
                AuthLog.say("4.2/ Apple の 結果を 保存した → 画面の 判定を 直接 実行する")
                handleSignInChange()
            }
        case .failure(let error):
            AuthLog.say("止まった:Apple の 画面が 失敗 \((error as NSError).domain) \((error as NSError).code)")
            if (error as? ASAuthorizationError)?.code == .canceled { Haptics.play(.soft); return }
            Haptics.play(.warn); appleError = true
            #if DEBUG
            print("[AppleSignIn] failed: \((error as NSError).domain) \((error as NSError).code)")
            #endif
        }
    }

    /// 「Apple で つづける」:自前の ボタンから 公式の 認証画面を 出す(しくみは AppleSignInView.applySignIn のまま)
    private func startApple() {
        guard !busy else { AuthLog.say("ボタンを 押したが busy のまま(前の 処理が 終わって いない)"); return }
        AuthLog.say("「Apple で つづける」を 押した")
        Haptics.play(.click)
        appleError = false
        busy = true
        let c = OBAppleCoordinator(hideEmail: hideEmail) { result, nonce in busy = false; appleDone(result, nonce: nonce); apple = nil }
        apple = c
        c.start()
    }
    @State private var apple: OBAppleCoordinator?

    /// サインインが 済んだ:名前の 画面へ。おかえり の 判定は 公開 ディレクトリの `onboardedAt`(v106)。
    /// 端末に のこった プロフィールが あるだけでは Home に 行かない(途中の 人を つづきの ページへ)。
    private func handleSignInChange() {
        AuthLog.say("5/ 画面の 切りかえを 判定:step=\(step) apple=\(!appleUserID.isEmpty) firebase=\(!firebaseUID.isEmpty) 確認中=\(isCheckingAccount) 設定ずみ=\(isSetupCompleted) 移動中=\(transitioning)")
        guard step == .signin || step == .mail || step == .sent, !appleUserID.isEmpty || !firebaseUID.isEmpty, !isCheckingAccount else { AuthLog.say("5/ 止まった:切りかえの 条件に 合わない(step か、uid か、確認中)"); return }
        if isSetupCompleted { AuthLog.say("6/ 設定ずみ → Home へ(markCompleted)"); markCompleted(); return }
        AuthLog.say("6/ 名前の 画面へ go(.name)")
        go(.name)   // v143:質問と 理由は なくした(サインイン → 名前)
        loadCodeInviter(announce: true)     // F-A-05:サインインの 直後に「〇〇からの招待」
        checkExistingAccountInBackground()
    }

    private func checkExistingAccountInBackground() {
        guard !isCheckingAccount else { return }
        isCheckingAccount = true
        Task { @MainActor in
            defer { isCheckingAccount = false; AuthLog.say("8/ 前の アカウント確認 おわり") }
            AuthLog.say("8/ 前の アカウント確認 はじめ(CloudKit の ユーザー待ち 最大20秒)")
            for _ in 0..<40 where CloudKitManager.current?.currentUserRecordName == nil { try? await Task.sleep(for: .seconds(0.5)) }
            guard let manager = CloudKitManager.current, let rn = manager.currentUserRecordName else { return }
            let dir = await UserDirectoryService.fetchProfile(cloudKitUserRecordName: rn)
            let gate = OnboardingRouter.gate(name: dir?.name ?? "", onboardedAt: dir?.onboardedAt, recordCreatedAt: dir?.createdAt)
            guard gate != .resume else { return }
            await manager.fetchPrivateChangesNow()
            await manager.fetchSharedChangesNow()
            guard !isSetupCompleted, finishStart == nil, let existing = existingProfile() else { return }
            currentProfileID = existing.id.uuidString
            markCompleted()   // isSetupCompleted が 立つと 前から いる 人の `onboardedAt` は 次の 書きこみで 入る
        }
    }

    private func existingProfile() -> UserProfile? {
        let all = (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? []
        let recordName = CloudKitManager.current?.currentUserRecordName
        return all.first { p in
            if !appleUserID.isEmpty, p.appleUserID == appleUserID { return true }
            if !firebaseUID.isEmpty, p.firebaseUID == firebaseUID { return true }
            if let recordName, p.cloudKitUserRecordName == recordName, !p.name.isEmpty { return true }
            return false
        }
    }

    // MARK: - 保存(これまでと 同じ)

    private func confirmName() {
        let validation = OnboardingRules.validateName(name)
        guard validation.problem == nil else { return }
        let n = validation.name
        let profile: UserProfile
        if let existing = UserProfile.current(from: profiles) { profile = existing }
        else { profile = UserProfile(name: n, username: OnboardingRules.generatedUsername()); modelContext.insert(profile) }
        profile.name = n
        if profile.username.isEmpty { profile.username = OnboardingRules.generatedUsername() }
        if !appleUserID.isEmpty { profile.appleUserID = appleUserID }
        if !firebaseUID.isEmpty { profile.firebaseUID = firebaseUID; profile.firebaseEmail = firebaseEmail.isEmpty ? nil : firebaseEmail }
        if let iconData { profile.profileImageData = iconData; UserDefaults.standard.set(iconData, forKey: "profileImageData") }
        profile.profileUpdatedAt = Date()
        LaterGroup.ensurePersonalSpace(for: profile, context: modelContext)
        do { try modelContext.save() } catch { print("[Onboarding] 名前の保存に失敗: \(error)") }
        currentProfileID = profile.id.uuidString
        userName = n
        userID = profile.username
        // v106:ここでは 公開 ディレクトリに 書かない(さいごの ながおしが 終わった あとに だけ)
    }

    private var idOwnerKey: String { UserProfile.current(from: profiles)?.id.uuidString ?? currentProfileID }

    /// 段階77:はじめの @ID は 名前から 作った 候補を いっしょに たしかめ、使われて いない 先頭を 入れる(前は 使われて いても そのまま 入れ、赤い「使われてる」から 始まった)。
    /// 全部 わからない(電波なし ・ 時間切れ)時は 先頭(入れた 後に 欄が もう一度 たしかめる)
    private func prefillHandle() {
        guard handle.isEmpty, !pickingHandle else { return }
        let pool = HandleRules.candidates(fromName: name)
        guard let first = pool.first else { return }
        pickingHandle = true
        Task { @MainActor in
            let free = await HandleService.freeAmong(pool, ownerKey: idOwnerKey, limit: 1).first
            pickingHandle = false
            if handle.isEmpty { handle = free ?? first }                                            // とちゅうで 自分で 打ったら 上書きしない
        }
    }

    /// ID を とって 保存(同じ ID は だめ)。とれたら 次へ
    private func confirmHandle() {
        guard let profile = UserProfile.current(from: profiles), !busy else { return }
        busy = true
        let h = HandleRules.normalize(handle)
        Task { @MainActor in
            // もどって @ID を 決めなおした 時は 前の 予約を すぐ 外す(初回の 確保なので 14日ルールの lastChange は 書かない)
            let r = await HandleService.claim(h, ownerKey: profile.id.uuidString, previous: HandleService.setupPrevious(current: profile.username, new: h), initialSetup: true)
            busy = false
            if r == .mine || r == .ok {
                profile.username = h; profile.profileUpdatedAt = Date(); try? modelContext.save(); userID = h
                // S113:とれた @ID に 消印の はんこを 押す(キーボードを しまって 大きな @ID に もどす → 押した 瞬間に land 1回 → つぎへ)。
                // F-A-07:ID の 段は とれた 時に 振動 1回(とれなければ warn 1回)
                focus = nil
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)   // ID の 欄は 自分の フォーカスを 持つ
                stamping = true
                stampGen += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + OBStampRulesS114.impact) { Haptics.play(.land) }
                DispatchQueue.main.asyncAfter(deadline: .now() + OBStampRulesS114.advanceAfter) { stamping = false; if step == .id { go(.tag) } }   // とちゅうで もどったら 進めない
            } else { Haptics.play(.warn); handleState = r; if step == .name { go(.id) } }
        }
    }

    private func confirmTags() {
        guard let profile = UserProfile.current(from: profiles) else { return }
        profile.selfTags = tags
        profile.profileUpdatedAt = Date()
        try? modelContext.save()
        if let manager = CloudKitManager.current { for group in profile.groups { manager.markForUpload(userProfile: profile, in: group) } }
    }

    // MARK: - Friend(O09)

    /// 開いた Friendリンクの 相手を 申請の 行に 出す(名前は 公開ディレクトリから)
    private func loadInviter() {
        guard invitedBy == nil, let rn = UserDefaults.standard.string(forKey: "pendingFriendRecordName") else { return }
        invitedRecord = rn
        Task { @MainActor in
            let profile = await UserDirectoryService.fetchProfile(cloudKitUserRecordName: rn)
            invitedBy = (profile?.name.isEmpty == false) ? profile!.name : "Friend"
        }
    }

    /// 「申請」を 押した まま 次へ 進んだ:つながる(相手も 押すと 相互)。通信が まだ なら 控えを 残して あとで
    private func sendFriendRequest() {
        guard requestedInvite, let rn = invitedRecord else { return }
        let myName = name
        Task { @MainActor in
            if await FriendRequests.sendOutcome(to: rn, toName: invitedBy ?? "", myName: myName) != nil {   // 申請中 でも すぐ 友だち でも 控えは もう いらない
                UserDefaults.standard.removeObject(forKey: "pendingFriendRecordName")
            }
        }
    }

    // MARK: - 段階8:招待の 道(F-A-02 ・ F-A-04 ・ F-A-05)

    /// 友だちの 段に 来た:名前・@ID・タグを サーバーに 登録して から、direct / story の リンクと カードを 先に 作って おく(押したら すぐ)
    private func prepareInvites() {
        guard SocialBackend.isAPI else { return }
        loadCodeInviter(announce: false)
        Task { @MainActor in
            await ensureSetupAccount()
            FriendRules.warmInviteShare(myName: name, after: 0)
        }
    }

    /// F-A-02:設定の とちゅうでも サーバーに 登録する(送った 名前・@ID・タグと 同じ なら もう 送らない ・ ちがえば そろえる)
    private func ensureSetupAccount() async {
        guard SocialBackend.isAPI else { return }
        let now = OnboardingSetupAccountRules.Sent(handle: HandleRules.normalize(UserProfile.current(from: profiles)?.username ?? userID), name: name, tags: tags)
        guard OnboardingSetupAccountRules.needsSend(last: accountSent, now: now) else { return }
        if await LattagAccount.registerDuringSetup(handle: now.handle, name: now.name, tags: now.tags) == .ok { accountSent = now }
    }

    /// リンクが 作れない 時の 1行(「もう一度」で やりなおす)。ストアの URL には 落とさない
    private func linkFailed(retry: @escaping () -> Void) {
        Haptics.play(.warn)
        toastCenter.show(FriendRules.linkFailedMessage, kind: .error, button: LTToastButton(label: LTCopy.actionRetry, run: retry))
    }

    /// F-A-04:［LINEで送る］= LINE の 送る 画面に direct(すぐ友だち)の リンク。LINE が ない 端末は 行き先で 分ける 共有シート
    private func sendLine() {
        guard SocialBackend.isAPI else { showingShare = true; return }
        guard !lineBusy else { return }
        lineBusy = true
        Task { @MainActor in
            await ensureSetupAccount()
            if let probe = InviteCardRulesV136.lineURL(text: ""), UIApplication.shared.canOpenURL(probe) {
                // LINE に わたすのは direct の リンク だけ(story は 要らない)。カードは 先に 上げて あれば すぐ(なければ 3秒まで)
                let direct = await LattagInvite.myLink(timeout: 5)
                if let direct { await InviteCardShareV164.upload(name: name, link: direct) }
                lineBusy = false
                guard let direct, let u = InviteCardRulesV136.lineURL(text: OnboardingInviteRulesV170.lineText(name: name, direct: direct)) else { linkFailed { sendLine() }; return }
                _ = await UIApplication.shared.open(u, options: [:])
            } else {
                // LINE が ない 端末:行き先で direct / story を 分ける 共有シート(SNS に direct を 流さない)
                let item = await FriendRules.inviteShareItem(myName: name)
                lineBusy = false
                guard let item else { linkFailed { sendLine() }; return }
                preparedShare = item; showingShare = true
            }
        }
    }

    /// 連絡先から 招待:SMS には direct の リンク(作れなければ ひらかずに 1行)
    private func openContacts() {
        guard SocialBackend.isAPI else { showsContacts = true; return }
        guard !shareBusy else { return }
        shareBusy = true
        Task { @MainActor in
            await ensureSetupAccount()
            let u = await LattagInvite.myLink(timeout: 5)
            shareBusy = false
            guard let u else { linkFailed { openContacts() }; return }
            contactsLink = u.absoluteString
            showsContacts = true
        }
    }

    /// F-A-05:控えた 招待コード(/i/)の 人を 名前で 出す。announce = サインインの 直後(1行の 知らせ)
    private func loadCodeInviter(announce: Bool) {
        guard SocialBackend.isAPI, let code = LattagInvitePending.code, codeInvite?.code != code, codeInviteLoading != code else { return }
        codeInviteLoading = code                                                      // 同じ コードを 2回 聞かない(知らせも 1回)
        Task { @MainActor in
            defer { codeInviteLoading = nil }
            guard let inv = OnboardingInviteRulesV170.codeInvite(code: code, preview: await LattagInvite.preview(code: code)) else { return }
            codeInvite = inv
            if announce { say(LTCopy.onboardingInviteFrom(name: inv.name)) }
            codeInviteFace = await InviteLinkRulesV170.avatar(code: code, handle: inv.handle)
        }
    }

    /// F-A-05:1タップで つながる(段階79:direct も story も 申請 ・ 相手が もう 申請して いれば すぐ 友だち)。受けたら 設定の あとの シートと 貼りつけシートは 出さない
    private func acceptCodeInvite() {
        guard var inv = codeInvite, inv.state == .ready else { return }
        inv.state = .busy; codeInvite = inv
        Task { @MainActor in
            await ensureSetupAccount()
            let r = await LattagInvite.accept(code: inv.code)
            LTHaptics.play(InviteLinkRulesV170.haptic(r))
            guard let next = OnboardingInviteRulesV170.state(after: r) else {
                codeInvite = nil; say(LTCopy.inviteLinkUnusable, .error); return       // 使えない リンク(設定の あとの シートが［@IDでさがす］を 出す)
            }
            inv.state = next; codeInvite = inv
            switch r {
            case .friends, .requested:
                LattagInvitePending.clear()
                _ = InviteLinkRulesV170.takeJoined(code: inv.code)                      // 同じ リンクで joined の 全画面を 2回 出さない
                if r == .requested { say(LTCopy.inviteLinkRequested(name: inv.name), .success) }
            case .rateLimited: say(LTCopy.inviteLinkLimited, .error)
            case .failed: toastCenter.show(LTCopy.inviteLinkFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry, run: { acceptCodeInvite() }))
            case .notFound: break
            }
        }
    }

    /// /i/ の コードで 来た 人の 行(アイコン ・ 名前 ・ @ID ・ 1タップの ボタン)。段階79:アイコンは かならず 出す(無ければ 頭文字)
    private func codeInviteRow(_ inv: OnboardingInviteRulesV170.CodeInvite) -> some View {
        HStack(spacing: 12) {
            AvatarViewV147(name: inv.name, id: inv.handle, image: codeInviteFace, size: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(inv.name).font(Typo.ui(800, 15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                Text(inv.handle.isEmpty ? "招待してくれた" : "@\(inv.handle)").font(Typo.ui(500, 12)).foregroundStyle(OB.sub).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { acceptCodeInvite() } label: {
                Text(inv.buttonTitle).font(Typo.ui(900, 13)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(inv.done ? OB.sub : LTColor.limeInk).padding(.horizontal, 16).frame(height: 36)
                    .background(inv.done ? Color.clear : LTColor.lime, in: Capsule())
                    .overlay(Capsule().strokeBorder(inv.done ? OB.line : .clear, lineWidth: 1.2))
                    .opacity(inv.state == .busy ? 0.55 : 1)
                    .overlay { if inv.state == .busy { ProgressView().controlSize(.small).tint(LTColor.limeInk) } }
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(inv.state != .ready)
            .accessibilityIdentifier("obCodeInviteAccept")
        }
        .padding(10).frame(minHeight: 60)
        .background(LTColor.lime.opacity(0.16), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(LTColor.lime.opacity(0.55), lineWidth: 1.2))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(LTCopy.onboardingInviteFrom(name: inv.name))
    }

    // MARK: - タグ・色・写真

    private func pickColor(_ i: Int) { photo = nil; colorChosen = true; col = i }

    private func toggleTag(_ t: String) {
        if let i = tags.firstIndex(of: t) { tags.remove(at: i); Haptics.play(.tick); return }
        guard tags.count < 3 else { Haptics.play(.warn); say(String(localized: "タグは3つまで")); return }
        tags.append(t); Haptics.play(.pop)
    }

    private func commitCustomTag() {
        addingTag = false
        guard let t = OnboardingRules.normalizedTag(customDraft) else { customDraft = ""; return }
        customDraft = ""
        if !tags.contains(t) { toggleTag(t) }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task { @MainActor in
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
            photo = image
            Haptics.play(.pop)
            if let profile = UserProfile.current(from: profiles) {
                ProfilePhotoDevelopment.store(CapturedImageCompressor.compressedImageData(from: data), for: profile, context: modelContext)
            }
        }
    }

    // MARK: - 通知 → はじまる

    /// F-A-07:結果を 見てから 進む。許可 = .go に 着いた 時に 成功 1回。ことわった = soft と「設定からいつでもオンにできます」
    private func allowNotifications() {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            let r = await DailyOpenNotification.requestAuthorization(timeout: 10)
            ntResult = r
            if r == .granted { Task { _ = await DailyOpenNotification.schedule() } }
            if r == .denied { Haptics.play(.soft); say(LTCopy.notifDeniedHint) }
            go(.go)
        }
    }

    private func beginFinish() {
        // v106:完了の 印は ながおしの 演出が 終わった 時に だけ(ここでは 立てない)。うしろの Home だけ 用意する
        OnboardingRuntime.shared.beginFinish()
        finishStart = Date()
    }

    /// 演出が おわった:Home へ
    private func completeFinish() {
        #if DEBUG
        // 見た目の 確認用:完了に しないで もどす(-debugNoComplete 1)
        if UserDefaults.standard.bool(forKey: "debugNoComplete") { finishStart = nil; OnboardingRuntime.shared.finishing = false; return }
        #endif
        markCompleted()
        if let p = UserProfile.current(from: profiles) { Task { await UserDirectoryService.publish(p, finishingOnboarding: true) } }
    }

    private func markCompleted() {
        savedStep = ""
        OnboardingRuntime.shared.finishing = false
        onboardingCompleted = true
        if UserDefaults.standard.object(forKey: "onboardingCompletedAt") == nil { UserDefaults.standard.set(Date(), forKey: "onboardingCompletedAt") }
        hasSeenWelcomeOnboarding = true; hasCompletedSurvey = true; hasSeenAboutLaterIntro = true
        isProfileSetupCompleted = true
        isSetupCompleted = true
    }

    // MARK: - 小物

    /// F-G-08:知らせは 1つの 部品(ふつう 2.5秒 ・ エラー 6秒 ・ 読み上げ つき)
    private func say(_ text: String, _ kind: LTToastKind = .note) { toastCenter.show(text, kind: kind) }

    /// 招待に 入れる リンク(いまの「プロフィールを 送る」と 同じ リンク)
    private var inviteLinkText: String {
        if SocialBackend.isAPI { return LattagInvite.cachedLink?.absoluteString ?? "" }      // 段階8(F-A-02):API の 時は openContacts が direct の リンクを 用意して から ひらく(ストアの URL には 落とさない)
        guard let rn = CloudKitManager.current?.currentUserRecordName else { return AppLinks.storeURL }
        return FriendRules.shareLink(recordName: rn).absoluteString
    }

    /// F-D-03(決まり5):API の 時は direct と story の 両方を 作って から ひらく。作れなければ ひらかずに 1行(direct だけの 共有は 作らない)
    private func openShare() {
        guard SocialBackend.isAPI else { showingShare = true; return }
        guard !shareBusy else { return }
        shareBusy = true
        Task { @MainActor in
            await ensureSetupAccount()
            let item = await FriendRules.inviteShareItem(myName: name)
            shareBusy = false
            guard let item else { linkFailed { openShare() }; return }
            preparedShare = item; showingShare = true
        }
    }

    private var shareItems: [Any] {
        if SocialBackend.isAPI { return preparedShare.map { [$0] } ?? [] }
        guard let rn = CloudKitManager.current?.currentUserRecordName else { return [LattagShareItem(text: String(localized: "\(Brand.name)で\(LTCopy.wordFriend)になろう"), title: String(localized: "Lattagの招待"))] }
        return [FriendRules.shareItem(myName: "", recordName: rn)]
    }
}

// MARK: - 小さな 部品


/// Sign in with Apple を コードから 出す(名前だけ もらう)
final class OBAppleCoordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private let done: (Result<ASAuthorization, Error>, String) -> Void
    private let hideEmail: Bool
    private let nonce = AppleFirebaseAuth.Nonce.make()
    init(hideEmail: Bool = true, done: @escaping (Result<ASAuthorization, Error>, String) -> Void) { self.hideEmail = hideEmail; self.done = done }

    @MainActor func start() {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        // メールを かくす = 何も もらわない(名前は つぎの 画面で 自分で 書く)/ オフ = 本人が Apple の 画面で えらぶ
        request.requestedScopes = hideEmail ? [] : [.email]
        request.nonce = nonce.hashed   // v104:Firebase に のせる ための nonce
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) { done(.success(authorization), nonce.raw) }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) { done(.failure(error), nonce.raw) }
    @MainActor func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }
}

private struct OBChipPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.2), value: configuration.isPressed)
    }
}

/// 中央そろえで 折り返す(チップ)
struct OBFlow: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(in: proposal.width ?? 390, subviews: subviews)
        let h = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * rowSpacing
        return CGSize(width: proposal.width ?? 390, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(in: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for i in row.indices {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func rows(in width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let s = subviews[i].sizeThatFits(.unspecified)
            let add = (rows[rows.count - 1].indices.isEmpty ? 0 : spacing) + s.width
            if rows[rows.count - 1].width + add > width, !rows[rows.count - 1].indices.isEmpty { rows.append(Row()) }
            let k = rows.count - 1
            rows[k].width += (rows[k].indices.isEmpty ? 0 : spacing) + s.width
            rows[k].height = max(rows[k].height, s.height)
            rows[k].indices.append(i)
        }
        return rows
    }
}

// MARK: - v104 O04:Apple の 丸い ボタン(丸の 中は かえない ・ 動きは 丸の 外だけ)

struct OBAppleCircle: View {
    var busy: Bool
    var glow: Bool
    var reduceMotion: Bool
    var action: () -> Void
    @State private var entered = false
    /// S114:出た 時に 1回 だけ 外の 輪が ひろがって 消える(くり返さない)
    @State private var rippled = false

    var body: some View {
        Button(action: action) {
            ZStack {
                // 丸の 外:シャッターの 目盛りの 輪(出た 時に 1回 だけ 少し 回って 止まる)+ 1回 だけの 波紋。動かすのは 角度 ・ 大きさ ・ 透明度 だけ
                Circle().strokeBorder(.white.opacity(0.1), lineWidth: 1).frame(width: 128, height: 128)
                Circle().strokeBorder(HV.lime.opacity(rippled || reduceMotion ? 0 : 0.5), lineWidth: 1.5).frame(width: 108, height: 108)
                    .scaleEffect(rippled && !reduceMotion ? 1.5 : 1)
                Circle().strokeBorder(HV.lime.opacity(busy ? 0.3 : 0.85), style: StrokeStyle(lineWidth: 5, dash: [1.1, 4.4])).frame(width: 110, height: 110)
                    .rotationEffect(.degrees(entered || reduceMotion ? 0 : -60))
                if glow { Circle().strokeBorder(HV.lime, lineWidth: 4).frame(width: 98, height: 98).transition(.opacity) }
                // 丸の 中:白い 面 + 黒い ロゴ(かえない)。影は 丸の 外に 落ちる だけ
                Circle().fill(Color.white).frame(width: 88, height: 88).shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                Image(systemName: "apple.logo").font(LTFont.fixed(42)).foregroundStyle(Color.black).opacity(busy ? 0.35 : 1)
                // 待って いる 間は 丸の 外の 右下に システムの くるくる(押した 後 だけ)
                if busy { ProgressView().controlSize(.small).tint(HV.lime).offset(x: 52, y: 52).transition(.opacity) }
            }
            .frame(width: 128, height: 128)
            .scaleEffect(entered || reduceMotion ? 1 : 0.6).opacity(entered || reduceMotion ? 1 : 0)
        }
        .buttonStyle(OBApplePress())
        .disabled(busy)
        .accessibilityLabel("Appleでつづける").accessibilityAddTraits(.isButton)
        .onAppear {
            withAnimation(.timingCurve(0.2, 1.3, 0.4, 1, duration: 0.9).delay(0.35)) { entered = true }
            withAnimation(.easeOut(duration: 1.4).delay(0.7)) { rippled = true }
        }
    }
}

private struct OBApplePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.93 : 1).animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}


/// v144 F5:ID が 使えない 時に「つぎへ」を 押したら 欄が 横に ゆれる
struct IDFieldShakeV144: ViewModifier {
    var count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: count) { v, x in v.offset(x: reduceMotion ? 0 : x) } keyframes: { _ in
            KeyframeTrack { LinearKeyframe(0, duration: 0.01); LinearKeyframe(-8, duration: 0.05); LinearKeyframe(8, duration: 0.07); LinearKeyframe(-5, duration: 0.07); LinearKeyframe(0, duration: 0.06) }
        }
    }
}

/// F-A-07:初回設定の 振動(1つの 動作に 1つ ・ 結果と ずらさない)
enum OnboardingFeedbackRulesV170 {
    enum Next: Equatable { case click, warning, afterClaim }
    /// 「つぎへ」:進める 時は click、進めない 時は warning(進めない 時の warning は 各 段の 判定が 鳴らす)。
    /// ID は サーバーで とれるか 決まって から 1つ(とれた = click ・ とれない = warn)なので、押した 時は 鳴らさない(afterClaim)
    static func next(step: OBStep, nameOK: Bool, idOK: Bool, tagCount: Int) -> Next {
        switch step {
        case .name: return nameOK ? .click : .warning
        case .id: return idOK ? .afterClaim : .warning
        case .tag: return tagCount == 3 ? .click : .warning
        default: return .click
        }
    }
    /// 段に 着いた 時の 成功:はじめる(.go)に、通知を 許可して 着いた 時 だけ
    static func arrivalSuccess(step: OBStep, notification: DailyOpenNotification.AuthorizationResult?) -> Bool {
        step == .go && notification == .granted
    }
}

/// 段階8(F-A-02):はじめての 設定で サーバーに 送った 名前・@ID・タグ。ちがえば もう一度 送る
enum OnboardingSetupAccountRules {
    struct Sent: Equatable { let handle: String; let name: String; let tags: [String] }
    static func needsSend(last: Sent?, now: Sent) -> Bool { last != now }
}

/// 段階59:はじめての タグの 数(3つ ちょうど)
enum OnboardingTagRulesS59 {
    static let needed = 3
    static func ready(_ count: Int) -> Bool { count == needed }
}
