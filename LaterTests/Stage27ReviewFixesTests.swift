import Testing
import Foundation
@testable import Later_再度

// 段階27:レビューで 見つかった バグ 5件
//  1 おたがいに 申請 → すぐ 友だち(「申請中」と うそを 出さない)
//  2 はじめての 設定で @ID を 決めなおしたら サーバー ・ CloudKit の 予約も そろえる
//  3 起動の お願いの シートが 出て いる 間に 来た 招待 ・ @ID かぶりの シートは 閉じた あとで 出す
//  4 Apple で つなぎなおす は 1回の 起動で 2回 出さない
//  5 コメントの 後ろに 入って 消えて いた 修飾子を コードに もどす

private enum Stage27Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
}

// MARK: 1

@MainActor struct Stage27FriendSendTests {
    @Test("サーバーが friends を 返したら 友だち(requested に まとめない)・ 失敗は nil")
    func outcomeKeepsFriends() {
        #expect(FriendRequests.outcome(.friends) == .friends)
        #expect(FriendRequests.outcome(.requested) == .requested)
        #expect(FriendRequests.outcome(.failed) == nil)
        #expect(FriendRequests.outcome(.limited) == nil)
        #expect(FriendRequests.outcome(.notFound) == nil)
    }

    @Test("古い Worker の mutual / already も 友だち")
    func workerStatus() {
        #expect(FriendRequests.outcome(workerStatus: "mutual") == .friends)
        #expect(FriendRequests.outcome(workerStatus: "already") == .friends)
        #expect(FriendRequests.outcome(workerStatus: "pending") == .requested)
    }

    @Test("プロフィール:送った あと friends なら 友だち ・ requested なら 申請中")
    func profileRelation() {
        #expect(FriendProfileActionsV147.relation(after: .friends) == .friend)
        #expect(FriendProfileActionsV147.relation(after: .requested) == .requested)
    }

    @Test("さがす 画面 ・ プロフィールは 結果を 見て 表示と 振動を 分ける")
    func callersUseOutcome() throws {
        guard let friends = Stage27Source.text("Today/V64/FriendsV68View.swift"),
              let profile = Stage27Source.text("Today/V147/FriendProfileV147.swift") else { return }
        #expect(friends.contains("FriendRequests.sendOutcome(to: rn"))
        #expect(friends.contains("case .friends?: acceptedTo.insert(p.id); LTHaptics.play(.friend)"))
        #expect(profile.contains("FriendRequests.sendOutcome(to: pid"))
        #expect(profile.contains("LTHaptics.play(.friend)"))
        #expect(!profile.contains("onSuccess: { store.setRelation(p.id, .requested) }"))
    }
}

// MARK: 2

@MainActor struct Stage27SetupAccountTests {
    @Test("送った 名前・@ID・タグと 同じ なら 送らない ・ ちがえば もう一度")
    func needsSend() {
        let a = OnboardingSetupAccountRules.Sent(handle: "yoko", name: "ようこ", tags: ["カフェ"])
        #expect(OnboardingSetupAccountRules.needsSend(last: nil, now: a))
        #expect(!OnboardingSetupAccountRules.needsSend(last: a, now: a))
        #expect(OnboardingSetupAccountRules.needsSend(last: a, now: .init(handle: "yoko2", name: "ようこ", tags: ["カフェ"])))
        #expect(OnboardingSetupAccountRules.needsSend(last: a, now: .init(handle: "yoko", name: "よう", tags: ["カフェ"])))
        #expect(OnboardingSetupAccountRules.needsSend(last: a, now: .init(handle: "yoko", name: "ようこ", tags: [])))
    }

    @Test("決めなおした 時だけ 前の @ID を 外す(空 ・ 同じ なら 外さない)")
    func setupPrevious() {
        #expect(HandleService.setupPrevious(current: "yoko", new: "yoko2") == "yoko")
        #expect(HandleService.setupPrevious(current: "yoko", new: "YOKO") == nil)
        #expect(HandleService.setupPrevious(current: "", new: "yoko") == nil)
    }

    @Test("はじめての 設定は 前の @ID を すぐ 外す ・ 変更は 14日")
    func releaseDate() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(HandleService.previousReleaseDate(initialSetup: true, now: now) == now)
        let later = HandleService.previousReleaseDate(initialSetup: false, now: now)
        #expect(abs(later.timeIntervalSince(now) - Double(HandleRules.changeIntervalDays) * 86400) < 3700)   // 夏時間の ずれ まで
    }

    @Test("ID の 段は 前の @ID を わたし、初回の 確保として とる(lastChange を 書かない)・ 1回 だけ の 印は ない")
    func onboardingWiring() {
        guard let onb = Stage27Source.text("Onboarding/V64/OnboardingV64View.swift"),
              let hs = Stage27Source.text("CloudKit/HandleService.swift") else { return }
        #expect(onb.contains("previous: HandleService.setupPrevious(current: profile.username, new: h), initialSetup: true"))
        #expect(!onb.contains("accountReady"))
        #expect(hs.contains("markClaimed(changed: !initialSetup && previous != nil && previous != h)"))
        #expect(hs.contains("if initialSetup { markClaimed(changed: false)"))
    }
}

// MARK: 3 ・ 4

@MainActor struct Stage27LaunchPromptTests {
    @Test("お願いが 出て いなければ すぐ 出す")
    func presentsNow() {
        let q = LaunchPromptQueueV170()
        var shown = false
        q.presentAfterPrompt { shown = true }
        #expect(shown)
    }

    @Test("お願いが 出て いる 間は 控え、閉じた あとで 出す")
    func defersUntilClosed() async {
        let q = LaunchPromptQueueV170()
        q.current = .apple
        var shown = 0
        q.presentAfterPrompt { shown += 1 }
        #expect(shown == 0)
        try? await Task.sleep(for: .seconds(0.3))
        #expect(shown == 0)                       // 閉じる まで 出さない
        let wait = q.closed()
        #expect(wait != nil)
        #expect(shown == 0)                       // 閉じる 動きの すきまでは 出さない
        await wait?.value
        #expect(shown == 1)
        #expect(q.closed() == nil)                // 2回 閉じても 2回 出さない
        #expect(shown == 1)
    }

    @Test("根もとの 招待 ・ @ID かぶりの シートは お願いの 後ろに 回す")
    func appWiring() {
        guard let app = Stage27Source.text("App/Views/LaterApp.swift") else { return }
        #expect(app.contains("LaunchPromptQueueV170.shared.presentAfterPrompt { inviteCode = code }"))
        #expect(app.contains(".lattagHandleConflict)) { _ in presentHandleConflict() }"))
        #expect(!app.contains("{ _ in showHandleConflict = true }"))
    }

    @Test("Apple で つなぎなおす は この 起動で もう 出したら 出さない")
    func appleOncePerLaunch() {
        let before = AppleReconnectGateV19.askedThisLaunch
        defer { AppleReconnectGateV19.askedThisLaunch = before }
        AppleReconnectGateV19.askedThisLaunch = true
        #expect(!LaunchPromptQueueV170.stillNeeded(.apple))
        guard let src = Stage27Source.text("App/Views/LaunchPromptsV170.swift") else { return }
        #expect(src.contains("!AppleFirebaseAuth.snoozed && !AppleReconnectGateV19.askedThisLaunch"))
    }
}

// MARK: 5

struct Stage27CommentModifierTests {
    @Test("行の コメントの 後ろに 修飾子(.font など)が 入って 消えて いる 行が ない")
    func noModifiersInsideComments() throws {
        guard Stage03aSource.available else { return }
        let re = try NSRegularExpression(pattern: #"[^/:]//[^/"`][^"`]*[)ぁ-んァ-ン一-龥]\.(font|foregroundStyle|padding|frame|background|accessibility[A-Za-z]*|lineLimit|minimumScaleFactor|multilineTextAlignment|opacity|overlay|cropped|settingAlphaOne)\("#)
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            for (i, line) in lines.enumerated() where re.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                hits.append("\(path):\(i + 1)")
            }
        }
        #expect(hits.isEmpty, "\(hits)")
    }

    @Test("Friends の 下の 1行は 12pt ・ ink2 ・ 中央")
    func friendsFooter() {
        guard let src = Stage27Source.text("Today/V64/FriendsV68View.swift") else { return }
        #expect(src.contains("Text(\"名前で見つかるのは「名前で見つかる」がオンの人だけ\")\n                .font(Typo.ui(600, 12)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)"))
    }
}
