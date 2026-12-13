import SwiftUI

// S114:初回設定の あと、はじめての Home で 1回 だけ 流れる「Lattagについて」の 帯(ラ・タッ・グ の 振動)。
// S116C:案内板の 札(1字ずつ めくれる)は やめた。帯は 上の バー(ベル ・ ロゴ ・ アイコン)の 下に 出る ヒントの 形(ガラス ・ 題 + 1行 + 再生)。上の バーを かくさない。
// 帯を 押すと カード(YouTube の サムネ ・ 1行 ・［動画を見る］)。動画は YouTube(アプリ / Safari)で ひらく(アプリの 中で 再生しない)。
// ほかの お願い(@ID ・ 通知 ・ 招待の 貼りつけ ・ はじめての 説明 などの シート)が 出て いる 間 ・ この 起動で まだ 出す 物が ある 間は 出さない。
// 出て いる 間は お願いの 順番を 止める(LaunchPromptQueueV170 の busy)。あとからは 設定 > 困ったときは の 上の「Lattagについて」から。
// 前から 使って いる 人も つぎの 起動で 1回。動きは 角度 ・ 位置 ・ 透明度 だけ ・ くり返さない ・ 視差効果を減らす では 透明度 だけ。

enum AboutLattagS114 {
    /// プロモーション動画(URL は ここ 1か所 だけ)
    static let videoID = "Y0hCdCzL_IA"
    static let videoURL = URL(string: "https://youtu.be/\(videoID)")!
    static let thumbnailURL = URL(string: "https://img.youtube.com/vi/\(videoID)/maxresdefault.jpg")!

    /// 帯を 出した しるし(1回 だけ)
    static let shownKey = "aboutLattagAnnouncedS114"
    /// 帯を 出す 前に 待つ(起動の お願いが 先 ・ 初回設定の 直後の 待ちより 長く)
    static let startDelay = LaunchPromptRulesV170.startDelay + 1.5
    /// 1秒 ごとに 見て、ふさがって いない 状態が この 回数 続いたら 出す(シートの 切りかえの すきまで 出さない)
    static let quietChecks = 2
    /// 帯を 出して おく 秒(押さなければ 上へ しまう)
    static let visibleSeconds = 7.0
    /// 帯を 出す 位置(上の バーの 下。上の バーの 高さ 56 + すきま)
    static let topInset: CGFloat = 62
    /// お願いの 順番を 止める 理由の 名前
    static let busyReason = "aboutLattag"

    /// まだ 出して いない ・ 初回設定を 終えた
    static func shouldAnnounce(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: "isSetupCompleted") && !defaults.bool(forKey: shownKey)
    }

    /// 出した 時に 書く(見ずに しまっても もう 出さない)
    static func markShown(defaults: UserDefaults = .standard) { defaults.set(true, forKey: shownKey) }

    /// ふさがって いない 回数の 数えかた(空いて いれば +1 ・ ふさがれば 0 から)
    static func nextQuietCount(_ count: Int, quiet: Bool) -> Int { quiet ? count + 1 : 0 }

    /// 動画を ひらく(YouTube アプリが あれば アプリ、なければ Safari ・ アプリの 外)
    @MainActor static func openVideo(_ open: OpenURLAction) { open(videoURL) }

    #if DEBUG
    /// 見本どり:-debugAboutLattag YES = 出した しるしが あっても 出す ・ card = 出して 2.5秒後に カードを ひらく
    static var debugMode: String? { UserDefaults.standard.object(forKey: "debugAboutLattag").map { "\($0)" } }
    /// UI テスト ・ 見本どりで 起動引数から 状態を 入れた 時は 出さない(-debugAboutLattag で 出す)
    static var debugSuppressed: Bool {
        if debugMode != nil { return false }
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-isSetupCompleted") || args.contains("-debugRoute") || args.contains("-debugOnbStep")
    }
    #endif
}

/// MainNavigationView に 1回 つける(LaunchPromptHostV170 の となり)
struct AboutLattagHostS114: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var banner = false
    @State private var showsCard = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if banner {
                    AboutLattagBannerS114(onOpen: openCard, onClose: hideBanner)
                        .padding(.horizontal, 16).padding(.top, AboutLattagS114.topInset)
                        .transition(reduceMotion ? .opacity : .offset(y: -18).combined(with: .scale(scale: 0.96, anchor: .top)).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showsCard, onDismiss: { LaunchPromptQueueV170.shared.setBusy(AboutLattagS114.busyReason, false) }) {
                AboutLattagCardS114 { showsCard = false }.ltSheet()
            }
            .task { await waitAndAnnounce() }
    }

    /// 初回設定を 終えて、ほかの お願いが ない 時に 1回
    @MainActor private func waitAndAnnounce() async {
        #if DEBUG
        if AboutLattagS114.debugSuppressed { return }
        if AboutLattagS114.debugMode != nil { UserDefaults.standard.set(false, forKey: AboutLattagS114.shownKey) }
        #endif
        guard !UserDefaults.standard.bool(forKey: AboutLattagS114.shownKey) else { return }
        try? await Task.sleep(for: .seconds(AboutLattagS114.startDelay))
        var count = 0
        while !Task.isCancelled {
            if UserDefaults.standard.bool(forKey: AboutLattagS114.shownKey) { return }
            // 前に いる か ・ ほかの シートは 順番の 方で 見る(この 関数の 中の scenePhase は 古い 値の まま)
            let quiet = AboutLattagS114.shouldAnnounce() && LaunchPromptQueueV170.shared.quiet
            count = AboutLattagS114.nextQuietCount(count, quiet: quiet)
            if count >= AboutLattagS114.quietChecks { show(); return }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    @MainActor private func show() {
        AboutLattagS114.markShown()
        LaunchPromptQueueV170.shared.setBusy(AboutLattagS114.busyReason, true)
        withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .smooth(duration: 0.5, extraBounce: 0.1)) { banner = true }
        Haptics.play(.sig)                                                        // ラ・タッ・グ(Lattag の サイン)= 案内の チャイム
        AccessibilityNotification.Announcement(LTCopy.s114AboutTitle).post()
        DispatchQueue.main.asyncAfter(deadline: .now() + AboutLattagS114.visibleSeconds) { if banner { hideBanner() } }
        #if DEBUG
        if AboutLattagS114.debugMode == "card" { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { openCard() } }
        #endif
    }

    private func hideBanner() {
        withAnimation(.easeIn(duration: 0.25)) { banner = false }
        if !showsCard { LaunchPromptQueueV170.shared.setBusy(AboutLattagS114.busyReason, false) }
    }

    private func openCard() {
        withAnimation(.easeIn(duration: 0.2)) { banner = false }
        showsCard = true                                                          // 閉じた 時に 順番を 動かす(onDismiss)
    }
}

extension View {
    func aboutLattagHostS114() -> some View { modifier(AboutLattagHostS114()) }
}

// MARK: - 帯(ヒントの 形)

/// 上の バーの 下に 出る 1枚(アプリの 印 ・ 題 ・ 1行 ・ ライムの 再生)。押すと カード ・ 上へ はらうと しまう。
/// ガラスは この 1枚(押せる 物)だけ。出た 時に 1回 だけ 再生の しるしが はずむ(くり返さない)
struct AboutLattagBannerS114: View {
    var onOpen: () -> Void
    var onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                LTAppMark(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LTCopy.s114AboutTitle).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text(LTCopy.s114AboutLine).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 4)
                Image(systemName: "play.fill").font(LTFont.fixed(15, weight: .black)).foregroundStyle(LTColor.limeInk)
                    .symbolEffect(.bounce, options: .nonRepeating, value: landed && !reduceMotion)
                    .frame(width: 40, height: 40).background(LTColor.lime, in: Circle())
                    .frame(width: 44, height: 44)
            }
            .padding(.leading, 12).padding(.trailing, 10).frame(minHeight: 68)
            .ltGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous), interactive: true)
            // 通知の 帯と 同じ:うしろの 字が すけて 読みにくく ならない よう、ガラスの 下に 濃い 板(ふちの 光は ガラスの まま)
            .background(LTColor.surface1.opacity(0.88), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
        }
        .buttonStyle(LTPressStyle(.card))
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { v in if v.translation.height < -16 { onClose() } })   // 上へ はらうと しまう
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s114AboutTitle).accessibilityHint(LTCopy.s114AboutWatch).accessibilityAddTraits(.isButton)
        .accessibilityAction(.escape) { onClose() }
        .accessibilityIdentifier("aboutLattag.banner")
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { landed = true } }
    }
}

// MARK: - カード(サムネ ・ 1行 ・ 動画を見る)

struct AboutLattagCardS114: View {
    var onClose: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 題:アプリの 印 + ロゴと 同じ 字の Lattag
            HStack(alignment: .center, spacing: 10) {
                LTAppMark(size: 34)
                Text(verbatim: Brand.name).font(LTFont.fixed(30, weight: .black)).tracking(-0.065 * 30).foregroundStyle(LTColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                LTCloseButton(action: onClose)
            }
            .padding(.top, 18)
            Button { watch() } label: { thumbnail }
                .buttonStyle(LTPressStyle(.card, haptic: nil))
                .accessibilityLabel(LTCopy.s114AboutWatch)
                .padding(.top, 16)
            // S116C:合言葉(サインインと 同じ 字の 線 ・ 最後の「.」は ライム)
            OBFirstTakeS116(k: 0.62)
                .padding(.top, 18)
            Text(LTCopy.s114AboutLine).font(LTFont.ui(17, weight: .bold)).foregroundStyle(LTColor.ink2)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            PrimaryButton(title: LTCopy.s114AboutWatch, systemImage: "play.fill", haptic: nil) { watch() }
                .accessibilityIdentifier("aboutLattag.watch")
                .padding(.top, 20)
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
        .accessibilityIdentifier("aboutLattag.card")
    }

    private func watch() {
        Haptics.play(.click)
        AboutLattagS114.openVideo(openURL)
    }

    /// YouTube の サムネ(16:9)。読めない 時(電波なし)は Lattag の 絵(黒 ・ 印 ・ 字)。再生は ガラスの 丸
    private var thumbnail: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return Color.clear
            .aspectRatio(16 / 9, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                AsyncImage(url: AboutLattagS114.thumbnailURL, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
                    if case .success(let img) = phase { img.resizable().scaledToFill().transition(.opacity) }
                    else { AboutLattagFallbackS114() }
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(LTColor.hairline2, lineWidth: 1))
            .overlay {
                Image(systemName: "play.fill").font(LTFont.fixed(24, weight: .black)).foregroundStyle(LTColor.ink)
                    .frame(width: 64, height: 64)
                    .ltGlass(in: Circle())
            }
    }
}

/// サムネが 読めない 時の 絵(人の 顔 ・ 見本の 写真は 使わない ・ かたむけない)
struct AboutLattagFallbackS114: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LTColor.surface1
            HStack(spacing: 8) {
                LTAppMark(size: 28)
                Text(verbatim: Brand.name).font(LTFont.fixed(22, weight: .black)).tracking(-0.065 * 22).foregroundStyle(LTColor.ink)
            }
            .padding(16)
            .opacity(0.6)
        }
        .accessibilityHidden(true)
    }
}
