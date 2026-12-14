import SwiftUI

// 段階93:友だちで ない 人の プロフィールの「今日の写真」。サーバー(GET /v1/users/:uid/today-preview)が 返す
// 32px 以下の ぼかし ・ 撮った 時刻 ・ 枚数 だけで、FriendTodayCardS92 の「まだ」の 形に 鍵の 札「友だちになると見られる」。
// 本物の 写真 ・ ひとこと ・ タグ ・ 場所は 来ない(サーバーが 出さない)。札を 押すと 上の［申請する］が はねる。

enum StrangerTodayRulesS93 {
    struct Preview: Decodable, Equatable { let blurUrl: String?; let takenAt: String; let count: Int }
    private struct Response: Decodable { let preview: Preview? }

    /// サーバーの 答え → カードの 中身(枚数ぶんの まだの 1枚 ・ 先頭に ぼかし)。nil = 今日は ない
    static func post(id: String, name: String, preview: Preview?, blur: UIImage?) -> YesterdayV64Input.Post? {
        guard let preview, preview.count > 0 else { return nil }
        let at = ISO8601DateFormatter.lattagFractional.date(from: preview.takenAt) ?? ISO8601DateFormatter().date(from: preview.takenAt)
        var p = YesterdayV64Input.Post(id: id, name: name, published: false, friendID: id)
        p.locked = (0..<min(3, preview.count)).map { i in
            YesterdayV64Input.Photo(id: "preview-\(id)-\(i)", image: i == 0 ? blur : nil, time: at.map(HomeV134Rules.clock) ?? "", tag: nil, captured: at, opened: false)
        }
        return p
    }

    static func load(uid: String, name: String) async -> YesterdayV64Input.Post? {
        #if DEBUG
        if let mode = UserDefaults.standard.string(forKey: "debugStrangerToday") {
            guard mode == "photo" else { return nil }
            let iso = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-15 * 3600))
            return post(id: uid, name: name, preview: .init(blurUrl: nil, takenAt: iso, count: 2), blur: SampleData.iconSample("e"))
        }
        #endif
        guard LattagFriends.on, let r = try? await LattagAPI.get("/v1/users/\(uid)/today-preview", as: Response.self), let pv = r.preview else { return nil }
        var img: UIImage?
        if let u = pv.blurUrl.flatMap(URL.init(string:)) { img = await FeedImageCache.fetch(key: "tp-\(uid)-\(pv.takenAt)", url: u) }
        return post(id: uid, name: name, preview: pv, blur: img)
    }
}

extension ISO8601DateFormatter {
    /// サーバーの 時刻(小数秒つき)
    static let lattagFractional: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
}

/// 友だち前の カード:ぼかし + 鍵の 札 / 無い 日は 静かな 1行
struct StrangerTodayCardS93: View {
    let personID: String
    let name: String
    /// 札を 押した(上の［申請する］を はねさせる)
    var onSealed: () -> Void
    @State private var post: YesterdayV64Input.Post?
    @State private var loaded = false

    var body: some View {
        Group {
            if let post {
                FriendTodayCardS92(name: name, state: .locked(post), onOpen: {}, onSealed: onSealed)
            } else if loaded {
                TodayCardEmptyS92(text: LTCopy.s92TodayNone) { EmptyView() }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("profile.today.none")
            } else {
                Color.clear.frame(height: 1)                           // 読む 間(空の Group では .task が 動かない)
            }
        }
        .task(id: personID) {
            post = await StrangerTodayRulesS93.load(uid: personID, name: name)
            loaded = true
        }
    }
}

/// 段階93:押すたびに 1回 はねる(scaleEffect だけ ・ 視差効果を減らす では 動かない)
struct NudgeS93: ViewModifier {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { v, s in v.scaleEffect(reduceMotion ? 1 : s) } keyframes: { _ in
            KeyframeTrack { SpringKeyframe(1.06, duration: 0.14, spring: .snappy); SpringKeyframe(1, duration: 0.3, spring: .bouncy) }
        }
    }
}
