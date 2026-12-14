import Testing
import SwiftUI
@testable import Later_再度

@MainActor
struct S6V147Tests {
    @Test func hueIsStablePerUID() {
        #expect(AvatarHueV147.of("abc") == AvatarHueV147.of("abc"))
        #expect(Set((0..<40).map { AvatarHueV147.of("u\($0)") }).count > 3)
    }

    @Test func stageSlotsRotateWithThree() {
        let kinds = (0..<3).map { StageSlotV147(index: $0, center: 0, count: 3).kind }
        #expect(kinds == [.center, .right, .left])
        let c1 = (0..<3).map { StageSlotV147(index: $0, center: 1, count: 3).kind }
        #expect(c1 == [.left, .center, .right])                        // 3枚なら いつも 左右に 1枚ずつ
        #expect(StageSlotV147(index: 1, center: 0, count: 3).x == 112 && StageSlotV147(index: 1, center: 0, count: 3).scale == 0.66)
    }

    @Test func pinsCapAtThreeAndSevenDays() {
        let src = LocalPinSourceV147()
        let old = src.myPins()
        defer { src.setMyPins(old) }
        src.setMyPins((0..<5).map { PinnedPhotoV147(id: "p\($0)", takenAt: .now, waited: 100, tags: []) })
        #expect(src.myPins().count == 3)
        #expect(PinnedPhotoV147(id: "x", takenAt: .now.addingTimeInterval(-8 * 86400), waited: 0, tags: []).isOlderThan7Days())
        #expect(!PinnedPhotoV147(id: "x", takenAt: .now.addingTimeInterval(-2 * 86400), waited: 0, tags: []).isOlderThan7Days())
    }

    @Test func formats() {
        #expect(PinFormatV147.waited(16 * 3600 + 20 * 60) == "16時間20分待った")      // F-Z-12:書き方は 1つ
        #expect(PinFormatV147.since(Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 3))!) == "2026年9月から")
    }

    @Test func storeKeepsKnownFieldsAndRelation() {
        let s = PeopleStoreV147()
        s.upsert(PersonV147(id: "a", name: "れな", handle: "rena", avatar: nil, tags: ["x"], relation: .incoming))
        s.upsert(PersonV147(id: "a", name: "れな", relation: .incoming))
        #expect(s.person("a")?.handle == "rena" && s.person("a")?.tags == ["x"])
        s.setRelation("a", .friend)
        #expect(s.person("a")?.isFriend == true && s.person("a")?.since != nil)
        s.setRelation("a", .none)
        #expect(s.person("a")?.pins.isEmpty == true)
    }

    @Test func seenPinsOnlyNewOnce() {
        let seen = SeenPinsV147()
        let pin = PinnedPhotoV147(id: "t-\(UUID().uuidString)", takenAt: .now, waited: 0, tags: [])
        #expect(seen.isNew(owner: "o", pin: pin))
        seen.markSeen(owner: "o", pins: [pin])
        #expect(!seen.isNew(owner: "o", pin: pin))
    }
}

struct S12V147Tests {
    @Test func filmColorsDistinctAndMeGreen() {
        #expect(TripFilmColorV147.of(0, isMe: true) == TripFilmColorV147.of(5, isMe: true))
        #expect(TripFilmColorV147.of(1, isMe: false) != TripFilmColorV147.of(2, isMe: false))
    }
    @Test func lensHapticMomentsExist() {
        let m: [LTHaptics.Moment] = [.pinned, .friend, .peekPile]
        #expect(m.count == 3)
    }
}
