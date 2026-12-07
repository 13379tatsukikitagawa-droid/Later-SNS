import Testing
import Foundation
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
        #expect(Stage44Source.text("Today/V64/ProfileV82View.swift").contains("TripLeaveStore.shared.visible(me.groups"))
    }
}
