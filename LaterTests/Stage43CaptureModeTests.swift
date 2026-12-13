import Foundation
import SwiftUI
import Testing
@testable import Later_再度

/// 段階43:撮影画面の 写真 / 動画の 切りかえ(案 A ・ ユーザーの 決定 2026-12-07)
@MainActor
struct Stage43CaptureModeTests {
    @Test func 列の_スワイプ_だけで_切りかえる() {
        #expect(VideoShutterRules.swipe(dx: -30, dy: 4) == .video)
        #expect(VideoShutterRules.swipe(dx: 30, dy: -4) == .photo)
        #expect(VideoShutterRules.swipe(dx: -20, dy: 0) == nil)       // みじかい
        #expect(VideoShutterRules.swipe(dx: -30, dy: 40) == nil)      // 縦の 方が 大きい
    }

    @Test func 選んだ_方が_まんなか() {
        #expect(CaptureModeRow.offset(of: .photo, selected: .photo) == 0)
        #expect(CaptureModeRow.offset(of: .video, selected: .photo) == CaptureModeRow.pitch)
        #expect(CaptureModeRow.offset(of: .video, selected: .video) == 0)
        #expect(CaptureModeRow.offset(of: .photo, selected: .video) == -CaptureModeRow.pitch)
        #expect(CaptureModeRow.height >= 44)
        #expect(CaptureModeRow.pitch >= 44)
    }

    @Test func 秒数の_札() {
        #expect(VideoShutterRules.timerText(0) == "0:00 / 0:10")
        #expect(VideoShutterRules.timerText(3.4) == "0:03 / 0:10")
        #expect(VideoShutterRules.timerText(12) == "0:10 / 0:10")
    }

    @Test func ヒントの_文() {
        #expect(ShutterRules.hint(mode: .photo, left: 2, recording: false, elapsed: 0, holdingPhoto: false) == "長押しで撮る・撮りなおしなし")
        #expect(ShutterRules.hint(mode: .photo, left: 2, recording: false, elapsed: 0, holdingPhoto: true) == "")
        #expect(ShutterRules.hint(mode: .video, left: 2, recording: false, elapsed: 0, holdingPhoto: false) == "押しているあいだ録画・10秒まで")
        #expect(ShutterRules.hint(mode: .video, left: 2, recording: true, elapsed: 3, holdingPhoto: false) == "はなすと止まる")
        #expect(ShutterRules.hint(mode: .video, left: 2, recording: true, elapsed: 7.5, holdingPhoto: false) == "もうすぐ10秒")
        #expect(ShutterRules.hint(mode: .video, left: 0, recording: false, elapsed: 0, holdingPhoto: false) == "今日は、ここまで")
        // わかち書き(日本語の 間の 空白)を 入れない
        for t in [LTCopy.captureHintPhoto, LTCopy.captureHintVideo, LTCopy.captureHintRecording, LTCopy.captureHintLate, LTCopy.captureHintDone,
                  LTCopy.captureShutterVideoA11y, LTCopy.captureShutterRecordingA11y, LTCopy.captureModeA11yHint] {
            #expect(!t.contains(" ") && !t.contains("　"), "わかち書き:\(t)")
        }
    }

    @Test func 動画の_シャッターは_押すと_四角() {
        #expect(VideoShutterFace.core(recording: false).size == 58 && VideoShutterFace.core(recording: false).radius == 29)       // 丸
        #expect(VideoShutterFace.core(recording: true).size == 34)
        #expect(VideoShutterFace.core(recording: true).radius < 34 / 2)    // 角丸の 四角
    }

    @Test func 動画は_押した_瞬間に_録画() {
        let g = ShutterGesture()
        g.mode = .video
        var started = 0
        var stopped: [Double] = []
        g.onStartRecording = { started += 1 }
        g.onStopRecording = { took, _ in stopped.append(took) }
        g.press(.screen)
        #expect(g.isRecording)          // ためない
        #expect(started == 1)
        g.release(.screen)
        #expect(!g.isRecording)
        #expect(stopped.count == 1)
    }

    @Test func 写真は_今の_ためる_形() {
        let g = ShutterGesture()
        g.mode = .photo
        var shots = 0
        g.onPhoto = { _ in shots += 1 }
        g.press(.screen)
        if case .holding = g.phase {} else { Issue.record("写真は 長押しで ためる") }
        #expect(!g.isRecording)
        g.release(.screen)             // はやく はなす → 撮らない
        #expect(shots == 0)
        #expect(g.phase == .idle)
    }

    /// ファインダーを なぞる 切りかえは 消した(ピント ・ 2回タップと ぶつけない)。段階49:撮影画面は 白黒(ピンク ・ ライム ・ 朝焼けの 光 なし)
    @Test func 撮影画面の_ソース() throws {
        guard Stage03aSource.available else { return }
        let files = Stage03aSource.swiftFiles()
        let screen = try #require(files.first { $0.path == "Camera/Services/CaptureScreenV21.swift" }).lines.joined(separator: "\n")
        #expect(!screen.contains("simultaneousGesture"), "ファインダーの なぞる 切りかえが のこって いる")
        #expect(!screen.contains("CaptureModeSwitch"))
        #expect(screen.contains("CaptureModeRow("))
        #expect(!screen.contains("LTColor.tagPink"))
        let layer = try #require(files.first { $0.path == "Camera/Services/VideoModeLayer.swift" }).lines.joined(separator: "\n")
        #expect(!layer.contains("struct CaptureModeSwitch"), "古い ピルが のこって いる")
    }
}
