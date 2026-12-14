import AuthenticationServices
import CryptoKit
import FirebaseAuth
import Foundation

/// v104 P47 A:Apple で 入る 所を 1か所に まとめる。Apple の 認証 → nonce つきで Firebase に のせる(`uid` で 見分ける)。
/// 今まで Apple だけで 入って いた 人は appleUserID を のこしたまま firebaseUID を 足す(ログアウトさせない)。
enum AppleFirebaseAuth {
    /// 元の nonce(Firebase へ)と、Apple へ わたす SHA256
    struct Nonce { let raw: String; var hashed: String { Self.sha256(raw) }
        static func make() -> Nonce {
            var bytes = [UInt8](repeating: 0, count: 32)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            return Nonce(raw: bytes.map { String(format: "%02x", $0) }.joined())
        }
        static func sha256(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
    }

    enum AuthFailure: Error { case notConfigured, noToken, userMismatch }

    /// Apple の 結果を Firebase に のせて uid を かえす。成功したら firebaseUID(UserDefaults)にも 書く
    @discardableResult
    static func signIn(_ credential: ASAuthorizationAppleIDCredential, rawNonce: String, expectedAppleUser: String? = nil) async throws -> String {
        AuthLog.say("1/4 Apple の 認証は 成功。Firebase へ(設定ずみ=\(FirebaseConfigurator.isConfigured)、プロキシ=\(FirebaseProxyBridge.proxyDisabled ? "オフ" : "オン"))")
        guard FirebaseConfigurator.isConfigured else { AuthLog.say("止まった:GoogleService-Info.plist が ない"); throw AuthFailure.notConfigured }
        if let expectedAppleUser, credential.user != expectedAppleUser { AuthLog.say("止まった:Apple の ユーザーが ちがう"); throw AuthFailure.userMismatch }
        guard let tokenData = credential.identityToken, let idToken = String(data: tokenData, encoding: .utf8) else { AuthLog.say("止まった:identityToken が ない"); throw AuthFailure.noToken }
        AuthLog.say("2/4 identityToken あり。Firebase の signIn を 実行する")
        let firebaseCredential = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: rawNonce, fullName: credential.fullName)
        let result: AuthDataResult
        do { result = try await Auth.auth().signIn(with: firebaseCredential) }
        catch { let e = error as NSError; AuthLog.say("止まった:Firebase signIn が 失敗 \(e.domain) \(e.code) \(e.localizedDescription)"); throw error }
        AuthLog.say("3/4 Firebase signIn 成功 uid あり")
        UserDefaults.standard.set(result.user.uid, forKey: "firebaseUID")
        if let email = result.user.email { UserDefaults.standard.set(email, forKey: "firebaseEmail") }
        AuthLog.say("4/4 uid を 保存した")
        return result.user.uid
    }

    static let snoozeKey = "appleReconnectSnoozeUntil"
    /// 「あとで」/ 閉じた あとは 24時間 出さない
    static var snoozed: Bool { Date().timeIntervalSince1970 < UserDefaults.standard.double(forKey: snoozeKey) }
    static func snooze(hours: Double = 24) { UserDefaults.standard.set(Date().addingTimeInterval(hours * 3600).timeIntervalSince1970, forKey: snoozeKey) }

    /// つなぎなおしが 要る 人(Apple で 入って いるが Firebase の uid が 無い)
    static var needsReconnect: Bool {
        let d = UserDefaults.standard
        return !(d.string(forKey: "appleUserID") ?? "").isEmpty && (d.string(forKey: "firebaseUID") ?? "").isEmpty && FirebaseConfigurator.isConfigured
    }

    /// 起動の たびに:Firebase に すでに 入って いる(キーチェーンに のこって いる)なら uid だけ ひろう
    @MainActor static func adoptExistingSession() {
        guard FirebaseConfigurator.isConfigured, let u = Auth.auth().currentUser else { return }
        let d = UserDefaults.standard
        if (d.string(forKey: "firebaseUID") ?? "") != u.uid, !(d.string(forKey: "appleUserID") ?? "").isEmpty { d.set(u.uid, forKey: "firebaseUID") }
    }

    /// Worker に わたす ID トークン(期限が 近ければ 更新)
    static func idToken() async -> String? {
        guard FirebaseConfigurator.isConfigured, let u = Auth.auth().currentUser else { return nil }
        return try? await u.getIDToken()
    }
}
