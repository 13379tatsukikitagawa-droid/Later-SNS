import SwiftUI

// v144：はじめての設定を「最後まで行かずに入れてしまう」問題の直し方 — 参考実装（指示書 F1-4 / F5）
//
// きまり
// ・終わったことにするのは、最後の「長押しで、あしたへ」→ 白い Lattag のあとだけ
// ・今いる段を保存して、アプリを終了→起動しても、その段から始める（Home に行かない）
// ・NAME（1〜20文字）と ID（使えるIDになるまで）と TAG（3つ）は必須。FRIENDS と NOTICE は「あとで」で次の段へ
// ・横スワイプで次へ進めない。左上の「もどる」は1つ前の段だけ
// ・デバッグ用の「飛ばす」仕組み（DebugRouter など）は #if DEBUG の中だけ。TestFlight・App Store のビルドには入れない

enum OnboardingStep: Int, CaseIterable, Codable {
    case signIn = 0, name, id, tags, friends, notice, holdToTomorrow

    /// 上の「02 / 05 ID」の表示（サインインと最後の段は出さない）
    var counter: (number: Int, label: String)? {
        switch self {
        case .name:    return (1, "NAME")
        case .id:      return (2, "ID")
        case .tags:    return (3, "TAG")
        case .friends: return (4, "FRIENDS")
        case .notice:  return (5, "NOTICE")
        default:       return nil
        }
    }
}

@MainActor
final class OnboardingProgress: ObservableObject {
    private let defaults = UserDefaults.standard
    @Published private(set) var step: OnboardingStep
    @Published private(set) var isDone: Bool

    private var storedStep: Int {
        get { defaults.integer(forKey: "onboarding.step") }
        set { defaults.set(newValue, forKey: "onboarding.step") }
    }

    init() {
        step = OnboardingStep(rawValue: UserDefaults.standard.integer(forKey: "onboarding.step")) ?? .signIn
        isDone = UserDefaults.standard.bool(forKey: "onboarding.done")
    }

    /// 進む。必須の段は、条件を満たした時だけ呼ぶこと（ボタンを押せなくするだけでなく、ここでも守る）
    func advance(from current: OnboardingStep, isValid: Bool) {
        guard current == step, !isDone else { return }
        guard isValid else { LattagHaptics.shared.play(.warning); return }
        guard let next = OnboardingStep(rawValue: current.rawValue + 1) else { return }
        step = next
        storedStep = next.rawValue
    }

    func back() {
        guard step.rawValue > OnboardingStep.name.rawValue, step != .holdToTomorrow || !isDone else { return }
        step = OnboardingStep(rawValue: step.rawValue - 1) ?? .name
        storedStep = step.rawValue
    }

    /// ここだけで終わりにする（白い Lattag が消えた瞬間に呼ぶ）
    func finish() {
        guard step == .holdToTomorrow else { return }
        isDone = true
        defaults.set(true, forKey: "onboarding.done")
    }

    #if DEBUG
    func debugSkip() { isDone = true; defaults.set(true, forKey: "onboarding.done") }   // 開発中だけ。Release には入らない
    #endif
}

// 起動の分かれ道の例
//
// @StateObject var onboarding = OnboardingProgress()
// var body: some Scene {
//     WindowGroup {
//         if onboarding.isDone { MainTabView() } else { OnboardingFlowView().environmentObject(onboarding) }
//     }
// }
//
// 確かめ方（実機）：各段でアプリを上にスワイプして終了 → 起動 → 同じ段から始まること。
// サインインの直後に終了 → 起動 → NAME から始まること（Home に入らないこと）。
