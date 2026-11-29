import Testing
import Foundation
@testable import Later_再度

struct ContactDiscoveryV143Tests {
    @Test func normalizeMatchesWorkerRules() {
        #expect(ContactDiscoveryRulesV143.normalize("  Riko@Example.COM ") == "riko@example.com")
        #expect(ContactDiscoveryRulesV143.normalize("abc@privaterelay.appleid.com") == nil)
        #expect(ContactDiscoveryRulesV143.normalize("no-at-sign") == nil)
        #expect(ContactDiscoveryRulesV143.canEnable(email: "x@privaterelay.appleid.com") == false)
        #expect(ContactDiscoveryRulesV143.canEnable(email: "a@b.co"))
    }

    @Test func hashIsSha256Hex() {
        // Worker の test と 同じ 既知の 値(SHA-256("abc"))
        #expect(ContactDiscoveryRulesV143.hash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func hashesDedupeAndExcludeMine() {
        let hs = ContactDiscoveryRulesV143.hashes(from: ["A@x.com", "a@x.com ", "b@x.com", "me@x.com", "bad", "c@privaterelay.appleid.com"], excluding: "ME@x.com")
        #expect(hs.count == 2)                                    // a と b だけ(重複・自分・relay・形が おかしい 物は 除く)
        #expect(hs.allSatisfy { $0.count == 64 })
    }

    @Test func batchesRespectLimits() {
        let many = (0..<1000).map { String(format: "%064x", $0) }
        let b = ContactDiscoveryRulesV143.batches(many)
        #expect(b.count == ContactDiscoveryRulesV143.maxCalls)
        #expect(b.allSatisfy { $0.count <= ContactDiscoveryRulesV143.maxHashesPerCall })
        #expect(b.flatMap { $0 }.count == 900)
    }
}
