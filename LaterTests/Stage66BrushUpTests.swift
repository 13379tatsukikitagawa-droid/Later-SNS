import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階66(アプリ 全体の 仕上げ):人 ・ お知らせ ・ 設定 ・ はじめて ・ 共有 ・ ひらく ・ ストーリー。
// 見た目の 家族を そろえる(シートの 頭 ・ とじる ・ 主ボタン ・ 空 / 読みこみ / 失敗)+ ストーリーの 横スワイプ。

enum Stage66Source {
    /// コメントを のぞいた 行(ソースが 読めない 時は nil)
    static func code(_ rel: String) -> String? { Stage59Source.code(rel) }
}

// MARK: - 主ボタン:まだ 押せない 間は 灰

struct Stage66PrimaryKindTests {
    @Test("まだ 押せない 主ボタンは 灰(うすい ライムに しない)・ 押せる 時 だけ ライム")
    func limeOnlyWhenEnabled() {
        #expect(PrimaryButtonKind.lime(if: true) == .lime)
        #expect(PrimaryButtonKind.lime(if: false) == .gray)
        #expect(PrimaryButtonStyle.face(.lime(if: false)) == LTColor.surface3)
    }

    @Test("安全の シート(通報 ・ 問い合わせ ・ 生まれ年)と シェアカードは うすい ライムの 主ボタンを 持たない")
    func noFadedLime() {
        let files = ["Profile/Views/ReportSheet.swift", "Settings/SafetyS50.swift", "Settings/AccountDeletionView.swift", "Today/V134/ShareInviteV134.swift"]
        for f in files {
            guard let s = Stage66Source.code(f) else { continue }
            #expect(!s.contains("LTColor.lime.opacity("), "\(f) に うすい ライム")
            #expect(!s.contains("PressScaleV147"), "\(f) に 古い 押した 形")
        }
        guard let report = Stage66Source.code("Profile/Views/ReportSheet.swift"),
              let safety = Stage66Source.code("Settings/SafetyS50.swift"),
              let share = Stage66Source.code("Today/V134/ShareInviteV134.swift") else { return }
        #expect(report.contains("PrimaryButtonStyle(kind: .lime(if: reason != nil)"))
        #expect(safety.contains("PrimaryButtonStyle(kind: .lime(if: ContactRulesS50.canSend(text))"))
        #expect(safety.contains("PrimaryButtonStyle(kind: .lime(if: year != nil)"))
        #expect(share.contains("kind: .lime(if: ready)") && !share.contains(".disabled(!ready).opacity(ready ? 1 : 0.45)"))
        // 動かす ための 名前は のこす(UI テスト ・ 見本どり)
        for id in ["\"report.send\"", "\"report.note\"", "\"report.reason.\\(r.rawValue)\""] { #expect(report.contains(id), "\(id)") }
        for id in ["\"contact.send\"", "\"contact.body\"", "\"contact.kind.\\(k.rawValue)\"", "\"age.next\"", "\"age.year\"", "\"blocked.empty\""] { #expect(safety.contains(id), "\(id)") }
    }
}

// MARK: - シートの 頭 ・ とじる ・ 形

struct Stage66SheetFamilyTests {
    @Test("通報 ・ 問い合わせ ・ 退会の シートは 部品の 頭(LTSheetHeader)と 形(.ltSheet)・ 自前の × を 持たない")
    func sheetsUseParts() {
        for f in ["Profile/Views/ReportSheet.swift", "Settings/AccountDeletionView.swift"] {
            guard let s = Stage66Source.code(f) else { continue }
            #expect(s.contains("LTSheetHeader("), "\(f)")
            #expect(s.contains(".ltSheet("), "\(f)")
            #expect(!s.contains("Image(systemName: \"xmark\")"), "\(f) に 自前の ×")
            #expect(!s.contains(".sheetFitsContent("), "\(f)")
        }
        guard let safety = Stage66Source.code("Settings/SafetyS50.swift") else { return }
        #expect(safety.contains("LTSheetHeader(title: LTCopy.s50ContactTitle, subtitle: LTCopy.s50ContactLead)"))
        #expect(!safety.contains("Image(systemName: \"xmark\")"))
        #expect(safety.contains("LTCloseButton { onClose() }"))
    }

    @Test("退会の シート:地は シートの 1色(material に しない)・ 赤は LTColor.danger ・ 字は 入口から ・ 決めうちの offset なし")
    func deletionSheetTokens() {
        guard let s = Stage66Source.code("Settings/AccountDeletionView.swift") else { return }
        #expect(!s.contains("Material"))
        #expect(!s.contains("Color(hex"))
        #expect(!s.contains(".system(size:"))
        #expect(!s.contains(".offset("))
        #expect(s.contains("private static let red = LTColor.danger"))
        #expect(s.contains("PrimaryButton(title: String(localized: \"やめる\"), kind: .gray)"))
        // 長押しの 仕組みは 変えない(1.5秒 ・ 読み上げは 2段の 確認)
        #expect(AccountDeletionView.holdDuration == 1.5)
        #expect(s.contains(".accessibilityAction { confirmStep = 1 }"))
        #expect(s.contains("try await delete(modelContext, revokeFailedOnce)"))
    }

    @Test("フォロワー ・ 公開の 写真の とじるは 部品(自前の × の 丸を 持たない)")
    func publicViewsClose() {
        guard let s = Stage66Source.code("Today/Public/PublicViewsS47.swift") else { return }
        #expect(s.components(separatedBy: "LTCloseButton {").count - 1 >= 2)
        #expect(!s.contains("Image(systemName: \"xmark\")"))
    }
}

// MARK: - QR を 読む

struct Stage66ScanTests {
    @Test("QR を 読む:下の 字は 12pt 以上 ・ 写真の 上の ink2 ・ カメラが 使えない 時の とじるは 部品(読み上げの 名前つき)・ 主ボタンは PrimaryButton")
    func scannerTokens() {
        guard let s = Stage66Source.code("Today/FriendQRScanView.swift") else { return }
        #expect(!s.contains("Typo.ui(700, 11)") && !s.contains("Typo.ui(500, 12)"))
        #expect(s.contains("LTColor.ink2OnPhoto"))
        #expect(s.contains("HStack { LTCloseButton(style: .glass) { dismiss() }; Spacer() }"))
        #expect(s.contains("PrimaryButton(title: String(localized: \"設定をひらく\"))"))
        #expect(!s.contains("func bigButton("))                                  // 使って いない 部品は 消した
    }
}

// MARK: - 空 ・ 読みこみ ・ 失敗

struct Stage66StatesTests {
    @Test("ブロックした人:空 = LTEmpty ・ 読みこみ = LTLoading ・ 失敗 = LTErrorRow ・ 行 = PersonRow(古い 丸を 使わない)")
    func blockedListStates() {
        #expect(BlockedListRulesS50.separatorInset == BlockedListRulesS50.rowPadding + PersonRowRules.avatarSize + LTSpacing.m)
        guard let s = Stage66Source.code("Settings/SafetyS50.swift") else { return }
        #expect(s.contains("LTEmpty(text: LTCopy.s50BlockedEmpty"))
        #expect(s.contains("LTErrorRow(title: LTCopy.s50BlockedLoadFailed)"))
        #expect(s.contains("LTLoading(rows: 2"))
        #expect(s.contains("PersonRow(name: row.shownName"))
        #expect(s.contains("PersonRowActionLabel(title: LTCopy.s50BlockedUnblock, kind: .gray"))
        #expect(!s.contains("AvatarViewV147("))
        #expect(!s.contains("ProgressView().tint(LTColor.ink2)"))
    }

    @Test("相手の プロフィールが 読めない 時は アプリ 共通の 失敗の 行 ・ 共通の 友だちは 上の 札と 同じ 左")
    func friendProfileStates() {
        guard let s = Stage66Source.code("Today/V147/FriendProfileV147.swift") else { return }
        #expect(s.contains("LTErrorRow { loadFailed = false; attempt += 1 }"))
        #expect(!s.contains("PressScaleV147"))
        #expect(s.contains("MutualFriendsV152(faces: p.mutual).frame(maxWidth: .infinity, alignment: .leading)"))
    }
}

// MARK: - ストーリー:左右の スワイプで 前 / 次の 人

struct Stage66StorySwipeTests {
    let w: CGFloat = 390

    @Test("最初に 動いた 向きで 横 / 縦を 分ける")
    func axis() {
        #expect(StorySwipeRulesS66.axis(CGSize(width: -30, height: 8)) == .horizontal)
        #expect(StorySwipeRulesS66.axis(CGSize(width: 20, height: -5)) == .horizontal)
        #expect(StorySwipeRulesS66.axis(CGSize(width: 6, height: 40)) == .vertical)
        #expect(StorySwipeRulesS66.axis(CGSize(width: 16, height: 16)) == .vertical)      // 同じ なら 縦(引いて とじる を 先に)
    }

    @Test("指に ついて いく。行き先が ない 向きは 重く(0.3 倍)")
    func follow() {
        #expect(StorySwipeRulesS66.follow(-100, hasPrev: true, hasNext: true) == -100)
        #expect(StorySwipeRulesS66.follow(100, hasPrev: false, hasNext: true) == 30)
        #expect(StorySwipeRulesS66.follow(-100, hasPrev: true, hasNext: false) == -30)
        #expect(StorySwipeRulesS66.follow(100, hasPrev: true, hasNext: false) == 100)
    }

    @Test("左へ = 次の 人 ・ 右へ = 前の 人 ・ 最後の 人で 左へ = とじる ・ 最初の 人で 右へ = とどまる")
    func outcome() {
        // 幅の 22% より 動かした
        #expect(StorySwipeRulesS66.outcome(dx: -120, predicted: -160, width: w, hasPrev: true, hasNext: true) == .next)
        #expect(StorySwipeRulesS66.outcome(dx: 120, predicted: 160, width: w, hasPrev: true, hasNext: true) == .back)
        #expect(StorySwipeRulesS66.outcome(dx: -120, predicted: -160, width: w, hasPrev: true, hasNext: false) == .close)
        #expect(StorySwipeRulesS66.outcome(dx: 120, predicted: 160, width: w, hasPrev: false, hasNext: true) == .stay)
        // 少し だけ → とどまる。少しでも 強く はじいた → めくる
        #expect(StorySwipeRulesS66.outcome(dx: -40, predicted: -60, width: w, hasPrev: true, hasNext: true) == .stay)
        #expect(StorySwipeRulesS66.outcome(dx: -40, predicted: -260, width: w, hasPrev: true, hasNext: true) == .next)
        // 遠く まで 動かしても 最後に 反対へ もどした → とどまる
        #expect(StorySwipeRulesS66.outcome(dx: -150, predicted: 40, width: w, hasPrev: true, hasNext: true) == .stay)
        // 幅が 0 ・ 動いて いない → とどまる
        #expect(StorySwipeRulesS66.outcome(dx: -150, predicted: -200, width: 0, hasPrev: true, hasNext: true) == .stay)
        #expect(StorySwipeRulesS66.outcome(dx: 0, predicted: 0, width: w, hasPrev: true, hasNext: true) == .stay)
    }

    @Test("ストーリー:横の めくりは タップ ・ 自動と 同じ 1つの 道 ・ 視差効果を減らす では うすく 切りかえる ・ 生の ばね なし")
    func storySource() {
        guard let s = Stage66Source.code("Today/V134/StoryV134.swift") else { return }
        #expect(s.contains("StorySwipeRulesS66.outcome("))
        #expect(s.contains(".transition(personTransition)"))
        #expect(s.contains("if reduceMotion { return .asymmetric(insertion: .opacity"))
        #expect(s.contains("StoryPageLeavingS66(leaving: true)"))              // 出て いく 板は 読み上げ ・ タップから すぐ はずす
        #expect(s.contains("else if person + 1 < people.count { turnPerson(by: 1) }"))
        #expect(s.contains("else if person > 0 { turnPerson(by: -1) }"))
        #expect(!s.contains(".spring(response:"))
        #expect(s.contains("LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion)"))
        // 段階50 の「…」・ 段階56 の 鍵の 板は のこす
        #expect(s.contains("\"story.menu\""))
        #expect(s.contains("p.lockedPlate ?? PostV134.lockedImage(id: p.id, img)"))
    }
}

// MARK: - 招待リンクで 友だちに なった 画面

struct Stage66InviteLinkTests {
    @Test("自分の 丸は プロフィールの 名前 → 無ければ はじめの 設定の 名前(空の 丸に しない)")
    func myName() {
        #expect(InviteLinkRulesS66.myName(profile: "たつき", stored: "シム") == "たつき")
        #expect(InviteLinkRulesS66.myName(profile: nil, stored: "シム") == "シム")
        #expect(InviteLinkRulesS66.myName(profile: "  ", stored: " シム ") == "シム")
        #expect(InviteLinkRulesS66.myName(profile: nil, stored: "") == "")
        #expect(LTAvatar(name: InviteLinkRulesS66.myName(profile: nil, stored: "シム"), id: "me").initial == "シ")
    }
}
