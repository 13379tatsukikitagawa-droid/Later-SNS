import SwiftUI
import Testing
import UIKit
import Darwin
@testable import Later_再度

/// 段階42:撮る前の タグ画面(TagScreenV134)の 重さ ・ 隙間 ・［Shoot］。
/// 重さは メインスレッドの CPU 時間で 見る(何も しない 2秒 ・ 40回 打つ)。数字は ログ と /private/tmp/claude-501/stage42_perf.txt に 書く。
@MainActor @Suite(.serialized)
struct Stage42TagScreenPerfTests {
    private func findField(_ v: UIView) -> UITextField? {
        if let f = v as? UITextField { return f }
        for s in v.subviews { if let f = findField(s) { return f } }
        return nil
    }
    private func makeWindow(size: CGSize, _ root: some View) -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let w = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        w.frame = CGRect(origin: .zero, size: size)
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: root)
        w.makeKeyAndVisible()
        return w
    }
    private func settle(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

    /// メインスレッドが 使った CPU 時間(秒)
    private func mainCPU() -> Double {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<integer_t>.size)
        let port = mach_thread_self()
        defer { mach_port_deallocate(mach_task_self_, port) }
        let kr = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { thread_info(port, thread_flavor_t(THREAD_BASIC_INFO), $0, &count) } }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.user_time.seconds) + Double(info.user_time.microseconds) / 1e6 + Double(info.system_time.seconds) + Double(info.system_time.microseconds) / 1e6
    }
    private func idleCPU(_ seconds: Double) async -> Double {
        let a = mainCPU(); await settle(seconds); return mainCPU() - a
    }
    private func log(_ line: String) {
        print("STAGE42 " + line)
        let url = URL(fileURLWithPath: "/private/tmp/claude-501/stage42_perf.txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private struct Host: View {
        @State var tags: [String] = []
        var body: some View { TagScreenV134(left: 2, tags: $tags, placeProvider: CapturePlaceProvider()) }
    }

    @Test func 重さを_はかる() async throws {
        UserDefaults.standard.set(true, forKey: "debugNoFocus")
        defer { UserDefaults.standard.removeObject(forKey: "debugNoFocus") }
        // くらべる ため:黒い 画面だけ
        let base = makeWindow(size: CGSize(width: 390, height: 844), Color.black)
        await settle(0.6)
        let baseCPU = await idleCPU(2)
        base.isHidden = true

        let w = makeWindow(size: CGSize(width: 390, height: 844), Host())
        defer { w.isHidden = true }
        await settle(1.0)
        let idle = await idleCPU(2)
        // キーボードが 出た 時の 高さ(844 - 336)
        w.frame = CGRect(x: 0, y: 0, width: 390, height: 508); w.layoutIfNeeded()
        await settle(0.6)
        let idleKB = await idleCPU(2)
        // 40回 打つ(字が かわる たびに 画面を 描きなおす)
        let f = try #require(findField(w))
        let t0 = mainCPU(); let c0 = CFAbsoluteTimeGetCurrent()
        for i in 0..<40 {
            f.text = String(repeating: "a", count: i % 10 + 1)
            f.sendActions(for: .editingChanged)
            w.layoutIfNeeded()
            await settle(0.016)
        }
        let typing = mainCPU() - t0
        let typingWall = CFAbsoluteTimeGetCurrent() - c0
        log(String(format: "base idle2s=%.3f | tag idle2s=%.3f (kb %.3f) | typing40 cpu=%.3f wall=%.3f", baseCPU, idle, idleKB, typing, typingWall))
        #expect(idle >= 0)
    }
}

private enum Stage42Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
    /// コメントを のぞいた コードの 行
    static func code(_ path: String) -> String? {
        text(path).map { $0.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") && !$0.trimmingCharacters(in: .whitespaces).hasPrefix("///") }.joined(separator: "\n") }
    }
}

@MainActor
struct Stage42TagScreenLayoutTests {
    @Test("［撮る］は 日本語(段階77:となりの「つけずに撮る」と そろえる)・読み上げも 日本語")
    func shootTitleIsJapanese() {
        #expect(LTCopy.tagShoot == "撮る")        // 段階77:となりの「つけずに撮る」と そろえて 日本語(英語の 表は "Shoot")
        #expect(LTCopy.tagShootA11y == "撮る")
    }

    @Test("［Shoot］は 光らない ・ 毎コマ 描かない(グロー ・ 呼吸 ・ 光の 帯 なし)・ 段 + しずむ")
    func shootButtonIsStatic() throws {
        guard let src = Stage42Source.code("DesignSystem/ShotButtonV158.swift") else { return }
        for bad in [".shadow(", "PausableTimeline", "TimelineView", "RadialGradient", "LinearGradient", "repeatForever"] {
            #expect(!src.contains(bad), "ShotButton に \(bad) が のこって いる")
        }
        #expect(src.contains("HVLedgePress"))
        #expect(ShotButtonSpecV158.height >= 44)
        guard let tag = Stage42Source.code("Camera/Views/TagScreenV134.swift") else { return }
        #expect(!tag.contains("ShotGlowV158"), "下の ライムの 光が のこって いる")
        #expect(!tag.contains("MusicPick? = MusicDraft.load()"), "曲を @State の 初期値で 読んで いる")
        #expect(!tag.contains("UIScreen.main"))
    }

    @Test("候補の 段数は 実際の 高さで 決める(1行の お題で 1段 へらさない)")
    func rowsFitMeasuredHeader() {
        // iPhone 16 + キーボード:かたまりの 上 ・ 下を のぞいた 高さ ≒ 375 ・ お題 1行の かたまり ≒ 146
        #expect(TagLayoutRules.fitRows(height: 375, header: 146, fallback: 1) == 2)
        // 見積もり(お題 2行)だと 1段に なって いた
        #expect(TagLayoutRules.rows(forHeight: 375, hasTags: false) == 1)
        #expect(TagLayoutRules.fitRows(height: 674, header: 146, fallback: 1) == 3)
        #expect(TagLayoutRules.fitRows(height: 200, header: 146, fallback: 3) == 1)        // 0段には しない
        #expect(TagLayoutRules.fitRows(height: 674, header: 0, fallback: 2) == 2)          // まだ はかって いない 時は 見積もり
        // 高さが へる ほど 段は へる(ふえない)
        var last = 4
        for h in stride(from: 800.0, through: 150.0, by: -10.0) {
            let n = TagLayoutRules.fitRows(height: h, header: 146, fallback: 3); #expect(n <= last && n >= 1); last = n
        }
    }

    @Test("候補が 入る 時、のこる 空きは 1段 ぶん より 小さい(大きな 隙間を 作らない)")
    func leftoverIsLessThanARow() {
        for h in stride(from: 300.0, through: 520.0, by: 4.0) {
            let n = TagLayoutRules.fitRows(height: h, header: 146, fallback: 1)
            let used = TagLayoutRules.top + TagLayoutRules.minTopGap + 146 + TagLayoutRules.marqueeGap + TagLayoutRules.marqueeHeight(rows: n)
            if n < 3, used <= h { #expect(h - used < TagLayoutRules.marqueeRow + TagLayoutRules.rowSpacing, "高さ \(h):\(h - used)pt あまる") }
        }
        #expect(TagLayoutRules.keyboardGap <= 8)
        #expect(TagLayoutRules.restGap <= 40)
    }

    @Test("流れる 候補の 1組は 中身が 同じ なら 描きなおさない(onTap は くらべない)")
    func tapeSetIsEquatable() {
        let a = MarqueeTapeSet(words: ["a", "b"], selected: [], shakeCounts: [:], coordinateSpaceName: "s", glass: true, rowHeight: 52, onTap: { _, _ in })
        let b = MarqueeTapeSet(words: ["a", "b"], selected: [], shakeCounts: [:], coordinateSpaceName: "s", glass: true, rowHeight: 52, onTap: { _, _ in print("x") })
        let c = MarqueeTapeSet(words: ["a", "b"], selected: ["a"], shakeCounts: [:], coordinateSpaceName: "s", glass: true, rowHeight: 52, onTap: { _, _ in })
        #expect(a == b)
        #expect(a != c)
    }

    @Test("日付の 字は 同じ 書き方のまま")
    func dayLabelUnchanged() {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 7; c.hour = 12
        let d = Calendar.current.date(from: c)!
        #expect(HomeV134Rules.dayLabel(d) == "12.07 MON")
    }
}
