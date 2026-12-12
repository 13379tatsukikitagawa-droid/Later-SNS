import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// S112:0人の Home の 封筒(登場の 流れ ・ 傾き ・ 押す ・ 送る ・ 紙 ・ 封蝋 ・ 切手)

private enum S112Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
    /// spec/HAPTICS.md の 20種類
    static let haptics20: Set<String> = ["tick", "sel", "pop", "click", "soft", "thud", "warn", "success", "shutter", "land", "heart", "projector",
                                         "buzz", "rumble", "vui", "notch", "edge", "stretch", "knock", "sig"]
}

struct S112EnvelopeIntroTests {
    typealias I = ZeroEnvelopeIntroS110

    @Test("登場の 順番:紙 → 切手 → 封蝋 → 消印 → 光。前の 段が おわる 前に 次が 始まる ・ 3秒 以内")
    func order() {
        #expect(I.steps.map({ $0.stage }) == [.settled, .stuck, .sealed, .stamped, .done])
        let at = I.steps.map({ $0.at })
        #expect(at.first == 0 && zip(at, at.dropFirst()).allSatisfy { $0 < $1 })
        #expect(I.stickAt < I.settleDuration && I.sealAt < I.settleDuration)            // 重なって 1つの 流れ
        #expect(I.sheenAt + I.sheenDuration < 3)
        #expect(I.steps.map({ $0.haptic }) == [nil, .soft, .thud, .tick, nil])
        for h in I.steps.compactMap({ $0.haptic }) { #expect(S112Source.haptics20.contains(h.rawValue), "\(h)") }
    }

    @Test("段ごとの 形:切手は stuck まで 見えない ・ 封蝋は sealed まで ・ 消印は stamped まで。done は ふだんの 封筒と 同じ")
    func stages() {
        #expect(I.postageOpacity(.settled) == 0 && I.postageOpacity(.stuck) == 1 && I.sealOpacity(.stuck) == 0)
        #expect(I.sealOpacity(.sealed) == 1 && I.stampOpacity(.sealed) == 0 && I.stampOpacity(.stamped) == 1)
        let d = I.Stage.done
        #expect(I.postageLift(d) == 0 && I.postageScale(d) == 1 && I.postageSpin(d) == 0)
        #expect(I.sealSpin(d) == 0 && I.stampSpin(d) == 0 && I.sealScale(d) == 1 && I.stampScale(d) == 1)
        #expect(I.paperOffset(d) == 0 && I.paperScale(d) == 1 && I.paperExtraTilt(d) == 0 && I.paperOpacity(d) == 1)
        #expect(I.sealScale(.hidden) > 1 && I.postageScale(.hidden) > 1 && I.postageLift(.hidden) < 0)
    }

    @Test("視差効果を減らす:登場なし ・ 飛ばない ・ 傾かない ・ 押した 時は 切りかえ だけ")
    func reduceMotion() {
        #expect(!I.shouldPlay(intro: true, reduceMotion: true, alreadyPlayed: false))
        #expect(!ZeroEnvelopeSendS112.flies(reduceMotion: true) && ZeroEnvelopeSendS112.flies(reduceMotion: false))
        #expect(!ZeroEnvelopeTiltS112.runs(onScreen: true, covered: false, reduceMotion: true, resting: true))
        #expect(ZeroEnvelopeMotionV172.press(reduceMotion: true) == nil && ZeroEnvelopeMotionV172.release(reduceMotion: true) == nil)
        #expect(ZeroEnvelopeMotionV172.release(reduceMotion: false) != nil)
    }
}

struct S112EnvelopeTiltTests {
    typealias T = ZeroEnvelopeTiltS112

    @Test("傾きは 見えて いて 止まって いる 時 だけ(画面の 外 ・ 上に シート ・ 登場中 ・ 送る 間は 止める)")
    func runs() {
        #expect(T.runs(onScreen: true, covered: false, reduceMotion: false, resting: true))
        #expect(!T.runs(onScreen: false, covered: false, reduceMotion: false, resting: true))
        #expect(!T.runs(onScreen: true, covered: true, reduceMotion: false, resting: true))
        #expect(!T.runs(onScreen: true, covered: false, reduceMotion: false, resting: false))
    }

    @Test("紙の 光は まっすぐ なら 0 ・ 傾けた ぶん 強く(上限 0.28)・ 逆へ 流れる。角度は 小さい")
    func gleam() {
        #expect(T.gleam((0, 0)) == 0)
        #expect(T.gleam((0.3, 0)) > 0 && T.gleam((1, 1)) <= 0.28 + 1e-9)
        #expect(T.gleamShift((0.5, 0)).width < 0 && T.gleamShift((0, -0.5)).height > 0)
        let rest = T.sealShift((0, 0))
        #expect(rest.width < 0 && rest.height < 0)                                     // 封蝋の つやは 左上
        #expect(T.yaw <= 8 && T.pitch <= 6)
    }
}

struct S112EnvelopeSendTests {
    typealias S = ZeroEnvelopeSendS112

    @Test("送る:持ち上がる → 飛んで 消える → 下から 置かれる。行き先は 持ち上がり おわりに ひらく ・ シートが 出なければ もどる")
    func phases() {
        #expect(S.offset(.rest) == .zero && S.scale(.rest) == 1 && S.spin(.rest) == 0 && S.opacity(.rest) == 1)
        #expect(S.offset(.lift).height < 0 && S.scale(.lift) > 1 && S.opacity(.lift) == 1)
        #expect(S.offset(.away).height < 0 && S.offset(.away).width > 0 && S.opacity(.away) == 0)
        #expect(S.offset(.returning).height > 0 && S.opacity(.returning) == 0)
        #expect(S.actionAt == S.liftDuration && S.actionAt > 0 && S.actionAt < 0.3)
        #expect(S.fallback > S.awayDuration)
        #expect(S112Source.haptics20.contains(S.haptic.rawValue))
        #expect(ZeroEnvelopeMotionV172.pressScale < 1 && ZeroEnvelopeMotionV172.pressScale > 0.95)
        #expect(ZeroEnvelopeMotionV172.contactPressed > ZeroEnvelopeMotionV172.contactRest)
    }
}

struct S112EnvelopeShapeTests {
    @Test("ふたの 型押しは ふたの 中 ・ 先は ふたの 先より 上 ・ 目盛りは 10本(3時 ・ 9時は 字に かかるので なし)・ ろうは 円に 近い")
    func shapes() {
        let r = CGRect(x: 0, y: 0, width: 328, height: 96)
        let e = ZeroFlapEmbossS112(inset: 7).path(in: r).boundingRect
        #expect(e.minX > 0 && e.maxX < 328 && e.minY >= 7 - 0.01 && e.maxY < 96 - 7)
        let ticks = ZeroSealTicksS112(length: 1.5).path(in: CGRect(x: 0, y: 0, width: 30, height: 30))
        #expect(!ticks.isEmpty && ticks.boundingRect.width <= 30.01)
        #expect(ZeroSealTicksS112.hours.count == 10 && !ZeroSealTicksS112.hours.contains(0) && !ZeroSealTicksS112.hours.contains(6))
        let wax = ZeroWaxShapeV172().path(in: CGRect(x: 0, y: 0, width: 100, height: 100)).boundingRect
        #expect(abs(wax.width - 100) < 10 && abs(wax.height - 100) < 10)
    }
}

struct S112EnvelopeSourceTests {
    @Test("ソース:くり返さない ・ ぼかしの 半径を 動かさない ・ ライムは 切手 1つ ・ 紙の 絵は 1回 だけ ・ 中から 何も 出さない ・ 押した 行き先は 前の まま")
    func rules() {
        guard let zero = S112Source.text("Today/V172/ZeroFriendsHomeV172.swift"),
              let s112 = S112Source.text("Today/V172/ZeroEnvelopeS112.swift"),
              let home = S112Source.text("Today/V134/HomeV134View.swift") else { return }
        for bad in ["repeatForever", "TimelineView", "PhaseAnimator", "keyframeAnimator", "Double.random", "CGFloat.random", "UIScreen.main", "Canvas {"] {
            #expect(!s112.contains(bad), "\(bad)")
        }
        // ぼかしは 決まった 半径 だけ(傾き ・ 段 ・ 送る ・ 押す で 変えない)
        for (name, src) in [("zero", zero), ("s112", s112)] {
            for line in src.split(separator: "\n") where line.contains("blur(radius:") {
                for v in ["tilt", "intro", "stage", "send", "pressed ?", "lift"] { #expect(!line.contains(v), "\(name): \(line)") }
            }
        }
        #expect(zero.components(separatedBy: "LTColor.lime)").count - 1 == 1 && !s112.contains("LTColor.lime"))
        #expect(s112.contains("@MainActor static let laid: UIImage") && s112.contains("@MainActor static let inkWear: UIImage"))
        // 封筒は いつも 閉じて いる(ユーザーの 決定 2026-12-08)
        for gone in ["Cheki", "Letter", "letter", "Liner"] { #expect(!s112.contains(gone), "\(gone)") }
        // 押した 行き先は 前の まま(よぶ シート / お知らせ)・ 視差効果を減らす では すぐ ひらく
        #expect(zero.contains("Button { sendTapped() }") && zero.contains("let open = { state.inbox ? onInbox() : onInvite() }"))
        #expect(zero.contains("guard S.flies(reduceMotion: reduceMotion) else { open(); return }"))
        #expect(home.contains("onInvite: { actions.openInviteCard() }, onInbox: { actions.openRequests() }"))
        // 傾きは 既存の GlassTilt ・ 見えて いる 間 だけ
        #expect(zero.contains("tilt = GlassTilt()") && zero.contains("tilt?.stop()"))
        #expect(!zero.contains("CMMotionManager") && !s112.contains("CMMotionManager"))
    }
}
