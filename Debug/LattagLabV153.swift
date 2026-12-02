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

    func say(_ s: String) { log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(s)", at: 0); print("[LattagLab] \(s)") }
    private func fail(_ e: Error, _ what: String) { let f = e as? LattagAPI.Failure; say("\(what) 失敗:\(f.map { "\($0.status) \($0.code) \($0.message ?? "")" } ?? e.localizedDescription)") }

    func refresh() async {
        await LattagAPI.ensureMe()
        do {
            let me: LLUser = try await LattagAPI.get("/v1/me")
            meLine = "@\(me.handle)  \(me.name)  uid=\(me.uid.prefix(8))…"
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
            Section("ログ") { ForEach(m.log, id: \.self) { Text($0).font(.caption2.monospaced()) } }
        }
        .task { await m.refresh() }
    }
}
#endif
