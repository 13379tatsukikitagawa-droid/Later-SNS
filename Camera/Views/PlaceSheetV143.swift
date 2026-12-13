import SwiftUI

// v143:場所の シート(見本 44)。PLACE + 地図の「範囲の 丸」(点は 出さない)+ 4つの えらびかた。
// 写真に つくのは 区・市・町・村までの 名前だけ。緯度経度は ここでは 持たない(丸め方は 変えていない)。
// S107:見た目を しぼった。えらびかたは 1枚の 板に 4行(左に 印 ・ 右に ライムの ✓)・ シートは 中身の 高さ(v104 ・ 呼ぶ 側で .ltSheet())。
// S116E:地図の 模様の 絵(作り物の 地図)を やめた。題は Apple の Large Title ・ 鍵の 1行は 板の 下の 小さな 字。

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
            // S116E:題は Apple の Large Title ・ とじるは 部品。地図の 絵(作った 地図の 模様)は やめ、えらぶ 一覧 だけに
            HStack(alignment: .center) {
                DisplayTitle(text: "Place")
                Spacer()
                LTCloseButton { LTHaptics.play(.sheet); onClose() }
            }
            .padding(.top, 16)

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
            .background(LTColor.surface3, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
            .padding(.top, 20)

            privacyNote.padding(.top, 10).padding(.horizontal, 16)

            if provider.cityName == nil { accessButton.padding(.top, 8) }
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
        .onAppear { if case .words(let t) = choice { words = t } }
    }

    private var cityKind: String {
        guard let c = provider.cityName else { return String(localized: "位置情報がオフです") }
        return c.hasSuffix("区") ? String(localized: "いまいる区") : String(localized: "いまいる市・町・村")
    }

    /// くわしい 場所は 保存しない(鍵 + 2文を 1かたまりに)
    private var privacyNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "lock.fill").font(LTFont.fixed(11, weight: .semibold)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            // 位置の 共有を グループごとに オンに した 時だけ、約500mに 丸めた 位置も 届く(今の 仕組み)
            Text(verbatim: String(localized: "くわしい場所は保存しません。友だちに見えるのは、区・市・町・村まで。") + " " + String(localized: "位置の共有をオンにしたグループには、約500mの範囲も届きます。"))
                .font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var divider: some View { Rectangle().fill(LTColor.hairline2).frame(height: 0.5).padding(.leading, 60) }

    private func row(symbol: String, title: String, sub: String, selected: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(symbol: symbol, title: title, sub: sub, selected: selected, enabled: enabled) }
            .buttonStyle(.ltPlain).disabled(!enabled)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func rowLabel(symbol: String, title: String, sub: String, selected: Bool, enabled: Bool) -> some View {
        HStack(spacing: 14) {
            SettingsIconS116(symbol: symbol, tint: enabled ? LTColor.ink : LTColor.ink2)      // S116E:設定と 同じ 角丸の 印
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(LTFont.ui(17, weight: .regular)).foregroundStyle(enabled ? LTColor.ink : LTColor.ink2).lineLimit(1).minimumScaleFactor(0.7)
                Text(sub).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            check(selected)
        }
        .padding(.horizontal, 16).frame(minHeight: 60)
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
                    .font(LTFont.ui(17, weight: .regular)).foregroundStyle(LTColor.ink).tint(LTColor.lime).focused($wordsFocused)
                    .padding(.horizontal, 14).frame(height: 44).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onChange(of: words) { _, v in
                        let c = PlaceChoiceStore.clean(v)
                        if v.count > PlaceChoiceStore.maxWordsLength { words = String(v.prefix(PlaceChoiceStore.maxWordsLength)) }
                        provider.choice = .words(c)
                    }
                    .submitLabel(.done).onSubmit { wordsFocused = false }
                    .padding(.leading, 60).padding(.trailing, 16).padding(.bottom, 12)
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

    /// えらんだ 行:ライムの ✓(Apple の 一覧の えらんだ 印と 同じ ・ 丸を 出さない)。ライムは この 1つ だけ
    private func check(_ on: Bool) -> some View {
        Image(systemName: "checkmark").font(LTFont.fixed(17, weight: .semibold)).foregroundStyle(LTColor.lime)
            .opacity(on ? 1 : 0)
            .scaleEffect(on ? 1 : 0.7)
            .frame(width: 24, height: 24)
            .animation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion), value: on)
            .accessibilityHidden(true)
    }

    private func pick(_ c: PlaceChoiceV143) {
        LTHaptics.play(.select)
        wordsFocused = false
        provider.choice = c
    }
}
