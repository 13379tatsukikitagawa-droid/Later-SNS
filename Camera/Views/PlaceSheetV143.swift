import SwiftUI

// v143:場所の シート(見本 44)。PLACE + 地図の「範囲の 丸」(点は 出さない)+ 4つの えらびかた。
// 写真に つくのは 区・市・町・村までの 名前だけ。緯度経度は ここでは 持たない(丸め方は 変えていない)。

struct PlaceSheetV143: View {
    @ObservedObject var provider: CapturePlaceProvider
    var onClose: () -> Void
    @State private var words = ""
    @FocusState private var wordsFocused: Bool

    private var choice: PlaceChoiceV143 { provider.choice }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    DisplayTitle(text: "Place", size: 52)
                    Spacer()
                    Button { LTHaptics.play(.sheet); onClose() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                    }.accessibilityLabel("閉じる")
                }.padding(.top, 22)
                mapCard.padding(.top, 14)
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock").font(.system(size: 13, weight: .semibold)).foregroundStyle(LTColor.ink2).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("くわしい場所は保存しません。友だちに見えるのは、区・市・町・村まで。")
                            .font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
                        // 位置の 共有を グループごとに オンに した 時だけ、約500mに 丸めた 位置も 届く(今の 仕組み)
                        Text("位置の共有をオンにしたグループには、約500mの範囲も届きます。")
                            .font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(.top, 14).padding(.horizontal, 4)
                VStack(spacing: 10) {
                    option(title: provider.cityName ?? String(localized: "いまいる場所"), sub: cityKind, selected: choice == .city, enabled: provider.cityName != nil) { pick(.city) }
                    option(title: provider.areaName ?? String(localized: "もっと大まかに"), sub: String(localized: "もっと大まかに"), selected: choice == .region, enabled: provider.areaName != nil) { pick(.region) }
                    wordsOption
                    option(title: String(localized: "場所をつけない"), sub: String(localized: "だれにも出ない"), selected: choice == .none, enabled: true) { pick(.none) }
                }.padding(.top, 18)
                if provider.cityName == nil {
                    Text("位置情報がオフのときは、ことばで書くか、つけないを選べます。").font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2).padding(.top, 12).padding(.horizontal, 4)
                    accessButton.padding(.top, 12)
                }
            }.padding(.horizontal, 18).padding(.bottom, 30)
        }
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

    /// 飾りの 地図(線と 川)+ 範囲の 丸。本物の 位置は 描かない
    private var mapCard: some View {
        ZStack {
            Canvas { ctx, size in
                var lines = Path()
                for (a, b) in [(0.0, 0.18), (0.15, 0.0), (0.45, 0.0), (0.7, 0.0), (0.95, 0.12)] { lines.move(to: CGPoint(x: size.width * a, y: 0)); lines.addLine(to: CGPoint(x: size.width * (a + b - 0.05), y: size.height)) }
                for y in [0.28, 0.62] { lines.move(to: CGPoint(x: 0, y: size.height * y)); lines.addLine(to: CGPoint(x: size.width, y: size.height * (y - 0.04))) }
                ctx.stroke(lines, with: .color(.white.opacity(0.14)), lineWidth: 1)
                var river = Path()
                river.move(to: CGPoint(x: 0, y: size.height * 0.78))
                river.addCurve(to: CGPoint(x: size.width, y: size.height * 0.62), control1: CGPoint(x: size.width * 0.35, y: size.height * 0.92), control2: CGPoint(x: size.width * 0.6, y: size.height * 0.5))
                ctx.stroke(river, with: .color(Color(hex6: 0x3A4A54).opacity(0.7)), lineWidth: 14)
            }
            Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1.2).frame(width: 140, height: 140)
                .background(Circle().fill(RadialGradient(colors: [.white.opacity(0.08), .clear], center: .center, startRadius: 0, endRadius: 70)))
            Text(shownName).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: 120)
        }
        .frame(height: 170).background(Color(hex6: 0x0E0E10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel("写真につく場所。\(shownName)")
    }

    private func option(title: String, sub: String, selected: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(LTFont.ui(19, weight: .heavy)).foregroundStyle(enabled ? .white : LTColor.ink2)
                    Text(sub).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                }
                Spacer()
                radio(selected)
            }
            .padding(.horizontal, 16).padding(.vertical, 14).frame(minHeight: 64)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? LTColor.lime.opacity(0.5) : LTColor.hairline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressShrinkStyle()).disabled(!enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var wordsOption: some View {
        let selected: Bool = { if case .words = choice { return true } else { return false } }()
        return VStack(alignment: .leading, spacing: 8) {
            Button { LTHaptics.play(.select); provider.choice = .words(PlaceChoiceStore.clean(words)); wordsFocused = true } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ことばで書く").font(LTFont.ui(19, weight: .heavy)).foregroundStyle(.white)
                        Text("例:屋上、いつもの公園(地図には出ません)").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2)
                    }
                    Spacer()
                    radio(selected)
                }.contentShape(Rectangle())
            }.buttonStyle(.ltPlain)
            if selected {
                TextField("", text: $words, prompt: Text("場所のことば").foregroundColor(LTColor.ink2))
                    .font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white).tint(LTColor.lime).focused($wordsFocused)
                    .padding(.horizontal, 14).frame(height: 46).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onChange(of: words) { _, v in
                        let c = PlaceChoiceStore.clean(v)
                        if v.count > PlaceChoiceStore.maxWordsLength { words = String(v.prefix(PlaceChoiceStore.maxWordsLength)) }
                        provider.choice = .words(c)
                    }
                    .submitLabel(.done).onSubmit { wordsFocused = false }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? LTColor.lime.opacity(0.5) : LTColor.hairline, lineWidth: 1))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 段階64:位置が とれない 時(許可 なし ・ 圏外)も ここから たのめる。まだ 聞いて いない → 許可の ダイアログ ・
    /// ことわった → 設定 ・ 許可 あり → もう一度 さがす(とれたら「いまいる場所」が 押せる)
    private var accessButton: some View {
        let access = provider.access
        let title: String = switch access {
        case .notAsked: LTCopy.s64PlaceAllow
        case .denied: LTCopy.s64PlaceSettings
        case .allowed: LTCopy.s64PlaceRetry
        }
        return Button {
            LTHaptics.play(.select)
            if access == .denied {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            } else {
                provider.askAgain()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: access == .denied ? "gearshape" : "location").font(LTFont.fixed(14, weight: .bold)).accessibilityHidden(true)
                Text(title).font(LTFont.ui(15, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(LTColor.ink)
            .padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 48)
            .background(LTColor.surface2, in: Capsule())
            .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.lt(.button))   // 段階83:action が 鳴らさなければ tick
        .accessibilityIdentifier("place.access")
    }

    private func radio(_ on: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(on ? LTColor.lime : Color.white.opacity(0.3), lineWidth: on ? 0 : 1.6).frame(width: 28, height: 28)
            if on { Circle().fill(LTColor.lime).frame(width: 28, height: 28); Circle().fill(LTColor.limeInk).frame(width: 9, height: 9) }
        }
    }

    private func pick(_ c: PlaceChoiceV143) {
        LTHaptics.play(.select)
        wordsFocused = false
        provider.choice = c
    }
}
