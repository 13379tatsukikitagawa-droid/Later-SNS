internal import Combine
import SwiftUI
import Contacts
import MessageUI
import SwiftData

// v144 F6 A:連絡先から「招待する」だけ(サーバーは 変えない)。見本 07b〜07f ・ 29 ・ 33。
// 流れ:説明の シート → iOS の 許可 → 連絡先の 人に 招待の リンクを SMS(送れない 時は 共有シート)。
// ・連絡先の データは この 端末の 中だけ。サーバーに 送らない ・ 保存しない ・ ログに 残さない
// ・「Lattagに いる」の 欄は A では 出さない(照らしあわせる しくみが ない ので、出すと うそに なる)
// ・Lattagに いる 人を 出す のは B(12/17 の あと・電話番号の 登録が 要る)。ここでは 書かない

enum ContactInviteRulesV144 {
    struct Person: Identifiable, Equatable, Sendable {
        let id: String
        let name: String
        let phone: String
    }

    /// 電話番号が ある 人だけ。名前順(重複の 名前は そのまま)
    static func invitable(_ people: [Person]) -> [Person] {
        people.filter { !$0.phone.trimmingCharacters(in: .whitespaces).isEmpty && !$0.name.isEmpty }
    }

    /// F-D-20:招待の SMS の 文は v164 の 1か所(ShareCardRulesV164.friendText)から。送る 人の 名前 + すぐ友だちの リンク(direct)。
    /// リンクに できない 時は リンクの 字 だけ(文を ここで 作らない)
    static func message(name: String, link: String) -> String {
        guard let url = URL(string: link), url.scheme != nil else { return link }
        return ShareCardRulesV164.friendText(name: name, link: url)
    }

    /// 説明の 1行目(A では「照らしあわせる」とは 書かない)
    static let explainLines = [String(localized: "連絡先は、招待を送るためだけに使います"), String(localized: "連絡先そのものは保存しません"), String(localized: "iPhoneの設定で、いつでもやめられます")]
}

@MainActor
final class ContactInviteV144: ObservableObject {
    enum State: Equatable { case explain, denied, loading, list }
    @Published private(set) var state: State = .explain
    @Published private(set) var people: [ContactInviteRulesV144.Person] = []
    @Published private(set) var invited: Set<String> = []

    /// v148 S3:許可の 状態を 全部 扱う。iOS 18 の「選んだ 人だけ」(.limited)も 読める 状態。
    /// (これまでは requestAccess の 結果(Bool)だけ 見て、「選んだ 人だけ」を 選ぶと 拒否 あつかいに なって いた)
    static func isReadable(_ s: CNAuthorizationStatus) -> Bool { s == .authorized || s == .limited }

    /// すでに 読める 状態 なら 説明を とばして 一覧へ(説明は 毎回 見せなくて よい)
    func start() async {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugContactsDenied") { state = .denied; return }    // S107:見本どり だけ
        #endif
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .denied, .restricted: state = .denied
        case .authorized, .limited: await load()
        default: state = .explain
        }
    }

    /// 説明の シートで「連絡先を ひらく」を 押した 時(iOS の 許可の ダイアログは ここで はじめて 出る)
    func requestAccess() async {
        let st = CNContactStore.authorizationStatus(for: .contacts)
        if st == .denied || st == .restricted { state = .denied; return }
        if !Self.isReadable(st) { _ = try? await CNContactStore().requestAccess(for: .contacts) }
        // 結果は Bool では なく、もう 一度 状態を 読んで きめる(.limited も OK)
        if Self.isReadable(CNContactStore.authorizationStatus(for: .contacts)) { await load() } else { state = .denied }
    }

    func markInvited(_ id: String) { invited.insert(id) }

    private func load() async {
        state = .loading
        // 読みこみは メインスレッドの 外で(連絡先が 多い 人で 画面が 止まらない ように)
        let list: [ContactInviteRulesV144.Person] = await Task.detached(priority: .userInitiated) {
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
            let req = CNContactFetchRequest(keysToFetch: keys)
            req.sortOrder = .userDefault
            var out: [ContactInviteRulesV144.Person] = []
            try? CNContactStore().enumerateContacts(with: req) { c, _ in
                let name = [c.familyName, c.givenName].filter { !$0.isEmpty }.joined(separator: " ")
                guard !name.isEmpty, let phone = c.phoneNumbers.first?.value.stringValue else { return }
                out.append(.init(id: c.identifier, name: name, phone: phone))
            }
            return out
        }.value
        people = ContactInviteRulesV144.invitable(list)
        state = .list
    }
}

/// 招待の SMS。送れない 端末では 呼ぶ 前に canSendText を 見て 共有シートに する
struct InviteMessageV144: UIViewControllerRepresentable {
    let phone: String
    let body: String
    var onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.recipients = [phone]
        vc.body = body
        vc.messageComposeDelegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: MFMessageComposeViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: (Bool) -> Void
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            controller.dismiss(animated: true)
            onFinish(result == .sent)
        }
    }
}

/// 連絡先から 招待する(シート)。はじめての 設定の FRIENDS ・ Friend シート ・ Friend0人の Home から 開く
struct ContactInviteV144View: View {
    /// 招待に 入れる リンク(いまの「プロフィールを 送る」と 同じ)。API の 時は SMS を ひらく 前に すぐ友だちの リンク(direct)を 読みなおす
    var link: String
    var onSearchID: (() -> Void)? = nil
    var onShowQR: (() -> Void)? = nil
    var onClose: () -> Void

    @StateObject private var model = ContactInviteV144()
    @State private var compose: ContactInviteRulesV144.Person?
    @State private var shareText: String?
    @State private var shareItem: LattagShareItem?           // F-D-03:API の 時は 行き先で direct / story を 分ける
    @State private var shareFor: ContactInviteRulesV144.Person?
    @State private var shareBusy = false
    @State private var failNote: String?
    @State private var smsLink: String?                      // F-D-20:SMS に 入れる すぐ友だちの リンク(direct)
    @Query private var profiles: [UserProfile]
    private var myName: String { UserProfile.current(from: profiles)?.name ?? "" }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                switch model.state {
                case .explain: explain
                case .denied: denied
                case .loading: ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 120)
                case .list: list
                }
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .task { await model.start() }
        .sheet(item: $compose) { p in
            InviteMessageV144(phone: p.phone, body: ContactInviteRulesV144.message(name: myName, link: smsLink ?? link)) { sent in
                if sent { model.markInvited(p.id); LTHaptics.play(.tap) }
                compose = nil
            }.ignoresSafeArea()
        }
        .sheet(isPresented: Binding(get: { shareText != nil || shareItem != nil }, set: { if !$0 { shareText = nil; shareItem = nil } })) {
            ShareSheet(activityItems: shareItem.map { [$0] as [Any] } ?? [shareText ?? ""]) { done in if done, let p = shareFor { model.markInvited(p.id); NotifAskCenter.inviteSent() }; shareText = nil; shareItem = nil }
        }
        .overlay(alignment: .top) {
            if let failNote { Text(failNote).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 10).ltGlass(in: Capsule()).padding(.top, 16).padding(.horizontal, 24).transition(.opacity) }
        }
    }

    // MARK: 説明(07b)

    private var explain: some View {
        VStack(spacing: 18) {
            ZStack {
                circle(String(localized: "り"), HomeV134Parts.color("りこ")).offset(x: -52, y: 10)
                circle(String(localized: "さ"), HomeV134Parts.color("さき")).offset(x: 52, y: 10)
                circle(String(localized: "み"), HomeV134Parts.color("みお")).offset(y: -8)
                Image(systemName: "person.badge.plus").font(.system(size: 17, weight: .bold)).foregroundStyle(LTColor.limeInk).frame(width: 46, height: 46)
                    .background(LTColor.lime, in: Circle()).overlay(Circle().strokeBorder(Color(hex6: 0x0B0B0D), lineWidth: 4)).offset(x: 38, y: 34)
            }.frame(height: 130).padding(.top, 36).accessibilityHidden(true)
            Text("連絡先から、招待する").font(LTFont.ui(26, weight: .heavy)).foregroundStyle(.white).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(ContactInviteRulesV144.explainLines.enumerated()), id: \.offset) { i, t in
                    HStack(spacing: 14) {
                        Image(systemName: ["lock", "eye.slash", "gearshape"][i]).font(.system(size: 17, weight: .semibold)).foregroundStyle(LTColor.ink2).frame(width: 28)
                        Text(t).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }.padding(.top, 6)
            Button { LTHaptics.play(.tap); Task { await model.requestAccess() } } label: {
                Text("連絡先をひらく").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 60)
                    .background(LTColor.lime, in: RoundedRectangle(cornerRadius: 22, style: .continuous)).shadow(color: LTColor.lime.opacity(0.35), radius: 12, y: 6)
            }.buttonStyle(PressShrinkStyle()).padding(.top, 12)
            Button { LTHaptics.play(.tap); onClose() } label: { Text("あとで").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 48) }.buttonStyle(.ltPlain)
        }
    }

    private func circle(_ ch: String, _ color: Color) -> some View {
        Text(ch).font(LTFont.ui(34, weight: .heavy)).foregroundStyle(.white).frame(width: 84, height: 84).background(color, in: Circle()).overlay(Circle().strokeBorder(Color(hex6: 0x0B0B0D), lineWidth: 4))
    }

    // MARK: 一覧(招待する の 欄だけ・07d の 下半分)

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DisplayTitle(text: "Contacts", size: 48); Spacer()
                Button { LTHaptics.play(.tap); onClose() } label: { Text("完了").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 22).frame(height: 48).background(LTColor.surface3, in: Capsule()) }.buttonStyle(PressShrinkStyle())
            }.padding(.top, 22)
            HStack { Text("招待する").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2); Spacer(); Text("\(model.people.count)人").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2) }.padding(.top, 14)
            if model.people.isEmpty {
                Text("電話番号のある連絡先が、見つかりませんでした。ID・QR・リンクでも招待できます。").font(LTFont.ui(14.5, weight: .semibold)).foregroundStyle(LTColor.ink2).padding(.top, 20)
            } else {
                LazyVStack(spacing: 0) { ForEach(model.people) { row($0) } }
            }
        }
    }

    private func row(_ p: ContactInviteRulesV144.Person) -> some View {
        let done = model.invited.contains(p.id)
        return HStack(spacing: 14) {
            Text(String(p.name.prefix(1))).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white).frame(width: 54, height: 54).background(LTColor.surface3, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                Text(done ? "招待ずみ" : "まだ招待していない").font(LTFont.ui(13.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
            Spacer(minLength: 6)
            Button { invite(p) } label: {
                Text(done ? "招待ずみ" : "招待").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(done ? LTColor.ink2 : .white).frame(width: 96, height: 44).background(LTColor.surface3, in: Capsule())
            }.buttonStyle(PressShrinkStyle()).accessibilityLabel(done ? "\(p.name)に招待ずみ" : "\(p.name)を招待")
        }.padding(.vertical, 8).frame(minHeight: 68)
    }

    private func invite(_ p: ContactInviteRulesV144.Person) {
        LTHaptics.play(.tap)
        if MFMessageComposeViewController.canSendText() {
            guard SocialBackend.isAPI else { smsLink = nil; compose = p; return }
            // F-D-20:SMS は メッセージと 同じ すぐ友だちの リンク(direct)。作れなければ ひらかない(ストーリーの リンクや トップページに 落とさない)
            guard !shareBusy else { return }
            shareBusy = true
            Task { @MainActor in
                let u = await LattagInvite.myLink(timeout: 5)
                shareBusy = false
                guard let u else { showFail(); return }
                smsLink = u.absoluteString; compose = p
            }
        }
        else if SocialBackend.isAPI {                                                          // F-D-03:送れない 時の 共有シートも 行き先で 分ける(作れなければ ひらかない)
            guard !shareBusy else { return }
            shareBusy = true
            Task { @MainActor in
                let item = await FriendRules.inviteShareItem(myName: myName)
                shareBusy = false
                guard let item else { showFail(); return }
                shareFor = p; shareItem = item
            }
        }
        else { shareFor = p; shareText = ContactInviteRulesV144.message(name: myName, link: link) }       // 送れない 時は 共有シート
    }

    private func showFail() {
        LTHaptics.play(.warning)
        let m = FriendRules.linkFailedMessage
        withAnimation { failNote = m }; AccessibilityNotification.Announcement(m).post()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { if failNote == m { withAnimation { failNote = nil } } }
    }

    // MARK: 断られた 時(07e)

    private var denied: some View {
        VStack(spacing: 14) {
            // S107:案内の かたまり(設定を ひらく は 灰の カプセル)。ほかの 道(ID ・ QR)は その 下に
            HintStateS107(symbol: "person.crop.circle.badge.xmark", title: String(localized: "連絡先が、ひらけません"), message: String(localized: "ID・QR・リンクでも、友だちを追加できます。"),
                          buttonTitle: String(localized: "設定をひらく"), buttonSymbol: "gearshape.fill",
                          action: { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } })
                .padding(.top, 30)
            VStack(spacing: 10) {
                if let onSearchID { deniedButton("magnifyingglass", String(localized: "IDでさがす")) { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onSearchID() } } }
                if let onShowQR { deniedButton("qrcode", String(localized: "QRを見せる")) { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onShowQR() } } }
            }
            Button { LTHaptics.play(.tap); onClose() } label: { Text("とじる").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).frame(height: 48) }.buttonStyle(.ltPlain)
        }
    }

    private func deniedButton(_ symbol: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button { LTHaptics.play(.tap); run() } label: {
            HStack(spacing: 10) { Image(systemName: symbol); Text(title) }.font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 58)
                .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        }.buttonStyle(PressShrinkStyle())
    }
}
