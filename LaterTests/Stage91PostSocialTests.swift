import Testing
import Foundation
import CoreGraphics
@testable import Later_再度

private enum Stage91Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
}

/// 段階91:投稿の 右下の 列(チャットで送る ・ コメント)・ レコード ・ 長押しで 大きく ・ スクロールの 直し ・ 動画の 音 ・ 送信取り消し
@MainActor
struct Stage91PostSocialTests {
    // MARK: シール(段階91 で やめた)

    /// 列は 紙ひこうき ・ コメントの 2つ。シールの 箱 ・ 貼る ・ はがす は 残さない(古い 画面は 消す)
    @Test func railHasTwoButtonsAndNoStickers() {
        let rail = Stage91Source.text("Today/V134/PostRailV91.swift")
        #expect(rail.contains("\"post.rail.share\"") && rail.contains("\"post.rail.comments\""))
        // BeReal と 同じ:ぬりの 絵 ・ 数は 出さない ・ 大きめ
        #expect(rail.contains("\"paperplane.fill\"") && rail.contains("\"bubble.left.fill\""))
        #expect(!rail.contains("Text(\"\\(commentCount)\")"), "コメントの 数は 出さない")
        #expect(PostRailRulesV91.icon >= 17 && PostRailRulesV91.hit >= 44 && PostRailRulesV91.circle >= 40)      // S118P:写真の 下の 横の 列(BeReal)
        #expect(!rail.contains("post.rail.sticker"))
        for path in ["Today/V134/PostRailV91.swift", "Today/V134/PostSocialV91.swift", "Today/V134/HomeV134Cards.swift", "CloudKit/FriendFeedStore.swift", "Debug/DebugRouter.swift"] {
            let code = Stage91Source.text(path)
            for gone in ["PostStickerKindV91", "PostStickerV91", "StickerTrayV91", "PostStickerLayerV91", "PeelGlyphV91", "stickers/mine", "trayOpen"] {
                #expect(!code.contains(gone), "\(path) に \(gone) が のこって いる")
            }
        }
    }

    @Test func commentCleaning() {
        #expect(PostSocialRulesV91.clean("  やば  \n") == "やば")
        #expect(PostSocialRulesV91.clean("   ") == nil)
        #expect(PostSocialRulesV91.clean(String(repeating: "あ", count: 300)) != nil)
        #expect(PostSocialRulesV91.clean(String(repeating: "あ", count: 301)) == nil)
    }

    // MARK: チャットで 送った 投稿 ・ 取り消し

    @Test func dmPostRefDecodesVisibleAndUnavailable() throws {
        let ok = try JSONDecoder().decode(DirectMessages.PostRef.self, from: Data(#"{"shotId":"s1","ownerUid":"u","ownerName":"れな","url":"https://x/y","kind":"photo"}"#.utf8))
        #expect(ok.visible)
        let gone = try JSONDecoder().decode(DirectMessages.PostRef.self, from: Data(#"{"shotId":"s1","unavailable":true}"#.utf8))
        #expect(!gone.visible)
    }

    @Test func unsentMarkerReplacesTheMessageAndBecomesASystemLine() {
        let t = Date(timeIntervalSinceNow: -60)
        let old: [DirectMessages.Message] = [.init(id: "m1", senderID: "rena", text: "まちがい", createdAt: t),
                                             .init(id: "m2", senderID: DirectMessages.selfID, text: "ok", createdAt: t.addingTimeInterval(5))]
        // 前に 読んだ 1通の 取り消し(時刻 なしの 印)
        let merged = DirectMessages.merge(old, [.init(id: "m1", senderID: "rena", text: "", createdAt: .distantPast, unsent: true),
                                                .init(id: "zz", senderID: "rena", text: "", createdAt: .distantPast, unsent: true)])
        #expect(merged.count == 2, "知らない id の 印は 足さない")
        let m1 = try! #require(merged.first { $0.id == "m1" })
        #expect(m1.unsent && m1.text.isEmpty && m1.createdAt == t, "時刻は のこし 中身は 消す")
        let chat = DirectMessageRules.chatMessages(merged + [old[1].unsentCopy().with(id: "m3")], friendName: "れな")
        #expect(chat.first { $0.id == "m1" }?.kind == .system)
        #expect(chat.first { $0.id == "m1" }?.text == LTCopy.s91DmUnsentThem(name: "れな"))
        #expect(chat.first { $0.id == "m3" }?.text == LTCopy.s91DmUnsentMe)
        #expect(chat.first { $0.id == "m2" }?.kind == .text)
    }

    @Test func unsendCopyIsPlain() {
        #expect(LTCopy.s91DmUnsend == "送信を取り消す")
        #expect(LTCopy.s91DmUnsentMe == "送信を取り消しました")
        #expect(LTCopy.s91DmUnsentThem(name: "あや") == "あやが送信を取り消しました")
    }

    // MARK: 元の 不具合(コードで 確かめる)

    /// 写真の 上の 「長押し → 0 の ドラッグ」が スクロールを 止めて いた。UIKit の 長押し(10pt で やめる)に 変えた
    @Test func feedMediaHasNoZeroDistanceDrag() {
        let card = Stage91Source.text("Today/V134/HomeV134Cards.swift")
        #expect(!card.contains("DragGesture(minimumDistance: 0)"), "写真の 上で 0pt の ドラッグを 取ると たての スクロールが 動かない")
        #expect(card.contains(".gesture(MediaLongPressV91"))
        let rail = Stage91Source.text("Today/V134/PostRailV91.swift")
        #expect(rail.contains("allowableMovement = 10"))
        #expect(rail.contains("cancelsTouchesInView = false"))
    }

    /// 動画に 曲が 入って いた:カメラで 曲の 試聴が 流れた まま 録音して いた
    @Test func recordingStopsMusicPreviewAndSoundStopsMusic() {
        let cap = Stage91Source.text("Camera/Services/CaptureScreenV21.swift")
        let i = cap.range(of: "onStartRecording")
        #expect(i != nil)
        if let i { #expect(cap[i.upperBound...].prefix(400).contains("MusicPlayback.shared.stop()"), "録る 前に 曲を 止める") }
        let video = Stage91Source.text("DesignSystem/ShotVideo/ShotVideoView.swift")
        #expect(video.contains("MusicPlayback.shared.stop()"), "動画の 音を 出したら 曲は 止める")
        let vinyl = Stage91Source.text("Today/V134/PostRailV91.swift")
        #expect(vinyl.contains("ShotVideoCenter.shared.muteAll()"), "曲を 流したら 動画は 消音")
    }

    @Test func noFaceIconsInRail() {
        let rail = Stage91Source.text("Today/V134/PostRailV91.swift") + Stage91Source.text("Today/V134/PostSocialV91.swift")
        for bad in ["face.smiling", "smiley", "😀", "person.crop.circle.fill"] { #expect(!rail.contains(bad), "\(bad) を 使わない") }
    }
}

private extension DirectMessages.Message {
    func with(id: String) -> DirectMessages.Message { .init(id: id, senderID: senderID, text: text, createdAt: createdAt, stamp: stamp, unsent: unsent) }
}
