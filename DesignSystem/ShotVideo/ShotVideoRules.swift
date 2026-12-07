import Foundation
import CoreGraphics
import AVFoundation

// 段階40:動画を 動画として 見せる(決まりは ユーザーが 2026-12-07 に 決めた)。
//  ・画面に 見えて いる 間だけ 消音で 自動ループ。タップ(右下の スピーカー)で 音 オン / オフ
//  ・画面の 外 ・ 裏 ・ シートの 下 で 止める。視差効果を減らす では 自動で 流さない(止まった 1コマ + ▶、タップで 再生)
//  ・1画面で 同時に 動くのは 1本(いちばん 大きく 見えて いる 物)
//  ・音を 出す 時 だけ AVAudioSession を .playback(消音の 間は ほかの アプリの 音楽を 止めない)。録画中は 鳴らさない
// 画面から 切りはなした 決まり(LaterTests/Stage40VideoTests が 見る)

nonisolated enum ShotVideoRules {
    /// これより 少ししか 見えて いない 動画は 流さない(自分の 面積に 対する 見えて いる 割合)
    static let minVisibleFraction: CGFloat = 0.5
    /// ストーリーの 1枚の 上限(動画が これより 長くても 次へ)
    static let storyMaxSeconds: Double = 10
    /// 友だちの 動画の ディスクの キャッシュ(撮影から 7日で 消える 約束)
    static let cacheDays: Double = 7

    /// 1本の 動画が 流れて よいか(ほかの 動画との 取りあいは pickActive)
    struct Gate: Equatable {
        var visibleFraction: CGFloat
        /// アプリが 前に ある(scenePhase == .active)
        var sceneActive: Bool
        /// シート ・ 全画面の 下(呼ぶ 側の 印 + 上に 出た 画面)
        var covered: Bool
        /// 視差効果を減らす
        var reduceMotion: Bool
        /// 視差効果を減らす の 時に ▶ を 押した
        var userStarted: Bool
        /// 呼ぶ 側の 都合で 止める(ストーリーを おさえて いる 間 など)
        var paused: Bool = false
    }

    static func canPlay(_ g: Gate) -> Bool {
        g.visibleFraction >= minVisibleFraction && g.sceneActive && !g.covered && !g.paused && (!g.reduceMotion || g.userStarted)
    }

    /// 取りあいの 1人分。order = 出た 順(大きい ほど 新しい)
    struct Candidate: Equatable {
        let id: Int
        let visibleArea: CGFloat
        let canPlay: Bool
        let order: Int
    }

    /// 同時に 流すのは 1本:流せる 物の うち いちばん 大きく 見えて いる 物。同じ 大きさなら あとから 出た 物
    static func pickActive(_ candidates: [Candidate]) -> Int? {
        candidates.filter { $0.canPlay && $0.visibleArea > 0 }
            .max { a, b in a.visibleArea != b.visibleArea ? a.visibleArea < b.visibleArea : a.order < b.order }?.id
    }

    /// 印の 秒数「0:07」(四捨五入 ・ 1秒 未満は 0:01)。長さが 無い ・ 0 以下は nil
    static func durationText(ms: Int?) -> String? {
        guard let ms, ms > 0 else { return nil }
        let s = max(1, Int((Double(ms) / 1000).rounded()))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    /// 秒(端末の 動画の durationSeconds)→ ms
    static func ms(seconds: Double?) -> Int? {
        guard let seconds, seconds > 0 else { return nil }
        return Int((seconds * 1000).rounded())
    }

    /// ストーリーの 1枚の 長さ:写真は いつもの 4.8秒 ・ 動画は 終わるまで(上限 10秒)
    static func storySeconds(durationMs: Int?, photoSeconds: Double) -> Double {
        guard let ms = durationMs, ms > 0 else { return photoSeconds }
        return min(storyMaxSeconds, max(1, Double(ms) / 1000))
    }

    /// 音を 出して よいか(録画中は 鳴らさない)
    static func soundAllowed(recording: Bool) -> Bool { !recording }

    /// 録画中か(カメラが 録音の ために .playAndRecord に して いる 間)
    static func isRecording(category: AVAudioSession.Category) -> Bool { category == .playAndRecord }

    /// オーディオセッションを どう するか
    enum AudioMode: Equatable {
        /// さわらない(録画中 ・ ほかの 部品が .playback に して いる)
        case leave
        /// 消音で 流す:.ambient(ほかの アプリの 音楽を 止めない)
        case ambient
        /// 音を 出す:.playback
        case playback
    }
    static func audioMode(soundOn: Bool, recording: Bool, current: AVAudioSession.Category) -> AudioMode {
        if recording { return .leave }
        if soundOn { return .playback }
        // 消音の 時は 既定(.soloAmbient = ほかの 音を 止める)だけ .ambient に。.playback(曲の 試聴など)は そのまま
        return current == .soloAmbient ? .ambient : .leave
    }
}

/// 動画の 出どころ:端末の ファイル / 署名つきの URL(サーバー)/ CloudKit から とる
nonisolated struct ShotVideoSource: Equatable, @unchecked Sendable {
    enum Origin {
        case local(URL)
        /// サーバーの 署名つき URL(10分で 切れる)。キャッシュは ショットの ID で 持つ
        case remote(shotID: String, url: URL)
        /// とりに 行く(CloudKit の CKAsset など)。取れなければ nil
        case fetch(@MainActor () async -> URL?)
    }
    let id: String
    var durationMs: Int?
    let origin: Origin

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.durationMs == b.durationMs && a.originKey == b.originKey }

    private var originKey: String {
        switch origin {
        case .local(let u): return "l:" + u.path
        case .remote(let s, let u): return "r:\(s):" + u.absoluteString
        case .fetch: return "f"
        }
    }

    static func local(_ url: URL, id: String, durationMs: Int?) -> Self { .init(id: id, durationMs: durationMs, origin: .local(url)) }
    static func remote(shotID: String, url: URL, durationMs: Int?) -> Self { .init(id: "v-\(shotID)", durationMs: durationMs, origin: .remote(shotID: shotID, url: url)) }

    /// サーバーの 返事(kind ・ durationMs ・ videoUrl)から。動画で ない ・ URL が 無い(ぼかしの 間)・ 古い サーバー → nil(写真 として 出す)
    static func server(shotID: String, kind: String?, durationMs: Int?, videoUrl: String?) -> Self? {
        guard kind == "video", let s = videoUrl, let u = URL(string: s), u.scheme != nil else { return nil }
        return .remote(shotID: shotID, url: u, durationMs: durationMs)
    }

    /// 端末の 写真(LaterPhoto)から:ファイルが あれば それ、無ければ CloudKit の CKAsset を とる(LaterVideoStore.fetch)
    @MainActor static func laterPhoto(_ p: LaterPhoto) -> Self? {
        guard p.isVideo else { return nil }
        let ms = ShotVideoRules.ms(seconds: p.durationSeconds)
        let id = "lp-\(p.id.uuidString)"
        if let u = LaterVideoStore.localURL(for: p) { return .local(u, id: id, durationMs: ms) }
        return .init(id: id, durationMs: ms, origin: .fetch { [weak p] in
            guard let p else { return nil }
            return try? await LaterVideoStore.fetch(p)
        })
    }

    /// 再生できる ファイルの 場所(リモートは ディスクに とってから)
    @MainActor func resolve() async -> URL? {
        switch origin {
        case .local(let u): return FileManager.default.fileExists(atPath: u.path) ? u : nil
        case .remote(let s, let u): return await ShotVideoCache.fetch(shotID: s, url: u)
        case .fetch(let f): return await f()
        }
    }
}
