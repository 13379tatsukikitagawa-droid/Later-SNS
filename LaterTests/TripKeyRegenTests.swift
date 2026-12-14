import Foundation
import Testing
@testable import Later_再度

/// Trip の 招待コード(KEY)を 作り直す。前は QR の「コードを作り直す」が 前の 版の コード(OSA-7Q2K ・ later-social)だけを 変えて いて、
/// KEY ・ /t/<KEY> の リンク ・ QR は 変わらなかった(作り直しが できない)。いまは lattag-server の rotate で KEY を 変える
@MainActor
struct TripKeyRegenTests {
    @Test("作り直せるのは サーバーに つながる 版の Trip を 作った 人 だけ")
    func onlyMakerWithServer() {
        #expect(TripKeyRegenRules.canRegenerate(apiEnabled: true, isMaker: true))
        #expect(!TripKeyRegenRules.canRegenerate(apiEnabled: true, isMaker: false))
        #expect(!TripKeyRegenRules.canRegenerate(apiEnabled: false, isMaker: true))
    }

    @Test("次の KEY は 今の KEY と ちがう(書き方の ゆれ「#Peach Meadow…」も 同じ KEY と みる)・ 長い 形")
    func nextKeyDiffersFromCurrent() {
        var seq = ["peach-meadow-river-3827", "peach-meadow-river-3827", "stone-maple-ocean-2222"]
        let k = TripKeyRegenRules.nextKey(current: "#Peach Meadow River 3827") { seq.removeFirst() }
        #expect(k == "stone-maple-ocean-2222")
        let fresh = TripKeyRegenRules.nextKey(current: "") { GroupInviteService.makeLongPassphrase(words: GroupPassphraseWords.list) }
        #expect(GroupInviteService.isLongPassphrase(fresh))
        #expect(GroupInviteService.isPassphrase(fresh))
    }

    @Test("サーバーの 返事:409(code_taken / same_code)は ほかの KEY で もう一度 ・ 403 は 持ち主で ない ・ 429 は 回数 ・ ほかは 失敗")
    func putResultMapping() {
        #expect(TripKeyRegenRules.putResult(status: 200) == .ok)
        #expect(TripKeyRegenRules.putResult(status: 409) == .codeTaken)
        #expect(TripKeyRegenRules.putResult(status: 403) == .notOwner)
        #expect(TripKeyRegenRules.putResult(status: 429) == .limited)
        #expect(TripKeyRegenRules.putResult(status: 500) == .failed)
        #expect(TripKeyRegenRules.putResult(status: 0) == .failed)
    }

    @Test("結果の 1行は 結果ごとに ちがう ・ 1行 ・ わかち書き なし")
    func notes() {
        let all: [TripKeyRegenRules.Outcome] = [.done("stone-maple-ocean-2222"), .notOwner, .limited, .failed]
        let lines = all.map(TripKeyRegenRules.note)
        #expect(Set(lines).count == all.count)
        #expect(TripKeyRegenRules.note(.done("x")) == TripKeyRegenRules.doneNote)
        for l in lines + [TripKeyRegenRules.rowTitle, TripKeyRegenRules.rowSub, TripKeyRegenRules.confirmTitle, TripKeyRegenRules.confirmMessage] {
            #expect(!l.contains("\n") && !l.contains(" "), "\(l)")
        }
    }

    @Test("作り直しの 前の Trip は QR を ひらく 時 create(作り直しが のこって いる 時 だけ regenerate)")
    func openActionDefaultsToCreate() {
        let id = UUID()
        #expect(!TripCodeV148.needsRegenerate(id))
        #expect(TripCodeV148.openAction(id) == "create")
    }

    // MARK: つなぎ方(ソースを 読む)

    private static func source(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test("QR の「…」と 設定の 行は どちらも KEY を 作り直す(前の 版の コードだけ 変える 道は のこさない)・ 確かめて から")
    func wiring() throws {
        guard let qr = Self.source("Today/V64/SelfQRChekiV92View.swift"),
              let settings = Self.source("Today/V64/TripSettingsV106.swift"),
              let invite = Self.source("Today/GroupInvite.swift"),
              let api = Self.source("CloudKit/TripInviteAPI.swift") else { return }
        #expect(qr.contains("TripCodeV148.regenerateKey(group: group"))
        #expect(!qr.contains("manage(\"regenerate\""), "QR から 前の 版の コード だけを 作り直さない")
        #expect(qr.contains("confirm: (TripKeyRegenRules.confirmTitle"))
        #expect(qr.contains(".tripKeyRegenerated"), "ほかで 作り直した 時も QR を 読みなおす")
        #expect(settings.contains("TripCodeV148.regenerateKey(group: group"))
        #expect(settings.contains(".confirmationDialog(TripKeyRegenRules.confirmTitle"))
        #expect(invite.contains("TripInviteAPI.rotate("))
        #expect(api.contains("/rotate\""))
    }
}
