import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// 段階65:アプリ 全体の 重さ。
/// ① 見えない 画面(うしろに のこした Profile ・ ME ・ 見えない 地球)の くり返しの 動きを 止める
/// ② 組み立てる たびの 重い 計算(写真 1枚ごとの 環境変数 読みこみ ・ アイコンの JPEG ・ 日の マスごとの 全件 走査)を へらす
/// ③ スクロールの 1コマごとに Home 全体を 組みなおさない ・ ④ 3秒ごとの 同期は Home が 前の 時 だけ
@MainActor
struct Stage65PerformanceTests {
    private static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private static var available: Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent("Later 再度.xcodeproj").path) }
    private static func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }

    // MARK: ① 見えない 画面の くり返しの 動き

    @Test("画面に 出て いるか の 合図(ltOnScreen):初めは true ・ false を わたせる")
    func onScreenEnvironment() {
        var env = EnvironmentValues()
        #expect(env.ltOnScreen)
        env.ltOnScreen = false
        #expect(!env.ltOnScreen)
    }

    @Test("Home ・ Profile ・ ME:前に ある 画面と 消える 動きの とちゅうの 画面 だけ 回す")
    func mainScreenVisibility() {
        #expect(MainScreenVisibilityRules.onScreen(true, settled: false))      // 出て くる とちゅう
        #expect(MainScreenVisibilityRules.onScreen(false, settled: true))      // 消える とちゅう(動きが おわるまで 回す)
        #expect(MainScreenVisibilityRules.onScreen(true, settled: true))
        #expect(!MainScreenVisibilityRules.onScreen(false, settled: false))    // うしろに のこった 画面は 止める
        #expect(MainScreenVisibilityRules.profileBuildDelay >= 2.0)            // Profile を 作るのは 起動の 動き(約 2秒)の あと
    }

    @Test("まだ 作って いない Profile ・ ME は 作った 画面が 出て から 開く(すべる ・ 円の 動きを いつもと 同じに)")
    func deferredScreensOpenAfterAppear() {
        guard Self.available else { return }
        let nav = Self.source("App/Views/MainNavigationView.swift")
        #expect(nav.contains(".onAppear { openIfWaiting(.profile) }"))
        #expect(nav.contains(".onAppear { openIfWaiting(.me) }"))
        #expect(nav.contains("openWhenBuilt = .profile") && nav.contains("openWhenBuilt = .me"))
        // 先に 作る のは 起動の 動きの あと ・ スクロールの 最中は 待つ
        #expect(nav.contains("MainScreenVisibilityRules.profileBuildDelay") && nav.contains("await MainScreenVisibilityRules.waitUntilNotTracking()"))
    }

    @Test("止める 部品 4つ(PausableTimeline ・ loopWhileVisible ・ repeatingAnimation 2つ)が 合図を 見る")
    func pausingComponentsReadOnScreen() {
        guard Self.available else { return }
        let pause = Self.source("DesignSystem/PausesWhenHidden.swift")
        #expect(pause.components(separatedBy: "visible: visible && onScreen").count - 1 == 4)
        #expect(pause.components(separatedBy: "@Environment(\\.ltOnScreen) private var onScreen").count - 1 == 4)
    }

    @Test("見えない 地球 ・ うしろの 画面 ・ ME の 時計:止まる 形に つないで ある")
    func hiddenScreensWired() {
        guard Self.available else { return }
        // 地球は いつも opacity 0(撮影画面へ ひろがる 起点 だけ)。呼吸の くり返しを 回さない
        #expect(Self.source("Today/TodayView.swift").contains(".environment(\\.ltOnScreen, false)"))
        let nav = Self.source("App/Views/MainNavigationView.swift")
        for s in [".home", ".profile", ".me"] {
            #expect(nav.contains(".environment(\\.ltOnScreen, isOnScreen(\(s)))"), "\(s) に 合図が ない")
        }
        // どこからも 書かれない 好みの 値を 見る ために Profile 全体の 好みを 毎回 集めて いた
        #expect(!nav.contains("ProfileViewerOpenKey.self") && !nav.contains("struct ProfileViewerOpenKey"))
        // ME の Ken Burns は 止まらない 時計(20コマ/秒)だった
        #expect(!Self.source("Today/V64/MEV86View.swift").contains("TimelineView(.periodic"))
    }

    // MARK: ② 組み立ての たびの 重い 計算

    @Test("SocialBackend:環境変数 と Info.plist は 1回 だけ 読む(写真 1枚ごとの OwnReveal から 呼ばれる)・ 答えは 今まで どおり")
    func socialBackendReadsOnce() {
        // 単体テストの 中と わかる(スイッチを 入れた 時だけ api の 決まりは そのまま ・ ほかの テストが スイッチを 使う ので ここでは 切りかえない)
        #expect(SocialBackend.underUnitTest)
        guard Self.available else { return }
        let api = Self.source("CloudKit/LattagAPI.swift")
        #expect(api.components(separatedBy: "ProcessInfo.processInfo.environment").count - 1 == 1, "環境変数を 呼ぶ たびに 読んで いる")
        #expect(api.contains("static let underUnitTest") && api.contains("private static let bundledBaseURL"))
    }

    @Test("自分の アイコン:同じ データは 1回 だけ ひらく ・ かわったら ひらきなおす ・ 無い 時は nil")
    func avatarDecodedOnce() throws {
        func png(_ color: UIColor) throws -> Data {
            let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
            let img = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8), format: fmt).image { c in color.setFill(); c.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }
            return try #require(img.pngData())
        }
        let a = try png(.red), b = try png(.blue)
        let n0 = AvatarImageCacheS65.decodeCount
        let first = AvatarImageCacheS65.image(a)
        let again = AvatarImageCacheS65.image(a)
        #expect(first != nil)
        #expect(first === again)
        #expect(AvatarImageCacheS65.decodeCount == n0 + 1)
        let other = AvatarImageCacheS65.image(b)
        #expect(other != nil && other !== first)
        #expect(AvatarImageCacheS65.decodeCount == n0 + 2)
        #expect(AvatarImageCacheS65.image(nil) == nil)
        #expect(AvatarImageCacheS65.image(Data()) == nil)
    }

    @Test("Profile の 日の 表:同じ 日(startOfDay)の 写真が まとまる ・ isDate(inSameDayAs:) と 同じ 答え")
    func profileDayIndexMatchesSameDay() throws {
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container)
        let cal = Calendar.current
        let base = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 12)))
        let times = [-50, -26, -25, -12, -2, 0, 3, 11, 30].map { base.addingTimeInterval(Double($0) * 3600) }
        let photos = times.map { t -> LaterPhoto in
            let p = LaterPhoto(imageData: Data([1]), captureDate: t, unlockDate: t)
            context.insert(p)
            return p
        }
        let index = ProfileDayIndexS65(photos: photos, calendar: cal)
        for day in times {
            let expected = photos.filter { cal.isDate($0.captureDate, inSameDayAs: day) }.map(\.id)
            #expect(index.photos(on: cal.startOfDay(for: day)).map(\.id) == expected)
        }
        #expect(index.photos(on: cal.startOfDay(for: base.addingTimeInterval(-10 * 86_400))).isEmpty)
    }

    // MARK: ③ スクロール ・ ④ 同期

    @Test("Home の 下の バー:80pt を こえた 時 だけ 小さく(1コマごとに 位置を 書かない)")
    func compactThreshold() {
        #expect(!HomeScrollCompactRulesS65.compact(scrollY: 0))
        #expect(!HomeScrollCompactRulesS65.compact(scrollY: 80))
        #expect(HomeScrollCompactRulesS65.compact(scrollY: 80.5))
        #expect(!HomeScrollCompactRulesS65.compact(scrollY: -40))
        guard Self.available else { return }
        let home = Self.source("Today/V134/HomeV134View.swift")
        #expect(!home.contains("scrollY = v"))
        #expect(home.contains("if c != compact { compact = c }"))
    }

    @Test("3秒ごとの 同期:Home が 前 ・ アプリが 前 ・ 撮影画面で ない 時 だけ")
    func groupPollRules() {
        #expect(GroupSyncPollRulesS65.polls(homeTab: true, appActive: true, shooting: false))
        #expect(!GroupSyncPollRulesS65.polls(homeTab: false, appActive: true, shooting: false))     // Profile ・ ME の 間
        #expect(!GroupSyncPollRulesS65.polls(homeTab: true, appActive: false, shooting: false))     // 裏 ・ コントロールセンター
        #expect(!GroupSyncPollRulesS65.polls(homeTab: true, appActive: true, shooting: true))       // 撮影画面
        guard Self.available else { return }
        // task の 中で 環境の 値(はじめの 値の まま)を 読まない
        #expect(!Self.source("Today/TodayView.swift").contains("if selectedMainTabIndex == Self.homeTabIndex {"))
    }
}
