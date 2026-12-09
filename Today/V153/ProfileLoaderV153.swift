import UIKit
import SwiftUI

/// Friend の プロフィールを サーバー(lattag-server)から 読んで `PeopleStoreV147` に 入れる(DEBUG の API モードだけ)。
/// 今まで:Home の 投稿の 人を CloudKit の ID で しか 探さなかった ため、サーバーの Friend の プロフィールが 空に なって いた
@MainActor
enum ProfileLoaderV153 {
    static func relation(_ s: String) -> RelationV147 {
        switch s { case "friend": return .friend; case "me": return .me; case "requested": return .requested; case "incoming": return .incoming; default: return .none }
    }
    /// "2026-12" → その 月の 1日(SINCE の 表示用)
    static func sinceDate(_ s: String?) -> Date? {
        guard let s, s.count >= 7 else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM"; f.timeZone = TimeZone(identifier: "Asia/Tokyo")
        return f.date(from: String(s.prefix(7)))
    }

    /// F-E-03:読みこみを 待つ 長さ。こえたら 画面は「読みこめませんでした」と「もう一度」を 出す
    static let timeout: TimeInterval = 5

    /// プロフィールを 読んで 入れる。入れられたら true、API モードで ない ・ 失敗した 時は false(黙って 終わらない)。
    /// F-E-03:名前 ・ @ID は 画像を 待たずに 先に 入れ、アイコンと カバーは あとから(opacity で)入れる
    @discardableResult
    static func load(_ uid: String) async -> Bool {
        guard LattagFriends.on, let p = await LattagFriends.profile(uid: uid) else { return false }
        let old = PeopleStoreV147.shared.person(uid)
        let pins: [PinnedPhotoV147] = (p.pins ?? []).map { pin in
            let taken = pin.takenAt.flatMap { ISO8601DateFormatter.lattag.date(from: $0) } ?? Date()
            return PinnedPhotoV147(id: pin.id, takenAt: taken, waited: 0, tags: pin.tags ?? [], imageURL: URL(string: pin.url))
        }
        // F-E-01(決まり6):カバーは 友だちの 時だけ 読む(サーバーも 友だち前は null。古い サーバーが 返しても 落とさない)
        let isFriend = relation(p.relation) == .friend
        // 段階47:公開垢の カバーは サーバーが 公開の 道で 見られる 時 だけ URL を 返す(7日 以内 ・ 9:00〜24:00)。鍵垢の 友だち前は 今の まま 読まない
        let readsCover = PublicRulesS47.readsCover(isFriend: isFriend, visibility: .from(p.visibility))
        let avatarURL = p.avatarUrl.flatMap(URL.init(string:)), coverURL = readsCover ? p.coverUrl.flatMap(URL.init(string:)) : nil
        // 1) 名前 ・ @ID ・ 関係(アイコンは 前に 読んだ 物が あれば それ。カバーは カバーの ある 人だけ 前の 物を のこす)
        var person = PersonV147(id: uid, name: p.name, handle: p.handle, avatar: nil, tags: Array((p.tags ?? []).compactMap(\.t).prefix(3)), relation: relation(p.relation))
        person.since = sinceDate(p.since)
        person.cover = coverURL == nil ? nil : old?.cover
        person.nameEmoji = CoverRulesV161.isValidEmoji(p.nameEmoji ?? "") ? (p.nameEmoji ?? "") : ""
        person.avatarDate = p.avatarDate.flatMap { ISO8601DateFormatter.lattag.date(from: $0) }
        person.shots = p.stats?.shots; person.kept = p.stats?.kept
        person.pins = pins
        // 段階47:公開垢 だけ visibility / recent が 来る(無い = 鍵 ・ 古い サーバーも 鍵)。友だちには 公開の 写真の 段を 出さない
        person.visibility = .from(p.visibility)
        person.following = p.following ?? false
        person.publicRecent = person.visibility == .public ? (p.recent ?? .init(locked: false, shots: [])) : .init(locked: false, shots: [])
        person.mutual = (p.mutual ?? []).map { MutualFriendsV152.Face.from(.init(uid: $0.uid, handle: "", name: $0.name, avatarUrl: $0.avatarUrl)) }   // F-D-15
        PeopleStoreV147.shared.upsert(person)
        PeopleStoreV147.shared.setMutual(uid, person.mutual)
        // 関係が かわった(申請 → Friend など)時は ピンを 入れかえる
        PeopleStoreV147.shared.setRelationKeepingData(uid, person.relation, pins: pins)
        // 2) 画像は あとから(2つ いっしょに 読む)。段階79:アイコンの キーは 絵ごと(URL の パス = サーバーの 版)。前は 人ごとの 1つの キーで、
        //    1回 読むと 相手が 絵を かえても 7日 古い 絵の まま だった
        let avatarKey = avatarURL.map { FriendFeedStore.avatarKey(.init(uid: uid, handle: p.handle, name: p.name, avatarUrl: $0.absoluteString)) } ?? ""
        async let avatar = image(avatarURL, key: avatarKey)
        async let cover = image(coverURL, key: coverURL.map { "c-\(uid)-\($0.path)" } ?? "")
        let (a, c) = await (avatar, cover)
        withAnimation(.easeOut(duration: 0.35)) { PeopleStoreV147.shared.setImages(uid, avatar: a, cover: c, hasCover: coverURL != nil, hasAvatar: avatarURL != nil) }
        return true
    }

    private static func image(_ url: URL?, key: String) async -> UIImage? {
        guard let url else { return nil }
        return await FeedImageCache.fetch(key: key, url: url)
    }
}
