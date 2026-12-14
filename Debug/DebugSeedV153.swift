#if DEBUG
import Foundation
import SwiftData

/// DEBUG だけ:シミュレーターで 本物の Home(TodayView)を 見る ため、プロフィールを 1つ 用意する(Apple サインインの かわり)。
/// 起動引数 `-debugSeedProfile YES`(+ `-isSetupCompleted YES -onboardingCompleted YES …`)。すでに プロフィールが あれば 何も しない
@MainActor
enum DebugSeed {
    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "debugSeedProfile") else { return }
        let ctx = LaterApp.sharedModelContainer.mainContext
        if let existing = (try? ctx.fetch(FetchDescriptor<UserProfile>()))?.first {
            if existing.username.isEmpty { existing.username = "sim_user" }
            if existing.name.isEmpty { existing.name = "シム" }
            if existing.appleUserID == nil || existing.appleUserID?.isEmpty == true { existing.appleUserID = "simapple" }
            _ = LaterGroup.ensurePersonalSpace(for: existing, context: ctx)
            try? ctx.save()
            UserDefaults.standard.set(existing.id.uuidString, forKey: "currentProfileID")
            print("[DebugSeed] 今ある プロフィールを 整えた")
            return
        }
        let p = UserProfile(name: "シム", username: "sim_user")
        p.appleUserID = "simapple"
        ctx.insert(p)
        _ = LaterGroup.ensurePersonalSpace(for: p, context: ctx)
        try? ctx.save()
        UserDefaults.standard.set(p.id.uuidString, forKey: "currentProfileID")
        print("[DebugSeed] プロフィールを 用意した")
    }
}
#endif
