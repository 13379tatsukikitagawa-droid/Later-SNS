import SwiftData
import SwiftUI

/// アカウント削除のシート(App Store審査ガイドライン5.1.1(v)対応)。
/// 「押し続けて、削除する」を約1.5秒押し続けると実行。離すと 0 に戻る(止まる)。
/// 触覚:押している間じわっと強く → 離すと止める → 完了で強く1回。
/// VoiceOver では、長押しの代わりに確認のアラート(2段階)で実行できる。
struct AccountDeletionView: View {
    /// 入っているグループの数(実際の数)
    let groupCount: Int
    /// 削除が終わった(設定をとじて、最初の画面へ)
    let onDeleted: () -> Void
    /// 段階50:消す 手順(DEBUG の 見本で 入れかえる ・ 本物は Apple の 失効 → サーバー → Firebase → CloudKit)。
    /// 2つめ = 前の 回が Apple の 失効で 止まった(今回は 失効が だめでも 消す)
    var delete: (ModelContext, Bool) async throws -> Void = { try await AccountDeletionService.deleteAccount(modelContext: $0, tolerateRevokeFailure: $1) }

    static let holdDuration: TimeInterval = 1.5
    /// 段階66:赤は LTColor.danger(生の 色を 持たない)
    private static let red = LTColor.danger

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    @AppStorage("appleUserID") private var appleUserID: String = ""
    @AppStorage("appleFullName") private var appleFullName: String = ""
    @AppStorage("firebaseUID") private var firebaseUID: String = ""
    @AppStorage("firebaseEmail") private var firebaseEmail: String = ""
    @AppStorage("currentProfileID") private var currentProfileID: String = ""
    @AppStorage("isSetupCompleted") private var isSetupCompleted: Bool = false
    @AppStorage("hasCompletedSurvey") private var hasCompletedSurvey: Bool = false
    @AppStorage("hasSeenAboutLaterIntro") private var hasSeenAboutLaterIntro: Bool = false
    @AppStorage(OnboardingStorage.completedKey) private var onboardingCompleted = false

    @State private var haptics = ExposureHaptics()
    @State private var pressStart: Date?
    @State private var isDeleting = false
    @State private var errorMessage: String?
    @State private var confirmStep = 0
    @State private var revokeFailedOnce = false          // 段階50:Apple の 失効で 1回 止まった → 次は 連携を 残して 消す

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 段階66:頭は ほかの シートと 同じ 部品(題 20 heavy + 1行 ink2)。とじるは 下の［やめる］1つ
            LTSheetHeader(title: String(localized: "アカウントを、削除します"), subtitle: String(localized: "削除すると、もとにもどせません。"))

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    bullet(String(localized: "あなたの写真・名前・タグが、すべて消えます。公開していた写真も消えます"))
                    bullet(String(localized: "入っているグループ(\(groupCount)つ)から、抜けます"))
                    bullet(String(localized: "同じApple IDでも、引きつげません"))
                    bullet(LTCopy.s50DeleteAppleNote)          // 段階50:Apple の トークンを 失効する ため もう一度 たしかめる
                }
                .padding(.top, 18)

                if let errorMessage {
                    Text(errorMessage)
                        .font(LTFont.ui(13, weight: .bold))
                        .foregroundStyle(Self.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                }

                holdButton
                    .padding(.top, 24)

                PrimaryButton(title: String(localized: "やめる"), kind: .gray) { dismiss() }
                    .disabled(isDeleting)
                    .padding(.top, 10)
            }
            .padding(.horizontal, LTSpacing.l)
        }
        .padding(.top, 10)
        .padding(.bottom, 16)
        .ltSheet()                                            // F-Z-19:高さは 中身から ・ 段階66:地は シートの 1色(material に しない)
        .interactiveDismissDisabled(isDeleting)
        .onAppear { haptics.prepare() }
        .onDisappear { haptics.cancelHold() }
        .alert("アカウントを削除しますか?", isPresented: Binding(get: { confirmStep == 1 }, set: { if !$0 && confirmStep == 1 { confirmStep = 0 } })) {
            Button("つぎへ", role: .destructive) { DispatchQueue.main.async { confirmStep = 2 } }
            Button("やめる", role: .cancel) { confirmStep = 0 }
        } message: {
            Text("削除すると、もとにもどせません。")
        }
        .alert("本当に、削除しますか?", isPresented: Binding(get: { confirmStep == 2 }, set: { if !$0 && confirmStep == 2 { confirmStep = 0 } })) {
            Button("削除する", role: .destructive) {
                confirmStep = 0
                Task { await performDeletion() }
            }
            Button("やめる", role: .cancel) { confirmStep = 0 }
        }
    }

    /// 1行の 印(字の ベースラインに そろう「•」・ 決めうちの offset なし)+ 文(14 semibold ink)
    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            Text(text)
                .font(LTFont.ui(14, weight: .semibold))
                .foregroundStyle(LTColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// 押している間、左から赤が満ちる(一定の速さ)。離すと 0 に戻る
    /// 段階66:形は 主ボタンと 同じ(角丸 18 ・ 高さ 56)
    private var holdButton: some View {
        let shape = RoundedRectangle(cornerRadius: PrimaryButtonSize.regular.cornerRadius, style: .continuous)
        return PausableTimeline(minimumInterval: nil, paused: pressStart == nil, stopsForReduceMotion: false) { context in
            let progress = pressStart.map { min(1, context.date.timeIntervalSince($0) / Self.holdDuration) } ?? 0
            ZStack(alignment: .leading) {
                shape.fill(Self.red.opacity(0.12))
                GeometryReader { proxy in
                    Rectangle()
                        .fill(Self.red.opacity(0.45))
                        .frame(width: proxy.size.width * progress)
                }
                .clipShape(shape)
                shape.strokeBorder(Self.red, lineWidth: 1.5)
                Group {
                    if isDeleting {
                        ProgressView().tint(Self.red)
                    } else {
                        Text("押し続けて、削除する")
                            .font(LTFont.ui(16, weight: .heavy))
                            .foregroundStyle(Self.red)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 56)
            .onChange(of: progress >= 1) { _, done in
                if done { complete() }
            }
        }
        .contentShape(shape)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard pressStart == nil, !isDeleting, !voiceOverEnabled else { return }
                    pressStart = Date()
                    haptics.beginHold(duration: Self.holdDuration)
                }
                .onEnded { _ in release() }
        )
        .accessibilityElement()
        .accessibilityLabel("アカウントを削除する")
        .accessibilityHint("確認のあとで削除します")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { confirmStep = 1 }
    }

    private func release() {
        guard !isDeleting else { return }
        pressStart = nil
        haptics.cancelHold()
    }

    private func complete() {
        guard !isDeleting else { return }
        haptics.cancelHold()
        haptics.fireCapture()
        Task { await performDeletion() }
    }

    private func performDeletion() async {
        isDeleting = true
        errorMessage = nil
        do {
            try await delete(modelContext, revokeFailedOnce)
            // サインアウトして、最初の画面へ
            appleUserID = ""
            appleFullName = ""
            firebaseUID = ""
            firebaseEmail = ""
            currentProfileID = ""
            hasCompletedSurvey = false
            hasSeenAboutLaterIntro = false
            onboardingCompleted = false
            UserDefaults.standard.removeObject(forKey: OnboardingStorage.stepKey)
            isSetupCompleted = false
            dismiss()
            onDeleted()
        } catch {
            // 段階50:どこで 止まっても 端末の データは のこる。もう一度 長押しで Apple の 確認から やりなおす
            isDeleting = false
            pressStart = nil
            if (error as? AccountDeletionFlowS50.Failure) == .failed(.revoke) { revokeFailedOnce = true }
            errorMessage = AccountDeletionMessageS50.text(for: error)
            print("[AccountDeletion] failed: \(error)")
        }
    }
}

/// 段階50:退会が 止まった 時の 1行(止まった 段ごとに 本当の わけ ・ 通信の せいに するのは サーバーの 段 だけ)
enum AccountDeletionMessageS50 {
    static func text(for error: Error) -> String {
        guard let f = error as? AccountDeletionFlowS50.Failure else { return LTCopy.s50DeleteFailedRetry }
        switch f {
        case .cancelled, .failed(.apple), .failed(.firebaseReauth): return LTCopy.s50DeleteAppleCancelled
        case .failed(.revoke): return LTCopy.s50DeleteRevokeFailed
        case .failed(.server): return LTCopy.s50DeleteFailed
        case .failed(.firebaseUser), .failed(.cloud): return LTCopy.s50DeleteFailedRetry
        }
    }
}
