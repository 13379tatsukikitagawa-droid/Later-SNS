import SwiftUI

/// タブバーの代わり。行き先は Home と「あなた」(Profile)の2つだけなので、画面の下に帯は置かない。
/// Profileへは、Homeの右上のアバターのタップ、または画面の端(左右24pt以内)から始めた左へのスワイプで行く。
/// グループの列など、横に動くものの中で始めた指では開かない(v2.1:列のスクロールで誤って開いていた)。
/// 戻るのは、Profileの左上の「<」か、右へのスワイプ。切り替えで振動はしない。
struct MainNavigationView: View {
    private enum Screen {
        /// v54:Profile(あなた)と ME(Recap・7日)は 別の 画面。右上の 丸は Profile だけ ひらく
        case home, profile, me
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var screen: Screen = .home
    /// 段階65:切りかえの 動きが おわった あとの 画面。うしろに のこる 画面の くり返しの 動きは 動きが おわってから 止める(ltOnScreen)
    @State private var settled: Screen = .home
    /// 段階65:ME は 開く まで 作らない(開く 道が ない 間も 起動の たびに 全部の 写真を 読み、見えない 動きを 回して いた)
    @State private var meBuilt = false
    /// 段階65:Profile は 起動の 動きが おわって 手が あいた 時に 作る(起動の 間に 見えない Profile を ぜんぶ 組み立てて いた)。
    /// それ より 前に 開く 時は その場で 作る。作った あとは 前と 同じく のこす
    @State private var profileBuilt = false
    /// 段階65:まだ 作って いない 画面を 開く 時は、作った 画面が 出た(onAppear)あとで 開く。
    /// 作る 回と 開く 回を 分けないと、すべる ・ 円が ひろがる 動きの 始まりの 形が なく、いつもと ちがう 出かたに なる
    @State private var openWhenBuilt: Screen?
    /// Homeの中で、横の動きをその場所に任せる範囲(グループの列など。画面の座標)
    @State private var homeNoSwipeRegions: [CGRect] = []

    /// スワイプとみなす横の移動量
    private static let swipeThreshold: CGFloat = 70
    /// Profileを開くスワイプ:始める位置(画面の左右の端から)・距離・角度(水平から20°以内)
    static let edgeWidth: CGFloat = 24
    static let openDistance: CGFloat = 40
    static let maxAngleDegrees: Double = 20

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack {
                Color.black.ignoresSafeArea()

                // 幅は、ここで決めた width の1つだけ。中の画面が横に広くなっても、Home を右へずらさない
                TodayView(onOpenProfile: { show(.profile) }, onOpenMe: openMe)
                    .environment(\.ltOnScreen, isOnScreen(.home))
                    .frame(width: width)
                    .offset(x: screen != .home && !reduceMotion ? -width * 0.3 : 0)
                    .opacity(screen == .home ? 1 : 0)
                    .allowsHitTesting(screen == .home)
                    .simultaneousGesture(openProfileSwipe(width: width))
                    .onPreferenceChange(HomeNoSwipeRegionKey.self) { homeNoSwipeRegions = $0 }

                // v54:Profile(あなた)。右上の 丸・端スワイプから。右から 横に すべって 出る
                // 段階65:ProfileViewerOpenKey は どこからも 書かれて いなかった(いつも false)ので 見るのを やめた
                if profileBuilt {
                    ProfileV82Host(
                        onBack: { show(.home) },
                        onShoot: {
                            show(.home)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { CaptureRequestStore.shared.pendingRequestID = UUID() }
                        }
                    )
                        .environment(\.ltOnScreen, isOnScreen(.profile))
                        .frame(width: width)
                        .offset(x: screen == .profile ? 0 : width)
                        .opacity(screen == .profile ? 1 : 0)
                        .allowsHitTesting(screen == .profile)
                        .simultaneousGesture(swipe(toward: .home))
                        .accessibilityHidden(screen != .profile)
                        .onAppear { openIfWaiting(.profile) }
                }

                // v14 ③:ME 画面(Recap・7日)。タップした位置(ME カード・ALBUMS 見出し)から円形に広がって出る(0.7秒)。
                // 戻るときは、薄くなりながら縮む(0.4秒)。右上の 丸(アバター)は Profile を ひらく(ME とは 別)
                // 段階65:はじめて 開く 時に 作る(openMe)。作った あとは 前と 同じく のこす
                if meBuilt {
                    MEV86Host(
                        onBack: { show(.home) },
                        onShoot: {
                            show(.home)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { CaptureRequestStore.shared.pendingRequestID = UUID() }
                        }
                    )
                        .environment(\.ltOnScreen, isOnScreen(.me))
                        .frame(width: width)
                        .modifier(CircleReveal(isOpen: screen == .me, origin: MERevealOrigin.point ?? CGPoint(x: width - 44, y: 90)))
                        .allowsHitTesting(screen == .me)
                        .simultaneousGesture(swipe(toward: .home))
                        .accessibilityHidden(screen != .me)
                        .onAppear { openIfWaiting(.me) }
                }

                #if DEBUG
                // 段階67:UI テストの 計測の 読み口(`-debugTimingProbe YES` の 時 だけ ・ 見えない)
                if BackTimingProbeS67.enabled { BackTimingProbeS67().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).zIndex(100) }
                #endif
            }
        }
        // HomeView・ProfileFilmViewは、見えている時だけアニメーションや同期を動かす。
        .environment(\.selectedMainTabIndex, screen == .home ? 0 : 1)
        // 段階65:起動の 動き(約 2秒)が おわって、スクロールの 最中で ない 時に Profile を 作る
        .task {
            #if DEBUG
            // UI テスト:先に 作らない(作る 前に 開いた 時の 出かたを たしかめる)
            if UserDefaults.standard.bool(forKey: "debugNoProfilePrebuild") { return }
            #endif
            try? await Task.sleep(for: .seconds(MainScreenVisibilityRules.profileBuildDelay))
            await MainScreenVisibilityRules.waitUntilNotTracking()
            if !profileBuilt { profileBuilt = true }
        }
        // v94 B-2:ID が まだ 無い 人は、次に ひらいた 時に ID を きめる(とじられない)。F-A-10:起動の 時の 順番待ち(LaunchPromptHostV170)から 出す
        .onReceive(NotificationCenter.default.publisher(for: .photoNotificationTapped)) { _ in
            // 撮影通知をタップした場合は、Homeへ戻す。
            show(.home)
        }
        .onReceive(NotificationCenter.default.publisher(for: .replayLaunchAnimation)) { _ in
            show(.home)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openGroupRequested)) { _ in
            show(.home)
        }
        .onReceive(NotificationCenter.default.publisher(for: .homeFirstPageRequested)) { _ in
            show(.home)
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToProfileTabRequested)) { _ in
            show(.profile)
        }
    }

    private func show(_ target: Screen) {
        guard target != screen else { return }
        // 段階65:Profile が まだ ない 時は 作る だけ。出た あと(openIfWaiting)で すべらせる(動きは いつもと 同じ)
        if target == .profile && !profileBuilt {
            openWhenBuilt = .profile
            profileBuilt = true
            return
        }
        let duration = reduceMotion ? 0.25 : 0.4
        withAnimation(reduceMotion ? .easeInOut(duration: duration) : .easeOut(duration: duration)) {
            screen = target
        }
        // 段階65:消える 画面は 動きが おわってから 止める(とちゅうで 止まって 見えない ように)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) {
            if screen == target { settled = target }
        }
    }

    /// 段階65:その 画面の くり返しの 動きを 回して よいか(前に ある か、消える 動きの とちゅう)
    private func isOnScreen(_ s: Screen) -> Bool { MainScreenVisibilityRules.onScreen(s == screen, settled: s == settled) }

    /// 段階65:ME は ここで はじめて 作る。出た あと(openIfWaiting)で 開く(円が ひろがる 動きを 前と 同じに)
    private func openMe() {
        guard !meBuilt else { show(.me); return }
        openWhenBuilt = .me
        meBuilt = true
    }

    /// 段階65:作った 画面が 出たら、待って いた「開く」を する。出た 回の 更新が おわってから(つぎの 回で)動かす
    private func openIfWaiting(_ s: Screen) {
        guard openWhenBuilt == s else { return }
        openWhenBuilt = nil
        DispatchQueue.main.async { show(s) }
    }

    /// Homeで、画面の端から始めた左へのスワイプでProfileを開く。
    /// 列の中で始めた指・端でない場所から始めた指・斜めの動き・短い動きでは開かない。
    private func openProfileSwipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .global)
            .onEnded { value in
                guard screen == .home else { return }
                let opens = Self.shouldOpenProfile(
                    start: value.startLocation,
                    translation: value.translation,
                    screenWidth: width,
                    excluded: homeNoSwipeRegions
                )
                if opens { show(.profile) }
            }
    }

    /// Profileを開くかどうか(テストできるよう、判定だけを分ける)
    static func shouldOpenProfile(start: CGPoint, translation: CGSize, screenWidth: CGFloat, excluded: [CGRect]) -> Bool {
        let fromEdge = start.x <= edgeWidth || start.x >= screenWidth - edgeWidth
        guard fromEdge, !excluded.contains(where: { $0.contains(start) }) else { return false }
        let dx = translation.width, dy = translation.height
        guard dx < 0, -dx >= openDistance else { return false }
        return abs(dy) <= -dx * tan(maxAngleDegrees * .pi / 180)
    }

    /// Profile・ME では 右への スワイプで Home へ戻る(横の動きが 縦より 大きい時だけ)。
    private func swipe(toward target: Screen) -> some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.5, abs(dx) > Self.swipeThreshold else { return }
                switch target {
                case .profile where dx < 0 && screen == .home: show(.profile)
                case .home where dx > 0 && screen != .home: show(.home)
                default: break
                }
            }
    }
}

/// 段階65:うしろに のこした 画面(Home ・ Profile ・ ME)の くり返しの 動きを 回すか。
/// 前に ある 画面 と、消える 動きが まだ おわって いない 画面(settled)だけ 回す
enum MainScreenVisibilityRules {
    static func onScreen(_ isCurrent: Bool, settled: Bool) -> Bool { isCurrent || settled }
    /// 起動から Profile を 作る までの 秒数(起動の 動き 約 2秒 の あと)
    static let profileBuildDelay: Double = 2.5
    /// スクロールの 最中(UITrackingRunLoopMode)は 待つ。ふつうの 時(default)に なったら すすむ
    static func waitUntilNotTracking() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            RunLoop.main.perform(inModes: [.default]) { c.resume() }
        }
    }
}

/// Homeの中で「その場所で始めた横の動きは、その場所のもの」にする範囲(画面の座標)。
/// ここで始めた指では、Profileを開くスワイプが反応しない。
struct HomeNoSwipeRegionKey: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

// MARK: - いま選ばれているタブ(0 = Home。以前は MainTabView.swift にあった)

struct SelectedMainTabIndexKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    var selectedMainTabIndex: Int {
        get { self[SelectedMainTabIndexKey.self] }
        set { self[SelectedMainTabIndexKey.self] = newValue }
    }
}

