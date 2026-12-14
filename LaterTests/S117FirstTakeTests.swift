import Testing
import Foundation
import CoreGraphics
@testable import Later_再度

/// S117F:Lattag の 合言葉「First Take」(1回きり ・ 撮りなおしなし ・ あしたの 9:00 に ひらく)を 大事な 場面に 通す。
/// サインイン → 撮る(はじめての 1回 ・ シャッターの 下の 1行)→ 撮った 紙 → 9:00 の 通知 → 友だちに 届く → シェア ・ 使いかた
@MainActor
struct S117FirstTakeTests {
    private static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
    private static func code(_ src: String) -> String {
        src.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map(Stage03aSource.codePart).joined(separator: "\n")
    }
    private static func hasJapanese(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }

    @Test("撮影:シャッターの 下の 1行は「撮りなおしなし」(英語 No retakes ・ わかち書き なし)")
    func shutterHint() {
        #expect(LTCopy.raw("capture.hint.photo", english: false) == "長押しで撮る・撮り直しなし")
        #expect(LTCopy.raw("capture.hint.photo", english: true) == "Hold to shoot · No retakes")
        #expect(ShutterRules.idleHint(mode: .photo, left: 1) == LTCopy.captureHintPhoto)
        #expect(ShutterRules.idleHint(mode: .photo, left: 0) == LTCopy.captureHintDone)          // 撮りきった 日は「今日は、ここまで」の まま
    }

    @Test("撮影:はじめての First Take. は 1回 だけ ・ のこり 0 の 日は 出さない ・ 出て いる 時間の 順")
    func cameraIntro() {
        #expect(CaptureFirstTakeIntroS117.shows(seen: false, left: 3))
        #expect(!CaptureFirstTakeIntroS117.shows(seen: true, left: 3))
        #expect(!CaptureFirstTakeIntroS117.shows(seen: false, left: 0))
        let R = CaptureFirstTakeIntroS117.Rules.self
        #expect(R.writeDelay < R.inkDelay && R.inkDelay < R.dotDelay && R.dotDelay < R.lineDelay && R.lineDelay + 1 < R.hold)
        #expect(R.hold <= 4)                                                                       // 撮る じゃまを しない
        #expect(CaptureFirstTakeIntroS117.spoken.hasPrefix(OBFirstTakeS116.keyword))
        guard let src = Self.text("Camera/Services/CaptureScreenV21.swift") else { return }
        let c = Self.code(src)
        // ファインダーの 上 ・ 押せない ・ 押したら 消える ・ その 回は 音量の 案内を 出さない(はじめての 案内は 1回に 1つ)
        #expect(c.contains("firstTakeIntro\n") && c.contains(".allowsHitTesting(false)"))
        #expect(c.contains("if busy && showFirstTake"))
        #expect(c.contains("guard !volChipSeen, !firstTakeThisOpen else { return }"))
        #expect(c.contains("@AppStorage(CaptureFirstTakeIntroS117.seenKey)"))
        #expect(!c.contains("LattagWordmark"))
    }

    @Test("撮った 紙(ミルク色の チェキ):写真の 時は 下の 左に First Take.(紙の 上の 色)")
    func milkPrint() {
        guard let src = Self.text("Camera/Services/ShotLanding.swift") else { return }
        let c = Self.code(src)
        #expect(c.contains("OBFirstTakeS116(k: OBFirstTakeS116.k(capHeight: w * 0.055), ink: LTColor.paperInk, dotInk: LTColor.limeLo)"))
    }

    @Test("合言葉の 部品:大文字の 高さで 大きさを 決められる ・ ベースラインは 箱の 下の 近く ・ 色を 変えられる")
    func lockupMetrics() {
        let g = OBFirstTakeS116.Glyphs.shared
        #expect(g.capHeight > 20 && g.baseline > g.capHeight && g.baseline < g.bounds.height)
        let k = OBFirstTakeS116.k(capHeight: 10)
        #expect(abs(g.capHeight * k - 10) < 0.001)
        let L = FirstTakeLockupS117.Rules.self
        #expect(L.wordmarkCap < L.wordmarkBaseline && L.wordmarkBaseline < 1)
        guard let roll = Self.text("Onboarding/V64/OnboardingS114Roll.swift") else { return }
        #expect(roll.contains("var ink: Color = LTColor.ink") && roll.contains("var dotInk: Color = LTColor.lime"))
    }

    @Test("シェアカード:3つ とも 下の 行は Lattag First Take.(明るい 紙は 濃い ライムの「.」)")
    func shareCard() {
        guard let src = Self.text("Today/V134/ShareInviteV134.swift") else { return }
        let c = Self.code(src)
        #expect(c.components(separatedBy: "FirstTakeLockupS117(").count - 1 == 3)
        #expect(c.contains("FirstTakeLockupS117(height: 16, ink: Color(hex6: 0x0E0E10), dotInk: LTColor.limeLo)"))
        #expect(!c.contains("Image(\"LattagWordmark\")"))                                         // 字の 絵は ロックアップの 中 だけ
    }

    @Test("プロフィールの 数 ・ Memories ・ ひらく 画面:S118M で First Take は その日の 最初の 1枚 だけ → ほかは「写真」")
    func profileMemoriesReveal() {
        #expect(LTCopy.raw("s57_stat.shots", english: false) == "撮った")
        #expect(LTCopy.raw("s57_stat.shots", english: true) == "Shots")
        #expect(CoverRulesV161.myStats(shots: 3, waitedHours: 1).first?.label == LTCopy.s57StatShots)
        #expect(LTCopy.raw("s104_memories.forever", english: false) == "あなたの写真は、ずっとここに残ります")
        #expect(LTCopy.raw("s54_reveal.allDone", english: false) == "昨日の写真は、これで全部")
    }

    @Test("9:00 の 通知:昨日の First Take が 開いた(S118M ・ 3枚とは 言わない)")
    func morningNotification() throws {
        guard Stage03aSource.available,
              let data = try? Data(contentsOf: Stage03aSource.root.appendingPathComponent("Localizable.xcstrings")),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = obj["strings"] as? [String: Any],
              let entry = strings[NotifScheduleV170.morningBodyKey] as? [String: Any],
              let loc = entry["localizations"] as? [String: Any] else { return }
        func value(_ lang: String) -> String { (((loc[lang] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String) ?? "" }
        #expect(value("ja") == "9:00になりました。昨日のFirst Takeが開きました。")
        #expect(value("en") == "It's 9:00. Yesterday's First Take is open.")
        #expect(!value("ja").contains("3枚"))
    }

    @Test("ことば:友だちに 届く 通知 ・ 0人の Home ・ 使いかた ・ 招待ページ(英語は 日本語なし)")
    func copy() {
        #expect(LTCopy.raw("push.f.post", english: false) == "写真を投稿しました")                    // S118M:First Take の 時 だけ push.f.postFirstTake
        #expect(LTCopy.raw("push.f.postFirstTake", english: false) == "First Takeを投稿しました")
        #expect(LTCopy.raw("s116_zero.sub", english: false).contains("First Take") && LTCopy.raw("s116_zero.sub", english: false).contains("9:00"))
        #expect(LTCopy.raw("invite.page.about", english: false).contains("First Take") && LTCopy.raw("invite.page.about", english: false).contains("見ずに"))
        #expect(LTCopy.raw("s117_invite.ogDesc", english: false).hasPrefix("First Take."))
        for k in ["s117_take.introLine", "s117_faq.q", "s117_faq.a", "s117_invite.ogDesc", "capture.hint.photo", "s116_zero.sub", "push.f.post", "push.f.postVideo", "invite.page.about"] {
            let en = LTCopy.raw(k, english: true)
            #expect(en != k && !Self.hasJapanese(en), "\(k): \(en)")
        }
        // 1行 まで(説明は 長く しない)
        #expect(LTCopy.raw("s117_take.introLine", english: false).count <= 18)
        // 使いかたの いちばん 上は First Take
        #expect(HelpRulesV143.faq.first?.q == LTCopy.s117FaqQ)
        #expect(LTCopy.s117FaqA.contains("撮り直し") || LTCopy.s117FaqA.contains("retakes"))
    }
}
