import Foundation
import Testing
import UIKit
@testable import Later_再度

private enum Stage50Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
}

/// 段階50:審査の 穴(アプリ)。通報は 写真ごと ・ 理由 7つ / ブロックの 一覧 ・ 解除 / 問い合わせ / 公開の 生まれ年 / 退会(Apple の 失効)/
/// プライバシー マニフェスト / iPhone だけ
@MainActor
struct Stage50ReviewTests {
    // MARK: 通報

    @Test("理由は サーバー(social.ts の reportBody)と 同じ 7つ ・ 同じ 順")
    func reasonsMatchServer() throws {
        #expect(ReportReasonS50.allCases.map(\.rawValue) == ["nudity", "violence", "bullying", "spam", "self_harm", "minor_safety", "other"])
        for r in ReportReasonS50.allCases { #expect(!r.label.isEmpty && !r.label.contains("s50_"), "\(r)") }
        guard let social = Stage50Source.text("lattag-server/src/routes/social.ts") else { return }
        let line = try #require(social.components(separatedBy: "\n").first { $0.contains("reason: z.enum(") })
        let inside = try #require(line.components(separatedBy: "reason: z.enum([").last?.components(separatedBy: "]").first)
        let server = inside.components(separatedBy: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"")) }
        #expect(server == ReportReasonS50.allCases.map(\.rawValue))
        #expect(social.contains(#"target_type: z.enum(["user", "shot", "reply", "message"])"#))
    }

    private func post(published: Bool = true, opened: [Bool] = [true, true, true]) -> YesterdayV64Input.Post {
        YesterdayV64Input.Post(id: "u1", name: "れな", photos: opened.enumerated().map { i, o in .init(id: "s\(i)", image: nil, time: "10:0\(i)", opened: o, imageKey: "p-s\(i)") },
                               published: published, friendID: "u1")
    }

    @Test("投稿から:見て いた 写真が 初めに えらばれ、送るのは その 写真(shot)")
    func postReportsTheShot() {
        let s = ReportSubjectS50(post: post(), index: 2)
        #expect(s.shots.map(\.id) == ["s0", "s1", "s2"])
        #expect(s.startShotID == "s2")
        #expect(ReportRulesS50.target(subject: s, picked: s.startShotID) == ReportTargetS50(kind: .shot, id: "s2"))
        #expect(ReportRulesS50.target(subject: s, picked: "s0") == ReportTargetS50(kind: .shot, id: "s0"))
        #expect(ReportRulesS50.target(subject: s, picked: "other") == ReportTargetS50(kind: .user, id: "u1"))
        #expect(ReportRulesS50.lead(subject: s) == LTCopy.s50ReportLeadShot(name: "れな"))
    }

    @Test("まだ のせて いない 人 ・ ひらいて いない 写真は 人を 通報する")
    func pendingReportsThePerson() {
        let pending = ReportSubjectS50(post: post(published: false))
        #expect(pending.shots.isEmpty && pending.startShotID == nil)
        #expect(ReportRulesS50.target(subject: pending, picked: nil) == ReportTargetS50(kind: .user, id: "u1"))
        #expect(ReportRulesS50.lead(subject: pending) == LTCopy.s50ReportLeadUser(name: "れな"))
        let locked = ReportSubjectS50(post: post(opened: [true, false, true]), index: 1)
        #expect(locked.shots.map(\.id) == ["s0", "s2"])
        #expect(locked.startShotID == "s0")
        #expect(ReportRulesS50.lead(subject: ReportSubjectS50(ownerID: "x", ownerName: " ")) == LTCopy.s50ReportLeadPlain)
    }

    @Test("送る 本文:target_type ・ target_id ・ reason ・ note(前後の 空白を とって 200字 まで ・ 空なら 送らない)")
    func reportBody() {
        let t = ReportTargetS50(kind: .shot, id: "abc")
        let b = t.body(reason: .selfHarm, note: "  " + String(repeating: "あ", count: 250) + " ")
        #expect(b["target_type"] as? String == "shot")
        #expect(b["target_id"] as? String == "abc")
        #expect(b["reason"] as? String == "self_harm")
        #expect((b["note"] as? String)?.count == 200)
        #expect(t.body(reason: .spam, note: "  \n").keys.contains("note") == false)
        #expect(ReportTargetS50(kind: .shot, id: "a").cloudKitType == .circlePhoto)
        #expect(ReportTargetS50(kind: .user, id: "a").cloudKitType == .user)
        #expect(ReportRulesS50.sent(failedStatus: 429) == .limited)
        #expect(ReportRulesS50.sent(failedStatus: 500) == .failed)
        #expect(ReportRulesS50.sent(failedStatus: 0) == .failed)
    }

    @Test("どこからも 人では なく 写真を 通報する(Home の カード ・ 公開の 1枚 ・ ストーリー)・ 理由を 3つに まとめない")
    func callersReportShots() {
        guard let home = Stage50Source.text("Today/V134/HomeV134View.swift"),
              let pub = Stage50Source.text("Today/Public/PublicViewsS47.swift"),
              let story = Stage50Source.text("Today/V134/StoryV134.swift"),
              let sheet = Stage50Source.text("Profile/Views/ReportSheet.swift") else { return }
        #expect(!home.contains("ReportSheet(targetType: .user, targetID: p.friendID)"))
        #expect(home.contains("ReportSheet(post: p)"))
        #expect(!pub.contains("ReportSheet(targetType: .user, targetID: owner.id)"))
        #expect(pub.contains("ReportSubjectS50(ownerID: owner.id, ownerName: owner.name, shots: [.init(id: shot.id"))
        #expect(story.contains("ReportSubjectS50(post: current, index: photo)"))
        #expect(story.contains("\"story.menu\""))
        #expect(story.contains("blocked: safetyOpen"))                      // メニューの 間は 進めない
        #expect(!sheet.contains("\"bullying\"; default: reason = \"other\""))
        #expect(sheet.contains("LTToastButton(label: LTCopy.actionRetry)"))   // 失敗は トーストと もう一度
    }

    // MARK: ブロック

    @Test("ブロックした人:API モードは サーバーの 一覧と 解除を 呼ぶ ・ 解除した 人は 一覧から 外す")
    func blockedList() {
        let rows = [BlockedRowS50(id: "a", name: "ちか"), BlockedRowS50(id: "b", name: "")]
        #expect(BlockedListRulesS50.removing("a", from: .list(rows)) == .list([rows[1]]))
        #expect(BlockedListRulesS50.removing("a", from: .failed) == .failed)
        #expect(rows[1].shownName == LTCopy.s50BlockedSomeone)
        let u = LattagFriends.User(uid: "x", handle: "", name: "みお", avatarUrl: nil, tags: nil)
        #expect(BlockedRowS50.from(u).handle == nil)
        guard let friends = Stage50Source.text("CloudKit/LattagFriends.swift"),
              let settings = Stage50Source.text("Today/V134/SettingsV143.swift") else { return }
        #expect(friends.contains("LattagAPI.get(\"/v1/blocks\""))
        #expect(friends.contains("LattagAPI.call(\"DELETE\", \"/v1/blocks/\\(uid)\")"))
        #expect(settings.contains("BlockedListS50"))
        #expect(!settings.contains("SettingsBlockedList()"))
    }

    // MARK: 問い合わせ

    @Test("問い合わせ:種類 4つ(サーバーと 同じ)・ 本文は 空では 送れない ・ 1000 まで ・ 版は app_version")
    func contact() {
        #expect(ContactKindS50.allCases.map(\.rawValue) == ["bug", "account", "safety", "other"])
        #expect(!ContactRulesS50.canSend("  \n "))
        #expect(ContactRulesS50.canSend(" 落ちる "))
        let b = ContactRulesS50.body(kind: .safety, text: "  " + String(repeating: "a", count: 1200), appVersion: "1.0 (3)")
        #expect(b["kind"] as? String == "safety")
        #expect((b["body"] as? String)?.count == 1000)
        #expect(b["app_version"] as? String == "1.0 (3)" && b["appVersion"] == nil)
        #expect(ContactRulesS50.appVersion(["CFBundleShortVersionString": "1.2", "CFBundleVersion": "45"]) == "1.2 (45)")
        guard let settings = Stage50Source.text("Today/V134/SettingsV143.swift"),
              let safety = Stage50Source.text("Settings/SafetyS50.swift") else { return }
        #expect(settings.contains("settings.contact") && settings.contains("ContactSheetS50"))
        #expect(!settings.contains("SupportContact"))
        #expect(safety.contains("\"POST\", \"/v1/support\""))
    }

    // MARK: 生まれ年

    @Test("生まれ年:今年の 誕生日が まだ でも 18歳 以上の 人 だけ 公開に できる")
    func ageRule() {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 8; c.hour = 12
        let now = AgeGateS50.calendar.date(from: c)!
        #expect(AgeGateS50.isAdult(birthYear: 2007, now: now))
        #expect(!AgeGateS50.isAdult(birthYear: 2008, now: now))           // 2026年の 誕生日が まだなら 17歳
        #expect(!AgeGateS50.isAdult(birthYear: 2015, now: now))
        #expect(AgeGateS50.check(year: nil, now: now) == .ask)
        #expect(AgeGateS50.check(year: 2010, now: now) == .under)
        #expect(AgeGateS50.check(year: 1999, now: now) == .ok(year: 1999))
        let ys = AgeGateS50.years(now: now)
        #expect(ys.first == 2026 && ys.last == 1926 && ys.count == 101)
    }

    @Test("生まれ年は 人ごとに のこす ・ 退会で 消す(前の 版の 送った 印も)")
    func ageStorage() throws {
        let d = try #require(UserDefaults(suiteName: "stage50.age"))
        d.removePersistentDomain(forName: "stage50.age")
        #expect(AgeGateS50.year(uid: "a", defaults: d) == nil)
        AgeGateS50.save(2001, uid: "a", defaults: d)
        #expect(AgeGateS50.year(uid: "a", defaults: d) == 2001)
        #expect(AgeGateS50.year(uid: "b", defaults: d) == nil)
        d.set(true, forKey: AgeGateS50.sentKey(uid: "a"))
        AgeGateS50.clear(uid: "a", defaults: d)
        #expect(AgeGateS50.year(uid: "a", defaults: d) == nil && d.object(forKey: AgeGateS50.sentKey(uid: "a")) == nil)
    }

    @Test("生まれ年の 同期:端末に 無い ・ 18歳 未満の 時は サーバーの 年を 見て、サーバーの 年が あれば そちらを 使う(問い合わせで 直した 年も 入る)")
    func ageServerTruth() {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 8; c.hour = 12
        let now = AgeGateS50.calendar.date(from: c)!
        #expect(AgeGateS50.needsServerLookup(local: nil, now: now))
        #expect(AgeGateS50.needsServerLookup(local: 2010, now: now))           // まちがえて 2010 を えらんだ 人も サーバーで 直せる
        #expect(!AgeGateS50.needsServerLookup(local: 1990, now: now))
        #expect(AgeGateS50.resolved(local: 2010, server: 1990, now: now) == 1990)
        #expect(AgeGateS50.resolved(local: nil, server: 1990, now: now) == 1990)
        #expect(AgeGateS50.resolved(local: 2010, server: nil, now: now) == 2010)
        #expect(AgeGateS50.resolved(local: nil, server: 1200, now: now) == nil)  // 変な 値は 使わない
        #expect(AgeGateS50.isValid(1900, now: now) && AgeGateS50.isValid(2026, now: now))
        #expect(!AgeGateS50.isValid(1899, now: now) && !AgeGateS50.isValid(2027, now: now))
        // 公開に する 本文に 毎回 年を のせる(「送った」印は 持たない ・ サーバーが すてても 次の 回に また 送る)
        let pub = LattagFollowsS47.visibilityBody(.public, birthYear: 1990)
        #expect(pub["visibility"] as? String == "public" && pub["birth_year"] as? Int == 1990)
        #expect(LattagFollowsS47.visibilityBody(.private, birthYear: 1990)["birth_year"] == nil)
        #expect(LattagFollowsS47.visibilityBody(.public, birthYear: nil)["birth_year"] == nil)
        // 年齢の 文は 直し方(問い合わせ)も 言う ・ 「1回 だけ 聞く」とは 言わない
        #expect(LTCopy.s50AgeUnder.contains("問い合わせ"))
        #expect(!LTCopy.s50AgeLead.contains("1回だけ"))
    }

    @Test("公開に する API が 403 \"age\" を 返したら 年齢の 文(ほかの 403 は 送れなかった)")
    func serverAgeRefusal() {
        #expect(LattagFollowsS47.setResult(failedStatus: 403, code: "age") == .underAge)
        #expect(LattagFollowsS47.setResult(failedStatus: 403, code: "forbidden") == .failed)
        #expect(LattagFollowsS47.setResult(failedStatus: 429, code: "rate_limited") == .limited)
        #expect(LattagFollowsS47.setResult(failedStatus: 409, code: "birth_year_locked") == .birthYearLocked)
        #expect(LattagFollowsS47.setResult(failedStatus: 400, code: "bad_birth_year") == .failed)
        guard let pub = Stage50Source.text("Today/Public/PublicViewsS47.swift") else { return }
        #expect(pub.contains("case .underAge:"))
        #expect(pub.contains("case .birthYearLocked:"))
        #expect(pub.contains("AgeGateS50.needsServerLookup(local: local)"))
        #expect(!pub.contains("markSent"))
    }

    // MARK: 退会

    private final class Log { var steps: [AccountDeletionFlowS50.Step] = []; var started: [AccountDeletionFlowS50.Step] = [] }
    private struct Boom: Error {}

    private func steps(usesApple: Bool = true, appleCancel: Bool = false, revokeFails: Bool = false, serverOK: Bool = true, log: Log) -> AccountDeletionFlowS50.Steps {
        AccountDeletionFlowS50.Steps(
            usesApple: usesApple,
            apple: { if appleCancel { throw AppleReauthS50.Failure.cancelled }; return AppleProofS50(code: "c", idToken: "t", rawNonce: "n") },
            firebaseReauth: { _ in },
            revoke: { _ in if revokeFails { throw Boom() } },
            server: { serverOK },
            firebaseUser: {},
            cloud: { log.steps.append(.cloud) })
    }

    @Test("退会の 順番:Apple → Firebase に 入りなおす → 失効 → サーバー → Firebase の ユーザー → CloudKit と 端末")
    func deletionOrder() async throws {
        let log = Log()
        var started: [AccountDeletionFlowS50.Step] = []
        try await AccountDeletionFlowS50.run(steps(log: log)) { started.append($0) }
        #expect(started == [.apple, .firebaseReauth, .revoke, .server, .firebaseUser, .cloud])
        #expect(log.steps == [.cloud])
    }

    @Test("退会:Apple を 閉じた ・ 失効 ・ サーバーで 止まったら そこで 止め、端末の データは 消さない(もう一度 ためせる)")
    func deletionStopsOnFailure() async {
        let a = Log()
        await #expect(throws: AccountDeletionFlowS50.Failure.cancelled) { try await AccountDeletionFlowS50.run(steps(appleCancel: true, log: a)) }
        #expect(a.steps.isEmpty)
        let b = Log()
        await #expect(throws: AccountDeletionFlowS50.Failure.failed(.revoke)) { try await AccountDeletionFlowS50.run(steps(revokeFails: true, log: b)) }
        #expect(b.steps.isEmpty)
        let c = Log()
        await #expect(throws: AccountDeletionFlowS50.Failure.failed(.server)) { try await AccountDeletionFlowS50.run(steps(serverOK: false, log: c)) { c.started.append($0) } }
        #expect(c.started == [.apple, .firebaseReauth, .revoke, .server] && c.steps.isEmpty)
        #expect(AccountDeletionMessageS50.text(for: AccountDeletionFlowS50.Failure.cancelled) == LTCopy.s50DeleteAppleCancelled)
        #expect(AccountDeletionMessageS50.text(for: AccountDeletionFlowS50.Failure.failed(.server)) == LTCopy.s50DeleteFailed)
    }

    @Test("退会:Apple の 失効で 止まったら わけを 出し(通信の せいに しない)、2回目は 失効が だめでも のこりを ぜんぶ 消す")
    func deletionRevokeFallback() async throws {
        let a = Log()
        var started: [AccountDeletionFlowS50.Step] = []
        let revoked = try await AccountDeletionFlowS50.run(steps(revokeFails: true, log: a), tolerateRevokeFailure: true) { started.append($0) }
        #expect(!revoked)
        #expect(started == [.apple, .firebaseReauth, .revoke, .server, .firebaseUser, .cloud] && a.steps == [.cloud])
        #expect(try await AccountDeletionFlowS50.run(steps(log: Log()), tolerateRevokeFailure: true))
        // 2回目でも Apple を 閉じた ・ サーバーで 止まった 時は 止める
        await #expect(throws: AccountDeletionFlowS50.Failure.failed(.server)) { try await AccountDeletionFlowS50.run(steps(revokeFails: true, serverOK: false, log: Log()), tolerateRevokeFailure: true) }
        // 文:失効 = 連携の 話(通信と 言わない)・ Apple の 段 = Apple ・ 後半 = のこりを 消す
        let revokeText = AccountDeletionMessageS50.text(for: AccountDeletionFlowS50.Failure.failed(.revoke))
        #expect(revokeText == LTCopy.s50DeleteRevokeFailed && !revokeText.contains("通信"))
        #expect(AccountDeletionMessageS50.text(for: AccountDeletionFlowS50.Failure.failed(.apple)) == LTCopy.s50DeleteAppleCancelled)
        #expect(AccountDeletionMessageS50.text(for: AccountDeletionFlowS50.Failure.failed(.firebaseReauth)) == LTCopy.s50DeleteAppleCancelled)
        #expect(AccountDeletionMessageS50.text(for: AccountDeletionFlowS50.Failure.failed(.firebaseUser)) == LTCopy.s50DeleteFailedRetry)
        #expect(AccountDeletionMessageS50.text(for: AccountDeletionFlowS50.Failure.failed(.cloud)) == LTCopy.s50DeleteFailedRetry)
        guard let view = Stage50Source.text("Settings/AccountDeletionView.swift") else { return }
        #expect(view.contains("try await delete(modelContext, revokeFailedOnce)"))
        #expect(view.contains("== .failed(.revoke) { revokeFailedOnce = true }"))
    }

    @Test("退会:サーバーの アカウントは 端末の「登録ずみ」の 印に たよらず 消す ・ もう ない と 見るのは 403 / 404 だけ(401 ・ 電波 は 止める)")
    func serverDeletion() {
        #expect(LattagAccount.serverAccountGone(LattagAPI.Failure.http(403, "forbidden")))
        #expect(LattagAccount.serverAccountGone(LattagAPI.Failure.http(404, "not_found")))
        #expect(!LattagAccount.serverAccountGone(LattagAPI.Failure.http(401, "unauthorized")))
        #expect(!LattagAccount.serverAccountGone(LattagAPI.Failure.http(500, "")))
        #expect(!LattagAccount.serverAccountGone(LattagAPI.Failure.offline))
        #expect(!LattagAccount.serverAccountGone(LattagAPI.Failure.noToken))
        guard let acc = Stage50Source.text("CloudKit/LattagAccount.swift") else { return }
        let fn = acc.components(separatedBy: "static func deleteServerAccount()").last?.components(separatedBy: "\n    }\n").first ?? ""
        #expect(!fn.contains("isRegistered"))
        #expect(fn.contains("deletedKey"))
    }

    @Test("字数は サーバー(zod = UTF-16)で 数える ・ 絵文字や 外字の 字の とちゅうでは 切らない")
    func utf16Limits() {
        let emoji = String(repeating: "😀", count: 150)                       // 150字 だが UTF-16 は 300
        let clipped = TextLimitS50.clip(emoji, utf16Max: 200)
        #expect(clipped.utf16.count == 200 && clipped.count == 100)
        let family = "👨‍👩‍👧‍👦"                                                 // 1字 = UTF-16 で 11
        #expect(TextLimitS50.clip("あ" + family, utf16Max: 5) == "あ")          // とちゅうで 切らない
        #expect(TextLimitS50.clip("abc", utf16Max: 200) == "abc")
        let note = ReportTargetS50(kind: .shot, id: "a").body(reason: .other, note: String(repeating: "𠮷", count: 150))["note"] as? String
        #expect((note?.utf16.count ?? 0) <= ReportRulesS50.noteMax && note?.count == 100)
        let body = ContactRulesS50.body(kind: .bug, text: String(repeating: family, count: 200), appVersion: "1.0 (1)")["body"] as? String
        #expect((body?.utf16.count ?? 0) <= ContactRulesS50.bodyMax && (body?.unicodeScalars.count ?? 0) <= 2000)
    }

    @Test("Firebase に 入って いない 人(DEBUG の テスト用ユーザー)は サーバーと 端末 だけ")
    func deletionWithoutApple() async throws {
        let log = Log()
        var started: [AccountDeletionFlowS50.Step] = []
        try await AccountDeletionFlowS50.run(steps(usesApple: false, log: log)) { started.append($0) }
        #expect(started == [.server, .cloud])
    }

    @Test("退会の コード:revokeToken ・ currentUser.delete ・ 公開DB の @ID を 消す(自分の もの だけ)")
    func deletionSource() {
        #expect(HandleService.canDelete(recordOwner: "me", ownerKey: "me"))
        #expect(!HandleService.canDelete(recordOwner: "other", ownerKey: "me"))
        #expect(!HandleService.canDelete(recordOwner: nil, ownerKey: "me"))
        #expect(!HandleService.canDelete(recordOwner: "", ownerKey: ""))
        guard let flow = Stage50Source.text("Settings/AccountDeletionS50.swift"),
              let service = Stage50Source.text("CloudKit/AccountDeletionService.swift") else { return }
        #expect(flow.contains("Auth.auth().revokeToken(withAuthorizationCode: p.code)"))
        #expect(flow.contains("try await u.delete()"))
        #expect(flow.contains("u.reauthenticate(with: OAuthProvider.appleCredential("))
        #expect(service.contains("HandleService.deleteOwned(user.username, ownerKey: user.id.uuidString)"))
        #expect(service.contains("AccountDeletionFlowS50.run("))
    }

    // MARK: プライバシー マニフェスト ・ iPhone だけ

    private func manifest(_ path: String) throws -> [String: Any]? {
        guard Stage03aSource.available else { return nil }
        let data = try Data(contentsOf: Stage03aSource.root.appendingPathComponent(path))
        return try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }
    private func reasons(_ m: [String: Any]) -> [String: [String]] {
        var out: [String: [String]] = [:]
        for e in (m["NSPrivacyAccessedAPITypes"] as? [[String: Any]]) ?? [] {
            if let t = e["NSPrivacyAccessedAPIType"] as? String { out[t] = e["NSPrivacyAccessedAPITypeReasons"] as? [String] }
        }
        return out
    }

    @Test("PrivacyInfo.xcprivacy:アプリ(UserDefaults CA92.1 + 1C8F.1 ・ ファイル日時 C617.1 ・ 追跡 なし)と ウィジェット(App Group の 1C8F.1)")
    func privacyManifests() throws {
        guard let app = try manifest("App/PrivacyInfo.xcprivacy"), let widget = try manifest("LaterWidget/PrivacyInfo.xcprivacy") else { return }
        #expect(app["NSPrivacyTracking"] as? Bool == false)
        #expect(reasons(app)["NSPrivacyAccessedAPICategoryUserDefaults"] == ["CA92.1", "1C8F.1"])
        #expect(reasons(app)["NSPrivacyAccessedAPICategoryFileTimestamp"] == ["C617.1"])
        let types = ((app["NSPrivacyCollectedDataTypes"] as? [[String: Any]]) ?? []).compactMap { $0["NSPrivacyCollectedDataType"] as? String }
        for t in ["NSPrivacyCollectedDataTypeUserID", "NSPrivacyCollectedDataTypeName", "NSPrivacyCollectedDataTypePhotosorVideos"] { #expect(types.contains(t), "\(t)") }
        for e in (app["NSPrivacyCollectedDataTypes"] as? [[String: Any]]) ?? [] { #expect(e["NSPrivacyCollectedDataTypeTracking"] as? Bool == false) }
        #expect(widget["NSPrivacyTracking"] as? Bool == false)
        #expect(reasons(widget)["NSPrivacyAccessedAPICategoryUserDefaults"] == ["1C8F.1"])
    }

    @Test("マニフェストは アプリと ウィジェットの Resources に 入る ・ iPhone だけ(TARGETED_DEVICE_FAMILY = 1)")
    func projectSettings() throws {
        guard let pbx = Stage50Source.text("Later 再度.xcodeproj/project.pbxproj") else { return }
        #expect(pbx.components(separatedBy: "/* PrivacyInfo.xcprivacy in Resources */,").count - 1 == 2)
        #expect(!pbx.contains("TARGETED_DEVICE_FAMILY = \"1,2\""))
        #expect(pbx.contains("TARGETED_DEVICE_FAMILY = 1;"))
        // 2つの Resources(アプリ ・ ウィジェット)に 1つずつ
        let phases = pbx.components(separatedBy: "isa = PBXResourcesBuildPhase;").dropFirst().map { $0.components(separatedBy: "};").first ?? "" }
        #expect(phases.filter { $0.contains("PrivacyInfo.xcprivacy in Resources") }.count == 2)
    }
}
