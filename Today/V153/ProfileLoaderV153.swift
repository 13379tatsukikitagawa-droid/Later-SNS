import UIKit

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

    static func load(_ uid: String) async {
        guard LattagFriends.on, let p = await LattagFriends.profile(uid: uid) else { return }
        var avatar: UIImage?
        if let s = p.avatarUrl, let u = URL(string: s) { avatar = await FeedImageCache.fetch(key: "a-\(uid)-profile", url: u) }
        var cover: UIImage?
        if let s = p.coverUrl, let u = URL(string: s) { cover = await FeedImageCache.fetch(key: "c-\(uid)-\(u.path)", url: u) }
        let pins: [PinnedPhotoV147] = (p.pins ?? []).map { pin in
            let taken = pin.takenAt.flatMap { ISO8601DateFormatter.lattag.date(from: $0) } ?? Date()
            return PinnedPhotoV147(id: pin.id, takenAt: taken, waited: 0, tags: pin.tags ?? [], imageURL: URL(string: pin.url))
        }
        var person = PersonV147(id: uid, name: p.name, handle: p.handle, avatar: avatar, tags: Array((p.tags ?? []).compactMap(\.t).prefix(3)), relation: relation(p.relation))
        person.since = sinceDate(p.since)
        person.cover = cover; person.nameEmoji = CoverRulesV161.isValidEmoji(p.nameEmoji ?? "") ? (p.nameEmoji ?? "") : ""
        person.avatarDate = p.avatarDate.flatMap { ISO8601DateFormatter.lattag.date(from: $0) }
        person.shots = p.stats?.shots; person.kept = p.stats?.kept
        person.pins = pins
        PeopleStoreV147.shared.upsert(person)
        // 関係が かわった(申請 → Friend など)時は ピンを 入れかえる
        PeopleStoreV147.shared.setRelationKeepingData(uid, person.relation, pins: pins)
    }
}
