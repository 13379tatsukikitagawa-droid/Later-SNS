import AuthenticationServices
import SwiftUI

/// v104 P47 A:前から Apple で 入って いる 人に 出す「Apple で つなぎなおす」。ログアウトは しない。おわったら firebaseUID が 入る。
/// F-A-14(段階19):押さないと 何が 使えないか(友だちと 通知)を 1行で 言う。出る 所は 3つ:
///  ① 起動の 時(順番待ち ・ 出した 時から 24時間 は 出さない)② 友だちの 画面を ひらいた 時(1回の 起動で 1回 まで ・ スヌーズは 見ない)
///  ③ 設定の いちばん 上の 行(つなぐ まで いつでも)。
struct AppleReconnectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var coordinator: OBAppleCoordinator?
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        VStack(spacing: 14) {
            Capsule().fill(.white.opacity(0.2)).frame(width: 36, height: 4).padding(.top, 8).accessibilityHidden(true)
            Text(LTCopy.reconnectTitle).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white).padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 6) {
                Text(LTCopy.reconnectLead).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                Text(LTCopy.reconnectKeep).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Button(action: start) {
                HStack(spacing: 8) { Image(systemName: "apple.logo"); Text(LTCopy.reconnectTitle) }
                    .font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).frame(minHeight: 52).background(.white, in: Capsule())
            }
            .buttonStyle(.plain).disabled(busy).accessibilityIdentifier("appleReconnect.connect")
            if let message { Text(message).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(HV.red).multilineTextAlignment(.center) }
            Button(LTCopy.reconnectLater) { Haptics.play(.tick); dismiss() }
                .font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).frame(minWidth: 88, minHeight: 44)
                .accessibilityIdentifier("appleReconnect.later")
        }
        .padding(.horizontal, 24).padding(.bottom, 12).frame(maxWidth: .infinity)
        .preferredColorScheme(.dark)
        .sheetFitsContent(allowsLarge: false, background: Color(hex: "111113"))   // F-Z-19
    }

    private func start() {
        guard !busy else { return }
        busy = true; message = nil
        let expected = UserDefaults.standard.string(forKey: "appleUserID") ?? ""
        let c = OBAppleCoordinator(hideEmail: true) { result, nonce in
            Task { @MainActor in
                defer { busy = false; coordinator = nil }
                switch result {
                case .success(let auth):
                    guard let cred = auth.credential as? ASAuthorizationAppleIDCredential else { message = LTCopy.reconnectErrorFailed; return }
                    do { try await AppleFirebaseAuth.signIn(cred, rawNonce: nonce, expectedAppleUser: expected); Haptics.play(.success); dismiss() }
                    catch AppleFirebaseAuth.AuthFailure.userMismatch { Haptics.play(.warn); message = LTCopy.reconnectErrorMismatch }
                    catch { Haptics.play(.warn); message = LTCopy.reconnectErrorFailed
                        print("[AppleFirebase] reconnect failed: \(FirebaseAuthService.debugLabel(for: error))") }
                case .failure(let error):
                    if (error as? ASAuthorizationError)?.code != .canceled { message = LTCopy.reconnectErrorFailed }
                }
            }
        }
        coordinator = c
        c.start()
    }
}

/// F-A-14:つなぎなおしを いつ 出すか(起動の 時の 24時間 スヌーズ とは べつ)
enum AppleReconnectRulesV19 {
    /// 友だちの 画面を ひらいた 時に 出すか:つなぎなおしが 要る 人に、1回の 起動で 1回 まで(「あとで」の 人にも もう一度 出す)
    static func asksOnFriendsOpen(needsReconnect: Bool, askedThisLaunch: Bool) -> Bool {
        needsReconnect && !askedThisLaunch
    }
    /// 設定の 行を 出すか(つなぐ まで いつでも)
    static func showsSettingsRow(needsReconnect: Bool) -> Bool { needsReconnect }
    /// 友だちの 画面が 出きって から 出す(シートの 上に シートを 重ねる すきま)
    static let friendsOpenDelay: Double = 0.6
}

@MainActor
enum AppleReconnectGateV19 {
    /// この 起動で 友だちの 画面から もう 出した
    static var askedThisLaunch = false
}

/// F-A-14:友だちの 画面に つける。つなぎなおしが 要る 人には、ひらいた 時に 1回(この 起動で)つなぎなおしの シートを 出す
struct AppleReconnectOnFriendsOpenV19: ViewModifier {
    @State private var shows = false

    func body(content: Content) -> some View {
        content
            .task {
                guard AppleReconnectRulesV19.asksOnFriendsOpen(needsReconnect: AppleFirebaseAuth.needsReconnect, askedThisLaunch: AppleReconnectGateV19.askedThisLaunch) else { return }
                try? await Task.sleep(for: .seconds(AppleReconnectRulesV19.friendsOpenDelay))
                guard !Task.isCancelled, AppleFirebaseAuth.needsReconnect, !AppleReconnectGateV19.askedThisLaunch else { return }
                AppleReconnectGateV19.askedThisLaunch = true
                shows = true
            }
            .sheet(isPresented: $shows) { AppleReconnectSheet() }
    }
}

extension View {
    /// F-A-14:友だちの 画面を ひらいた 時の つなぎなおし(要る 人 だけ ・ 1回の 起動で 1回)
    func appleReconnectOnFriendsOpen() -> some View { modifier(AppleReconnectOnFriendsOpenV19()) }
}
