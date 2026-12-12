import SwiftUI

// v143:場所の シート(見本 44)。PLACE + 地図の「範囲の 丸」(点は 出さない)+ 4つの えらびかた。
// 写真に つくのは 区・市・町・村までの 名前だけ。緯度経度は ここでは 持たない(丸め方は 変えていない)。
// S107:見た目を しぼった。題は セリフ 1語 ・ 地図は 名前から 作る 絵(本物の 地図 ・ 位置は 使わない)・
// えらびかたは 1枚の 板に 4行(左に 印 ・ 右に ライムの ✓)・ シートは 中身の 高さ(v104 ・ 呼ぶ 側で .ltSheet())。

struct PlaceSheetV143: View {
    @ObservedObject var provider: CapturePlaceProvider
    var onClose: () -> Void
    @State private var words = ""
    @FocusState private var wordsFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var choice: PlaceChoiceV143 { provider.choice }
    private var wordsSelected: Bool { if case .words = choice { return true } else { return false } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text(verbatim: "Place").font(LTFont.serif(40)).foregroundStyle(LTColor.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { LTHaptics.play(.sheet); onClose() } label: {
                    Image(systemName: "xmark").font(LTFont.fixed(14, weight: .bold)).foregroundStyle(LTColor.ink)
                        .frame(width: 34, height: 34).background(LTColor.surface3, in: Circle())
                        .frame(width: LTSpacing.minTap, height: LTSpacing.minTap).contentShape(Circle())
                }
                .buttonStyle(.ltPlain).accessibilityLabel("閉じる")
            }
            .padding(.top, 18)

            PlaceMapHeroS107(choice: choice, name: shownName, scope: scopeLabel, seed: provider.cityName ?? provider.areaName ?? "lattag")
                .padding(.top, 8)
                .animation(LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion), value: choice)

            privacyNote.padding(.top, 12).padding(.horizontal, 4)

            VStack(spacing: 0) {
                row(symbol: "location.fill", title: provider.cityName ?? String(localized: "いまいる場所"), sub: cityKind,
                    selected: choice == .city, enabled: provider.cityName != nil) { pick(.city) }
                divider
                row(symbol: "map.fill", title: provider.areaName ?? String(localized: "もっと大まかに"), sub: String(localized: "もっと大まかに"),
                    selected: choice == .region, enabled: provider.areaName != nil) { pick(.region) }
                divider
                wordsRow
                divider
                row(symbol: "eye.slash.fill", title: String(localized: "場所をつけない"), sub: String(localized: "だれにも出ない"),
                    selected: choice == .none, enabled: true) { pick(.none) }
            }
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
            .padding(.top, 16)

            if provider.cityName == nil { accessButton.padding(.top, 8) }
        }
        .padding(.horizontal, 18).padding(.bottom, 16)
        .onAppear { if case .words(let t) = choice { words = t } }
    }

    private var cityKind: String {
        guard let c = provider.cityName else { return String(localized: "位置情報がオフです") }
        return c.hasSuffix("区") ? String(localized: "いまいる区") : String(localized: "いまいる市・町・村")
    }

    private var shownName: String {
        switch choice {
        case .city: return provider.cityName ?? "—"
        case .region: return provider.areaName ?? "—"
        case .words(let t): return t.isEmpty ? "—" : t
        case .none: return String(localized: "つけない")
        }
    }

    /// 地図の 名前の 下の 小さな 字(どこまで 見えるか)
    private var scopeLabel: String {
        switch choice {
        case .city: return cityKind
        case .region: return String(localized: "もっと大まかに")
        case .words: return String(localized: "地図には出ません")
        case .none: return String(localized: "だれにも出ない")
        }
    }

    /// くわしい 場所は 保存しない(鍵 + 2文を 1かたまりに)
    private var privacyNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "lock.fill").font(LTFont.fixed(10.5, weight: .bold)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            // 位置の 共有を グループごとに オンに した 時だけ、約500mに 丸めた 位置も 届く(今の 仕組み)
            Text(verbatim: String(localized: "くわしい場所は保存しません。友だちに見えるのは、区・市・町・村まで。") + " " + String(localized: "位置の共有をオンにしたグループには、約500mの範囲も届きます。"))
                .font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2).lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var divider: some View { Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, 64) }

    private func row(symbol: String, title: String, sub: String, selected: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(symbol: symbol, title: title, sub: sub, selected: selected, enabled: enabled) }
            .buttonStyle(.ltPlain).disabled(!enabled)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func rowLabel(symbol: String, title: String, sub: String, selected: Bool, enabled: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(LTFont.fixed(15, weight: .bold))
                .foregroundStyle(selected ? LTColor.ink : LTColor.ink2)
                .frame(width: 34, height: 34).background(selected ? LTColor.surface4 : LTColor.surface2, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(enabled ? LTColor.ink : LTColor.ink2).lineLimit(1).minimumScaleFactor(0.7)
                Text(sub).font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            check(selected)
        }
        .padding(.horizontal, 16).frame(minHeight: 64)
        .contentShape(Rectangle())
    }

    private var wordsRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { LTHaptics.play(.select); provider.choice = .words(PlaceChoiceStore.clean(words)); wordsFocused = true } label: {
                rowLabel(symbol: "character.cursor.ibeam", title: String(localized: "ことばで書く"), sub: String(localized: "例:屋上、いつもの公園(地図には出ません)"),
                         selected: wordsSelected, enabled: true)
            }
            .buttonStyle(.ltPlain)
            .accessibilityAddTraits(wordsSelected ? .isSelected : [])
            if wordsSelected {
                TextField("", text: $words, prompt: Text("場所のことば").foregroundColor(LTColor.ink2))
                    .font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink).tint(LTColor.lime).focused($wordsFocused)
                    .padding(.horizontal, 14).frame(height: 46).background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onChange(of: words) { _, v in
                        let c = PlaceChoiceStore.clean(v)
                        if v.count > PlaceChoiceStore.maxWordsLength { words = String(v.prefix(PlaceChoiceStore.maxWordsLength)) }
                        provider.choice = .words(c)
                    }
                    .submitLabel(.done).onSubmit { wordsFocused = false }
                    .padding(.leading, 64).padding(.trailing, 16).padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
    }

    /// 段階64:位置が とれない 時(許可 なし ・ 圏外)も ここから たのめる。まだ 聞いて いない → 許可の ダイアログ ・
    /// ことわった → 設定 ・ 許可 あり → もう一度 さがす(とれたら「いまいる場所」が 押せる)。S107:案内の かたまり(HintStateS107)
    private var accessButton: some View {
        let access = provider.access
        let title: String = switch access {
        case .notAsked: LTCopy.s64PlaceAllow
        case .denied: LTCopy.s64PlaceSettings
        case .allowed: LTCopy.s64PlaceRetry
        }
        return HintStateS107(symbol: "location.slash.fill", title: String(localized: "位置情報がオフです"),
                             message: String(localized: "位置情報がオフのときは、ことばで書くか、つけないを選べます。"),
                             buttonTitle: title, buttonSymbol: access == .denied ? "gearshape.fill" : nil, action: {
            LTHaptics.play(.select)
            if access == .denied {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            } else {
                provider.askAgain()
            }
        }, buttonID: "place.access", density: .compact)
    }

    /// えらんだ 行:ライムの 丸に 黒い ✓(ライムは この 1つ だけ)。えらんで いない 行は うすい 輪
    private func check(_ on: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(LTColor.hairline2, lineWidth: 1.5).opacity(on ? 0 : 1)
            Circle().fill(LTColor.lime).opacity(on ? 1 : 0)
            Image(systemName: "checkmark").font(LTFont.fixed(11, weight: .black)).foregroundStyle(LTColor.limeInk).opacity(on ? 1 : 0)
        }
        .frame(width: 24, height: 24)
        .scaleEffect(on ? 1 : 0.86)
        .animation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion), value: on)
        .accessibilityHidden(true)
    }

    private func pick(_ c: PlaceChoiceV143) {
        LTHaptics.play(.select)
        wordsFocused = false
        provider.choice = c
    }
}

// MARK: - 地図の 絵(S107)

/// 名前から 決まる 暗い 地図の 絵(道 ・ 川 ・ 等高線)+ 範囲の 丸。本物の 地図 ・ 緯度経度は 使わない(位置が 絵に 出ない ・ 通信 なし)。
/// 絵は 名前が 変わる 時だけ 描きなおす。動くのは 丸の 大きさ(scaleEffect)と 不透明度 だけ
struct PlaceMapHeroS107: View {
    let choice: PlaceChoiceV143
    let name: String
    let scope: String
    let seed: String

    static let height: CGFloat = 164

    /// 丸の 大きさ(市 = 小 ・ 都道府県 = 大 ・ ことば / なし = 出さない)
    static func ringScale(_ c: PlaceChoiceV143) -> CGFloat {
        switch c { case .city: return 1; case .region: return 1.42; case .words, .none: return 0.6 }
    }
    static func showsRing(_ c: PlaceChoiceV143) -> Bool { c == .city || c == .region }

    var body: some View {
        let ring = Self.showsRing(choice)
        ZStack {
            PlaceMapArtS107(seed: PlaceMapArtS107.seed(of: seed)).equatable()
                .opacity(choice == .none ? 0.35 : (ring ? 1 : 0.6))
            // 範囲の 丸(点は 出さない)。外の 点線の 輪 = だいたい
            ZStack {
                Circle().fill(LTColor.ink.opacity(0.07))
                Circle().strokeBorder(LTColor.ink.opacity(0.55), lineWidth: 1.2)
                Circle().strokeBorder(LTColor.ink.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [3, 4])).padding(-14)
            }
            .frame(width: 128, height: 128)
            .scaleEffect(Self.ringScale(choice))
            .opacity(ring ? 1 : 0)
            VStack(spacing: 3) {
                if choice == .none {
                    Image(systemName: "eye.slash.fill").font(LTFont.fixed(18, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.bottom, 2)
                }
                Text(name).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(scope).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .shadow(color: LTColor.bg.opacity(0.8), radius: 10)
            .frame(maxWidth: 220)
        }
        .frame(maxWidth: .infinity).frame(height: Self.height)
        .background(LTColor.bg)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
        .accessibilityElement(children: .ignore).accessibilityLabel("写真につく場所。\(name)")
    }
}

/// 道 ・ 川 ・ 等高線 だけの 絵(白の うすい 線 1色)。seed が 同じ なら 同じ 絵
struct PlaceMapArtS107: View, Equatable {
    let seed: UInt64

    /// 名前 → 数(起動ごとに 変わらない ように hashValue は 使わない)
    static func seed(of text: String) -> UInt64 {
        text.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
    }

    var body: some View {
        Canvas { ctx, size in
            var rng = SplitMix(seed)
            let w = size.width, h = size.height
            // 等高線(ゆるい 輪)
            let cx = w * (0.3 + 0.4 * rng.unit()), cy = h * (0.25 + 0.5 * rng.unit())
            for i in 1...7 {
                let r = CGFloat(i) * 26 + 10 * rng.unit()
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - r * 1.5, y: cy - r, width: r * 3, height: r * 2)), with: .color(.white.opacity(0.035)), lineWidth: 1)
            }
            // こまかい 道(少し かたむいた 格子)と 大きな 道 2本
            var grid = ctx
            let angle = (rng.unit() - 0.5) * 0.5
            grid.translateBy(x: w / 2, y: h / 2)
            grid.rotate(by: .radians(angle))
            var minor = Path()
            let step: CGFloat = 22 + 8 * rng.unit()
            var x: CGFloat = -w
            while x < w { minor.move(to: CGPoint(x: x, y: -h)); minor.addLine(to: CGPoint(x: x + 6 * rng.unit(), y: h)); x += step * (0.7 + 0.6 * rng.unit()) }
            var y: CGFloat = -h
            while y < h { minor.move(to: CGPoint(x: -w, y: y)); minor.addLine(to: CGPoint(x: w, y: y + 6 * rng.unit())); y += step * (0.7 + 0.6 * rng.unit()) }
            grid.stroke(minor, with: .color(.white.opacity(0.07)), lineWidth: 0.8)
            var major = Path()
            major.move(to: CGPoint(x: -w, y: -h * 0.1 + h * 0.3 * rng.unit())); major.addLine(to: CGPoint(x: w, y: h * 0.2 * rng.unit()))
            major.move(to: CGPoint(x: -w * 0.2 + w * 0.3 * rng.unit(), y: -h)); major.addLine(to: CGPoint(x: w * 0.1 * rng.unit(), y: h))
            grid.stroke(major, with: .color(.white.opacity(0.14)), lineWidth: 2)
            // 川(太い 帯)
            var river = Path()
            let y0 = h * (0.6 + 0.3 * rng.unit()), y1 = h * (0.4 + 0.4 * rng.unit())
            river.move(to: CGPoint(x: -10, y: y0))
            river.addCurve(to: CGPoint(x: w + 10, y: y1), control1: CGPoint(x: w * 0.35, y: y0 + h * 0.25), control2: CGPoint(x: w * 0.6, y: y1 - h * 0.3))
            ctx.stroke(river, with: .color(.white.opacity(0.06)), lineWidth: 16)
            ctx.stroke(river, with: .color(.white.opacity(0.08)), lineWidth: 1)
            // まわりを 暗く(まん中に 目が 行く)
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .radialGradient(Gradient(colors: [.clear, .black.opacity(0.75)]), center: CGPoint(x: w / 2, y: h / 2), startRadius: h * 0.35, endRadius: w * 0.62))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 小さな 乱数(seed から 毎回 同じ 並び)
    private struct SplitMix {
        var state: UInt64
        init(_ s: UInt64) { state = s }
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> CGFloat { CGFloat(next() >> 11) / CGFloat(UInt64(1) << 53) }
    }
}
