import SwiftUI

// 段階91:友だちの 投稿の 右下の 縦の 列(チャットで 送る ・ コメント ・ シール)と 右上の レコード(曲)の 中身。
// サーバー:lattag-server/src/routes/post_social.ts(コメント ・ シール)・ dm.ts(post = チャットで 送る 投稿)。
// 見える 決まりは フィードと 同じ(サーバーが 毎回 たしかめる)。ここは 形 ・ 置き場 ・ 送る だけ。

/// シールの 種類(サーバーの STICKER_KINDS と 同じ 名前)。形 + 短い ことば だけ(顔は 使わない)
enum PostStickerKindV91: String, CaseIterable, Codable, Sendable {
    case suki, saiko, tensai, emoi, wakaru, matteta

    var word: String {
        switch self {
        case .suki: LTCopy.s91PostWordSuki
        case .saiko: LTCopy.s91PostWordSaiko
        case .tensai: LTCopy.s91PostWordTensai
        case .emoi: LTCopy.s91PostWordEmoi
        case .wakaru: LTCopy.s91PostWordWakaru
        case .matteta: LTCopy.s91PostWordMatteta
        }
    }
    /// 形(nil = まるい 9:00 の 札)
    var shape: PopShape? {
        switch self {
        case .suki: .heart
        case .saiko: .star
        case .tensai: .spark
        case .emoi: .flower
        case .wakaru: .hash
        case .matteta: nil
        }
    }
    /// 色は ポップの 4色 だけ
    var color: Color {
        switch self {
        case .suki: PopColor.pink
        case .saiko, .matteta: PopColor.sun
        case .tensai, .wakaru: PopColor.sky
        case .emoi: PopColor.lime
        }
    }
}

struct PostStickerV91: Identifiable, Equatable, Sendable {
    var authorID: String
    var authorName: String
    var avatarUrl: String? = nil
    var kind: PostStickerKindV91
    /// 写真の 中の 位置(0〜1)
    var x: Double
    var y: Double
    /// -20〜20°
    var rot: Double
    var mine = false
    var id: String { authorID }
}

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
    struct Sticker: Codable, Sendable { let author: Author; let kind: String; let x: Double; let y: Double; let rot: Double; var mine: Bool? = nil }
    struct Comment: Codable, Sendable { let id: String?; let author: Author; let text: String; let createdAt: String?; var mine: Bool? = nil; var canDelete: Bool? = nil }
}

enum PostSocialRulesV91 {
    static let commentMax = 300

    static func sticker(_ w: PostSocialWireV91.Sticker) -> PostStickerV91? {
        guard let k = PostStickerKindV91(rawValue: w.kind) else { return nil }           // 知らない 種類は 出さない
        return .init(authorID: w.author.uid, authorName: w.author.name ?? LTCopy.wordFriend, avatarUrl: w.author.avatarUrl, kind: k,
                     x: min(1, max(0, w.x)), y: min(1, max(0, w.y)), rot: min(20, max(-20, w.rot)), mine: w.mine == true)
    }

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

    /// タップで 貼る 時の 位置:写真の まんなか 寄り(はしの 12% は さける ・ 右下の 列 ・ 右上の レコードに かぶりにくい)
    static func randomSpot(seed: UInt64 = UInt64.random(in: 0...UInt64.max)) -> (x: Double, y: Double, rot: Double) {
        var g = SplitMix(seed)
        return (0.16 + g.unit() * 0.56, 0.18 + g.unit() * 0.56, -14 + g.unit() * 28)
    }

    /// ドロップした 位置(写真の 中の pt)→ 0〜1(写真の 外は nil)
    static func spot(_ p: CGPoint, in size: CGSize) -> (x: Double, y: Double)? {
        guard size.width > 0, size.height > 0, p.x >= 0, p.y >= 0, p.x <= size.width, p.y <= size.height else { return nil }
        return (Double(p.x / size.width), Double(p.y / size.height))
    }

    struct SplitMix { var s: UInt64; init(_ s: UInt64) { self.s = s }
        mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    }
}

/// 投稿ごとの コメントの 数 ・ シール(フィードの 値の 上に、自分が 書いた / 貼った 分を 重ねる)。
/// フィードを 読みなおしたら 重ねた 分は 捨てる(サーバーの 値が 正)
@MainActor @Observable
final class PostSocialStoreV91 {
    static let shared = PostSocialStoreV91()

    struct Entry: Equatable { var comments: Int; var stickers: [PostStickerV91] }
    private(set) var overrides: [String: Entry] = [:]
    /// コメントの 一覧(シートを ひらいた 時に 読む)
    private(set) var comments: [String: [PostCommentV91]] = [:]
    /// 貼った 人の 顔(uid → 絵)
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

    // MARK: シール(1人 1枚)

    func stick(_ shotID: String, kind: PostStickerKindV91, x: Double, y: Double, rot: Double, seed: Entry, myName: String) async -> Result {
        var e = entry(shotID, seed: seed)
        let before = e
        e.stickers.removeAll { $0.mine }
        e.stickers.append(.init(authorID: "me", authorName: myName, kind: kind, x: x, y: y, rot: rot, mine: true))
        overrides[shotID] = e                                                   // 先に 貼る(返事を 待たない)
        if sample { return .ok }
        do {
            _ = try await LattagAPI.call("PUT", "/v1/shots/\(shotID)/stickers/mine", json: ["kind": kind.rawValue, "x": x, "y": y, "rot": rot])
            return .ok
        } catch { overrides[shotID] = before; return Self.result(error) }       // 貼れなかった:もとに もどす
    }

    func peel(_ shotID: String, seed: Entry) async -> Result {
        var e = entry(shotID, seed: seed)
        let before = e
        e.stickers.removeAll { $0.mine }
        overrides[shotID] = e
        if sample { return .ok }
        do { _ = try await LattagAPI.call("DELETE", "/v1/shots/\(shotID)/stickers/mine"); return .ok }
        catch { if (error as? LattagAPI.Failure)?.status == 404 { return .ok }; overrides[shotID] = before; return Self.result(error) }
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
