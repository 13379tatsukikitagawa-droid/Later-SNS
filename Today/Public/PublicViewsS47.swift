import SwiftUI
import UIKit

// 段階47(鍵垢 / 公開垢):画面の 部品。色は LTColor だけ(新しい 色 なし)・ ライムは 1かたまりに 1つ ・ 中身の 字は 12pt 以上 ・ 押せる 物は 44pt 以上。
// 数(フォロワー数 ・ フォロー数)は どこにも 出さない(LOCKED 3)。

// MARK: - 小さな 部品

/// 名前の 横の「フォロー中」(友だちでは ない 印)。かたむけない ・ ライムに しない
struct FollowingTagS47: View {
    var body: some View {
        Text(LTCopy.publicFollowing).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 8).frame(height: 22)
            .background(LTColor.surface3, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
            .accessibilityLabel(LTCopy.publicFollowing)
    }
}

/// フォロー中の 投稿の メニューの 中身(…と 長押しで 同じ):報告 ・ ブロック ・ フォローをやめる
struct PostMenuItemsS47: View {
    var onReport: () -> Void
    var onBlock: () -> Void
    var onUnfollow: (() -> Void)?
    var body: some View {
        Button { onReport() } label: { Label("この投稿を報告", systemImage: "exclamationmark.bubble") }
        if let onUnfollow { Button { onUnfollow() } label: { Label(LTCopy.publicUnfollowButton, systemImage: "person.badge.minus") } }
        Button(role: .destructive) { onBlock() } label: { Label("ブロック", systemImage: "hand.raised") }
    }
}

/// Home の 友だちの 下の 区切り(英語の 小見出し + 日本語 1行)
struct FollowedSectionHeadS47: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Following").font(LTFont.display(28)).foregroundStyle(.white)
            Text(LTCopy.publicFeedSub).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// 撮る 画面(キャプション)の「友だちだけ」。公開垢の 時 だけ 出す。初期 = オフ(公開)。オン = 黒地 白字 + 鍵
struct FriendsOnlyChipS47: View {
    @Binding var isOn: Bool
    /// せまい 時(SE ・ 曲を えらんだ 時):鍵の 絵 だけの 丸(44pt ・ 名前は VoiceOver で 読む)
    var iconOnly = false
    var body: some View {
        Button {
            Haptics.play(.tick)
            isOn.toggle()
            AudienceDraftS47.save(isOn)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: isOn ? "lock.fill" : "lock.open").font(LTFont.fixed(iconOnly ? 15 : 12, weight: .bold))
                if !iconOnly { Text(LTCopy.publicChipFriendsOnly).font(LTFont.ui(13, weight: .heavy)).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(isOn ? LTColor.ink : LTColor.ink2)
            .padding(.horizontal, iconOnly ? 0 : 12).frame(width: iconOnly ? 44 : nil, height: iconOnly ? 44 : 32)
            .background(isOn ? LTColor.bg : Color.clear, in: Capsule())
            .overlay(Capsule().strokeBorder(isOn ? LTColor.ink : LTColor.hairline2, lineWidth: isOn ? 1.5 : 1))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147())
        .accessibilityIdentifier("capture.friendsOnly")
        .accessibilityLabel(LTCopy.publicChipFriendsOnly)
        .accessibilityValue(isOn ? "オン" : "オフ")
        .accessibilityHint(LTCopy.publicChipHint)
        .accessibilityAddTraits(.isToggle)
    }
}

// MARK: - 設定の シート(鍵 / 公開)

/// 鍵 ⇄ 公開 を 切りかえる シート(中身の 高さ)。もう 一方を えらぶと 確認の 行と ボタン(ふつうの ボタン ・ 長押しに しない)
struct VisibilitySheetS47: View {
    var current: AccountVisibilityS47
    /// サーバーに 送る(DEBUG の 見本では 入れかえる)
    /// 2つめ = 生まれ年(公開に する 時 だけ ・ 段階50)
    var send: (AccountVisibilityS47, Int?) async -> LattagFollowsS47.SetResult = { await LattagFollowsS47.setVisibility($0, birthYear: $1) }
    var onDone: (AccountVisibilityS47) -> Void = { _ in }
    var startTarget: AccountVisibilityS47? = nil
    /// 段階50:サーバーに ある 生まれ年(GET /v1/me ・ DEBUG の 見本で 入れかえる)
    var serverBirthYear: () async -> Int? = { await AgeGateS50.fromServer() }
    /// 段階50:DEBUG の 見本:はじめから 生まれ年の 段を 出す
    var startAskingYear = false
    @Environment(\.dismiss) private var dismiss
    @State private var target: AccountVisibilityS47?
    @State private var busy = false
    @State private var note: String?
    @State private var askingYear = false              // 段階50:公開に する 前に 生まれ年を 1回 聞く
    @State private var pickedYear: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LTCopy.publicSettingsTitle).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(LTColor.ink)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                option(.private, icon: "lock.fill", title: LTCopy.publicOptionPrivate, sub: LTCopy.publicOptionPrivateSub)
                option(.public, icon: "globe", title: LTCopy.publicOptionPublic, sub: LTCopy.publicOptionPublicSub)
            }
            if askingYear {
                BirthYearStepS50(year: $pickedYear, busy: busy, onNext: { Task { await answerYear() } }, onCancel: { askingYear = false; target = nil; note = nil })
                    .transition(.opacity)
            } else if let t = target, t != current { confirm(t).transition(.opacity) }
            if let note {
                Text(note).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.2), value: target)
        .animation(.easeOut(duration: 0.2), value: askingYear)
        .onAppear { if target == nil { target = startTarget }; if startAskingYear { target = .public; askingYear = true } }
        .preferredColorScheme(.dark)
    }

    private func option(_ v: AccountVisibilityS47, icon: String, title: String, sub: String) -> some View {
        let picked = (target ?? current) == v
        return Button {
            guard !busy else { return }
            Haptics.play(.tick); note = nil
            target = v; askingYear = false
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: icon).font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink)
                    Spacer(minLength: 4)
                    if v == current { Image(systemName: "checkmark").font(LTFont.fixed(13, weight: .black)).foregroundStyle(LTColor.ink2).accessibilityHidden(true) }
                }
                Text(title).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                Text(sub).font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(picked ? LTColor.ink : LTColor.hairline, lineWidth: picked ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressScaleV147(scale: 0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)。\(sub)")
        .accessibilityValue(v == current ? "いまの設定" : "")
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("visibility.\(v.rawValue)")
    }

    /// 確認(だれが 見られるか ・ フォロー ・ 場所 ・ 戻すと 外れる / 鍵:フォロワーが 外れる ・ 友だちは そのまま)
    private func confirm(_ t: AccountVisibilityS47) -> some View {
        let lines = VisibilityConfirmS47.lines(to: t)
        return VStack(alignment: .leading, spacing: 10) {
            Text(VisibilityConfirmS47.title(to: t)).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.top, 6)
            ForEach(lines, id: \.text) { l in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: l.icon).font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink2).frame(width: 18).accessibilityHidden(true)
                    Text(l.text).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { Task { await apply(t) } } label: {
                Text(VisibilityConfirmS47.button(to: t)).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                    .opacity(busy ? 0 : 1)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(LTColor.lime, in: Capsule())
                    .overlay { if busy { ProgressView().controlSize(.small).tint(LTColor.limeInk) } }
            }
            .buttonStyle(PressScaleV147()).disabled(busy).padding(.top, 6)
            .accessibilityIdentifier("visibility.confirm")
            Button { Haptics.play(.tick); target = nil } label: {
                Text("やめる").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).frame(maxWidth: .infinity).frame(height: 44)
            }.buttonStyle(.plain).disabled(busy)
        }
    }

    /// 段階50:生まれ年を 決めた(端末に のこして から 公開へ)
    private func answerYear() async {
        guard let y = pickedYear, !busy else { return }
        AgeGateS50.save(y)
        await apply(.public)
    }

    /// retried = サーバーの 年に そろえて もう1回 送った あと(2回目は くり返さない)
    private func apply(_ t: AccountVisibilityS47, retried: Bool = false) async {
        guard !busy else { return }
        note = nil
        // 段階50:公開に する 時 だけ 生まれ年(1回 だけ 聞く ・ 18歳 以上と 確かめられない 人は 公開に しない)。
        // 端末に 無い ・ 18歳 未満の 時は 先に サーバーの 年を 見る(入れなおし ・ 問い合わせで 直した 年)。年は 公開の 本文に 毎回 のせる
        var year: Int?
        if t == .public {
            var local = AgeGateS50.year()
            if AgeGateS50.needsServerLookup(local: local) {
                busy = true
                let server = await serverBirthYear()
                busy = false
                if let y = AgeGateS50.resolved(local: local, server: server), y != local { AgeGateS50.save(y); local = y }
            }
            switch AgeGateS50.check(year: local) {
            case .ask:
                Haptics.play(.tick); askingYear = true; return
            case .under:
                askingYear = false; showUnderAge(); return
            case .ok(let y):
                year = y
            }
        }
        busy = true
        let r = await send(t, year)
        busy = false
        askingYear = false
        switch r {
        case .underAge:
            showUnderAge()
        case .birthYearLocked:
            // サーバーに 前に 入れた ちがう 年が ある:サーバーの 年に そろえて 1回 だけ 決めなおす
            busy = true
            let server = await serverBirthYear()
            busy = false
            if !retried, let s = server, AgeGateS50.isValid(s) { AgeGateS50.save(s); await apply(t, retried: true) }
            else if server != nil { showUnderAge() }
            else { Haptics.play(.warn); note = FriendActionV165.failedText; AccessibilityNotification.Announcement(FriendActionV165.failedText).post() }
        case .done(let v):
            Haptics.play(.success)
            onDone(v)
            dismiss()
        case .limited:
            Haptics.play(.warn); note = LTCopy.publicLimited
            AccessibilityNotification.Announcement(LTCopy.publicLimited).post()
        case .failed:
            Haptics.play(.warn); note = FriendActionV165.failedText
            AccessibilityNotification.Announcement(FriendActionV165.failedText).post()
        }
    }

    /// 段階50:18歳 以上と 確かめられない(端末の 判定 か サーバーの 403 "age")
    private func showUnderAge() {
        Haptics.play(.warn); target = nil; note = LTCopy.s50AgeUnder
        AccessibilityNotification.Announcement(LTCopy.s50AgeUnder).post()
    }
}

/// 確認の 文(テストで 見る)
enum VisibilityConfirmS47 {
    struct Line: Equatable { let icon: String; let text: String }
    static func title(to t: AccountVisibilityS47) -> String { t == .public ? LTCopy.publicConfirmToPublicTitle : LTCopy.publicConfirmToPrivateTitle }
    static func button(to t: AccountVisibilityS47) -> String { t == .public ? LTCopy.publicConfirmToPublicButton : LTCopy.publicConfirmToPrivateButton }
    static func lines(to t: AccountVisibilityS47) -> [Line] {
        t == .public
            ? [.init(icon: "eye", text: LTCopy.publicConfirmToPublicAnyone), .init(icon: "person.badge.plus", text: LTCopy.publicConfirmToPublicFollow),
               .init(icon: "location.slash", text: LTCopy.publicConfirmToPublicPlace), .init(icon: "lock", text: LTCopy.publicConfirmToPublicBack)]
            : [.init(icon: "person.badge.minus", text: LTCopy.publicConfirmToPrivateFollowers), .init(icon: "person.2", text: LTCopy.publicConfirmToPrivateFriends),
               .init(icon: "lock", text: LTCopy.publicConfirmToPrivatePhotos)]
    }
}

// MARK: - フォロワー / フォロー中 の 一覧(本人 だけ ・ 数は 出さない)

/// シートの item(Identifiable)
struct FollowListItemS47: Identifiable {
    let mode: FollowListS47.Mode
    var id: String { mode == .followers ? "followers" : "following" }
}

struct FollowListS47: View {
    enum Mode: Equatable { case followers, following }
    var mode: Mode
    /// DEBUG の 見本(nil = サーバー)
    var injected: [LattagFollowsS47.Person]? = nil
    var onClose: () -> Void = {}

    @State private var people: [LattagFollowsS47.Person] = []
    @State private var next: String?
    @State private var loading = true
    @State private var failed = false
    @State private var loadingMore = false
    @State private var asking: LattagFollowsS47.Person?
    @State private var busyIDs: Set<String> = []
    @State private var avatars: [String: UIImage] = [:]
    @State private var profileID: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                DisplayTitle(text: mode == .followers ? "Followers" : "Following", size: 44).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                Button { LTHaptics.play(.tap); onClose() } label: {
                    Image(systemName: "xmark").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                }.buttonStyle(HVPress(scale: 0.92)).accessibilityLabel("閉じる")
            }.padding(.horizontal, 18).padding(.top, 14)
            Text(mode == .followers ? LTCopy.publicFollowersSub : LTCopy.publicFollowingSub)
                .font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 2)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if failed { LoadFailedBarV170 { Task { await load(reset: true) } } }
                    if loading { LoadingSkeletonV171(rows: 3, onRetry: { Task { await load(reset: true) } }).padding(.top, 8) }
                    else if people.isEmpty, !failed {
                        Text(mode == .followers ? LTCopy.publicListEmptyFollowers : LTCopy.publicListEmptyFollowing)
                            .font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity).padding(.top, 60)
                    }
                    ForEach(people) { p in
                        row(p).onAppear { if p.id == people.last?.id { Task { await loadMore() } } }
                    }
                    if loadingMore { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12) }
                }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 40)
            }
        }
        .background(LTColor.sheet.ignoresSafeArea()).preferredColorScheme(.dark)
        .friendActionNoticeHostV165()
        .friendProfileCoverV147(id: $profileID)
        .task { await load(reset: true) }
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible) {
            if let p = asking {
                LTToastReader { toast in
                    Button(mode == .followers ? LTCopy.publicListRemove : LTCopy.publicUnfollowButton, role: .destructive) { Task { await remove(p, toast: toast) } }
                }
            }
            Button("やめる", role: .cancel) { asking = nil }
        } message: { Text(mode == .followers ? LTCopy.publicListRemoveNote : LTCopy.publicUnfollowNote) }
    }

    private var confirmTitle: String {
        guard let p = asking else { return "" }
        return mode == .followers ? LTCopy.publicListRemoveTitle(name: p.displayName) : LTCopy.publicUnfollowTitle
    }

    private func row(_ p: LattagFollowsS47.Person) -> some View {
        HStack(spacing: 12) {
            Button {
                LTHaptics.play(.tap)
                PeopleStoreV147.shared.upsert(PersonV147(id: p.uid, name: p.displayName, handle: p.handle, avatar: avatars[p.uid], relation: .none))
                profileID = p.uid
            } label: {
                HStack(spacing: 12) {
                    AvatarViewV147(name: p.displayName, id: p.uid, image: avatars[p.uid], size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.displayName).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                        if let h = p.handle, !h.isEmpty { Text("@\(h)").font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1) }
                    }
                    Spacer(minLength: 4)
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine).accessibilityHint("プロフィールを見る")
            Button { Haptics.play(.tick); asking = p } label: {
                Text(mode == .followers ? LTCopy.publicListRemove : LTCopy.publicListUnfollow)
                    .font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).fixedSize()
                    .opacity(busyIDs.contains(p.uid) ? 0 : 1)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(LTColor.surface3, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
                    .overlay { if busyIDs.contains(p.uid) { ProgressView().controlSize(.small) } }
            }
            .buttonStyle(PressScaleV147()).disabled(busyIDs.contains(p.uid))
            .accessibilityLabel(mode == .followers ? "\(p.displayName)を\(LTCopy.publicListRemove)" : LTCopy.publicUnfollowButton)
        }
        .padding(12).background(LTColor.surface3.opacity(0.6), in: RoundedRectangle(cornerRadius: 22))
        .task(id: p.avatarUrl ?? "") { await loadAvatar(p) }
    }

    private func loadAvatar(_ p: LattagFollowsS47.Person) async {
        guard avatars[p.uid] == nil, let s = p.avatarUrl, let u = URL(string: s) else { return }
        let key = "a-\(p.uid)-\(String(u.path.utf8.reduce(5381 as UInt64) { ($0 << 5) &+ $0 &+ UInt64($1) }, radix: 36))"
        if let img = await FeedImageCache.fetch(key: key, url: u) { avatars[p.uid] = img }
    }

    private func load(reset: Bool) async {
        if let injected { people = injected; loading = false; return }
        if reset { loading = people.isEmpty; failed = false }
        let page = mode == .followers ? await LattagFollowsS47.followers() : await LattagFollowsS47.following()
        loading = false
        guard let page else { failed = true; return }
        people = page.all; next = page.next
    }

    private func loadMore() async {
        guard injected == nil, let cursor = next, !loadingMore else { return }
        loadingMore = true; defer { loadingMore = false }
        let page = mode == .followers ? await LattagFollowsS47.followers(cursor: cursor) : await LattagFollowsS47.following(cursor: cursor)
        guard let page else { return }
        let have = Set(people.map(\.uid))
        people += page.all.filter { !have.contains($0.uid) }
        next = page.next
    }

    /// 外す / やめる(相手に 知らせない)。返事の あとで 行を 消す
    private func remove(_ p: LattagFollowsS47.Person, toast: LTToastAction) async {
        asking = nil
        busyIDs.insert(p.uid)
        let ok = injected != nil ? true : (mode == .followers ? await LattagFollowsS47.removeFollower(uid: p.uid) : await LattagFollowsS47.unfollow(uid: p.uid))
        busyIDs.remove(p.uid)
        if ok {
            Haptics.play(.soft)
            withAnimation(.easeIn(duration: 0.22)) { people.removeAll { $0.uid == p.uid } }
            if mode == .following { PeopleStoreV147.shared.setFollowing(p.uid, false); Task { await FriendFeedStore.shared.refresh("フォローをやめた") } }
        } else {
            Haptics.play(.warn); toast(FriendActionV165.failedText, kind: .error)
        }
    }
}

// MARK: - 相手の プロフィール(公開垢)

/// 公開垢の 相手の「フォロー」/「フォロー中」。フォロー = ライム(この かたまりで ライムは これ 1つ)・ フォロー中 = 2番目の 形(押すと やめる 確認)
struct FollowButtonS47: View {
    let person: PersonV147
    var follow: (String) async -> LattagFollowsS47.FollowResult
    var unfollow: (String) async -> Bool
    @State private var busy = false
    @State private var asking = false

    var body: some View {
        LTToastReader { toast in
            Button {
                guard !busy else { return }
                if person.isFollowing { Haptics.play(.tick); asking = true } else { Task { await doFollow(toast) } }
            } label: {
                Text(person.isFollowing ? LTCopy.publicFollowing : LTCopy.publicFollow)
                    .font(LTFont.ui(17, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
                    .opacity(busy ? 0 : 1)
                    .foregroundStyle(person.isFollowing ? LTColor.ink : LTColor.limeInk)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(person.isFollowing ? LTColor.surface3 : LTColor.lime, in: Capsule())
                    .overlay(Capsule().strokeBorder(person.isFollowing ? LTColor.hairline2 : .clear, lineWidth: 1))
                    .overlay { if busy { ProgressView().controlSize(.small).tint(person.isFollowing ? LTColor.ink : LTColor.limeInk) } }
            }
            .buttonStyle(PressScaleV147()).disabled(busy)
            .accessibilityIdentifier("profile.follow")
            .accessibilityLabel(person.isFollowing ? LTCopy.publicFollowing : LTCopy.publicFollow)
            .accessibilityHint(person.isFollowing ? LTCopy.publicUnfollowButton : "")
            .confirmationDialog(LTCopy.publicUnfollowTitle, isPresented: $asking, titleVisibility: .visible) {
                Button(LTCopy.publicUnfollowButton, role: .destructive) { Task { await doUnfollow(toast) } }
                Button("やめる", role: .cancel) {}
            } message: { Text(LTCopy.publicUnfollowNote) }
        }
    }

    private func doFollow(_ toast: LTToastAction) async {
        busy = true
        let r = await follow(person.id)
        busy = false
        switch r {
        case .following:
            Haptics.play(.success)
            PeopleStoreV147.shared.setFollowing(person.id, true)
        case .privateAccount:                                    // 鍵に もどって いた → 申請へ(フォローの ボタンは 消える)
            Haptics.play(.warn)
            PeopleStoreV147.shared.setVisibility(person.id, .private)
            toast(LTCopy.publicPrivateAccountToast, kind: .note)
        case .limited:
            Haptics.play(.warn); toast(LTCopy.publicRateLimited, kind: .error)
        case .notFound, .failed:
            Haptics.play(.warn); toast(FriendActionV165.failedText, kind: .error)
        }
    }

    private func doUnfollow(_ toast: LTToastAction) async {
        busy = true
        let ok = await unfollow(person.id)
        busy = false
        if ok { Haptics.play(.soft); PeopleStoreV147.shared.setFollowing(person.id, false) }
        else { Haptics.play(.warn); toast(FriendActionV165.failedText, kind: .error) }
    }
}

/// 公開の 写真(チェキ 3列)。9:00 まえは 鍵の マス ・ 無ければ 1行
struct PublicShotsSectionS47: View {
    let person: PersonV147
    @State private var viewing: LattagFollowsS47.Recent?

    private let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                Text("Recent").font(LTFont.display(22)).foregroundStyle(.white)
                Spacer()
                Text(LTCopy.publicRecentNote).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 12)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            if person.publicLocked {
                VStack(spacing: 10) {
                    LazyVGrid(columns: cols, spacing: 10) { ForEach(0..<3, id: \.self) { _ in lockedCell } }
                    Text(LTCopy.publicRecentLocked).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                }
                .padding(.horizontal, 20)
                .accessibilityElement(children: .ignore).accessibilityLabel(LTCopy.publicRecentLocked)
            } else if person.publicShots.isEmpty {
                Text(LTCopy.publicRecentEmpty).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
            } else {
                LazyVGrid(columns: cols, spacing: 12) {
                    ForEach(person.publicShots) { s in
                        Button { Haptics.play(.tick); viewing = s } label: { PublicChekiS47(shot: s) }
                            .buttonStyle(PressScaleV147(scale: 0.96))
                            .accessibilityLabel(PublicShotsRulesS47.spoken(s))
                    }
                }.padding(.horizontal, 20)
            }
        }
        .fullScreenCover(item: $viewing) { s in PublicShotViewerS47(owner: person, shot: s) { viewing = nil } }
    }

    private var lockedCell: some View {
        RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous).fill(LTColor.surface2)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay { Image(systemName: "lock").font(LTFont.fixed(18, weight: .semibold)).foregroundStyle(LTColor.ink2) }
    }
}

enum PublicShotsRulesS47 {
    static func taken(_ s: LattagFollowsS47.Recent) -> Date? { s.takenAt.flatMap { ISO8601DateFormatter.lattag.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) } }
    static func spoken(_ s: LattagFollowsS47.Recent) -> String {
        let kind = s.kind == "video" ? "動画" : "写真"
        guard let d = taken(s) else { return kind }
        return "\(HomeV134Rules.stamp(d))の\(kind)"
    }
    static func photoKey(_ s: LattagFollowsS47.Recent) -> String { FeedBuilder.photoKey(s.id) }
}

/// 公開の 1枚(白い チェキの 枠 ・ かたむけない)。絵は 友だちの 写真と 同じ キャッシュ(7日で 消える)
struct PublicChekiS47: View {
    let shot: LattagFollowsS47.Recent
    @State private var image: UIImage?
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                LTColor.surface3
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                if shot.kind == "video" {
                    Image(systemName: "play.fill").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(.black.opacity(0.45), in: Circle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(6)
                }
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
            Color.clear.frame(height: 12)
        }
        .padding(.horizontal, 5).padding(.top, 5)
        .background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous))
        .task(id: shot.id) {
            guard image == nil, let u = shot.url.flatMap(URL.init(string:)) else { return }
            image = await FeedImageCache.fetch(key: PublicShotsRulesS47.photoKey(shot), url: u)
        }
    }
}

/// 公開の 1枚を 大きく(写真 / 動画)。右上の … から 報告 ・ ブロック
struct PublicShotViewerS47: View {
    let owner: PersonV147
    let shot: LattagFollowsS47.Recent
    var onClose: () -> Void
    @State private var image: UIImage?
    @State private var reporting = false

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button { LTHaptics.play(.tap); onClose() } label: {
                    Image(systemName: "xmark").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                }.accessibilityLabel("閉じる")
                Spacer()
                Text(owner.name).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1)
                Spacer()
                Menu {
                    Button { reporting = true } label: { Label(LTCopy.s50MenuReportPhoto, systemImage: "exclamationmark.bubble") }   // 段階50:この 写真(shot)を 通報
                } label: {
                    Image(systemName: "ellipsis").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                }.accessibilityLabel("\(owner.name)の投稿のメニュー")
            }.padding(.horizontal, 16)
            ZStack {
                LTColor.surface2
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                if let v = ShotVideoSource.server(shotID: shot.id, kind: shot.kind, durationMs: shot.durationMs, videoUrl: shot.videoUrl) { ShotVideoView(source: v) }
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if let d = PublicShotsRulesS47.taken(shot) { DateStamp(text: HomeV134Rules.stamp(d)).padding(.trailing, shot.kind == "video" ? 56 : 16).padding(.bottom, 14) }
            }
            .padding(.horizontal, 10)
            .accessibilityElement(children: .ignore).accessibilityLabel(PublicShotsRulesS47.spoken(shot))
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .background(LTColor.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $reporting) { ReportSheet(subject: ReportSubjectS50(ownerID: owner.id, ownerName: owner.name, shots: [.init(id: shot.id, image: image, imageKey: PublicShotsRulesS47.photoKey(shot))])) }
        .task(id: shot.id) {
            guard let u = shot.url.flatMap(URL.init(string:)) else { return }
            image = await FeedImageCache.fetch(key: PublicShotsRulesS47.photoKey(shot), url: u)
        }
    }
}

// MARK: - お知らせ:新しい フォロワー(承認 なし ・ 押すと プロフィール ・ バッジに 数えない)

struct NewFollowerRowS47: View {
    let person: LattagFollowsS47.Person
    var onOpen: () -> Void
    @State private var avatar: UIImage?
    var body: some View {
        Button { LTHaptics.play(.tap); onOpen() } label: {
            HStack(spacing: 12) {
                AvatarViewV147(name: person.displayName, id: person.uid, image: avatar, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LTCopy.pushFollow(name: person.displayName)).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if let h = person.handle, !h.isEmpty { Text("@\(h)").font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1) }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(LTColor.ink3).accessibilityHidden(true)
            }
            .padding(12).frame(minHeight: 72)
            .background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 22))
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(PressScaleV147(scale: 0.98))
        .accessibilityHint("プロフィールを見る")
        .task(id: person.avatarUrl ?? "") {
            guard avatar == nil, let s = person.avatarUrl, let u = URL(string: s) else { return }
            avatar = await FeedImageCache.fetch(key: "a-\(person.uid)-\(String(u.path.utf8.reduce(5381 as UInt64) { ($0 << 5) &+ $0 &+ UInt64($1) }, radix: 36))", url: u)
        }
    }
}
