import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階39:友だち 0人の Home を v172 C2「封筒 + 封蝋」に 作りなおした(ユーザーの 決定 2026-12-07 ・ v169 / v159 を 置きかえ)

private enum Stage39Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

struct Stage39ZeroStateTests {
    typealias S = ZeroFriendsStateV172

    @Test("状態 ①〜⑥:撮った 枚数 ・ きのうの 封 ・ お知らせ で 左右が かわる")
    func resolve() {
        #expect(S.resolve(shots: 0, yesterdayWaiting: 0, inboxCount: 0) == .init(left: .ready, inbox: false))      // ①
        #expect(S.resolve(shots: 1, yesterdayWaiting: 0, inboxCount: 0).left == .sealed)                           // ②
        #expect(S.resolve(shots: 2, yesterdayWaiting: 3, inboxCount: 0).left == .sealed)                           // ② きのうより 今日が 先
        #expect(S.resolve(shots: 3, yesterdayWaiting: 0, inboxCount: 0).left == .full)                             // ③
        #expect(S.resolve(shots: 0, yesterdayWaiting: 1, inboxCount: 0).left == .yesterday)                        // ④
        #expect(S.resolve(shots: 0, yesterdayWaiting: 0, inboxCount: 4).inbox)                                     // ⑥
    }

    @Test("言葉:B2 の モックの とおり ・ ⑥ は 人数も 名前も 出さない")
    func copy() {
        #expect(LTCopy.zeroHeadingLead == "Open it" && LTCopy.zeroHeadingEm == "together.")
        #expect(S.sub(.ready) == "今日の1枚は、あしたの9:00から、撮るとひらく。")
        #expect(S.sub(.sealed) == "撮った分は、あしたの9:00から、撮るとひらく。" && S.sub(.full) == S.sub(.sealed))    // 段階77:枚数を 言わない
        #expect(S.sub(.yesterday) == "1枚撮ると、きのうの1枚がひらく。")
        #expect(S.cta(inbox: false) == "友だちをよぶ" && S.cta(inbox: true) == "お知らせを見る")      // 封筒の 読み上げ
        #expect(S.hint(inbox: false) == "LINEかQRで、かんたんにつながる")          // 段階79:リンクも 申請制(すぐ と 言わない)
        #expect(S.toLine(inbox: false) == "だれに送る？" && S.toLine(inbox: true) == "だれか来ています")
        #expect(S.tapHint(inbox: false) == "タップして送る" && S.tapHint(inbox: true) == "タップして、お知らせを見る")
        #expect(LTCopy.zeroEnvelopeFrom == "FROM" && LTCopy.zeroEnvelopeTo == "TO")
        for t in [S.toLine(inbox: true), S.tapHint(inbox: true), S.cta(inbox: true), S.hint(inbox: true)] {
            #expect(t.range(of: #"[0-9０-９]"#, options: .regularExpression) == nil, "数を 出さない: \(t)")
        }
    }

    @Test("消印の 日 = その 1枚が ひらく 日(9:00 まえは きょう ・ きのうの 1枚は きょう)")
    func stampDate() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let noon = c.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!
        let early = c.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 3))!
        #expect(CoverRulesV161.stamp(S.stampDate(now: noon, left: .ready, calendar: c), calendar: c) == "'27 01 01")
        #expect(CoverRulesV161.stamp(S.stampDate(now: early, left: .ready, calendar: c), calendar: c) == "'26 12 31")
        #expect(CoverRulesV161.stamp(S.stampDate(now: noon, left: .yesterday, calendar: c), calendar: c) == "'26 12 31")
    }
}

struct Stage39ZeroLayoutTests {
    typealias L = ZeroFriendsLayoutV172

    @Test("iPhone 16(H 約 600 ・ 幅 390):k は 幅で 決まり、全部が 入る ・ 封筒は 左右 31 の 内")
    func base() {
        let m = L.metrics(available: 600, width: 390)
        #expect(abs(m.k - (390 - 62) / 328) < 0.001 && m.heading == 48)
        #expect(L.required(m) <= 600)
        #expect(m.envW <= 390 - 62 + 0.5)
        #expect(L.metrics(available: 0, width: 390).k == 1)                                    // まだ 測って いない
        #expect(m.room == L.roomAbove * m.k)                                                   // 封筒は いつも 閉じて いる(上の あきは 小さい まま)
    }

    @Test("SE(低い ・ 幅 375):k を 下げて でも 入る ・ 見出しは 40")
    func smallScreens() {
        for h: CGFloat in [400, 440, 480, 520] {
            let m = L.metrics(available: h, width: 375)
            #expect(L.required(m) <= h + 0.5 || m.k <= L.floorK + 0.001, "H \(h): \(L.required(m))")
            #expect(m.k >= L.floorK - 0.001)
            #expect(m.envW <= 375 - 62 + 0.5)
        }
        #expect(L.metrics(available: 440, width: 375).heading == 40)
    }

    @Test("Pro Max(高い ・ 幅 440):1.12 を 超えない ・ 幅に 入る")
    func tallScreens() {
        let m = L.metrics(available: 900, width: 440)
        #expect(m.k <= 1.12 + 0.0001 && m.heading == 48)
        #expect(m.envW <= 440 - 62 + 0.5)
    }

    @Test("動き:切りかえ 1回 ・ 視差効果を減らす では 動かさない ・ 押すと 2 しずみ、遠い 影が うすく なる")
    func motion() {
        #expect(ZeroEnvelopeMotionV172.animation(reduceMotion: true) == nil)
        #expect(ZeroEnvelopeMotionV172.animation(reduceMotion: false) != nil)
        #expect(ZeroEnvelopeMotionV172.press(reduceMotion: true) == nil)
        #expect(ZeroEnvelopeMotionV172.press(reduceMotion: false) != nil)
        #expect(ZeroEnvelopeMotionV172.sink == 2 && ZeroEnvelopeMotionV172.sealLift == 2)
        #expect(ZeroEnvelopeMotionV172.shadowPressed < ZeroEnvelopeMotionV172.shadowRest)
        #expect(L.tilt == -1.5)
    }
}

struct Stage39ZeroSourceTests {
    @Test("ボタンを 置かない(封筒が 押す 所)・ ライムは 切手 1つ ・ くり返しの 動きが ない ・ 古い 部品が のこって いない")
    func rules() throws {
        guard let zero = Stage39Source.text("Today/V172/ZeroFriendsHomeV172.swift"),
              let home = Stage39Source.text("Today/V134/HomeV134View.swift") else { return }
        #expect(!zero.contains("LimeCTA") && !zero.contains("keyframeAnimator"))
        #expect(zero.components(separatedBy: "LTColor.lime)").count - 1 == 1)                // 切手の 地
        #expect(zero.contains(".accessibilityIdentifier(\"zero.envelope\")"))
        // 封筒は いつも 閉じて いる(ユーザーの 決定 2026-12-08):中から チェキを 出さない ・ 押す 所は 封筒 1つ
        for gone in ["zero.cheki", "ZeroChekiV172", "ZeroLinerV172", "ZeroFriendsBlurV172", "onShoot", "todayPhoto", "isOpen("] {
            #expect(!zero.contains(gone), "\(gone)")
        }
        #expect(zero.components(separatedBy: "Button {").count - 1 == 1)
        for bad in ["repeatForever", "TimelineView", "repeatingAnimation", "PhaseAnimator", "UIScreen.main"] { #expect(!zero.contains(bad), "\(bad)") }
        for gone in ["ZeroFriendsHomeV159", "PileStageV159", "InviteShotButtonV169", "ZeroFriendsInviteTilesV170", "ZeroFriendsSuggestionsV159", "StoryInviteSheetHostV170", "debugZeroState"] {
            #expect(!home.contains(gone), "\(gone)")
        }
        for path in ["Today/V159/ZeroFriendsHomeV159.swift", "Today/V159/PileStageV159.swift", "Today/V159/PileMathV159.swift", "Today/V169/HeroAndCTAV169.swift", "Today/V152/ZeroFriendsHomeV156.swift"] {
            #expect(Stage39Source.text(path) == nil, "\(path)")
        }
        // 夜も 閉じた 封筒 1つ(3つの タイル ・ IDでさがす は 出さない)
        #expect(home.contains("ZeroEnvelopeV172(state: .init(left: .sealed, inbox: false)"))
        #expect(!home.contains("IDでさがす"))
    }

    @Test("よぶ シート:4行(LINE ・ QR ・ リンク = 申請が届く ・ ストーリー = 承認してから)+ あとで(段階79:どれも 申請制)")
    func inviteSheet() {
        #expect(LTCopy.inviteSheetTitle == "友だちをよぶ")
        #expect([LTCopy.inviteSheetLine, LTCopy.inviteSheetQr, LTCopy.inviteSheetLink, LTCopy.inviteSheetStory] == ["LINEで送る", "QRを見せる", "リンクをコピー", "ストーリーに貼る"])
        #expect(LTCopy.inviteSheetDirect == "リクエストが届く" && LTCopy.inviteSheetApprove == "追加してから")
        guard let sheet = Stage39Source.text("Today/V134/InviteCardSheetV136.swift"), let host = Stage39Source.text("Today/V64/HomeV64Host.swift") else { return }
        #expect(sheet.contains("ShareTargetRow(target: .story, title: LTCopy.inviteSheetStory, note: LTCopy.inviteSheetApprove"))   // 段階59:共有先の 部品
        #expect(sheet.contains("UIPasteboard.general.string = text"))                                         // リンク = direct の 文
        #expect(sheet.contains("InviteCardRulesV136.storyItems(image: img, storyText: storyText)"))          // ストーリー = story の リンク
        #expect(!sheet.contains("写真を変える"))
        #expect(host.contains("onShowQR: { showInviteCard = false"))
        #expect(host.contains("InviteCardSheetV136(") && host.contains(".ltSheet(extra: SheetFitsContent.floatingBottomInset)"))   // 段階78:浮いた シートは ホームバーの ぶんを 足さない                           // 段階59:シートの 形は 1つ
    }
}
