import SwiftUI

// v152 Phase 4:予告(v150)。現像中の 右上「予告する」から。まだ だれも 見ていない 1枚を、ミルク色の プリント +「OPENS 9:00」+ タグ + のこり時間 の
// 9:16 カードで ストーリーに 出す。2種類:Sealed(黒)/ Guess(ライム地 +「なに 撮ったと 思う?」)。
// ・写真そのものは 使わない(撮った 時の 6×8 の 気配だけ。強く ぼかして 形は 出ない)。写真は あなたにも まだ 見えない
// ・プリントを 押すと ゆれるだけ(.warning)。予告した 日は 9:00 の シェアカード(Film)に「ANSWER」の 札
// ・画像は ImageRenderer で 描き直す だけ(位置などの メタデータは 入らない)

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
                .overlay { if let latent { LatentTintV152(grid: latent).blur(radius: 14 * k).opacity(0.22).clipShape(RoundedRectangle(cornerRadius: 3 * k)) } }
                .padding(.init(top: 10 * k, leading: 10 * k, bottom: 44 * k, trailing: 10 * k))
            if kind == .sealed { DateStamp(text: stamp, size: 9 * k, onPaper: true).padding(10 * k) }      // 段階56:紙の 上は オレンジに しない
        }
        .frame(width: w, height: w * 1.33)
        .shadow(color: .black.opacity(0.35), radius: 14 * k, y: 8 * k)
    }

    private func sealed(_ k: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(LTCopy.s54TeaserShotDay(day: day)).font(LTFont.ui(12 * k, weight: .heavy)).tracking(0.5 * k).foregroundStyle(LTColor.ink2).padding(.top, 44 * k)
            print(k, big: false).padding(.top, 18 * k)
            VStack(spacing: 0) {
                Text(LTCopy.s54TeaserOpens).font(LTFont.ui(12 * k, weight: .heavy)).foregroundStyle(LTColor.ink2)
                Text("9:00").font(LTFont.display(84 * k)).foregroundStyle(.linearGradient(colors: [.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
            }.padding(.top, 20 * k)
            Text(tags.prefix(3).map { "#" + $0 }.joined(separator: " ")).font(LTFont.ui(15 * k, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 6 * k)
            Spacer()
            footer(k, dark: true).padding(.bottom, 34 * k)
        }.padding(.horizontal, 24 * k)
    }

    private func guess(_ k: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 56 * k)
            print(k, big: true)
            VStack(spacing: 4 * k) {
                Text("なに撮ったと思う？").font(LTFont.fixed(26 * k, weight: .black)).foregroundStyle(LTColor.limeInk)
                Text(TeaserRulesV152.guessHint).font(LTFont.ui(13 * k, weight: .heavy)).foregroundStyle(LTColor.limeInk.opacity(0.7))
            }.padding(.top, 26 * k)
            Text(LTCopy.s54TeaserGuessAnswer).font(LTFont.ui(12 * k, weight: .bold)).foregroundStyle(LTColor.limeInk.opacity(0.7)).padding(.top, 10 * k)
            Spacer()
            footer(k, dark: false).padding(.bottom, 34 * k)
        }.padding(.horizontal, 24 * k)
    }

    private func footer(_ k: CGFloat, dark: Bool) -> some View {
        HStack {
            HStack(spacing: 6 * k) {
                Image(systemName: "number").font(LTFont.fixed(10 * k, weight: .black)).foregroundStyle(dark ? LTColor.limeInk : LTColor.lime)
                    .frame(width: 18 * k, height: 18 * k).background(dark ? LTColor.lime : LTColor.limeInk, in: RoundedRectangle(cornerRadius: 5 * k))
                VStack(alignment: .leading, spacing: 1 * k) {
                    Text("lattag.app").font(LTFont.ui(11 * k, weight: .heavy)).foregroundStyle(dark ? .white : LTColor.limeInk)
                    if let id = TeaserRulesV152.handleLabel(handle) {      // F-C-07:@ID を 小さく
                        Text(id).font(LTFont.ui(12 * k, weight: .bold)).foregroundStyle(dark ? LTColor.ink2 : LTColor.limeInk.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.7)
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
    @State private var share: Share?
    @State private var posting = false
    @State private var linkFailed = false

    private var dayLabel: String {
        let f = DateFormatter(); f.dateFormat = "M.dd"; return f.string(from: shot.shotAt)
    }
    private func card() -> TeaserCardV152 {
        TeaserCardV152(kind: kind, stamp: shot.stamp, day: dayLabel, tags: shot.tags, latent: shot.latent, handle: handle, remaining: TeaserStoreV152.remaining(until: shot.opensAt))
    }

    var body: some View {
        ZStack {
            LTColor.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                LTNavBar(title: String(localized: "予告する"), leading: .close { onClose() }).padding(.top, 4)      // 段階56:上の バーは 1つの 部品

                card().frame(width: 232, height: 412).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 18, y: 10).padding(.top, 18)
                    .overlay {                       // プリントを 押すと ゆれるだけ
                        Color.clear.contentShape(Rectangle()).frame(width: 130, height: 180).onTapGesture {
                            NotYetV171.touch(condition: LTCopy.notYetDevelop); nudge += 1     // F-Z-15:叱らない
                        }
                    }
                    .notYetLift(trigger: nudge).id(kind)
                    .accessibilityLabel("まだ見られない1枚").accessibilityHint("押しても、ひらきません")

                Picker(LTCopy.s54TeaserKind, selection: Binding(get: { kind }, set: { v in LTHaptics.tick(); withAnimation(.easeOut(duration: 0.2)) { kind = v } })) {
                    Text(LTCopy.s54TeaserSealed).tag(TeaserKindV152.sealed); Text(LTCopy.s54TeaserGuess).tag(TeaserKindV152.guess)
                }.pickerStyle(.segmented).frame(width: 220).padding(.top, 18)

                Text(TeaserRulesV152.kindNote(kind)).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.top, 12)
                    .multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, LTSpacing.gutter)
                    .contentTransition(.opacity).animation(.easeOut(duration: 0.2), value: kind)
                Spacer(minLength: 12)
                // F-C-07:送る 前に 1画面で「リンクの スタンプに 貼る」を 見せる(リンクは 押した 時に コピー)
                Text(linkFailed ? FriendRules.linkFailedMessage : TeaserRulesV152.stickerNote)
                    .font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, LTSpacing.gutter).padding(.bottom, 12)
                PrimaryButton(title: String(localized: "ストーリーで予告"), systemImage: "square.and.arrow.up", haptic: nil) { post() }   // 振動は post() の 中で 1回
                    .disabled(posting).opacity(posting ? 0.6 : 1)
                    .padding(.horizontal, LTSpacing.gutter).padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { if startKind != .sealed { kind = startKind } }
        .sheet(item: $share) { b in
            ShareSheet(activityItems: [b.image, b.item]) { _ in share = nil }.presentationDetents([.medium, .large])
        }
    }

    private struct Share: Identifiable { let id = UUID(); let image: UIImage; let item: LattagShareItem }

    /// F-C-07:ストーリー用の 招待リンク(申請制・lock5)を コピー(リンクの スタンプ 用)→ 画像 + リンクを 共有シートへ。
    /// リンクは 行き先で 分ける(段階4 と 同じ LattagShareItem):メッセージ ・ LINE ・ AirDrop ・ コピー = すぐ 友だちの リンク、ほか = 申請の リンク。
    /// どちらかの リンクが 作れなければ 送らない(1行で 知らせる)
    @MainActor private func post() {
        guard !posting else { return }
        LTHaptics.tap()
        // 1080×1920。描き直した 画像なので 位置などは 入らない。段階26:字は 標準の 大きさ
        guard let img = LTExportImage.uiImage(scale: 3, { card().frame(width: 1080 / 3, height: 1920 / 3) }) else { return }
        posting = true
        Task { @MainActor in
            defer { posting = false }
            // F-D-03:story が direct と 同じ(古い サーバー)・作れない 時は 出さない
            guard let links = await LattagInvite.splitLinks(timeout: 4) else {
                LTHaptics.play(.warning); linkFailed = true
                AccessibilityNotification.Announcement(FriendRules.linkFailedMessage).post()
                return
            }
            linkFailed = false
            let direct = links.direct, link = links.story
            UIPasteboard.general.string = link.absoluteString
            TeaserStoreV152.mark(shotDay: shot.shotAt)  // 予告した 日 → 9:00 の シェアカードに「ANSWER」
            share = Share(image: img, item: .friendInvite(name: "", direct: direct, story: link))
        }
    }
}
