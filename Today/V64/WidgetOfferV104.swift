import SwiftUI
import WidgetKit

// v104:ウィジェット(えらぶ)シート + 案内(ホームで 置く)+ 自動で たしかめる。

/// 置けたか:`WidgetCenter` の いまの 設定の うち Lattag の ものの 数。ふえたら 置けた(テストでは provider を 差しかえる)。
enum WidgetPlacement {
    static let kinds = Set(LattagShared.Kind.all)
    static var provider: () async -> [String] = {
        await withCheckedContinuation { cont in
            WidgetCenter.shared.getCurrentConfigurations { result in
                if case .success(let infos) = result { cont.resume(returning: infos.map(\.kind)) } else { cont.resume(returning: []) }
            }
        }
    }
    static func count() async -> Int { await provider().filter { kinds.contains($0) }.count }
    static func increased(since base: Int) async -> Bool { await count() > base }
}

enum WidgetChoice: String, CaseIterable, Identifiable {
    case lens, until9, friend
    var id: String { rawValue }
    /// 段階59:名前と 説明は ウィジェットの 一覧(LaterWidget)と 同じ 文
    var title: String { switch self { case .lens: LTCopy.s59WidgetLens; case .until9: LTCopy.s59WidgetUntil9; case .friend: LTCopy.s59WidgetFriend } }
    var desc: String { switch self { case .lens: LTCopy.s59WidgetLensDesc; case .until9: LTCopy.s59WidgetUntil9Desc; case .friend: LTCopy.s59WidgetFriendDesc } }
    /// S116D:本物の 大きさ(iPhone の 小 = 170)で 描く。レンズ ・ 9:00まで は システムの 余白(16)・ 友だちの 1枚は 写真を 地いっぱいに
    static let side: CGFloat = 170
    @ViewBuilder func widget(_ m: WidgetModel) -> some View {
        switch self {
        case .lens: LattagLensView(model: m).padding(16)
        case .until9: LattagUntil9View(model: m).padding(16)
        case .friend: LattagFriendView(entry: LattagEntry(date: Date(), model: m, hourIndex: 0))
        }
    }
    /// 地の 色。9:00まで は 本体と 同じ 決まり(`LattagUntil9View.ground`)
    func bg(_ m: WidgetModel) -> Color { self == .until9 ? LattagUntil9View.ground(m.part) : WColor.ground }
}

/// 段階59:はじめての 案内は 最初の 1枚を 撮って Home に もどった 時に 1回 だけ(設定 › ウィジェット からは 何度でも)
enum WidgetOfferRulesS59 {
    /// 撮った 合図の あと「Home に もどったら 出す」の 印
    static let pendingKey = "widgetOfferPendingS59"
    /// 1枚 保存した:まだ 見せて いなければ 印を つける
    static func noteShot(defaults: UserDefaults = .standard) {
        guard !seen(defaults), !defaults.bool(forKey: pendingKey) else { return }
        defaults.set(true, forKey: pendingKey)
    }
    /// Home に もどった(上に 何も ない)時に 出すか
    static func shouldOffer(covered: Bool, defaults: UserDefaults = .standard) -> Bool {
        !covered && defaults.bool(forKey: pendingKey) && !seen(defaults)
    }
    /// 出した:もう 出さない
    static func markOffered(defaults: UserDefaults = .standard) {
        defaults.set(false, forKey: pendingKey)
        defaults.set(true, forKey: WidgetGuideV96.seenKey)
    }
    private static func seen(_ d: UserDefaults) -> Bool { d.bool(forKey: WidgetGuideV96.seenKey) || d.bool(forKey: "widgetGuideV96.seen") }
}

/// シート「ウィジェット、置きますか?」(高さ = 中身)
/// 段階59:頭 ・ とじる ・ 主ボタン ・ トーストは 部品。ライムは「ホームで置く」1つ(えらんだ 行は 白い ふち + 白い ✓)
struct WidgetGuideV96Sheet: View {
    /// はじめての 時は「あとで」、設定から 来た 時は「とじる」
    var firstTime = false
    var onClose: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var choice: WidgetChoice = .lens
    @State private var showsGuide = false
    @State private var awaiting = false
    @State private var baseline = 0
    @State private var toast = LTToastCenter()

    var body: some View {
        let m = WidgetGuideV96.sample()
        VStack(alignment: .leading, spacing: 0) {
            LTSheetHeader(title: LTCopy.s59WidgetGuideTitle, subtitle: LTCopy.s59WidgetGuideSub, onClose: onClose)
            VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 8) {
                ForEach(WidgetChoice.allCases) { c in row(c, m) }
            }.padding(.top, 16)
            PrimaryButton(title: LTCopy.s59WidgetPlace, size: .hero, haptic: .tap) { start() }
                .padding(.top, 16).accessibilityIdentifier("widgetGuide.place")
            Button { LTHaptics.play(.tap); onClose() } label: {
                Text(firstTime ? LTCopy.s59WidgetLater : LTCopy.actionClose).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2).frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.ltPlain).padding(.top, 2).padding(.bottom, 12)
            }
            .padding(.horizontal, LTSpacing.l)
        }
        .ltToastHost(.underBar, center: toast)
        .background(LTColor.sheet.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .ltSheet()
        .fullScreenCover(isPresented: $showsGuide) {
            WidgetHowToV104(choice: choice, sample: m, onBack: { returned() })
        }
        .onChange(of: scenePhase) { _, p in if p == .active, awaiting { Task { await check(manual: false) } } }
    }

    private func row(_ c: WidgetChoice, _ m: WidgetModel) -> some View {
        let on = c == choice
        return Button { choice = c } label: {
            HStack(spacing: 12) {
                c.widget(m).frame(width: WidgetChoice.side, height: WidgetChoice.side).background(c.bg(m)).scaleEffect(56.0 / WidgetChoice.side).frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 56 * 0.13, style: .continuous)).allowsHitTesting(false).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                    Text(c.desc).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(LTFont.fixed(22, weight: .regular)).foregroundStyle(on ? LTColor.ink : LTColor.ink3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12).frame(minHeight: 68)
            .background(on ? Color.white.opacity(0.1) : LTColor.surface2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? LTColor.ink : LTColor.hairline, lineWidth: on ? 2 : 1))
        }
        .buttonStyle(LTPressStyle(.button, haptic: on ? nil : .select))
        .accessibilityLabel("\(c.title)、\(c.desc)").accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func start() {
        Task { @MainActor in
            baseline = await WidgetPlacement.count()
            awaiting = true
            showsGuide = true
        }
    }

    /// 「Lattag に もどる」
    private func returned() {
        showsGuide = false
        Task { await check(manual: true) }
    }

    private func check(manual: Bool) async {
        guard awaiting else { return }
        if await WidgetPlacement.increased(since: baseline) {
            awaiting = false
            showsGuide = false
            LTHaptics.play(.success)
            toast.show(LTCopy.s59WidgetPlaced, kind: .success)
            try? await Task.sleep(for: .seconds(1.4))
            WidgetGuideV96.markSeen(); onClose()
        } else if manual {
            awaiting = false
            toast.show(LTCopy.s59WidgetNotYet)
        }
    }
}
