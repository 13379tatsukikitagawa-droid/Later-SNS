import Foundation
import CoreGraphics
import UIKit

// v159:Friend 0人の Home「C 奥から来る」の 式。正解:Reference/v159/DESIGN_SPEC_v159_zero_friends_C.md の 2・5
// 16枚の チェキが 奥(z = -1500)から 手前(z = +540)へ 11秒で 1周。見え方は 遠近(perspective 700):倍率 s = 700 / (700 - z)

enum PileMathV159 {
    static let count = 16
    static let loop: Double = 11
    static let perspective: Double = 700
    static let zStart: Double = -1500, zEnd: Double = 540
    static let stageHeight: CGFloat = 470        // v162:520 → 470(見出しを なくした ぶん。チェキの 式は 舞台の 高さの 割合なので そのまま)
    /// v170:小さな 画面(高さ 700pt 以下 = iPhone SE など)だけ 舞台を 詰めて、［撮って招待］が 下の「今日の フィルム」バーに かくれ ないように する。iPhone 16 などは 470 の まま
    static let compactStageHeight: CGFloat = 430
    static func stageHeight(screenHeight: CGFloat) -> CGFloat { screenHeight <= 700 ? compactStageHeight : stageHeight }
    @MainActor static var currentStageHeight: CGFloat { stageHeight(screenHeight: UIScreen.main.bounds.height) }
    static let cardWidth: CGFloat = 120
    static let heroWidth: CGFloat = 150

    struct Slot: Equatable { var px: Double; var py: Double; var rot: Double; var delay: Double }

    /// 置き場所(i = 0〜15)
    static func slot(_ i: Int) -> Slot {
        let a = (Double(i) * 22.5 + (i % 2 == 1 ? 9 : -7)) * Double.pi / 180
        let r = 130 + Double(i % 3) * 38
        return Slot(px: cos(a) * r, py: sin(a) * r * 0.86, rot: Double((i * 37) % 31 - 15), delay: Double((i * 5) % 16) * 11 / 16)
    }

    /// 4枚に 1枚(i % 4 == 1)は 封を した チェキ
    static func isSealed(_ i: Int) -> Bool { i % 4 == 1 }

    struct Flight: Equatable {
        var progress: Double      // 0〜1
        var z: Double
        var scale: Double
        var opacity: Double
        var rotation: Double      // 度
    }

    static func scale(z: Double) -> Double { perspective / (perspective - z) }

    /// 時刻 `time`(秒)の ときの i 枚目
    static func flight(_ i: Int, time: Double) -> Flight {
        let s = slot(i)
        var t = ((time + s.delay) / loop).truncatingRemainder(dividingBy: 1)
        if t < 0 { t += 1 }
        let z = zStart + t * (zEnd - zStart)
        let o: Double = t < 0.14 ? t / 0.14 : (t <= 0.82 ? 1 : max(0, (1 - t) / 0.18))
        return Flight(progress: t, z: z, scale: scale(z: z), opacity: o, rotation: s.rot + 28 * t)
    }

    /// 動きを 減らす 設定:止まった 形(z = -1200 + ((i*7)%16)*105・濃さ 1・傾きは そのまま)
    static func still(_ i: Int) -> Flight {
        let z = -1200 + Double((i * 7) % 16) * 105
        return Flight(progress: 0, z: z, scale: scale(z: z), opacity: 1, rotation: slot(i).rot)
    }

    /// 指の 位置(ステージの 中の 0〜1)→ 奥行きの 中心(横 35〜65%・縦 40〜64%)。指が なければ 50% / 52%
    static func origin(finger: CGPoint?) -> CGPoint {
        guard let f = finger else { return CGPoint(x: 0.5, y: 0.52) }
        let x = min(1, max(0, f.x)), y = min(1, max(0, f.y))
        return CGPoint(x: 0.35 + x * 0.30, y: 0.40 + y * 0.24)
    }

    /// 中心(画面の 点)。stage の 大きさ × 比率
    static func center(origin: CGPoint, stage: CGSize) -> CGPoint { CGPoint(x: stage.width * origin.x, y: stage.height * origin.y) }

    /// i 枚目の 中心の 位置(画面の 点)= 中心 + (px, py) × 倍率
    static func position(_ i: Int, flight f: Flight, center: CGPoint) -> CGPoint {
        let s = slot(i)
        return CGPoint(x: center.x + s.px * f.scale, y: center.y + s.py * f.scale)
    }

    /// 通知の 見本:6秒ごとに ふわっと 出る(0〜6%・96〜100% は 消えて いる / 14〜86% は 出ている)。戻り値 = (濃さ, 下への ずれ)
    static func notice(time: Double) -> (opacity: Double, dy: Double) {
        let p = (time / 6).truncatingRemainder(dividingBy: 1)
        func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }
        let k: Double
        if p < 0.06 { k = 0 } else if p < 0.14 { k = ease((p - 0.06) / 0.08) } else if p <= 0.86 { k = 1 } else if p < 0.96 { k = 1 - ease((p - 0.86) / 0.10) } else { k = 0 }
        return (k, -8 * (1 - k))
    }

    /// 「だれ？」の 光(2.6秒で 強まって もどる)0→1→0
    static func heroGlow(time: Double) -> Double { 0.5 - 0.5 * cos(2 * Double.pi * (time / 2.6).truncatingRemainder(dividingBy: 1)) }
    /// 奥の 中心の 光(5秒で ゆっくり 息を する:50% で opacity .6・scale 1.04)
    static func aura(time: Double) -> (opacity: Double, scale: Double) {
        let b = 0.5 - 0.5 * cos(2 * Double.pi * (time / 5).truncatingRemainder(dividingBy: 1))
        return (1 - 0.4 * b, 1 + 0.04 * b)
    }
}

/// 同梱の サンプル写真(顔の 写らない 景色・物。ユーザーの 写真・知らない 人の 顔は 使わない)
enum PileSamplesV159 {
    /// Media.xcassets の SampleScene_*(夕やけ・ケーキと カメラ・電車の まど・自販機・教室)
    static let names = ["SampleScene_b", "SampleScene_e", "SampleScene_a", "SampleScene_f", "SampleScene_c"]
    static let captions = ["放課後", "夜のコンビニ", "帰り道", "テスト前", "ケーキ", "部活", "海いきたい", "文化祭", "花火", "いつもの", "雨", "おそろい"]

    static func photoName(_ i: Int) -> String { names[i % names.count] }
    static func caption(_ i: Int) -> String { captions[i % captions.count] }
    /// 右下の 日付スタンプ:封を した チェキは あしたの 日付・ひらいた チェキは きのう 以前(1〜9日 まえ)
    static func stamp(_ i: Int, today: Date = Date(), calendar: Calendar = .current) -> String {
        let off = isSealedIndex(i) ? 1 : -(1 + (i % 9))
        let d = calendar.date(byAdding: .day, value: off, to: today) ?? today
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "'%02d %02d %02d", (c.year ?? 2026) % 100, c.month ?? 1, c.day ?? 1)
    }
    private static func isSealedIndex(_ i: Int) -> Bool { PileMathV159.isSealed(i) }
}

/// v162:舞台の 上の 暗い グラデーション(②d より 弱い)。上から:0% で 黒 50% → 24% で 0 → 66% で 0 → 86% で 黒 55% → 100% で 黒
enum PileScrimV162 {
    static let stops: [(opacity: Double, at: Double)] = [(0.5, 0), (0, 0.24), (0, 0.66), (0.55, 0.86), (1, 1)]
    /// 「だれ？」の チェキの 日付:端末の きょう + 1日(あしたの 日付)。0:00 を すぎたら 次の 日に なる
    static func tomorrow(_ now: Date = Date(), calendar: Calendar = .current) -> Date { calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400) }
    static let caption = "9:00、だれと見る？"
}
