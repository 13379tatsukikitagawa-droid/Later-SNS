internal import Combine
import SwiftUI
import Contacts
import CryptoKit

// v143:連絡先から さがす(はじめての設定の FRIENDS ・ Friend0人の Home)。
// しくみ:連絡先の メールを 端末の 中で 正規化 → SHA-256 → Worker が さらに 秘密の ペッパーで HMAC して、
// 「連絡先で 見つかる」を オンに した 人の 値と 照らす。メールそのものは 送らない・保存しない。
// ・自分も オンに した 人だけ さがせる(見つかる 設定が 条件)。オンに できるのは Apple の メールを かくして いない 人だけ
//   (メールは 署名ずみ トークンの 中の 値を サーバーが 使う。アプリからは 送らない)
// ・連絡先の 許可は この 画面で ボタンを 押した 時に はじめて 聞く。断られても ほかの 方法は 使える
// ・サーバーが まだ 用意されて いない 間(503)は この 機能を 出さない

enum ContactDiscoveryRulesV143 {
    static let relayDomain = "privaterelay.appleid.com"
    static let maxHashesPerCall = 300
    static let maxCalls = 3                       // 1回の さがすで 最大 900件(1日 5回までの うち 3回)

    /// Worker の `normalizeEmail` と 同じ きまり
    static func normalize(_ raw: String) -> String? {
        let e = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard e.count >= 5, e.count <= 254, e.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil else { return nil }
        if e.hasSuffix("@" + relayDomain) { return nil }
        return e
    }

    static func hash(_ email: String) -> String {
        SHA256.hash(data: Data(email.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// 連絡先の メール → 重複の ない ハッシュ。自分の メールは 除く
    static func hashes(from emails: [String], excluding mine: String?) -> [String] {
        let skip = mine.flatMap { normalize($0) }
        var seen = Set<String>(); var out: [String] = []
        for raw in emails {
            guard let e = normalize(raw), e != skip else { continue }
            let h = hash(e)
            if seen.insert(h).inserted { out.append(h) }
        }
        return out
    }

    static func batches(_ hashes: [String]) -> [[String]] {
        stride(from: 0, to: min(hashes.count, maxHashesPerCall * maxCalls), by: maxHashesPerCall).map { Array(hashes[$0..<min($0 + maxHashesPerCall, hashes.count)]) }
    }

    /// 自分の メールで オンに できるか(Apple の「メールを かくす」では できない)
    static func canEnable(email: String) -> Bool { normalize(email) != nil }

    /// F-D-07:古い later-social(Worker の /v1/contacts/*)への 状態の 問いあわせと 照合は 止める。
    /// lattag-server に 照合を 作るかは 未決定(決めてほしいこと 20)。作るまで サーバーへは 何も 送らない(連絡先は 招待を 送る ためだけ)
    static let serverMatching = false
}

@MainActor
final class ContactDiscoveryV143: ObservableObject {
    static let shared = ContactDiscoveryV143()

    enum Phase: Equatable {
        case idle, checking
        case unavailable                 // サーバーが まだ
        case needsEnable                 // 見つかる 設定が オフ
        case noEmail                     // メールを かくして いる
        case needsPermission
        case denied
        case searching
        case results([SocialClient.ContactMatch])
        case rateLimited
        case failed
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var enabled = false
    /// 見つかった 人(閉じても のこす)。申請した 人 ・ 外した 人は 除く
    @Published private(set) var candidates: [SocialClient.ContactMatch] = []
    @Published private(set) var requested: Set<String> = []
    @Published private(set) var dismissed: Set<String> = []

    @AppStorage("firebaseEmail") private var email = ""

    var configured: Bool { UserDefaults.standard.bool(forKey: "contacts.configured") }
    var visibleCandidates: [SocialClient.ContactMatch] { candidates.filter { !requested.contains($0.id) && !dismissed.contains($0.id) } }

    /// サーバーの 用意を 見る(用意が なければ 機能を 出さない)
    func refresh() async {
        guard ContactDiscoveryRulesV143.serverMatching else { return }          // F-D-07
        guard let s = await SocialClient.contactStatus() else { return }
        UserDefaults.standard.set(s.configured, forKey: "contacts.configured")
        enabled = s.enabled
        objectWillChange.send()
    }

    func setEnabled(_ on: Bool) async -> SocialClient.ContactEnableResult {
        guard ContactDiscoveryRulesV143.serverMatching else { enabled = false; return .notConfigured }   // F-D-07
        if !on { await SocialClient.disableContacts(); enabled = false; return .ok }
        guard ContactDiscoveryRulesV143.canEnable(email: email) else { return .noEmail }
        let r = await SocialClient.enableContacts()
        if r == .ok { enabled = true }
        return r
    }

    /// さがす(許可 → 照合)。existing:すでに Friendの recordName
    func search(existing: Set<String> = []) async {
        guard ContactDiscoveryRulesV143.serverMatching else { phase = .unavailable; return }   // F-D-07:照合しない
        phase = .checking
        await refresh()
        guard configured else { phase = .unavailable; return }
        if !enabled {
            guard ContactDiscoveryRulesV143.canEnable(email: email) else { phase = .noEmail; return }
            phase = .needsEnable; return
        }
        let store = CNContactStore()
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .notDetermined: phase = .needsPermission; return
        case .denied, .restricted: phase = .denied; return
        default: break
        }
        _ = store
        await runSearch(existing: existing)
    }

    func requestPermissionAndSearch(existing: Set<String> = []) async {
        let granted = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
        if granted { await runSearch(existing: existing) } else { phase = .denied }
    }

    func enableAndSearch(existing: Set<String> = []) async {
        let r = await setEnabled(true)
        switch r {
        case .ok: await search(existing: existing)
        case .noEmail: phase = .noEmail
        case .notConfigured: phase = .unavailable
        case .failed: phase = .failed
        }
    }

    private func runSearch(existing: Set<String>) async {
        guard ContactDiscoveryRulesV143.serverMatching else { phase = .unavailable; return }   // F-D-07
        phase = .searching
        let emails = await Self.readEmails()
        let hashes = ContactDiscoveryRulesV143.hashes(from: emails, excluding: email)
        var found: [SocialClient.ContactMatch] = []
        for batch in ContactDiscoveryRulesV143.batches(hashes) {
            switch await SocialClient.matchContacts(hashes: batch) {
            case .matches(let m): found += m
            case .notEnabled: enabled = false; phase = .needsEnable; return
            case .rateLimited: if found.isEmpty { phase = .rateLimited; return }
            case .unavailable: if found.isEmpty { phase = .failed; return }
            }
        }
        var seen = Set<String>()
        let me = CloudKitManager.current?.currentUserRecordName
        let list = found.filter { $0.recordName != me && !existing.contains($0.recordName) && seen.insert($0.recordName).inserted }
        candidates = list
        phase = .results(list)
    }

    private static func readEmails() async -> [String] {
        await Task.detached(priority: .userInitiated) {
            let store = CNContactStore()
            let req = CNContactFetchRequest(keysToFetch: [CNContactEmailAddressesKey as CNKeyDescriptor])
            var out: [String] = []
            try? store.enumerateContacts(with: req) { c, stop in
                out += c.emailAddresses.map { String($0.value) }
                if out.count > 5000 { stop.pointee = true }
            }
            return out
        }.value
    }

    func markRequested(_ id: String) { requested.insert(id) }
    func dismiss(_ id: String) { dismissed.insert(id) }
}

/// 連絡先から さがす(シート)。はじめての設定の FRIENDS と Friend0人の Home から 開く
struct ContactFinderV143View: View {
    var myName: String
    var existing: Set<String> = []
    var onClose: () -> Void
    @ObservedObject private var model = ContactDiscoveryV143.shared
    @State private var sending: Set<String> = []

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack { DisplayTitle(text: "Contacts", size: 48); Spacer()
                    Button { LTHaptics.play(.sheet); onClose() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle()) }.accessibilityLabel("閉じる")
                }.padding(.top, 20)
                content
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .task { await model.search(existing: existing) }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle, .checking, .searching:
            VStack(spacing: 12) { ProgressView().tint(.white); Text(model.phase == .searching ? "連絡先をさがしています" : "確認しています").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2) }
                .frame(maxWidth: .infinity).padding(.vertical, 60)
        case .unavailable:
            info("連絡先からのさがし方は、まだ使えません", "ID・QR・リンクでFriendを追加できます。")
        case .needsEnable:
            card("「連絡先で見つかる」をオンにしますか?", "あなたのメールアドレスを、暗号化した形で預かります。連絡先に入れている人どうしだけが、おたがいを見つけられます。いつでもオフにできます。", "オンにして、さがす") { Task { await model.enableAndSearch(existing: existing) } }
        case .noEmail:
            info("メールをかくす設定のため、使えません", "Appleでサインインするときにメールをかくしている人は、連絡先からは見つかりません。ID・QR・リンクで追加できます。")
        case .needsPermission:
            card("連絡先を使いますか?", "連絡先のメールアドレスを、この端末の中で暗号化して照合します。メールアドレスそのものは送らず、保存もしません。", "連絡先を使う") { Task { await model.requestPermissionAndSearch(existing: existing) } }
        case .denied:
            card("連絡先の許可がありません", "設定アプリで、Lattagの連絡先をオンにすると使えます。", "設定をひらく") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
        case .rateLimited:
            info("きょうは、これ以上さがせません", "あしたまた、さがせます。")
        case .failed:
            card("さがせませんでした", "通信できるときに、もう一度ためしてください。", "もう一度") { Task { await model.search(existing: existing) } }
        case .results:
            let list = model.visibleCandidates
            if list.isEmpty { info("見つかりませんでした", "Friendが「連絡先で見つかる」をオンにすると、ここに出ます。ID・QR・リンクでも追加できます。") }
            else { ForEach(list) { row($0) } }
        }
    }

    private func row(_ m: SocialClient.ContactMatch) -> some View {
        HStack(spacing: 12) {
            Circle().fill(HomeV134Parts.color(m.name)).frame(width: 48, height: 48).overlay(Text(String(m.name.prefix(1))).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 2) {
                Text(m.name.isEmpty ? "Friend" : m.name).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
                if !m.handle.isEmpty { Text("@\(m.handle)").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2) }
            }
            Spacer()
            Button {
                guard !sending.contains(m.id) else { return }
                sending.insert(m.id); LTHaptics.play(.tap)
                Task {
                    // おたがいに 申請 → すぐ 友だち(.friend)・ 申請中(.success)。どちらも この 一覧からは 外す
                    if let o = await FriendRequests.sendOutcome(to: m.recordName, toName: m.name, myName: myName) {
                        if o == .friends { LTHaptics.play(.friend) } else { LTHaptics.play(.success) }
                        model.markRequested(m.id)
                    }
                    sending.remove(m.id)
                }
            } label: {
                Text(sending.contains(m.id) ? "…" : "申請").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.limeInk).padding(.horizontal, 18).frame(height: 44).background(LTColor.lime, in: Capsule())
            }.buttonStyle(PressShrinkStyle()).accessibilityLabel("\(m.name)に申請")
        }.padding(.horizontal, 14).frame(height: 72).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func info(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(.white)
            Text(sub).font(LTFont.ui(14.5, weight: .semibold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func card(_ title: String, _ sub: String, _ button: String, _ run: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            info(title, sub)
            Button { LTHaptics.play(.tap); run() } label: {
                Text(button).font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 58).background(LTColor.lime, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            }.buttonStyle(PressShrinkStyle())
        }
    }
}
