import SwiftUI

// S114:初回設定の あと、はじめての Home で 1回 だけ 流れる「Lattagについて」の 帯(空港の 案内板:字が 1枚ずつ めくれて 出る ・ ラ・タッ・グ の 振動)。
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
    /// 字が めくれる 間(1字ずつ)
    static let flapStagger = 0.045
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
                        .padding(.horizontal, 12).padding(.top, 4)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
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
        withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .timingCurve(0.2, 1.15, 0.4, 1, duration: 0.55)) { banner = true }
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

// MARK: - 帯(空港の 案内板)

struct AboutLattagBannerS114: View {
    var onOpen: () -> Void
    var onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                LTAppMark(size: 42)
                VStack(alignment: .leading, spacing: 5) {
                    Text(LTCopy.s114AboutKicker).font(LTFont.fixed(11, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1)
                    ViewThatFits(in: .horizontal) {
                        flaps
                        Text(LTCopy.s114AboutTitle).font(LTFont.fixed(16, weight: .black)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "play.fill").font(LTFont.fixed(15, weight: .black)).foregroundStyle(LTColor.limeInk)
                    .frame(width: 44, height: 44).background(LTColor.lime, in: Circle())
            }
            .padding(.horizontal, 12).frame(minHeight: 70)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
            .shadow(color: .black.opacity(0.55), radius: 18, y: 10)
        }
        .buttonStyle(LTPressStyle(.card))
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { v in if v.translation.height < -16 { onClose() } })   // 上へ はらうと しまう
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s114AboutTitle).accessibilityHint(LTCopy.s114AboutWatch).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("aboutLattag.banner")
        .onAppear { landed = true }
    }

    /// 1字ずつ めくれて 出る 札(上半分が 奥から 手前へ 倒れる ・ 1回 だけ)
    private var flaps: some View {
        let chars = Array(LTCopy.s114AboutTitle)
        return HStack(spacing: 2) {
            ForEach(Array(chars.enumerated()), id: \.offset) { i, c in
                ZStack {
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(LTColor.surface3)
                    Text(String(c)).font(LTFont.fixed(14, weight: .black)).foregroundStyle(.white)
                    Rectangle().fill(.black.opacity(0.55)).frame(height: 1)            // 札の まんなかの 切れ目
                }
                .frame(width: c == " " ? 6 : 17, height: 24)
                .opacity(c == " " ? 0 : 1)
                .rotation3DEffect(.degrees(landed || reduceMotion ? 0 : -90), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.6)
                .opacity(landed || reduceMotion ? 1 : 0)
                .animation(reduceMotion ? nil : .timingCurve(0.3, 1.4, 0.5, 1, duration: 0.32).delay(0.25 + Double(i) * AboutLattagS114.flapStagger), value: landed)
            }
        }
        .fixedSize()
    }
}

// MARK: - カード(サムネ ・ 1行 ・ 動画を見る)

struct AboutLattagCardS114: View {
    var onClose: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text(verbatim: Brand.name).font(Typo.title(40)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                Spacer()
                LTCloseButton(action: onClose)
            }
            .padding(.top, 18)
            Button { watch() } label: { thumbnail }
                .buttonStyle(LTPressStyle(.card, haptic: nil))
                .accessibilityLabel(LTCopy.s114AboutWatch)
                .padding(.top, 14)
            Text(LTCopy.s114AboutLine).font(LTFont.ui(15, weight: .bold)).foregroundStyle(LTColor.ink2)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
            PrimaryButton(title: LTCopy.s114AboutWatch, systemImage: "play.fill", haptic: nil) { watch() }
                .accessibilityIdentifier("aboutLattag.watch")
                .padding(.top, 18)
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
        .accessibilityIdentifier("aboutLattag.card")
    }

    private func watch() {
        Haptics.play(.click)
        AboutLattagS114.openVideo(openURL)
    }

    /// YouTube の サムネ(16:9)。読めない 時(電波なし)は Lattag の 絵(黒 ・ 印 ・ フィルムの 帯)
    private var thumbnail: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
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
                Image(systemName: "play.fill").font(LTFont.fixed(24, weight: .black)).foregroundStyle(LTColor.paperInk)
                    .frame(width: 64, height: 64).background(Color.white, in: Circle())
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            }
    }
}

/// サムネが 読めない 時の 絵(人の 顔 ・ 見本の 写真は 使わない)
struct AboutLattagFallbackS114: View {
    var body: some View {
        ZStack {
            LTColor.surface1
            HStack(spacing: 6) {
                ForEach(0..<6, id: \.self) { i in
                    Image(uiImage: OBFilmPanel.panel(index: i, milk: i % 2 == 1)).resizable()
                        .frame(width: 70, height: 52).clipShape(RoundedRectangle(cornerRadius: 3))
                }
            }
            .rotationEffect(.degrees(-7)).opacity(0.55)
        }
        .accessibilityHidden(true)
    }
}
