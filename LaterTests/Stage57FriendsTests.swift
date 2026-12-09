import Testing
import Foundation
import SwiftUI
import UIKit
@testable import Later_再度

// 段階57:Friends ・ 人の 行 ・ プロフィール(report 3-C ・ 4-C ・ 2-6)。
// ・入口は 2つ(さがす ・ 自分の QR)。連絡先の「(じゅんび中)」は 共有シート(リンクを送る)に
// ・人の 行は PersonRow 1つ(丸は LTAvatar ・ 頭文字の 色は LTAvatarRules 1つ ・ 61D278→EE5E9C の グラデは 消す)
// ・経った 時間は「2時間前」・ 行を 押すと プロフィール(V147)・ カードは 長押しの 早見
// ・友だち前の プロフィールの 頭は 封を した チェキ ・ 輪の @ID と SINCE は 出さない
// ・公開垢:ライムは 友だち申請 ・ フォローは 線の 2番目 + 違いの 1行
// ・お知らせの 許可は 細い 帯 ・ リンクの シートは 2つで 同じ 中身 ・ 開いた だけで 鳴らさない

enum Stage57Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
    /// コメントを のぞいた コード
    static func code(_ path: String) -> String? {
        text(path).map { $0.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            .filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n") }
    }
}

@MainActor
struct Stage57FriendsTests {

    // MARK: 経った 時間

    @Test("経った 時間は 日本語(たった今 ・ 分前 ・ 時間前 ・ 日前)・ 英語の 2h は 使わない")
    func agoIsJapanese() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(PersonRowRules.ago(now, now: now) == "たった今")
        #expect(PersonRowRules.ago(now.addingTimeInterval(30), now: now) == "たった今")            // 時計の ずれで 先の 時刻でも
        #expect(PersonRowRules.ago(now.addingTimeInterval(-59), now: now) == "たった今")
        #expect(PersonRowRules.ago(now.addingTimeInterval(-60), now: now) == "1分前")
        #expect(PersonRowRules.ago(now.addingTimeInterval(-59 * 60), now: now) == "59分前")
        #expect(PersonRowRules.ago(now.addingTimeInterval(-2 * 3600), now: now) == "2時間前")
        #expect(PersonRowRules.ago(now.addingTimeInterval(-23 * 3600 - 59 * 60), now: now) == "23時間前")
        #expect(PersonRowRules.ago(now.addingTimeInterval(-3 * 86400), now: now) == "3日前")
        for t: TimeInterval in [-30, -600, -7200, -172_800] {
            let s = PersonRowRules.ago(now.addingTimeInterval(t), now: now)
            #expect(s.range(of: #"^\d+[mhd]$"#, options: .regularExpression) == nil, "\(s)")
        }
        let inbox = try #require(Stage57Source.code("Today/V64/InboxV108View.swift"), "ソースが 読めない")
        let friends = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        #expect(inbox.contains("PersonRowRules.ago(r.createdAt)") && !inbox.contains("static func ago("))
        #expect(friends.contains("PersonRowRules.ago(r.createdAt)"))
    }

    // MARK: 人の 行 ・ 人の 丸

    @Test("人の 行は PersonRow 1つ(Friends ・ 検索 ・ 申請 ・ フォロー ・ 新しい フォロワー)")
    func personRowEverywhere() throws {
        #expect(PersonRowRules.minHeight >= 64 && PersonRowRules.avatarSize == 44 && PersonRowRules.subSize >= 12)
        let files = ["Today/V64/FriendsV68View.swift", "Today/V165/FriendRequestRowV170.swift", "Today/Public/PublicViewsS47.swift"]
        for f in files {
            let s = try #require(Stage57Source.code(f), "ソースが 読めない")
            #expect(s.contains("PersonRow("), "\(f) に PersonRow が ない")
        }
        let friends = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        #expect(friends.components(separatedBy: "PersonRow(").count - 1 >= 2)               // 一覧 + 検索の 結果
        #expect(!friends.contains("func avatar(") && !friends.contains("initialCircle"))
    }

    @Test("頭文字の 色は LTAvatarRules 1つ ・ 61D278→EE5E9C の グラデと 7色の 配列を 使わない")
    func oneInitialColorRule() throws {
        #expect(LTAvatarRules.color(for: "abc") == LTAvatarRules.color(for: "abc"))
        for f in ["Today/V64/FriendsV68View.swift", "Today/V64/FriendCardV82Sheet.swift", "Today/V64/FriendLinkSheetV108.swift",
                  "Today/V153/InviteLinkSheetV153.swift", "Today/V64/InboxV108View.swift", "Today/V165/FriendRequestRowV170.swift"] {
            let s = try #require(Stage57Source.code(f), "ソースが 読めない")
            for hex in ["61D278", "EE5E9C", "61DD7A", "0x61D278", "0xEE5E9C"] { #expect(!s.contains(hex), "\(f): \(hex)") }
            #expect(!s.contains("Color(hex"), "\(f) に 生の 色")
        }
        let people = try #require(Stage57Source.code("Today/V147/PeopleV147.swift"), "ソースが 読めない")
        #expect(people.contains("LTAvatar(name: name, id: id, image: image, size: size)"))          // 前の 丸は LTAvatar に まかせる
    }

    @Test("申請の 顔に ライムの 輪を つけない(ライムは［承認する］1つ)")
    func requestAvatarNoLime() throws {
        let row = try #require(Stage57Source.code("Today/V165/FriendRequestRowV170.swift"), "ソースが 読めない")
        let comps = try #require(Stage57Source.code("DesignSystem/LTComponents.swift"), "ソースが 読めない")
        #expect(row.contains("PersonRowActionLabel(title: LTCopy.actionApprove, kind: PersonRowRules.actionKind(isFirst: primary)"))
        #expect(!row.contains("HVPress"))
        let req = comps.components(separatedBy: "struct RequestAvatarV152").last ?? ""
        #expect(!req.prefix(600).contains("LTColor.lime"))
    }

    // MARK: Friends 画面

    @Test("入口は 2つ(さがす ・ 自分の QR)・ 連絡先の「じゅんび中」は なくして 共有シートへ")
    func twoEntryPoints() throws {
        #expect(FriendsV68Rules.entryPoints == ["search", "myQR"])
        let s = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        #expect(!s.contains("じゅんび中") && !s.contains("準備中"))
        #expect(!s.contains("pathsRow"))
        #expect(s.contains("FriendRules.shareItemAsync(myName: myName, recordName: myRecordName)"))
        #expect(s.contains("ShareSheet(activityItems:"))
        #expect(s.contains("SelfQRChekiHost(onScan:"))
        #expect(s.contains("accessibilityIdentifier(\"friends.qr\")") && s.contains("accessibilityIdentifier(\"friends.search\")"))
        #expect(!s.contains("struct MyQRSheet") && !s.contains("struct MiniQR") && !s.contains("struct ScanFrame"))
    }

    @Test("0人は さがし方の 1行 + 字の ボタン 2つ(@ID ・ QRを読む)・ リンクは 上の 招待の カード 1つ(段階78:点線の 枠と ライムの［リンクを送る］は 消した)")
    func emptyStateAndLime() throws {
        #expect(LTCopy.s57FriendsSendLink == "リンクを送る")
        let s = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        let empty = s.components(separatedBy: "private var emptyBlock: some View").last.map { String($0.prefix(900)) } ?? ""
        #expect(empty.contains("LTCopy.s78FriendsEmptyGuide") && empty.contains("LTCopy.actionSearchByID") && empty.contains("LTCopy.s78FriendsScanQR"))
        #expect(!empty.contains("PrimaryButton(") && !empty.contains("LTEmpty("), "0人の 案内に ライムの ボタン ・ 点線の 枠を 置かない")
        #expect(empty.contains("searching = true") && empty.contains("showsScan = true"))
        #expect(LTCopy.table["s57_friends.empty"] == nil)
        #expect(!s.contains("PrimaryButton(title: LTCopy.s57FriendsSendLink, systemImage: \"square.and.arrow.up\", kind: .gray)"))
        #expect(s.contains("Button { shareMyLink() } label: { inviteColumn(handle: handle) }"))
        // ライムの 光(うしろの もや)・ ライムの 文字の 強調 ・ ライムの 枠を 使わない
        #expect(!s.contains("RadialGradient") && !s.contains("foregroundColor(LTColor.lime)") && !s.contains("strokeBorder(LTColor.lime"))
    }

    @Test("決めうちの offset で 置かない ・ 開いた だけで 鳴らさない ・ スクロールで 鳴らさない")
    func noOffsetsNoOpenHaptics() throws {
        for f in ["Today/V64/FriendsV68View.swift", "Today/V64/FriendCardV82Sheet.swift"] {
            let s = try #require(Stage57Source.code(f), "ソースが 読めない")
            #expect(!s.contains(".offset("), "\(f) に offset")
        }
        let inboxSrc = try #require(Stage57Source.code("Today/V64/InboxV108View.swift"), "ソースが 読めない")   // お知らせは 承認の 粒(動き)だけ offset
        #expect(!inboxSrc.contains(".offset(x: -40)") && !inboxSrc.contains("Dots().offset("))
        let s = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        let card = try #require(Stage57Source.code("Today/V64/FriendCardV82Sheet.swift"), "ソースが 読めない")
        #expect(!s.contains("scrollHaptics") && !s.contains("hapticSection"))
        let appear = s.components(separatedBy: ".onAppear {").dropFirst().map { String($0.prefix(200)) }
        for a in appear { #expect(!a.contains("Haptics.play") && !a.contains("LTHaptics.play"), "\(a)") }
        #expect(!card.contains("Haptics") && !card.contains("onAppear"))
    }

    @Test("行を 押すと プロフィール(V147)・ 長押しは カードの 早見 + メニュー")
    func tapOpensProfile() throws {
        let s = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        #expect(s.contains("onTap: { openFriend(f) }") && s.contains("openProfile(f)"))      // 段階81:DM が ひらいても 行は プロフィール
        #expect(s.contains(".friendProfileCoverV147(id: $profileID)"))
        #expect(s.contains("PeopleStoreV147.shared.upsert(PersonV147(id: f.id"))
        #expect(s.contains(".contextMenu {") && s.contains("} preview: {") && s.contains("FriendCardV82Sheet("))
        #expect(!s.contains("FriendCardOverlay") && !s.contains("cardFriend"))
        let all = try #require(Stage57Source.text("Today/V64/FriendCardV82Sheet.swift"), "ソースが 読めない")
        #expect(!all.contains("struct FriendCardOverlay"))
    }

    @Test("早見の カード:日本語 ・ ライムは テープ 1つ ・ 生の 色 なし ・ @ID を くりかえさない")
    func cardPreview() throws {
        #expect(LTCopy.s57CardCount(n: "2") == "今日2枚")
        let s = try #require(Stage57Source.code("Today/V64/FriendCardV82Sheet.swift"), "ソースが 読めない")
        #expect(s.components(separatedBy: "LTColor.lime").count - s.components(separatedBy: "LTColor.limeInk").count == 1)
        for w in ["\"TODAY\"", "SHOT", "\"Friend", "共通の Friend", "@\\(", "SINCE"] { #expect(!s.contains(w), "\(w)") }
        #expect(!s.contains("hex") && !s.contains("Color(red:"))
    }

    // MARK: プロフィール

    @Test("輪の 字に @ID ・ SINCE を 入れない ・ 記録の ラベルは 日本語")
    func ringAndStats() throws {
        let t = CoverRulesV161.ringText()
        #expect(!t.contains("@") && !t.contains("SINCE") && t.contains("LATTAG"))
        #expect(CoverRulesV161.myStats(shots: 1, kept: 2, waitedHours: 3).map(\.label) == ["撮った", "のこした", "待った"])
    }

    @Test("友だち前の 頭は 封を した チェキ(写真なし ・ 鍵 + 1行 ・ 封蝋)")
    func sealedCheki() throws {
        #expect(LTCopy.s57ProfileSealed == "友だちになると見られる")
        let s = try #require(Stage57Source.code("Today/V161/ProfileCoverV161.swift"), "ソースが 読めない")
        let veiled = s.components(separatedBy: "struct VeiledChekiV170").last.map { String($0.prefix(1400)) } ?? ""
        #expect(veiled.contains("ZeroSealV172") && veiled.contains("LTCopy.s57ProfileSealed") && veiled.contains("lock.fill"))
        #expect(!veiled.contains("Image(uiImage") && !veiled.contains(".offset("))
        #expect(s.contains("LTAvatar(name: model.name, id: model.avatarKey"))
    }

    @Test("プロフィールの 四角は 編集 ・ 送る(ライム)・ QR ・ 読む の 順")
    func profileTiles() throws {
        let s = try #require(Stage57Source.code("Today/V149/ProfileHeadV149.swift"), "ソースが 読めない")
        let order = ["TileV149(LTCopy.s54ProfileEdit", "TileV149(LTCopy.s54ProfileShare", "TileV149(\"QR\"", "TileV149(LTCopy.s54ProfileScan"]
        let idx = order.compactMap { s.range(of: $0)?.lowerBound }
        #expect(idx.count == 4 && idx == idx.sorted())
        #expect(s.contains("TileV149(LTCopy.s54ProfileShare, \"square.and.arrow.up\", lime: true"))
        #expect(!s.contains("ProfileIdentityV152") && !s.contains("TagStickerV149"))
    }

    @Test("公開垢:ライムは 友だち申請 ・ フォローは 線の 2番目 + 違いの 1行")
    func publicPrimaryIsRequest() throws {
        #expect(PublicRulesS47.showsFollow(mode: .publicStranger, relation: .none))
        #expect(!PublicRulesS47.showsFollow(mode: .publicStranger, relation: .incoming))
        #expect(LTCopy.s57PublicRequestNote == "毎日の写真を、おたがいに見せあえる")
        #expect(LTCopy.s57PublicFollowNote == "公開の写真だけ見られる")
        let p = try #require(Stage57Source.code("Today/V147/FriendProfileV147.swift"), "ソースが 読めない")
        let pub = try #require(Stage57Source.code("Today/Public/PublicViewsS47.swift"), "ソースが 読めない")
        #expect(p.contains("FollowButtonS47(person: p, follow: actions.follow, unfollow: actions.unfollow, outlined: true)"))
        #expect(p.contains("LTCopy.s57PublicRequestNote") && p.contains("LTCopy.s57PublicFollowNote"))
        #expect(!p.contains("limeIsFollow") && !p.contains("struct SectionTitleV147"))
        #expect(pub.contains("var outlined = false"))
    }

    // MARK: お知らせ ・ リンク

    @Test("お知らせ:許可は 申請の 下の 細い 帯 ・ 行は 箱に しない ・ ライムの ふち なし")
    func inboxBand() throws {
        #expect(LTCopy.s57InboxBand == "申請とTripの招待がすぐ届きます")
        let s = try #require(Stage57Source.code("Today/V64/InboxV108View.swift"), "ソースが 読めない")
        #expect(s.contains("permissionBand(card)") && !s.contains("permissionCardView"))
        #expect(!s.contains("strokeBorder(LTColor.lime") && !s.contains("PopButton"))
        #expect(s.contains("LTCloseButton") && s.contains("LTCircleButton"))
        let req = try #require(s.range(of: "sectionTitle(LTCopy.friendRequests)"))
        let band = try #require(s.range(of: "permissionBand(card)"))
        #expect(req.lowerBound < band.lowerBound)
    }

    @Test("リンクの シートは 2つで 同じ 中身(LinkPersonCardV153)・ 形は .ltSheet")
    func oneLinkSheet() throws {
        for f in ["Today/V64/FriendLinkSheetV108.swift", "Today/V153/InviteLinkSheetV153.swift"] {
            let s = try #require(Stage57Source.code(f), "ソースが 読めない")
            #expect(s.contains("LinkPersonCardV153("), "\(f)")
            #expect(s.contains(".ltSheet("), "\(f)")
            #expect(!s.contains("PopButton") && !s.contains("PopPressStyle") && !s.contains("sheetFitsContent"), "\(f)")
            #expect(!s.contains("Typo.") && !s.contains("HV."), "\(f)")
        }
        let f = try #require(Stage57Source.code("Today/V64/FriendLinkSheetV108.swift"), "ソースが 読めない")
        #expect(f.contains("LTCopy.s57LinkMissing") && !f.contains("\"見つかりませんでした\""))
    }

    // MARK: 文

    @Test("足した 文:わかち書き なし ・ 禁止語 なし ・ 全部 どこかで 使う")
    func copyKeysUsed() throws {
        let keys = ["s57AgoNow", "s57AgoM", "s57AgoH", "s57AgoD", "s57FriendsMyID", "s57FriendsSetID", "s57FriendsCopyID", "s57FriendsEditID",
                    "s57FriendsMyQRA11y", "s57FriendsSendLink", "s57FriendsNoneToday", "s57FriendsTook", "s57FriendsNotYet",
                    "s57FriendsPrefix", "s57FriendsMenuProfile", "s57FriendsMenuTrip", "s57FriendsRowHint", "s57CardToday", "s57CardCount",
                    "s57InboxBand", "s57InboxBandOff", "s57ProfileSealedTop", "s57ProfileSealedBottom", "s57InboxTrips", "s57InboxJoined", "s57ProfileSealed", "s57StatShots", "s57StatKept", "s57StatWaited",
                    "s57PublicRequestNote", "s57PublicFollowNote", "s57LinkMissing", "s57LinkMissingSub", "s57LinkShowMine"]
        let texts = [LTCopy.s57AgoNow, LTCopy.s57AgoM(n: "5"), LTCopy.s57AgoH(n: "2"), LTCopy.s57AgoD(n: "3"), LTCopy.s57FriendsMyID, LTCopy.s57FriendsSetID,
                     LTCopy.s57FriendsCopyID, LTCopy.s57FriendsEditID, LTCopy.s57FriendsMyQRA11y, LTCopy.s57FriendsSendLink,
                     LTCopy.s57FriendsNoneToday, LTCopy.s57FriendsTook, LTCopy.s57FriendsNotYet, LTCopy.s57FriendsPrefix(id: "ab"),
                     LTCopy.s57FriendsMenuProfile, LTCopy.s57FriendsMenuTrip, LTCopy.s57FriendsRowHint, LTCopy.s57CardToday, LTCopy.s57CardCount(n: "1"),
                     LTCopy.s57InboxBand, LTCopy.s57InboxBandOff, LTCopy.s57ProfileSealedTop, LTCopy.s57ProfileSealedBottom, LTCopy.s57InboxTrips, LTCopy.s57InboxJoined, LTCopy.s57ProfileSealed, LTCopy.s57StatShots, LTCopy.s57StatKept,
                     LTCopy.s57StatWaited, LTCopy.s57PublicRequestNote, LTCopy.s57PublicFollowNote, LTCopy.s57LinkMissing, LTCopy.s57LinkMissingSub,
                     LTCopy.s57LinkShowMine]
        #expect(texts.count == keys.count)
        for t in texts {
            #expect(!t.isEmpty)
            #expect(t.range(of: #"[ぁ-んァ-ヶ一-龠] [ぁ-んァ-ヶ一-龠]"#, options: .regularExpression) == nil, "わかち書き: \(t)")
            for w in ["なかま", "リクエスト", "こま"] { #expect(!t.contains(w), "\(w): \(t)") }
        }
        try #require(Stage03aSource.available, "ソースが 読めない")
        let all = Stage03aSource.swiftFiles().filter { $0.path != "Shared/LTCopy.swift" }.map { $0.lines.joined(separator: "\n") }.joined(separator: "\n")
        for k in keys { #expect(all.contains("LTCopy.\(k)"), "使って いない: \(k)") }
    }

    // MARK: レビューの 直し(段階57 の あと)

    @Test("封を した チェキは 輪に 重ならない(式 ・ 本当の 大きさ)。前の 幅 168 は 重なる")
    func sealedChekiClearsRing() throws {
        for d in stride(from: CGFloat(128), through: CoverRulesV161.ringSize, by: 4) {
            #expect(CoverRulesV161.veiledChekiClearsRing(ringDiameter: d), "輪 \(d)pt で 重なる")
        }
        // 輪の 上はし:k = 1 で 540 − 204 − 24 − 30 = 282(いちばん 上)
        #expect(CoverRulesV161.ringTop(ringDiameter: 160) == 282)
        #expect(CoverRulesV161.ringTop(ringDiameter: 128) > CoverRulesV161.ringTop(ringDiameter: 160))
        // 前の 幅 168 は 下はしが 64 + 241 = 305 で 輪の 上(282)より 下 = 重なって いた
        #expect(CoverRulesV161.veiledChekiTop + CoverRulesV161.chekiHeight(width: 168) > CoverRulesV161.ringTop(ringDiameter: 160))
        // 式が 本当の 大きさと 合って いるか(置いて 測る)
        let host = UIHostingController(rootView: VeiledChekiV170())
        let size = host.sizeThatFits(in: CGSize(width: 390, height: 1000))
        #expect(abs(size.width - CoverRulesV161.veiledChekiWidth) < 1, "\(size)")
        #expect(abs(size.height - CoverRulesV161.chekiHeight(width: CoverRulesV161.veiledChekiWidth)) < 1.5, "\(size)")
    }

    @Test("封を した チェキの 字は 2行で 1文(語の 途中で 折らない)")
    func sealedChekiLines() {
        #expect(LTCopy.s57ProfileSealedTop + LTCopy.s57ProfileSealedBottom == LTCopy.s57ProfileSealed)
    }

    @Test("「友だちになると見られる」は 鍵垢の 友だち前 だけ(公開垢は 公開の 写真が 見える ので 言わない)")
    func veilOnlyPrivateStrangers() throws {
        #expect(PublicRulesS47.veilsCover(isFriend: false, isPublic: false))
        #expect(!PublicRulesS47.veilsCover(isFriend: false, isPublic: true))
        #expect(!PublicRulesS47.veilsCover(isFriend: true, isPublic: false))
        #expect(!PublicRulesS47.veilsCover(isFriend: true, isPublic: true))
        let p = try #require(Stage57Source.code("Today/V147/FriendProfileV147.swift"), "ソースが 読めない")
        #expect(p.contains("coverVeiled: PublicRulesS47.veilsCover(isFriend: p.isFriend, isPublic: p.isPublic)"))
        #expect(!p.contains("coverVeiled: !showsCover"))
    }

    @Test("写真の ない カバーと アイコンの 丸は 同じ 色 ・ 同じ 頭文字(LTAvatar と 同じ 決め方)")
    func coverMatchesAvatar() throws {
        for (name, key) in [("ようこ", "uid_yoko"), ("たつき", ""), ("@sora", "u-3"), ("Ren", "abc123")] {
            let m = ProfileCoverModelV161(name: name, handle: "h", isMe: key.isEmpty, avatarKey: key)
            let a = LTAvatar(name: name, id: key)
            #expect(m.personColor == a.color, "\(name)")
            #expect(m.initial == a.initial, "\(name)")
        }
        let s = try #require(Stage57Source.code("Today/V161/ProfileCoverV161.swift"), "ソースが 読めない")
        #expect(!s.contains("hue.gradient") && !s.contains("AvatarHueV147"))
    }

    @Test("通知が オフの 時に「すぐ届きます」と 言わない")
    func bandTextFollowsPermission() throws {
        let off = try #require(InboxRulesV136.permissionCard(.off))
        let unset = try #require(InboxRulesV136.permissionCard(.unset))
        #expect(InboxRulesV136.bandText(off) == LTCopy.s57InboxBandOff)
        #expect(!InboxRulesV136.bandText(off).contains("すぐ届きます"))
        #expect(InboxRulesV136.bandSymbol(off) == "bell.slash")
        #expect(InboxRulesV136.bandText(unset) == LTCopy.s57InboxBand)
        #expect(InboxRulesV136.bandSymbol(unset) == "bell")
        #expect(InboxRulesV136.permissionCard(.on) == nil)
        let inbox = try #require(Stage57Source.code("Today/V64/InboxV108View.swift"), "ソースが 読めない")
        #expect(inbox.contains("Text(InboxRulesV136.bandText(c))") && !inbox.contains("Text(LTCopy.s57InboxBand)"))
    }

    @Test("ライムは 1かたまりに 1つ:申請 ・ Trip の 招待 ・ 検索の 結果は いちばん 上の 行 だけ")
    func oneLimePerBlock() throws {
        #expect(PersonRowRules.actionKind(isFirst: true) == .lime)
        #expect(PersonRowRules.actionKind(isFirst: false) == .gray)
        #expect(PersonRowRules.limeID(["a", "b", "c"]) == "a")
        #expect(PersonRowRules.limeID([String]()) == nil)
        // 3本 並べても ライムは 1つ
        let ids = ["a", "b", "c"], lime = PersonRowRules.limeID(ids)
        #expect(ids.filter { PersonRowRules.actionKind(isFirst: $0 == lime) == .lime }.count == 1)
        let friends = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        #expect(friends.contains("case .request(let r): requestRow(r)") && friends.contains("pill: true"))     // 2026-12-09:おすすめの 申請は 白い カプセル(ライムを 使わない)
        #expect(friends.contains("PersonRowRules.actionKind(isFirst: p.id == limeHitID)") && !friends.contains("(sentAlready ? .outline : .lime)"))
        let inbox = try #require(Stage57Source.code("Today/V64/InboxV108View.swift"), "ソースが 読めない")
        #expect(inbox.contains("row(r, primary: r.id == limeFriendRowID)") && inbox.contains("row(r, primary: r.id == limeTripRowID)"))
        #expect(!inbox.contains("PersonRowActionLabel(title: \"参加\")") && !inbox.contains("PersonRowActionLabel(title: \"KEYで入る\")"))
    }

    @Test("自分の ID カードの 押せる 所は 44pt 以上(32 に しない)")
    func idCardTapTarget() throws {
        let s = try #require(Stage57Source.code("Today/V64/FriendsV68View.swift"), "ソースが 読めない")
        #expect(!s.contains("minHeight: 32"))
        let col = s.components(separatedBy: "private func inviteColumn(handle: String)").last.map { String($0.prefix(1400)) } ?? ""     // 2026-12-09:招待の カード
        #expect(col.contains("minHeight: LTSpacing.minTap"))
        #expect(LTSpacing.minTap >= 44)
    }
}
