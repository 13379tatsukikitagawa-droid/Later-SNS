import Testing
import Foundation
@testable import Later_再度

/// 段階24:レビューで 見つかった バグ(申請の 取り消し ・ 招待の プレビュー)
struct Stage24ReviewFixesTests {
    private static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private static func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }

    @Test("取り消しで 待って いる 申請が 見つからない 時は 関係が none の 時だけ 取り消せた 事に する")
    func cancelSettledOnlyWhenNone() {
        #expect(LattagFriends.cancelSettled(relation: "none"))
        for r in ["requested", "incoming", "friend", "me", ""] { #expect(!LattagFriends.cancelSettled(relation: r), "\(r)") }
    }

    @Test("取り消しは 相手の uid の 道(DELETE /v1/friend-requests/to/:uid)を 先に 使う")
    func cancelUsesTargetPath() {
        #expect(LattagFriends.cancelPath(toUID: "abcXYZ123") == "/v1/friend-requests/to/abcXYZ123")
        let s = Self.source("CloudKit/LattagFriends.swift")
        guard !s.isEmpty else { return }
        #expect(s.contains("LattagAPI.call(\"DELETE\", cancelPath(toUID: toUID))"))
        #expect(!s.contains("p.relation != \"friend\""))
    }

    @Test("招待の プレビューは タグが 来なくても 読める(サーバーは タグを 返さない)")
    func invitePreviewDecodesWithoutTags() throws {
        let json = #"{"name":"あい","handle":"a_user","avatarUrl":null,"kind":"story"}"#
        let p = try JSONDecoder().decode(LattagInvite.Preview.self, from: Data(json.utf8))
        #expect(p.handle == "a_user" && p.kind == "story")
    }

    @Test("友だち前の 人の タグが 空でも カードは 読める(申請の 一覧)")
    func requestRowDecodesEmptyTags() throws {
        let json = #"{"requests":[{"id":"r1","createdAt":"2026-12-02T05:00:00.000Z","user":{"uid":"u1","handle":"mio4","name":"mio4","avatarUrl":null,"tags":[]},"mutual":[]}]}"#
        struct R: Decodable { let requests: [LattagFriends.Req] }
        let r = try JSONDecoder().decode(R.self, from: Data(json.utf8))
        #expect(r.requests.first?.user.tagNames == [])
    }
}
