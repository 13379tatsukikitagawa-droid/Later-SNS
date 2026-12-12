import Testing
import Foundation
import CoreGraphics
@testable import Later_再度

// 段階14:撮影の 手ごたえと 許可(F-C-04 ・ F-C-05 ・ F-C-06 ・ F-C-08 ・ F-C-09 ・ F-Z-11)。
// ソースを 読む テストは、ソースが 手元に ある 時だけ 見る(Stage03aFixesTests と 同じ やり方)。

private enum Stage14Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

// MARK: F-C-08 シャッターの 長押しの 振動

@MainActor
struct Stage14ShutterHapticsTests {
    @Test("目もりの振動は等間隔(約170msごとのclick)・完成の瞬間には鳴らさない")
    func clicksAreEvenlySpaced() {
        let times = ShutterRules.clickTimes
        #expect(times.count == 5)
        #expect(times.allSatisfy { $0 < ShutterRules.photoHold })
        let gaps = zip(times.dropFirst(), times).map { $0 - $1 }
        #expect(gaps.allSatisfy { abs($0 - ShutterRules.clickInterval) < 0.0001 })
        #expect(abs((times.first ?? 0) - ShutterRules.clickInterval) < 0.0001)
        // 全体の 40ms の 間引きより ずっと 長い 間かく(後半で 抜けない)
        #expect(ShutterRules.clickInterval > 0.04 * 3)
    }

    @Test("16msのループで進めても、1回に2つ以上ふえない(2つ目が間引きで消えない)")
    func neverTwoClicksInOneFrame() {
        var last = 0
        var t = 0.0
        while t <= ShutterRules.photoHold + 0.05 {
            let n = ShutterRules.clickBeats(elapsed: t)
            #expect(n - last <= 1)
            #expect(n >= last)
            last = n
            t += 0.016
        }
        #expect(last == ShutterRules.clickTimes.count)
    }
}

// MARK: F-C-09 ピントの ぼかし

@MainActor
struct Stage14FocusHazeTests {
    @Test("ピントのぼかしは不透明度だけ(p=0とp=1で0・p=0.3でいちばん濃い)")
    func hazeOpacityShape() {
        #expect(FocusPullRules.hazeOpacity(progress: 0) == 0)
        #expect(FocusPullRules.hazeOpacity(progress: 1) == 0)
        #expect(abs(FocusPullRules.hazeOpacity(progress: 0.3) - FocusPullRules.hazePeak) < 0.001)
        for p in stride(from: 0.0, through: 1.0, by: 0.05) {
            let o = FocusPullRules.hazeOpacity(progress: p)
            #expect(o >= 0 && o <= FocusPullRules.hazePeak + 0.0001)
        }
    }

    @Test("撮影画面の本体は進みを読まない・ぼかしの半径を進みで変えない")
    func blurRadiusDoesNotFollowProgress() throws {
        guard let src = Stage14Source.text("Camera/Services/CaptureScreenV21.swift") else { return }
        #expect(!src.contains("gesture.progress"), "本体で 進みを 読むと、16msごとに 撮影画面 全体が 描きなおされる")
        #expect(!src.contains("holdBlur"))
        for line in src.split(separator: "\n") where line.contains(".blur(radius:") {
            #expect(!line.contains("progress"), "ぼかしの 半径を 進みで 変えて いる:\(line)")
        }
    }
}

// MARK: F-C-06 #設定の 候補

@MainActor
struct Stage14TagCandidateTests {
    @Test("SE(キーボードが出た高さ)でも候補が1段以上出る")
    func seShowsAtLeastOneRow() {
        // SE:667 − 上 20 − キーボード 約260 − 下の すき間 6 ≒ 381(段階49:撮る ボタンは 書く 箱の 中)
        for h in stride(from: 200.0, through: 330.0, by: 10.0) {
            #expect(TagLayoutRules.plan(forHeight: h, hasTags: false).rows >= 1)
            #expect(TagLayoutRules.plan(forHeight: h, hasTags: true).rows >= 1)
        }
        let se = TagLayoutRules.plan(forHeight: 381, hasTags: false)
        #expect(se.rows == 1 && se.compactQuestion && se.showsDate)
        #expect(TagLayoutRules.needed(rows: 1, hasTags: false, compactQuestion: true) <= 381)
        #expect(TagLayoutRules.needed(rows: 1, hasTags: true, compactQuestion: true) <= 381)     // タグを えらんでも 1段 入る
        // 広い 画面は 今の まま(3段 ・ お題 2行 ・ 日付あり)
        #expect(TagLayoutRules.plan(forHeight: 700, hasTags: false) == TagLayoutRules.Plan(rows: 3))
    }

    @Test("候補は「#」なしにそろえる")
    func candidatesHaveNoHash() {
        #expect(TagCandidateRules.label("朝") == "朝")
        #expect(TagCandidateRules.label("#朝") == "朝")
        #expect(TagCandidateRules.label("＃エモい") == "エモい")
        for row in TagWords.threeRows(shuffle: { $0 }) {
            for w in row { #expect(!TagCandidateRules.label(w).hasPrefix("#")) }
        }
    }

    @Test("VoiceOverか視差効果を減らすの時は流さない")
    func stopsFlowingForAccessibility() {
        #expect(TagCandidateRules.flows(voiceOver: false, reduceMotion: false))
        #expect(!TagCandidateRules.flows(voiceOver: true, reduceMotion: false))
        #expect(!TagCandidateRules.flows(voiceOver: false, reduceMotion: true))
        #expect(MarqueeMath.frameInterval == 1.0 / 30)
    }

    @Test("候補の段はUIScreenで高さを計算しない")
    func noUIScreenInTagScreen() {
        guard let src = Stage14Source.text("Camera/Views/TagScreenV134.swift") else { return }
        #expect(!src.contains("UIScreen.main"))
    }
}

// MARK: F-C-04 撮った 直後の 待ち

@MainActor
struct Stage14RevealWaitTests {
    @Test("電波がない時は8秒待たない")
    func offlineDoesNotWait() {
        #expect(RevealPrepRules.waitStep(online: false, saveOK: true, onServer: false, elapsed: 0.1) == .offlineNow)
        // 端末の 保存の 結果が まだ:「準備中」に しない(待つ ・ 8秒で 見るだけ)
        #expect(RevealPrepRules.waitStep(online: false, saveOK: nil, onServer: false, elapsed: 0.1) == .wait)
        #expect(RevealPrepRules.waitStep(online: false, saveOK: nil, onServer: false, elapsed: LattagReveal.serverWait) == .saveUnknown)
        #expect(RevealPrepRules.waitStep(online: true, saveOK: nil, onServer: false, elapsed: 1) == .wait)
        #expect(RevealPrepRules.waitStep(online: true, saveOK: true, onServer: true, elapsed: 1) == .open)
        #expect(RevealPrepRules.waitStep(online: true, saveOK: false, onServer: false, elapsed: 0) == .saveFailed)
        #expect(RevealPrepRules.waitStep(online: true, saveOK: true, onServer: false, elapsed: LattagReveal.serverWait) == .timedOut)
        #expect(LattagReveal.imageTimeout == 5)
    }

    @Test("ひらけなかった1枚は、今日のフィルムのバーに「1枚、ひらく準備中」")
    func preparingCopy() {
        #expect(RevealPrepRules.title(0) == nil)
        #expect(RevealPrepRules.title(1) == "1枚、ひらく準備中")
        #expect(RevealPrepRules.sub(offline: true) == "電波がもどったらひらきます")
        #expect(RevealPrepRules.sub(offline: false) == "少ししたら、もう一度ひらきます")
        #expect(LattagReveal.offlineNote == "電波がもどったらひらきます")
        let s = HomeV134Rules.FilmStatus(title: "今日のフィルム 1/3", sub: "あしたの9:00にひらく", shortLabel: "", target: Date(), lensLocked: false, night: false)
        #expect(HomeV134Rules.filmAccessibilityLabel(s, waiting: 0, cause: .later, dropLine: nil, revealLine: RevealPrepRules.line(1, offline: true))
                == "今日のフィルム。1枚、ひらく準備中・電波がもどったらひらきます")
        // 送る 準備中が ある 時は そちらが 先
        #expect(HomeV134Rules.filmAccessibilityLabel(s, waiting: 1, cause: .offline, dropLine: nil, revealLine: RevealPrepRules.line(1, offline: true))
                == "今日のフィルム。1枚、送る準備中・電波がもどったら送ります")
    }

    @Test("「N枚、ひらく準備中」は本当の枚数")
    func preparingCountIsReal() {
        #expect(RevealPrepRules.preparingCount(owedHint: 2, hasOwedImage: false) == 2)
        #expect(RevealPrepRules.preparingCount(owedHint: 1, hasOwedImage: true) == 2)
        #expect(RevealPrepRules.preparingCount(owedHint: 0, hasOwedImage: false) == 1)
        #expect(RevealPrepRules.title(2) == "2枚、ひらく準備中")
    }

    @Test("画像のとりなおしと失敗のくり返しは上限で終わる")
    func retriesEnd() {
        let cal = Calendar(identifier: .gregorian)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(!RevealPrepRules.dropsOwed(tries: 0, openedAt: t0, now: t0, calendar: cal))
        #expect(!RevealPrepRules.dropsOwed(tries: RevealPrepRules.owedMaxTries - 1, openedAt: t0, now: t0, calendar: cal))
        #expect(RevealPrepRules.dropsOwed(tries: RevealPrepRules.owedMaxTries, openedAt: t0, now: t0, calendar: cal))
        #expect(RevealPrepRules.dropsOwed(tries: 0, openedAt: t0, now: t0.addingTimeInterval(86_400 * 1.5), calendar: cal))   // 日を またいだ
        #expect(RevealPrepRules.owedMaxTries == 6)
        let delays = (1...RevealPrepRules.owedMaxTries).map(RevealPrepRules.owedRetryDelay(afterTries:))
        #expect(delays.first == 5 && delays.allSatisfy { $0 <= 30 })
        #expect(delays.reduce(0, +) < 600)                                    // 署名つきの URL の 10分 より 前に 終わる
        #expect(RevealPrepRules.failedMaxTries == 3)
        // ソース:とりなおしの たびに 新しい URL ・ オフラインで トーストを 出さない
        if let src = Stage14Source.text("Today/TodayView.swift") {
            #expect(src.contains("LattagReveal.freshImageURL("))
            #expect(!src.contains("presentToast(LattagReveal.offlineNote)"))
        }
    }

    @Test("ひらく画像は既定の60秒ではなく5秒で打ち切る")
    func imageFetchHasShortTimeout() {
        guard let src = Stage14Source.text("Today/TodayView.swift") else { return }
        #expect(!src.contains("URLSession.shared.data(from: u)"))
        #expect(src.contains("LattagReveal.fetchImage("))
    }
}

// MARK: F-Z-11 許可の 文

@MainActor
struct Stage14PermissionCopyTests {
    private func localized(_ key: String) -> [String: String] {
        guard let src = Stage14Source.text("InfoPlist.xcstrings"),
              let json = try? JSONSerialization.jsonObject(with: Data(src.utf8)) as? [String: Any],
              let strings = json["strings"] as? [String: Any],
              let entry = strings[key] as? [String: Any],
              let locs = entry["localizations"] as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (lang, v) in locs {
            if let unit = (v as? [String: Any])?["stringUnit"] as? [String: Any], let value = unit["value"] as? String { out[lang] = value }
        }
        return out
    }

    private func hasJapanese(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }

    @Test("Info.plistの許可の文:カメラと写真は今の使い方・連絡先はjaとenがそろう")
    func permissionStrings() {
        guard Stage14Source.text("InfoPlist.xcstrings") != nil else { return }
        let camera = localized("NSCameraUsageDescription")
        #expect(camera["ja"] == "撮った1枚を、あしたの9:00に友だちとひらくためと、友だちのQRコードを読むためにカメラを使います。")
        #expect(camera["en"].map { !hasJapanese($0) && $0.contains("9:00") && $0.contains("QR") } == true)
        #expect(camera["ja"]?.contains("QR") == true)                                   // QR を 読む ときも カメラを 使う
        let photos = localized("NSPhotoLibraryUsageDescription")
        #expect(photos["ja"]?.contains("Trip") == true)
        #expect(photos["ja"]?.contains("グループ") == false)
        #expect(photos["en"].map { !hasJapanese($0) && $0.contains("Trip") } == true)
        let contacts = localized("NSContactsUsageDescription")
        #expect(contacts["ja"] == "連絡先の人に、Lattagの招待を送るために使います。")      // 質問20 の 答えまで 今の 字
        #expect(contacts["en"].map { !hasJapanese($0) } == true)
        // project.pbxproj(Debug ・ Release)も 同じ 文
        if let pbx = Stage14Source.text("Later 再度.xcodeproj/project.pbxproj") {
            #expect(pbx.components(separatedBy: "INFOPLIST_KEY_NSCameraUsageDescription = \"\(camera["ja"] ?? "-")\"").count == 3)
            #expect(pbx.components(separatedBy: "INFOPLIST_KEY_NSPhotoLibraryUsageDescription = \"\(photos["ja"] ?? "-")\"").count == 3)
            #expect(!pbx.contains("グループで共有するためにカメラ"))
        }
    }
}
