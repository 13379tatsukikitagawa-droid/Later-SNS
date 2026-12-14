import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// 段階93:友だち前の プロフィール:上の 封を した チェキを やめ、「今日の写真」の ぼかし(サーバーの 32px)+ 鍵の 札。

@MainActor
struct Stage93StrangerTodayTests {
    @Test("サーバーの 答え → まだの 1枚(枚数 ぶん ・ 先頭だけ ぼかし ・ 時刻)。無い / 0枚は nil")
    func previewToPost() throws {
        #expect(StrangerTodayRulesS93.post(id: "u", name: "ようこ", preview: nil, blur: nil) == nil)
        #expect(StrangerTodayRulesS93.post(id: "u", name: "ようこ", preview: .init(blurUrl: nil, takenAt: "2026-12-09T12:30:00.000Z", count: 0), blur: nil) == nil)
        let img = UIImage(systemName: "circle")
        let p = try #require(StrangerTodayRulesS93.post(id: "u", name: "ようこ", preview: .init(blurUrl: "https://x/m/a", takenAt: "2026-12-09T12:30:00.000Z", count: 5), blur: img))
        #expect(!p.published && p.photos.isEmpty && p.locked.count == 3)
        #expect(p.locked[0].image === img && p.locked[1].image == nil && p.locked.allSatisfy { !$0.opened })
        #expect(p.locked[0].captured == ISO8601DateFormatter.lattagFractional.date(from: "2026-12-09T12:30:00.000Z"))
        #expect(!p.locked[0].time.isEmpty)
        if case .locked = FriendTodayRulesS92.state(friendID: "u", posts: [p]) {} else { Issue.record("まだの 形に ならない") }
    }

    @Test("答えは ぼかし ・ 時刻 ・ 枚数 だけを 読む(本物の 写真の URL を 持たない)")
    func previewShape() throws {
        let json = #"{"preview":{"blurUrl":"https://x/m/b","takenAt":"2026-12-09T12:30:00.000Z","count":2,"url":"https://x/m/full"}}"#
        struct R: Decodable { let preview: StrangerTodayRulesS93.Preview? }
        let r = try JSONDecoder().decode(R.self, from: Data(json.utf8))
        #expect(r.preview == .init(blurUrl: "https://x/m/b", takenAt: "2026-12-09T12:30:00.000Z", count: 2))
        #expect(Mirror(reflecting: r.preview!).children.compactMap(\.label).sorted() == ["blurUrl", "count", "takenAt"])
    }

    @Test("プロフィール:鍵垢の 友だち前 だけ ぼかしの カード ・ 札を 押すと［申請する］が はねる ・ カバーに 封の チェキを 置かない")
    func wiring() {
        guard let s = Stage53Source.text("Today/V147/FriendProfileV147.swift"), let cover = Stage53Source.text("Today/V161/ProfileCoverV161.swift"),
              let card = Stage53Source.text("Today/V147/FriendTodayCardS92.swift") else { return }
        #expect(s.contains("if !p.isFriend, mode(p) == .privateStranger {") && s.contains("StrangerTodayCardS93(personID: p.id, name: p.name, onSealed: { nudgeRequest += 1 })"))
        #expect(s.contains("requestButton(p).padding(.top, 20).modifier(NudgeS93(trigger: nudgeRequest))"))   // 段階100:間は 20
        #expect(!cover.contains("VeiledChekiV170()"))
        #expect(card.contains("if let onSealed { LTHaptics.play(.tap); onSealed(); return }"))
        guard let t = Stage53Source.text("Today/V147/StrangerTodayS93.swift") else { return }
        #expect(t.contains("\"/v1/users/\\(uid)/today-preview\"") && t.contains("LattagFriends.on"))
    }
}
