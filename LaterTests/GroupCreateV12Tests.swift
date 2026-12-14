import CloudKit
import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Later_再度

/// グループ作成 v12:招待中の数 / 8色 / 顔の設定の同期。
/// 段階60:古い 作成画面(NewGroupFlowView)を 消したので、その 画面だけの 名前の規則 ・ ボタンの文言 ・ 色の テストも 消した
@MainActor
struct GroupCreateV12Tests {
    @Test func 招待中は入るまで数える() throws {
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let defaults = UserDefaults(suiteName: "invite-sent-test")!
        defaults.removePersistentDomain(forName: "invite-sent-test")
        let group = LaterGroup(name: "ゼミ")
        context.insert(group)
        GroupInviteSentStore.add(["a", "b", "a"], to: group.id, defaults: defaults)
        #expect(GroupInviteSentStore.ids(for: group.id, defaults: defaults) == ["a", "b"])
        #expect(GroupInviteSentStore.pendingCount(for: group, defaults: defaults) == 2)
        let joined = UserProfile(name: "b", username: "b")
        joined.cloudKitUserRecordName = "b"
        context.insert(joined)
        _ = group.addMember(joined)
        #expect(GroupInviteSentStore.pendingCount(for: group, defaults: defaults) == 1)
    }

    @Test func 顔の色は8つ_今までの番号は変わらない() {
        #expect(GroupPalette.count == 8)
        #expect(GroupPalette.automaticCount == 5)
        for name in ["なかま", "帰り道の4人", "ゼミ"] {
            #expect(GroupPalette.index(forName: name) < GroupPalette.automaticCount)
        }
    }

    @Test func 顔の設定は同期する() {
        let group = LaterGroup(name: "ゼミ")
        group.faceStyle = GroupFaceStyle.photo
        group.showsInitial = false
        let record = group.toCKRecord(existing: nil, ownerName: "owner", includeIcon: false)
        let other = LaterGroup(name: "x")
        other.apply(from: record)
        #expect(other.faceStyle == GroupFaceStyle.photo)
        #expect(other.showsInitial == false)
    }
}
