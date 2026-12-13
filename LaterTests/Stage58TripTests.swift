import Foundation
import SwiftUI
import Testing
@testable import Later_再度

/// 段階58(監査 3-D ・ 4-B ・ 2-4):Trip の 券を 1つ(TripPass)に ・ 部屋の「追加」は 新しい QR ・「…」は 押した 物と 同じ 事 ・
/// 名前の 上限 1つ ・ 設定の ライム 1つ と 日本語 ・ 一覧の QR の 絵 ・ 0件の 地名チップ ・ ひらいた 写真の 1行 ・ 人の 色 ・ ゲート ・ トークの バー
@MainActor
struct Stage58TripTests {
    private func code(_ path: String) throws -> String {
        let files = Stage03aSource.swiftFiles()
        let lines = try #require(files.first { $0.path == path }, "\(path) が ない").lines
        return lines.filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }
    private func available() -> Bool { Stage03aSource.available }

    // MARK: 券(TripPass)

    @Test("券は 3つの 大きさ だけ ・ 大きい 方が 字も 切りこみも 大きい ・ ラベルは ブランド名から(LATER を 出さない)")
    func passSizes() {
        #expect(TripPassSize.allCases.count == 3)
        #expect(TripPassRules.codeSize(.large) > TripPassRules.codeSize(.medium) && TripPassRules.codeSize(.medium) > TripPassRules.codeSize(.small))
        #expect(TripPassRules.notch(.large) >= TripPassRules.notch(.small))
        #expect(TripPassRules.radius == LTRadius.pass)
        #expect(TripPassRules.label == "LATTAG TRIP")
        #expect(TripPassRules.labelSize >= 12)
        #expect(TripPassSize.allCases.allSatisfy { !TripPassRules.innerLine($0) }, "S117G:Wallet の パスと 同じ(内側の 点線の 枠は 出さない)")
        #expect(TripPassRules.shadowOpacity <= 0.3, "S117G:影は やわらかく")
        #expect(TripPassRules.tilt < 0, "傾けるのは ゲートの 券 だけ(S116B:0件は 券を 出さない)")
    }

    @Test("券の 形:切りこみは 切り取り線の 高さ(なければ まんなか)で 左右を 抜く")
    func passShapeNotches() {
        let r = CGRect(x: 0, y: 0, width: 200, height: 120)
        let mid = TripPassShape(notch: 9).path(in: r)
        #expect(!mid.contains(CGPoint(x: 2, y: 60)) && !mid.contains(CGPoint(x: 198, y: 60)))
        #expect(mid.contains(CGPoint(x: 100, y: 60)))
        let low = TripPassShape(notch: 9, notchY: 90).path(in: r)
        #expect(!low.contains(CGPoint(x: 2, y: 90)) && low.contains(CGPoint(x: 4, y: 60)))
        // 端より 外の 高さは 端の 中に おさめる
        let clamped = TripPassShape(notch: 9, notchY: 500).path(in: r)
        #expect(!clamped.contains(CGPoint(x: 2, y: 111)))
    }

    @Test("券を 使う 画面(0件 ・ 一覧 ・ 部屋 ・ 設定 ・ おわる ・ ゲート ・ 新しい Trip)は どれも TripPass ・ 前の 券の 部品は ない")
    func everyScreenUsesTripPass() throws {
        guard available() else { return }
        for path in ["Today/V64/TripHubView.swift", "Today/V147/TripInsideV147.swift", "Today/V64/TripSettingsV106.swift", "Today/GroupLeave.swift",
                     "Today/V64/BoardingGateV111.swift", "Today/V134/TripNewV143.swift"] {
            let src = try code(path)
            #expect(src.contains("TripPass("), "\(path)")
            #expect(!src.contains("\"TRIP PASS\""), "\(path):古い 券の 字")
            #expect(!src.contains("Color(hex"), "\(path):生の 色")
        }
        let all = Stage03aSource.swiftFiles().map { ($0.path, $0.lines.joined(separator: "\n")) }
        for name in ["struct InviteQROverlay", "struct TripLedgeButtonStyleV44", "struct TripTicketShapeV44"] {
            #expect(!all.contains { $0.1.contains(name) }, "\(name) が のこって いる")
        }
        #expect(!all.contains { $0.1.contains("LATER · TRIP PASS") })
    }

    // MARK: 部屋

    @Test("「…」は 4つ(設定 ・ 追加 ・ Recap ・ ぬける)で それぞれ 別の 事。ぬける は 設定を ひらかない")
    func roomMenuIsOneToOne() throws {
        #expect(TripRoomV58Rules.menu == [.settings, .invite, .recap, .leave])
        guard available() else { return }
        let src = try code("Today/V134/TripRoomV143.swift")
        #expect(src.contains("case .leave: Button(role: .destructive) { onLeave() }"))
        #expect(src.components(separatedBy: "onSettings()").count - 1 == 1, "設定を ひらくのは「設定」の 行 だけ")
    }

    @Test("部屋の「追加」と「メンバーを追加」は 新しい QR(TripQRChekiHostV147)・ 古い グループの シートへ 行かない")
    func inviteGoesToNewQR() throws {
        guard available() else { return }
        let host = try code("Today/V134/TripRoomV143Host.swift")
        #expect(host.contains("onInvite: { showQR = true }"))
        #expect(host.contains("TripQRChekiHostV147"))
        let today = try code("Today/TodayView.swift")
        #expect(!today.contains("onInvite: { sheetGroup = group }"))
        #expect(today.contains("TripQRChekiHostV147(group: inviteQR.group"))
        let settings = try code("Today/V64/TripSettingsV106.swift")
        #expect(settings.contains("TripQRChekiHostV147") && !settings.contains("onInvite"))
    }

    @Test("下は トークの バー 1本(最後の ことば ・ 未読)+ 撮る #。タブ「写真 | トーク」は ない ・ 下は safeAreaInset(重ねない)")
    func roomBottomIsChatBar() throws {
        #expect(TripRoomV58Rules.chatLine(nil) == LTCopy.s58RoomChatEmpty)
        #expect(TripRoomV58Rules.chatLine(.init(name: "ようこ", text: "たのしい")) == "ようこ:たのしい")
        #expect(TripRoomV58Rules.chatLine(.init(name: "ようこ", text: "")) == LTCopy.s58RoomChatEmpty)
        guard available() else { return }
        let src = try code("Today/V134/TripRoomV143.swift")
        #expect(!src.contains("underlineTab"))
        #expect(src.contains(".safeAreaInset(edge: .bottom"))
        #expect(!src.contains("Color.clear.frame(height: canShoot ? 150"))
        let inside = try code("Today/V147/TripInsideV147.swift")
        #expect(!inside.contains(".frame(height: 150)"), "レンズの 下の 決めうちの かげは バーの 側へ")
    }

    @Test("アルバムは チェキ 2列(S116A:写真は 傾けない)")
    func albumIsCheki() throws {
        #expect(TripRoomV58Rules.albumColumns == 2)
        #expect((0..<6).allSatisfy { TripRoomV58Rules.albumTilt($0) == 0 })
        guard available() else { return }
        #expect(try code("Today/V134/TripRoomV143.swift").contains("ChekiFrame("))
    }

    // MARK: 色

    @Test("メンバーの 色は トークン(黒の 上で 見える)・ 自分は 白 ・ 緑と オレンジは 使わない")
    func memberColorsAreTokens() throws {
        #expect(TripFilmColorV147.of(0, isMe: true) == LTColor.ink)
        #expect(TripFilmColorV147.of(1, isMe: false) == LTColor.tagPink)
        #expect(TripFilmColorV147.of(2, isMe: false) == LTColor.tagSky)
        #expect(TripFilmColorV147.of(6, isMe: false) == TripFilmColorV147.of(1, isMe: false))
        #expect(!TripFilmColorV147.others.contains(LTColor.lime))
        guard available() else { return }
        let room = try code("Today/V134/TripRoomV143.swift")
        #expect(!room.contains("0xFF9A3C") && !room.contains("hex6"))
        let inside = try code("Today/V147/TripInsideV147.swift")
        for bad in ["0x3A5C07", "0x1A6B44", "0xF4F2EC", "0x111111"] { #expect(!inside.contains(bad), "\(bad)") }
    }

    // MARK: 名前

    @Test("名前の 上限は 1つ(新しい Trip ・ 設定 ・ 保存が 同じ 14)")
    func nameLimitIsOne() {
        #expect(TripNewV143Rules.maxName == GroupNameRules.maxLength)
        #expect(GroupNameRules.maxLength == 14)
        let long = String(repeating: "あ", count: 20)
        #expect(TripNewV143Rules.cleanName(long) == GroupNameRules.finalize(long))
    }

    @Test("自分の 名前(プロフィールの 編集)の 上限は Trip の 名前と 別(名前の 決まり 20)・ Trip の 上限を 変えても 動かない")
    func profileNameLimitIsSeparate() throws {
        #expect(OnboardingRules.nameMaxLength == 20)
        guard available() else { return }
        let src = try code("Today/V134/ProfileV143.swift")
        #expect(!src.contains("GroupNameRules"), "プロフィールが Trip の 名前の 決まりを 読まない")
        #expect(src.contains("prefix(OnboardingRules.nameMaxLength)"))
    }

    // MARK: 設定

    @Test("設定:ライムは 保存 だけ ・ ラベルは 日本語 ・ とじるは 丸い ×(LTNavBar)・ 知らせは 共通の トースト")
    func settingsLimeAndLabels() throws {
        guard available() else { return }
        let src = try code("Today/V64/TripSettingsV106.swift")
        for w in ["\"COVER\"", "\"NAME\"", "\"WHEN\"", "\"COLOR\"", "\"MEMBERS\"", "\"NOTICE\"", "\"とじる\""] { #expect(!src.contains(w), "\(w)") }
        #expect(!src.contains("HV.lime") && !src.contains("LTColor.lime"))
        #expect(src.contains("kind: changed ? .lime : .gray"))
        #expect(src.contains("LTNavBar(") && src.contains("ltToastHost"))
        #expect(!src.contains("Typo.") && !src.contains(".rotationEffect("))
        #expect([LTCopy.s58SettingsCover, LTCopy.s58SettingsName, LTCopy.s58SettingsWhen, LTCopy.s58SettingsNotice] == ["表紙", "名前", "日にち", "通知"])
    }

    // MARK: 一覧 ・ 0件

    @Test("一覧:QR は システムの 絵 ・ ライムの # の アイコン(= 撮る)で なく 紙の 黒 1色の Lattag の QR の 印(押すと QR の シート)・ 2つの ボタンは 0件と 同じ 文 ・ ひらいた 写真の 1行")
    func hubDetails() throws {
        guard available() else { return }
        let src = try code("Today/V64/TripHubView.swift")
        #expect(!src.contains("systemName: \"qrcode\""))
        #expect(!src.contains("LTAppMark("), "券の ライムは いま の 点 1つ(ライムの # は 撮る 印)")
        #expect(src.contains("qrMark") && src.contains("\"HashGlyph\""))
        #expect(src.contains("Button { onQR(t.id) }"))
        #expect(src.contains("LTCopy.tripEmptyCreate") && src.contains("LTCopy.tripEmptyJoin"))
        #expect(!src.contains("\"新しいTrip\"") && !src.contains("\"QRで参加\""))
        #expect(src.contains("openedThumbs") && src.contains("lockedThumb"))
        #expect(!src.contains("weekOffset"), "使わない 状態は 消す")
        #expect(!src.contains("PressShrinkStyle"))
    }

    @Test("v173:0件に 地名の チップは 出さない(名前を えらぶのは つくる 画面の 流れる 列)・ 前の 地名の 受けわたしも 消した")
    func noChipsOnEmpty() throws {
        guard available() else { return }
        let hub = try code("Today/V64/TripHubView.swift")
        #expect(!hub.contains("MarqueeChipRow(") && !hub.contains("TripNewPrefillV58"))
        let new = try code("Today/V134/TripNewV143.swift")
        #expect(!new.contains("TripNewPrefillV58"))
    }

    // MARK: ゲート ・ おわる

    @Test("ゲート:画面を ゆらさない ・ 決めうちの 位置(offset(y: 200 / 400))で 置かない ・ 小さな 字は 12pt 以上 ・ 日本語")
    func gateLayout() throws {
        #expect(!BoardingGateRulesV58.shakesScreen)
        #expect(BoardingGateRulesV58.seatCount(memberLimit: 5, seatIndex: 1) == 8)
        #expect(BoardingGateRulesV58.seatCount(memberLimit: 10, seatIndex: 1) == 12)
        guard available() else { return }
        let src = try code("Today/V64/BoardingGateV111.swift")
        for bad in ["offset(x: shake)", "offset(y: 200)", "offset(y: 400)", "offset(y: 236)", ".position(", "\"PASSENGER\"", "\"SEAT\"", "\"GATE\"", "\"FRONT\"", "Typo.label(9.5)"] {
            #expect(!src.contains(bad), "\(bad)")
        }
        #expect(src.contains("matchedGeometryEffect"))
    }

    @Test("ゲート:v111 §7 の 順番 ― パス → ビリッ(半券が 切り取り線で 切れて 落ちる)→ 席へ 飛ぶ")
    func gateTearsStub() throws {
        #expect(BoardingGateRulesV58.tearsStub)
        #expect(BoardingGateRulesV58.tearMs < BoardingGateRulesV58.flyMs)
        guard available() else { return }
        let src = try code("Today/V64/BoardingGateV111.swift")
        #expect(src.contains("@State private var tear"))
        #expect(src.contains("GateTearMask(y: tearY, keepsTop: true)") && src.contains("GateTearMask(y: tearY, keepsTop: false)"))
        #expect(src.contains("TripPassPerforation()"), "半券の 切り取り線")
        // ビリッの バイブ(LTHaptics の tear = 半券が ちぎれる)の すぐ あとに 半券が さける
        let edge = try #require(src.range(of: "LTHaptics.play(.tear)"))
        let rip = try #require(src.range(of: "tear = 1"))
        let fly = try #require(src.range(of: "seated = true }"))
        #expect(edge.lowerBound < rip.lowerBound && rip.lowerBound < fly.lowerBound)
        // 動き を 減らす 設定でも 半券は 切れた 形で 出す
        #expect(src.contains("passIn = true; tear = 2;"))
    }

    @Test("ゲート:# の 読み取り → # の 消印 → ビリッ → 席 → 席から ライム ・ 3秒 以内 ・ どこを タップしても スキップ ・ ぼかし なし")
    func gateLattagSequence() throws {
        typealias R = BoardingGateRulesV58
        #expect(0 < R.scanMs && R.scanMs < R.stampMs && R.stampMs < R.tearMs && R.tearMs < R.flyMs && R.flyMs < R.floodMs && R.floodMs < R.totalMs)
        #expect(R.totalMs <= 3000)
        #expect(R.tapAnywhereSkips)
        guard available() else { return }
        let src = try code("Today/V64/BoardingGateV111.swift")
        #expect(src.contains("LTAppMark("), "読み取り機は Lattag の 印")
        #expect(src.contains("keyframeAnimator"))
        #expect(src.contains(".onTapGesture { skip() }"))
        #expect(!src.contains(".blur("), "ぼかしの 半径を 動かさない")
        #expect(src.contains("LTHaptics.play(.success)"))
        // 動きを 減らす 時は 動かさず 重ねて 切りかえる だけ
        #expect(src.contains("withAnimation(LTMotion.reduced)"))
    }

    @Test("ゲートの マスク:上と 下は 切り取り線で かみ合い、線の 前は 上 = 全部 ・ 下 = なし")
    func gateTearMaskSplits() {
        let r = CGRect(x: 0, y: 0, width: 300, height: 200)
        let top = GateTearMask(y: 120, keepsTop: true).path(in: r), bottom = GateTearMask(y: 120, keepsTop: false).path(in: r)
        #expect(top.contains(CGPoint(x: 150, y: 40)) && !top.contains(CGPoint(x: 150, y: 180)))
        #expect(bottom.contains(CGPoint(x: 150, y: 180)) && !bottom.contains(CGPoint(x: 150, y: 40)))
        #expect(top.contains(CGPoint(x: -20, y: 40)), "影が 切れない よう 外へ 出す")
        #expect(GateTearMask(y: nil, keepsTop: true).path(in: r).contains(CGPoint(x: 150, y: 190)))
        #expect(GateTearMask(y: nil, keepsTop: false).path(in: r).isEmpty)
    }

    @Test("Trip の 一覧の 券の QR も ひらく(onQR を わたす ・ ホストが QR を 出す)。段階62:前の きのうの 全画面は 道が 無いので 消した")
    func yesterdayTripQR() throws {
        guard available() else { return }
        let y = (try? code("Today/V64/YesterdayV64View.swift")) ?? ""
        #expect(!y.contains("TripHubView(") && !y.contains("struct YesterdayV64View"))
        let host = try code("Today/V64/HomeV64Host.swift")
        #expect(host.contains("a.openTripQR = { qrTripID = $0 }"))
        #expect(host.contains("TripQRChekiHostV147(group: group, me: UserProfile.current(from: profiles)) { qrTripID = nil }"))
        #expect(!host.contains("qrTripOverYesterday"))
        // TripHubView を 使う 所は どれも onQR を わたす
        let src = try code("Today/V134/HomeV134View.swift")
        let uses = src.components(separatedBy: "TripHubView(").count - 1
        let withQR = src.components(separatedBy: "onQR: { actions.openTripQR($0) }").count - 1
        #expect(uses > 0 && uses == withQR)
    }

    @Test("おわる / ぬける の 確認:券は TripPass ・ 字は LTFont ・ 生の 色なし")
    func leaveDialog() throws {
        guard available() else { return }
        let src = try code("Today/GroupLeave.swift")
        #expect(!src.contains(".system(size:"))
        #expect(!src.contains("Typo.title(28)"))
        #expect(src.contains("TripPass(size: .small"))
    }

    // MARK: 文

    @Test("段階58 の 文:わかち書き なし ・「9:00にひらく」は trip. の 文 だけ")
    func copyRules() {
        for (k, v) in LTCopy.table where k.hasPrefix("s58_") {
            #expect(!CopyScan.has(CopyScan.wakachi, v), "\(k): \(v)")
            #expect(!v.contains("9:00にひらく"), "\(k)")
            #expect(!v.contains("現像") && !v.contains("Friend") && !v.contains("·"), "\(k)")
        }
    }
}
