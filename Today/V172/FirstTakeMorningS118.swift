import SwiftUI

// S118M:9:00 の First Take。その日 はじめて Home を ひらいた 時、いちばん 先に きのうの First Take を 1枚ずつ 現像して 見せる
// (自分 → 友だち。友だちは のせた 1枚が First Take の 人 だけ)。1枚ごとに 白い 膜から 写真が 出る(不透明度 だけ)+ 触感。
// 写真の 下に「7:42のFirst Take」(その 人の 1日が はじまった 時刻)。数 ・ 連続の 数 ・ おくれの 字は 出さない。傾けない。
// 見た 1枚は その 日の 間 もう 出さない(あとから 友だちが のせた First Take は、次に Home に もどった 時に 1枚ずつ)。

struct FirstTakeFrameS118: Identifiable, Equatable {
    let id: String
    let name: String
    let isMine: Bool
    /// 札の 時刻(H:mm)
    let time: String
    var photo: YesterdayV64Input.Photo

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.name == b.name && a.time == b.time && a.isMine == b.isMine }

    /// 札「7:42のFirst Take」
    var label: String { LTCopy.s118FtLabel(time: time) }
}

enum FirstTakeMorningRulesS118 {
    /// 見せる 順:自分の First Take → 友だちの First Take(撮った 時刻の 早い 順 = 1日が はじまった 順)
    /// - mine:自分の きのうの 写真(ひらいて いる 物 だけ ・ いちばん 早い 1枚が First Take)
    /// - posts:友だちの のせた 投稿(firstTake の 1枚 だけ ・ 1人 1枚)
    static func frames(mine: [YesterdayV64Input.Photo], posts: [YesterdayV64Input.Post], youName: String = LTCopy.s118SyncYou) -> [FirstTakeFrameS118] {
        var out: [FirstTakeFrameS118] = []
        if let first = mine.filter({ $0.captured != nil }).min(by: { $0.captured! < $1.captured! }), first.opened, first.video == nil, let at = first.captured {
            out.append(.init(id: "me-\(first.id)", name: youName, isMine: true, time: LTCopy.clock(at), photo: first))
        }
        let friends = posts.filter { $0.published && !$0.followed }.compactMap { p -> (FirstTakeFrameS118, Date)? in
            guard let ph = p.photos.first(where: { $0.firstTake }), ph.video == nil else { return nil }
            return (.init(id: "p-\(ph.id)", name: p.name, isMine: false, time: ph.time, photo: ph), ph.captured ?? .distantFuture)
        }
        out += friends.sorted { $0.1 < $1.1 }.map(\.0)
        return out
    }

    /// まだ 見て いない 1枚(9:00 まえ ・ 夜は 出さない)
    static func unseen(_ frames: [FirstTakeFrameS118], seen: Set<String>, night: Bool) -> [FirstTakeFrameS118] {
        night ? [] : frames.filter { !seen.contains($0.id) }
    }

    /// 1枚の 現像の 長さ(視差効果を減らす では すぐ)
    static func developSeconds(reduceMotion: Bool) -> Double { reduceMotion ? 0.3 : 2.2 }
}

/// 見た First Take(その 日の 間 だけ。日が かわると 空)
enum FirstTakeSeenStoreS118 {
    static let key = "firstTake.seen.s118"
    static func seen(now: Date, defaults: UserDefaults = .standard) -> Set<String> {
        guard let d = defaults.dictionary(forKey: key), d["day"] as? String == LaterDay.key(for: now) else { return [] }
        return Set(d["ids"] as? [String] ?? [])
    }
    static func mark(_ id: String, now: Date, defaults: UserDefaults = .standard) {
        var ids = seen(now: now, defaults: defaults)
        guard ids.insert(id).inserted else { return }
        defaults.set(["day": LaterDay.key(for: now), "ids": Array(ids)], forKey: key)
    }
}

/// 9:00 の First Take(全画面)。上:何枚目かの 線 ・ とじる。まんなか:チェキ(白い 枠 ・ 3:4)。下:名前 ・ 札 ・「つぎ」
struct FirstTakeMorningS118View: View {
    let frames: [FirstTakeFrameS118]
    var now: Date = Date()
    var onClose: () -> Void
    /// DEBUG:見本どり(現像の とちゅうで 止める 0〜1)
    var debugFreeze: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var developed = 0.0
    @State private var done = false
    @State private var dragY: CGFloat = 0
    @State private var token = 0

    private var current: FirstTakeFrameS118? { frames.indices.contains(index) ? frames[index] : nil }
    private var isLast: Bool { index >= frames.count - 1 }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                topBar
                VStack(alignment: .leading, spacing: 4) {
                    Text(LTCopy.s118FtRevealTitle).ltText(.heading(28)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(HomeV134Rules.feedDay(now.addingTimeInterval(-86_400))).ltText(.caption).foregroundStyle(LTText.secondaryInk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, LTSpacing.gutter).padding(.top, 8)
                Spacer(minLength: 12)
                if let f = current {
                    chekiView(f, width: min(g.size.width - 72, (g.size.height - 330) * 0.75 + 20))
                        .id(f.id)
                        .transition(.opacity)
                    VStack(spacing: 4) {
                        Text(f.name).ltText(.name).foregroundStyle(LTColor.ink).lineLimit(1)
                        Text(f.label).ltText(.caption).foregroundStyle(LTText.secondaryInk).lineLimit(1)
                    }
                    .padding(.top, 16)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("firstTake.label")
                }
                Spacer(minLength: 12)
                Button { advance() } label: {
                    Text(isLast ? LTCopy.s118FtRevealDone : LTCopy.s118FtRevealNext)
                        .ltText(.button).foregroundStyle(LTColor.bg)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(LTColor.ink, in: Capsule())
                }
                .buttonStyle(.lt(.button))
                .opacity(done ? 1 : 0.35)
                .padding(.horizontal, LTSpacing.gutter)
                .padding(.bottom, max(12, g.safeAreaInsets.bottom > 0 ? 8 : 20))
                .accessibilityIdentifier("firstTake.next")
            }
        }
        .background(LTColor.bg.ignoresSafeArea())
        .offset(y: max(0, dragY))
        .gesture(DragGesture(minimumDistance: 16)
            .onChanged { if $0.translation.height > 0 && abs($0.translation.width) < $0.translation.height { dragY = $0.translation.height * 0.6 } }
            .onEnded { v in if v.translation.height > 140 { onClose() } else { withAnimation(LTMotion.motion(LTMotion.sheet, reduceMotion: reduceMotion)) { dragY = 0 } } })
        .accessibilityAction(.escape) { onClose() }
        .preferredColorScheme(.dark)
        .onAppear { develop() }
        .onChange(of: index) { _, _ in develop() }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(frames.indices, id: \.self) { i in
                    Capsule().fill(i <= index ? LTColor.ink : LTColor.ink.opacity(0.25)).frame(height: 3)
                }
            }
            .accessibilityHidden(true)
            LTCircleButton(systemImage: "xmark", label: LTCopy.actionClose, style: .solid) { onClose() }
        }
        .padding(.leading, LTSpacing.gutter).padding(.trailing, 12).padding(.top, 8)
    }

    /// チェキ(白い 枠 ・ 下が 広い ・ まっすぐ)。S118P:はじめは BeReal と 同じ ぼかし(1回 だけ 作る)→ 写真が 不透明度 だけで 出る
    private func chekiView(_ f: FirstTakeFrameS118, width: CGFloat) -> some View {
        let w = max(180, width)
        return VStack(spacing: 0) {
            FeedPhotoReaderV25(photo: f.photo) { img in
                ZStack {
                    if let img { LockedPhotoS118(plate: LockedBlurS118.plate(key: "ft-\(f.id)", img), style: .compact).opacity(1 - developed) }
                    else { Develop.veilColor }
                    if let img { Image(uiImage: img).resizable().scaledToFill().opacity(developed) }
                }
                .frame(width: w - 20, height: (w - 20) * 4 / 3)
                .clipped()
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            Color.clear.frame(height: 36)          // チェキの 下の 白(札は 写真の 下に 1つ だけ)
        }
        .padding(10)
        .frame(width: w)
        .background { RoundedRectangle(cornerRadius: 6).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.4), radius: 24, y: 12) }
        .contentShape(Rectangle())
        .onTapGesture { finishNow() }
        .accessibilityElement()
        .accessibilityLabel(LTCopy.s118FtRevealA11y(name: f.name, label: f.label))
        .accessibilityIdentifier("firstTake.print")
    }

    private func develop() {
        token &+= 1
        let mine = token
        done = false
        developed = 0
        if let id = current?.id { FirstTakeSeenStoreS118.mark(id, now: now) }
        if let freeze = debugFreeze { developed = freeze; done = freeze >= 1; return }
        let secs = FirstTakeMorningRulesS118.developSeconds(reduceMotion: reduceMotion)
        if !reduceMotion { Haptics.play(.chekiSoak) }
        withAnimation(reduceMotion ? LTMotion.reduced : .timingCurve(0.3, 0, 0.2, 1, duration: secs)) { developed = 1 }       // 1枚の 現像は 長い ので 専用の 曲線(不透明度 だけ)
        DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
            guard token == mine, !done else { return }
            done = true
            Haptics.play(.chekiDone)                    // 1枚ごとに 1回(ひらいた)
        }
    }

    /// 写真を おすと すぐ ひらく
    private func finishNow() {
        guard !done else { advance(); return }
        token &+= 1
        withAnimation(reduceMotion ? LTMotion.reduced : LTMotion.list) { developed = 1 }
        done = true
        Haptics.play(.chekiDone)
    }

    private func advance() {
        guard done else { finishNow(); return }
        if isLast { onClose(); return }
        Haptics.play(.tick)
        withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { index += 1 }
    }
}
