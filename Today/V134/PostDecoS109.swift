import SwiftUI

// 段階109:デコる(プリクラの ように 友だちの のせた 写真に スタンプ ・ ひとこと ・ ペンを 貼る)。
// サーバー:lattag-server/src/routes/post_decos.ts(見える 決まりは コメントと 同じ ・ 1人 3つ / 写真 ・ 写真ごと 30)。
// 位置は 写真の 中の 0〜1(x = 幅 ・ y = 高さ)・ 大きさ ・ 角度。どの 画面の 幅でも 同じ 所に 出る(長さの 単位 = 写真の 幅)。
// ここは 形 ・ 決まり ・ 置き場 ・ 送る だけ(見た目は PostDecoViewsS109 ・ 編集は PostDecoEditorS109)。

/// 決まった 12種(形と 字 だけ ・ 顔は 作らない)
enum DecoStampS109: String, CaseIterable, Sendable {
    case heart, burst, saiko, emo, wakaru, matteta, tape, date, sparkle, arrow, circle, star

    var label: String {
        switch self {
        case .heart: LTCopy.s109StampHeart
        case .burst: LTCopy.s109StampBurst
        case .saiko: LTCopy.s109StampSaiko
        case .emo: LTCopy.s109StampEmo
        case .wakaru: LTCopy.s109StampWakaru
        case .matteta: LTCopy.s109StampMatteta
        case .tape: LTCopy.s109StampTape
        case .date: LTCopy.s109StampDate
        case .sparkle: LTCopy.s109StampSparkle
        case .arrow: LTCopy.s109StampArrow
        case .circle: LTCopy.s109StampCircle
        case .star: LTCopy.s109StampStar
        }
    }
    /// 字の スタンプ(シールの 札)
    var isWord: Bool { [.saiko, .emo, .wakaru, .matteta].contains(self) }
    /// えらんだ 時の 色(あとで 色を かえられる)
    var defaultColor: DecoColorS109 {
        switch self {
        case .heart, .saiko, .arrow: .pink
        case .burst, .matteta, .star: .sun
        case .emo, .circle: .sky
        case .wakaru, .tape: .lime
        case .date, .sparkle: .white
        }
    }
}

/// 色は ポップの 3色 + ライム + 白 だけ(v110:ステッカーに 使って よい 色)
enum DecoColorS109: String, CaseIterable, Sendable {
    case lime, pink, sky, sun, white
    var color: Color {
        switch self {
        case .lime: LTColor.lime
        case .pink: PopColor.pink
        case .sky: PopColor.sky
        case .sun: PopColor.sun
        case .white: .white
        }
    }
    var label: String {
        switch self {
        case .lime: LTCopy.s109DecoColorLime
        case .pink: LTCopy.s109DecoColorPink
        case .sky: LTCopy.s109DecoColorSky
        case .sun: LTCopy.s109DecoColorSun
        case .white: LTCopy.s109DecoColorWhite
        }
    }
}

enum DecoTextStyleS109: String, Sendable { case pen, sticker }

enum DecoKindS109: Equatable, Sendable {
    case stamp(DecoStampS109, DecoColorS109)
    case text(String, DecoTextStyleS109, DecoColorS109)
    /// 点は (x, y) からの ずれ(写真の 幅 = 1)。[dx0, dy0, dx1, dy1, …]
    case pen([CGPoint], width: Int, DecoColorS109)

    var wireKind: String {
        switch self { case .stamp: "stamp"; case .text: "text"; case .pen: "pen" }
    }
    var color: DecoColorS109 {
        switch self { case .stamp(_, let c), .text(_, _, let c), .pen(_, _, let c): c }
    }
    func recolored(_ c: DecoColorS109) -> DecoKindS109 {
        switch self {
        case .stamp(let s, _): .stamp(s, c)
        case .text(let t, let st, _): .text(t, st, c)
        case .pen(let p, let w, _): .pen(p, width: w, c)
        }
    }
    var spoken: String {
        switch self {
        case .stamp(let s, _): s.label
        case .text(let t, _, _): t
        case .pen: LTCopy.s109DecoPen
        }
    }
}

/// 1つの デコ
struct PostDecoS109: Identifiable, Equatable, Sendable {
    let id: String
    var kind: DecoKindS109
    var x: Double
    var y: Double
    var scale: Double = 1
    var rot: Double = 0
    var authorID: String = "me"
    var authorName: String = ""
    var avatarUrl: String? = nil
    var mine = true
    var canDelete = true
}

/// サーバーの 形
nonisolated struct PostDecoWireS109: Codable, Sendable {
    struct Payload: Codable, Sendable { var id: String? = nil; var color: String? = nil; var text: String? = nil; var style: String? = nil; var points: [Double]? = nil; var width: Int? = nil }
    struct Author: Codable, Sendable { let uid: String; let name: String?; let avatarUrl: String? }
    let id: String
    let kind: String
    let payload: Payload
    let x: Double
    let y: Double
    let scale: Double
    let rot: Double
    var author: Author? = nil
    var mine: Bool? = nil
    var canDelete: Bool? = nil
}

nonisolated enum DecoRulesS109 {
    static let perAuthor = 3
    static let perShot = 30
    static let textMax = 20
    static let scaleRange: ClosedRange<Double> = 0.4...3
    static let penMaxPoints = 80
    /// スタンプの 横幅(写真の 幅に 対して ・ scale 1)
    static let stampWidth: CGFloat = 0.26
    /// 字の 大きさ(写真の 幅に 対して ・ scale 1)
    static let textSize: CGFloat = 0.072
    /// 置いた 時の すこしの かたむき(-8〜8°・ データに のこす)
    static func tilt<R: RandomNumberGenerator>(using g: inout R) -> Double { Double.random(in: -8...8, using: &g).rounded() }
    static func tilt() -> Double { var g = SystemRandomNumberGenerator(); return tilt(using: &g) }

    // MARK: 位置

    /// 位置 ・ 大きさ ・ 角度を はんいの 中へ(角度は -180〜180 に まわす)
    static func clamped(_ d: PostDecoS109) -> PostDecoS109 {
        var o = d
        o.x = min(1, max(0, d.x.isFinite ? d.x : 0.5))
        o.y = min(1, max(0, d.y.isFinite ? d.y : 0.5))
        o.scale = min(scaleRange.upperBound, max(scaleRange.lowerBound, d.scale.isFinite ? d.scale : 1))
        o.rot = normalizedAngle(d.rot.isFinite ? d.rot : 0)
        return o
    }
    static func normalizedAngle(_ a: Double) -> Double {
        var r = a.truncatingRemainder(dividingBy: 360)
        if r > 180 { r -= 360 }
        if r < -180 { r += 360 }
        return r
    }
    /// 写真の 中の 点(pt)→ 0〜1
    static func normalized(_ p: CGPoint, in size: CGSize) -> CGPoint {
        guard size.width > 0, size.height > 0 else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: min(1, max(0, p.x / size.width)), y: min(1, max(0, p.y / size.height)))
    }
    /// 0〜1 → 写真の 中の 点(pt)
    static func point(_ d: PostDecoS109, in size: CGSize) -> CGPoint { CGPoint(x: d.x * size.width, y: d.y * size.height) }

    // MARK: 数

    /// あと いくつ 貼れるか(自分の 3つ ・ 写真の 30 の 小さい 方 ・ 編集中の 分を 引く)
    static func remaining(existing: [PostDecoS109], drafts: Int) -> Int {
        let mine = existing.filter(\.mine).count
        return max(0, min(perAuthor - mine, perShot - existing.count) - drafts)
    }
    /// 貼れる 投稿か(ひらいた 友だちの のせた 1枚 ・ 自分の 投稿 では ない)
    static func canDecorate(opened: Bool, social: Bool, isOwner: Bool) -> Bool { opened && social && !isOwner }
    /// 長押しの 間は デコを かくす(下の 写真を しっかり 見せる)
    static func decosVisible(peeking: Bool) -> Bool { !peeking }

    // MARK: 字

    /// 送れる 字(1行 ・ 空白 だけは だめ ・ 20字 まで に 切る)
    static func cleanText(_ raw: String) -> String? {
        let one = raw.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
            .filter { !($0.unicodeScalars.first.map { CharacterSet.controlCharacters.contains($0) } ?? false) }
            .trimmingCharacters(in: .whitespaces)
        guard !one.isEmpty else { return nil }
        return String(one.prefix(textMax))
    }
    static func limitTyping(_ s: String) -> String { String(s.replacingOccurrences(of: "\n", with: "").prefix(textMax)) }

    // MARK: ペン

    /// なぞった 点(写真の 中の pt)→ まん中(0〜1)+ まん中からの ずれ(写真の 幅 = 1)。点は へらして 80 まで
    static func penPiece(_ raw: [CGPoint], in size: CGSize) -> (center: CGPoint, points: [CGPoint])? {
        guard raw.count >= 2, size.width > 0 else { return nil }
        let simple = cap(simplify(raw, tolerance: max(1.2, size.width * 0.004)), max: penMaxPoints)
        guard simple.count >= 2 else { return nil }
        let xs = simple.map(\.x), ys = simple.map(\.y)
        let c = CGPoint(x: (xs.min()! + xs.max()!) / 2, y: (ys.min()! + ys.max()!) / 2)
        let n = normalized(c, in: size)
        let pts = simple.map { CGPoint(x: round3(($0.x - c.x) / size.width), y: round3(($0.y - c.y) / size.width)) }
        return (n, pts)
    }
    static func round3(_ v: CGFloat) -> CGFloat { min(1.5, max(-1.5, (v * 1000).rounded() / 1000)) }

    /// Ramer–Douglas–Peucker(線の 形を のこして 点を へらす)
    static func simplify(_ pts: [CGPoint], tolerance: CGFloat) -> [CGPoint] {
        guard pts.count > 2 else { return pts }
        var keep = [Bool](repeating: false, count: pts.count)
        keep[0] = true; keep[pts.count - 1] = true
        var stack = [(0, pts.count - 1)]
        while let (a, b) = stack.popLast() {
            guard b > a + 1 else { continue }
            var best = 0 as CGFloat, idx = a
            for i in (a + 1)..<b {
                let d = distance(pts[i], pts[a], pts[b])
                if d > best { best = d; idx = i }
            }
            if best > tolerance { keep[idx] = true; stack.append((a, idx)); stack.append((idx, b)) }
        }
        return pts.indices.filter { keep[$0] }.map { pts[$0] }
    }
    private static func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = hypot(dx, dy)
        guard len > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        return abs(dy * p.x - dx * p.y + b.x * a.y - b.y * a.x) / len
    }
    /// まだ 多い 時は 等間隔に 間引く(はしは のこす)
    static func cap(_ pts: [CGPoint], max n: Int) -> [CGPoint] {
        guard pts.count > n, n >= 2 else { return pts }
        return (0..<n).map { i in pts[Int((Double(i) * Double(pts.count - 1) / Double(n - 1)).rounded())] }
    }

    // MARK: サーバー

    static func deco(_ w: PostDecoWireS109) -> PostDecoS109? {
        let color = DecoColorS109(rawValue: w.payload.color ?? "") ?? .white
        let kind: DecoKindS109
        switch w.kind {
        case "stamp":
            guard let s = DecoStampS109(rawValue: w.payload.id ?? "") else { return nil }
            kind = .stamp(s, DecoColorS109(rawValue: w.payload.color ?? "") ?? s.defaultColor)
        case "text":
            guard let t = w.payload.text.flatMap(cleanText) else { return nil }
            kind = .text(t, DecoTextStyleS109(rawValue: w.payload.style ?? "") ?? .sticker, color)
        case "pen":
            guard let p = w.payload.points, p.count >= 4, p.count % 2 == 0 else { return nil }
            kind = .pen(stride(from: 0, to: p.count, by: 2).map { CGPoint(x: p[$0], y: p[$0 + 1]) }, width: min(3, max(1, w.payload.width ?? 2)), color)
        default: return nil       // 知らない 種類(新しい サーバー)は 出さない
        }
        return clamped(PostDecoS109(id: w.id, kind: kind, x: w.x, y: w.y, scale: w.scale, rot: w.rot, authorID: w.author?.uid ?? "", authorName: w.author?.name ?? LTCopy.wordFriend,
                                    avatarUrl: w.author?.avatarUrl, mine: w.mine == true, canDelete: w.canDelete == true))
    }

    /// 送る 形(1つ)
    static func wire(_ d: PostDecoS109) -> [String: Any] {
        let c = clamped(d)
        var payload: [String: Any] = [:]
        switch c.kind {
        case .stamp(let s, let col): payload = ["id": s.rawValue, "color": col.rawValue]
        case .text(let t, let st, let col): payload = ["text": cleanText(t) ?? "", "style": st.rawValue, "color": col.rawValue]
        case .pen(let pts, let w, let col): payload = ["points": pts.flatMap { [Double(round3($0.x)), Double(round3($0.y))] }, "width": w, "color": col.rawValue]
        }
        return ["kind": c.kind.wireKind, "payload": payload, "x": (c.x * 1000).rounded() / 1000, "y": (c.y * 1000).rounded() / 1000,
                "scale": (c.scale * 100).rounded() / 100, "rot": c.rot.rounded()]
    }
}

/// 投稿ごとの デコ(フィードの 値の 上に、自分が 貼った / はがした 分を 重ねる)。フィードを 読みなおしたら 重ねは 捨てる
@MainActor @Observable
final class PostDecoStoreS109 {
    static let shared = PostDecoStoreS109()
    private(set) var overrides: [String: [PostDecoS109]] = [:]
    /// 貼った 人の 顔(uid → 絵)
    private(set) var faces: [String: UIImage] = [:]
    private var sample: Bool { PostSocialStoreV91.shared.sample }

    func list(_ shotID: String, seed: [PostDecoS109]) -> [PostDecoS109] { overrides[shotID] ?? seed }
    func feedRefreshed() { overrides = [:] }
    func face(_ uid: String, url: String?) async {
        guard faces[uid] == nil else { return }
        if let img = await InboxRulesS82.loadAvatar(uid: uid, url: url) { faces[uid] = img }
    }
    #if DEBUG
    func setFace(_ uid: String, _ img: UIImage?) { if let img { faces[uid] = img } }
    #endif

    enum Result: Equatable { case ok, gone, limited, full, failed }

    func send(_ shotID: String, pieces: [PostDecoS109], clientID: String, seed: [PostDecoS109]) async -> Result {
        guard !pieces.isEmpty else { return .ok }
        if sample {
            let me = UserDefaults.standard.string(forKey: "userName") ?? LTCopy.wordFriend
            overrides[shotID] = list(shotID, seed: seed) + pieces.map { var p = DecoRulesS109.clamped($0); p.authorName = me; return p }
            return .ok
        }
        struct R: Decodable { let decos: [PostDecoWireS109] }
        do {
            let body: [String: Any] = ["client_id": clientID, "decos": pieces.map(DecoRulesS109.wire)]
            let r = try await LattagAPI.send("POST", "/v1/shots/\(shotID)/decos", json: body, as: R.self)
            overrides[shotID] = r.decos.compactMap(DecoRulesS109.deco)
            return .ok
        } catch { return Self.result(error) }
    }

    func remove(_ shotID: String, _ d: PostDecoS109, seed: [PostDecoS109]) async -> Result {
        if !sample {
            do { _ = try await LattagAPI.call("DELETE", "/v1/shots/\(shotID)/decos/\(d.id)") } catch { return Self.result(error) }
        }
        overrides[shotID] = list(shotID, seed: seed).filter { $0.id != d.id }
        return .ok
    }

    static func result(_ error: Error) -> Result {
        switch (error as? LattagAPI.Failure)?.status {
        case 404: .gone
        case 409: .full
        case 429: .limited
        default: .failed
        }
    }

    // MARK: 見本(DEBUG ・ サーバーに 送らない)

    static func sample(_ shotID: String) -> [PostDecoS109] {
        [
            PostDecoS109(id: "\(shotID)-d1", kind: .stamp(.saiko, .pink), x: 0.72, y: 0.2, scale: 1, rot: 7, authorID: "aya", authorName: "あや", mine: false, canDelete: false),
            PostDecoS109(id: "\(shotID)-d2", kind: .stamp(.heart, .pink), x: 0.26, y: 0.62, scale: 0.8, rot: -9, authorID: "sora", authorName: "そら", mine: false, canDelete: false),
            PostDecoS109(id: "\(shotID)-d3", kind: .text("また行こ!", .pen, .sun), x: 0.4, y: 0.84, scale: 1.1, rot: -4, authorID: "sora", authorName: "そら", mine: false, canDelete: false),
            PostDecoS109(id: "\(shotID)-d4", kind: .stamp(.sparkle, .white), x: 0.84, y: 0.5, scale: 0.6, rot: 0, authorID: "me", authorName: "あなた", mine: true, canDelete: true),
            PostDecoS109(id: "\(shotID)-d5", kind: .pen([CGPoint(x: -0.12, y: 0.02), CGPoint(x: -0.06, y: -0.05), CGPoint(x: 0.02, y: -0.06), CGPoint(x: 0.1, y: -0.01), CGPoint(x: 0.12, y: 0.05)], width: 2, .lime),
                         x: 0.66, y: 0.66, scale: 1, rot: 0, authorID: "aya", authorName: "あや", mine: false, canDelete: false),
        ]
    }
}
