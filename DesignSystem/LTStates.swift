import SwiftUI

// 段階53(2-A):空 ・ 読みこみ中 ・ エラーの 部品(1つの 家族 ・ DESIGN_SPEC 7.6 ・ 8.5)。
//  空 = 点線の 枠 + 1行 + 行動 1つ(LTEmpty)・ コマの 並びは 点線の 枠 + 番号の 丸(LTEmptySlot)。
//  読みこみ中 = 字を 出さず 形の 見本(.redacted)・ 5秒で「読みこめませんでした」［もう一度］(LTLoading)。ぐるぐるは ink で 小さく(LTSpinner)。
//  エラー = 「読みこめませんでした」+［もう一度］(LTErrorRow)。前に 読めた 分は その 下に のこす(失敗を 空と 言わない)。
//  前の 名前(EmptySlotFrameV171 ・ LoadingSkeletonV171 ・ LoadFailedBarV170 ・ EmptyStateLineV171)は この 部品の 別名(見た目は 同じ)。
//  決まり(EmptySlotRulesV171 ・ LoadingRulesV171 ・ LoadStateRulesV170)は 前の 場所の まま。

// MARK: - エラー

/// 一覧の 上の 小さな「読みこめませんでした」［もう一度］(前に 読めた 分は その 下に のこす)
struct LTErrorRow: View {
    var title: String = LoadStateRulesV170.failedTitle
    var onRetry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle").font(LTFont.fixed(14, weight: .bold)).foregroundStyle(LTColor.ink2)
            Text(title).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Button { LTHaptics.play(.tap); onRetry() } label: {
                Text(LoadStateRulesV170.retry).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 14).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.ltPlain)
        }
        .padding(.leading, 14).padding(.trailing, 2)
        .background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("loadFailedBar")
    }
}

extension LTErrorRow {
    /// 前の 書き方(`LoadFailedBarV170(onRetry:)`)
    init(onRetry: @escaping () -> Void) { self.init(title: LoadStateRulesV170.failedTitle, onRetry: onRetry) }
}

// MARK: - 読みこみ中

/// 読みこみ中の 部品:字を 出さず 形の 見本(.redacted)。もどるは いつも 出す(onBack が ある 時)。5秒で［もう一度］
struct LTLoading: View {
    var rows: Int = 3
    var onBack: (() -> Void)?
    var onRetry: () -> Void
    @State private var phase: LoadingRulesV171.Phase = .loading
    @State private var attempt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let onBack {
                Button { LTHaptics.play(.tap); onBack() } label: {
                    Image(systemName: "chevron.left").font(LTFont.fixed(17, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                }.buttonStyle(.ltPlain).accessibilityLabel("もどる")
            }
            if phase == .failed {
                LTErrorRow { attempt += 1; phase = .loading; onRetry() }
            } else {
                ForEach(0..<max(1, rows), id: \.self) { _ in placeholderRow }
                    .redacted(reason: .placeholder)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(LTCopy.a11yLoading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: attempt) {
            try? await Task.sleep(for: .seconds(LoadingRulesV171.timeout))
            guard !Task.isCancelled else { return }
            phase = LoadingRulesV171.phase(elapsed: LoadingRulesV171.timeout)
        }
    }

    private var placeholderRow: some View {
        HStack(spacing: 12) {
            Circle().fill(LTColor.surface2).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 6) {
                Text("ーーーーーーーー").font(LTFont.ui(15, weight: .heavy))
                Text("ーーーーーーーーーーーー").font(LTFont.ui(13))
            }
            Spacer(minLength: 0)
        }
        .padding(12).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// 小さな ぐるぐる(ink ・ 小さく)。形の 見本を 出せない 所(ボタンの 中 ・ 送って いる 間)だけ
struct LTSpinner: View {
    var body: some View {
        ProgressView().controlSize(.small).tint(LTColor.ink)
            .accessibilityLabel(LTCopy.a11yLoading)
    }
}

// MARK: - 空

/// 空の コマ 1つ:点線の 枠(3:4)+ まんなかに 番号の 丸 か 行動 1つ
struct LTEmptySlot<Action: View>: View {
    var number: Int?
    var cornerRadius: CGFloat = 10
    /// 行動の 時だけ 枠を ライムに 寄せる(ライムは 行動 1つ だけ)
    var emphasized = false
    /// 番号の 丸の 読み上げ(nil = 「N枚目。空いています」)
    var numberLabel: String? = nil
    @ViewBuilder var action: () -> Action

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(emphasized ? LTColor.lime.opacity(0.45) : LTEmptyRules.dash, style: LTEmptyRules.dashStyle)
            .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                if let number {
                    Text("\(number)").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .frame(width: 28, height: 28).overlay(Circle().strokeBorder(LTEmptyRules.dash, lineWidth: 1.5))
                        .accessibilityLabel(numberLabel ?? LTCopy.emptySlotA11y(n: "\(number)"))
                } else {
                    action()
                }
            }
    }
}

extension LTEmptySlot where Action == EmptyView {
    /// 番号の 丸 だけの 空き
    init(number: Int, cornerRadius: CGFloat = 10, numberLabel: String? = nil) {
        self.init(number: number, cornerRadius: cornerRadius, emphasized: false, numberLabel: numberLabel) { EmptyView() }
    }
}

/// 空の 1行の 説明(ink2 ・ 12pt 以上)
struct LTEmptyLine: View {
    var text: String
    var body: some View {
        Text(text).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
    }
}

/// 空の 決まり(点線の 色 ・ 形)
enum LTEmptyRules {
    static let dash = Color.white.opacity(0.28)
    static let dashStyle = StrokeStyle(lineWidth: 1.5, dash: [5, 5])
}

/// 空の かたまり:点線の 枠の 中に 絵(なくて よい)+ 1行 + 行動 1つ(なくて よい)。
/// 失敗(読めない)の 時は 使わない(LTErrorRow)。行動は 1つ だけ(ライムは その 1つ)
struct LTEmpty<Action: View>: View {
    var text: String
    var systemImage: String? = nil
    var cornerRadius: CGFloat = LTRadius.card
    @ViewBuilder var action: () -> Action

    var body: some View {
        VStack(spacing: LTSpacing.m) {
            if let systemImage {
                Image(systemName: systemImage).font(LTFont.fixed(22, weight: .bold)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            }
            LTEmptyLine(text: text)
            action()
        }
        .padding(.vertical, 28).padding(.horizontal, LTSpacing.l)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(LTEmptyRules.dash, style: LTEmptyRules.dashStyle)
        }
        .accessibilityElement(children: .contain)
    }
}

extension LTEmpty where Action == EmptyView {
    /// 行動 なしの 空(1行 だけ)
    init(text: String, systemImage: String? = nil, cornerRadius: CGFloat = LTRadius.card) {
        self.init(text: text, systemImage: systemImage, cornerRadius: cornerRadius) { EmptyView() }
    }
}

// MARK: - 引っぱって 読みなおす(段階78)

/// 一覧を 下に 引っぱって 読みなおす(システムの `.refreshable`)。読みおわったら 軽い 振動 1回(LTHaptics .select)。
/// action が nil の 時は 付けない(夜 ・ 友だち 0人の Home など、読みなおす 物が ない 画面)
struct LTRefreshable: ViewModifier {
    var action: (() async -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.refreshable {
                await action()
                LTHaptics.play(.select)
            }
        } else {
            content
        }
    }
}

extension View {
    /// 段階78:引っぱって 読みなおす(nil = 付けない)
    func ltRefreshable(_ action: (() async -> Void)?) -> some View { modifier(LTRefreshable(action: action)) }
}
