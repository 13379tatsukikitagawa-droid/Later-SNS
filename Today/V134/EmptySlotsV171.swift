import SwiftUI

// 段階20(F-G-11):空の 部品と 読みこみ中の 部品(1つの 家族)。
// ・空 = 点線の 枠 ・ 番号の 丸 ・ 1行の 説明 ・ 行動 1つ(Today の ひもと 同じ 形)。今日の フィルム(シート)と プロフィールの Pinned で 使う。
// ・読みこみ中 = 形の 見本(.redacted)・ もどる ・ 5秒で「読みこめませんでした」［もう一度］(DESIGN_SPEC_final 7.6 ・ 8.5)。
// 0人の Home の まんなか(決まり4)は ここでは 変えない。番号の 字の 書体は 質問1 まで 今の まま(LTFont.ui)。

/// 空の コマの 並び方(どこに 行動を 置くか)。行動は いつも 1つ だけ(最初の 空き)
enum EmptySlotRulesV171 {
    enum Slot: Equatable {
        /// 中身が ある(呼ぶ 側が 描く)
        case filled(Int)
        /// 最初の 空き:行動 1つ(撮る ・ ピンを 足す)
        case action(Int)
        /// のこりの 空き:番号の 丸(1から)
        case number(Int)
    }

    /// total こ の うち filled こ が 埋まって いる。canAct の 時だけ 最初の 空きを 行動に する
    static func slots(total: Int, filled: Int, canAct: Bool) -> [Slot] {
        let used = min(max(0, filled), max(0, total))
        return (0..<max(0, total)).map { i in
            if i < used { return .filled(i) }
            if canAct && i == used { return .action(i) }
            return .number(i + 1)
        }
    }

    /// 1行の 説明を 出すか(1つも 埋まって いない 時 だけ)
    static func showsLine(filled: Int) -> Bool { filled <= 0 }
}

/// 空の コマ 1つ:点線の 枠(3:4)+ まんなかに 番号の 丸 か 行動 1つ
struct EmptySlotFrameV171<Action: View>: View {
    var number: Int?
    var cornerRadius: CGFloat = 10
    /// 行動の 時だけ 枠を ライムに 寄せる(ライムは 行動 1つ だけ)
    var emphasized = false
    /// 番号の 丸の 読み上げ(nil = 「N枚目。空いています」)
    var numberLabel: String? = nil
    @ViewBuilder var action: () -> Action

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(emphasized ? LTColor.lime.opacity(0.45) : Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
            .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                if let number {
                    Text("\(number)").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
                        .frame(width: 28, height: 28).overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1.5))
                        .accessibilityLabel(numberLabel ?? LTCopy.emptySlotA11y(n: "\(number)"))
                } else {
                    action()
                }
            }
    }
}

extension EmptySlotFrameV171 where Action == EmptyView {
    /// 番号の 丸 だけの 空き
    init(number: Int, cornerRadius: CGFloat = 10, numberLabel: String? = nil) {
        self.init(number: number, cornerRadius: cornerRadius, emphasized: false, numberLabel: numberLabel) { EmptyView() }
    }
}

/// 空の 1行の 説明(ink2 ・ 12pt 以上)
struct EmptyStateLineV171: View {
    var text: String
    var body: some View {
        Text(text).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: 読みこみ中

/// 読みこみ中の 決まり:5秒 たったら「読みこめませんでした」［もう一度］へ
enum LoadingRulesV171 {
    static let timeout: TimeInterval = 5
    enum Phase: Equatable { case loading, failed }
    static func phase(elapsed: TimeInterval) -> Phase { elapsed >= timeout ? .failed : .loading }
}

/// 読みこみ中の 部品:字を 出さず 形の 見本(.redacted)。もどるは いつも 出す(onBack が ある 時)。5秒で［もう一度］
struct LoadingSkeletonV171: View {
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
                }.buttonStyle(.plain).accessibilityLabel("もどる")
            }
            if phase == .failed {
                LoadFailedBarV170 { attempt += 1; phase = .loading; onRetry() }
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
