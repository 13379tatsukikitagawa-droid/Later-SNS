import Testing
import Foundation
@testable import Later_再度

struct HandleRulesTests {
    @Test func 正規化() {
        #expect(HandleRules.normalize("Ｙui_0612") == "yui_0612")
        #expect(HandleRules.normalize("ゆい!") == "")
    }
    @Test func きまり() {
        #expect(HandleRules.validate("yui_0612") == nil)
        #expect(HandleRules.validate("ab") == .tooShort)
        #expect(HandleRules.validate(String(repeating: "a", count: 21)) == .tooLong)
        #expect(HandleRules.validate(".abc") == .dotEdge)
        #expect(HandleRules.validate("abc.") == .dotEdge)
        #expect(HandleRules.validate("a..b") == .doubleDot)
        #expect(HandleRules.validate("123456") == .allDigits)
        #expect(HandleRules.validate("admin") == .reserved)
        #expect(HandleRules.validate("lattag_official") == .reserved)
    }
    @Test func 候補は規則を満たす() {
        let s = HandleRules.suggestions(fromName: "ゆい", now: Date(timeIntervalSince1970: 1_763_424_000))
        #expect(!s.isEmpty)
        #expect(s.allSatisfy { HandleRules.validate($0) == nil })
        #expect(s[0].hasPrefix("yui"))
    }
    @Test func 十四日() {
        let now = Date()
        #expect(HandleRules.daysUntilChange(lastChange: nil, now: now) == 0)
        #expect(HandleRules.daysUntilChange(lastChange: now.addingTimeInterval(-5 * 86400), now: now) == 9)
        #expect(HandleRules.daysUntilChange(lastChange: now.addingTimeInterval(-20 * 86400), now: now) == 0)
    }
}

struct DirectoryNameKeyTests {
    @Test func カタカナはひらがなと同じ() {
        #expect(DirectoryNameKey.make("ユイ") == DirectoryNameKey.make("ゆい"))
        #expect(DirectoryNameKey.make("Yui Chan") == "yuichan")
    }
}

struct QRHandleParseTests {
    @Test func lattagURLからIDを読む() {
        #expect(FriendQRScanView.handle(from: URL(string: "https://later-app-f2606.firebaseapp.com/u/yui_0612")!) == "yui_0612")
        #expect(FriendQRScanView.handle(from: URL(string: "https://example.com/u/yui_0612")!) == nil)
        #expect(FriendQRScanView.handle(from: URL(string: "https://later-app-f2606.firebaseapp.com/x/yui_0612")!) == nil)
        #expect(FriendQRScanView.handle(from: URL(string: "https://later-app-f2606.firebaseapp.com/u/admin")!) == nil)
    }
}

/// 段階77:ID の 段(はじめの ID は たしかめて から ・ 候補は 名前の 頭から ・ いっしょに たしかめる ・ 6秒で 切る)
struct HandleIDStepS77Tests {
    private let day = Date(timeIntervalSince1970: 1_796_774_400)    // 2026-12-09

    @Test("ID の 頭:うしろの 数字 と _ . を 外す")
    func stem() {
        #expect(HandleRules.stem("tatsuki_1209") == "tatsuki")
        #expect(HandleRules.stem("yui.0612") == "yui")
        #expect(HandleRules.stem("yui33") == "yui")
        #expect(HandleRules.stem("a1") == "")
    }

    @Test("候補は 名前の 頭から(数を 2重に しない ・ 使われて いた ID は 出さない ・ きまりを 守る)")
    func alternativesFromNameBase() {
        let fromName = HandleRules.suggestions(fromName: "たつき", now: day)
        let taken = fromName[0]
        #expect(taken.hasPrefix("tatsuki_"))
        let alts = HandleRules.alternatives(taken: taken, nameSuggestions: fromName, now: day)
        #expect(!alts.isEmpty && alts.count <= 12)
        #expect(!alts.contains(taken))
        #expect(alts.allSatisfy { HandleRules.validate($0) == nil && $0.hasPrefix("tatsuki") }, "\(alts)")
        #expect(!alts.contains { $0.hasPrefix(taken + "_") || $0.hasPrefix(taken) }, "数が 2重:\(alts)")
        #expect(Set(alts).count == alts.count)
        // 名前が ない(設定の 変更)時は 打った ID の 頭から
        let typed = HandleRules.alternatives(taken: "coolcat_77", nameSuggestions: [], now: day)
        #expect(!typed.isEmpty && typed.allSatisfy { $0.hasPrefix("coolcat") && !$0.hasPrefix("coolcat_77") })
    }

    @Test("はじめの ID の 候補は 9つ ・ 先頭は 今までと 同じ")
    func candidates() {
        let c = HandleRules.candidates(fromName: "たつき", now: day)
        #expect(c.count == 9 && Set(c).count == 9)
        #expect(c.first == HandleRules.suggestions(fromName: "たつき", now: day).first)
        #expect(c.allSatisfy { HandleRules.validate($0) == nil })
    }

    @Test("いっしょに たしかめた 結果:前から 使える 物を limit まで(前が まだの 時は 待つ)")
    func pickFree() {
        #expect(HandleService.pickFree([.taken, .ok, nil], limit: 3) == nil)
        #expect(HandleService.pickFree([.ok, nil, nil], limit: 1) == [0])
        #expect(HandleService.pickFree([.taken, .ok, .unknown, .mine, nil], limit: 2) == [1, 3])
        #expect(HandleService.pickFree([.taken, .unknown, .ok], limit: 3) == [2])
        #expect(HandleService.pickFree([.taken, .taken], limit: 3) == [])
    }

    @Test("読んだ 結果 → 使えるか(電波なしは 覚えない)")
    func availability() {
        #expect(HandleService.availability(.missing, ownerKey: "me") == .ok)
        #expect(HandleService.availability(.failed, ownerKey: "me") == nil)
        #expect(HandleService.availability(.found(owner: "me", released: nil), ownerKey: "me") == .mine)
        #expect(HandleService.availability(.found(owner: "you", released: nil), ownerKey: "me") == .taken)
        #expect(HandleService.availability(.found(owner: "you", released: day), ownerKey: "me", now: day.addingTimeInterval(60)) == .ok)
        #expect(HandleService.availability(.found(owner: "you", released: day), ownerKey: "me", now: day.addingTimeInterval(-60)) == .taken)
    }

    @Test("先へ:使える 時と、たしかめが 時間切れ(電波なし)だった 時。まだ たしかめて いない ・ 使われてる は だめ")
    func canSubmit() {
        #expect(HandleService.canSubmit(.ok, checked: true) && HandleService.canSubmit(.mine, checked: false))
        #expect(HandleService.canSubmit(.unknown, checked: true))
        #expect(!HandleService.canSubmit(.unknown, checked: false))
        #expect(!HandleService.canSubmit(.taken, checked: true))
        #expect(!HandleService.canSubmit(.invalid(.tooShort), checked: true))
    }

    @Test("たしかめは 6秒で 切る(おそい 処理は fallback ・ はやい 処理は その 答え)")
    func timeout() async {
        #expect(HandleService.checkTimeout == .seconds(6))
        let start = Date()
        let slow = await LTTimeout.run(.milliseconds(80), fallback: -1) { try? await Task.sleep(for: .seconds(60)); return 1 }
        #expect(slow == -1)
        #expect(Date().timeIntervalSince(start) < 30)          // 60秒の 処理を 待たない(ほかの テストで MainActor が こむ ので 幅を とる)
        let fast = await LTTimeout.run(.seconds(5), fallback: -1) { 7 }
        #expect(fast == 7)
    }

    @Test("画面:候補は 1行 ・ 打った ID から 候補を 作らない ・ はじめの ID は たしかめて から 入れる")
    func sources() throws {
        guard Stage03aSource.available else { return }
        let root = Stage03aSource.root
        let field = try String(contentsOf: root.appendingPathComponent("Today/V64/HandleField.swift"), encoding: .utf8)
        #expect(field.contains(".lineLimit(1).minimumScaleFactor(0.8)"))
        #expect(!field.contains("suggestions(fromName: h"))
        #expect(field.contains("HandleService.freeAmong("))
        let onb = try String(contentsOf: root.appendingPathComponent("Onboarding/V64/OnboardingV64View.swift"), encoding: .utf8)
        #expect(onb.contains("prefillHandle()"))
        #expect(!onb.contains("handle = HandleRules.suggestions(fromName: name).first"))
        let svc = try String(contentsOf: root.appendingPathComponent("CloudKit/HandleService.swift"), encoding: .utf8)
        #expect(svc.contains("LTTimeout.run(timeout"))
    }
}

/// 段階77:見直しの 小さな 直し(プロフィールの 2行目の 点 ・ 通知の 設定は 中身の 高さの シート)
struct S77SmallFixesTests {
    private func code(_ path: String) throws -> String {
        try String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test("プロフィール:@ID の 下に 回した「〜から」の 頭に 点を 出さない")
    func profileSinceDot() throws {
        guard Stage03aSource.available else { return }
        let c = try code("Today/V161/ProfileCoverV161.swift")
        #expect(c.contains("HStack(spacing: 8) { handleText; sinceText(dot: true) }"))
        #expect(c.contains("VStack(alignment: .leading, spacing: 4) { handleText; sinceText(dot: false) }"))
    }

    @Test("通知の 設定は 中身の 高さの シート(CLAUDE v104)・ 中で 2重に スクロールしない")
    func notifSheetFits() throws {
        guard Stage03aSource.available else { return }
        let settings = try code("Today/V134/SettingsV143.swift")
        #expect(settings.contains("NotifSettingsV111View(onClose: { showsNotif = false }).ltSheet() }"))
        let notif = try code("Today/V64/NotificationsV111.swift")
        let body = notif.components(separatedBy: "struct NotifSettingsV111View").last?.components(separatedBy: "private var permCard").first ?? ""
        #expect(!body.contains("ScrollView"))
    }
}
