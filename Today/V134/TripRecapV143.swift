internal import Combine
import SwiftUI

// v143 Phase 4:Trip の Recap(みんなの 写真を 自動で つなぐ)。見本 82・87〜89。
// 場面と 長さ(1日ぶんで 約12秒):タイトル 2.2秒 → DAY 1.3秒 → 写真 1.1秒ずつ → みんなの1日 2.3秒 → おわり。
// 端末の 中だけで 作る(サーバーも CloudKit も 使わない)。再生中は 振動なし(一時停止の タップだけ コツ)。
// 写真の かたむきは 0°(2026-11-28 決定。モックの ±2.5° は 使わない)。「視差効果を減らす」の 時は フェードだけ。
// 保存 / ストーリー:「みんなの1日」の 1枚絵(9:16)を 書き出す。動画の 書き出しは まだ ない。

struct RecapPhotoV143: Identifiable, Hashable {
    let id: String
    let image: UIImage?
    let takenBy: String     // 表示名(端末の 中だけ。ログ・分析には 入れない)
    let place: String
    let time: String
    static func == (a: RecapPhotoV143, b: RecapPhotoV143) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum RecapSceneV143: Hashable {
    case title(count: Int)
    case day(number: Int, date: Date)
    case photo(RecapPhotoV143, index: Int)
    case grid([RecapPhotoV143], dayNumber: Int?)
    case end(count: Int)

    var seconds: Double {
        switch self {
        case .title: return 2.2
        case .day: return 1.3
        case .photo: return 1.1
        case .grid: return 2.3
        case .end: return 0
        }
    }

    /// days:[(日にち 番号, 日付, その 日の 写真)]。oneDay が true なら その 日だけの Recap
    static func build(days: [(number: Int, date: Date, photos: [RecapPhotoV143])], oneDay: Bool) -> [RecapSceneV143] {
        let all = days.flatMap { $0.photos }
        var out: [RecapSceneV143] = [.title(count: all.count)]
        var i = 0
        for d in days.prefix(3) {
            out.append(.day(number: d.number, date: d.date))
            // 1日だけ:その 日の 写真から 3枚おきに 最大6枚 / Trip ぜんぶ:1日 最大3枚
            let picks = d.photos.enumerated().filter { $0.offset % 3 == 0 }.map(\.element).prefix(oneDay ? 6 : 3)
            for p in picks { out.append(.photo(p, index: i)); i += 1 }
        }
        out.append(.grid(Array(all.prefix(12)), dayNumber: oneDay ? days.first?.number : nil))
        out.append(.end(count: all.count))
        return out
    }

    /// 全体の 長さ(おわりの 場面は 数えない)
    static func totalSeconds(_ scenes: [RecapSceneV143]) -> Double { scenes.reduce(0) { $0 + $1.seconds } }
}

@MainActor
final class RecapModelV143: ObservableObject {
    @Published private(set) var index = 0
    @Published private(set) var sceneProgress: Double = 0
    @Published private(set) var paused = false { didSet { syncClock() } }
    /// 段階26:上に シートが ある ・ 裏 の 間(画面から)。時計を 休ませる
    var covered = false { didSet { syncClock() } }
    let scenes: [RecapSceneV143]
    let clock = FrameClock()

    init(scenes: [RecapSceneV143]) {
        self.scenes = scenes
        clock.onFrame = { [weak self] dt in self?.advance(dt) }
    }

    var isEnded: Bool { if case .end = scenes[index] { return true } else { return false } }

    func play() { paused = false; clock.start() }
    func stop() { clock.stop() }
    func restart() { index = 0; sceneProgress = 0; syncClock(); play() }

    func togglePause() {
        guard !isEnded else { return }
        LTHaptics.play(.select)
        paused.toggle()
    }

    private func advance(_ dt: Double) {
        guard !paused, !isEnded else { return }
        sceneProgress += dt / max(0.01, scenes[index].seconds)
        if sceneProgress >= 1 {
            sceneProgress = 0
            index = min(index + 1, scenes.count - 1)
            if isEnded { syncClock() }
        }
    }

    /// 段階26:一時停止 ・ おわり ・ 上に シート ・ 裏 では 1コマの 時計(120Hz)を 休ませる
    private func syncClock() { clock.isPaused = paused || covered || isEnded }

    /// 上の 細い バー(おわりの 分は 出さない)。0〜1
    func barFill(_ k: Int) -> Double { k < index ? 1 : (k == index ? sceneProgress : 0) }
    var barCount: Int { max(1, scenes.count - 1) }
}

struct TripRecapV143View: View {
    let destCode: String
    let name: String
    let range: String
    let people: Int
    let scenes: [RecapSceneV143]
    var onClose: () -> Void = {}

    @StateObject private var model: RecapModelV143
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var shareImage: UIImage?
    @State private var showShare = false
    @State private var toast: String?
    @State private var exporting = false
    @State private var videoURL: URL?

    init(destCode: String, name: String, range: String, people: Int, scenes: [RecapSceneV143], onClose: @escaping () -> Void = {}) {
        self.destCode = destCode; self.name = name; self.range = range; self.people = people; self.scenes = scenes; self.onClose = onClose
        _model = StateObject(wrappedValue: RecapModelV143(scenes: scenes))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            scene(model.scenes[model.index]).id(model.index).transition(.opacity)
            if !model.isEnded {
                bars.padding(.horizontal, 12).padding(.top, 56).frame(maxHeight: .infinity, alignment: .top)
                Color.clear.contentShape(Rectangle()).onTapGesture { model.togglePause() }
                    .accessibilityLabel(model.paused ? "再生" : "一時停止").accessibilityAddTraits(.isButton)
            }
            Button { model.stop(); LTHaptics.play(.tap); onClose() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(Color.black.opacity(0.4), in: Circle())
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 14).padding(.top, 8).accessibilityLabel("とじる")
            if model.paused { Image(systemName: "pause.fill").font(.system(size: 34)).foregroundStyle(.white.opacity(0.8)).allowsHitTesting(false) }
            if let toast { Text(toast).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).frame(maxHeight: .infinity, alignment: .top).padding(.top, 110) }
        }
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? .easeInOut(duration: 0.25) : .easeOut(duration: 0.2), value: model.index)
        .onAppear { model.play() }
        .onDisappear { model.stop() }
        .onChange(of: showShare || scenePhase != .active, initial: true) { _, c in model.covered = c }   // 段階26:シートの 下 ・ 裏 では 時計を 休ませる
        .onKeyPress(.space) { model.togglePause(); return .handled }
        .sheet(isPresented: $showShare) { if let videoURL { ShareSheet(activityItems: [videoURL]) { _ in showShare = false } } else if let shareImage { ShareSheet(activityItems: [shareImage]) { _ in showShare = false } } }
    }

    private var bars: some View {
        HStack(spacing: 4) {
            ForEach(0..<model.barCount, id: \.self) { k in
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.3))
                        Capsule().fill(Color.white).frame(width: g.size.width * model.barFill(k))
                    }
                }.frame(height: 3)
            }
        }.accessibilityHidden(true)
    }

    // MARK: 場面

    @ViewBuilder private func scene(_ s: RecapSceneV143) -> some View {
        switch s {
        case .title(let count): titleScene(count)
        case .day(let n, let d): dayScene(n, d)
        case .photo(let p, let i): photoScene(p, i)
        case .grid(let ps, let n): gridScene(ps, n)
        case .end(let count): endScene(count)
        }
    }

    private func titleScene(_ count: Int) -> some View {
        let imgs = scenes.compactMap { s -> UIImage? in if case .photo(let p, _) = s { return p.image } else { return nil } }.prefix(9)
        return ZStack {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
                ForEach(Array(imgs.enumerated()), id: \.offset) { _, img in Image(uiImage: img).resizable().scaledToFill().frame(height: 220).clipped() }
            }.blur(radius: 18).opacity(0.5).ignoresSafeArea()
            VStack(spacing: 8) {
                Text("LATTAG TRIP RECAP").font(LTFont.ui(13, weight: .heavy)).tracking(2).foregroundStyle(.white.opacity(0.8))
                Text(destCode).font(LTFont.display(110)).foregroundStyle(.white)
                Text(name).font(LTFont.ui(28, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                Text("\(range)・\(people)人").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white.opacity(0.8))
            }.padding(.horizontal, 24)
        }
    }

    private func dayScene(_ n: Int, _ date: Date) -> some View {
        let f = TripRoomFormatS63.yearMonthDay
        return ZStack {
            LTColor.paper.ignoresSafeArea()
            VStack(spacing: 10) {
                Text("DAY").font(LTFont.ui(18, weight: .heavy)).tracking(4).foregroundStyle(LTColor.paperLabel)
                Text("\(n)").font(LTFont.display(180)).foregroundStyle(LTColor.paperInk)
                Text(f.string(from: date)).font(LTFont.stamp(20)).foregroundStyle(LTColor.paperInk2)
            }
        }
    }

    private func photoScene(_ p: RecapPhotoV143, _ i: Int) -> some View {
        // 写真は かたむけない(0°)。落ちる 動きは フェードに 置きかえられる(視差効果を減らす)
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                // 段階63:1枚 全部を 見せる(9:16 は 細く ・ 3:4 は 今の 大きさ)
                Group {
                    if let img = p.image {
                        let fit = TripCameraRulesS63.fit(img.size, in: CGSize(width: 300, height: 460))
                        Image(uiImage: img).resizable().frame(width: fit.width, height: fit.height)
                    } else { Color(hex6: 0x2A2A2E).frame(width: 300, height: 400) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous)).padding(.top, 14)
                Text(" ").frame(height: 54)
            }
            .padding(.horizontal, 14).background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous))
            .overlay(alignment: .bottom) {
                HStack(spacing: 6) { Text(p.takenBy).font(LTFont.ui(14, weight: .heavy)); if !p.place.isEmpty { Text("·"); Text(p.place) } }
                    .font(LTFont.ui(14, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 32).ltGlass(in: Capsule()).padding(.bottom, 10)
            }
        }
        .accessibilityLabel("\(p.takenBy)が\(p.time)に撮った写真")
    }

    private func gridScene(_ ps: [RecapPhotoV143], _ n: Int?) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Text(n.map { "みんなの\($0)日目" } ?? "みんなの旅").font(LTFont.ui(26, weight: .heavy)).foregroundStyle(.white)
                RecapGridV143(photos: ps).padding(.horizontal, 16)
            }
        }
    }

    private func endScene(_ count: Int) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Image("HashGlyph").renderingMode(.template).resizable().scaledToFit().frame(width: 56).foregroundStyle(LTColor.lime)
                Text(name).font(LTFont.ui(30, weight: .heavy)).foregroundStyle(.white)
                Text("\(count)枚・\(people)人で撮った").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink2)
                HStack(spacing: 10) {
                    endButton("arrow.counterclockwise", String(localized: "もう一度")) { LTHaptics.play(.tap); model.restart() }
                    endButton("arrow.down.to.line", exporting ? String(localized: "書き出し中…") : String(localized: "保存")) { exportVideo(save: true) }
                    endButton("paperplane", exporting ? String(localized: "書き出し中…") : String(localized: "ストーリー")) { exportVideo(save: false) }
                }.padding(.horizontal, 16).padding(.top, 14)
            }
        }
    }

    private func endButton(_ symbol: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) { Image(systemName: symbol).font(.system(size: 18, weight: .bold)); Text(title).font(LTFont.ui(13, weight: .heavy)) }
                .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 64)
                .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        }.buttonStyle(PressShrinkStyle())
    }

    /// Recap を 動画(1080×1920・約12秒)に 書き出して 保存 / 共有。音楽は つけない
    @MainActor private func exportVideo(save: Bool) {
        guard !exporting else { return }
        exporting = true; LTHaptics.play(.tap)
        Task { @MainActor in
            defer { exporting = false }
            guard let url = await RecapVideoExporterV143.export(scenes: model.scenes, destCode: destCode, name: name, range: range, people: people) else {
                LTHaptics.play(.warning); withAnimation { toast = String(localized: "書き出せませんでした") }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { toast = nil } }
                return
            }
            if save {
                UISaveVideoAtPathToSavedPhotosAlbum(url.path, nil, nil, nil)
                LTHaptics.play(.success); withAnimation { toast = String(localized: "保存しました") }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation { toast = nil } }
            } else { videoURL = url; showShare = true }
        }
    }

    /// 「みんなの1日」を 1枚絵(9:16)に して 保存 / 共有(動画の 書き出しが できない 時の 予備)
    @MainActor private func exportGrid(save: Bool) {
        guard let grid = model.scenes.compactMap({ s -> [RecapPhotoV143]? in if case .grid(let ps, _) = s { return ps } else { return nil } }).first else { return }
        // 段階26:字は 標準の 大きさ(360×640 の 枠から はみ出さない)。View は 書き出しの 中で 作る
        let img = LTExportImage.uiImage(scale: 3) { ZStack {
            Color.black
            VStack(spacing: 18) {
                Text("LATTAG TRIP RECAP").font(LTFont.ui(16, weight: .heavy)).tracking(2).foregroundStyle(.white.opacity(0.8))
                Text(destCode).font(LTFont.display(96)).foregroundStyle(.white)
                RecapGridV143(photos: grid).padding(.horizontal, 28)
                Text("\(name) · \(range)").font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white.opacity(0.85))
            }
        }.frame(width: 360, height: 640) }
        guard let img else { return }
        if save {
            UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
            LTHaptics.play(.success)
            withAnimation { toast = String(localized: "保存しました") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation { toast = nil } }
        } else { shareImage = img; showShare = true }
    }
}

/// 12枚の グリッド(0.07秒ずつ ずれて 出る)
struct RecapGridV143: View {
    let photos: [RecapPhotoV143]
    /// 書き出し用(動かさず 最後の 形で 描く)
    var instant = false
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(Array(photos.prefix(12).enumerated()), id: \.element.id) { i, p in
                // 段階63:マスは 3:4 の まま、写真は 切らずに 入れる(9:16 は 左右に 地)
                Group { if let img = p.image { ZStack { LTColor.surface2; Image(uiImage: img).resizable().scaledToFit() } } else { Color(hex6: 0x2A2A2E) } }
                    .frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped().clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .opacity(shown || reduceMotion || instant ? 1 : 0).scaleEffect(shown || reduceMotion || instant ? 1 : 0.9)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3).delay(Double(i) * 0.07), value: shown)
            }
        }.onAppear { shown = true }
    }
}
