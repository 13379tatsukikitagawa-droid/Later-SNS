import SwiftUI

// Trip の Recap（みんなの写真を自動でつなぐ）— 参考実装（指示書 4-20 / スクショ 82, 87〜89）
//
// 場面と長さ（1日ぶんで約12秒）
//   1. タイトル 2.2秒：うしろに写真9枚をぼかして並べる／「LATTAG TRIP RECAP」・コード（OSA）・行き先・期間・人数
//   2. DAY 1.3秒：紙の色（#F4F2EC）に「DAY 1」と日付（Space Mono）
//   3. 写真 1.1秒ずつ：チェキの枠で上から落ちてくる（交互に ±2.5°）＋「だれ・どこ」のガラスのチップ
//      1日だけの Recap：その日の写真から3枚おきに最大6枚／Trip ぜんぶ：1日3枚 × 最大3日
//   4. みんなの1日 2.3秒：12枚のグリッドが 0.07秒ずつずれて出る＋「みんなの1日目」
//   5. おわり：#・行き先・「18枚 · 4人で撮った」＋［もう一度］［保存］［ストーリー］
// 操作：タップ（スペースキー）で一時停止／再開。×で、開いた場所（Tripの中の、その日）に戻る
// 上に場面の数だけ細いバー。「視差効果を減らす」の時は、落ちる動きをやめてフェードだけ
// Recap は 1日目の写真がひらく朝にできる。それより前に押した時は .warning ＋「Recapは、1日目の写真がひらく朝にできます」
// 自分で起こしたことではないので、再生中は振動させない（一時停止のタップだけ .select）

struct RecapPhoto: Identifiable, Hashable {
    let id: String
    let image: Image
    let takenBy: String      // 表示名（端末の中だけで使う。ログ・分析には入れない）
    let place: String        // 区・市・町・村まで
    let time: String         // "17:12"
    static func == (a: RecapPhoto, b: RecapPhoto) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum RecapScene: Hashable {
    case title(all: [RecapPhoto])
    case day(number: Int, date: Date)
    case photo(RecapPhoto, index: Int)
    case grid([RecapPhoto], dayNumber: Int?)
    case end(count: Int)

    var seconds: Double {
        switch self {
        case .title: return 2.2
        case .day: return 1.3
        case .photo: return 1.1
        case .grid: return 2.3
        case .end: return 0
        }
    }

    /// days：[(日にち番号, 日付, その日の写真)]。oneDay が true なら、その日だけの Recap
    static func build(days: [(number: Int, date: Date, photos: [RecapPhoto])], oneDay: Bool) -> [RecapScene] {
        let all = days.flatMap { $0.photos }
        var out: [RecapScene] = [.title(all: all)]
        var i = 0
        for d in days.prefix(3) {
            out.append(.day(number: d.number, date: d.date))
            let picks = d.photos.enumerated().filter { $0.offset % 3 == 0 }.map { $0.element }.prefix(oneDay ? 6 : 3)
            for p in picks { out.append(.photo(p, index: i)); i += 1 }
        }
        out.append(.grid(Array(all.prefix(12)), dayNumber: oneDay ? days.first?.number : nil))
        out.append(.end(count: all.count))
        return out
    }
}

@MainActor
final class RecapModel: ObservableObject {
    @Published private(set) var index = 0
    @Published private(set) var sceneProgress: Double = 0
    @Published private(set) var paused = false
    let scenes: [RecapScene]
    private let clock = FrameClock()

    init(scenes: [RecapScene]) {
        self.scenes = scenes
        clock.onFrame = { [weak self] dt in self?.advance(dt) }
    }

    var isEnded: Bool { if case .end = scenes[index] { return true } else { return false } }

    func play() { paused = false; clock.start() }
    func stop() { clock.stop() }
    func restart() { index = 0; sceneProgress = 0; play() }

    func togglePause() {
        guard !isEnded else { return }
        LattagHaptics.shared.play(.select)
        paused.toggle()
    }

    private func advance(_ dt: Double) {
        guard !paused, !isEnded else { return }
        let s = scenes[index].seconds
        sceneProgress += dt / s
        if sceneProgress >= 1 {
            sceneProgress = 0
            index = min(index + 1, scenes.count - 1)
        }
    }

    /// 上の細いバー（おわりの場面の分は出さない）。0〜1
    func barFill(_ k: Int) -> Double { k < index ? 1 : (k == index ? sceneProgress : 0) }
    var barCount: Int { scenes.count - 1 }
}

// 保存（9:16・約12秒の動画）は、同じ場面を AVAssetWriter で書き出す。音楽はつけない（つけるかは指示書 6 で確認）。
// ストーリーへは、書き出した動画を共有シートで渡す（Instagram のストーリーへの共有は今のアプリのやり方に合わせる）。
