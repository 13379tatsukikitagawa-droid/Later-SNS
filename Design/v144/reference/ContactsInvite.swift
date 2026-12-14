import SwiftUI
import Contacts
import MessageUI

// v144：連絡先から追加 — 参考実装（指示書 F6 / スクショ 07b〜07f, 29, 29b, 33）
//
// A（いまできる・サーバーは変えない）：連絡先から「招待する」だけ
//   ・先に説明のシート（何をして、何をしないか）→ iOS の許可 → 連絡先の人に、招待のリンクを SMS（なければ共有シート）で送る
//   ・連絡先のデータはスマホの中だけで使う。サーバーに送らない・保存しない
//   ・「Lattagにいる」の欄は、A では出さない（照らしあわせる仕組みがないので、出すと嘘になる）
// B（12/17 のあと・決めてから）：BeReal と同じ「Lattagにいる人」を出す。下のメモを見て、設計案だけ出して止まる

@MainActor
final class ContactsInvite: ObservableObject {
    struct Person: Identifiable, Sendable {
        let id: String
        let name: String
        let phone: String?
    }

    enum State { case explain, denied, list }
    @Published private(set) var state: State = .explain
    @Published private(set) var people: [Person] = []

    private let store = CNContactStore()

    /// 説明のシートで「連絡先をひらく」を押した時
    func requestAccess() async {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if status == .denied || status == .restricted { state = .denied; return }
        do {
            let ok = try await store.requestAccess(for: .contacts)   // iOS 18：全部か、えらんだ人だけ（limited）を選べる
            guard ok else { state = .denied; return }
            people = try await load()
            state = .list
        } catch {
            state = .denied
        }
    }

    /// 読みこみはメインスレッドの外で（連絡先が多い人で画面が止まらないように）
    private func load() async throws -> [Person] {
        try await Task.detached(priority: .userInitiated) {
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
            let req = CNContactFetchRequest(keysToFetch: keys)
            req.sortOrder = .userDefault
            var out: [Person] = []
            try CNContactStore().enumerateContacts(with: req) { c, _ in
                let name = [c.familyName, c.givenName].filter { !$0.isEmpty }.joined(separator: " ")
                guard !name.isEmpty else { return }
                out.append(Person(id: c.identifier, name: name, phone: c.phoneNumbers.first?.value.stringValue))
            }
            return out
        }.value
    }
}

/// 招待の SMS（MFMessageComposeViewController）。送れない端末では共有シートにする
/// 出す前に MFMessageComposeViewController.canSendText() を確かめる（false なら ShareLink / UIActivityViewController）
struct InviteMessage: UIViewControllerRepresentable {
    let phone: String
    let link: String           // いまの「プロフィールを送る」と同じリンク
    var onFinish: () -> Void

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.recipients = [phone]
        vc.body = "Lattagで、ともだちになろう。\(link)"
        vc.messageComposeDelegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: MFMessageComposeViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            controller.dismiss(animated: true)
            onFinish()
        }
    }
}

// 断られた時（スクショ 07e）：［IDでさがす］［QRを見せる］［設定をひらく］
//   設定をひらく：UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)

// MARK: - B のメモ（コードは書かない。設計案を出して止まる）
//
// 何が要るか
// 1. 自分の電話番号の登録（任意）：SMS のコードで確かめる。Firebase の電話番号認証を、今の uid に link する
//    （確かめないと、他人の番号を名のって、その人の連絡先に出られてしまう）
// 2. Worker に照らしあわせる API：
//    ・スマホ側で番号を E.164（+81…）にそろえる → HMAC-SHA256（鍵はサーバーだけが持つ）にして送る、
//      または番号をそのまま TLS で送り、サーバーで HMAC にしてすぐ捨てる（どちらにするかを提案）
//    ・登録ずみの HMAC と一致した uid だけ返す。送られてきた連絡先は保存しない（ログにも残さない）
//    ・1日に照らしあわせられる回数を決める（番号を総当たりで調べられないように）
//    ・ブロックした人・された人は返さない。「電話番号で見つけてもらう」をオフにした人も返さない
// 3. 設定に「電話番号で見つけてもらう」スイッチ。プライバシーポリシーに、連絡先と電話番号の扱いを書く
// 4. App Store：連絡先は「照らしあわせて、すぐ捨てる」だけにする（連絡先からデータベースを作るのは審査ルール違反）
// 注意：電話番号は種類が少ないので、ハッシュにしただけでは元に戻せてしまう。鍵つき（HMAC）と回数の制限が要る
