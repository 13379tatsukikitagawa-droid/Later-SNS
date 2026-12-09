import Foundation
import SwiftUI
import Testing
@testable import Later_再度

/// 段階49:撮る前の タグ画面と 撮影画面を 白黒に(ユーザーの 見本 userfb/12 ・「変に 色を 加えず、シンプルで 白黒の 統一感」)
@MainActor
struct Stage49MonoCaptureTests {
    private func code(_ path: String) throws -> String {
        let files = Stage03aSource.swiftFiles()
        let lines = try #require(files.first { $0.path == path }).lines
        return lines.filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }

    @Test("タグ画面 ・ 撮る ボタン ・ 撮影画面 ・ ピントの カギに 色(ライム ・ ピンク ・ 黄 ・ 朝焼け)を 使わない")
    func noColorOnCaptureScreens() throws {
        guard Stage03aSource.available else { return }
        let banned = ["LTColor.lime", "limeInk", "limeLo", "LimeButtonStyle", "tagPink", "tagSky", "tagYellow", "LTColor.focusTap", "TagHashColor", "Color(red:", "LTColor.badge"]
        for path in ["Camera/Views/TagScreenV134.swift", "DesignSystem/ShotButtonV158.swift", "Camera/Services/CaptureScreenV21.swift",
                     "Camera/Services/VideoModeLayer.swift", "Camera/Views/FocusPullV143.swift", "Camera/Views/IMESafeTagField.swift"] {
            let src = try code(path)
            for bad in banned { #expect(!src.contains(bad), "\(path) に \(bad) が のこって いる") }
        }
        // 日付スタンプ(写真に 焼く 橙)は そのまま
        #expect(try code("Camera/Services/CaptureScreenV21.swift").contains("DateStamp("))
    }

    @Test("撮る ボタンは 書く 箱の 中(キーボードの 上に 別の ボタンを 置かない)・ 段 + しずむ ・ 44pt 以上")
    func shootLivesInTheBox() throws {
        guard Stage03aSource.available else { return }
        let tag = try code("Camera/Views/TagScreenV134.swift")
        #expect(!tag.contains("safeAreaInset(edge: .bottom"))
        #expect(tag.contains("LTCopy.tagShootBare"))
        #expect(tag.contains("LTCopy.tagPopular"))
        let btn = try code("DesignSystem/ShotButtonV158.swift")
        #expect(btn.contains("HVLedgePress"))
        #expect(ShotButtonSpecV158.height >= 44)
    }

    @Test("文:つけずに撮る ・ いま人気 ・ 読み上げ")
    func copy() {
        #expect(LTCopy.tagShootBare == "つけずに撮る")
        #expect(LTCopy.tagShootBareA11y == "タグをつけずに撮る")
        #expect(LTCopy.tagPopular == "いま人気")
        #expect(LTCopy.tagShoot == "撮る")        // 段階77
    }

    @Test("候補の チップは ぜんぶ「#」つき(読み上げは「#」なし)")
    func chipsShowHash() {
        #expect(TagCandidateRules.chipText("朝") == "#朝")
        #expect(TagCandidateRules.chipText("#朝") == "#朝")
        #expect(TagCandidateRules.chipText("＃エモい") == "#エモい")
        #expect(TagCandidateRules.label("#朝") == "朝")
    }

    @Test("SE + キーボード:お題 1行 ・ 箱 1行 で タグを えらんでも 候補 1段 入る ・ 広い 画面は 大きな 箱")
    func seFits() {
        let se = TagLayoutRules.plan(forHeight: 381, hasTags: true)
        #expect(se.compactQuestion && se.showsDate && se.rows == 1)
        #expect(TagLayoutRules.needed(rows: 1, hasTags: true, compactQuestion: true) <= 381)
        #expect(!TagLayoutRules.plan(forHeight: 700, hasTags: true).compactQuestion)
        #expect(TagLayoutRules.fieldCompact >= 44 + 2 * 8)
        // iPhone 16 + キーボード(見本と 同じ):お題 1行 の かたまり ≒ 320 → 候補 2段
        #expect(TagLayoutRules.fitRows(height: 443, header: 260, fallback: 1) == 2)
    }

    @Test("動画の シャッター:待つ 間 = 白い 丸 + 黒い 点 ・ 録画中 = 白い 角丸の 四角")
    func videoShutterShape() {
        #expect(VideoShutterFace.core(recording: false).size == 58)
        #expect(VideoShutterFace.core(recording: true).radius < 34 / 2)
        #expect(VideoShutterFace.dot < VideoShutterFace.core(recording: false).size / 2)
    }
}
