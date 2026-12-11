import SwiftUI

// 段階92:人の プロフィールの「今日の写真」(BeReal の「今日のBeReal」)。［メッセージ］の 下の カード 1枚。
// ひらいた 投稿(9:00 の 分)= 写真 ・ 撮った 時刻 + 待った 時間 ・ 枚数。まだの 1枚 = LockedPostV86 と 同じ 小さな ぼかし + 鍵(本物の 写真は 読まない)。
// 無い 日は 静かな 1行。データは FriendFeedStore の 投稿(友だち 1人 = 1つ。ひらいた 人は まだの 分を 持たない)。

enum FriendTodayRulesS92 {
    static let radius: CGFloat = 28
    static let thumbWidth: CGFloat = 96

    enum State {
        case opened(YesterdayV64Input.Post)
        case locked(YesterdayV64Input.Post)
        case none
    }

    /// その 人の 今日の 1枚(友だちの 投稿 だけ ・ 公開垢の フォロー分は 見ない)
    static func state(friendID: String, posts: [YesterdayV64Input.Post]) -> State {
        guard !friendID.isEmpty, let p = posts.first(where: { $0.friendID == friendID && !$0.followed }) else { return .none }
        if p.published, let first = p.photos.first, first.opened { return .opened(p) }
        if !p.locked.isEmpty || (p.published && !p.photos.isEmpty) { return .locked(p) }
        return .none
    }

    /// まだの 1枚(ぼかしの 元 ・ 時刻 ・ タグ ・ 曲)。ひらいて いない のせた 写真も ここ(絵は lockedPlate だけ)
    static func lockedPhoto(_ p: YesterdayV64Input.Post) -> YesterdayV64Input.Photo? { p.locked.first ?? p.photos.first }

    /// 右の 2行目:時刻 ・ 待った 時間(撮った 時刻が 無ければ 時刻 だけ)
    static func openedLine(_ ph: YesterdayV64Input.Photo) -> String {
        [ph.time, ph.captured.map { HomeV134Rules.waitedLabel(captured: $0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " ・ ")
    }
    /// まだの 1枚の タグ ・ 曲(1行)
    static func lockedExtras(_ ph: YesterdayV64Input.Photo?) -> String {
        guard let ph else { return "" }
        var parts = (ph.tags.isEmpty ? [ph.tag].compactMap { $0 } : ph.tags).map { "#\($0)" }
        if let m = ph.music { parts.append("♪ " + PostChipsV134.musicLine(m)) }
        return parts.joined(separator: " ")
    }

    #if DEBUG
    /// 見本どり 用:`-debugTodayCard opened|locked|none`(nil = ふだんの データ)
    static func debugPost(id: String, name: String) -> [YesterdayV64Input.Post]? {
        guard let mode = UserDefaults.standard.string(forKey: "debugTodayCard") else { return nil }
        let cal = Calendar.current, y = cal.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let at = cal.date(bySettingHour: 21, minute: 4, second: 0, of: y)
        switch mode {
        case "opened":
            let photos = ["c", "e", "a"].enumerated().map { i, k in
                YesterdayV64Input.Photo(id: "dbg-today-\(i)", image: SampleData.iconSample(k), time: "21:04", tag: nil, captured: at, opened: true)
            }
            return [.init(id: id, name: name, photos: photos, published: true, friendID: id)]
        case "locked":
            var ph = YesterdayV64Input.Photo(id: "dbg-today-l", image: SampleData.iconSample("b"), time: "12:41", tag: "ひるごはん",
                                             music: MusicPick(title: "夜に駆ける", artist: "YOASOBI", artworkURL: nil, link: nil, service: .apple, songID: nil), opened: false)
            ph.tags = ["ひるごはん", "代々木"]
            var p = YesterdayV64Input.Post(id: id, name: name, published: false, friendID: id)
            p.locked = [ph]
            return [p]
        default: return []
        }
    }
    #endif
}

struct FriendTodayCardS92: View {
    let name: String
    let state: FriendTodayRulesS92.State
    var onOpen: () -> Void
    /// 段階93:友だち前(ぼかしに 鍵の 札「友だちになると見られる」)。押すと 呼ぶ(上の［申請する］が はねる)
    var onSealed: (() -> Void)? = nil
    @Environment(\.ltToast) private var toast
    @State private var lift = 0

    var body: some View {
        switch state {
        case .opened(let p):
            Button(action: onOpen) { row { openedThumb(p) } text: { openedText(p) } }
                .buttonStyle(.lt(.card, haptic: .tap))
                .accessibilityLabel(LTCopy.s92TodayOpenA11y(name: name))
                .accessibilityValue(p.photos.first.map(FriendTodayRulesS92.openedLine) ?? "")
                .accessibilityIdentifier("profile.today")
        case .locked(let p):
            Button {
                lift += 1
                if let onSealed { LTHaptics.play(.tap); onSealed(); return }
                let line = LTCopy.s86LockedToast(name: name)
                NotYetV171.touch(condition: line); toast(line)
            } label: { row { lockedThumb(p) } text: { if onSealed != nil { sealedText(p) } else { lockedText(p) } } }
                .buttonStyle(.lt(.card, haptic: nil))
                .accessibilityLabel(onSealed != nil ? LTCopy.s57ProfileSealed : LTCopy.s86LockedA11y(name: name))
                .accessibilityValue(LockedPostV86.spokenValue(FriendTodayRulesS92.lockedPhoto(p), post: p))
                .accessibilityIdentifier("profile.today.locked")
        case .none:
            TodayCardEmptyS92(text: LTCopy.s92TodayNone) { EmptyView() }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("profile.today.none")
        }
    }

    private func row<T: View, X: View>(@ViewBuilder _ thumb: @escaping () -> T, @ViewBuilder text: @escaping () -> X) -> some View {
        TodayCardRowS92(thumb: thumb, text: text)
    }

    // MARK: ひらいた

    private func openedThumb(_ p: YesterdayV64Input.Post) -> some View {
        FeedPhotoReaderV25(photo: p.photos.first) { img in
            ZStack {
                LTColor.surface3
                if let img { Image(uiImage: img).resizable().scaledToFill() }
                if p.photos.first?.video != nil {
                    Image(systemName: "play.fill").font(LTFont.fixed(11, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 24, height: 24).background(Color.black.opacity(0.45), in: Circle())
                }
            }
        }
    }

    @ViewBuilder private func openedText(_ p: YesterdayV64Input.Post) -> some View {
        if let ph = p.photos.first {
            Text(ph.time).font(LTFont.ui(26, weight: .heavy)).foregroundStyle(LTColor.ink).monospacedDigit().lineLimit(1)
            if let c = ph.captured {
                Text(HomeV134Rules.waitedLabel(captured: c)).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            if p.photos.count > 1 {
                Label(LTCopy.s92GridShotsA11y(count: "\(p.photos.count)"), systemImage: "square.stack.fill")
                    .font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 9).frame(height: 24).background(Color.white.opacity(0.1), in: Capsule())
            }
        }
    }

    // MARK: まだ

    private func lockedThumb(_ p: YesterdayV64Input.Post) -> some View {
        let ph = FriendTodayRulesS92.lockedPhoto(p)
        return ZStack {
            LTColor.surface3
            if let plate = ph?.lockedPlate { Image(uiImage: plate).resizable().scaledToFill() }
            else if p.published == false, let ph, let img = ph.image { Image(uiImage: LockedPostV86.plate(id: ph.id, img)).resizable().scaledToFill() }
            else {
                LinearGradient(colors: [LTAvatarRules.color(for: LTAvatarRules.key(name: name, id: p.friendID)).opacity(0.55), LTColor.surface2],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Color.black.opacity(0.22)       // 段階97:ぼかしの 絵は 暗さを 焼きこみ済み(LockedVeilV97)。グラデーション だけ 黒を 重ねる
            }
            Image(systemName: "lock.fill").font(LTFont.fixed(18, weight: .semibold)).foregroundStyle(.white.opacity(0.9)).notYetLift(trigger: lift)
        }
    }

    /// 段階93:友だち前:撮った 時刻(大きく)+ 枚数 + ガラスの 札(鍵 +「友だちになると見られる」)
    @ViewBuilder private func sealedText(_ p: YesterdayV64Input.Post) -> some View {
        let ph = FriendTodayRulesS92.lockedPhoto(p)
        if let t = ph?.time, !t.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(t).font(LTFont.ui(26, weight: .heavy)).foregroundStyle(LTColor.ink).monospacedDigit().lineLimit(1)
                if p.locked.count > 1 { Text(LTCopy.s92GridShotsA11y(count: "\(p.locked.count)")).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2) }
            }
        }
        HStack(spacing: 6) {
            Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .bold))
            Text(LTCopy.s57ProfileSealed).font(LTFont.ui(12.5, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.85)
        }
        .foregroundStyle(LTColor.ink)
        .padding(.horizontal, 11).frame(height: 30)
        .background(Color.white.opacity(0.1), in: Capsule())
        .overlay(Capsule().strokeBorder(LTColor.hairline2))
        .accessibilityIdentifier("profile.sealed")
    }

    @ViewBuilder private func lockedText(_ p: YesterdayV64Input.Post) -> some View {
        let ph = FriendTodayRulesS92.lockedPhoto(p)
        Text(LTCopy.s86LockedBadge(name: name)).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(2).minimumScaleFactor(0.8)
        if let t = ph?.time, !t.isEmpty { Text(t).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).monospacedDigit() }
        let extras = FriendTodayRulesS92.lockedExtras(ph)
        if !extras.isEmpty { Text(extras).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).truncationMode(.tail) }
    }
}

/// 段階92:今日の 写真の カードの 形(友だち ・ 自分で 同じ):surface2 ・ 角丸 28 ・ 左に 3:4 の 写真 ・ 右に 字
struct TodayCardRowS92<T: View, X: View>: View {
    @ViewBuilder var thumb: () -> T
    @ViewBuilder var text: () -> X
    var body: some View {
        HStack(spacing: 14) {
            thumb()
                .frame(width: FriendTodayRulesS92.thumbWidth, height: FriendTodayRulesS92.thumbWidth * 4 / 3)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(LTCopy.s92TodayTitle).font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
                text()
            }
            Spacer(minLength: 0)
        }
        .padding(10).padding(.trailing, 6)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: FriendTodayRulesS92.radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: FriendTodayRulesS92.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
    }
}

/// 段階92:今日の カードの「何も ない」形(静かな 1行 + 右に 任意の ボタン)
struct TodayCardEmptyS92<B: View>: View {
    let text: String
    @ViewBuilder var trailing: () -> B
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "camera").font(LTFont.fixed(15, weight: .semibold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
            Text(text).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.leading, 18).padding(.trailing, 8).frame(minHeight: 60)
        .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: FriendTodayRulesS92.radius, style: .continuous))
    }
}
