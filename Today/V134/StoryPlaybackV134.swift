import SwiftUI
import UIKit

// F-B-02(段階2):ストーリー(友だちの 写真・StoryV134View)と 自分の きのうの ビューア(MyYesterdayViewerV143)で 同じ 部品。
//  ・止まるのは 指で おさえて いる 間 だけ(onPressingChanged)と、下に 引いて いる 間。指を はなすと もどる
//  ・めくったら(つぎ・前・つぎの 人)止まりは のこさない。長く おさえて はなした 時は めくらない(タップ だけが めくる)
//  ・VoiceOver・スイッチコントロールの 時は 自動で 進めない。写真の 所は 1つの「調整できる」要素で、上下スワイプで 前後に めくる。
//    名前(ラベル)= 見えて いる 名前(友だちの 名前・自分は「あなた」)・ 値 = のこり「2枚目。16時間20分待った」。
//    別の 人へ めくった 時は めくった あとに 読まれるのが 値 だけ なので、その 時だけ 値の 頭に 名前を 入れる「れな。1枚目。…」
//  止め方の 見本:ReleaseRevealV89View の .onLongPressGesture(minimumDuration: 60, …, onPressingChanged:)

/// 進み(画面から 切りはなして テストする・LaterTests/Stage02FixesTests)
struct StoryPlaybackV134: Equatable {
    /// 1枚 4.8秒
    static let seconds = 4.8
    /// これより 長く おさえたら「止める」。はなしても めくらない
    static let holdLimit: TimeInterval = 0.3

    /// いまの 1枚の 進み(0〜1)
    var progress = 0.0
    /// 指で おさえて いる
    private(set) var holding = false
    /// 下に 引いて いる(とじる 手前)
    var dragging = false
    private(set) var pressStart: Date?
    private(set) var pressEnd: Date?

    var paused: Bool { holding || dragging }

    /// 自動で 進める か(VoiceOver・スイッチコントロールの 時は 進めない = 自分で めくる)
    static func autoAdvances(voiceOver: Bool, switchControl: Bool) -> Bool { !voiceOver && !switchControl }
    /// いまの 端末の 設定で(とちゅうで オン / オフ しても 次の コマから 合わせる)
    static var autoAdvancesNow: Bool { autoAdvances(voiceOver: UIAccessibility.isVoiceOverRunning, switchControl: UIAccessibility.isSwitchControlRunning) }

    /// 時間を dt 進める。1枚 おわったら true(呼ぶ 側が つぎへ)。blocked = 呼ぶ 側の 都合で 止める 間(消す 確認・読みこみ前)
    /// 段階40:seconds = この 1枚の 長さ(動画は 終わるまで ・ 上限 10秒 = ShotVideoRules.storySeconds)
    mutating func tick(_ dt: TimeInterval, autoAdvance: Bool, blocked: Bool = false, seconds: Double = Self.seconds) -> Bool {
        guard autoAdvance, !paused, !blocked, dt > 0 else { return false }
        progress = min(1, progress + dt / max(0.1, seconds))
        return progress >= 1
    }

    /// 指を おいた(true)/ はなした・ずれた(false)
    mutating func press(_ down: Bool, at now: Date = Date()) {
        holding = down
        if down { pressStart = now; pressEnd = nil } else { pressEnd = now }
    }

    /// 指を はなした 時の タップで めくる か(長く おさえた あとは めくらない)。
    /// 前の おさえ が とっくに おわって いる(この タップでは おさえ が 来なかった)時は タップ
    func isTap(at now: Date = Date()) -> Bool {
        guard let s = pressStart else { return true }
        if let e = pressEnd, now.timeIntervalSince(e) > Self.holdLimit { return true }
        return (pressEnd ?? now).timeIntervalSince(s) < Self.holdLimit
    }

    /// めくった。進みを 0 に して、止まりは のこさない
    mutating func turned() { progress = 0; holding = false; dragging = false }

    /// 読み上げの 値「2枚目。16時間20分待った」(待った 時間は ひらいた 写真 だけ)。note は 最後に そえる 1語(例「自分だけ」)。
    /// name は 別の 人へ めくった 直後 だけ わたす(ラベルの 名前は めくった あとに 読まれない ため)→「れな。1枚目。…」
    static func spokenValue(name: String? = nil, index: Int, captured: Date?, opened: Bool, note: String? = nil, calendar: Calendar = .current) -> String {
        var parts: [String] = []
        if let name, !name.isEmpty { parts.append(name) }
        parts.append(String(localized: "\(index + 1)枚目"))
        if opened, let c = captured { parts.append(HomeV134Rules.waitedSpoken(captured: c, calendar: calendar)) }
        if let note, !note.isEmpty { parts.append(note) }
        return parts.joined(separator: "。")
    }

    /// まだ ひらいて いない 人の 値(画面の「◯◯は、まだひらいていません」と 同じ。名前は 別の 人へ めくった 直後 だけ)
    static func pendingValue(name: String? = nil) -> String {
        guard let name, !name.isEmpty else { return String(localized: "まだひらいていません") }
        return String(localized: "\(name)は、まだひらいていません")
    }
}

/// 写真の 上の 押す 所(左 40% = 前 ・ 右 60% = 次)。おさえて いる 間は 止まる。
/// 読み上げでは 1つの 要素(名前 = 見えて いる 名前「ようこ」・値「2枚目。16時間20分待った」)。上下スワイプ = つぎ / 前、ダブルタップ = つぎ
struct StoryTapZonesV134: View {
    @Binding var playback: StoryPlaybackV134
    /// 見えて いる 名前(友だちの 名前・自分の きのうは「あなた」)
    var label: String
    /// のこり(StoryPlaybackV134.spokenValue / pendingValue)
    var value: String
    var onBack: () -> Void
    var onNext: () -> Void

    var body: some View {
        GeometryReader { g in
            Color.clear.contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { p in
                    guard playback.isTap() else { return }
                    if p.x < g.size.width * 0.4 { onBack() } else { onNext() }
                }
                // 指が 10pt より 動いたら 止めない(下に 引いて とじる 方へ ゆずる。引いて いる 間は dragging で 止まる)
                .onLongPressGesture(minimumDuration: 60, maximumDistance: 10, perform: {}, onPressingChanged: { playback.press($0) })
        }
        .padding(.top, 110)
        .accessibilityElement()
        .accessibilityIdentifier("story.photo")             // UI テスト(LaterUITests/StoryPressUITests)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAction { onNext() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onNext()
            case .decrement: onBack()
            @unknown default: break
            }
        }
    }
}
