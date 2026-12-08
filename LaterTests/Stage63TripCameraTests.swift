import Foundation
import SwiftData
import SwiftUI
import UIKit
import Testing
@testable import Later_再度

/// 段階63:Trip を ひらくと すぐ 撮れる(setlog の 形の Trip カメラ)・ 1枚は その Trip だけ ・ ふだんの 撮影は ME だけ ・
/// みんなで 1日 23枚 ・ 9:16 で 焼く ・「どこへ行く?」の チップは 流れる
@MainActor
struct Stage63TripCameraTests {
    private let cal = Calendar.current
    private func at(_ h: Int, _ m: Int = 0, dayOffset: Int = 0) -> Date {
        let base = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: Date())) ?? Date()
        return cal.date(bySettingHour: h, minute: m, second: 0, of: base) ?? base
    }

    // MARK: ひらく 先

    @Test("期間中の Trip = カメラ ・ これから / おわった = 部屋 ・ ME = いつもの チャット(nil)")
    func openTarget() {
        let now = at(12)
        let y = at(0, dayOffset: -1), t = at(0, dayOffset: 1)
        #expect(TripCameraRulesS63.openTarget(isPersonal: false, start: y, end: t, created: y, now: now, cal: cal) == .camera)
        #expect(TripCameraRulesS63.openTarget(isPersonal: false, start: now, end: now, created: y, now: now, cal: cal) == .camera, "1日だけの Trip の その日")
        #expect(TripCameraRulesS63.openTarget(isPersonal: false, start: t, end: at(0, dayOffset: 3), created: y, now: now, cal: cal) == .room, "これから")
        #expect(TripCameraRulesS63.openTarget(isPersonal: false, start: at(0, dayOffset: -5), end: y, created: at(0, dayOffset: -6), now: now, cal: cal) == .room, "おわった")
        #expect(TripCameraRulesS63.openTarget(isPersonal: false, start: nil, end: nil, created: at(9, dayOffset: -2), now: now, cal: cal) == .camera, "日にちの ない Trip は 作って 7日")
        #expect(TripCameraRulesS63.openTarget(isPersonal: false, start: nil, end: nil, created: at(9, dayOffset: -10), now: now, cal: cal) == .room)
        #expect(TripCameraRulesS63.openTarget(isPersonal: true, start: y, end: t, created: y, now: now, cal: cal) == nil)
    }

    // MARK: 保存先

    private func container() throws -> ModelContainer {
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private func jpeg(_ w: CGFloat, _ h: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).jpegData(withCompressionQuality: 0.8) { c in
            UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            UIColor.blue.setFill(); c.fill(CGRect(x: w * 0.25, y: h * 0.25, width: w * 0.5, height: h * 0.5))
        }
    }

    @Test("Trip カメラの 1枚は その Trip だけ:ME ・ ほかの Trip ・ 自分の 写真(owner)・ 日の 記録に 入らない ・ 撮った 時に 送る 印")
    func tripShotGoesToThatTripOnly() throws {
        let box = try container()
        let ctx = box.mainContext
        let me = UserProfile(name: "シム", username: "sim_user")
        ctx.insert(me)
        let personal = LaterGroup.ensurePersonalSpace(for: me, context: ctx)
        let a = LaterGroup(name: "大阪", host: me)
        let b = LaterGroup(name: "京都", host: me)
        for g in [a, b] { ctx.insert(g); _ = g.addMember(me) }
        try ctx.save()

        let shot = TripEncodedShotS63(imageData: jpeg(90, 160), filmVersion: nil, mosaicTiny: nil)
        let when = at(13)
        let photo = try TripShotStoreS63.insert(shot, captureDate: when, group: a, author: me, context: ctx, upload: false)

        #expect(a.photos.map(\.id) == [photo.id])
        #expect(b.photos.isEmpty)
        #expect(personal.photos.isEmpty)
        #expect(me.photos.isEmpty, "owner を つけない(ME ・ プロフィール ・ フィルムの 数に 入らない)")
        #expect(photo.owner == nil)
        #expect(photo.groupID == a.id)
        #expect(photo.isPosted, "撮った 時に 画像も 送る(見えるのは 次の 9:00 から)")
        #expect(photo.captureDate == when)
        #expect(photo.authorNameCache == "シム")
        #expect(TripShotLedgerS63.contains(photo.id), "端末の 記録で「あなた」と わかる")
        #expect(try ctx.fetchCount(FetchDescriptor<ExposureDay>()) == 0, "日の 記録(預けた 日々)に 入らない")
        #expect(try ctx.fetchCount(FetchDescriptor<LaterPhoto>()) == 1, "グループごとの 写しを 作らない")
    }

    @Test("ふだんの カメラの 保存先は ME だけ(Trip に 入れない)・ ME が 無ければ 作る")
    func normalSavesExcludeTrips() throws {
        let box = try container()
        let ctx = box.mainContext
        let me = UserProfile(name: "シム", username: "sim_user")
        ctx.insert(me)
        let a = LaterGroup(name: "大阪", host: me)
        ctx.insert(a); _ = a.addMember(me)
        try ctx.save()
        // ME が まだ ない:作って ME だけ
        let first = DailyExposureStore.normalDestinations(from: [a], user: me, context: ctx)
        #expect(first.count == 1 && first.allSatisfy(\.isPersonalSpace))
        let personal = try #require(first.first)
        // ME + Trip 2つ → ME だけ
        let b = LaterGroup(name: "京都", host: me)
        ctx.insert(b); _ = b.addMember(me)
        let dest = DailyExposureStore.normalDestinations(from: [a, personal, b], user: me, context: ctx)
        #expect(dest.map(\.id) == [personal.id])
        #expect(!dest.contains { $0.id == a.id || $0.id == b.id })
    }

    @Test("TodayView の ふだんの 保存(写真 ・ 動画)は normalDestinations を 通る ・ 部屋の 撮るは ふだんの カメラへ 行かない")
    func todayViewUsesNormalDestinations() throws {
        guard Stage03aSource.available else { return }
        let lines = try #require(Stage03aSource.swiftFiles().first { $0.path == "Today/TodayView.swift" }).lines
        let code = lines.filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
        #expect(!code.contains("groups: userGroups,"), "撮った 1枚を 参加中の ぜんぶの グループへ 入れない")
        #expect(code.components(separatedBy: "DailyExposureStore.normalDestinations(").count - 1 >= 2)
        #expect(!code.contains("CaptureRequestStore.shared.pendingRequestID = UUID() } }"), "部屋の「Trip で 撮る」は CaptureFlow へ 行かない")
        #expect(code.contains("TripCameraS63Host("))
        #expect(code.contains("TripShotSaverS63.shared.resumeLeftovers("))
        #expect(!code.contains("TripRoomData"), "重い 部屋の データ(写真の 日の 表)は 作らない")
    }

    // MARK: 23枚 ・ 夜

    @Test("みんなで 1日 23枚:のこり = 23 − きょう − 保存中 ・ 0 で 撮りきり ・ 0:00〜9:00 は 撮れない(先に 夜)")
    func perDayAndNight() {
        #expect(TripV143Rules.perDay == 23)
        #expect(TripCameraRulesS63.remaining(todayCount: 0, pending: 0) == 23)
        #expect(TripCameraRulesS63.remaining(todayCount: 20, pending: 2) == 1)
        #expect(TripCameraRulesS63.remaining(todayCount: 23, pending: 0) == 0)
        #expect(TripCameraRulesS63.remaining(todayCount: 22, pending: 5) == 0)
        let noon = at(12)
        #expect(TripCameraRulesS63.refusal(now: noon, remaining: 1, cameraReady: true, cal: cal) == nil)
        #expect(TripCameraRulesS63.refusal(now: noon, remaining: 0, cameraReady: true, cal: cal) == .full)
        #expect(TripCameraRulesS63.refusal(now: noon, remaining: 5, cameraReady: false, cal: cal) == .cameraOff)
        #expect(TripCameraRulesS63.refusal(now: at(8, 59), remaining: 5, cameraReady: true, cal: cal) == .night)
        #expect(TripCameraRulesS63.refusal(now: at(0, 30), remaining: 0, cameraReady: false, cal: cal) == .night, "夜は 夜(撮りきり より 先)")
        #expect(TripCameraRulesS63.refusal(now: at(9), remaining: 5, cameraReady: true, cal: cal) == nil)
        // ひらいた まま 日を またいで 期間が おわった:撮らない(夜 ・ 撮りきり より 先)
        #expect(TripCameraRulesS63.refusal(now: noon, remaining: 5, cameraReady: true, live: false, cal: cal) == .ended)
        #expect(TripCameraRulesS63.refusal(now: at(0, 30), remaining: 0, cameraReady: false, live: false, cal: cal) == .ended)
        let lastDay = at(0, dayOffset: -2)
        #expect(TripCameraRulesS63.isLive(start: at(0, dayOffset: -4), end: lastDay, created: lastDay, now: at(23, dayOffset: -2), cal: cal))
        #expect(!TripCameraRulesS63.isLive(start: at(0, dayOffset: -4), end: lastDay, created: lastDay, now: at(9, dayOffset: -1), cal: cal), "おわりの 日の 次の 朝")
        #expect(TripCameraRulesS63.maxWaiting >= 2 && TripCameraRulesS63.maxWaiting <= 6, "連写で 待つ 列を のばしすぎない")
    }

    @Test("窓の 束と 数:きょうの 枚数 ・ 新しい 3枚 ・ 新しく ひらいた 数")
    func snapshotCounts() {
        let now = at(12)
        let ids = (0..<6).map { _ in UUID() }
        let shots: [TripCameraRulesS63.Shot] = [
            .init(id: ids[0], captured: at(10)), .init(id: ids[1], captured: at(11)), .init(id: ids[2], captured: at(9, 30)),
            .init(id: ids[3], captured: at(11, 30)), .init(id: ids[4], captured: at(15, dayOffset: -1)), .init(id: ids[5], captured: at(15, dayOffset: -2)),
        ]
        let s = TripCameraRulesS63.snapshot(shots, now: now, lastSeen: nil, cal: cal)
        #expect(s.todayCount == 4)
        #expect(s.todayNewest.map(\.id) == [ids[3], ids[1], ids[0]])
        #expect(s.newlyOpened == 1, "きのうの 1枚だけ(けさ 9:00 に ひらいた)")
    }

    @Test("新しく ひらいた 写真:見た あとに ひらいた 物 だけ ・ まだ 見て いない 時は けさ 9:00 の 分 だけ")
    func newlyOpened() {
        let now = at(12)
        let dates = [at(15, dayOffset: -1), at(15, dayOffset: -2), at(10)]
        #expect(TripCameraRulesS63.newlyOpened(dates, lastSeen: nil, now: now, cal: cal) == 1)
        #expect(TripCameraRulesS63.newlyOpened(dates, lastSeen: at(9, 30), now: now, cal: cal) == 0)
        #expect(TripCameraRulesS63.newlyOpened(dates, lastSeen: at(20, dayOffset: -1), now: now, cal: cal) == 1)
        #expect(TripCameraRulesS63.newlyOpened(dates, lastSeen: at(20, dayOffset: -3), now: now, cal: cal) == 2)
        #expect(TripCameraRulesS63.lastOpening(before: at(8), cal: cal) == at(9, dayOffset: -1))
        #expect(TripCameraRulesS63.lastOpening(before: at(9), cal: cal) == at(9))
        #expect(TripCameraRulesS63.albumBadge(unread: 2, newlyOpened: 3) == 5)
        #expect(TripCameraRulesS63.badgeText(120) == "99+")
        #expect(TripCameraRulesS63.badgeText(7) == "7")
    }

    @Test("自分の 写真か:端末の 記録 → owner → 撮った 人の CloudKit の 名前")
    func isMine() {
        let me = UUID(), other = UUID(), pid = UUID()
        #expect(TripCameraRulesS63.isMine(ownerID: nil, authorRecord: "x", photoID: pid, myID: me, myRecord: "me", ledger: [pid]))
        #expect(TripCameraRulesS63.isMine(ownerID: me, authorRecord: nil, photoID: pid, myID: me, myRecord: nil, ledger: []))
        #expect(!TripCameraRulesS63.isMine(ownerID: other, authorRecord: "me", photoID: pid, myID: me, myRecord: "me", ledger: []))
        #expect(TripCameraRulesS63.isMine(ownerID: nil, authorRecord: "me", photoID: pid, myID: me, myRecord: "me", ledger: []))
        #expect(!TripCameraRulesS63.isMine(ownerID: nil, authorRecord: "you", photoID: pid, myID: me, myRecord: "me", ledger: []))
        #expect(!TripCameraRulesS63.isMine(ownerID: nil, authorRecord: "", photoID: pid, myID: me, myRecord: "", ledger: []))
        #expect(!TripCameraRulesS63.isMine(ownerID: nil, authorRecord: "me", photoID: pid, myID: me, myRecord: nil, ledger: []))
    }

    // MARK: 窓 ・ 9:16

    @Test("窓は 9:16 で 入る いちばん 大きな 大きさ(iPhone 16 は 左右 10 ・ SE は 細く なる)")
    func windowSize() {
        let phone16 = TripCameraRulesS63.windowSize(in: CGSize(width: 393, height: 665))
        #expect(phone16.width == 373)
        #expect(phone16.height <= 665)
        #expect(abs(phone16.width / phone16.height - 9.0 / 16.0) < 0.005)
        let se = TripCameraRulesS63.windowSize(in: CGSize(width: 375, height: 553))
        #expect(se.width < 375 - 20, "背の 低い 画面では 細く なる(まんなか)")
        #expect(se.height <= 553)
        #expect(abs(se.width / se.height - 9.0 / 16.0) < 0.005)
        #expect(TripCameraRulesS63.windowSize(in: .zero) == .zero)
        #expect(TripCameraRulesS63.windowRadius == 36)
    }

    @Test("焼く 比は 窓と 同じ 9:16 ・ 3:4 の 元から まんなかを 切る ・ 長い 辺は 1440 まで")
    func encoderIsNineSixteen() throws {
        #expect(TripShotEncoderS63.aspect == TripCameraRulesS63.aspect)
        let src = jpeg(1500, 2000)
        let plain = try #require(TripShotEncoderS63.croppedJPEG(src))
        let p = try #require(UIImage(data: plain))
        #expect(abs(p.size.width / p.size.height - 9.0 / 16.0) < 0.01)
        let baked = try #require(TripShotEncoderS63.encode(sourceData: src))
        let b = try #require(UIImage(data: baked.imageData))
        #expect(abs(b.size.width / b.size.height - 9.0 / 16.0) < 0.01)
        #expect(max(b.size.width, b.size.height) <= 1441)
    }

    @Test("写真を 切らずに 箱へ(9:16 も 3:4 も 全部 見える)")
    func fitKeepsWholePhoto() {
        let tall = TripCameraRulesS63.fit(CGSize(width: 1080, height: 1920), in: CGSize(width: 300, height: 460))
        #expect(tall.height == 460 && tall.width <= 300)
        let classic = TripCameraRulesS63.fit(CGSize(width: 1080, height: 1440), in: CGSize(width: 300, height: 460))
        #expect(classic.width == 300 && classic.height == 400)
        #expect(TripCameraRulesS63.fit(.zero, in: CGSize(width: 10, height: 20)) == CGSize(width: 10, height: 20))
    }

    @Test("上の 札 ・ まんなかの 縦の 字(わからない 行き先は TRIP)・ セルフタイマーは なし → 3 → 10 → なし")
    func labelsAndTimer() {
        #expect(TripCameraRulesS63.centerCode("大阪") == "OSA")
        #expect(TripCameraRulesS63.centerCode("ほげほげ村") == "TRIP")
        #expect(TripCameraRulesS63.label(name: "大阪", day: 2) == "OSA 大阪・2日目")
        typealias T = TripCameraRulesS63.SelfTimer
        #expect(T.off.next == .three && T.three.next == .ten && T.ten.next == .off)
        #expect(T.three.rawValue == 3 && T.ten.rawValue == 10)
        #expect(TripCameraRulesS63.dayNumber(start: at(0, dayOffset: -1), created: at(0, dayOffset: -3), now: at(12), cal: cal) == 2)
        #expect(TripCameraRulesS63.dayNumber(start: nil, created: at(0), now: at(12), cal: cal) == 1)
    }

    // MARK: どこへ行く? の チップ

    @Test("流れる 列:位置は いつも まんなかの 1組(w 〜 2w)・ 左へ 流れる = ふえる ・ 逆の 段は へる ・ 止めた あとで とばない")
    func marqueeMath() {
        let w = 300.0
        #expect(MarqueeMath.wrapCenter(250, setWidth: 100) == 150)
        #expect(MarqueeMath.wrapCenter(50, setWidth: 100) == 150)
        #expect(MarqueeMath.wrapCenter(100, setWidth: 100) == 100)
        #expect(MarqueeMath.wrapCenter(-30, setWidth: 100) == 170)
        #expect(MarqueeMath.wrapCenter(5, setWidth: 0) == 5)
        let fwd = MarqueeMath.step(400, dt: 1.0 / 30, secondsPerLoop: 30, setWidth: w, reversed: false)
        #expect(fwd > 400 && abs(fwd - (400 + 10.0 / 30)) < 0.0001)
        let back = MarqueeMath.step(400, dt: 1.0 / 30, secondsPerLoop: 30, setWidth: w, reversed: true)
        #expect(back < 400)
        #expect(abs(MarqueeMath.step(400, dt: 5, secondsPerLoop: 30, setWidth: w, reversed: false) - 401) < 0.0001, "dt は 0.1秒 まで")
        let wrapped = MarqueeMath.step(599.9, dt: 0.1, secondsPerLoop: 30, setWidth: w, reversed: false)
        #expect(wrapped >= w && wrapped < 2 * w && abs(wrapped - 300.9) < 0.0001)
        let wrappedBack = MarqueeMath.step(300.2, dt: 0.1, secondsPerLoop: 30, setWidth: w, reversed: true)
        #expect(wrappedBack >= w && wrappedBack < 2 * w)
        #expect(MarqueeMath.step(400, dt: 0.1, secondsPerLoop: 0, setWidth: w, reversed: false) == 400)
        // 読み上げに 出す 組 = 見える 幅の まんなかが 入る 組(流れても 画面の 外の 組を 読まない)
        #expect(MarqueeMath.shownCopy(offset: 300, viewWidth: 390, setWidth: w, copies: 4) == 1)
        #expect(MarqueeMath.shownCopy(offset: 500, viewWidth: 390, setWidth: w, copies: 4) == 2)
        #expect(MarqueeMath.shownCopy(offset: 0, viewWidth: 390, setWidth: 0, copies: 4) == 1)
        #expect(MarqueeMath.shownCopy(offset: 5000, viewWidth: 390, setWidth: w, copies: 4) == 3)
        // 視差効果を減らす ・ VoiceOver では 流さない(ふつうの 横スクロール)
        #expect(TagCandidateRules.flows(voiceOver: false, reduceMotion: false))
        #expect(!TagCandidateRules.flows(voiceOver: true, reduceMotion: false))
        #expect(!TagCandidateRules.flows(voiceOver: false, reduceMotion: true))
    }

    @Test("Trip を つくる の 段は 向きが 交互(v173:0件の Trip には 流れる 列を 出さない)")
    func chipRowsAlternate() throws {
        let dirs = TripNewV143Rules.Rows.all.map(\.reverse)
        #expect(dirs.count >= 2)
        for i in 1..<dirs.count { #expect(dirs[i] != dirs[i - 1], "となりの 段は 逆向き") }
        #expect(TripNewV143Rules.Rows.all.allSatisfy { $0.seconds >= 30 }, "ゆっくり")
        guard Stage03aSource.available else { return }
        let files = Stage03aSource.swiftFiles()
        let new = try #require(files.first { $0.path == "Today/V134/TripNewV143.swift" }).lines.joined(separator: "\n")
        #expect(new.contains("MarqueeChipRow("))
        let hub = try #require(files.first { $0.path == "Today/V64/TripHubView.swift" }).lines.joined(separator: "\n")
        #expect(!hub.contains("MarqueeChipRow("), "v173:0件は 券 1枚が 主役")
        let row = try #require(files.first { $0.path == "Camera/Views/MarqueeRow.swift" }).lines.joined(separator: "\n")
        #expect(row.contains("PausableTimeline("), "流す 時計は 止められる 入口 だけ")
        #expect(row.contains("onScrollVisibilityChange"), "画面の 外では 止める")
    }
}
