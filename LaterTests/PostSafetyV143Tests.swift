import Testing
import Foundation
@testable import Later_再度

struct PostSafetyV143Tests {
    /// F-B-01(決まり3):人数も「まだ」の 人も 出さない。名前を 2人まで、3人目からは「など」(段階55)
    @Test func feedCaptionShowsNamesNotCounts() {
        #expect(HomeV134Rules.feedCaption(postedNames: []) == "")
        #expect(HomeV134Rules.feedCaption(postedNames: ["ようこ"]) == "ようこが投稿した")
        #expect(HomeV134Rules.feedCaption(postedNames: ["ようこ", "けん"]) == "ようこ、けんが投稿した")
        #expect(HomeV134Rules.feedCaption(postedNames: ["ようこ", "けん", "みき", "さら"]) == "ようこ、けんなどが投稿した")
        for n in 0...6 {
            let c = HomeV134Rules.feedCaption(postedNames: Array(repeating: "a", count: n))
            #expect(!c.contains("人") && !c.contains("まだ") && !c.contains(where: \.isNumber))
        }
    }

    @Test func circlesPostedFirstKeepingOrder() {
        let items = [("a", false), ("b", true), ("c", false), ("d", true)]
        let out = HomeV134Rules.orderedCircles(items) { $0.1 }.map(\.0)
        #expect(out == ["b", "d", "a", "c"])
    }

    @Test func muteAndUnmute() {
        MutedFriendsStore.unmuteAll()
        MutedFriendsStore.mute("x"); MutedFriendsStore.mute("y"); MutedFriendsStore.mute("")
        #expect(MutedFriendsStore.ids == ["x", "y"])
        MutedFriendsStore.unmute("x")
        #expect(MutedFriendsStore.ids == ["y"])
        MutedFriendsStore.unmuteAll()
        #expect(MutedFriendsStore.ids.isEmpty)
    }
}
