import SwiftUI

// v152 Phase 4:予告(v150)。現像中の まんなかの「予告する」から(段階95:右上から 移した)。まだ だれも 見ていない 1枚を、ミルク色の プリント +「OPENS 9:00」+ タグ + のこり時間 の
// 9:16 カードで Lattag の 自分の ストーリー(友だちの Home の 丸)に 出す(段階95:Instagram へは 出さない ・ ほかへは「リンクをコピー」だけ)。
// 2種類:Hide(黒)/ Guess(ライム地 +「なに 撮ったと 思う?」)。
// ・写真そのものは 使わない(撮った 時の 6×8 の 気配だけ。強く ぼかして 形は 出ない)。写真は あなたにも まだ 見えない
// ・プリントを 押すと ゆれるだけ(.warning)。予告した 日は 9:00 の シェアカード(Film)に「ANSWER」の 札
// ・段階95:画像は 作らない。友だちには サーバーの 32px の ぼかし(撮った 時に のせた 分)だけ ・ 9:00 で 消える ・ 通知は 出さない

enum TeaserStoreV152 {
    private static let key = "teaser.days.v152"
    private static func dayKey(_ d: Date, _ cal: Calendar = .current) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    /// shotDay = 予告した 写真を 撮った 日
    static func mark(shotDay: Date) {
        // 新しく 予告した 日を うしろに 足し、新しい 方から 60日 だけ のこす(Set の suffix は 順番が 決まらず、足した 日を 捨てる ことが あった)
        let k = dayKey(shotDay)
        var all = (UserDefaults.standard.stringArray(forKey: key) ?? []).filter { $0 != k }; all.append(k)
        UserDefaults.standard.set(Array(all.suffix(60)), forKey: key)
    }
    static func wasTeased(shotDay: Date) -> Bool { (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(dayKey(shotDay)) }

    /// のこり時間 例「20時間29分」(9:00 まで ・ 段階54:アプリ全体で 同じ 形 LTCopy.remaining)
    static func remaining(until opensAt: Date, now: Date = Date()) -> String {
        LTCopy.remaining(opensAt.timeIntervalSince(now))
    }
}

enum TeaserKindV152: Int { case sealed, guess }

/// F-C-07:予告カードの 字。ストーリーの 画像は 押せない ので「タップ」と 書かない。見た人が たどり着ける ように @ID と ストーリー用の 招待リンク(申請 → 承認)
enum TeaserRulesV152 {
    static let guessHint = String(localized: "リンクから予想")
    static var stickerNote: String { LTCopy.s56TeaserStickerNote }          // 段階56:言いきりの 形(「貼ってね」を やめた)
    /// 段階56:切りかえの 下の 1行(かくす / あてっこ が 何かを 書く)
    static func kindNote(_ k: TeaserKindV152) -> String { k == .sealed ? LTCopy.s56TeaserSealedNote : LTCopy.s56TeaserGuessNote }
    /// カードの 小さな @ID(ID が なければ 出さない)
    static func handleLabel(_ handle: String) -> String? {
        let h = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !h.isEmpty else { return nil }
        return h.hasPrefix("@") ? h : "@" + h
    }
}

/// 9:16 の カード(360×640 を 基準に 拡縮)。写真は 使わない:気配(6×8)を 強く ぼかした 色だけ
struct TeaserCardV152: View {
    let kind: TeaserKindV152
    let stamp: String
    let day: String             // 例 "11.26"
    let tags: [String]
    let latent: LatentGrid?
    let handle: String
    let remaining: String
    /// 段階95:友だちの 予告は 気配(latent)の かわりに サーバーの 32px の ぼかし(1回 だけ さらに ぼかした 絵)
    var plate: UIImage? = nil
    /// 段階95:Lattag の 中(ストーリー ・ シートの 見本)では「lattag.app ・ @ID ・ リンクから予想」を 出さない(のこり時間 だけ)
    var showsBrand = true

    var body: some View {
        GeometryReader { g in
            let k = g.size.width / 360
            ZStack {
                Rectangle().fill(kind == .sealed ? Color(hex6: 0x08080A) : LTColor.lime).ignoresSafeArea()
                if kind == .sealed { sealed(k) } else { guess(k) }
            }
        }
        .aspectRatio(9 / 16, contentMode: .fit)
    }

    private func print(_ k: CGFloat, big: Bool) -> some View {
        let w = (big ? 236 : 214) * k
        return ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 7 * k).fill(LTColor.chekiFrame)
            RoundedRectangle(cornerRadius: 3 * k).fill(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom))
                .overlay {
                    if let plate { Image(uiImage: plate).resizable().scaledToFill().opacity(0.22).clipShape(RoundedRectangle(cornerRadius: 3 * k)) }
                    else if let latent { LatentTintV152(grid: latent).blur(radius: 14 * k).opacity(0.22).clipShape(RoundedRectangle(cornerRadius: 3 * k)) }
                }
                .padding(.init(top: 10 * k, leading: 10 * k, bottom: 44 * k, trailing: 10 * k))
            if kind == .sealed { DateStamp(text: stamp, size: 9 * k, onPaper: true).padding(10 * k) }      // 段階56:紙の 上は オレンジに しない
        }
        .frame(width: w, height: w * 1.33)
        .shadow(color: .black.opacity(0.35), radius: 14 * k, y: 8 * k)
    }

    private func sealed(_ k: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(LTCopy.s54TeaserShotDay(day: day)).font(LTFont.ui(LTText.caption.size * k, weight: LTText.caption.weight)).foregroundStyle(LTColor.ink2).padding(.top, 44 * k)
            print(k, big: false).padding(.top, 18 * k)
            VStack(spacing: 0) {
                Text(LTCopy.s54TeaserOpens).font(LTFont.ui(LTText.caption.size * k, weight: LTText.caption.weight)).foregroundStyle(LTColor.ink2)
                Text("9:00").font(LTFont.fixed(80 * k, weight: .bold)).foregroundStyle(LTColor.ink)      // S116E:ロック画面の 時計と 同じ SF の 数字 ・ 白 1色
            }.padding(.top, 20 * k)
            Text(tags.prefix(3).map { "#" + $0 }.joined(separator: " ")).font(LTFont.ui(LTText.name.size * k, weight: LTText.name.weight)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 6 * k)
            Spacer()
            footer(k, dark: true).padding(.bottom, 34 * k)
        }.padding(.horizontal, 24 * k)
    }

    private func guess(_ k: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 56 * k)
            print(k, big: true)
            VStack(spacing: 4 * k) {
                Text("なに撮ったと思う？").font(LTFont.fixed(26 * k, weight: .bold)).foregroundStyle(LTColor.limeInk)
                if showsBrand { Text(TeaserRulesV152.guessHint).font(LTFont.ui(LTText.caption.size * k, weight: LTText.caption.weight)).foregroundStyle(LTColor.limeInk.opacity(0.7)) }
            }.padding(.top, 26 * k)
            Text(LTCopy.s54TeaserGuessAnswer).font(LTFont.ui(LTText.caption.size * k, weight: LTText.caption.weight)).foregroundStyle(LTColor.limeInk.opacity(0.7)).padding(.top, 10 * k)
            Spacer()
            footer(k, dark: false).padding(.bottom, 34 * k)
        }.padding(.horizontal, 24 * k)
    }

    @ViewBuilder private func footer(_ k: CGFloat, dark: Bool) -> some View {
        if showsBrand { brandFooter(k, dark: dark) }
        else {
            Text(remaining).font(LTFont.ui(15 * k, weight: .heavy)).monospacedDigit().foregroundStyle(dark ? .white : LTColor.limeInk)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func brandFooter(_ k: CGFloat, dark: Bool) -> some View {
        HStack {
            HStack(spacing: 6 * k) {
                Image(systemName: "number").font(LTFont.fixed(10 * k, weight: .black)).foregroundStyle(dark ? LTColor.limeInk : LTColor.lime)
                    .frame(width: 18 * k, height: 18 * k).background(dark ? LTColor.lime : LTColor.limeInk, in: RoundedRectangle(cornerRadius: 5 * k))
                VStack(alignment: .leading, spacing: 1 * k) {
                    Text("lattag.app").font(LTFont.ui(11 * k, weight: .heavy)).foregroundStyle(dark ? .white : LTColor.limeInk)
                    if let id = TeaserRulesV152.handleLabel(handle) {      // F-C-07:@ID を 小さく
                        Text(id).font(LTFont.ui(LTText.caption.size * k, weight: LTText.caption.weight)).foregroundStyle(dark ? LTColor.ink2 : LTColor.limeInk.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
            Spacer()
            if kind == .sealed { Text(remaining).font(LTFont.ui(15 * k, weight: .heavy)).monospacedDigit().foregroundStyle(.white) }
        }
    }
}

/// 気配(6×8 の 色)を 面に 敷く(blur で 色の ぼんやりした 広がりだけに なる)
struct LatentTintV152: View {
    let grid: LatentGrid
    var body: some View {
        Canvas { ctx, size in
            let cw = size.width / CGFloat(LatentGrid.cols), ch = size.height / CGFloat(LatentGrid.rows)
            for r in 0..<LatentGrid.rows { for c in 0..<LatentGrid.cols {
                let i = (r * LatentGrid.cols + c) * 3
                guard grid.rgb.indices.contains(i + 2) else { continue }
                ctx.fill(Path(CGRect(x: CGFloat(c) * cw, y: CGFloat(r) * ch, width: cw + 1, height: ch + 1)),
                         with: .color(Color(red: Double(grid.rgb[i]), green: Double(grid.rgb[i + 1]), blue: Double(grid.rgb[i + 2]))))
            } }
        }
    }
}

struct TeaserScreenV152: View {
    let shot: DevelopingShot
    var handle: String = ""
    var startKind: TeaserKindV152 = .sealed     // DEBUG の 見本どり 用(本番は sealed)
    var onClose: () -> Void

    @State private var kind: TeaserKindV152 = .sealed
    @State private var nudge = 0                       // F-Z-15:プリントを 押すと 4pt 浮いて 戻る
    @State private var posting = false
    /// 段階95:失敗 ・ コピーの 1行(nil = ふだんの 説明)
    @State private var message: String?
    private var store: TeaserPostStoreV175 { .shared }

    private var dayLabel: String { TeaserRulesV175.dayLabel(shot.shotAt) }
    /// 段階95:この 1枚を この 形で もう のせて いる
    private var postedHere: Bool { store.isPosted(clientShotID: TeaserRulesV175.clientID(shot), kind: kind) }

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                LTNavBar(title: String(localized: "予告する"), leading: .close { onClose() }).padding(.top, 4)      // 段階56:上の バーは 1つの 部品

                // 段階95:友だちの Lattag の ストーリーに 出る 形と 同じ 見本(lattag.app ・ @ID は 出さない)
                LTEveryMinute { minute in
                    TeaserCardV152(kind: kind, stamp: shot.stamp, day: dayLabel, tags: shot.tags, latent: shot.latent, handle: handle,
                                   remaining: TeaserStoreV152.remaining(until: shot.opensAt, now: minute), showsBrand: false)
                }
                .frame(width: 232, height: 412).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 18, y: 10).padding(.top, 18)
                    .overlay {                       // プリントを 押すと ゆれるだけ
                        Color.clear.contentShape(Rectangle()).frame(width: 130, height: 180).onTapGesture {
                            NotYetV171.touch(condition: LTCopy.notYetDevelop); nudge += 1     // F-Z-15:叱らない
                        }
                    }
                    .notYetLift(trigger: nudge).id(kind)
                    .accessibilityLabel("まだ見られない1枚").accessibilityHint("押しても、開きません")

                Picker(LTCopy.s54TeaserKind, selection: Binding(get: { kind }, set: { v in LTHaptics.tick(); withAnimation(.easeOut(duration: 0.2)) { kind = v } })) {
                    Text(LTCopy.s54TeaserSealed).tag(TeaserKindV152.sealed); Text(LTCopy.s54TeaserGuess).tag(TeaserKindV152.guess)
                }.pickerStyle(.segmented).frame(width: 220).padding(.top, 18)

                Text(TeaserRulesV152.kindNote(kind)).ltText(.caption).foregroundStyle(LTColor.ink2).padding(.top, 12)
                    .multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, LTSpacing.gutter)
                    .contentTransition(.opacity).animation(.easeOut(duration: 0.2), value: kind)
                Spacer(minLength: 12)
                // 段階95:Instagram の 説明は やめた。どこに 出るか(友だちの Home の 丸 ・ 9:00 に 消える)だけ
                Text(message ?? LTCopy.s95TeaserNote)
                    .ltText(.caption).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, LTSpacing.gutter).padding(.bottom, 12)
                    .contentTransition(.opacity)
                actions.padding(.horizontal, LTSpacing.gutter)
                // 段階95:ほかの アプリへは リンクだけ(小さな 字の ボタン ・ 画像は 作らない)
                Button { copyLink() } label: {
                    Text(LTCopy.s95TeaserCopyLink).ltText(.button).foregroundStyle(LTColor.ink2)
                        .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.button, haptic: nil)).padding(.bottom, 8)
                .accessibilityIdentifier("teaser.copyLink")
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { if startKind != .sealed { kind = startKind } else if let k = store.kind(clientShotID: TeaserRulesV175.clientID(shot)) { kind = k } }
    }

    /// のせる前 = ライムの「ストーリーにのせる」1つ。のせた あと = 「のせました」(ライムに しない)+「取り消す」
    @ViewBuilder private var actions: some View {
        if postedHere {
            HStack(spacing: 10) {
                Label(LTCopy.s95TeaserPosted, systemImage: "checkmark").ltText(.button).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1.2))
                    .accessibilityIdentifier("teaser.posted")
                Button { remove() } label: {
                    Text(LTCopy.s95TeaserUndo).ltText(.button).foregroundStyle(.white)
                        .padding(.horizontal, 20).frame(height: 56).background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.lt(.button, haptic: nil)).disabled(posting)
                .accessibilityIdentifier("teaser.undo")
            }
            .transition(.opacity)
        } else {
            PrimaryButton(title: LTCopy.s95TeaserPost, systemImage: "plus", haptic: nil) { post() }   // 振動は post() の 中で 1回
                .disabled(posting).opacity(posting ? 0.6 : 1)
                .accessibilityIdentifier("teaser.post")
                .transition(.opacity)
        }
    }

    /// 段階95:Lattag の 自分の ストーリーに のせる(友だちの Home の 丸。通知は 出さない)
    @MainActor private func post() {
        guard !posting else { return }
        LTHaptics.tap()
        posting = true
        Task { @MainActor in
            defer { posting = false }
            let r = await store.post(shot: shot, kind: kind)
            switch r {
            case .ok:
                TeaserStoreV152.mark(shotDay: shot.shotAt)  // 予告した 日 → 9:00 の シェアカードに「ANSWER」
                LTHaptics.play(.success)
                withAnimation(.easeOut(duration: 0.2)) { message = nil }
            case .notReady, .failed:
                LTHaptics.play(.warning)
                let text = r == .notReady ? LTCopy.s95TeaserNotReady : LTCopy.s95TeaserFailed
                withAnimation(.easeOut(duration: 0.2)) { message = text }
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }

    @MainActor private func remove() {
        guard !posting else { return }
        LTHaptics.tap()
        posting = true
        Task { @MainActor in
            defer { posting = false }
            if await store.remove() { withAnimation(.easeOut(duration: 0.2)) { message = nil } }
            else { LTHaptics.play(.warning); withAnimation(.easeOut(duration: 0.2)) { message = LTCopy.s95TeaserFailed } }
        }
    }

    /// 段階95:ストーリー用の 招待リンク(申請 → 承認)を コピー するだけ。画像は 作らない
    @MainActor private func copyLink() {
        LTHaptics.tap()
        Task { @MainActor in
            guard let links = await LattagInvite.splitLinks(timeout: 4) else {
                LTHaptics.play(.warning); withAnimation { message = FriendRules.linkFailedMessage }
                AccessibilityNotification.Announcement(FriendRules.linkFailedMessage).post()
                return
            }
            UIPasteboard.general.string = links.story.absoluteString
            withAnimation { message = LTCopy.s95TeaserCopied }
            AccessibilityNotification.Announcement(LTCopy.s95TeaserCopied).post()
        }
    }
}

// MARK: - 段階95:予告を Lattag の ストーリーに(友だちの Home の 丸)

/// 丸 ・ ストーリーの 1枚に なる 予告(自分 = ownerID が 空)
struct TeaserV175: Identifiable {
    let id: String
    var ownerID: String
    var name: String
    var avatar: UIImage?
    var kind: TeaserKindV152
    var takenAt: Date
    var opensAt: Date
    var tags: [String] = []
    var place: String? = nil
    /// 自分の 分:端末の 気配(6×8)
    var latent: LatentGrid? = nil
    /// 友だちの 分:サーバーの 32px の ぼかし(表示の 時に 1回 だけ さらに ぼかす)
    var plate: UIImage? = nil
    var isMine: Bool { ownerID.isEmpty }
}

enum TeaserRulesV175 {
    static func dayLabel(_ d: Date) -> String { let f = DateFormatter(); f.dateFormat = "M.dd"; return f.string(from: d) }
    /// 端末の 写真 → サーバーに 送った 時の ID(撮った 時刻から)
    static func clientID(_ shot: DevelopingShot) -> String { QueuedShot.clientID(for: shot.shotAt) }
    static func kind(_ raw: String?) -> TeaserKindV152 { raw == "guess" ? .guess : .sealed }
    static func raw(_ k: TeaserKindV152) -> String { k == .guess ? "guess" : "sealed" }
    /// 9:00(ひらく 時刻)を すぎた 予告は 出さない
    static func active(_ opensAt: Date, now: Date) -> Bool { opensAt > now }

    /// ストーリーの 丸の 並び:自分の 予告 → のせた 人 → 予告 だけの 人 → まだの 人。
    /// 予告が ある 友だちは その 人の 最後の 1枚に 予告を 足す(丸は 1人 1つ)。切れた 予告は 出さない
    static func storyPeople(posts: [YesterdayV64Input.Post], teasers: [TeaserV175], mine: TeaserV175?, now: Date) -> [YesterdayV64Input.Post] {
        var rest = Dictionary(teasers.filter { active($0.opensAt, now: now) && !$0.isMine }.map { ($0.ownerID, $0) }, uniquingKeysWith: { a, _ in a })
        var out = posts
        for i in out.indices { if let t = rest.removeValue(forKey: out[i].friendID) { out[i].teaser = t } }
        let extra = teasers.compactMap { t -> YesterdayV64Input.Post? in
            guard rest.removeValue(forKey: t.ownerID) != nil else { return nil }
            var p = YesterdayV64Input.Post(id: "teaser-\(t.ownerID)", name: t.name, avatar: t.avatar, photos: [], published: false, friendID: t.ownerID)
            p.teaser = t; p.teaserOnly = true
            return p
        }
        let split = out.firstIndex { !($0.published && !$0.photos.isEmpty) } ?? out.count
        out.insert(contentsOf: extra, at: split)
        if let mine, active(mine.opensAt, now: now) {
            var p = YesterdayV64Input.Post(id: "teaser-me", name: mine.name, avatar: mine.avatar, photos: [], published: false, friendID: "")
            p.teaser = mine; p.teaserOnly = true
            out.insert(p, at: 0)
        }
        return out
    }
}

/// 自分が のせた 予告(端末に 1つ)。サーバーが 正(フィードの myTeaser が 無ければ 消す)
struct MyTeaserV175: Codable, Equatable {
    var clientShotID: String
    var latentKey: String
    var kind: Int
    var shotAt: Date
    var opensAt: Date
    var tags: [String]
    var place: String?
    var postedAt: Date
}

@MainActor @Observable final class TeaserPostStoreV175 {
    static let shared = TeaserPostStoreV175()
    enum PostResult: Equatable { case ok, notReady, failed }

    private static let key = "teaser.mine.v175"
    private(set) var mine: MyTeaserV175?

    private init() {
        if let d = UserDefaults.standard.data(forKey: Self.key) { mine = try? JSONDecoder().decode(MyTeaserV175.self, from: d) }
    }
    private func save() {
        if let mine, let d = try? JSONEncoder().encode(mine) { UserDefaults.standard.set(d, forKey: Self.key) }
        else { UserDefaults.standard.removeObject(forKey: Self.key) }
    }

    /// 9:00 まえの 自分の 予告(すぎて いたら nil)
    func active(now: Date) -> MyTeaserV175? { mine.flatMap { TeaserRulesV175.active($0.opensAt, now: now) ? $0 : nil } }
    func isPosted(clientShotID: String, kind: TeaserKindV152) -> Bool {
        guard let m = active(now: Date()) else { return false }
        return m.clientShotID == clientShotID && m.kind == kind.rawValue
    }
    func kind(clientShotID: String) -> TeaserKindV152? { mine.flatMap { $0.clientShotID == clientShotID ? TeaserKindV152(rawValue: $0.kind) : nil } }

    func post(shot: DevelopingShot, kind: TeaserKindV152) async -> PostResult {
        let client = TeaserRulesV175.clientID(shot)
        var json: [String: Any] = ["kind": TeaserRulesV175.raw(kind)]
        if let sid = LattagShotMap.serverID(forClient: client) { json["shot_id"] = sid } else { json["client_shot_id"] = client }
        do { _ = try await LattagAPI.call("POST", "/v1/teasers", json: json) }
        catch let f as LattagAPI.Failure { return f.status == 404 ? .notReady : .failed }
        catch { return .failed }
        set(MyTeaserV175(clientShotID: client, latentKey: shot.id, kind: kind.rawValue, shotAt: shot.shotAt, opensAt: shot.opensAt, tags: shot.tags, place: shot.place, postedAt: Date()))
        return .ok
    }

    func remove() async -> Bool {
        do { _ = try await LattagAPI.call("DELETE", "/v1/teasers") } catch { return false }
        set(nil)
        return true
    }

    func set(_ m: MyTeaserV175?) { mine = m; save() }

    /// フィードを 読んだ あと:サーバーに 無い(切れた ・ 取り消した ・ 写真を 消した)なら 消す。読みはじめより あとに のせた 分は のこす
    func reconcile(serverHas: Bool, serverKind: String?, fetchStartedAt: Date) {
        guard var m = mine else { return }
        if !serverHas { if m.postedAt < fetchStartedAt { set(nil) }; return }
        let k = TeaserRulesV175.kind(serverKind).rawValue
        if k != m.kind, m.postedAt < fetchStartedAt { m.kind = k; set(m) }
    }

    /// Home の 丸 ・ ストーリーに 出す 自分の 予告
    func story(now: Date, name: String, avatar: UIImage?) -> TeaserV175? {
        guard let m = active(now: now) else { return nil }
        return TeaserV175(id: "me-\(m.clientShotID)", ownerID: "", name: name, avatar: avatar, kind: TeaserKindV152(rawValue: m.kind) ?? .sealed,
                          takenAt: m.shotAt, opensAt: m.opensAt, tags: m.tags, place: m.place,
                          latent: FirstTakeRulesS118.isFirstTake(m.shotAt, among: OwnShotLedger.shared.captureDates) ? nil : LatentStore.load(id: m.latentKey))      // S118M:First Take は 気配も 出さない
    }
}

/// ストーリーの 1枚(予告)。本物の 写真は 使わない。のこり時間は 分ごと。
/// 段階96:ストーリーの 枠いっぱい(ほかの ストーリーと 同じ 大きさ ・ 下に 黒い 帯を のこさない)。
/// 上の バーの 下から:撮った 日 → プリント → ひらくのは 9:00 → 「あと11時間38分」(まんなか)→ タグ。たての 余りは 上下に 同じだけ
struct TeaserStoryCardV175: View {
    let teaser: TeaserV175
    /// 上の バー(進みの 線 ・ 名前)の 下の あき
    static let topInset: CGFloat = 92

    var body: some View {
        LTEveryMinute { minute in
            GeometryReader { g in
                let k = TeaserStoryLayoutS96.scale(width: g.size.width, height: g.size.height - Self.topInset)
                let sealed = teaser.kind == .sealed
                ZStack {
                    Rectangle().fill(sealed ? LTColor.bg : LTColor.lime)
                    VStack(spacing: 0) {
                        Spacer(minLength: Self.topInset)
                        Text(LTCopy.s54TeaserShotDay(day: TeaserRulesV175.dayLabel(teaser.takenAt))).ltText(.caption)
                            .foregroundStyle(sealed ? LTColor.ink2 : LTColor.limeInk.opacity(0.7))
                        print(width: 220 * k).padding(.top, 18 * k)
                        if sealed {
                            Text(LTCopy.s54TeaserOpens).ltText(.caption).foregroundStyle(LTColor.ink2).padding(.top, 24 * k)
                            Text("9:00").font(LTFont.fixed(80 * k, weight: .bold)).foregroundStyle(LTColor.ink)      // S116E:SF の 数字 ・ 白 1色
                        } else {
                            Text("なに撮ったと思う？").font(LTFont.fixed(26 * k, weight: .bold)).foregroundStyle(LTColor.limeInk).padding(.top, 26 * k)
                            Text(LTCopy.s54TeaserGuessAnswer).ltText(.caption).foregroundStyle(LTColor.limeInk.opacity(0.7)).padding(.top, 8)
                        }
                        Text(LTCopy.s96TeaserLeft(time: TeaserStoreV152.remaining(until: teaser.opensAt, now: minute)))
                            .font(LTFont.ui(15, weight: .heavy)).monospacedDigit().foregroundStyle(sealed ? LTColor.ink : LTColor.limeInk)
                            .padding(.horizontal, 16).frame(height: 34)
                            .background(sealed ? LTColor.surface3 : LTColor.limeInk.opacity(0.08), in: Capsule())
                            .padding(.top, 14 * k)
                            .accessibilityIdentifier("story.teaserLeft")
                        if !teaser.tags.isEmpty {
                            Text(teaser.tags.prefix(3).map { "#" + $0 }.joined(separator: " ")).ltText(.name)
                                .foregroundStyle(sealed ? .white : LTColor.limeInk).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 14 * k)
                        }
                        Spacer(minLength: 24)
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s95StoryTeaserA11y(name: teaser.isMine ? LTCopy.s95StoryMe : teaser.name))
    }

    /// プリント(白い 紙 ・ 乳白の 面に 気配 / ぼかし ・ 下に 日付)。本物の 写真は 使わない
    private func print(width w: CGFloat) -> some View {
        let plate = teaser.plate.map { PostV134.lockedImage(id: "teaser-\(teaser.id)", $0) }
        return ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 7).fill(LTColor.chekiFrame)
            RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .top, endPoint: .bottom))
                .overlay {
                    // S118P:窓は BeReal と 同じ ぼかし + 目の 印(LockedPhotoS118)。ぼかしが 無い 時は 気配の 色
                    if let plate { LockedPhotoS118(plate: plate, style: .compact).clipShape(RoundedRectangle(cornerRadius: 3)) }
                    else if let latent = teaser.latent { LatentTintV152(grid: latent).blur(radius: 14).opacity(0.22).clipShape(RoundedRectangle(cornerRadius: 3)) }
                }
                .padding(.init(top: w * 0.047, leading: w * 0.047, bottom: w * 0.2, trailing: w * 0.047))
            if teaser.kind == .sealed { DateStamp(text: HomeV134Rules.stamp(teaser.takenAt), size: 10, onPaper: true).padding(w * 0.047) }
        }
        .frame(width: w, height: w * 1.33)
        .shadow(color: LTColor.bg.opacity(0.35), radius: 14, y: 8)
    }
}

/// 段階96:予告の ストーリーの 大きさ。基準は 幅 360 ・ 高さ 560(上の バーを のぞく)。せまい 方に あわせて 0.7〜1.2
enum TeaserStoryLayoutS96 {
    static func scale(width: CGFloat, height: CGFloat) -> CGFloat {
        max(0.7, min(1.2, width / 360, height / 560))
    }
}
