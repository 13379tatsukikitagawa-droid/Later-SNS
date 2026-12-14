import Testing
import SwiftUI
@testable import Later_再度

/// 段階83:ほぼ すべての ボタンで 押すと 小さな 振動。
/// しくみ:押す 形(LTPressStyle ・ PrimaryButtonStyle ・ LTPlainStyle ・ 古い 押す 形)が action の あとに
/// 「action が 振動を 1つも 呼ばなかった 時 だけ」tick(えらぶ 物は sel)を 1回 足す(LTPressRules.fire)。
/// 成功 ・ シート ・ シャッター などを 鳴らす ボタンは それ だけ(2重に しない ・ F-Z-08 / v100)。
@MainActor
@Suite(.serialized)
struct Stage83ButtonHapticsTests {
    private func setup(_ level: AppHapticsSetting.Level = .strong) {
        AppHapticsSetting.level = level
        Haptics.recordsPlays = true
        Haptics.isMuted = false
        Haptics.resetForTesting()
    }
    private func teardown() { Haptics.recordsPlays = false; Haptics.isMuted = false; AppHapticsSetting.level = .strong; Haptics.resetForTesting() }

    // MARK: しくみ(本物の Haptics を 通す)

    @Test("action が 何も 鳴らさない → tick を 1回")
    func silentActionGetsTick() {
        setup()
        var ran = false
        LTPressRules.fire(haptic: .tap) { ran = true }
        #expect(ran)
        #expect(Haptics.playedLog == [.tick])
        teardown()
    }

    @Test("action が 意味の ある 振動を 鳴らした → それ だけ(tick を 足さない ・ 消さない)")
    func meaningfulActionNoTick() {
        setup()
        LTPressRules.fire(haptic: .tap) { LTHaptics.play(.success) }
        #expect(Haptics.playedLog == [.notifySuccess])
        Haptics.resetForTesting()
        LTPressRules.fire(haptic: .tap) { LTHaptics.play(.sheet) }
        #expect(Haptics.playedLog == [.sheet])
        Haptics.resetForTesting()
        LTPressRules.fire(haptic: .select) { Haptics.play(.shutter) }
        #expect(Haptics.playedLog == [.shutter])
        teardown()
    }

    @Test("action が 呼んだ 振動が 間引かれて 鳴らなかった 時も tick を 足さない")
    func throttledActionStillCounts() {
        setup()
        Haptics.play(.pop)                                    // 直前に 1つ(40ms の 中)
        LTPressRules.fire(haptic: .tap) { Haptics.play(.click) }   // click は 間引かれる
        #expect(Haptics.playedLog == [.pop])
        teardown()
    }

    @Test("Haptics.play を 通らない 振動(pulse ・ 長押しの ramp ・ 外の パターン)も 数える")
    func externalPlaysCount() {
        setup()
        let a = Haptics.requestSerial
        Haptics.noteRequest()
        #expect(Haptics.requestSerial == a + 1)
        LTPressRules.fire(haptic: .tap) { Haptics.noteRequest() }
        #expect(Haptics.playedLog.isEmpty)
        teardown()
    }

    @Test("えらぶ 物は sel")
    func selectionGetsSel() {
        setup()
        LTPressRules.fire(haptic: .select) {}
        #expect(Haptics.playedLog == [.sel])
        teardown()
    }

    @Test("haptic: nil は 何も 足さない(振動を あとで 鳴らす ボタン)")
    func nilAddsNothing() {
        setup()
        LTPressRules.fire(haptic: nil) {}
        #expect(Haptics.playedLog.isEmpty)
        teardown()
    }

    @Test("40ms に 1回:はやい 連打の 2回目の tick は 鳴らない")
    func fallbackThrottled() {
        setup()
        LTPressRules.fire(haptic: .tap) {}
        LTPressRules.fire(haptic: .tap) {}
        #expect(Haptics.playedLog == [.tick])
        teardown()
    }

    @Test("tick の すぐ あとの 意味の ある 振動(onChange ・ 出た 画面)は 間引かない")
    func fallbackDoesNotEatMeaningful() {
        setup()
        LTPressRules.fire(haptic: .tap) {}
        LTHaptics.play(.success)
        #expect(Haptics.playedLog == [.tick, .notifySuccess])
        // 意味の ある 振動 どうしは 今までどおり 40ms で 間引く
        Haptics.resetForTesting()
        Haptics.play(.pop); Haptics.play(.click)
        #expect(Haptics.playedLog == [.pop])
        teardown()
    }

    @Test("設定 オフ:何も 鳴らない ・ ひかえめ:tick(さわる 段)は 鳴らさず、意味の ある 振動は 鳴る")
    func respectsSetting() {
        setup(.off)
        LTPressRules.fire(haptic: .tap) {}
        LTPressRules.fire(haptic: .tap) { LTHaptics.play(.success) }
        #expect(Haptics.playedLog.isEmpty)
        teardown()

        setup(.normal)
        LTPressRules.fire(haptic: .tap) {}
        #expect(Haptics.playedLog.isEmpty)
        LTPressRules.fire(haptic: .select) {}
        #expect(Haptics.playedLog == [.sel])
        teardown()
    }

    @Test("録画中(isMuted)は tick も 鳴らさない")
    func mutedWhileRecording() {
        setup()
        Haptics.isMuted = true
        LTPressRules.fire(haptic: .tap) {}
        #expect(Haptics.playedLog.isEmpty)
        teardown()
    }

    // MARK: 形(コンパイル と ソース)

    @Test("押す 形は ぜんぶ PrimitiveButtonStyle(action を 包める 形)で 既定は tap")
    func stylesArePrimitive() {
        let styles: [any PrimitiveButtonStyle] = [
            LTPressStyle(), PrimaryButtonStyle(), LTPlainStyle(), PressShrinkStyle(), PressScaleStyle(), HVPress(),
            HVLedgePress(face: .black, ledge: .black), PressScaleV147(), PopPressStyle(), LTAppMarkSinkStyle(size: 84),
        ]
        #expect(styles.count == 10)
        #expect(LTPlainStyle().haptic == .tap)
        #expect(LTPlainStyle.ltPlain(haptic: .select).haptic == .select)
        #expect(PressShrinkStyle().haptic == .tap && PressScaleStyle().haptic == .tap && HVPress().haptic == .tap)
        #expect(PressScaleV147().haptic == .tap && PopPressStyle().haptic == .tap && LTAppMarkSinkStyle(size: 84).haptic == .tap)
        #expect(HVLedgePress(face: .black, ledge: .black).haptic == .tap)
    }

    private func code(_ rel: String) -> String? {
        guard let src = Stage53Source.text(rel) else { return nil }
        return src.components(separatedBy: "\n").filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }

    @Test("共通の 押す 形は action の あとに LTPressRules.fire を 通す(isPressed の 変化では 鳴らさない)")
    func sharedStylesCallFire() {
        guard Stage03aSource.available else { return }
        let fire = "LTPressRules.fire(haptic: haptic) { configuration.trigger() }"
        for rel in ["DesignSystem/LTPress.swift", "DesignSystem/LTButtons.swift"] {
            guard let c = code(rel) else { continue }
            #expect(c.contains(fire), "\(rel):fire を 通して いない")
        }
        // LTPressStyle ・ LTTapHapticButton(古い 形)・ LTPlainStyle の 3つ
        if let c = code("DesignSystem/LTPress.swift") { #expect(c.components(separatedBy: fire).count - 1 >= 3) }
        if let c = code("DesignSystem/LTPress.swift") {
            #expect(c.contains("struct LTTapHapticButton"))
            #expect(c.contains("struct LTPlainStyle: PrimitiveButtonStyle"))
            #expect(c.contains("onTapGesture(count: count) { LTPressRules.fire(haptic: haptic, trigger: action) }"))
            // 先に action、あとで「鳴らなかった 時 だけ」
            #expect(c.contains("trigger()\n        guard let haptic, serial() == before else { return }"))
        }
        let legacy: [(String, String)] = [
            ("DesignSystem/LTTheme.swift", "struct PressShrinkStyle: PrimitiveButtonStyle"),
            ("Today/HomeKeptStyles.swift", "struct PressScaleStyle: PrimitiveButtonStyle"),
            ("Today/V64/HomeV64Parts.swift", "struct HVPress: PrimitiveButtonStyle"),
            ("Today/V64/HomeV64Pages.swift", "struct HVLedgePress: PrimitiveButtonStyle"),
            ("Today/V147/PeopleV147.swift", "struct PressScaleV147: PrimitiveButtonStyle"),
            ("Pop/PopParts.swift", "struct PopPressStyle: PrimitiveButtonStyle"),
            ("DesignSystem/LTAppMark.swift", "struct LTAppMarkSinkStyle: PrimitiveButtonStyle"),
        ]
        for (rel, decl) in legacy {
            guard let c = code(rel) else { continue }
            #expect(c.contains(decl), "\(rel):\(decl) で ない")
            #expect(c.contains("configuration.ltTap(haptic)"), "\(rel):ltTap を 通して いない")
            // SquishButtonStyle(同じ ファイル)は 前から 押した 瞬間の soft が 本体(曲の チップ だけ)なので 見ない
            if rel != "Today/HomeKeptStyles.swift" {
                #expect(!c.contains("onChange(of: configuration.isPressed"), "\(rel):押した 瞬間に 鳴らして いる")
            }
        }
    }

    @Test("振動を 呼ぶ 所は requestSerial を ふやす(play ・ pulse ・ 長押し ・ ひらく AHAP ・ 撮影の 振動)")
    func externalPlayersNoteRequest() {
        guard Stage03aSource.available else { return }
        if let c = code("Camera/Services/ExposureHaptics.swift") {
            #expect(c.contains("requestSerial &+= 1\n        guard isEnabled, !isMuted else { return }"))
            #expect(c.contains("requestSerial &+= 1\n        guard isEnabled else { return }"))
            #expect(c.components(separatedBy: "Haptics.noteRequest()").count - 1 >= 4)   // ramp ・ beginHold ・ play(events:) ・ 朝
        }
        if let c = code("Today/V145/DevelopHapticsV145.swift") { #expect(c.contains("Haptics.noteRequest()")) }
    }

    /// `.buttonStyle(.plain)` は 振動が 足せない ので `.ltPlain` を 使う。
    /// のこして よい 所:LTPlainStyle の 中 ・ ウィジェット(LTPress が ない)・ 初回設定(F-A-07 の 決めた 振動)・ ほかの 組が 今 直して いる 2つ
    static let plainAllowed = ["DesignSystem/LTPress.swift", "LaterWidget/", "Onboarding/", "Today/V134/SettingsV143.swift", "Today/V64/InboxV108View.swift"]

    @Test("ボタンに .buttonStyle(.plain) を 使わない(.ltPlain)")
    func noRawPlainButtons() {
        guard Stage03aSource.available else { return }
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where !Self.plainAllowed.contains(where: { path.hasPrefix($0) }) {
            for (i, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) {
                if Stage03aSource.codePart(line).contains(".buttonStyle(.plain)") { found.append("\(path):\(i + 1)") }
            }
        }
        #expect(found.isEmpty, "\(found)")
    }
}
