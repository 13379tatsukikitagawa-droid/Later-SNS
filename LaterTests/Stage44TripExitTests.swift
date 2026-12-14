import Testing
import Foundation
import CloudKit
@testable import Later_再度

// 段階44:Trip を ぬけた / おわった 直後は すぐ Home(部屋 ・ シートを ぜんぶ 閉じる ・ 一覧から すぐ 消す ・ 失敗したら もどす)

private enum Stage44Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
}

struct Stage44TripNavTests {
    private let a = UUID(), b = UUID()

    @Test("ぬけた / おわった:部屋 ・ チャット ・ シート ・ 設定 ・ QR を ぜんぶ 閉じて Home の 最初の ページへ")
    func exitedClosesEverything() {
        let s = TripNavState(room: a, chat: a, sheet: b, settings: a, inviteQR: b, homeTab: 1)
        let next = s.exited()
        #expect(next == TripNavState(homeTab: 0))
        #expect(!next.showsTripScreen)
        #expect(next.homeTab == TripExitRules.homeTab)
    }

    @Test("どこから 入った 部屋でも 同じ(一覧 ・ 招待リンク ・ 通知 = 部屋だけ / チャットだけ / シートだけ)")
    func exitedFromAnyEntry() {
        for s in [TripNavState(room: a, homeTab: 1), TripNavState(chat: a), TripNavState(sheet: a), TripNavState(settings: a), TripNavState(inviteQR: a, homeTab: 1)] {
            #expect(s.showsTripScreen)
            #expect(s.exited() == TripNavState(homeTab: 0))
        }
    }

    @Test("ほかの 人が おわらせた:その Trip の 画面 だけ 閉じる(ほかの Trip と タブは そのまま)")
    func endedByOthersClosesOnlyThatTrip() {
        let s = TripNavState(room: a, chat: a, sheet: b, settings: nil, inviteQR: a, homeTab: 1)
        let next = s.ended(a)
        #expect(next.room == nil && next.chat == nil && next.inviteQR == nil)
        #expect(next.sheet == b)
        #expect(next.homeTab == 1)
    }

    @Test("処理の 終わりを 待たずに もどる(1秒 以内 ・ 視差効果を減らす では もっと 早く)")
    func commitIsQuick() {
        #expect(TripExitRules.commitDelay(reduceMotion: false) < 1.0)
        #expect(TripExitRules.commitDelay(reduceMotion: false) > TripExitRules.tearSeconds)
        #expect(TripExitRules.commitDelay(reduceMotion: true) < TripExitRules.commitDelay(reduceMotion: false))
        #expect(TripExitRules.commitDelay(reduceMotion: true) >= TripExitRules.reducedMotionSeconds)
    }

    @Test("結果の トースト:成功 = 成功 ・ 失敗 = エラー(名前 入り ・ わかち書き なし)")
    func toasts() {
        let ok = TripExitRules.toast(.leave, name: "京都", succeeded: true)
        #expect(ok.kind == .success && ok.text.contains("京都") && ok.text.contains("抜けました"))
        let end = TripExitRules.toast(.end, name: "京都", succeeded: true)
        #expect(end.kind == .success && end.text.contains("終わりました"))
        let ng = TripExitRules.toast(.leave, name: "京都", succeeded: false)
        #expect(ng.kind == .error && ng.text.contains("京都") && !ng.text.contains("抜けました"))
        #expect(TripExitRules.toast(.end, name: "京都", succeeded: false).kind == .error)
        for t in [ok.text, end.text, ng.text] { #expect(!t.contains(" ") && !t.contains("　")) }
    }
}

@MainActor
struct Stage44TripLeaveStoreTests {
    @Test("一覧から すぐ 消す → 失敗したら もどす")
    func hideAndRestore() {
        let store = TripLeaveStore()
        let a = UUID(), b = UUID()
        #expect(store.visible([a, b], id: { $0 }) == [a, b])
        store.hide(a)
        #expect(store.isHidden(a))
        #expect(store.visible([a, b], id: { $0 }) == [b])
        store.restore(a)
        #expect(!store.isHidden(a))
        #expect(store.visible([a, b], id: { $0 }) == [a, b])
    }
}

struct Stage44TripExitSourceTests {
    @Test("確認の 重ね(GroupLeaveOverlay)は 処理を 待たない ・「ホームへ」ボタンを 出さない")
    func overlayDoesNotWait() {
        let s = Stage44Source.text("Today/GroupLeave.swift")
        #expect(!s.contains("let perform:"))
        #expect(!s.contains("successAt"))
        #expect(s.contains("let onCommit: () -> Void"))
        let overlay = s.components(separatedBy: "struct GroupLeaveOverlay").last?.components(separatedBy: "struct GroupEndedView").first ?? ""
        #expect(!overlay.contains("onHome"))
    }

    @Test("TodayView:決めたら すぐ 一覧から 消して Home へ ・ 処理は 裏で ・ 失敗で もどす")
    func todayViewCommits() {
        let s = Stage44Source.text("Today/TodayView.swift")
        #expect(s.contains("commitTripExit("))
        #expect(s.contains("TripLeaveStore.shared.hide(id)"))
        #expect(s.contains("TripLeaveStore.shared.restore(id)"))
        #expect(s.contains("tripNavState.exited()"))
        #expect(s.contains("post(name: .homeFirstPageRequested"))
        // 部屋の 入口(一覧 ・ 通知 ・ 招待リンク)は どれも sharedGroups から さがす = 消した Trip は ひらかない
        #expect(s.contains("TripLeaveStore.shared.visible(userGroups"))
        #expect(s.contains("private func openChat(_ id: UUID) {\n        guard let group = sharedGroups.first(where: { $0.id == id })"))
        #expect(s.contains("guard let id = note.object as? UUID, let group = sharedGroups.first(where: { $0.id == id })"))
    }

    @Test("Home と 画面の 切りかえが 知らせを 聞く ・ おわった Trip は 作成者の 端末からも 消える")
    func homeListensAndEndRemoves() {
        #expect(Stage44Source.text("Today/V134/HomeV134View.swift").contains("for: .homeFirstPageRequested"))
        #expect(Stage44Source.text("App/Views/MainNavigationView.swift").contains("for: .homeFirstPageRequested"))
        let g = Stage44Source.text("Today/GroupSettings.swift")
        let end = g.components(separatedBy: "static func endTrip(").last ?? ""
        #expect(end.contains("LeftGroupsStore.add(zoneID)"))
        #expect(end.contains("context.delete(group)"))
        // 段階60:プロフィールの Trip の 列(前の アーカイブ画面だけが 出して いた)は 消した。ぬけた Trip が プロフィールに 出る 所は ない
        #expect(!Stage44Source.text("Today/V64/ProfileV82View.swift").contains("ProfileTripRow"))
    }
}

// 段階44:作成者が おわった Trip は ゾーン(作成者の 私有DB)ごと 裏で 消す(自分の Trip の ゾーン だけ ・ 失敗は 次の 起動で もう一度)
@Suite(.serialized)
struct Stage44EndedTripZoneTests {
    private let me = "_abc123"

    @Test("消して よいのは 自分が 持ち主の `group-<UUID>` の ゾーン だけ(ME ・ 既定 ・ 他人の ゾーンは 消さない)")
    func onlyOwnTripZone() {
        let id = UUID()
        let own = CKRecordZone.ID(zoneName: CloudKitZoneNaming.groupZoneName(groupID: id), ownerName: me)
        #expect(EndedTripZoneStore.isOwnTripZone(own, me: me, groupID: id))
        #expect(EndedTripZoneStore.isOwnTripZone(own, me: me))
        #expect(!EndedTripZoneStore.isOwnTripZone(own, me: me, groupID: UUID()))          // ほかの Trip の 名前
        #expect(!EndedTripZoneStore.isOwnTripZone(own, me: nil))                           // 自分が わからない
        #expect(!EndedTripZoneStore.isOwnTripZone(CKRecordZone.ID(zoneName: own.zoneName, ownerName: "_someoneElse"), me: me))
        #expect(!EndedTripZoneStore.isOwnTripZone(CKRecordZone.ID(zoneName: "me", ownerName: me), me: me))          // ME / Recap
        #expect(!EndedTripZoneStore.isOwnTripZone(CKRecordZone.ID(zoneName: CKRecordZone.ID.defaultZoneName, ownerName: me), me: me))
        #expect(!EndedTripZoneStore.isOwnTripZone(CKRecordZone.ID(zoneName: "group-notauuid", ownerName: me), me: me))
    }

    @Test("待ちの 列:足す → 2重に しない → 外す")
    func pendingList() {
        let z = CKRecordZone.ID(zoneName: CloudKitZoneNaming.groupZoneName(groupID: UUID()), ownerName: me)
        let before = EndedTripZoneStore.all.count
        EndedTripZoneStore.add(z); EndedTripZoneStore.add(z)
        #expect(EndedTripZoneStore.all.filter { $0 == z }.count == 1)
        EndedTripZoneStore.remove(z)
        #expect(!EndedTripZoneStore.all.contains(z))
        #expect(EndedTripZoneStore.all.count == before)
    }

    @Test("成功 ・ もう 無い = 待ちから 外す / 電波 などの 失敗 = のこして 次の 起動で もう一度")
    func retryRule() {
        #expect(EndedTripZoneStore.isDone(nil))
        #expect(EndedTripZoneStore.isDone(CKError(.zoneNotFound)))
        #expect(EndedTripZoneStore.isDone(CKError(.unknownItem)))
        #expect(!EndedTripZoneStore.isDone(CKError(.networkUnavailable)))
        #expect(!EndedTripZoneStore.isDone(CKError(.serviceUnavailable)))
    }

    @Test("endTrip は ゾーンを 待ちに 入れて 裏で 消す ・ 起動の 時にも 消しのこしを 消す ・ 確認の 文は うそを 言わない")
    func wiring() {
        let g = Stage44Source.text("Today/GroupSettings.swift")
        let end = g.components(separatedBy: "static func endTrip(").last ?? ""
        #expect(end.contains("EndedTripZoneStore.isOwnTripZone(zoneID, me: cloudKitManager.currentUserRecordName, groupID: group.id)"))
        #expect(end.contains("EndedTripZoneStore.add(zoneID)"))
        #expect(end.contains("Task { await deleteEndedTripZones() }"))
        #expect(end.contains("privateCloudDatabase.modifyRecordZones(saving: [], deleting: [zoneID])"))
        #expect(Stage44Source.text("App/Views/LaterApp.swift").contains("await GroupLeaveService.deleteEndedTripZones()"))
        #expect(!Stage44Source.text("Today/GroupLeave.swift").contains("写真はすぐには消えない"))
    }
}

// S116B:Trip 0件 = 写真が 主役の 1枚の カード(見出し + 説明 → ライムの［Tripをつくる］→ 参加 2つ)。紙の 券 ・ 傾き ・ 浮く ・ 光 は 出さない
@MainActor
struct Stage44TripEmptyTests {
    @Test("見える 高さ から 上の バーを 引く(iOS 26 より 前は 下の バーも)・ 測れない 間は 0")
    func available() {
        #expect(TripEmptyLayoutV173.available(visibleHeight: 0, topInset: 120, legacyBar: false) == 0)
        #expect(TripEmptyLayoutV173.available(visibleHeight: 700, topInset: 120, legacyBar: false) == 580)
        let legacy = TripEmptyLayoutV173.available(visibleHeight: 700, topInset: 120, legacyBar: true)
        #expect(legacy == 580 - (HomeV134Rules.bottomBarInset(safeBottom: 0) - 10))
        #expect(TripEmptyLayoutV173.available(visibleHeight: 100, topInset: 120, legacyBar: false) == 0)
    }

    @Test("SE 〜 Pro Max:のこりの 高さは 写真の 帯へ(最小 〜 最大)・ 入る 高さなら カードが 下の バーの 上で 終わる ・ SE は 見出し 36")
    func metrics() {
        typealias L = TripEmptyLayoutV173
        for h in [430.0, 520, 600, 700, 900] as [CGFloat] {
            let head = L.heading(available: h)
            let band = L.band(available: h, heading: head)
            #expect(band >= L.bandMin && band <= L.bandMax, "\(h)")
            let total = L.cardTop + band + L.content(heading: head) + L.bottomGap
            if band > L.bandMin && band < L.bandMax { #expect(abs(total - h) < 0.5, "\(h)") }
        }
        #expect(L.heading(available: 430) == L.headingSmall && L.heading(available: 600) == L.headingLarge)
        #expect(L.band(available: 0, heading: L.headingLarge) == L.bandMin)
        #expect(L.cardMargin == 16 && L.cardRadius == 32)
        #expect(L.createHeight >= 44 && L.joinHeight >= 44)
        #expect(L.fade(band: 200).length > 0 && L.fade(band: 200).tail > 0)
    }

    @Test("文:見出しは 英語の セリフ(斜体 1語)・ 説明と ボタンは 日本語 ・ わかち書き なし ・ ボタンの 名前は 前の まま")
    func copyAndShape() {
        #expect(LTCopy.tripEmptyHeadingLead == "Go" && LTCopy.tripEmptyHeadingEm == "somewhere.")
        let line = LTCopy.tripEmptyLine(n: "\(TripV143Rules.perDay)")
        #expect(line.contains("23") && line.contains("9:00") && !line.contains(" "))
        #expect(LTCopy.tripEmptyCreate == "Tripを作る" && LTCopy.tripEmptyJoin == "QRかリンクで参加")   // 一覧の 2つの ボタンは 前の まま
        #expect(LTCopy.tripEmptyJoinQR == "QRを読む" && LTCopy.tripEmptyJoinLink == "リンク・KEY")
        #expect(LTCopy.tripEmptyJoinQRA11y.contains("QR") && LTCopy.tripEmptyJoinLinkA11y.contains("KEY"))
    }

    @Test("参加は 2つの 行き先(QR = 読む 画面 ・ リンク = KEY の 画面)・ ライム なし")
    func joinButtons() {
        let src = Stage44Source.text("Today/V64/TripHubView.swift")
        guard !src.isEmpty else { return }
        #expect(src.contains("JoinFlowStart.passphrase") && src.contains("onJoin: onJoinKey, onJoinCode: onJoinCode"))
        #expect(src.contains("\"trip.empty.join.qr\"") && src.contains("\"trip.empty.join.link\""))
        #expect(src.contains("LTCopy.tripEmptyJoinQRA11y") && src.contains("LTCopy.tripEmptyJoinLinkA11y"))
        let join = src.components(separatedBy: "private func joinButton(").last?.components(separatedBy: "struct TripEmptyHeadingV173").first ?? ""
        #expect(!join.contains("LTColor.lime"), "参加の ボタンに ライムを 使わない")
    }

    @Test("Apple らしく:ライムは［Tripをつくる］1つ ・ 紙の 券 ・ 消印 ・ 傾き ・ 浮く ・ 光 ・ くり返しの 動き ・ 重い 影は ない")
    func calm() throws {
        let src = Stage44Source.text("Today/V64/TripHubView.swift")
        guard !src.isEmpty else { return }
        let empty = (src.components(separatedBy: "enum TripEmptyLayoutV173").last ?? "").components(separatedBy: "// MARK: - S111").first ?? ""
        let n = { (k: String) in empty.components(separatedBy: k).count - 1 }
        #expect(n("LTColor.lime") - n("LTColor.limeInk") == 1, "ライムは 1つ")
        for gone in ["TripPassPaper()", "TripPassPerforation()", "ZeroPostmarkV172(", "rotationEffect", "rotation3DEffect", "GlassTilt", "PausableTimeline", "keyframeAnimator",
                     "repeatForever", ".shadow(", ".blur(", "TripEmptyPassV173", "TripEmptyMotionV174", "TripEmptySheenV174", "airplane"] {
            #expect(n(gone) == 0, "\(gone)")
        }
        #expect(n("Typo.title(") == 0 && n("LTFont.display(") == 2, "S118:見出しは システム書体の 太字(セリフを 使わない)")
        #expect(src.contains(".accessibilityIdentifier(\"trip.empty.card\")") && src.contains("LTCopy.tripEmptyCreate"))
        // 券の 面は 平らな 1色(粒子 ・ 反りの 光なし)・ 封筒の 絵は もう ない
        let pass = Stage44Source.text("Pop/TripPass.swift")
        #expect(!pass.contains("ZeroPaperTextureV172") && !pass.contains("curlSheen") && !pass.contains("ZeroPaperV172"))
        #expect(Stage44Source.text("Today/V172/EnvelopeArtV172.swift").isEmpty)
    }
}
