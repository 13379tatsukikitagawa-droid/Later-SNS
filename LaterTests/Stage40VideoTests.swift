import Testing
import Foundation
import AVFoundation
import CoreGraphics
@testable import Later_再度

private enum Stage40Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

/// 段階40:動画を 動画として 見せる(ShotVideoView ・ VideoBadge ・ サーバーの kind / durationMs / videoUrl)
@MainActor
struct Stage40VideoTests {
    private func gate(_ f: CGFloat = 1, scene: Bool = true, covered: Bool = false, reduce: Bool = false, started: Bool = false, paused: Bool = false) -> ShotVideoRules.Gate {
        .init(visibleFraction: f, sceneActive: scene, covered: covered, reduceMotion: reduce, userStarted: started, paused: paused)
    }

    // MARK: 止まる 決まり

    @Test("見えて いる 間 だけ 流す:画面の 外 ・ 半分 未満 ・ 裏 ・ シートの 下 ・ 止める 印 では 止める")
    func stopsWhenHidden() {
        #expect(ShotVideoRules.canPlay(gate()))
        #expect(ShotVideoRules.canPlay(gate(0.5)))
        #expect(!ShotVideoRules.canPlay(gate(0)))                 // 画面の 外
        #expect(!ShotVideoRules.canPlay(gate(0.49)))              // 少ししか 見えて いない
        #expect(!ShotVideoRules.canPlay(gate(scene: false)))      // 裏
        #expect(!ShotVideoRules.canPlay(gate(covered: true)))     // シート ・ 全画面の 下
        #expect(!ShotVideoRules.canPlay(gate(paused: true)))      // ストーリーを おさえて いる 間
    }

    @Test("視差効果を減らす:自動では 流さない(▶ を 押したら 流す)")
    func reduceMotionNeedsTap() {
        #expect(!ShotVideoRules.canPlay(gate(reduce: true)))
        #expect(ShotVideoRules.canPlay(gate(reduce: true, started: true)))
        #expect(!ShotVideoRules.canPlay(gate(scene: false, reduce: true, started: true)))   // 押しても 裏では 止める
    }

    // MARK: 同時に 1本

    @Test("同時に 流すのは 1本:いちばん 大きく 見えて いる 物 ・ 同じ なら あとから 出た 物 ・ 流せない 物は えらばない")
    func onlyOneAtATime() {
        typealias C = ShotVideoRules.Candidate
        #expect(ShotVideoRules.pickActive([C(id: 1, visibleArea: 100, canPlay: true, order: 1), C(id: 2, visibleArea: 300, canPlay: true, order: 2), C(id: 3, visibleArea: 200, canPlay: true, order: 3)]) == 2)
        #expect(ShotVideoRules.pickActive([C(id: 1, visibleArea: 300, canPlay: true, order: 1), C(id: 2, visibleArea: 300, canPlay: true, order: 5)]) == 2)
        #expect(ShotVideoRules.pickActive([C(id: 1, visibleArea: 900, canPlay: false, order: 1), C(id: 2, visibleArea: 10, canPlay: true, order: 2)]) == 2)
        #expect(ShotVideoRules.pickActive([C(id: 1, visibleArea: 0, canPlay: true, order: 1)]) == nil)
        #expect(ShotVideoRules.pickActive([]) == nil)
    }

    // MARK: 印の 秒数

    @Test("印の 秒数:四捨五入 ・ 1秒 未満は 0:01 ・ 分も 出す ・ 長さが 無い 時は 出さない")
    func badgeText() {
        #expect(ShotVideoRules.durationText(ms: 7000) == "0:07")
        #expect(ShotVideoRules.durationText(ms: 7400) == "0:07")
        #expect(ShotVideoRules.durationText(ms: 7600) == "0:08")
        #expect(ShotVideoRules.durationText(ms: 300) == "0:01")
        #expect(ShotVideoRules.durationText(ms: 10_000) == "0:10")
        #expect(ShotVideoRules.durationText(ms: 65_000) == "1:05")
        #expect(ShotVideoRules.durationText(ms: nil) == nil)
        #expect(ShotVideoRules.durationText(ms: 0) == nil)
        #expect(ShotVideoRules.ms(seconds: 7.25) == 7250)
        #expect(ShotVideoRules.ms(seconds: nil) == nil)
        #expect(LTCopy.videoBadgeA11y(time: "0:07") == "動画・0:07")
    }

    @Test("ストーリー:写真は 4.8秒 ・ 動画は 終わるまで(上限 10秒)")
    func storyLength() {
        #expect(ShotVideoRules.storySeconds(durationMs: nil, photoSeconds: StoryPlaybackV134.seconds) == StoryPlaybackV134.seconds)
        #expect(ShotVideoRules.storySeconds(durationMs: 7000, photoSeconds: 4.8) == 7)
        #expect(ShotVideoRules.storySeconds(durationMs: 15_000, photoSeconds: 4.8) == 10)
        #expect(ShotVideoRules.storySeconds(durationMs: 200, photoSeconds: 4.8) == 1)
        var p = StoryPlaybackV134()
        let first = p.tick(6.9, autoAdvance: true, seconds: 7)
        let second = p.tick(0.2, autoAdvance: true, seconds: 7)
        #expect(!first)
        #expect(second)
    }

    @Test("音:消音の 間は ほかの アプリの 音楽を 止めない(.ambient)・ 音を 出す 時 だけ .playback ・ 録画中は さわらない")
    func audioPolicy() {
        #expect(ShotVideoRules.audioMode(soundOn: false, recording: false, current: .soloAmbient) == .ambient)
        #expect(ShotVideoRules.audioMode(soundOn: false, recording: false, current: .playback) == .leave)
        #expect(ShotVideoRules.audioMode(soundOn: true, recording: false, current: .ambient) == .playback)
        #expect(ShotVideoRules.audioMode(soundOn: true, recording: true, current: .playAndRecord) == .leave)
        #expect(ShotVideoRules.isRecording(category: .playAndRecord))
        #expect(!ShotVideoRules.isRecording(category: .ambient))
        #expect(!ShotVideoRules.soundAllowed(recording: true))
        #expect(ShotVideoRules.soundAllowed(recording: false))
    }

    // MARK: デコード

    private func feed(_ posted: String) throws -> FeedDTO {
        try JSONDecoder().decode(FeedDTO.self, from: Data(#"{"posted":[\#(posted)],"pending":[]}"#.utf8))
    }

    @Test("feed:videoUrl が ある 動画 → 動画(長さ つき)・ 写真の url は ポスター")
    func decodeVideo() throws {
        let f = try feed(#"{"id":"s1","owner":{"uid":"u1","name":"れな"},"url":"https://x.test/full","takenAt":"2026-12-06T08:00:00.000Z","kind":"video","durationMs":7400,"videoUrl":"https://x.test/v.mp4?sig=1"}"#)
        let p = try #require(FeedBuilder.posts(from: f) { _ in nil }.first?.photos.first)
        let v = try #require(p.video)
        #expect(v.durationMs == 7400)
        #expect(p.imageKey == FeedBuilder.photoKey("s1"))
        if case .remote(let sid, let u) = v.origin { #expect(sid == "s1"); #expect(u.absoluteString == "https://x.test/v.mp4?sig=1") } else { Issue.record("remote で ない") }
    }

    @Test("feed:動画でも videoUrl が null(ぼかしの 間)・ 写真 ・ 古い 形(項目なし)は 写真 として 出す(落ちない)")
    func decodeWithoutVideo() throws {
        let nullURL = try feed(#"{"id":"s1","owner":{"uid":"u1"},"url":"https://x.test/full","kind":"video","durationMs":5000,"videoUrl":null}"#)
        #expect(FeedBuilder.posts(from: nullURL) { _ in nil }.first?.photos.first?.video == nil)
        let photo = try feed(#"{"id":"s2","owner":{"uid":"u2"},"url":"https://x.test/full","kind":"photo","durationMs":null,"videoUrl":null}"#)
        #expect(FeedBuilder.posts(from: photo) { _ in nil }.first?.photos.first?.video == nil)
        let old = try feed(#"{"id":"s3","owner":{"uid":"u3"},"url":"https://x.test/full","takenAt":"2026-12-06T08:00:00Z"}"#)
        let p = FeedBuilder.posts(from: old) { _ in nil }.first?.photos.first
        #expect(p != nil)
        #expect(p?.video == nil)
        // 写真の 形に videoUrl が まじっても 動画に しない
        #expect(ShotVideoSource.server(shotID: "x", kind: "photo", durationMs: nil, videoUrl: "https://x.test/v.mp4") == nil)
        #expect(ShotVideoSource.server(shotID: "x", kind: "video", durationMs: nil, videoUrl: "not a url") == nil)
    }

    @Test("ひらく(shots/open)と shots/mine:動画の 項目を 読む ・ 古い 形も 読める")
    func decodeReveal() throws {
        let r = try JSONDecoder().decode(RevealOpenDTO.self, from: Data(#"{"opened":{"id":"s9","takenAt":"2026-12-06T08:00:00.000Z","tags":[],"url":"https://x.test/full","kind":"video","durationMs":3000,"videoUrl":"https://x.test/v.mp4"}}"#.utf8))
        let o = LattagReveal.opened(from: try #require(r.opened), captureMs: nil)
        #expect(o.video?.durationMs == 3000)
        let old = try JSONDecoder().decode(RevealOpenDTO.self, from: Data(#"{"opened":{"id":"s9","url":"https://x.test/full"}}"#.utf8))
        #expect(LattagReveal.opened(from: try #require(old.opened), captureMs: nil).video == nil)
        let mine = try JSONDecoder().decode(ShotsMineDTO.self, from: Data(#"{"shots":[{"id":"a","url":null},{"id":"b","url":"u","kind":"video","durationMs":2000,"videoUrl":"v"}]}"#.utf8))
        #expect(mine.shots.map(\.kind) == [nil, "video"])
    }

    @Test("段階41 の サーバーの 本物の 返事(e2e_video_*):posted → 動画 ・ pending は 動画でも videoUrl null ・ shots/open → 動画")
    func serverFixtures() throws {
        let posted = #"{"me":[],"posted":[{"id":"00000000-0000-4000-8000-000000000001","owner":{"uid":"sim_v_a","handle":"sim_v_a","name":"あおい","avatarUrl":null,"tags":[]},"url":"https://api.lattag.test/m/full?e=1&s=sig","takenAt":"2026-12-01T11:00:00.000Z","postedAt":"2026-12-02T01:10:00.000Z","tags":["夜"],"place":"目黒区","song":null,"kind":"video","durationMs":7000,"videoUrl":"https://api.lattag.test/m/video?e=1&s=sig"}],"pending":[],"next":null}"#
        let f = try JSONDecoder().decode(FeedDTO.self, from: Data(posted.utf8))
        let v = try #require(FeedBuilder.posts(from: f) { _ in nil }.first?.photos.first?.video)
        #expect(v.durationMs == 7000)
        let pending = #"{"me":[],"posted":[],"pending":[{"id":"x","owner":{"uid":"sim_v_a","handle":"sim_v_a","name":"あおい","avatarUrl":null,"tags":[]},"blurUrl":"https://api.lattag.test/m/blur","place":"目黒区","kind":"video","durationMs":7000,"videoUrl":null}],"next":null}"#
        let p = try JSONDecoder().decode(FeedDTO.self, from: Data(pending.utf8))
        #expect(p.pending?.first?.kind == "video")
        #expect(p.pending?.first?.videoUrl == nil)
        let posts = FeedBuilder.posts(from: p) { _ in nil }
        #expect(posts.first?.published == false)
        #expect(posts.first?.photos.isEmpty == true)          // まだの 人は 写真も 動画も 出さない
        let open = #"{"opened":{"id":"s","state":"opened","takenAt":"2026-12-01T11:00:00.000Z","unlockAt":"2026-12-02T00:00:00.000Z","tags":["夜"],"place":"目黒区","url":"https://api.lattag.test/m/full","pinned":false,"kept":false,"kind":"video","durationMs":7000,"videoUrl":"https://api.lattag.test/m/video"}}"#
        let o = try JSONDecoder().decode(RevealOpenDTO.self, from: Data(open.utf8))
        #expect(LattagReveal.opened(from: try #require(o.opened), captureMs: nil).video?.durationMs == 7000)
        let sealed = #"{"shots":[{"id":"s","state":"sealed","takenAt":"2026-12-01T11:00:00.000Z","url":null,"kind":"video","durationMs":7000,"videoUrl":null,"hasFull":true,"hasBlur":true}]}"#
        let m = try JSONDecoder().decode(ShotsMineDTO.self, from: Data(sealed.utf8))
        #expect(m.shots.first?.videoUrl == nil)
        #expect(ShotVideoSource.server(shotID: "s", kind: m.shots.first?.kind, durationMs: 7000, videoUrl: m.shots.first?.videoUrl) == nil)
    }

    @Test("feed の 控え(ディスク)に 動画の 項目も のこる")
    func diskRoundTrip() throws {
        let f = try feed(#"{"id":"s1","owner":{"uid":"u1"},"url":"https://x.test/full","kind":"video","durationMs":7000,"videoUrl":"https://x.test/v.mp4"}"#)
        let back = try JSONDecoder().decode(FeedDTO.self, from: try JSONEncoder().encode(f))
        #expect(back.posted?.first?.videoUrl == "https://x.test/v.mp4")
        #expect(back.posted?.first?.durationMs == 7000)
    }

    // MARK: キャッシュ

    @Test("動画の キャッシュ:7日を すぎた ファイルは 消す ・ 空の ファイルは 置かない ・ ID は ファイル名に 使える 字だけ")
    func cache() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("s40-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let old = dir.appendingPathComponent("old.mp4"), fresh = dir.appendingPathComponent("new.mp4")
        try Data([1]).write(to: old); try Data([1]).write(to: fresh)
        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-8 * 86_400)], ofItemAtPath: old.path)
        ShotVideoCache.prune(in: dir)
        #expect(!fm.fileExists(atPath: old.path))
        #expect(fm.fileExists(atPath: fresh.path))
        let empty = dir.appendingPathComponent("empty.tmp"); try Data().write(to: empty)
        #expect(ShotVideoCache.place(empty, shotID: "s40-empty-\(UUID().uuidString)") == nil)
        #expect(ShotVideoCache.file("../a/b?c").lastPathComponent == "abc.mp4")
        #expect(ShotVideoCache.dir.path.contains("/Caches/"))
    }

    @Test("出どころが 同じ なら 同じ ・ 署名つき URL が かわっても 作りなおさない")
    func sourceIdentity() {
        let a = ShotVideoSource.remote(shotID: "s1", url: URL(string: "https://x.test/v?sig=1")!, durationMs: 7000)
        let b = ShotVideoSource.remote(shotID: "s1", url: URL(string: "https://x.test/v?sig=2")!, durationMs: 7000)
        #expect(a.identity == b.identity)
        #expect(a != b)                      // URL は かわった(とりなおしに 使う)
        #expect(ShotVideoSource.local(URL(fileURLWithPath: "/tmp/a.mp4"), id: "x", durationMs: nil).identity != a.identity)
    }

    // MARK: つなぎ(ソースを 見る)

    @Test("部品:見えない ・ 裏 ・ シートの 下 ・ 視差効果を減らす で 止める 入力を 持つ ・ 絵は 押せない ・ スピーカーは 44pt")
    func componentWiring() {
        guard let v = Stage40Source.text("DesignSystem/ShotVideo/ShotVideoView.swift") else { return }
        #expect(v.contains("@Environment(\\.scenePhase)"))
        #expect(v.contains("@Environment(\\.accessibilityReduceMotion)"))
        #expect(v.contains("@Environment(\\.homeCoveredV169)"))
        #expect(v.contains("isUnderPresentation"))
        #expect(v.contains(".allowsHitTesting(false)"))
        #expect(v.contains(".frame(width: 44, height: 44)"))
        #expect(v.contains("AVPlayerLooper"))
        #expect(!v.contains("UIScreen.main"))
    }

    @Test("画面に つないだ:ひらく ・ きのう ・ ひも ・ プロフィール ・ 投稿 ・ ストーリー ・ Trip")
    func screensWired() {
        let uses: [(String, String)] = [
            ("Today/V64/ReleaseRevealV89View.swift", "ShotVideoView("),
            ("Today/V134/MyYesterdayViewerV143.swift", "ShotVideoView("),
            ("Today/YesterdayViewer.swift", "ShotVideoView("),
            ("Today/V134/MorningNightV134.swift", "VideoBadge("),
            ("Today/V134/ProfileV143.swift", "ShotVideoView("),
            ("Today/V134/ProfileV143.swift", "VideoBadge("),
            ("Today/V134/HomeV134Cards.swift", "ShotVideoView("),
            ("Today/V64/FriendsTabV110.swift", "ShotVideoView("),
            ("Today/V64/YesterdayV64View.swift", "ShotVideoView("),
            ("Today/V134/StoryV134.swift", "ShotVideoView("),
            ("Today/V134/TripPhotoViewerV143.swift", "ShotVideoView("),
            ("Today/V134/TripRoomV143.swift", "VideoBadge("),
            ("Today/V134/TripRoomV143.swift", "ShotVideoSource.laterPhoto("),
        ]
        for (path, needle) in uses {
            guard let t = Stage40Source.text(path) else { continue }
            #expect(t.contains(needle), "\(path) に \(needle) が ない")
        }
        // ひらく 画面(Home の 上の 重ね)の 下では Home の 動画を 止める
        if let today = Stage40Source.text("Today/TodayView.swift") { #expect(today.contains(".environment(\\.shotVideoCovered, revealCover || revealRequest != nil)")) }
        // ピンは 今の まま 動画を 外す
        if let pins = Stage40Source.text("Today/V147/MyPinsV147.swift") { #expect(pins.contains("!$0.isVideo")) }
    }
}
