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
            // 段階100:名前の 上の オレンジの 日付スタンプは やめた(頭の 色は 写真 + 白 だけ ・ 名前が 主役)
            Color.clear.frame(height: CoverRulesV161.coverHeight - CoverRulesV161.blockOverlap)
            textBlock(ring: ring)
                .opacity(CoverRulesV161.fade(scrollY: scrollY, from: CoverRulesV161.textFadeFrom))
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .topTrailing) {                                        // アイコン:右から 38pt・ブロックの 上から 24pt 上
            // F-E-04:せまい 画面では 輪ごと 小さく(形は 同じ)。写真が 目印:k = 1 の 時は v161 の 位置(写真 100pt・右から 38pt・ブロックの 上から 24pt 上)
            let k = ring / CoverRulesV161.ringSize
            AvatarRingV161(model: model, onTap: onAvatar)
                .scaleEffect(k)
                .opacity(CoverRulesV161.fade(scrollY: scrollY, from: CoverRulesV161.ringFadeFrom))     // 段階100:上の ボタンと 重なる 前に 消す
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

    // MARK: 名前・@ID・記録・タグ

    /// F-E-04:名前と @ID の 列は 輪の 左に 並べる(HStack・右は 輪の ぶん あける)。字は 輪の 下に 入らない
    private func textBlock(ring: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    nameRow.padding(.top, 8)
                    idRow.padding(.top, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: CoverRulesV161.textReserve(ringDiameter: ring), height: 1).accessibilityHidden(true)   // 輪の 席
            }
            if !model.stats.isEmpty { statsRow.padding(.top, 20) }
            if !model.tags.isEmpty { tagRow.padding(.top, 16) }
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: CoverRulesV161.blockMinHeight(ringDiameter: ring), alignment: .topLeading)
    }

    /// @ID と SINCE。1行に 入らない 幅では SINCE を 2行目へ(字の 大きさは 変えない)
    private var idRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { handleText; sinceText(dot: true) }
            VStack(alignment: .leading, spacing: 4) { handleText; sinceText(dot: false) }     // 2行目の 頭に 点を 出さない
        }
    }
    private var handleText: some View {
        // 段階100:@ID は ゴシックの 14(Space Mono は プロフィールから 消す ・ v132)
        Text("@\(model.handle)").font(LTFont.ui(14, weight: .semibold)).foregroundStyle(.white.opacity(0.88)).lineLimit(1).truncationMode(.middle)
    }
    /// dot = @ID と 同じ 行の 時 だけ 間に 点(2行目に 回した 時は 点なし)
    @ViewBuilder private func sinceText(dot: Bool) -> some View {
        if let since = model.since {
            HStack(spacing: 8) {
                if dot { Circle().fill(LTColor.ink3).frame(width: 3, height: 3) }      // F-E-08:頭の ライムは 押せる えんぴつ だけ
                // F-Z-03:12pt 未満に 縮めない ・ 段階100:@ID と 同じ 高さの 13
                Text(CoverRulesV161.sinceLabel(since)).font(LTFont.ui(13, weight: .medium)).foregroundStyle(LTColor.ink2).lineLimit(1).fixedSize()
                    .accessibilityIdentifier("profileSince")
            }
        }
    }

    private var nameRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            // 段階100:名前は 見出しの セリフ(英字 Instrument Serif ・ 日本語 Later Mincho)。太字に しない
            Text(model.name).font(LTFont.serif(CoverRulesV161.nameSize)).tracking(-CoverRulesV161.nameSize * 0.01).lineSpacing(0)
                .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 12, y: 2)
                .lineLimit(1).minimumScaleFactor(26.0 / CoverRulesV161.nameSize)
            if !model.nameEmoji.isEmpty {
                Text(model.nameEmoji).font(LTFont.fixed(CoverRulesV161.nameSize * 0.5)).rotationEffect(.degrees(10)).offset(y: -CoverRulesV161.nameSize * 0.5 * 0.55)
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 3).layoutPriority(1).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(model.name).accessibilityAddTraits(.isHeader)
    }

    private var statsRow: some View {
        // 段階100:数字は 名前と 同じ セリフ(大きな 数字)・ ラベルは 12 の ゴシック。間は 細い 縦線で 区切る(箱は 出さない)
        HStack(alignment: .center, spacing: 0) {
            ForEach(Array(model.stats.enumerated()), id: \.offset) { i, s in
                if i > 0 { Rectangle().fill(LTColor.hairline2).frame(width: 1, height: 28).padding(.horizontal, 20).accessibilityHidden(true) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(s.value).font(LTFont.serif(30)).foregroundStyle(.white).monospacedDigit()
                        if let u = s.unit { Text(u).font(LTFont.serif(18)).foregroundStyle(LTColor.ink2) }
                    }
                    Text(s.label).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.85)   // F-Z-03:12pt 以上 ・ 段階57:日本語
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var tagRow: some View {
        // 段階100:フィードと 同じ 白い タグ(箱 ・ 色 なし ・ 段階97 の FeedTagV97)
        HStack(spacing: 14) {
            ForEach(Array(model.tags.prefix(3).enumerated()), id: \.offset) { _, t in FeedTagV97(text: t) }
        }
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
    var size: CGFloat = 44
    var iconSize: CGFloat = 16
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(LTFont.fixed(iconSize, weight: .semibold)).foregroundStyle(.white).frame(width: size, height: size)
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
                if model.coverVeiled {                                              // F-E-01:友だち前は 写真を 出さない(段階93:上の 封を した チェキは やめ、下の「今日の写真」の ぼかしに 鍵の 札)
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
                    .shadow(color: .black.opacity(0.55), radius: 18, y: 12)      // 段階100:影を 軽く(名前と 輪が きそわない)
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
