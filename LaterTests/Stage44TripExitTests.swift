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
        #expect(ok.kind == .success && ok.text.contains("京都") && ok.text.contains("ぬけました"))
        let end = TripExitRules.toast(.end, name: "京都", succeeded: true)
        #expect(end.kind == .success && end.text.contains("おわりました"))
        let ng = TripExitRules.toast(.leave, name: "京都", succeeded: false)
        #expect(ng.kind == .error && ng.text.contains("京都") && !ng.text.contains("ぬけました"))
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

// v173:Trip 0件 = 0人 Home と 同じ ことば(セリフの 見出し + 1行 → 主役の 紙の 券 1枚 → 手がかり ・ しずかな 参加)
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

    @Test("SE 〜 Pro Max:券は 左右 31 を のこす ・ 入る 高さなら 全部 入る ・ 低い 画面は 小さく(0.72 まで)")
    func metrics() {
        for (h, w) in [(CGFloat(430), CGFloat(375)), (520, 375), (600, 390), (700, 430)] {
            let m = TripEmptyLayoutV173.metrics(available: h, width: w)
            #expect(m.passW <= w - TripEmptyLayoutV173.sideMargin * 2 + 0.5, "\(h)×\(w)")
            #expect(m.k >= TripEmptyLayoutV173.floorK - 0.001 && m.k <= TripEmptyLayoutV173.maxK)
            if m.k > TripEmptyLayoutV173.floorK + 0.001 { #expect(TripEmptyLayoutV173.required(m) <= h, "\(h)×\(w)") }
            // S111:券は カードの 中 いっぱい(画面の 左右 24)・ 写真が 消えはじめる 所は 券の 上
            #expect(TripEmptyLayoutV173.wideWidth(screen: w, m) == max(m.passW, w - 48), "\(h)×\(w)")
            #expect(TripEmptyLayoutV173.fade(m).tail < m.passH)
            // のこりの 高さは 写真の 帯へ(黒い 空きを のこさない)・ 入らない 時は 最小
            let band = TripEmptyLayoutV173.band(available: h, m)
            #expect(band >= TripEmptyLayoutV173.bandMin)
            if TripEmptyLayoutV173.required(m) <= h {
                #expect(abs(TripEmptyLayoutV173.required(m) - TripEmptyLayoutV173.bandMin + band - h) < 0.5, "\(h)×\(w)")
            }
        }
        #expect(TripEmptyLayoutV173.metrics(available: 430, width: 375).k < TripEmptyLayoutV173.metrics(available: 700, width: 430).k)
        #expect(TripEmptyLayoutV173.metrics(available: 430, width: 375).heading == TripEmptyLayoutV173.headingSmall)
    }

    @Test("文:見出しは 英語の セリフ(斜体 1語)・ 説明と 小さな 字は 日本語 ・ わかち書き なし ・ ボタンの 名前は 前の まま")
    func copyAndShape() {
        #expect(LTCopy.tripEmptyHeadingLead == "Go" && LTCopy.tripEmptyHeadingEm == "somewhere.")
        for s in [LTCopy.tripEmptyTitle, LTCopy.tripEmptyTap, LTCopy.tripEmptyPerDay, LTCopy.tripEmptyOpens] { #expect(!s.contains(" ") && !s.isEmpty, "\(s)") }
        let line = LTCopy.tripEmptyLine(n: "\(TripV143Rules.perDay)")
        #expect(line.contains("23") && line.contains("9:00") && !line.contains(" "))
        #expect(TripEmptyLayoutV173.lineLimit == 1)
        #expect(TripEmptyLayoutV173.tilt < 0 && TripEmptyLayoutV173.tilt >= -2, "紙 だけ 少し 傾ける")
        #expect(LTCopy.tripEmptyCreate == "Tripをつくる" && LTCopy.tripEmptyJoin == "QRかリンクで参加")   // 一覧の 2つの ボタンは 前の まま
        // 段階88:参加は 字の ボタン では なく 2枚の 絵の タイル(短い 字 ・ 読み上げは くわしく)
        #expect(LTCopy.tripEmptyJoinQR == "QRを読む" && LTCopy.tripEmptyJoinLink == "リンク・KEY")
        #expect(LTCopy.tripEmptyJoinQRA11y.contains("QR") && LTCopy.tripEmptyJoinLinkA11y.contains("KEY"))
    }

    @Test("段階88:動きは 見えて いる 間 だけ ・ 視差効果を減らす では 止める ・ 小さく ゆっくり ・ ＋の 輪は 数回 だけ")
    func motion() {
        #expect(TripEmptyMotionV174.runs(visible: true, reduceMotion: false))
        #expect(!TripEmptyMotionV174.runs(visible: false, reduceMotion: false))
        #expect(!TripEmptyMotionV174.runs(visible: true, reduceMotion: true))
        for t in stride(from: 0.0, through: 16, by: 0.25) {
            let f = TripEmptyMotionV174.float(t)
            #expect(abs(f.y) <= 3 && abs(f.rotation) <= 0.5, "浮く 量は 小さく")
            let s = TripEmptyMotionV174.scan(t)
            #expect(s >= 0 && s <= 1)
        }
        #expect(TripEmptyMotionV174.float(0).y == 0 && TripEmptyMotionV174.float(0).rotation == 0)
        #expect(TripEmptyMotionV174.floatPeriod >= 4 && TripEmptyMotionV174.swayPeriod >= 4, "ゆっくり")
        #expect(TripEmptyMotionV174.pulses > 0 && TripEmptyMotionV174.pulses <= 3, "＋の 輪は 数回で 止まる")
        #expect(TripEmptyMotionV174.stampAt < TripEmptyMotionV174.sweepAt && TripEmptyMotionV174.sweepAt < TripEmptyMotionV174.planeAt, "消印 → 光 → 飛行機 の 順")
        #expect(TripEmptyLayoutV173.joinHeight >= 44)
        // 光は 横切った あと、まっすぐ 持つと 出さない(消印と ＋を 白く しない)・ 傾けると 出る
        #expect(TripEmptyMotionV174.restSheen(tiltX: 0).opacity == 0 && TripEmptyMotionV174.restSheen(tiltX: 0.5).opacity == 1)
        #expect(TripEmptyMotionV174.sweepFrom < -1 && TripEmptyMotionV174.sweepTo > 1, "1回 横切って 外へ ぬける")
    }

    @Test("段階88:参加の タイルは 2つの 行き先(QR = 読む 画面 ・ リンク = KEY の 画面)・ ライム なし ・ 動きは 止められる")
    func joinTiles() {
        let src = Stage44Source.text("Today/V64/TripHubView.swift")
        guard !src.isEmpty else { return }
        #expect(src.contains("JoinFlowStart.passphrase") && src.contains("onJoin: onJoinKey, onJoinCode: onJoinCode"))
        #expect(src.contains("\"trip.empty.join.qr\"") && src.contains("\"trip.empty.join.link\""))
        #expect(src.contains("LTCopy.tripEmptyJoinQRA11y") && src.contains("LTCopy.tripEmptyJoinLinkA11y"))
        let tiles = src.components(separatedBy: "struct TripJoinTileV174").last?.components(separatedBy: "struct TripEmptyHeadingV173").first ?? ""
        #expect(!tiles.contains("LTColor.lime"), "参加の タイルに ライムを 使わない")
        #expect(src.contains("PausableTimeline(minimumInterval: nil, paused: !running)") && !src.contains("TimelineView("), "くり返しの 動きは 部品(画面の 外 ・ 裏 ・ 視差効果を減らす で 止まる)を 通す")
    }

    @Test("券が 主役:ライムは 半券の ＋ 1つ ・ 大きな 題と ライムの 面の ボタンは 出さない ・ 粒子は 1回 だけ 描いた 絵 ・ 動きは transform と opacity")
    func oneHero() throws {
        let src = Stage44Source.text("Today/V64/TripHubView.swift")
        guard !src.isEmpty else { return }
        let empty = src.components(separatedBy: "enum TripEmptyLayoutV173").last ?? ""
        let n = { (k: String) in empty.components(separatedBy: k).count - 1 }
        #expect(n("LTColor.lime") - n("LTColor.limeInk") - n("LTColor.limeLo") == 1, "ライムは 1つ")
        #expect(n(".ledge(") == 0, "0件に 段の ある 大きな ボタンは 置かない(券 = つくる)")
        #expect(n("DisplayTitle(") == 0 && n("MarqueeChipRow(") == 0)
        #expect(n("TripPassPaper()") == 1 && n("TripPassPerforation()") == 1 && n("ZeroPostmarkV172(") == 1)
        #expect(n(".blur(") == 0 && n("repeatForever") == 0)
        #expect(n("Typo.title(") == 2, "セリフは 見出し だけ")
        #expect(src.contains(".accessibilityIdentifier(\"trip.empty.card\")") && src.contains("LTCopy.tripEmptyCreate") && src.contains("LTCopy.tripEmptyJoin"))
    }
}
