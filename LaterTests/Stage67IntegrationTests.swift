import Foundation
import ImageIO
import SwiftData
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Later_再度

// 段階67(A 正しさ ・ B 使い心地):
//  A1 Home の 組み立てで 毎回 画像を ひらかない ・ DateFormatter を 作らない(使って いない owner の 色分けは 消した)
//  A2 / A3 Trip カメラの 写真(Trip の グループ)は ふだんの 数(撮った 印 ・ きのう ・ ひらく 数 ・ ウィジェット)に 入らない。
//          友だちの ふだんの 1枚の 出どころは Worker(FriendFeedStore)。Home に つなぐ
//  A4 チャットの 写真の チェキ ・ 返事は 写真の 比(9:16 を 切らない ・ 3:4 は 今の まま)
//  A5 iOS 18〜25 の Home:見えない タブの Trip 0件の 流れる チップを 止める
//  A6 Trip の 写真は Trip の 最後の 日 + 7日 まで のこす(ふだんの 7日は そのまま)
//  B7 Trip の アルバムの メンバーが トークの バーに かくれない(中身は バーの 上で 止まる ・ UI テストは TripCameraUITests)
//  B8 Home → タグ画面に 待つ だけの 間が ない(UI テストは TagInputUITests の 連続スクショ)
//  C10 プロフィールの 頭の 最低の 高さは 輪の 下はし + 16(204 決めうちを やめた)

enum Stage67Source {
    /// コメントを のぞいた 行(ソースが 読めない 時は nil)
    static func code(_ rel: String) -> String? { Stage59Source.code(rel) }
}

@MainActor
struct Stage67IntegrationTests {
    private let cal = Calendar.current
    private func at(_ h: Int, _ m: Int = 0, dayOffset: Int = 0) -> Date {
        let base = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: Date())) ?? Date()
        return cal.date(bySettingHour: h, minute: m, second: 0, of: base) ?? base
    }

    private func container() throws -> ModelContainer {
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    /// その グループの 写真(Trip カメラの 形:owner なし ・ 撮った 人は CloudKit の 名前 ・ 投稿ずみ)
    @discardableResult
    private func photo(in group: LaterGroup, author: String, at date: Date, context: ModelContext) -> LaterPhoto {
        let p = LaterPhoto(imageData: Data([1, 2, 3]), captureDate: date, unlockDate: date, owner: nil)
        p.authorCloudKitUserRecordName = author
        p.authorNameCache = author
        p.groupID = group.id
        p.isPosted = true
        context.insert(p)
        group.photos.append(p)
        return p
    }

    // MARK: A1

    @Test("A1 Home の 組み立ては 描くたびに 画像を ひらかない ・ DateFormatter を 作らない ・ 使って いない owner の 色分けは のこさない")
    func homeHostDoesNoPerRenderWork() {
        guard let host = Stage67Source.code("Today/V64/HomeV64Host.swift") else { return }
        #expect(!host.contains("func makeInput(now:"), "使って いない 組み立て(owner で Trip の 色を 決めて いた)")
        #expect(!host.contains("p.owner?.id"))
        #expect(!host.contains("UIImage(data:"), "画像は V64Images(縮めて キャッシュ)で ひらく")
        #expect(host.components(separatedBy: "DateFormatter()").count - 1 == 2, "DateFormatter は static の 2つ だけ")
        #expect(host.contains("private static let hhmm: DateFormatter") && host.contains("private static let monthDay: DateFormatter"))
        #expect(host.contains("V64Images.image(key: \"invite.me\", data: me?.profileImageData, maxPixel: 1080)"))
    }

    // MARK: A2 ・ A3

    @Test("A2 Trip の グループは ふだんの 数え方から 外す(ME = 個人の 場所 は 入る)")
    func dailyScope() throws {
        let box = try container()
        let ctx = box.mainContext
        let me = UserProfile(name: "シム", username: "sim_user")
        ctx.insert(me)
        let personal = LaterGroup(name: "ME", host: me)
        personal.isPersonalSpace = true
        let trip = LaterGroup(name: "大阪", host: me)
        ctx.insert(personal); ctx.insert(trip)
        #expect(DailyPhotoScopeS67.isTripGroup(trip))
        #expect(!DailyPhotoScopeS67.isTripGroup(personal))
        #expect(DailyPhotoScopeS67.dailyGroups([trip, personal]).map(\.id) == [personal.id])
        #expect(DailyPhotoScopeS67.dailyGroups([trip]).isEmpty)
    }

    @Test("A2 友だちの Trip カメラの 写真は 撮った 印 ・ きのうの 投稿 ・ 撮った 数に ならない(Trip の メンバーは 一覧に のこる)")
    func tripPhotosAreNotFriendsDailyShots() throws {
        let box = try container()
        let ctx = box.mainContext
        let me = UserProfile(name: "わたし", username: "me")
        me.cloudKitUserRecordName = "ck-me"
        let friend = UserProfile(name: "あお", username: "ao")
        friend.cloudKitUserRecordName = "ck-ao"
        let trip = LaterGroup(name: "大阪", host: me)
        ctx.insert(me); ctx.insert(friend); ctx.insert(trip)
        _ = trip.addMember(me)
        _ = trip.addMember(friend)
        let now = at(14)
        photo(in: trip, author: "ck-ao", at: at(13), context: ctx)                    // きょう(いまの 窓)
        photo(in: trip, author: "ck-ao", at: at(15, dayOffset: -1), context: ctx)     // きのう

        let data = HomeLayerBuilder.make(state: .opened(shotAt: now), now: now, shotsToday: 1, me: me, myRecordName: "ck-me",
                                         groups: [trip], exposureDays: [], blocked: [], picks: [])
        #expect(data.friends.map(\.name) == ["あお"], "Trip の メンバーは 人の 一覧に のこる")
        #expect(data.friends.first?.hasShot == false, "Trip カメラの 1枚で「撮った」に ならない")
        #expect(data.friends.first?.mosaicTiny == nil)
        #expect(data.yesterday.isEmpty, "Trip の 写真が 友だちの きのうに 出ない")
        #expect(HomeV17Rules.shotCounts(groups: DailyPhotoScopeS67.dailyGroups([trip]), now: now).isEmpty, "ウィジェットの 撮った 数に 入らない")

        // くらべ:同じ 写真が ME(個人の 場所)なら これまで どおり 数える
        trip.isPersonalSpace = true
        let control = HomeLayerBuilder.make(state: .opened(shotAt: now), now: now, shotsToday: 1, me: me, myRecordName: "ck-me",
                                            groups: [trip], exposureDays: [], blocked: [], picks: [])
        #expect(control.friends.first?.hasShot == true)
        #expect(control.yesterday.count == 1)
    }

    @Test("A3 きのうの 枚数(Home の 合図 ・ ウィジェット)に Trip カメラの 写真を 数えない")
    func yesterdayCountSkipsTrips() throws {
        let box = try container()
        let ctx = box.mainContext
        let me = UserProfile(name: "わたし", username: "me")
        ctx.insert(me)
        let personal = LaterGroup(name: "ME", host: me)
        personal.isPersonalSpace = true
        let trip = LaterGroup(name: "大阪", host: me)
        ctx.insert(personal); ctx.insert(trip)
        let now = at(14)
        photo(in: trip, author: "ck-me", at: at(15, dayOffset: -1), context: ctx)
        photo(in: trip, author: "ck-ao", at: at(16, dayOffset: -1), context: ctx)
        #expect(HomeState.yesterdayPhotoCount(in: [trip], now: now) == 0)
        photo(in: personal, author: "ck-me", at: at(17, dayOffset: -1), context: ctx)
        #expect(HomeState.yesterdayPhotoCount(in: [trip, personal], now: now) == 1)
    }

    @Test("A2 ・ A3 つなぐ 所:Home は Worker の 友だちの 1枚を 合わせる ・ きのうの 画面 ・ ウィジェットは Trip を 外す")
    func wiring() {
        guard let host = Stage67Source.code("Today/V64/HomeV64Host.swift"),
              let today = Stage67Source.code("Today/TodayView.swift"),
              let widget = Stage67Source.code("App/Services/WidgetSnapshotWriter.swift"),
              let layer = Stage67Source.code("Today/HomeLayerModel.swift"),
              let state = Stage67Source.code("Today/HomeState.swift") else { return }
        #expect(host.contains("@ObservedObject private var feed = FriendFeedStore.shared"))
        #expect(host.contains("y = feed.merged(into: y)"))
        // DEBUG の 見本どり(0人 Home の 形)は 合わせた あとに 上書き
        if let merge = host.range(of: "y = feed.merged(into: y)"), let zero = host.range(of: "debugZeroState") { #expect(merge.lowerBound < zero.lowerBound) }
        #expect(today.contains("default: target = DailyPhotoScopeS67.dailyGroups(userGroups)"), "「みんな」「自分」の きのうに Trip を 入れない")
        #expect(today.contains("case .group(let id): target = userGroups.filter { $0.id == id }"), "その Trip を えらんだ 時は これまで どおり")
        #expect(widget.contains("let dailyGroups = DailyPhotoScopeS67.dailyGroups(input.groups)"))
        #expect(widget.contains("HomeV17Rules.shotCounts(groups: dailyGroups"))
        #expect(layer.contains("for group in dailyGroups {"))
        #expect(state.contains("for group in DailyPhotoScopeS67.dailyGroups(groups) {"))
    }

    // MARK: A4

    private func jpeg(width: Int, height: Int, orientation: Int? = nil) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { c in
            UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let cg = try #require(img.cgImage)
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil))
        var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.8]
        if let orientation { props[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    @Test("A4 写真の 窓:3:4 ・ 4:5 ・ 横 ・ わからない は 今の まま(4:5)・ 9:16 は 9:16 ・ もっと 細くても 9:16 で 止める")
    func chatPhotoFrame() {
        let s = ChatPhotoAspectS67.standard
        let fourFive: CGFloat = 4.0 / 5.0, threeFour: CGFloat = 3.0 / 4.0
        #expect(abs(s - fourFive) < 0.0001)
        #expect(ChatPhotoAspectS67.frame(for: nil) == s)
        #expect(ChatPhotoAspectS67.frame(for: 3.0 / 4.0) == s, "3:4 は 今の まま")
        #expect(ChatPhotoAspectS67.frame(for: 4.0 / 5.0) == s)
        #expect(ChatPhotoAspectS67.frame(for: 4.0 / 3.0) == s)
        #expect(ChatPhotoAspectS67.frame(for: 1) == s)
        #expect(abs(ChatPhotoAspectS67.frame(for: 9.0 / 16.0) - 9.0 / 16.0) < 0.0001, "Trip カメラの 9:16 を 切らない")
        #expect(ChatPhotoAspectS67.frame(for: 1.0 / 3.0) == ChatPhotoAspectS67.tallest)
        #expect(ChatPhotoAspectS67.frame(for: .nan) == s && ChatPhotoAspectS67.frame(for: 0) == s)
        // 大きく 見る 画面は ふつう 3:4(今の まま)・ 9:16 は 写真の 比
        #expect(abs(ChatPhotoAspectS67.frame(for: threeFour, normal: threeFour) - threeFour) < 0.0001)
        #expect(abs(ChatPhotoAspectS67.frame(for: 9.0 / 16.0, normal: 3.0 / 4.0) - 9.0 / 16.0) < 0.0001)
        // 返事の 吹き出し:幅 120 → 4:5 は 今の 150 ・ 9:16 は 213
        #expect((120 / ChatPhotoAspectS67.frame(for: 3.0 / 4.0)).rounded() == 150)
        #expect((120 / ChatPhotoAspectS67.frame(for: 9.0 / 16.0)).rounded() == 213)
    }

    @Test("A4 写真の 比は 画像の 頭から 読む(向きの 情報も 見る)")
    func chatPhotoAspectFromHeader() throws {
        let tall = try #require(ChatPhotoAspectS67.aspect(of: try jpeg(width: 90, height: 160)))
        #expect(abs(tall - 9.0 / 16.0) < 0.001)
        let classic = try #require(ChatPhotoAspectS67.aspect(of: try jpeg(width: 120, height: 160)))
        #expect(abs(classic - 3.0 / 4.0) < 0.001)
        // 横に 保存して「90° 回す」印(6)= 見た目は 縦の 9:16
        let turned = try #require(ChatPhotoAspectS67.aspect(of: try jpeg(width: 160, height: 90, orientation: 6)))
        #expect(abs(turned - 9.0 / 16.0) < 0.001)
        #expect(ChatPhotoAspectS67.aspect(of: Data()) == nil)
        #expect(ChatPhotoAspectS67.aspect(of: Data([1, 2, 3])) == nil)
    }

    @Test("A4 Trip の チャット ・ 個人の 部屋の 写真は 写真の 比で 出す(決めうちの 120×150 を のこさない)")
    func chatUsesPhotoAspect() {
        guard let trip = Stage67Source.code("Today/V64/TripChatV129.swift"),
              let room = Stage67Source.code("Today/GroupChatRoom.swift"),
              let kit = Stage67Source.code("DesignSystem/ChatKit.swift"),
              let pop = Stage67Source.code("Pop/PopParts.swift") else { return }
        for (name, src) in [("TripChatV129", trip), ("GroupChatRoom", room)] {
            #expect(!src.contains("frame(width: 120, height: 150)"), "\(name) に 決めうちの 4:5")
            #expect(src.contains("ChatPhotoAspectReaderS67(id: p.id"), "\(name)")
        }
        #expect(trip.contains("ChatKit.timeText(p.captureDate), aspect: aspect)") && !trip.contains("tape: tint"))      // S116E:斜めの テープは 付けない
        #expect(room.contains("normal: 3.0 / 4.0"), "大きく 見る 画面の ふつうは 3:4 の まま")
        #expect(kit.contains("ChekiFrame(caption: caption, captionSize: 14, tilt: 0, photoAspect: aspect)"))
        #expect(pop.contains("photo().aspectRatio(photoAspect, contentMode: .fill)"))
    }

    // MARK: A5

    @Test("A5(S116B)Trip 0件の 写真の 帯は 見えて いる 時に 1回 だけ ふわっと ・ iOS 18〜25 の 見えない タブには 見えない と わたす ・ 傾けない")
    func hiddenTabStopsChips() {
        guard let home = Stage67Source.code("Today/V134/HomeV134View.swift"),
              let hub = Stage67Source.code("Today/V64/TripHubView.swift") else { return }
        #expect(hub.contains("visible: visible,"), "0件の 画面に 見えて いるかを わたす")
        // S116B:紙の 券 ・ ジャイロの 傾き ・ 入る 流れ(v173 / 段階88)は 消した。のこる 動きは 写真の 帯の 1回 だけ
        #expect(hub.contains("if reduceMotion || !visible { backdrop = img } else { withAnimation(TripBackdropRulesS111.settle) { backdrop = img } }"),
                "見えない 間 ・ 視差効果を減らす では 動かさずに 置く ・ 見えて いる 時に 1回 だけ")
        #expect(!hub.contains("GlassTilt()") && !hub.contains("tilt.start()") && !hub.contains(".rotationEffect("),
                "傾けない(0件の カード も 鍵の チェキ も 0° ・ かたむけるのは 写真 ・ 紙 だけ の 例外も 使わない)")
        #expect(!hub.contains("repeatForever"), "くり返しの 動きは ない")
        // 2つの 根(iOS 26 の TabView ・ 18〜25 の 重ね)の どちらも Trip の タブを えらんで いる 時 だけ true
        // 段階78:引っぱって 読みなおすも 同じ 2か所(S110 で 後ろに friendPosts: が 足された ので 閉じかっこ までは 見ない)
        #expect(home.components(separatedBy: "TripHubView(").count - 1 == 2, "Trip の 一覧は 2つの 根に 1つずつ")
        #expect(home.components(separatedBy: "visible: tab == 1, onRefresh: refreshTrips").count - 1 == 2)
        #expect(home.contains(".environment(\\.ltOnScreen, layerOnScreen && tab == 0)"))
        #expect(home.contains(".environment(\\.ltOnScreen, layerOnScreen && tab == 1)"))
        #expect(home.contains("@Environment(\\.ltOnScreen) private var layerOnScreen"))
    }

    // MARK: A6

    @Test("A6 Trip の 最後の 日:日にちが ある 時は おわりの 日 ・ ない 時は 作った 日 + 7日(一覧の「いま」と 同じ)")
    func tripLastDay() {
        let start = at(10, dayOffset: -3), end = at(18, dayOffset: 2)
        #expect(TripPhotoRetentionS67.lastDay(start: start, end: end, created: at(9, dayOffset: -10)) == cal.startOfDay(for: end))
        let made = at(15, dayOffset: -2)
        let undated = TripPhotoRetentionS67.lastDay(start: nil, end: nil, created: made)
        #expect(undated == cal.date(byAdding: .day, value: TripHubRules.undatedLiveDays, to: cal.startOfDay(for: made)))
        #expect(TripPhotoRetentionS67.lastDay(start: start, end: nil, created: made) == undated, "おわりの 日が ない = 日にちの ない Trip と 同じ")
        // その 日の 次の 日は もう「おわった」(TripHubRules と ずれない)
        let after = cal.date(byAdding: .day, value: 1, to: undated)!
        #expect(TripHubRules.phase(start: nil, end: nil, created: made, now: undated.addingTimeInterval(3600), cal: cal).phase == .live)
        #expect(TripHubRules.phase(start: nil, end: nil, created: made, now: after.addingTimeInterval(3600), cal: cal).phase == .ended)
    }

    @Test("A6 Trip の 写真は Trip の 最後の 日 + 7日の 9:00 まで のこる ・ ふだんの 写真は 撮ってから 7日 の まま")
    func retentionRule() {
        let shot = at(13, dayOffset: -9)                     // 9日前に 撮った
        let normal = DailyExposureRules.expiryDate(capturedAt: shot)
        #expect(TripPhotoRetentionS67.expiryDate(capturedAt: shot, tripLastDay: nil) == normal, "ME の 写真は 変わらない")
        #expect(TripPhotoRetentionS67.isExpired(capturedAt: shot, tripLastDay: nil, now: at(12)))
        // 10日の Trip(9日前 〜 きのう)の 1日目の 写真:きのう + 7日 の 9:00 まで のこる
        let last = cal.startOfDay(for: at(12, dayOffset: -1))
        let tripExpiry = TripPhotoRetentionS67.expiryDate(capturedAt: shot, tripLastDay: last)
        #expect(tripExpiry == DailyExposureRules.expiryDate(capturedAt: last))
        #expect(tripExpiry > normal)
        #expect(!TripPhotoRetentionS67.isExpired(capturedAt: shot, tripLastDay: last, now: at(12)))
        #expect(!TripPhotoRetentionS67.isExpired(capturedAt: shot, tripLastDay: last, now: tripExpiry.addingTimeInterval(-1)))
        #expect(TripPhotoRetentionS67.isExpired(capturedAt: shot, tripLastDay: last, now: tripExpiry))
        // おわった あとに 撮った(日にちが 前の 方に ずれた)写真は ふつうの 期限の 方が おそい
        let late = at(13)
        #expect(TripPhotoRetentionS67.expiryDate(capturedAt: late, tripLastDay: last) == DailyExposureRules.expiryDate(capturedAt: late))
    }

    @Test("A6 片づけ:ME の 古い 写真は 消え、期間中 ・ おわって 7日 たたない Trip の 写真は のこる ・ おわって 7日 すぎた Trip の 写真は 消える")
    func pruneKeepsTripPhotos() throws {
        let box = try container()
        let ctx = box.mainContext
        let personal = LaterGroup(name: "ME", host: nil)
        personal.isPersonalSpace = true
        let recent = LaterGroup(name: "大阪", host: nil)          // 10日前 〜 2日前
        recent.tripStart = at(10, dayOffset: -10); recent.tripEnd = at(10, dayOffset: -2)
        let old = LaterGroup(name: "京都", host: nil)             // 20日前 〜 12日前
        old.tripStart = at(10, dayOffset: -20); old.tripEnd = at(10, dayOffset: -12)
        let undated = LaterGroup(name: "沖縄", host: nil)         // 日にち なし ・ 9日前に 作った(最後の 日 = 2日前)
        undated.creationDate = at(10, dayOffset: -9)
        for g in [personal, recent, old, undated] { ctx.insert(g) }
        let me = photo(in: personal, author: "ck-test-s67", at: at(13, dayOffset: -9), context: ctx)
        let keep = photo(in: recent, author: "ck-test-s67", at: at(13, dayOffset: -9), context: ctx)
        let keepUndated = photo(in: undated, author: "ck-test-s67", at: at(13, dayOffset: -9), context: ctx)
        let gone = photo(in: old, author: "ck-test-s67", at: at(13, dayOffset: -19), context: ctx)
        // グループの 一覧に 入って いない(受けとった 直後など)写真も groupID で Trip と わかる
        let byID = LaterPhoto(imageData: Data([4]), captureDate: at(13, dayOffset: -9), unlockDate: at(13, dayOffset: -9), owner: nil)
        byID.groupID = recent.id
        byID.authorCloudKitUserRecordName = "ck-test-s67"
        ctx.insert(byID)
        try ctx.save()

        let lastDays = TripPhotoRetentionS67.tripLastDays(photos: [me, keep, keepUndated, gone, byID], groups: [personal, recent, old, undated])
        #expect(lastDays[me.id] == nil, "ME の 写真は Trip の きまりに しない")
        #expect(lastDays[keep.id] == cal.startOfDay(for: at(10, dayOffset: -2)))
        #expect(lastDays[byID.id] == cal.startOfDay(for: at(10, dayOffset: -2)))
        #expect(lastDays[keepUndated.id] == cal.startOfDay(for: at(10, dayOffset: -2)))

        let removed = PhotoExpiryMaintenance.pruneExpired(context: ctx, cloudKitManager: nil, now: at(12))
        let left = Set(try ctx.fetch(FetchDescriptor<LaterPhoto>()).map(\.id))
        #expect(removed == 1)
        #expect(left.contains(me.id), "S104:ME の 写真は 期限で 消さない(ずっと のこる)")
        #expect(!left.contains(gone.id), "おわって 7日 すぎた Trip の 写真は 消える")
        #expect(left.contains(keep.id) && left.contains(byID.id) && left.contains(keepUndated.id), "おわって 7日 たたない Trip の 写真は のこる")
    }

    // MARK: B7

    @Test("B7 アルバムの 中身は トークの バーの 上で 止まる(バーは safeAreaInset)・ 切りかえは ページの 外(ページは 高さ − 切りかえ)")
    func albumContentStopsAboveBars() {
        guard let room = Stage67Source.code("Today/V134/TripRoomV143.swift"),
              let camera = Stage67Source.code("Today/V134/TripCameraS63.swift") else { return }
        // 部屋の 縦の スクロールは 下の バー(トーク)の ぶん 中身を 上げる(重ねて 置かない)
        #expect(room.contains(".safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }"))
        #expect(!room.contains(".overlay(alignment: .bottom) { bottomBar }"))
        // メンバーの 列は スクロールの 中身の いちばん 下(UI テストが 見る 名前)
        #expect(room.contains("accessibilityIdentifier(\"trip.room.members\")"))
        // アルバムの ページは 切りかえの 列の ぶん 低い ・ 切りかえは ページの 下に 並べる(空白は 1つに まとめて 見る)
        let flat = camera.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        #expect(flat.contains("let pageH = max(0, g.size.height - TripCameraRulesS63.bottomRowHeight)"))
        #expect(flat.contains("albumPage .frame(width: g.size.width, height: pageH)"))
        #expect(flat.contains(".frame(height: pageH) bottomRow(badge: badge)"))
        #expect(TripCameraRulesS63.bottomRowHeight > 0)
    }

    // MARK: B8

    @Test("B8 Home → タグ画面:押した 瞬間に 切りかえる(0.7秒の 待ち なし)・ 動きは 0.3秒 前後で おわる")
    func shootOpensWithoutWaiting() {
        #expect(HomeOpenMotionS67.homeFade <= 0.3 && HomeOpenMotionS67.screenIn <= 0.3)
        #expect(HomeOpenMotionS67.settle <= 0.35, "2回目の タップを 受けない 間が 長い")
        #expect(HomeOpenMotionS67.settle >= max(HomeOpenMotionS67.homeFade, HomeOpenMotionS67.screenIn))
        guard let today = Stage67Source.code("Today/TodayView.swift"),
              let start = today.range(of: "private func expandMoon(to target: Screen)"),
              let end = today.range(of: "private func openYesterday(", range: start.upperBound..<today.endIndex) else {
            Issue.record("expandMoon が 読めない"); return
        }
        let body = String(today[start.lowerBound..<end.lowerBound])
        #expect(!body.contains("asyncAfter(deadline: .now() + 0.7)"), "見えない 月を 待って から 切りかえて いる")
        #expect(body.contains("withAnimation(.easeOut(duration: m.screenIn)) { screen = target }"), "押した 時に 次の 画面へ")
        #expect(!today.contains("shootEntranceDelay"), "読まれない 状態は のこさない")
        #expect(body.contains("BackTiming.begin(.homeToTags)") && body.contains("②次の画面の最初のコマ"), "押してから の 計測(UI テストが 読む)")
        // 撮影画面は 寄って 出る(transition)・ 書く欄は 画面に 入った 時に フォーカス(待たない)
        #expect(today.contains(".transition(.opacity.combined(with: .scale(scale: 1.06)))"))
        if let field = Stage67Source.code("Camera/Views/IMESafeTagField.swift") {
            #expect(!field.contains("asyncAfter"), "キーボードを 待たせない")
        }
    }

    // MARK: C10

    @Test("C10 プロフィールの 頭:文字ブロックの 最低の 高さ = 輪の 下はし + 16(204 決めうちを やめた)")
    func coverBlockHugsRing() {
        for d: CGFloat in [128, 140, 150, 160] {
            #expect(abs(CoverRulesV161.ringBottom(ringDiameter: d) - CoverRulesV161.ringTop(ringDiameter: d) - d) < 0.001, "輪の 上はし と 下はしの 差が 輪の 大きさ に ならない(\(d))")
            let headBottom = CoverRulesV161.coverHeight - CoverRulesV161.blockOverlap + CoverRulesV161.blockMinHeight(ringDiameter: d)
            #expect(abs(headBottom - CoverRulesV161.ringBottom(ringDiameter: d) - CoverRulesV161.blockRingGap) < 0.001, "頭の 下はしが 輪の 下 + すきま で ない(\(d))")
            #expect(CoverRulesV161.blockMinHeight(ringDiameter: d) < CoverRulesV161.blockOverlap, "前の 204 より 小さく(中身の 少ない 時の 空きを へらす)")
        }
        #expect(CoverRulesV161.blockMinHeight(ringDiameter: 160) == 122)
        guard let head = Stage67Source.code("Today/V161/ProfileCoverV161.swift") else { return }
        #expect(head.contains("minHeight: CoverRulesV161.blockMinHeight(ringDiameter: ring)"))
        #expect(!head.contains("minHeight: CoverRulesV161.blockOverlap"))
    }
}
