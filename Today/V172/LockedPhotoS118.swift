import CoreImage
import SwiftUI
import UIKit

// S118P:まだ 見られない 写真は ぜんぶ これ 1つ(BeReal の「投稿して表示」と 同じ 形)。
//  ・ぼかし:本物の 写真の 色と 形は わかるが、中身は 読めない。小さな 絵(長い辺 32px まで)を 1回 だけ ぼかして 引きのばす。
//    毎コマ ぼかさない ・ 半径を 動かさない ・ 粒子を 足さない。友だちの 写真は サーバーの 24×32 だけ(本物は ひらく まで 端末に 来ない)
//  ・まんなか:目に 斜線(eye.slash)+ 太字の 1行 + ふつうの 1行 +(あれば)白い カプセルの ボタン 1つ
//  ・小さな マス(グリッド ・ Memories)は 目の 印 だけ

/// S118P:BeReal の ぼかしの 作り方(1つ だけ)。
/// 見本(BeReal の Home ・ 923px 幅)を 測ると、ぼかしの 広がり σ は 幅の 約 2.5%、明るさ 約 0.8、色は そのまま(粒子 なし)。
enum LockedBlurS118 {
    /// 元に する 絵の 長い辺の 上限(px)。これより 大きい 絵は まず ここまで 縮める(細かい 所は ここで 消える ・ 友だちの 絵は もとから 24×32)
    static let sourceMax: CGFloat = 32
    /// ぼかす 作業の 大きさ(長い辺 px)。小さな 絵を ここまで なめらかに のばして から ぼかす(引きのばした 時に 角ばらない)
    static let workMax: CGFloat = 96
    /// ぼかしの σ(長い辺に 対する 割合)。縮めた 分の やわらかさと 合わせて BeReal の 見本と 同じ くらい
    static let radiusRatio: CGFloat = 0.02
    /// 明るさ(色に かける 倍率)。白い 字が 読める くらいに 少し 暗く
    static let brightness: CGFloat = 0.8
    /// 彩度(ほぼ そのまま。BeReal は 色を 強く しない)
    static let saturation: CGFloat = 1.06

    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>(); c.countLimit = 80; c.totalCostLimit = 6 * 1024 * 1024; return c
    }()
    /// 色の 計算は sRGB の 値の まま(BeReal の 画面で 測った 暗さ 0.8 と 同じ 物差し)
    private static let context = CIContext(options: [.cacheIntermediates: false, .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any])

    /// 長い辺を sourceMax 以下に 縮めた 絵(すでに 小さい 絵は そのまま)。scale 1(1pt = 1px)
    static func tiny(_ source: UIImage) -> UIImage {
        let w = source.size.width * source.scale, h = source.size.height * source.scale
        let long = max(w, h)
        if long <= sourceMax, source.scale == 1 { return source }
        let k = min(1, sourceMax / max(1, long))
        return render(source, size: CGSize(width: max(1, (w * k).rounded()), height: max(1, (h * k).rounded())))
    }

    /// ぼかした 板(キャッシュ)。表示は `.resizable()` で 引きのばす だけ
    static func plate(key: String, _ source: UIImage) -> UIImage {
        let k = "s118p-\(key)" as NSString
        if let hit = cache.object(forKey: k) { return hit }
        let out = make(tiny(source))
        cache.setObject(out, forKey: k, cost: Int(out.size.width * out.size.height * 4))
        return out
    }

    /// 小さな 絵 → なめらかに のばす → ぼかす → 色(1回 だけ)
    static func make(_ small: UIImage) -> UIImage {
        let sw = small.size.width * small.scale, sh = small.size.height * small.scale
        let k = workMax / max(1, max(sw, sh))
        let size = CGSize(width: max(1, (sw * k).rounded()), height: max(1, (sh * k).rounded()))
        let work = render(small, size: size)
        guard let cg = work.cgImage else { return work }
        let base = CIImage(cgImage: cg)
        let sigma = max(size.width, size.height) * radiusRatio
        var ci = base.clampedToExtent().applyingGaussianBlur(sigma: sigma)
        ci = ci.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation, kCIInputContrastKey: 1.0, kCIInputBrightnessKey: 0.0])
        let b = brightness
        ci = ci.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: b, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: b, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
        guard let out = context.createCGImage(ci, from: base.extent) else { return work }
        return UIImage(cgImage: out)
    }

    private static func render(_ img: UIImage, size: CGSize) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            ctx.cgContext.interpolationQuality = .high
            img.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// S118P:まだ 見られない 写真の 中身(文 ・ ボタン)。文は 呼ぶ 側が 決める(友だち ・ 自分 ・ 夜で ちがう)
struct LockedPhotoContentS118 {
    var title: String
    var message: String? = nil
    var button: Button? = nil

    struct Button {
        var title: String
        var identifier: String
        var action: () -> Void
    }
}

/// S118P:BeReal の「投稿して表示」。ぼかした 板 + まんなかの 目の 印 ・ 太字 ・ ふつうの 1行 ・ 白い カプセル。
/// 大きさは 呼ぶ 側(3:4 の 枠 ・ 全画面 ・ マス)。押す 所は 白い ボタン だけ(ほかは 下の タップが とおる)
struct LockedPhotoS118: View {
    enum Style { case full, compact }
    /// すでに ぼかした 板(LockedBlurS118.plate)。nil = 色の グラデーション(写真の 中身は 何も 出さない)
    var plate: UIImage?
    /// 板が 無い 時の 色(人の 色 など)
    var tint: Color = LTColor.surface3
    var content: LockedPhotoContentS118? = nil
    var style: Style = .full
    /// まだ ひらけない 所を 押した 時に まんなかを 4pt 浮かせて もどす 合図(NotYetLiftV171)
    var lift = 0

    var body: some View {
        ZStack {
            background
            switch style {
            case .full: Group { if let content { center(content) } else { glyph(30) } }.notYetLift(trigger: lift)
            case .compact: glyph(LockedPhotoRulesS118.compactGlyph)
            }
        }
        .clipped()
    }

    @ViewBuilder private var background: some View {
        if let plate {
            // 枠の 大きさは 呼ぶ 側。絵は 枠に 合わせて 引きのばす だけ(絵の 大きさで 枠を 広げない)
            Color.clear.overlay { Image(uiImage: plate).resizable().interpolation(.high).scaledToFill() }.clipped()
                .accessibilityHidden(true)
        } else {
            LinearGradient(colors: [tint.opacity(0.7), LTColor.surface2], startPoint: .topLeading, endPoint: .bottomTrailing)
                .accessibilityHidden(true)
        }
    }

    private func glyph(_ size: CGFloat) -> some View {
        Image(systemName: LockedPhotoRulesS118.symbol).font(LTFont.fixed(size, weight: .semibold)).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 6)
            .accessibilityHidden(true)
    }

    private func center(_ c: LockedPhotoContentS118) -> some View {
        VStack(spacing: 0) {
            glyph(30)
            Text(c.title).ltText(.title).foregroundStyle(.white)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                .padding(.top, 12)
            if let m = c.message {
                Text(m).ltText(.body).foregroundStyle(.white)
                    .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            if let b = c.button {
                LockedPhotoButtonS118(title: b.title, action: b.action)
                    .accessibilityIdentifier(b.identifier)
                    .padding(.top, 16)
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 10)
        .padding(.horizontal, LockedPhotoRulesS118.sidePadding)
    }
}

/// S118P:BeReal の 白い カプセル(黒い 太字)。見える 高さ 36 ・ 押せる 所は 44
struct LockedPhotoButtonS118: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).ltText(.button).foregroundStyle(Color.black)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 20).padding(.vertical, 9)
                .frame(minHeight: LockedPhotoRulesS118.buttonHeight)
                .background(Color.white, in: Capsule())
                .frame(minHeight: LTSpacing.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.lt(.button))
    }
}

/// S118P:形の 数字(テストで 見る)
enum LockedPhotoRulesS118 {
    static let symbol = "eye.slash"
    static let buttonHeight: CGFloat = 36
    static let sidePadding: CGFloat = 32
    static let compactGlyph: CGFloat = 18
}

/// S118P:フィードの 1つの 投稿の 順と 大きさ(BeReal の 形)。PostV134 ・ LockedPostV86 は この 順に 並べる
enum FeedPostLayoutS118 {
    enum Section: String, CaseIterable { case header, photo, actions, caption, tags, comments }
    /// ひらいた 投稿:名前の 行 → 写真 → ボタンの 列 → ひとこと → タグ ・ 曲 → コメント
    static let order: [Section] = [.header, .photo, .actions, .caption, .tags, .comments]
    /// まだの 投稿:名前の 行 → ぼかした 写真 → ひとこと → タグ ・ 曲(ボタン ・ コメントは ひらいて から)
    static let lockedOrder: [Section] = [.header, .photo, .caption, .tags]
    /// アイコン(BeReal の 36)
    static let avatar: CGFloat = 36
    /// 写真は 画面の 端まで(左右 0)・ 角丸 20
    static let photoInset: CGFloat = 0
    static let photoRadius: CGFloat = 20
    static let headerToPhoto: CGFloat = 10
    /// 写真の 下の ボタンの 列の 左右(丸の 見た目の 端が 16)
    static let actionInset: CGFloat = 12

    /// 名前の 下の 灰色の 1行。ひらいた 1枚 =「鎌倉市 • 16時間18分待った」(BeReal の「5分遅れ」の 場所)・ まだ =「目黒区 • 14:05に撮った」
    static func headerLine(_ p: YesterdayV64Input.Photo?, postPlace: String) -> String? {
        let place = p?.place ?? (postPlace.isEmpty ? nil : postPlace)
        let when: String? = p?.captured.map { c in p?.opened == true ? HomeV134Rules.waitedLabel(captured: c) : String(localized: "\(HomeV134Rules.clock(c))に撮った") }
        let parts = [place, when].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " • ")
    }
}

#if DEBUG
/// S118P:見本どり(`-debugRoute lockeds118`)。まだ 見られない 写真の 形を ぜんぶ 1画面に。
/// `-debugLockedFocus friend|own|post|story|tiles` = その 所まで 下げる
struct LockedGalleryDebugS118: View {
    private static func ph(_ k: String) -> UIImage? { SampleData.photo(k) }
    @State private var focus = UserDefaults.standard.string(forKey: "debugLockedFocus")

    private var own: YesterdayV64Input {
        var y = YesterdayV64Input()
        y.now = Calendar.current.date(bySettingHour: 12, minute: 3, second: 0, of: Date()) ?? Date()
        y.avatar = Self.ph("f"); y.avatarName = "たつき"
        y.mine = [("m1", "b"), ("m2", "d"), ("m3", "e")].enumerated().map { i, x in
            var p = YesterdayV64Input.Photo(id: x.0, image: Self.ph(x.1), time: "", tag: nil, captured: Date().addingTimeInterval(-Double(20 + i) * 3600), opened: i == 0)
            if !p.opened, let img = p.image { p.lockedPlate = LockedVeilV97.plate(key: "dbg-gal-\(x.0)", img) }
            return p
        }
        y.shotsUsed = 1
        return y
    }

    private var friend: YesterdayV64Input.Post {
        var p = SampleData.lockedSample(id: "hina", name: "ひなた", avatar: Self.ph("b"), shots: [("h1", Self.ph("f"), 21, ["夜のさんぽ", "月"], MusicPick(title: "Lemon", artist: "米津玄師", artworkURL: nil, link: nil, service: .apple, songID: nil), "目黒区")])
        p.locked[0].caption = "ねむれないので夜のさんぽ"
        return p
    }

    private var posted: YesterdayV64Input.Post {
        var p = YesterdayV64Input.Post(id: "rena", name: "れな", avatar: Self.ph("d"), place: "鎌倉市", when: "昨日", photos: [.init(id: "r1", image: Self.ph("a"), time: "17:00", tag: "夕焼け")], caption: nil, reactors: [], friendID: "rena")
        p.photos[0].captured = Calendar.current.date(byAdding: .hour, value: -17, to: Date())
        p.photos[0].caption = "夕焼けがきれいだった。また行きたい"
        p.photos[0].tags = ["夕焼け", "海"]
        p.photos[0].music = MusicPick(title: "夜に駆ける", artist: "YOASOBI", artworkURL: nil, link: nil, service: .apple, songID: nil)
        p.photos[0].commentCount = 3
        return p
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    label("友達の投稿(未公開)"); LockedPostV86(post: friend, onLockedTap: {}).id("friend")
                    label("あなたの昨日"); YesterdayCardV134(input: own, onShoot: {}).id("own")
                    label("開いた投稿"); PostV134(post: posted, onReply: {}).id("post")
                    label("ストーリー")
                    LockedPhotoS118(plate: friend.locked[0].image.map { LockedPostV86.plate(id: "dbg-story", $0) },
                                    content: .init(title: LTCopy.s86LockedBadge(name: "ひなた"), message: LTCopy.s97LockedSub))
                        .frame(height: 560).clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous)).padding(.horizontal, 8).id("story")
                    label("グリッド・Memories・Trip")
                    HStack(spacing: 8) {
                        LockedPhotoS118(plate: Self.ph("c").map { LockedBlurS118.plate(key: "dbg-t1", $0) }, style: .compact).aspectRatio(0.75, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        LockedDayFaceV170(plate: Self.ph("e").map { LockedBlurS118.plate(key: "dbg-t2", $0) }).aspectRatio(0.75, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        LockedDayFaceV170().aspectRatio(0.75, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }.padding(.horizontal, 16).id("tiles")
                    Color.clear.frame(height: 60)
                }
            }
            .onAppear { if let focus { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(focus, anchor: .top) } } }
        }
        .background(LTColor.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func label(_ t: String) -> some View {
        Text(verbatim: t).font(LTFont.fixed(11, weight: .semibold)).foregroundStyle(LTColor.ink2).padding(.horizontal, 16)
    }
}
#endif
