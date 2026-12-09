import Foundation

// v134 Phase 1:触感。新しい エンジンは 作らない。既存の `Haptics`(辞書)と `HapticRamp`(長押しの だんだん 強く)を 使い、
// 設定の「バイブ」(`AppHapticsSetting`)に 従う。大事な 瞬間 だけ。スクロールでは 鳴らさない。同じ パターンを 別の 意味で 使わない。

@MainActor
enum LTHaptics {
    enum Moment: CaseIterable {
        case select     // タグを えらぶ・きりかえ:コツ
        case tap        // ふつうの ボタン:トン
        case shutter    // 撮れた:カシャッ
        case land       // フィルムに 入った:トン
        case nineAM     // 9:00(はじめての設定で 9:00 に なった 時も):ふわ×3 → ふくらむ
        case sheet      // v143 シートが 出る/しまう:スッ。シートを 出す ボタンは tap を 鳴らさない
        case peek       // v143 長押しで 写真だけに した:ふっ
        case react      // v143 ダブルタップで タグを 送った:ポン
        case keep       // v143 1年 のこす 1枚を 決めた:コトン×2
        case friendPosted   // v143 見ている 間に Friendが のせた:ふわっ
        case printTicket    // v143 Trip の 発券:ジジジ
        case tear           // v143 半券が ちぎれる:ビリッ
        case developingPeek // v143 現像中の 写真を 見た:ふわ…
        case opened     // ひらいた:トトトン
        case posted     // のせた:トトン
        case success    // v143 のせた・申請した・承認した・Trip に 参加した・ブロックした:トトン
        case warning    // 本当の 失敗 ・ 消す 前の 確認:トン、トン(まだ ひらかない 物には 使わない。F-Z-15)
        case notYet     // F-Z-15 まだ ひらかない 物に さわった:コツコツ(knock)。叱らない
        case pinned     // v147 ピンした(舞台に 着いた 時):カチッ(rigid 0.8)。ほかの 意味には 使わない
        case friend     // v147 承認(Friend に なった):トトン(.success と 同じ。「のせた」と コード上で 分ける)
        case peekPile   // v147 Trip の 山の 長押しで 全部 出た:トッ(rigid 0.5)。ほかの 意味には 使わない
        case chekiSoak  // v149 P3 プロフィールの 写真を 変えて 保存:ジッ(soft 0.45)。この 意味だけ
        case chekiDone  // v149 P3 チェキに 現像できた(1.6秒あと):トッ(rigid 0.5)。この 意味だけ
        case enter      // はじめる:ブイッ
        case lensPress  // v136 レンズを 押した:ふにっ(soft)
        case lensDone   // v136 レンズの 長押しが できた:パキッ(rigid)→ 0.08秒 あと success。`opened`(9:00 に ひらく)とは 別の 意味なので 別の case
        case sent       // 段階61 チャットで 送った(字 ・ ステッカー ・ 写真):ポッ。送る たびに 1回
    }

    /// F-Z-08:名前の 付けかえ だけ。鳴らすのは `Haptics.play` の 1つの 入口
    /// (設定の オフ・倍率・全体で 40ms に 1回・録画中と うしろの ミュートを ぜんぶ 通る)。
    /// 成功と warning は 今の 手ごたえ(システムの 通知の 振動)の まま(notifySuccess / notifyWarning)。
    /// CHHaptic の success / warn に して 倍率を かけるのは、手ごたえが 変わるので 質問18 の あと。
    static func play(_ m: Moment) { Haptics.play(kind(for: m)) }

    /// 段階83:ボタンの 代わりの 小さな 振動(LTPressRules.fire が action の あとに 1回 だけ 呼ぶ)。
    /// ふつうの play と 同じ 入口(設定 ・ 40ms ・ 録画中)だが、この あと すぐ 来た 意味の ある 振動を 間引かない
    static func playFallback(_ m: Moment) { Haptics.play(kind(for: m), fallback: true) }

    /// Moment → Haptics の 種類(1対1。同じ パターンを 別の 意味に 使わない)
    static func kind(for m: Moment) -> Haptics.Kind {
        switch m {
        case .select: return .sel
        case .tap: return .tick
        case .shutter: return .shutter
        case .land: return .land
        case .opened, .posted, .success, .friend: return .notifySuccess
        case .warning: return .notifyWarning
        case .notYet: return .knock
        case .nineAM: return .nineAM
        case .sheet: return .sheet
        case .peek: return .peek
        case .react: return .react
        case .keep: return .keep
        case .friendPosted: return .friendPosted
        case .printTicket: return .printTicket
        case .tear: return .tear
        case .developingPeek: return .developingPeek
        case .pinned: return .pinned
        case .peekPile: return .peekPile
        case .chekiSoak: return .chekiSoak
        case .chekiDone: return .chekiDone
        case .enter: return .enter
        case .lensPress: return .lensPress
        case .lensDone: return .lensDone
        case .sent: return .pop
        }
    }

    // MARK: 長押し(撮る 1.5秒・ひらく おさえている 間・はじめる 1.6秒)

    private static let ramp = HapticRamp()
    static func beginHold() { ramp.start() }
    /// progress: 0〜1
    static func updateHold(progress: Double) { ramp.update(progress) }
    static func endHold() { ramp.stop() }

    /// 24時間ダイヤル:1時間 すすむ ごと(9:00 に 近づく ほど 強く)。progress 0〜1
    static func hourTick(progress: Double) {
        let p = Float(max(0, min(1, progress)))
        Haptics.play(.hour, intensity: 0.25 + 0.6 * p)
    }

    /// 絞りが 閉じながら #の 奥へ:1/5段 こえる ごと。progress 0〜1
    static func irisTick(progress: Double) {
        let p = Float(max(0, min(1, progress)))
        Haptics.play(.iris, intensity: 0.25 + 0.6 * p, sharpness: 0.4 + 0.4 * p)
    }
}

// MARK: - v152 Phase 1:仕様 4章の「名前つきの 関数」(今の Moment と そろえた 入口。意味は 1対1)
// 設定の「バイブ」が オフ なら Moment 側が 何もしない。同じ パターンを 別の 意味で 使わない。
extension LTHaptics {
    static func tick() { play(.select) }                 // タブ・タグ・日付・めくる:コツ
    static func sheet() { play(.sheet) }                 // シートが 出る/しまう:スッ
    static func tap() { play(.tap) }                     // ふつうの タップ:トン
    static func shutterRamp(progress: Double) { updateHold(progress: progress) }   // 長押し:だんだん 強く(beginHold で 始め endHold で 止める)
    static func shutter() { play(.shutter) }             // カシャッ
    static func film() { play(.land) }                   // フィルムに 入る:トン
    static func lightsOn() { play(.nineAM) }             // 9:00 の あかり
    static func developReveal() { play(.opened) }        // ひらいた:トトトン(AHAP の 本体は RevealHapticsV145)
    static func posted() { play(.posted) }               // のせる・Friend に なった・Trip に 参加:トトン
    static func tagReply() { play(.react) }              // #で 返す:ポン
    static func pinned() { play(.pinned) }               // ピンした:カチッ(ほかに 使わない)
    static func cannot() { play(.warning) }              // できない:トン、トン
    static func begin() { play(.enter) }                 // はじめる:ブイッ
    static func friendOpened() { play(.select) }         // Friend が ひらいた(9:00 の 顔):コツ(1人1回 0.7秒おき は 呼ぶ 側)
    static func friendPosted() { play(.friendPosted) }   // 見ている 間に Friend が のせた:ふわっ
}
