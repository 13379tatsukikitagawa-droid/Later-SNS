#if DEBUG
import SwiftUI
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
    private func fail(_ e: Error, _ what: String) { let f = e as? LattagAPI.Failure; say("\(what) 失敗:\(f.map { "\($0.status) \($0.code) \($0.message ?? "")" } ?? e.localizedDescription)") }

    func refresh() async {
        await LattagAPI.ensureMe()
        do {
            let me: LLUser = try await LattagAPI.get("/v1/me")
            meLine = "@\(me.handle)  \(me.name)  uid=\(me.uid.prefix(8))…"
            myUID = me.uid
        } catch { fail(error, "me") }
        do { struct R: Decodable { let requests: [LLRequest] }; incoming = try await LattagAPI.get("/v1/friend-requests", query: ["box": "in"], as: R.self).requests } catch { fail(error, "申請の 一覧") }
        do { struct R: Decodable { let friends: [LLUser] }; friends = try await LattagAPI.get("/v1/friends", as: R.self).friends } catch { fail(error, "Friend の 一覧") }
    }

    func lookup() async {
        let h = handleInput.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "@", with: "")
        guard !h.isEmpty else { return }
        do { found = try await LattagAPI.get("/v1/users/by-handle/\(h)"); say("見つかった:@\(found!.handle) (\(found!.relation ?? ""))") }
        catch { found = nil; fail(error, "さがす") }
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
    func saveToken(_ t: String) { DevAdminToken.save(t); tokenSaved = DevAdminToken.isSaved; say(tokenSaved ? "ADMIN_TOKEN を Keychain に 保存した" : "ADMIN_TOKEN が 空でした") }
    func clearToken() { DevAdminToken.clear(); tokenSaved = false; say("ADMIN_TOKEN を 消した") }
    private func admin(_ what: String, _ work: @escaping () async throws -> Void) async {
        guard !myUID.isEmpty else { say("先に「つなぎなおす」で 自分の 登録を 確かめて ください"); return }
        busy = true; defer { busy = false }
        do { try await work(); say("\(what):できた") } catch { say("\(what) 失敗:\(DevAdmin.describe(error))") }
    }
    func makeBot() async { await admin("テスト用の 友だちを 作る") { try await DevAdmin.makeFriendBot(myUID: self.myUID) }; await refresh() }
    func botRequest() async { await admin("testbot から 申請") { try await DevAdmin.botRequests(myUID: self.myUID) }; await refresh() }
    func botShoot(posted: Bool) async { await admin(posted ? "testbot が 写真を のせた" : "testbot が 写真を 撮った(まだ)") { try await DevAdmin.botShoot(posted: posted) } }
    func checkFeed() async {
        do {
            struct F: Decodable { let lights_off: Bool?; let posted: [P]?; let pending: [P]?; let me: [P]? }
            struct P: Decodable { let id: String }
            let f: F = try await LattagAPI.get("/v1/feed")
            say(f.lights_off == true ? "feed:消灯中(0:00〜9:00)" : "feed:のせた \(f.posted?.count ?? 0) ・ まだ \(f.pending?.count ?? 0) ・ 自分 \(f.me?.count ?? 0)")
        } catch { fail(error, "feed") }
    }

    // MARK: 撮る → 送る の 確認
    @Published var queueCount = LattagShotSync.pendingCount
    func refreshQueue() { queueCount = LattagShotSync.pendingCount }
    func kickQueue() { LattagShotSync.kick("手で 押した"); Task { try? await Task.sleep(for: .seconds(2)); refreshQueue(); say("待ち列:\(queueCount)件") } }
    /// きょうの 自分の 写真(サーバー側)。のせて いない sealed でも 数える。full / blur が 届いて いるかも 見る
    func checkMine() async {
        do {
            struct S: Decodable { let id: String; let state: String; let hasFull: Bool?; let hasBlur: Bool? }
            struct R: Decodable { let shots: [S] }
            let r: R = try await LattagAPI.get("/v1/shots/mine")
            refreshQueue()
            say("きょうの 自分(サーバー):\(r.shots.count)枚 " + r.shots.map { "[\($0.state) full=\($0.hasFull == true ? "○" : "×") blur=\($0.hasBlur == true ? "○" : "×")]" }.joined() + " ・ 待ち列 \(queueCount)件")
        } catch { fail(error, "きょうの 自分") }
    }

    func setNow(_ iso: String) { nowInput = iso; UserDefaults.standard.set(iso, forKey: LattagAPI.debugNowKey); say(iso.isEmpty ? "時刻:本物にもどした" : "時刻:\(iso)") }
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
                Text(LattagAPI.baseURL?.absoluteString ?? "(つながない:Release か、設定が 空)").font(.footnote)
                Toggle("API モード(オフで 今までの 動き)", isOn: $m.useAPI).onChange(of: m.useAPI) { _, v in UserDefaults.standard.set(v, forKey: SocialBackend.overrideKey) }
                Text(m.meLine).font(.footnote)
                Button("つなぎなおす") { Task { await m.refresh() } }
            }
            Section("時刻(X-Debug-Now)") {
                TextField("2026-12-04T09:30:00+09:00", text: $m.nowInput).textInputAutocapitalization(.never).autocorrectionDisabled().font(.footnote.monospaced())
                HStack {
                    Button("あした 9:30 にする") { m.tomorrow930() }
                    Spacer()
                    Button("セット") { m.setNow(m.nowInput) }
                    Button("もどす") { m.setNow("") }
                }.buttonStyle(.bordered)
            }
            Section("Friend に なる") {
                HStack {
                    TextField("相手の @ID", text: $m.handleInput).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("さがす") { Task { await m.lookup() } }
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
            Section("テスト用の 友だち(testbot・dev だけ)") {
                HStack {
                    Text(m.tokenSaved ? "ADMIN_TOKEN:保存ずみ(Keychain)" : "ADMIN_TOKEN:未保存").font(.footnote)
                    Spacer()
                    PasteButton(payloadType: String.self) { items in if let t = items.first { Task { @MainActor in m.saveToken(t) } } }
                    if m.tokenSaved { Button("消す", role: .destructive) { m.clearToken() } }
                }
                Button("テスト用の 友だちを 作る(testbot と Friend)") { Task { await m.makeBot() } }.disabled(m.busy || !m.tokenSaved)
                Button("testbot に 写真を 撮らせる(のせた)") { Task { await m.botShoot(posted: true) } }.disabled(m.busy || !m.tokenSaved)
                Button("testbot に 写真を 撮らせる(まだ・ぼかし)") { Task { await m.botShoot(posted: false) } }.disabled(m.busy || !m.tokenSaved)
                Button("testbot から 申請させる(承認を 試す)") { Task { await m.botRequest() } }.disabled(m.busy || !m.tokenSaved)
                Button("feed を 見る(のせた / まだ の 数)") { Task { await m.checkFeed() } }
            }
            Section("撮る → 送る(段階 A)") {
                Text("待ち列:\(m.queueCount)件").font(.footnote)
                Button("きょうの 自分の 写真を 見る(サーバー)") { Task { await m.checkMine() } }
                Button("待ち列を 今すぐ 送る") { m.kickQueue() }
            }
            Section("ログ") { ForEach(m.log, id: \.self) { Text($0).font(.caption2.monospaced()) } }
        }
        .task { await m.refresh() }
    }
}
#endif
