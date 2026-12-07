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

    @Test("問い合わせ:種類 4つ ・ 本文は 空では 送れない ・ 1000字 まで ・ 版を つける")
    func contact() {
        #expect(ContactKindS50.allCases.map(\.rawValue) == ["bug", "question", "safety", "other"])
        #expect(!ContactRulesS50.canSend("  \n "))
        #expect(ContactRulesS50.canSend(" 落ちる "))
        let b = ContactRulesS50.body(kind: .safety, text: "  " + String(repeating: "a", count: 1200), appVersion: "1.0 (3)")
        #expect(b["kind"] as? String == "safety")
        #expect((b["body"] as? String)?.count == 1000)
        #expect(b["appVersion"] as? String == "1.0 (3)")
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
        #expect(AgeGateS50.check(year: nil, sent: false, now: now) == .ask)
        #expect(AgeGateS50.check(year: 2010, sent: false, now: now) == .under)
        #expect(AgeGateS50.check(year: 1999, sent: false, now: now) == .ok(year: 1999, needsSend: true))
        #expect(AgeGateS50.check(year: 1999, sent: true, now: now) == .ok(year: 1999, needsSend: false))
        let ys = AgeGateS50.years(now: now)
        #expect(ys.first == 2026 && ys.last == 1926 && ys.count == 101)
    }

    @Test("生まれ年は 人ごとに 1回 だけ のこす(送った 印も)・ 退会で 消す")
    func ageStorage() throws {
        let d = try #require(UserDefaults(suiteName: "stage50.age"))
        d.removePersistentDomain(forName: "stage50.age")
        #expect(AgeGateS50.year(uid: "a", defaults: d) == nil)
        AgeGateS50.save(2001, uid: "a", defaults: d)
        #expect(AgeGateS50.year(uid: "a", defaults: d) == 2001)
        #expect(AgeGateS50.year(uid: "b", defaults: d) == nil)
        #expect(!AgeGateS50.isSent(uid: "a", defaults: d))
        AgeGateS50.markSent(uid: "a", defaults: d)
        #expect(AgeGateS50.isSent(uid: "a", defaults: d))
        AgeGateS50.clear(uid: "a", defaults: d)
        #expect(AgeGateS50.year(uid: "a", defaults: d) == nil && !AgeGateS50.isSent(uid: "a", defaults: d))
    }

    @Test("公開に する API が 403 \"age\" を 返したら 年齢の 文(ほかの 403 は 送れなかった)")
    func serverAgeRefusal() {
        #expect(LattagFollowsS47.setResult(failedStatus: 403, code: "age") == .underAge)
        #expect(LattagFollowsS47.setResult(failedStatus: 403, code: "forbidden") == .failed)
        #expect(LattagFollowsS47.setResult(failedStatus: 429, code: "rate_limited") == .limited)
        guard let pub = Stage50Source.text("Today/Public/PublicViewsS47.swift") else { return }
        #expect(pub.contains("case .underAge:"))
        #expect(pub.contains("AgeGateS50.check(year: AgeGateS50.year(), sent: AgeGateS50.isSent())"))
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
