import SwiftUI
import UIKit

// v161:プロフィールの 頭(自分と 相手で 同じ 部品)=「カバー + 文字ブロック + A 文字の輪」。
// 正解:Reference/v161/DESIGN_SPEC_v161_profile_A.md(styles.css の v160 / v161・screens/s-pf.html・s-fp.html の .cv / .cv-id)
// 置きかえる のは 頭だけ。タイル・Friends・Recap・Pinned・Memories・[承認][けす] などは 呼ぶ 側に のこる。
// カバーの 下は「写真そのもの」を マスクで 透明に して 黒に とかす(黒を 上に ぬらない = 境目の 線が 出ない)。

struct ProfileCoverModelV161 {
    enum Ring { case none, new, pending }
    var name: String
    var nameEmoji: String = ""
    var handle: String
    var isMe: Bool
    var since: Date?
    var avatarDate: Date?                // アイコンの 写真を のせた 日
    var avatar: UIImage?
    var cover: UIImage?
    /// F-E-01(決まり6):友だち前の 相手。カバーの 場所は その 人の 色 + 中身なしの チェキ(写真は 出さない・現像も しない)
    var coverVeiled = false
    var tags: [String] = []
    var stats: [CoverRulesV161.Stat] = []
    var ring: Ring = .none
    var avatarEnabled = true
    /// 段階57:頭文字の 色を 決める もと(相手 = uid ・ 自分 = recordName ・ 空 → 名前)。色の 決め方は LTAvatarRules 1つ
    var avatarKey = ""

    /// 段階57 の レビュー:写真の ない カバーと アイコンの 丸は 同じ 色 ・ 同じ 頭文字(LTAvatar と 同じ 決め方)
    var personColor: Color { LTAvatarRules.color(for: LTAvatarRules.key(name: name, id: avatarKey)) }
    var initial: String { LTAvatarRules.initial(name) }
}

struct ProfileCoverHeadV161: View {
    let model: ProfileCoverModelV161
    var scrollY: CGFloat = 0
    /// 「カバーを 現像」:保存して カバーが かわった 時に +1
    var developToken = 0
    var onAvatar: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    /// F-E-04:置かれた 幅(onGeometryChange)。輪の 大きさは ここから 決める(UIScreen は 読まない)
    @State private var width: CGFloat = 0

    var body: some View {
        let ring = CoverRulesV161.ringDiameter(width: width)
        // 縦:カバーの 下はしから 204pt 上が 文字ブロックの 上。ブロックの 高さは 中身 か 輪の 下はし + 16 の 大きい 方
        // (段階67 C10:前は 204 決めうちで、中身の 少ない 時に 輪の 下に 空きが のこった)
        VStack(spacing: 0) {
            Color.clear.frame(height: CoverRulesV161.coverHeight - CoverRulesV161.blockOverlap)
                .overlay(alignment: .bottomLeading) { stampView.padding(.leading, 22).padding(.bottom, 12) }
            textBlock(ring: ring)
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .topTrailing) {                                        // アイコン:右から 38pt・ブロックの 上から 24pt 上
            // F-E-04:せまい 画面では 輪ごと 小さく(形は 同じ)。写真が 目印:k = 1 の 時は v161 の 位置(写真 100pt・右から 38pt・ブロックの 上から 24pt 上)
            let k = ring / CoverRulesV161.ringSize
            AvatarRingV161(model: model, onTap: onAvatar)
                .scaleEffect(k)
                .frame(width: CoverRulesV161.avatarSize * k, height: CoverRulesV161.avatarSize * k)
                .background {                                                       // UI テスト用:見える ガラスの 輪(160pt × k)の 枠
                    Rectangle().fill(Color.white.opacity(0.001)).frame(width: ring, height: ring).allowsHitTesting(false)
                        .accessibilityElement().accessibilityLabel("").accessibilityIdentifier("profileRing")
                }
                .padding(.trailing, CoverRulesV161.ringTrailing)
                .padding(.top, CoverRulesV161.coverHeight - CoverRulesV161.blockOverlap - 24)
        }
        .background(alignment: .top) {
            CoverPhotoV161(model: model, scrollY: scrollY, developToken: developToken)
                .frame(height: CoverRulesV161.coverHeight)
        }
    }

    // MARK: 日付・名前・@ID・記録・タグ

    @ViewBuilder private var stampView: some View {
        if let d = model.avatarDate, model.avatar != nil {
            Text(CoverRulesV161.stamp(d)).font(LTFont.stamp(12.5)).foregroundStyle(LTColor.stamp)
                .shadow(color: LTColor.stamp.opacity(0.75), radius: 3).accessibilityHidden(true)
        }
    }

    /// F-E-04:名前と @ID の 列は 輪の 左に 並べる(HStack・右は 輪の ぶん あける)。字は 輪の 下に 入らない
    private func textBlock(ring: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    nameRow.padding(.top, 10)
                    idRow.padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: CoverRulesV161.textReserve(ringDiameter: ring), height: 1).accessibilityHidden(true)   // 輪の 席
            }
            if !model.stats.isEmpty { statsRow.padding(.top, 16) }
            if !model.tags.isEmpty { tagRow.padding(.top, 14) }
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: CoverRulesV161.blockMinHeight(ringDiameter: ring), alignment: .topLeading)
    }

    /// @ID と SINCE。1行に 入らない 幅では SINCE を 2行目へ(字の 大きさは 変えない)
    private var idRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { handleText; sinceText }
            VStack(alignment: .leading, spacing: 4) { handleText; sinceText }
        }
    }
    private var handleText: some View {
        Text("@\(model.handle)").font(LTFont.stamp(12.5)).foregroundStyle(.white.opacity(0.86)).lineLimit(1).truncationMode(.middle)
    }
    @ViewBuilder private var sinceText: some View {
        if let since = model.since {
            HStack(spacing: 8) {
                Circle().fill(LTColor.ink2).frame(width: 3, height: 3)                // F-E-08:頭の ライムは 押せる えんぴつ だけ
                // F-Z-03:12pt 未満に 縮めない
                Text(CoverRulesV161.sinceLabel(since)).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).lineLimit(1).fixedSize()
                    .accessibilityIdentifier("profileSince")
            }
        }
    }

    private var nameRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(model.name).font(LTFont.ui(44, weight: .heavy)).tracking(-44 * 0.025).lineSpacing(0)
                .foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 15, y: 2)
                .lineLimit(1).minimumScaleFactor(24.0 / 44.0)
            if !model.nameEmoji.isEmpty {
                Text(model.nameEmoji).font(LTFont.fixed(44 * 0.6)).rotationEffect(.degrees(10)).offset(y: -44 * 0.6 * 0.55)
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 3).layoutPriority(1).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(model.name).accessibilityAddTraits(.isHeader)
    }

    private var statsRow: some View {
        HStack(alignment: .top, spacing: 28) {
            ForEach(Array(model.stats.enumerated()), id: \.offset) { _, s in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(s.value).font(LTFont.display(34)).foregroundStyle(.white)
                        if let u = s.unit { Text(u).font(LTFont.display(34 * 0.55)).foregroundStyle(LTColor.ink2) }
                    }
                    Text(s.label).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.7)   // F-Z-03:12pt 以上 ・ 段階57:日本語
                }
            }
        }
    }

    private var tagRow: some View {
        HStack(spacing: 6) {
            ForEach(Array(model.tags.prefix(3).enumerated()), id: \.offset) { _, t in
                HStack(spacing: 2) { Text("#").foregroundStyle(TagHashColor.display); Text(t).foregroundStyle(.white) }     // F-C-11:見るだけの # は スタンプの 色
                    .font(LTFont.ui(13, weight: .bold)).lineLimit(1)
                    .padding(.leading, 10).padding(.trailing, 12).frame(height: 28)
                    .background(Color.white.opacity(0.09), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16)))
            }
        }
    }

}

/// F-E-04:「カバー」の チップ(自分だけ)。上の バーの 歯車と 同じ 列に 置く(歯車との 間は 12pt)。前は カバーの 上から 110pt に 決めうちで、Pro Max で 歯車に 重なった
struct CoverChipV161: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "camera").font(LTFont.fixed(16, weight: .semibold))
                Text("カバー").font(LTFont.ui(13, weight: .heavy))
            }
            .lineLimit(1).foregroundStyle(.white).padding(.leading, 11).padding(.trailing, 14).frame(minHeight: 36)
            .modifier(CoverGlassV161(shape: Capsule()))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.94)).accessibilityLabel("カバーを変える")
    }
}

// MARK: ガラス(写真の 上の ボタン:止まった 半透明の 板 + 白 16% の 細い 線)
// F-E-12:カバーは スクロールで 動く ので、上に ultraThinMaterial を 置くと 毎コマ ぼかしを 計算しなおす。止まった 板に した(見た目は 近い 暗さ)

enum CoverGlassV161Plate {
    /// 黒 58%(前の すりガラス + 黒 36% に 近い 暗さ)
    static let fill = Color.black.opacity(0.58)
    /// 動く カバーの 上に 置く 板に material を 使わない
    static let usesMaterial = false
}

struct CoverGlassV161<S: InsettableShape>: ViewModifier {
    var shape: S
    func body(content: Content) -> some View {
        content
            .background(CoverGlassV161Plate.fill, in: shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.16)))
            .environment(\.colorScheme, .dark)
    }
}

/// 写真の 上の 丸い ガラスの ボタン(44pt)。カバーを すぎたら 呼ぶ 側が 黒い 帯に かえる
struct CoverGlassButtonV161: View {
    let symbol: String
    let label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(LTFont.fixed(16, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44)
                .modifier(CoverGlassV161(shape: Circle())).contentShape(Circle())
        }.buttonStyle(PressScaleV147(scale: 0.94)).accessibilityLabel(label)
    }
}

// MARK: カバーの 写真

struct CoverPhotoV161: View {
    let model: ProfileCoverModelV161
    var scrollY: CGFloat
    var developToken: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var milk = 0.0
    @State private var haze = 0.0
    @State private var hazyImage: UIImage?

    var body: some View {
        let p = CoverRulesV161.cover(scrollY: scrollY, reduceMotion: reduceMotion)
        ZStack {
            // 写真(下で 透明に とける)
            ZStack {
                if model.coverVeiled {                                              // F-E-01:友だち前は 写真を 出さない
                    personPlate
                } else if let img = model.cover.map(CoverToneV161.apply) {
                    Image(uiImage: img).resizable().scaledToFill().frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                    if let hz = hazyImage { Image(uiImage: hz).resizable().scaledToFill().frame(maxWidth: .infinity, maxHeight: .infinity).clipped().opacity(haze) }
                } else {                                                           // 写真が ない:その 人の 色 + 頭文字(260pt・白 22%)
                    personPlate
                    Text(model.initial).font(LTFont.fixed(260, weight: .heavy)).foregroundStyle(.white.opacity(0.22)).minimumScaleFactor(0.3).lineLimit(1)   // 飾りの字(写真の ない カバーの 地)
                        .frame(maxWidth: .infinity).offset(y: -CoverRulesV161.coverHeight * 0.04)
                }
                Image("FilmGrain").resizable(resizingMode: .tile).blendMode(.overlay).opacity(0.2).allowsHitTesting(false)       // フィルムの 粒
                LinearGradient(colors: [Color(hex6: 0xEDEAE2), Color(hex6: 0xCFCABD)], startPoint: .top, endPoint: .bottom).opacity(milk).allowsHitTesting(false)   // 現像の 膜
            }
            .mask(LinearGradient(stops: CoverRulesV161.maskStops.map { .init(color: .black.opacity($0.opacity), location: $0.at) }, startPoint: .top, endPoint: .bottom))
            .accessibilityHidden(true)
            // 黒の かげ(写真の 上の 字を 読みやすく)。下は 0 なので 線は 出ない
            LinearGradient(stops: CoverRulesV161.shadeStops.map { .init(color: .black.opacity($0.opacity), location: $0.at) }, startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false).accessibilityHidden(true)
            if model.coverVeiled {
                // 段階57 の レビュー:上から 64pt に 幅 132 で 置き、下はしは 輪の 上はしより 12pt 以上 上(CoverRulesV161.veiledChekiClearsRing)
                VeiledChekiV170()
                    .padding(.top, CoverRulesV161.veiledChekiTop)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(height: CoverRulesV161.coverHeight)
        // 時計の 裏まで(上の safe area を 無視)。上に 引くと 上を 軸に 大きく・下へは 指の 0.42倍
        .scaleEffect(p.scale, anchor: .top).offset(y: p.offsetY)
        .onChange(of: developToken) { _, _ in develop() }
    }

    /// その 人の 色の 地(上が その 色 ・ 下へ 少し 暗く)。アイコンの 丸(LTAvatar)と 同じ 色
    private var personPlate: some View {
        LinearGradient(colors: [model.personColor, model.personColor.opacity(0.7)], startPoint: UnitPoint(x: 0.18, y: 0.08), endPoint: UnitPoint(x: 0.82, y: 0.92))
            .background(Color.black)
    }

    /// 現像:ミルク色の 膜が 1.6秒で 消え、写真が ぼけ・白っぽい 所から 1.7秒で 元に もどる。振動は chekiSet(soft 0.45 → 1.6秒あと rigid 0.5)
    private func develop() {
        LTHaptics.play(.chekiSoak)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { LTHaptics.play(.chekiDone) }
        guard !reduceMotion, !model.coverVeiled, let c = model.cover else { return }
        hazyImage = CoverToneV161.hazyVersion(c)
        milk = 0.97; haze = 1
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.6)) { milk = 0 }
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.7)) { haze = 0 }
    }
}

/// F-E-01 → 段階57:鍵垢の 友だち前の カバーに 置く「封を した チェキ」(Home の 封筒と 同じ 封蝋 ・ 窓は 暗い 紙 + 鍵 +「友だちになると / 見られる」の 2行)。
/// 写真は 出さない(決まり6)。かたむけない ・ かざりは 封蝋 1つ。幅は CoverRulesV161.veiledChekiWidth(輪に 重ならない 幅)
struct VeiledChekiV170: View {
    var body: some View {
        ChekiFrame(captionSize: 14) {
            ZStack {
                RadialGradient(stops: [.init(color: LTColor.windowHiV172, location: 0), .init(color: LTColor.windowLoV172, location: 0.8)],
                               center: UnitPoint(x: 0.5, y: 0.44), startRadius: 0, endRadius: 120)
                VStack(spacing: LTSpacing.s) {
                    Image(systemName: "lock.fill").font(LTFont.fixed(18, weight: .semibold)).foregroundStyle(LTColor.ink)
                    VStack(spacing: 2) {                                                    // 語の 途中で 折らない 2行(12pt より 小さく しない)
                        Text(LTCopy.s57ProfileSealedTop)
                        Text(LTCopy.s57ProfileSealedBottom)
                    }
                    .font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.96).padding(.horizontal, 4)
                }
            }
        }
        .overlay(alignment: .bottom) { ZeroSealV172(k: 0.8).padding(.bottom, 4) }      // 封蝋は 紙の 下の 帯に のせる(offset を 使わない)
        .frame(width: CoverRulesV161.veiledChekiWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s57ProfileSealed)
        .accessibilityIdentifier("profile.sealed")
    }
}

// MARK: アイコン(写真 100pt + ガラスの 輪 160pt + 文字の 輪)

struct AvatarRingV161: View {
    let model: ProfileCoverModelV161
    var onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var d: CGFloat { CoverRulesV161.avatarSize }

    var body: some View {
        Button(action: onTap) {
            ZStack {
                // 輪の 板(まわり 30pt・白 14% の 線・影)。F-E-12:動く カバーの 上なので ぼかしの material は 使わず 止まった 半透明の 板
                Circle().fill(CoverGlassV161Plate.fill)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.14)))
                    .frame(width: CoverRulesV161.ringSize, height: CoverRulesV161.ringSize)
                    .shadow(color: .black.opacity(0.9), radius: 22, y: 20)
                // 相手が きのう のせた:ライムの 光(ぼかし 20・45%)
                if model.ring == .new {
                    Circle().fill(LTColor.lime.opacity(0.45)).frame(width: d, height: d).blur(radius: 10)
                }
                // 写真
                Group {
                    if let a = model.avatar { Image(uiImage: ChekiTexture.apply(a)).resizable().scaledToFill() }
                    else { LTAvatar(name: model.name, id: model.avatarKey, size: d) }      // 段階57:頭文字の 色は LTAvatar と 同じ
                }
                .frame(width: d, height: d).clipShape(Circle())
                .overlay(Circle().strokeBorder(ringStroke.0, lineWidth: ringStroke.1))
                // 輪の 字(26秒で 1周)。F-E-12:裏 ・ 画面の 外 ・ 視差を へらす では 止める(PausableTimeline)
                PausableTimeline(minimumInterval: 1 / 30) { frame in
                    RingTextV161(text: CoverRulesV161.ringText())
                        .rotationEffect(.degrees(CoverRulesV161.ringRotation(time: frame.date.timeIntervalSinceReferenceDate, reduceMotion: reduceMotion)))
                }
                .frame(width: CoverRulesV161.ringSize, height: CoverRulesV161.ringSize).allowsHitTesting(false)
                // 自分:右下に ライムの えんぴつ
                if model.isMe {
                    Image(systemName: "pencil").font(LTFont.fixed(16, weight: .bold)).foregroundStyle(LTColor.limeInk)
                        .frame(width: 34, height: 34).background(LTColor.lime, in: Circle()).overlay(Circle().strokeBorder(.black, lineWidth: 3))
                        .offset(x: d / 2 - 14 + 2, y: d / 2 - 14 + 2).rotationEffect(.degrees(4)).accessibilityHidden(true)
                }
            }
            .frame(width: CoverRulesV161.ringSize, height: CoverRulesV161.ringSize)
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleV147(scale: 0.95))
        .frame(width: d, height: d)                                              // 場所を とるのは 写真(100pt)だけ。輪は まわりに はみ出す
        .disabled(!model.avatarEnabled)
        .accessibilityLabel(model.isMe ? String(localized: "アイコンを変える") : (model.ring == .new ? String(localized: "\(model.name)のきのうのストーリーを見る") : model.name))
    }

    private var ringStroke: (Color, CGFloat) {
        switch model.ring {
        case .new: return (LTColor.lime, 3)
        case .pending: return (Color.white.opacity(0.55), 2)
        case .none: return (Color.white.opacity(0.62), 1.5)
        }
    }
}

/// 半径 62pt の 円に そって 1文字ずつ(Space Mono Bold 10.5pt・字間 0.06em・白。「•」は ライム)。1周に 均等に ならべる
struct RingTextV161: View {
    let text: String
    var body: some View {
        let chars = Array(text)
        let angles = CoverRulesV161.ringAngles(count: chars.count)
        ZStack {
            ForEach(Array(chars.enumerated()), id: \.offset) { i, ch in
                Text(String(ch)).font(LTFont.stamp(10.5)).foregroundStyle(ch == "•" ? LTColor.ink2 : .white)
                    .offset(y: -(CoverRulesV161.ringRadius + 4))                   // 字の 下はしが 半径 62pt の 円に のる
                    .rotationEffect(.degrees(angles[i]))
            }
        }
        .frame(width: CoverRulesV161.ringSize, height: CoverRulesV161.ringSize)       // 絵に する 範囲(これが ないと 字が 切れる)
        .drawingGroup()                                                              // 1回 絵に して、回転は 外で
        .accessibilityHidden(true)
    }
}
