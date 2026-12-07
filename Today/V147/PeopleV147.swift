import SwiftUI
import UIKit
import Observation

// v147 S4:人の データを 1か所に(PeopleStore)・アイコンを 1つの 部品に(AvatarViewV147)・ピンの 型。見本:design/v147/reference/FriendModel.swift ・ AvatarView.swift
// ・今の アプリに ある データ(名前・アイコンの 写真)だけを 使う。足りない 物(@ID・タグ・Friend に なった 日)は 項目を 足さずに 空に する(出さない)
// ・サーバー(Worker)と CloudKit の スキーマは 変えない。ピンは 12/17 まで 端末の 中だけ(LocalPinSourceV147)

// MARK: - 型

enum RelationV147: Equatable {
    case me
    case friend
    case none
    case requested      // 自分が 申請した
    case incoming       // 相手から 来ている
}

/// ピンした 写真。のせた 写真から 3枚まで。ピンして いる 間は 7日で 消えない
struct PinnedPhotoV147: Identifiable, Hashable, Codable {
    let id: String              // LaterPhoto.id の 文字
    let takenAt: Date
    let waited: TimeInterval    // 撮ってから ひらくまで
    var tags: [String]
    /// サーバー(lattag-server)の ピンの 画像。端末の 写真では ない 時だけ(API モード)
    var imageURL: URL? = nil
    func isOlderThan7Days(now: Date = .now) -> Bool { now.timeIntervalSince(takenAt) > 7 * 86_400 }
}

struct PersonV147: Identifiable {
    let id: String
    var name: String
    var handle: String?                 // 今の データに ある 時だけ(@ は つけない)
    var avatar: UIImage?
    var avatarVersion: Date?
    var tags: [String] = []             // 今の データに ある 時だけ(3つまで)
    var relation: RelationV147
    var since: Date?                    // Friend に なった 日(わかる 時だけ)
    var pins: [PinnedPhotoV147] = []
    /// v161:カバー・名前の となりの 絵文字・アイコンの 写真を のせた 日・SHOTS / KEPT(Friend だけ サーバーから)
    var cover: UIImage?
    var nameEmoji = ""
    var avatarDate: Date?
    var shots: Int?
    var kept: Int?
    /// F-D-15:共通の 友だち(顔だけ ・ 数は 出さない)。サーバーの プロフィールから
    var mutual: [MutualFriendsV152.Face] = []
    /// 段階47:相手の 公開範囲(nil = まだ 読んで いない → 鍵と 同じ)・ フォロー中か ・ 公開の 写真(公開垢 + 友だち前 だけ)
    var visibility: AccountVisibilityS47? = nil
    var following: Bool? = nil
    var publicRecent: LattagFollowsS47.RecentBlock? = nil

    var initial: String { String(name.prefix(1)) }
    var isPublic: Bool { visibility == .public }
    var isFollowing: Bool { following == true }
    /// 公開の 写真(9:00 まえ ・ 公開垢で ない 時は 空)
    var publicShots: [LattagFollowsS47.Recent] { isPublic && !publicLocked ? (publicRecent?.shots ?? []) : [] }
    var publicLocked: Bool { publicRecent?.locked == true }
    var hue: AvatarHueV147 { AvatarHueV147.of(id) }
    var isFriend: Bool { relation == .friend }
}

// MARK: - 頭文字の 色(7色・角度 140°)

enum AvatarHueV147: Int, CaseIterable {
    case pink, blue, violet, amber, coral, green, gray

    var colors: [Color] {
        switch self {
        case .pink:   [Color(hex6: 0xFFC2D8), Color(hex6: 0xEC5E97)]
        case .blue:   [Color(hex6: 0xA9D2FF), Color(hex6: 0x4C79F0)]
        case .violet: [Color(hex6: 0xC4B3FF), Color(hex6: 0x6B52D9)]
        case .amber:  [Color(hex6: 0xFFE594), Color(hex6: 0xF2A12A)]
        case .coral:  [Color(hex6: 0xFFCFA8), Color(hex6: 0xFF7845)]
        case .green:  [Color(hex6: 0xC7F5D6), Color(hex6: 0x33BE84)]
        case .gray:   [Color(hex6: 0xD9D9DE), Color(hex6: 0x7C7C86)]
        }
    }
    var gradient: LinearGradient { LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.18, y: 0.08), endPoint: UnitPoint(x: 0.82, y: 0.92)) }

    /// uid から 毎回 同じ 色(端末が ちがっても 同じ)
    static func of(_ uid: String) -> AvatarHueV147 {
        var h: UInt32 = 2_166_136_261
        for b in uid.utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }
        return allCases[Int(h % UInt32(allCases.count))]
    }
}

// MARK: - 1か所の 入れ物

@MainActor @Observable
final class PeopleStoreV147 {
    static let shared = PeopleStoreV147()
    private(set) var people: [String: PersonV147] = [:]

    func person(_ id: String) -> PersonV147? { people[id] }
    var friends: [PersonV147] { people.values.filter(\.isFriend).sorted { $0.name < $1.name } }

    /// 今の アプリの「Friend を 読む 所」から 呼ぶ。同じ 人は 上書き(関係だけ 新しい 方)
    func upsert(_ p: PersonV147) {
        var n = p
        if let old = people[p.id] {
            if n.avatar == nil { n.avatar = old.avatar }
            if n.handle == nil { n.handle = old.handle }
            if n.tags.isEmpty { n.tags = old.tags }
            if n.pins.isEmpty { n.pins = old.pins }
            if n.since == nil { n.since = old.since }
            if n.mutual.isEmpty { n.mutual = old.mutual }
            if n.visibility == nil { n.visibility = old.visibility }      // 段階47:読んで いない 所から の upsert で 消さない
            if n.following == nil { n.following = old.following }
            if n.publicRecent == nil { n.publicRecent = old.publicRecent }
        }
        people[p.id] = n
    }
    /// F-D-15:サーバーの 共通の 友だちで 置きかえる(空なら 空に する)
    func setMutual(_ id: String, _ faces: [MutualFriendsV152.Face]) { people[id]?.mutual = faces }
    /// サーバーから 読んだ 関係と ピンで そろえる(Friend で なければ ピンは 空)
    func setRelationKeepingData(_ id: String, _ r: RelationV147, pins: [PinnedPhotoV147]) {
        people[id]?.relation = r
        people[id]?.pins = r == .friend ? pins : []
    }
    /// F-E-03:名前の あとから 届いた アイコン ・ カバー。アイコンは 読めた 時だけ 入れかえ、カバーは カバーの ない 人なら 外す
    func setImages(_ id: String, avatar: UIImage?, cover: UIImage?, hasCover: Bool) {
        guard people[id] != nil else { return }
        if let avatar { people[id]?.avatar = avatar }
        if let cover { people[id]?.cover = cover } else if !hasCover { people[id]?.cover = nil }
    }
    /// 段階47:フォロー / フォローを やめた(返事の あと)
    func setFollowing(_ id: String, _ on: Bool) { people[id]?.following = on }
    /// 段階47:鍵に もどって いた(フォローが 409 private_account)時など
    func setVisibility(_ id: String, _ v: AccountVisibilityS47) {
        people[id]?.visibility = v
        if v == .private { people[id]?.publicRecent = nil; people[id]?.following = false }
    }
    func setRelation(_ id: String, _ r: RelationV147) {
        people[id]?.relation = r
        if r == .friend, people[id]?.since == nil { people[id]?.since = .now }
        if r != .friend { people[id]?.pins = [] }
    }
}

// MARK: - ピンの 出どころ

/// 自分の ピン:12/17 までは 端末の 中だけ。Friend の ピンを 相手の 端末に 届けるのは、12/17 の あと(プロフィールに pins を 足して から)
protocol PinSourceV147 {
    func myPins() -> [PinnedPhotoV147]
    func setMyPins(_ pins: [PinnedPhotoV147])
    func friendPins(_ uid: String) async -> [PinnedPhotoV147]
}

struct LocalPinSourceV147: PinSourceV147 {
    private let key = "lattag.myPins.v1"
    func myPins() -> [PinnedPhotoV147] {
        guard let d = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([PinnedPhotoV147].self, from: d)) ?? []
    }
    func setMyPins(_ pins: [PinnedPhotoV147]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(pins.prefix(3))), forKey: key)
    }
    func friendPins(_ uid: String) async -> [PinnedPhotoV147] { [] }       // 12/17 の あと
}

/// 見た ピン・見た アイコン写真を 覚える(端末だけ)。現像は「はじめて 見る」合図
@MainActor @Observable
final class SeenPinsV147 {
    static let shared = SeenPinsV147()
    private let key = "lattag.seenPins.v1"
    private var seen: Set<String>
    init() { seen = Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    func isNew(owner: String, pin: PinnedPhotoV147) -> Bool { !seen.contains("\(owner)|\(pin.id)") }
    func isNewAvatar(owner: String, version: String) -> Bool { !seen.contains("\(owner)|avatar|\(version)") }
    func markSeen(owner: String, pins: [PinnedPhotoV147]) { pins.forEach { seen.insert("\(owner)|\($0.id)") }; persist() }
    func markAvatarSeen(owner: String, version: String) { seen.insert("\(owner)|avatar|\(version)"); persist() }
    private func persist() { UserDefaults.standard.set(Array(seen.suffix(600)), forKey: key) }
}

// MARK: - 書式

enum PinFormatV147 {
    static func day(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: d)
        return "\(c.month ?? 0).\(String(format: "%02d", c.day ?? 0))"
    }
    static func stamp(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "'%02d %02d %02d", (c.year ?? 0) % 100, c.month ?? 0, c.day ?? 0)
    }
    /// F-Z-12:書き方は HomeV134Rules.waitedText の 1つ(「16時間20分待った」)
    static func waited(_ s: TimeInterval) -> String { HomeV134Rules.waitedText(seconds: s) }
    static func since(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: d)
        return "\(c.year ?? 0)年\(c.month ?? 0)月から"
    }
}

// MARK: - アイコン(小さい所は ぜんぶ これ)

struct AvatarViewV147: View {
    let image: UIImage?
    let initial: String
    let hue: AvatarHueV147
    var size: CGFloat = 36

    init(_ p: PersonV147, size: CGFloat = 36) { image = p.avatar; initial = p.initial; hue = p.hue; self.size = size }
    /// 今の データ(名前・写真だけ)から
    init(name: String, id: String, image: UIImage?, size: CGFloat = 36) { self.image = image; initial = String(name.prefix(1)); hue = AvatarHueV147.of(id); self.size = size }

    var body: some View {
        ZStack {
            Circle().fill(hue.gradient)
            Text(initial).font(.system(size: size * 0.42, weight: .heavy)).foregroundStyle(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .frame(width: size, height: size).clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// 名前と アイコンを 押すと、その 人の プロフィールへ(投稿・ストーリー・一覧・通知で そろえる)
private struct OpenProfileKeyV147: EnvironmentKey { static let defaultValue: (String) -> Void = { _ in } }
extension EnvironmentValues {
    var openProfileV147: (String) -> Void {
        get { self[OpenProfileKeyV147.self] }
        set { self[OpenProfileKeyV147.self] = newValue }
    }
}

struct OpensProfileV147: ViewModifier {
    let personID: String
    @Environment(\.openProfileV147) private var open
    func body(content: Content) -> some View {
        content.contentShape(Rectangle()).onTapGesture { LTHaptics.play(.tap); open(personID) }
            .accessibilityAddTraits(.isButton).accessibilityHint("プロフィールを見る")
    }
}
extension View { func opensProfile(_ id: String) -> some View { modifier(OpensProfileV147(personID: id)) } }

struct PressScaleV147: ButtonStyle {
    var scale: CGFloat = 0.95
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? scale : 1).animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: - プロフィールを 開く(どの 画面からでも 同じ 作りで)

/// ホストが 用意する「その 人の プロフィールを 作る」関数。シートの 中からも 同じ もので 全画面で 開く(もどると 来た 所へ もどる)
private struct ProfileBuilderKeyV147: EnvironmentKey {
    static let defaultValue: (String, @escaping () -> Void) -> AnyView = { _, _ in AnyView(EmptyView()) }
}
extension EnvironmentValues {
    var profileBuilderV147: (String, @escaping () -> Void) -> AnyView {
        get { self[ProfileBuilderKeyV147.self] }
        set { self[ProfileBuilderKeyV147.self] = newValue }
    }
}

struct IDV147: Identifiable, Hashable { let id: String }

private struct FriendProfileCoverV147: ViewModifier {
    @Binding var id: String?
    @Environment(\.profileBuilderV147) private var build
    func body(content: Content) -> some View {
        content.fullScreenCover(item: Binding(get: { id.map(IDV147.init) }, set: { id = $0?.id })) { item in
            build(item.id) { id = nil }
        }
    }
}
extension View {
    /// この 画面の 上に その 人の プロフィールを 全画面で 出す(シート・通知・ストーリーの 中から)
    func friendProfileCoverV147(id: Binding<String?>) -> some View { modifier(FriendProfileCoverV147(id: id)) }
}

extension Notification.Name {
    /// 自分の Profile の [Friends] → Home の Friends シートを 「Friends」タブで ひらく
    static let openFriendsSheetV147 = Notification.Name("lattag.openFriendsSheetV147")
    /// プロフィールの 輪を 押した → Home で その 人の ストーリーを ひらく
    /// Memories の「今日」→ Home で 現像中の 画面を ひらく
    static let openDevelopingV148 = Notification.Name("lattag.openDevelopingV148")
    static let openStoryV147 = Notification.Name("lattag.openStoryV147")
    /// F-B-07:9:00 に ひらいた 画面(友だち 0人)→ Home の 招待の シート(写真は 出さない)
    static let openInviteCardV171 = Notification.Name("lattag.openInviteCardV171")
}
