#if DEBUG
import SwiftUI
import SwiftData
import UIKit
internal import Combine

// DEBUG だけ:dev の lattag-server に つなぐ 確認用の 画面(Release には 入らない)。
// ・2つの アカウント(iPhone と シミュレーター)を Friend に する ・ 時刻を 進める(X-Debug-Now)・ つながり の 確認
// 起動:Xcode の スキームの Arguments に `-debugRoute lattaglab` を 足して Run(iPhone も シミュレーターも 同じ)

struct LLUser: Decodable, Identifiable { let uid: String; let handle: String; let name: String; var relation: String?; var id: String { uid } }
struct LLRequest: Decodable, Identifiable { let id: String; let user: LLUser }

@MainActor
final class LattagLabModel: ObservableObject {
    @Published var log: [String] = []
    @Published var meLine = "(未取得)"
    @Published var handleInput = ""
    @Published var found: LLUser?
    @Published var incoming: [LLRequest] = []
    @Published var friends: [LLUser] = []
    @Published var nowInput = UserDefaults.standard.string(forKey: LattagAPI.debugNowKey) ?? ""
    @Published var useAPI = SocialBackend.isAPI
    @Published var myUID = ""
    @Published var tokenSaved = DevAdminToken.isSaved
    @Published var busy = false

    func say(_ s: String) { log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(s)", at: 0); print("[LattagLab] \(s)") }
    private func fail(_ e: Error, _ what: String) { let f = e as? LattagAPI.Failure; say("\(what)失敗:\(f.map { "\($0.status) \($0.code) \($0.message ?? "")" } ?? e.localizedDescription)") }

    func refresh() async {
        await LattagAPI.ensureMe()
        do {
            let me: LLUser = try await LattagAPI.get("/v1/me")
            meLine = "@\(me.handle)  \(me.name)  uid=\(me.uid.prefix(8))…"
            myUID = me.uid
        } catch { fail(error, "me") }
        do { struct R: Decodable { let requests: [LLRequest] }; incoming = try await LattagAPI.get("/v1/friend-requests", query: ["box": "in"], as: R.self).requests } catch { fail(error, "申請の一覧") }
        do { struct R: Decodable { let friends: [LLUser] }; friends = try await LattagAPI.get("/v1/friends", as: R.self).friends } catch { fail(error, "Friendの一覧") }
    }

    func lookup() async {
        let h = handleInput.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "@", with: "")
        guard !h.isEmpty else { return }
        do { found = try await LattagAPI.get("/v1/users/by-handle/\(h)"); say("見つかった:@\(found!.handle) (\(found!.relation ?? ""))") }
        catch { found = nil; fail(error, "探す") }
    }
    func request(_ u: LLUser) async {
        do { let r: [String: String] = try await LattagAPI.send("POST", "/v1/friend-requests", json: ["to_uid": u.uid]); say("申請:\(r["status"] ?? "?")"); await refresh(); await lookup() }
        catch { fail(error, "申請") }
    }
    func accept(_ r: LLRequest) async {
        do { let _: [String: String] = try await LattagAPI.send("POST", "/v1/friend-requests/\(r.id)/accept"); say("承認した"); await refresh() }
        catch { fail(error, "承認") }
    }
    // MARK: testbot(dev の 管理 API・ADMIN_TOKEN は Keychain)
    // MARK: Mac だけで 確認(シミュレーター):Apple サインインの かわりに テスト用ユーザーで 入る
    @Published var devUID = LattagAPI.devUID ?? ""
    func useDevUser(_ on: Bool) {
        if on { UserDefaults.standard.set("sim_user", forKey: LattagAPI.devUIDKey) } else { UserDefaults.standard.removeObject(forKey: LattagAPI.devUIDKey) }
        devUID = LattagAPI.devUID ?? ""
        say(on ? "devユーザーsim_userで入る(Appleサインインは使わない)" : "devユーザーをやめた(Appleのアカウントに戻る)")
        Task { await refresh() }
    }
    func saveToken(_ t: String) { DevAdminToken.save(t); tokenSaved = DevAdminToken.isSaved; say(tokenSaved ? "ADMIN_TOKENをKeychainに保存した" : "ADMIN_TOKENが空でした") }
    func clearToken() { DevAdminToken.clear(); tokenSaved = false; say("ADMIN_TOKENを消した") }
    private func admin(_ what: String, _ work: @escaping () async throws -> Void) async {
        guard !myUID.isEmpty else { say("先に「つなぎ直す」で自分の登録を確かめてください"); return }
        busy = true; defer { busy = false }
        do { try await work(); say("\(what):できた") } catch { say("\(what)失敗:\(DevAdmin.describe(error))") }
    }
    func makeBot() async { await admin("テスト用の友達を作る") { try await DevAdmin.makeFriendBot(myUID: self.myUID) }; await refresh() }
    func botRequest() async { await admin("testbotから申請") { try await DevAdmin.botRequests(myUID: self.myUID) }; await refresh() }
    func botShoot(posted: Bool) async { await admin(posted ? "testbotが写真を載せた" : "testbotが写真を撮った(まだ)") { try await DevAdmin.botShoot(posted: posted) } }
    /// 「まだ」だけの 友だち(mio2):のせて いない 写真だけ → Home に ぼかしで 出る
    func makePendingFriend() async {
        await admin("まだだけの友達(mio2)") { try await DevAdmin.makeFriendBot(myUID: self.myUID, bot: "mio2"); try await DevAdmin.botShoot(posted: false, tag: "朝", bot: "mio2") }
        await refresh()
    }
    func checkFeed() async {
        do {
            struct F: Decodable { let lights_off: Bool?; let posted: [P]?; let pending: [P]?; let me: [P]? }
            struct P: Decodable { let id: String }
            let f: F = try await LattagAPI.get("/v1/feed")
            say(f.lights_off == true ? "feed:夜の間(0:00〜9:00)" : "feed:載せた\(f.posted?.count ?? 0)・まだ\(f.pending?.count ?? 0)・自分 \(f.me?.count ?? 0)")
        } catch { fail(error, "feed") }
    }

    // MARK: 撮る → 送る の 確認
    @Published var queueCount = LattagShotSync.pendingCount
    func refreshQueue() { queueCount = LattagShotSync.pendingCount }
    func kickQueue() { LattagShotSync.kick("手で押した"); Task { try? await Task.sleep(for: .seconds(2)); refreshQueue(); say("待ち列:\(queueCount)件") } }
    /// きょうの 自分の 写真(サーバー側)。のせて いない sealed でも 数える。full / blur が 届いて いるかも 見る
    func checkMine() async {
        do {
            struct S: Decodable { let id: String; let state: String; let hasFull: Bool?; let hasBlur: Bool? }
            struct R: Decodable { let shots: [S] }
            let r: R = try await LattagAPI.get("/v1/shots/mine")
            refreshQueue()
            say("今日の自分(サーバー):\(r.shots.count)枚 " + r.shots.map { "[\($0.state) full=\($0.hasFull == true ? "○" : "×") blur=\($0.hasBlur == true ? "○" : "×")]" }.joined() + "・待ち列 \(queueCount)件")
        } catch { fail(error, "今日の自分") }
    }

    // MARK: ひらく → のせる(段階 B)
    struct RevealItem: Identifiable { let id = UUID(); let opened: LattagReveal.Opened; let image: UIImage?; let count: Int }
    @Published var reveal: RevealItem?
    @Published var openNote = ""

    /// 時刻を 進めた あとに、サーバーの 時計で 今日の 1枚を 作る(「今日 撮った 枚数」を 作る ため。写真は サンプル)
    func shootTestShot() async {
        await LattagAPI.ensureMe()
        do {
            let size = CGSize(width: 960, height: 1280)
            let hue = Double.random(in: 0...1)
            let img = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { c in
                UIColor(hue: hue, saturation: 0.5, brightness: 0.9, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: size))
                UIColor(hue: (hue + 0.15).truncatingRemainder(dividingBy: 1), saturation: 0.6, brightness: 0.6, alpha: 1).setFill(); c.cgContext.fillEllipse(in: CGRect(x: 180, y: 300, width: 600, height: 600))
            }
            guard let src = img.jpegData(compressionQuality: 0.9), let full = ShotImagePrep.fullJPEG(from: src), let blur = ShotImagePrep.blurJPEG(from: src) else { say("テスト画像を作れなかった"); return }
            struct R: Decodable { let shot_id: String }
            let r: R = try await LattagAPI.send("POST", "/v1/shots", json: ["client_shot_id": "lab-\(Int(Date().timeIntervalSince1970 * 1000))", "tags": ["テスト"], "place_label": "目黒区"])
            try await LattagAPI.call("PUT", "/v1/shots/\(r.shot_id)/full", raw: full, contentType: "image/jpeg")
            try await LattagAPI.call("PUT", "/v1/shots/\(r.shot_id)/blur", raw: blur, contentType: "image/jpeg")
            say("テスト用の1枚をサーバーに作った(今の時刻:\(LattagAPI.debugNow ?? "本物"))")
        } catch { fail(error, "テスト用の1枚") }
    }

    func openOne() async {
        openNote = ""
        switch await LattagReveal.open() {
        case .opened(let o):
            say("開いた:\(o.serverID.prefix(8)) \(o.captureMs != nil ? "(端末の 写真と 対応)" : "(端末に 対応なし)")")
            var image: UIImage?
            if let u = o.imageURL, let (d, _) = try? await URLSession.shared.data(from: u) { image = UIImage(data: d) }
            reveal = RevealItem(opened: o, image: image, count: max(1, LattagOpenState.today(Date()).count))
        case .nothing: openNote = "今開ける写真はありません(今日撮った枚数 − 開いた枚数 = 0)"; say(openNote)
        case .offline: openNote = LattagReveal.offlineNote; say(openNote)
        case .tooEarly: openNote = "9:00になると開きます"; say(openNote)
        case .failed(let m): say("開く失敗:\(m)")
        }
    }

    /// ひらいた 画面の 結果。端末に 写真が あれば YesterdayPostStore(→ サーバーにも 反映)、なければ サーバーだけ
    func finish(_ item: RevealItem, _ outcome: YesterdayRevealView.Outcome) {
        reveal = nil
        let kind: PendingAction.Kind?
        switch outcome { case .posted: kind = .post; case .skipped: kind = .privateShot; case .deleted: kind = .delete; case .later: kind = nil }
        guard let kind else { say("あとで(まだ決めない)"); return }
        let ctx = LaterApp.sharedModelContainer.mainContext
        let user = UserProfile.current(from: (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? [])
        let copies: [LaterPhoto] = (try? ctx.fetch(FetchDescriptor<LaterPhoto>()))?.filter { p in
            guard let ms = item.opened.captureMs, p.owner?.id == user?.id else { return false }
            return abs(p.captureDate.timeIntervalSince1970 - ms / 1000) < 1.5
        } ?? []
        if let user, !copies.isEmpty {
            switch kind {
            case .post: YesterdayPostStore.post(copies, user: user, context: ctx)
            case .privateShot: YesterdayPostStore.skip(copies, context: ctx)
            case .delete: YesterdayPostStore.deleteOwn(copies, context: ctx)
            case .unpost: break
            }
            say("\(kind.rawValue):端末の写真 \(copies.count)件 + サーバー(YesterdayPostStore経由)")
        } else {
            LattagReveal.sync(kind, serverID: item.opened.serverID)
            say("\(kind.rawValue):サーバーだけ(端末に対応する写真がない)")
        }
        Task { try? await Task.sleep(for: .seconds(2)); await showStates() }
    }

    /// サーバー上の きのう / きょうの 自分の 写真の 状態
    func showStates() async {
        struct S: Decodable { let id: String; let state: String; let pinned: Bool? }
        struct R: Decodable { let shots: [S] }
        let now = LattagAPI.now
        for (label, offset) in [("昨日", -1.0), ("今日", 0.0)] {
            let day = LattagOpenState.day(of: now.addingTimeInterval(offset * 86_400))
            do { let r: R = try await LattagAPI.get("/v1/shots/mine", query: ["day": day]); say("\(label)(\(day)):" + (r.shots.isEmpty ? "なし" : r.shots.map { "[\($0.state) \($0.id.prefix(6))]" }.joined())) }
            catch { fail(error, "\(label)の状態") }
        }
        say("待ちの操作:\(LattagReveal.pendingActionCount)件・待ち列(写真):\(LattagShotSync.pendingCount)件")
    }

    func setNow(_ iso: String) { nowInput = iso; UserDefaults.standard.set(iso, forKey: LattagAPI.debugNowKey); say(iso.isEmpty ? "時刻:本物に戻した" : "時刻:\(iso)") }
    /// あしたの 9:30(日本時間)
    func tomorrow930() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let base = LattagAPI.debugNow.flatMap { ISO8601DateFormatter().date(from: $0) } ?? Date()
        guard let d = cal.date(byAdding: .day, value: 1, to: base), let t = cal.date(bySettingHour: 9, minute: 30, second: 0, of: d) else { return }
        let f = ISO8601DateFormatter(); f.timeZone = cal.timeZone
        setNow(f.string(from: t))
    }
}

struct LattagLabView: View {
    @StateObject private var m = LattagLabModel()
    var body: some View {
        List {
            Section("つなぎ先") {
                Text(LattagAPI.baseURL?.absoluteString ?? "(つながない:Releaseか、設定が空)").font(.footnote)
                Toggle("APIモード(オフで今までの動き)", isOn: $m.useAPI).onChange(of: m.useAPI) { _, v in UserDefaults.standard.set(v, forKey: SocialBackend.overrideKey) }
                Text(m.meLine).font(.footnote)
                Button("つなぎ直す") { Task { await m.refresh() } }
            }
            Section("時刻(X-Debug-Now)") {
                TextField("2026-12-04T09:30:00+09:00", text: $m.nowInput).textInputAutocapitalization(.never).autocorrectionDisabled().font(.footnote.monospaced())
                HStack {
                    Button("明日 9:30にする") { m.tomorrow930() }
                    Spacer()
                    Button("セット") { m.setNow(m.nowInput) }
                    Button("戻す") { m.setNow("") }
                }.buttonStyle(.bordered)
            }
            Section("Friendになる") {
                HStack {
                    TextField("相手の@ID", text: $m.handleInput).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("探す") { Task { await m.lookup() } }
                }
                if let u = m.found {
                    HStack { Text("@\(u.handle)  \(u.name)"); Spacer()
                        if u.relation == "none" || u.relation == "incoming" { Button("申請") { Task { await m.request(u) } } } else { Text(u.relation ?? "").foregroundStyle(.secondary) } }
                }
                ForEach(m.incoming) { r in
                    HStack { Text("申請:@\(r.user.handle)  \(r.user.name)"); Spacer(); Button("承認") { Task { await m.accept(r) } } }
                }
                ForEach(m.friends) { f in Text("Friend:@\(f.handle)  \(f.name)") }
            }
            Section("Macだけで確認(シミュレーター)") {
                Text(m.devUID.isEmpty ? "今はAppleのアカウントで入っています" : "今はテスト用ユーザー \(m.devUID)で入っています").font(.footnote)
                Button(m.devUID.isEmpty ? "devユーザー(sim_user)で入る" : "devユーザーをやめる") { m.useDevUser(m.devUID.isEmpty) }.disabled(!m.tokenSaved && m.devUID.isEmpty)
                Text("ADMIN_TOKENを下の欄に貼ってから押します。終わったらFriendの写真はHomeで見ます").font(.caption2).foregroundStyle(.secondary)
            }
            Section("テスト用の友達(testbot・devだけ)") {
                HStack {
                    Text(m.tokenSaved ? "ADMIN_TOKEN:保存済み(Keychain)" : "ADMIN_TOKEN:未保存").font(.footnote)
                    Spacer()
                    PasteButton(payloadType: String.self) { items in if let t = items.first { Task { @MainActor in m.saveToken(t) } } }
                    if m.tokenSaved { Button("消す", role: .destructive) { m.clearToken() } }
                }
                Button("テスト用の友達を作る(testbotとFriend)") { Task { await m.makeBot() } }.disabled(m.busy || !m.tokenSaved)
                Button("testbotに写真を撮らせる(載せた)") { Task { await m.botShoot(posted: true) } }.disabled(m.busy || !m.tokenSaved)
                Button("testbotに写真を撮らせる(まだ・ぼかし)") { Task { await m.botShoot(posted: false) } }.disabled(m.busy || !m.tokenSaved)
                Button("testbotから申請させる(承認を試す)") { Task { await m.botRequest() } }.disabled(m.busy || !m.tokenSaved)
                Button("まだだけの友達を足す(mio2・ぼかしで出る)") { Task { await m.makePendingFriend() } }.disabled(m.busy || !m.tokenSaved)
                Button("feedを見る(載せた / まだの数)") { Task { await m.checkFeed() } }
            }
            Section("撮る → 送る(段階A)") {
                Text("待ち列:\(m.queueCount)件").font(.footnote)
                Button("今日の自分の写真を見る(サーバー)") { Task { await m.checkMine() } }
                Button("待ち列を今すぐ送る") { m.kickQueue() }
            }
            Section("開く → 載せる(段階B)") {
                Text("① 「明日 9:30にする」→ ② テスト用の1枚 → ③ 開く").font(.footnote).foregroundStyle(.secondary)
                Button("テスト用に、今の時刻でもう1枚撮る(サーバー)") { Task { await m.shootTestShot() } }
                Button("開く(サーバーが選んだ1枚)") { Task { await m.openOne() } }
                if !m.openNote.isEmpty { Text(m.openNote).font(.footnote).foregroundStyle(.orange) }
                Button("サーバーの状態を見る(昨日・今日)") { Task { await m.showStates() } }
                Button("開いた記録を消す(やり直し用)", role: .destructive) { LattagOpenState.clear(); m.say("開いた記録を消した(サーバーの状態はそのまま)") }
            }
            Section("普通の画面へ") {
                Button("Lattagを開く(この画面を閉じる)") { DebugRouter.hide() }
            }
            Section("ログ") { ForEach(m.log, id: \.self) { Text($0).font(.caption2.monospaced()) } }
        }
        .task { await m.refresh() }
        .fullScreenCover(item: $m.reveal) { item in
            ReleaseRevealV89View(image: item.image, ordinal: item.count, count: item.count, tag: item.opened.tags.first,
                                 time: item.opened.takenAt.map { let f = DateFormatter(); f.dateFormat = "HH:mm"; f.timeZone = TimeZone(identifier: "Asia/Tokyo"); return f.string(from: $0) } ?? "",
                                 place: item.opened.place, playsReveal: true, captured: item.opened.takenAt, onFinish: { m.finish(item, $0) })
        }
    }
}
#endif
