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
        .init(id: 0, q: "どうして、すぐに見られないの?", a: "撮った写真は、次の朝9:00まで、だれも見られません。見ないで待った時間も、その写真の一部になります。"),
        .init(id: 1, q: "のせた写真を消したい", a: "Homeの「あなたのきのう」から写真をひらいて、右下のゴミ箱を押します。プロフィールのカレンダーからも消せます。"),
        .init(id: 2, q: "Tripに、あとから人を追加したい", a: "Tripの右上のQRを見せるか、「追加」からリンクを送ります。QRは、Tripごとにちがいます。"),
        .init(id: 3, q: "いやな写真やメッセージがある", a: "投稿の「…」から報告できます。Lattagのチームが確認します。ブロックすると、おたがいの写真が見えなくなります。"),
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
    @State private var legal: LegalLink?
    @State private var confirmLogout = false
    @State private var showsDelete = false
    @StateObject private var placeProvider = CapturePlaceProvider()
    @ObservedObject private var contacts = ContactDiscoveryV143.shared
    @State private var contactsNote: String?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    DisplayTitle(text: "Settings", size: 52)
                    Spacer()
                    Button { LTHaptics.play(.sheet); onClose() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                    }.accessibilityLabel("閉じる")
                }.padding(.top, 20)
                group {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("振動").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                            Text("さわったときの振動。オフにすると全部止まります").font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        }
                        Spacer(minLength: 8)
                        Toggle("", isOn: Binding(get: { hapticsOn }, set: { on in
                            hapticsOn = on
                            AppHapticsSetting.level = on ? (AppHapticsSetting.level == .off ? .normal : AppHapticsSetting.level) : .off
                            if on { LTHaptics.play(.tap) }
                        })).labelsHidden().toggleStyle(V87Toggle())
                    }.padding(.horizontal, 16).frame(minHeight: 76)
                    divider
                    row("通知", "9:00と、申請・Tripの招待") { LTHaptics.play(.sheet); showsNotif = true }
                    divider
                    row("場所", "写真につける場所の、いつもの設定") { LTHaptics.play(.sheet); placeProvider.request(); showsPlace = true }
                    if contacts.configured {
                        divider
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("連絡先で見つかる").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                                Text(contactsNote ?? "メールアドレスの照合だけに使います").font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
                            }
                            Spacer(minLength: 8)
                            Toggle("", isOn: Binding(get: { contacts.enabled }, set: { on in
                                Task {
                                    let r = await contacts.setEnabled(on)
                                    if r == .noEmail { contactsNote = "メールをかくす設定のため、オンにできません" } else if r == .failed { contactsNote = "うまくいきませんでした" } else { contactsNote = nil }
                                    LTHaptics.play(r == .ok ? .tap : .warning)
                                }
                            })).labelsHidden().toggleStyle(V87Toggle())
                        }.padding(.horizontal, 16).frame(minHeight: 76)
                    }
                }.padding(.top, 14)
                group {
                    row("ブロックした人", "ここから解除できます") { LTHaptics.play(.sheet); showsBlocked = true }
                    divider
                    row("困ったときは", "報告・お問い合わせ") { LTHaptics.play(.sheet); showsHelp = true }
                }.padding(.top, 14)
                group {
                    row("利用規約", nil) { LTHaptics.play(.sheet); legal = .terms }
                    divider
                    row("プライバシー", nil) { LTHaptics.play(.sheet); legal = .privacy }
                    divider
                    HStack {
                        Text("言語").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                        Spacer()
                        HStack(spacing: 0) { seg("日本語", on: !AppLanguage.isEnglish); seg("English", on: AppLanguage.isEnglish) }.padding(4).background(Color.white.opacity(0.07), in: Capsule())
                    }.padding(.horizontal, 16).frame(minHeight: 68)
                }.padding(.top, 14)
                group {
                    Button { LTHaptics.play(.warning); confirmLogout = true } label: {
                        Text("ログアウト").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(Color(hex6: 0xFF5A5A)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.padding(.top, 14)
                Button { LTHaptics.play(.tap); showsDelete = true } label: {
                    Text("アカウントを消す").font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 48)
                }.buttonStyle(.plain).padding(.top, 6)
                Text("Lattag \(Self.version)").font(LTFont.stamp(11)).foregroundStyle(LTColor.ink3).frame(maxWidth: .infinity).padding(.top, 4).padding(.bottom, 40)
            }.padding(.horizontal, 16)
        }
        .background(Color(hex6: 0x0B0B0D).ignoresSafeArea()).preferredColorScheme(.dark)
        .task { await contacts.refresh() }
        .sheet(isPresented: $showsNotif) { NotifSettingsV111View(onClose: { showsNotif = false }) }
        .sheet(isPresented: $showsPlace) {
            PlaceSheetV143(provider: placeProvider) { showsPlace = false }
                .presentationDetents([.height(640)]).presentationCornerRadius(LTRadius.sheet).presentationBackground(Color(hex6: 0x0B0B0D))
        }
        .sheet(isPresented: $showsBlocked) { SettingsBlockedList() }
        .sheet(isPresented: $showsHelp) {
            HelpSheetV143 { showsHelp = false }
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(Color(hex6: 0x0B0B0D))
        }
        .legalSheet($legal)
        .sheet(isPresented: $showsDelete) { AccountDeletionView(groupCount: groupCount, onDeleted: { signOutState(); onLoggedOut() }) }
        .confirmationDialog("ログアウトしますか?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("ログアウト", role: .destructive) { signOutState(); onLoggedOut() }
            Button("やめる", role: .cancel) {}
        } message: { Text("また サインインすれば、同じ アカウントに もどれます") }
    }

    private static var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private func group<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0, content: c).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
    }
    private var divider: some View { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }

    private func row(_ title: String, _ sub: String?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
                    if let sub { Text(sub).font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2) }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(LTColor.ink3)
            }.padding(.horizontal, 16).frame(minHeight: sub == nil ? 60 : 76).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func seg(_ t: String, on: Bool) -> some View {
        Button { LTHaptics.play(.select); if !on { AppLanguage.openSystemSettings() } } label: {
            Text(t).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(on ? LTColor.limeInk : .white.opacity(0.7)).padding(.horizontal, 18).frame(height: 36).background(on ? Color.white : .clear, in: Capsule())
        }.buttonStyle(.plain)
    }

    private func signOutState() {
        appleUserID = ""; appleFullName = ""; firebaseUID = ""; firebaseEmail = ""; currentProfileID = ""; isSetupCompleted = false
    }
}

struct HelpSheetV143: View {
    var onClose: () -> Void
    @State private var open: Int? = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    DisplayTitle(text: "Help", size: 52)
                    Spacer()
                    Button { LTHaptics.play(.sheet); onClose() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                    }.accessibilityLabel("閉じる")
                }.padding(.top, 20)
                ForEach(HelpRulesV143.faq) { item in
                    let on = open == item.id
                    VStack(alignment: .leading, spacing: 10) {
                        Button { LTHaptics.play(.select); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { open = on ? nil : item.id } } label: {
                            HStack {
                                Text(item.q).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: on ? "chevron.up" : "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(LTColor.ink2)
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                        if on { Text(item.a).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink2).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                // 問い合わせ先の メールが きまるまでは 出さない(`SupportContact.mail` が 空の 間)
                if !SupportContact.mail.isEmpty {
                    Button { LTHaptics.play(.tap); if let u = URL(string: "mailto:\(SupportContact.mail)") { UIApplication.shared.open(u) } } label: {
                        HStack(spacing: 8) { Image(systemName: "paperplane"); Text("お問い合わせを送る") }.font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 60).background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }.buttonStyle(PressShrinkStyle()).padding(.top, 6)
                }
            }.padding(.horizontal, 16).padding(.bottom, 30)
        }
        .preferredColorScheme(.dark)
    }
}
