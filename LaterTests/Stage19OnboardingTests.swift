import Testing
import Foundation
import UIKit
@testable import Later_再度

// 段階19:みがき1 初回設定と サインイン(F-A-14 ・ F-A-16 ・ F-A-17 ・ F-A-18)

private enum Stage19Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
}

// MARK: F-A-18 文字盤の 数字は 上向き ・ 3D の 玉は ない

@MainActor struct Stage19DialTests {
    @Test("文字盤の 数字は どの 位置 ・ どの 進みでも 上向き(角度の 合計が 0°)")
    func labelsStayUpright() {
        for total in [1, 9, 15, 24] {
            for p in stride(from: 0.0, through: 1.0, by: 0.05) {
                let dial = OBDialRulesV143.dialAngle(progress: p, total: total)
                for i in 0..<24 {
                    let sum = OBDialRulesV143.tickAngle(i) + dial + OBDialRulesV143.uprightLabelAngle(index: i, dialAngle: dial)
                    let r = sum.truncatingRemainder(dividingBy: 360)
                    #expect(abs(r) < 1e-9, "i=\(i) p=\(p) total=\(total) → \(r)")
                }
            }
        }
    }

    @Test("下の 数字(12時の 反対)も さかさまに しない")
    func bottomLabelIsNotUpsideDown() {
        // 目盛り 12 = 180°(いちばん 下)。打ち消しが ないと 180° 回って さかさまに なる
        #expect(OBDialRulesV143.tickAngle(12) == 180)
        #expect(OBDialRulesV143.uprightLabelAngle(index: 12, dialAngle: 0) == -180)
    }

    @Test("文字盤は 1時間 15° ・ 進みで 行き先の 時間 だけ 回る")
    func dialAngle() {
        #expect(OBDialRulesV143.dialAngle(progress: 0, total: 9) == 0)
        #expect(OBDialRulesV143.dialAngle(progress: 1, total: 9) == -135)
    }

    @Test("はじめるは 平らな 印(LTAppMark)だけ ・ 3D の 玉(OBHoldButton)と 前の 輪(OBGoV134)は 消した")
    func flatMarkOnly() throws {
        guard let parts = Stage19Source.text("Onboarding/V64/OnboardingV143Parts.swift"),
              let scenes = Stage19Source.text("Onboarding/V64/OnboardingS114Scenes.swift"),
              let view = Stage19Source.text("Onboarding/V64/OnboardingV64View.swift"),
              let v64 = Stage19Source.text("Onboarding/V64/OnboardingV64Parts.swift"),
              let steps = Stage19Source.text("Onboarding/V64/OnboardingV134Steps.swift"),
              let debug = Stage19Source.text("Debug/DebugRouter.swift") else { return }
        // S114:# の シャッター(平らな 印 2枚:うすい 印 + 下から たまる 印)。文字盤の ビューは 消した(決まりは OBDialRulesV143 の まま)
        #expect(scenes.contains("LTAppMark(size: s).opacity(0.2)") && scenes.contains("LTAppMark(size: s)\n                .mask(alignment: .bottom)"))
        #expect(!parts.contains("struct OBDialGoV143") && debug.contains("OBShutterGoS114("))
        for s in [view, v64, steps, debug, scenes] {
            #expect(!s.contains("OBHoldButton("))
            #expect(!s.contains("struct OBHoldButton"))
            #expect(!s.contains("OBGoV134("))
            #expect(!s.contains("struct OBGoV134"))
        }
    }
}

// MARK: F-A-14 Apple で つなぎなおす

@MainActor struct Stage19ReconnectTests {
    @Test("文は 使えない 物(友だち ・ 通知)を 1行で 言う ・ わかち書き なし")
    func copySaysWhatStops() {
        let lead = LTCopy.reconnectLead
        #expect(lead.contains("友だち"))
        #expect(lead.contains("通知"))
        #expect(!lead.contains("\n"))
        #expect(!LTCopy.reconnectTitle.contains(" "))
        #expect(!lead.contains(" "))
        #expect(!LTCopy.reconnectKeep.contains(" "))
        for w in ["なかま", "申請", "こま"] { #expect(!lead.contains(w)) }
    }

    @Test("友だちの 画面を ひらいた 時:要る 人に、1回の 起動で 1回 だけ")
    func asksOnFriendsOpen() {
        #expect(AppleReconnectRulesV19.asksOnFriendsOpen(needsReconnect: true, askedThisLaunch: false))
        #expect(!AppleReconnectRulesV19.asksOnFriendsOpen(needsReconnect: true, askedThisLaunch: true))
        #expect(!AppleReconnectRulesV19.asksOnFriendsOpen(needsReconnect: false, askedThisLaunch: false))
    }

    @Test("設定の 行は つなぐ まで だけ")
    func settingsRow() {
        #expect(AppleReconnectRulesV19.showsSettingsRow(needsReconnect: true))
        #expect(!AppleReconnectRulesV19.showsSettingsRow(needsReconnect: false))
    }

    @Test("出る 所:起動の 順番待ち ・ 友だちの 画面 ・ 設定の 行。文は 表から")
    func wiredUp() {
        guard let sheet = Stage19Source.text("Onboarding/V64/AppleReconnectSheet.swift"),
              let friends = Stage19Source.text("Today/V64/FriendsV68View.swift"),
              let settings = Stage19Source.text("Today/V134/SettingsV143.swift"),
              let launch = Stage19Source.text("App/Views/LaunchPromptsV170.swift") else { return }
        #expect(sheet.contains("LTCopy.reconnectLead"))
        #expect(!sheet.contains("Friendの しくみ"))
        #expect(friends.contains(".appleReconnectOnFriendsOpen()"))
        #expect(settings.contains("settings.appleReconnect"))
        #expect(settings.contains("AppleReconnectSheet()"))
        #expect(launch.contains("AppleReconnectGateV19.askedThisLaunch = true"))
    }
}

// MARK: F-A-16 サインインの 小さな 字

@MainActor struct Stage19SigninKickerTests {
    /// 2026-12-08(ユーザーの 指摘):見出しの 上の 小さな 1行(と ライムの 点)は 消した。見出し 1つ だけ
    @Test("サインインの 小さな 1行は ない(表にも 画面にも)・ 見出しは 今の まま")
    func kicker() {
        #expect(LTCopy.table["onboarding.signin.kicker"] == nil)
        guard let view = Stage19Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        #expect(!view.contains("onboardingSigninKicker"))
        #expect(!view.contains("OB.kicker"))
        #expect(!view.contains("\"あしたの9:00に、ひらく\""))
        #expect(view.contains("昨日を共有する"))        // 見出しは 質問17②まで 変えない
    }
}

// MARK: F-A-17 壁の 板は 焼いた フィルムの 絵

@MainActor struct Stage19FilmPanelTests {
    private let w = 40, h = 44

    private func luma(_ px: [UInt8], _ x: Int, _ y: Int) -> Double {
        let o = (y * w + x) * 4
        return 0.299 * Double(px[o]) + 0.587 * Double(px[o + 1]) + 0.114 * Double(px[o + 2])
    }

    private func bake(seed: UInt64 = 7, blur: Int = 0, grain: Double = OBFilmPanel.grainAmount) -> [UInt8] {
        let c = OBFilmPanel.rgb(0x5A5A5A)
        return OBFilmPanel.bake(top: c, bottom: c, width: w, height: h, saturation: 0.7, seed: seed, blurRadius: blur, grain: grain)
    }

    @Test("同じ seed なら 同じ 絵(1回 焼いて 使いまわせる)")
    func deterministic() {
        #expect(bake(seed: 3) == bake(seed: 3))
        #expect(bake(seed: 3) != bake(seed: 4))
    }

    @Test("ビネット:角は まんなかより 暗い")
    func vignette() {
        let px = bake(grain: 0)
        let center = luma(px, w / 2, h / 2)
        for (x, y) in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)] { #expect(luma(px, x, y) < center - 10) }
    }

    @Test("粒子が ある(無地の 板で ない)・ 黒は 浮く")
    func grainAndFade() {
        let px = bake()
        var vals: [Double] = []
        for x in 10..<30 { vals.append(luma(px, x, h / 2)) }
        let mean = vals.reduce(0, +) / Double(vals.count)
        let variance = vals.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(vals.count)
        #expect(variance > 4)
        let dark = OBFilmPanel.bake(top: OBFilmPanel.rgb(0), bottom: OBFilmPanel.rgb(0), width: 8, height: 8, saturation: 1, seed: 1, vignette: 0, grain: 0)
        #expect(dark[0] >= UInt8(OBFilmPanel.fadeFloor * 255 - 1))
    }

    @Test("色かぶりは あたたかい(灰色の 板が 赤 > 青 に なる)")
    func warmCast() {
        let px = bake(grain: 0)
        let o = ((h / 2) * w + w / 2) * 4
        #expect(px[o] > px[o + 2])
    }

    @Test("焼いた 板は 6色 × 2(ふつう ・ 白っぽい)・ 大きさは 76×84pt ・ 壁に 生の 色の 面を 使わない")
    func panels() {
        for milk in [false, true] {
            for i in 0..<6 {
                let img = OBFilmPanel.panel(index: i, milk: milk)
                #expect(img.size == OBFilmPanel.pointSize)
            }
        }
        #expect(OBFilmPanel.milkWindow.size == CGSize(width: 160, height: 160))
        // 2026-12-09:サインインの チェキの「現像の とちゅう」:焼いた 1枚 ・ 0 から うっすら 浮かび、濃く なりすぎない
        #expect(OBFilmPanel.latent.size == CGSize(width: 160, height: 160))
        // S114:サインインの フィルムの 帯は 焼いた 板 だけ(色の 面 ・ 毎コマの ぼかし なし)
        guard let src = Stage19Source.text("Onboarding/V64/OnboardingS114Roll.swift"),
              let a = src.range(of: "struct OBStripHeroS114"), let b = src.range(of: "struct OBStripBaseS114", range: a.upperBound..<src.endIndex) else { return }
        let strip = String(src[a.lowerBound..<b.lowerBound])
        #expect(strip.contains("OBFilmPanel.panel(") && strip.contains("OBFilmPanel.milkWindow") && strip.contains("OBFilmPanel.latent"))
        #expect(!strip.contains("LinearGradient(colors: [tint"))
        #expect(!strip.contains(".blur("))          // 毎コマ ぼかさない
    }
}
