import Testing
import Foundation
@testable import Later_再度

struct PostSafetyV143Tests {
    @Test func feedCaptionByCounts() {
        #expect(HomeV134Rules.feedCaption(posted: 3, notYet: 2) == "3人がのせた · 2人はまだ")
        #expect(HomeV134Rules.feedCaption(posted: 0, notYet: 5) == "5人とも、まだ")
        #expect(HomeV134Rules.feedCaption(posted: 4, notYet: 0) == "4人がのせた")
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
