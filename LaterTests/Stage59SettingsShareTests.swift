import Testing
import SwiftUI
import Photos
@testable import Later_再度

// 段階59(3-E + 4-D の 進みバー):設定 ・ 共有 ・ はじめて ・ ウィジェット。

enum Stage59Source {
    static func text(_ rel: String) -> String? { Stage53Source.text(rel) }
    /// コメントを のぞいた 行
    static func code(_ rel: String) -> String? {
        guard let t = text(rel) else { return nil }
        return t.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.joined(separator: "\n")
    }
}

@MainActor
struct Stage59ShareTargetTests {
    @Test("共有先は ShareTarget 1つ。緑は LINE だけ")
    func onlyLineIsGreen() {
        #expect(ShareTarget.line.tint == LTColor.lineV172)
        for t in ShareTarget.allCases where t != .line {
            #expect(t.tint != LTColor.lineV172, "\(t) が 緑")
            #expect(t.hasRim)
        }
        for t in ShareTarget.allCases { #expect(!t.title.isEmpty && !t.systemImage.isEmpty) }
    }

    @Test("QR の 下の 列 ・ よぶシート ・ はじめての 友だちの 段が 同じ 部品を 使う(生の 緑を 持たない)")
    func screensUseShareTarget() {
        guard let qr = Stage59Source.code("Today/V64/SelfQRChekiV92View.swift"),
              let invite = Stage59Source.code("Today/V134/InviteCardSheetV136.swift"),
              let onb = Stage59Source.code("Onboarding/V64/OnboardingV64View.swift") else { return }
        #expect(qr.contains("ShareTargetButton("))
        #expect(!qr.contains("06C755") && !qr.contains("34C759"), "QR に 生の 緑が のこる")
        #expect(invite.contains("ShareTargetRow(target: .line"))
        #expect(!invite.contains("lineMark"))
        #expect(onb.contains("ShareTargetRow(target: .contacts"))
    }

    @Test("QR の コピーは 結果の success だけ(押した tick を 重ねない ・ 40ms で 消えない)")
    func copyPlaysSuccessOnly() {
        guard let qr = Stage59Source.code("Today/V64/SelfQRChekiV92View.swift") else { return }
        #expect(qr.contains("action(.copy, haptic: nil)"))
        #expect(!qr.contains("Haptics.play(.tick); a()"))
    }
}

struct Stage59WidgetOfferTests {
    private func defaults() -> UserDefaults {
        let name = "stage59.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test("最初の 1枚を 撮って Home に もどった 時に 1回 だけ")
    func offerOnceAfterFirstShot() {
        let d = defaults()
        #expect(!WidgetOfferRulesS59.shouldOffer(covered: false, defaults: d))     // まだ 撮って いない
        WidgetOfferRulesS59.noteShot(defaults: d)
        #expect(!WidgetOfferRulesS59.shouldOffer(covered: true, defaults: d))      // 撮影の 画面の 上では 出さない
        #expect(WidgetOfferRulesS59.shouldOffer(covered: false, defaults: d))
        WidgetOfferRulesS59.markOffered(defaults: d)
        #expect(!WidgetOfferRulesS59.shouldOffer(covered: false, defaults: d))
        WidgetOfferRulesS59.noteShot(defaults: d)                                    // 2枚目では もう 出さない
        #expect(!WidgetOfferRulesS59.shouldOffer(covered: false, defaults: d))
    }

    @Test("前に 案内を 見た 人には 出さない")
    func seenBefore() {
        let d = defaults()
        d.set(true, forKey: WidgetGuideV96.seenKey)
        WidgetOfferRulesS59.noteShot(defaults: d)
        #expect(!WidgetOfferRulesS59.shouldOffer(covered: false, defaults: d))
    }

    @Test("設定に ウィジェットの 行(通知の 下)・ Home が 案内を 出す")
    func entries() {
        guard let settings = Stage59Source.code("Today/V134/SettingsV143.swift"),
              let host = Stage59Source.code("Today/V64/HomeV64Host.swift") else { return }
        let notif = settings.range(of: "row(LTCopy.s59NotifTitle")
        let widget = settings.range(of: "row(LTCopy.s59SettingsWidget")
        #expect(notif != nil && widget != nil)
        if let notif, let widget { #expect(notif.lowerBound < widget.lowerBound) }
        #expect(settings.contains("WidgetGuideV96Sheet(firstTime: false)"))
        #expect(host.contains("WidgetOfferRulesS59.noteShot()") && host.contains("WidgetGuideV96Sheet(firstTime: true)"))
    }

    @Test("ウィジェットの 名前と 説明は 日本語の 名詞 +「〜が見られる」")
    func names() {
        #expect(WidgetChoice.friend.title == LTCopy.s59WidgetFriend)
        #expect(!LTCopy.s59WidgetFriend.contains("Friend"))
        for c in WidgetChoice.allCases where c != .lens { #expect(c.desc.hasSuffix("見られる")) }
        guard let mid = Stage59Source.code("LaterWidget/LattagWidgetsMid.swift"), let lock = Stage59Source.code("LaterWidget/LattagWidgetsLock.swift") else { return }
        #expect(!mid.contains("\"Lattagボード\"") && !mid.contains("\"Friends\").description"))
        #expect(!lock.contains("\"1行\"") && !lock.contains("時計の上\")"))
    }
}

struct Stage59WidgetInkTests {
    @Test("9:00まで ウィジェットは ライムの 地に 黒い 字(白 → 灰の グラデを やめた)")
    func until9IsInk() throws {
        #expect(LattagUntil9View.ink == LTColor.limeInk)
        guard let small = Stage59Source.text("LaterWidget/LattagWidgetsSmall.swift") else { return }
        let start = try #require(small.range(of: "struct LattagUntil9View"))
        let end = try #require(small.range(of: "// MARK: S3"))
        let body = String(small[start.lowerBound..<end.lowerBound]).components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.joined(separator: "\n")
        #expect(!body.contains("LinearGradient"))
        #expect(!body.contains(".foregroundStyle(.white"))
    }

    @Test("Live Activity:札は 日本語 ・ 白。ライムは 撮る と ラストコール だけ")
    func liveActivityLime() {
        guard let live = Stage59Source.code("LaterWidget/LattagLiveViews.swift") else { return }
        #expect(!live.contains("\"LIVE\"") && !live.contains("\"LAST CALL\"") && !live.contains("\"OPENING\"") && !live.contains("● LIVE"))
        #expect(!live.contains("Text(\"\\(max(0, 3 - s.shotsTaken))枚\").foregroundColor(WColor.lime)"))
        #expect(!live.contains(".tint(WColor.lime)"))
        #expect(!live.contains("shadow(color: WColor.lime"))
    }
}

@MainActor
struct Stage59NotifSettingsTests {
    @Test("通知の カード:題は「通知」・ オフは「通知がオフです」+ 9:00 と 申請")
    func card() {
        let unset = NotifSettingsRulesS59.card(.unset)
        #expect(unset.title == "通知がオフです" && unset.body == "9:00と、友だちの申請を知らせます" && unset.primary)
        #expect(NotifSettingsRulesS59.card(.off).primary)
        #expect(!NotifSettingsRulesS59.card(.on).primary)            // テスト通知は 灰
        #expect(LTCopy.s59NotifTitle == "通知")
        guard let src = Stage59Source.code("Today/V64/NotificationsV111.swift") else { return }
        #expect(src.contains("LTSheetHeader(title: LTCopy.s59NotifTitle"))
        #expect(!src.contains("Text(\"お知らせ\")"))
        #expect(!src.contains("perm == .unset ? PopColor.pink"))                    // ベルの 丸に ピンクを 使わない
    }
}

@MainActor
struct Stage59SettingsTests {
    @Test("設定:いちばん 上に 自分の 行 ・ とじるは 部品 ・ 段階50 の 行(問い合わせ ・ ブロック ・ 退会)を 守る")
    func settingsRows() {
        guard let src = Stage59Source.code("Today/V134/SettingsV143.swift") else { return }
        #expect(src.contains("meRow") && src.contains("settings.me"))
        #expect(src.contains("LTCloseButton"))
        #expect(!src.contains("Image(systemName: \"xmark\")"))
        #expect(src.contains("settings.contact") && src.contains("settings.blocked") && src.contains("AccountDeletionView("))
        #expect(src.contains("exclamationmark.circle"))                               // つなぎなおしは 注意の 印
        #expect(!src.contains("regenNote"))                                            // 知らせは 共通の トースト
        #expect(!src.contains("cornerRadius: 22"))
        // 自分の 行は つなぎなおしの 下 ・ 振動の 上
        if let me = src.range(of: "group { meRow }"), let haptics = src.range(of: "settings.haptics"), let reconnect = src.range(of: "settings.appleReconnect") {
            #expect(reconnect.lowerBound < me.lowerBound && me.lowerBound < haptics.lowerBound)
        }
    }

    @Test("振動の 説明は 1行に 入る 短い 文")
    func hapticsLine() {
        #expect(LTCopy.s59SettingsHapticsSub.count <= 10)
        #expect(LTCopy.s59SettingsLogoutBody == "またサインインすれば、同じアカウントにもどれます")
    }
}

@MainActor
struct Stage59ShareCardTests {
    @Test("写真が ない 間は 書き出さない(黒い 箱を のせない)")
    func noPhotoNoExport() {
        #expect(!ShareCardRulesS59.canExport(image: nil))
        #expect(ShareCardRulesS59.canExport(image: UIImage()))
    }

    @Test("保存は 許可を 見る(断られた 時に「保存しました」と 言わない)")
    func saveChecksPermission() {
        #expect(PhotoSaveS59.allowed(.authorized) && PhotoSaveS59.allowed(.limited))
        #expect(!PhotoSaveS59.allowed(.denied) && !PhotoSaveS59.allowed(.restricted))
        guard let src = Stage59Source.code("Today/V134/ShareInviteV134.swift") else { return }
        #expect(!src.contains("UIImageWriteToSavedPhotosAlbum"))
        #expect(src.contains("case .denied") && src.contains("case .failed"))
        #expect(!src.contains("LTColor.lime, in: Capsule()"))                // ANSWER の 札は ライムに しない
        #expect(src.contains("ViewThatFits(in: .horizontal)"))               // SHOT / OPENED を 折らない
    }

    @Test("自前の トーストを 持たない(共通の LTToastCenter)")
    func noOwnToasts() {
        for f in ["Today/V134/ShareInviteV134.swift", "Today/V64/SelfQRChekiV92View.swift", "Today/V64/WidgetOfferV104.swift", "Today/V64/NotificationsV111.swift"] {
            guard let src = Stage59Source.code(f) else { continue }
            #expect(!src.contains("@State private var toast: String?"), "\(f)")
            #expect(!src.contains("@State private var note: String?"), "\(f)")
        }
    }
}

struct Stage59IconPickerTests {
    @Test("ピンチの 大きさは 1〜3 倍")
    func zoomClamp() {
        #expect(IconPickerRulesS59.zoom(base: 1, scale: 0.5) == 1)
        #expect(IconPickerRulesS59.zoom(base: 2, scale: 1.25) == 2.5)
        #expect(IconPickerRulesS59.zoom(base: 2.5, scale: 2) == 3)
    }

    @Test("最近の 写真は 絵が ある 物と 鍵 だけ(空の 四角を 並べない)")
    func shownTiles() {
        let items: [(id: String, image: Int?, label: String?, locked: Bool)] = [
            (id: "a", image: 1, label: nil, locked: false), (id: "b", image: nil, label: nil, locked: false), (id: "c", image: nil, label: "9:00にひらく", locked: true),
        ]
        #expect(IconPickerRulesS59.shown(items).map(\.id) == ["a", "c"])
    }

    @Test("消すは 撮る ・ ライブラリと 別の 段(赤い 字)")
    func removeSeparate() {
        guard let src = Stage59Source.code("Today/V64/IconPickerV81Sheet.swift") else { return }
        #expect(src.contains("icon.remove"))
        #expect(!src.contains("red: true"))
        #expect(!src.contains("Slider("))
    }
}

struct Stage59OnboardingTests {
    @Test("進みの 部品は 1つ:名前 → はじめる の 6段を 通しで 数える")
    func progress() {
        #expect(OBProgressRulesS59.total == 6)
        #expect(OBProgressRulesS59.filled(.signin) == nil)
        #expect(OBProgressRulesS59.filled(.name) == 1 && OBProgressRulesS59.filled(.nt) == 5 && OBProgressRulesS59.filled(.go) == 6)
        guard let view = Stage59Source.code("Onboarding/V64/OnboardingV64View.swift") else { return }
        #expect(!view.contains("pageMark("))
        #expect(!view.contains("\" / 05\""))
        #expect(view.contains("OBProgressV134(filled: n"))
    }

    @Test("タグは 3つ ちょうど。数は 先に 出す")
    func tags() {
        #expect(OnboardingTagRulesS59.needed == 3)
        #expect(OnboardingTagRulesS59.ready(3) && !OnboardingTagRulesS59.ready(2))
        guard let view = Stage59Source.code("Onboarding/V64/OnboardingV64View.swift") else { return }
        #expect(view.contains("tagCounter") && view.contains(".numericText("))
    }

    @Test("通知の 段は 見本を チェキに 重ねない ・ 9:00 は 1回")
    func notificationStep() {
        guard let view = Stage59Source.code("Onboarding/V64/OnboardingV64View.swift"),
              let parts = Stage59Source.code("Onboarding/V64/OnboardingV143Parts.swift") else { return }
        #expect(!view.contains("OBLayout.lockNoticeTop"))
        #expect(!parts.contains("Text(\"9:00\").font(LTFont.display(64))"))
        #expect(LTCopy.s59OnbNtHeading.components(separatedBy: "9:00").count == 2)
    }

    @Test("見出しの 字に ライムを 使わない ・ 友だちの 段は「友だちをよぶ」")
    func headings() {
        #expect(LTCopy.s59OnbFrHeading == LTCopy.inviteSheetTitle)
        guard let parts = Stage59Source.code("Onboarding/V64/OnboardingV64Parts.swift") else { return }
        #expect(!parts.contains("foregroundColor(p.1 ? OB.accent"))
    }

    @Test("呼ばれない 質問 ・ 理由の 画面は 消した")
    func deadStepsRemoved() {
        guard let steps = Stage59Source.code("Onboarding/V64/OnboardingV134Steps.swift") else { return }
        #expect(!steps.contains("struct OBQuestionV134") && !steps.contains("struct OBWhyV134"))
    }
}

struct Stage59CopyTests {
    @Test("段階59 の 文に わかち書き(日本語の 間の 空白)を 入れない")
    func noSpacedJapanese() throws {
        guard let text = Stage59Source.text("lattag-server/src/copy.ja.json") else { return }
        let data = try #require(text.data(using: .utf8))
        let table = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let jp = "[\\p{Hiragana}\\p{Katakana}\\p{Han}ー]"
        let re = try NSRegularExpression(pattern: "\(jp) +\(jp)")
        for (k, v) in table where k.hasPrefix("s59_") {
            guard let s = v as? String else { continue }
            #expect(re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) == nil, "\(k): \(s)")
            for w in ["なかま", "リクエスト", "こま", "現像"] { #expect(!s.contains(w), "\(k): \(w)") }
        }
    }
}
