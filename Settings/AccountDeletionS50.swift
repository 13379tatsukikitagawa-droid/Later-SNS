import AuthenticationServices
import FirebaseAuth
import Foundation
import SwiftData

// 段階50(審査 5.1.1(v)):退会の 順番(1か所)。
//  ① Apple で もう一度 たしかめる(authorizationCode と identityToken をもらう)
//  ② Firebase に もう一度 入る(あとで ユーザーを 消せる ように)
//  ③ Apple の トークンを 失効する(`Auth.auth().revokeToken(withAuthorizationCode:)`)
//  ④ lattag-server の アカウントを 消す(`DELETE /v1/me`)
//  ⑤ Firebase の ユーザーを 消す(`currentUser.delete()`)
//  ⑥ CloudKit(グループ ・ 公開DB の @ID と 名簿)と 端末の データを 消す
// どこかで 失敗したら そこで 止める(端末の データは まだ 消さない)。もう一度 長押しすれば ①から やりなおせる
// (コードは 1回 かぎり ・ 5分で 切れる ので 毎回 もらいなおす。②〜⑤は 2回目でも 同じ 結果に なる)。
// ③だけは 1回目と 2回目で ちがう:失効は Firebase の Apple の 設定(Services ID ・ Key ・ 秘密鍵)が 無いと かならず 失敗する。
// そこで 退会 ぜんぶが 止まらない ように、1回目は 止めて わけを 出し(Apple との 連携を 外せなかった ・ もう一度で 連携を 残して 消す)、
// 2回目(tolerateRevokeFailure)は もう一度 失効を ためして、だめでも ④へ 進む(のこりは ぜんぶ 消す)。

/// Apple で もう一度 たしかめた 結果
struct AppleProofS50: Equatable {
    let code: String
    let idToken: String
    let rawNonce: String
}

enum AppleReauthS50 {
    enum Failure: Error, Equatable { case cancelled, noToken }
    private static var coordinator: OBAppleCoordinator?

    /// Sign in with Apple を 出して コードを もらう(メールも 名前も もらわない)
    static func run() async throws -> AppleProofS50 {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<AppleProofS50, Error>) in
            let c = OBAppleCoordinator(hideEmail: true) { result, rawNonce in
                coordinator = nil
                switch result {
                case .success(let auth):
                    guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                          let code = cred.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }),
                          let token = cred.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else { cont.resume(throwing: Failure.noToken); return }
                    cont.resume(returning: AppleProofS50(code: code, idToken: token, rawNonce: rawNonce))
                case .failure(let e):
                    cont.resume(throwing: (e as? ASAuthorizationError)?.code == .canceled ? Failure.cancelled : e)
                }
            }
            coordinator = c
            c.start()
        }
    }
}

enum AccountDeletionFlowS50 {
    enum Step: String, CaseIterable, Equatable { case apple, firebaseReauth, revoke, server, firebaseUser, cloud }

    enum Failure: Error, Equatable {
        /// Apple の 画面を 閉じた(何も 消して いない)
        case cancelled
        /// この 段で 止まった(この 段 より 前は すんで いる)
        case failed(Step)
    }

    /// 1つずつ 入れかえられる 手順(テストで 失敗を まねる)
    struct Steps {
        /// Apple / Firebase の 段を するか(Firebase に 入って いない 人 ・ DEBUG の テスト用ユーザーは しない)
        var usesApple: Bool
        var apple: () async throws -> AppleProofS50
        var firebaseReauth: (AppleProofS50) async throws -> Void
        var revoke: (AppleProofS50) async throws -> Void
        var server: () async -> Bool
        var firebaseUser: () async throws -> Void
        var cloud: () async throws -> Void
    }

    /// 順番どおりに 動かす。log = 始めた 段(テスト用)。
    /// tolerateRevokeFailure = 前の 回が 失効で 止まった(今回は 失効が だめでも 先へ 進む)。
    /// もどり値 = Apple の トークンを 失効できたか(Apple を 使わない 人は true)
    @discardableResult
    static func run(_ s: Steps, tolerateRevokeFailure: Bool = false, log: (Step) -> Void = { _ in }) async throws -> Bool {
        var revoked = true
        if s.usesApple {
            log(.apple)
            let proof: AppleProofS50
            do { proof = try await s.apple() }
            catch AppleReauthS50.Failure.cancelled { throw Failure.cancelled }
            catch { throw Failure.failed(.apple) }
            log(.firebaseReauth)
            do { try await s.firebaseReauth(proof) } catch { throw Failure.failed(.firebaseReauth) }
            log(.revoke)
            do { try await s.revoke(proof) } catch {
                print("[AccountDeletion] revoke failed: \(error)")
                guard tolerateRevokeFailure else { throw Failure.failed(.revoke) }
                revoked = false
            }
        }
        log(.server)
        guard await s.server() else { throw Failure.failed(.server) }
        if s.usesApple {
            log(.firebaseUser)
            do { try await s.firebaseUser() } catch { throw Failure.failed(.firebaseUser) }
        }
        log(.cloud)
        do { try await s.cloud() } catch { throw Failure.failed(.cloud) }
        return revoked
    }

    /// Firebase の ユーザーが もう ない(2回目の 退会 など)は 消せた 事に する
    static func isGone(_ error: Error) -> Bool {
        let e = error as NSError
        return e.domain == AuthErrorDomain && e.code == AuthErrorCode.userNotFound.rawValue
    }

    /// 本物の 手順
    static func live(cloud: @escaping () async throws -> Void) -> Steps {
        let usesApple = FirebaseConfigurator.isConfigured && Auth.auth().currentUser != nil
            && !(UserDefaults.standard.string(forKey: "appleUserID") ?? "").isEmpty
        return Steps(
            usesApple: usesApple,
            apple: { try await AppleReauthS50.run() },
            firebaseReauth: { p in
                guard let u = Auth.auth().currentUser else { return }
                _ = try await u.reauthenticate(with: OAuthProvider.appleCredential(withIDToken: p.idToken, rawNonce: p.rawNonce, fullName: nil))
            },
            revoke: { p in try await Auth.auth().revokeToken(withAuthorizationCode: p.code) },
            server: { await LattagAccount.deleteServerAccount() },
            firebaseUser: {
                guard let u = Auth.auth().currentUser else { return }
                do { try await u.delete() } catch where isGone(error) {}
            },
            cloud: cloud)
    }
}
