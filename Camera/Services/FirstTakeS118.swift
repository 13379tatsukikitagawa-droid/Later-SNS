import SwiftUI

// S118M:First Take = その日の 最初の 1枚。見ずに 撮る(ファインダーは 暗い ・ 写ルンです の ように 映像を 出さない)。
// あしたの 9:00 に、自分も 友だちも いっしょに 現像。BeReal と ちがい、そろえるのは「撮る 時刻」では なく「ひらく 時刻」。
// - いつ:その日(9:00 はじまり = LaterDay)に まだ 1枚も 撮って いない 時の カメラ。2枚目 ・ 3枚目は ふつうの カメラ
// - どれ:その日に 撮った 中で いちばん 早い 1枚(端末 ・ サーバーで 同じ 決まり。印は 持たず、撮った 時刻から 毎回 出す)
// - 見られる 時:撮った 次の 9:00 から(撮る 前の 条件なし)。それまでは 気配(6×8 の 色)も 出さない
// - 友だちには:その 人が のせた 1枚が First Take の 時 だけ「7:42のFirst Take」(サーバーの feed の firstTake)
// 数 ・ 連続の 数 ・ おくれの 字は 出さない。

enum FirstTakeRulesS118 {
    /// カメラを First Take の 形(暗い ファインダー)に するか:今日 まだ 撮って いない ・ のこりが ある
    static func isFirstTakeMode(used: Int, remaining: Int) -> Bool { used == 0 && remaining > 0 }

    /// その日の キー(9:00 はじまり。0:00〜8:59 は 前の 日)
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String { LaterDay.key(for: date, calendar: calendar) }

    /// 同じ 1枚と みなす 差(グループごとの 写し ・ 保存の 時刻の ずれ)
    static let sameShot: TimeInterval = 1.5

    /// その日の First Take の 時刻(日の キー → いちばん 早い 時刻)
    static func firstTakes(_ shots: [Date], calendar: Calendar = .current) -> [String: Date] {
        var out: [String: Date] = [:]
        for d in shots {
            let k = dayKey(d, calendar: calendar)
            if let cur = out[k], cur <= d { continue }
            out[k] = d
        }
        return out
    }

    /// その 1枚が その日の First Take か(同じ 日の 中で いちばん 早い)。shots に その 日が 無い 時は 自分 だけ = First Take
    static func isFirstTake(_ takenAt: Date, among shots: [Date], calendar: Calendar = .current) -> Bool {
        guard let first = firstTakes(shots + [takenAt], calendar: calendar)[dayKey(takenAt, calendar: calendar)] else { return true }
        return abs(first.timeIntervalSince(takenAt)) < sameShot
    }

    /// 現像される 時刻:撮った 日(9:00 はじまり)の 次の 9:00
    static func opensAt(_ takenAt: Date, calendar: Calendar = .current) -> Date {
        let start = LaterDay.start(of: takenAt, calendar: calendar)
        return calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
    }

    /// 自分の First Take が 見えるか(次の 9:00 から。撮る 前の 条件は ない)
    static func ownVisible(takenAt: Date, now: Date, calendar: Calendar = .current) -> Bool { now >= opensAt(takenAt, calendar: calendar) }

    /// 写真に 付ける 札「7:42のFirst Take」(英語 First Take · 7:42)。時刻は その 人の 端末の 時計で H:mm(12時間制の 端末でも)
    static func label(takenAt: Date, timeZone: TimeZone = .current) -> String { LTCopy.s118FtLabel(time: LTCopy.clock(takenAt, timeZone: timeZone)) }
}

// MARK: - 撮る 時の 触感(フィルムの シャッター + 巻き上げ)

/// シャッター(呼ぶ 側の .shutter)の あと、巻き上げの カチ カチ カチ → トン。今 ある 粒 だけで 作る(新しい 振動は 足さない)。
/// 設定の オフ ・ ひかえめ ・ 40ms の 間引きは Haptics.play が 見る。動画では 鳴らさない(First Take は 写真 だけ)
enum FirstTakeHapticsS118 {
    /// 巻き上げの 粒の 時刻(シャッターから)と、最後の トン
    static let windBeats: [TimeInterval] = [0.34, 0.46, 0.58]
    static let windEnd: TimeInterval = 0.74

    @MainActor static func wind() {
        for t in windBeats { DispatchQueue.main.asyncAfter(deadline: .now() + t) { Haptics.play(.click, gap: 0.1) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + windEnd) { Haptics.play(.thud) }
    }
}

// MARK: - 暗い ファインダー

/// First Take の ファインダー:映像を 出さず 黒 1色。まんなかに 小さな 光学ファインダーの 枠(まっすぐ ・ 細い 線)、
/// 上に「First Take」、下に 1行。押す じゃまを しない(シャッター ・ 音量ボタンは 今の まま)
struct FirstTakeFinderS118: View {
    var reduceMotion: Bool
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width * 0.34
            ZStack {
                Color.black
                VStack(spacing: 0) {
                    Text(LTCopy.s118FtFinderLabel)
                        .ltText(.title).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.top, 74)
                    Spacer(minLength: 12)
                    // 光学ファインダーの 枠(3:4 ・ 角丸 4 ・ 白 28%)+ まんなかの 点
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                        .frame(width: w, height: w * 4 / 3)
                        .overlay(Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4))
                    Text(LTCopy.s118FtFinderLine)
                        .ltText(.caption).foregroundStyle(LTText.secondaryInk)
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                        .padding(.horizontal, 24).padding(.top, 18)
                    Spacer(minLength: 12)
                    Spacer(minLength: 60)
                }
                .opacity(shown ? 1 : 0)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s118FtFinderA11y)
        .accessibilityIdentifier("capture.firstTake")
        .onAppear { withAnimation(LTMotion.motion(LTMotion.reveal, reduceMotion: reduceMotion)) { shown = true } }
    }
}
