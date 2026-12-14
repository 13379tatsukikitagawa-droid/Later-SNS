import SwiftUI

// 段階91:友だちの 投稿の 右下の 縦の 列(チャットで 送る ・ コメント)と 右上の レコード(曲)の 中身。
// サーバー:lattag-server/src/routes/post_social.ts(コメント)・ dm.ts(post = チャットで 送る 投稿)。
// 見える 決まりは フィードと 同じ(サーバーが 毎回 たしかめる)。ここは 形 ・ 置き場 ・ 送る だけ。

struct PostCommentV91: Identifiable, Equatable, Sendable {
    let id: String
    var authorID: String
    var authorName: String
    var avatarUrl: String? = nil
    var text: String
    var createdAt: Date
    var mine = false
    var canDelete = false
}

/// サーバーの 形
nonisolated struct PostSocialWireV91 {
    struct Author: Codable, Sendable { let uid: String; let name: String?; let avatarUrl: String? }
    struct Comment: Codable, Sendable { let id: String?; let author: Author; let text: String; let createdAt: String?; var mine: Bool? = nil; var canDelete: Bool? = nil }
}

enum PostSocialRulesV91 {
    static let commentMax = 300

    static func comment(_ w: PostSocialWireV91.Comment) -> PostCommentV91? {
        guard let id = w.id else { return nil }
        return .init(id: id, authorID: w.author.uid, authorName: w.author.name ?? LTCopy.wordFriend, avatarUrl: w.author.avatarUrl, text: w.text,
                     createdAt: w.createdAt.flatMap(DirectMessages.date) ?? Date(), mine: w.mine == true, canDelete: w.canDelete == true)
    }

    /// 送れる コメントか(空白 だけ ・ 300字 こえは だめ)
    static func clean(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t.count > commentMax ? nil : t
    }

}

/// 投稿ごとの コメントの 数(フィードの 値の 上に、自分が 書いた 分を 重ねる)。
/// フィードを 読みなおしたら 重ねた 分は 捨てる(サーバーの 値が 正)
@MainActor @Observable
final class PostSocialStoreV91 {
    static let shared = PostSocialStoreV91()

    struct Entry: Equatable { var comments: Int }
    private(set) var overrides: [String: Entry] = [:]
    /// コメントの 一覧(シートを ひらいた 時に 読む)
    private(set) var comments: [String: [PostCommentV91]] = [:]
    /// コメントした 人の 顔(uid → 絵)
    private(set) var faces: [String: UIImage] = [:]
    /// DEBUG の 見本(サーバーに 送らない)
    var sample = false

    func entry(_ shotID: String, seed: Entry) -> Entry { overrides[shotID] ?? seed }

    func feedRefreshed() { overrides = [:] }

    func face(_ uid: String, url: String?) async {
        guard faces[uid] == nil else { return }
        if let img = await InboxRulesS82.loadAvatar(uid: uid, url: url) { faces[uid] = img }
    }
    func setFace(_ uid: String, _ img: UIImage?) { if let img { faces[uid] = img } }

    // MARK: コメント

    enum Result: Equatable { case ok, gone, limited, failed }

    func loadComments(_ shotID: String, seed: Entry) async -> Result {
        if sample { if comments[shotID] == nil { comments[shotID] = Self.sampleComments(shotID) }; return .ok }
        struct R: Decodable { let comments: [PostSocialWireV91.Comment] }
        do {
            let r = try await LattagAPI.get("/v1/shots/\(shotID)/comments", as: R.self)
            let list = r.comments.compactMap(PostSocialRulesV91.comment)
            comments[shotID] = list
            var e = entry(shotID, seed: seed); e.comments = list.count; overrides[shotID] = e
            return .ok
        } catch { return Self.result(error) }
    }

    func postComment(_ shotID: String, text: String, clientID: String, seed: Entry) async -> Result {
        let me = UserDefaults.standard.string(forKey: "userName") ?? LTCopy.wordFriend
        if sample {
            comments[shotID, default: []].append(.init(id: "dbg-" + clientID, authorID: "me", authorName: me, text: text, createdAt: Date(), mine: true, canDelete: true))
            var e = entry(shotID, seed: seed); e.comments += 1; overrides[shotID] = e
            return .ok
        }
        struct R: Decodable { let comment: PostSocialWireV91.Comment }
        do {
            let r = try await LattagAPI.send("POST", "/v1/shots/\(shotID)/comments", json: ["client_id": clientID, "text": text], as: R.self)
            if let c = PostSocialRulesV91.comment(r.comment), !(comments[shotID] ?? []).contains(where: { $0.id == c.id }) {
                comments[shotID, default: []].append(c)
                var e = entry(shotID, seed: seed); e.comments += 1; overrides[shotID] = e
            }
            return .ok
        } catch { return Self.result(error) }
    }

    func deleteComment(_ shotID: String, _ c: PostCommentV91, seed: Entry) async -> Result {
        if !sample {
            do { _ = try await LattagAPI.call("DELETE", "/v1/shots/\(shotID)/comments/\(c.id)") } catch { return Self.result(error) }
        }
        comments[shotID]?.removeAll { $0.id == c.id }
        var e = entry(shotID, seed: seed); e.comments = max(0, e.comments - 1); overrides[shotID] = e
        return .ok
    }

    static func result(_ error: Error) -> Result {
        switch (error as? LattagAPI.Failure)?.status {
        case 404: .gone
        case 429: .limited
        default: .failed
        }
    }

    // MARK: 見本

    static func sampleComments(_ shotID: String) -> [PostCommentV91] {
        let now = Date()
        return [
            .init(id: "c1", authorID: "aya", authorName: "あや", text: "この夕焼けやばい", createdAt: now.addingTimeInterval(-3_400)),
            .init(id: "c2", authorID: "sora", authorName: "そら", text: "どこ!?行きたい", createdAt: now.addingTimeInterval(-1_900)),
            .init(id: "c3", authorID: "rena", authorName: "れな", text: "鎌倉の海だよ〜また行こ", createdAt: now.addingTimeInterval(-600)),
        ]
    }
}

// MARK: - チャットで 送る(DM の post)

extension DirectMessages {
    /// 段階91:DM に 付いた 投稿(見られない = unavailable ・ URL も 持ち主も 来ない)
    struct PostRef: Equatable, Decodable {
        let shotId: String
        var unavailable: Bool? = nil
        var ownerUid: String? = nil
        var ownerName: String? = nil
        var ownerAvatarUrl: String? = nil
        var url: String? = nil
        var kind: String? = nil
        var takenAt: String? = nil
        var visible: Bool { unavailable != true && url != nil }
    }

    enum PostSent: Equatable { case sent(Message), notVisible, gone, limited, failed }

    /// 投稿を 1対1 に 送る(本文は 空)。受ける 人に 見えない 投稿は サーバーが 409(post_not_visible)
    @MainActor static func sendPost(shotID: String, to other: String, clientID: String = newClientID()) async -> PostSent {
        guard isEnabled, !other.isEmpty else { return .failed }
        struct R: Decodable { let id: String?; let createdAt: String?; var post: PostRef? }
        do {
            let r = try await LattagAPI.send("POST", path(other), json: ["client_msg_id": clientID, "body": "", "post": ["shotId": shotID]], as: R.self)
            guard let id = r.id, let at = r.createdAt else { return .failed }
            return .sent(Message(id: id, senderID: selfID, text: "", createdAt: date(at) ?? Date(), stamp: at, post: r.post ?? PostRef(shotId: shotID)))
        } catch {
            let f = error as? LattagAPI.Failure
            if f?.status == 409 { return .notVisible }
            switch f?.status { case 404: return .gone; case 429: return .limited; default: return .failed }
        }
    }
}
