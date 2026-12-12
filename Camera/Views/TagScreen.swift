// TagScreen.swift
// タグの 決まりと 部品(画面は TagScreenV134)。白と黒(と その間の灰)だけ。カラフルな色は使わない。
// - ことばは TagWords ・ 決まりは TagRules(3つまで)・ その日の下書きは TagDraft(UserDefaults・日ごと)
// - 場所は自動(市区町村だけ。緯度経度は持たない・保存しない)・ えらびかたは PlaceChoiceV143
// - 撮影画面へ ひろがる カードの コピー(TagCardFace)と 背景(TagScreenBackground)は CaptureFlow が 使う
// 段階60:前の タグ画面(struct TagScreen ・ v22 H)は テストからしか 呼ばれて いなかったので 消した

import SwiftUI
import CoreLocation
internal import Combine

// MARK: - 言葉のデータ(感情19こ+場面6こ。感情が8割弱)

enum TagDictionary {
    static let emotions = [
        String(localized: "ねむい"), String(localized: "わくわく"), String(localized: "ほっとした"), String(localized: "ぼんやり"), String(localized: "がんばった"), String(localized: "しあわせ"),
        String(localized: "だるい"), String(localized: "そわそわ"), String(localized: "さみしい"), String(localized: "むねがいっぱい"), String(localized: "ごきげん"), String(localized: "もやもや"),
        String(localized: "たのしい"), String(localized: "おだやか"), String(localized: "きんちょう"), String(localized: "めんどう"), String(localized: "ふわふわ"), String(localized: "じーん"), String(localized: "ときめき")
    ]
    /// 場面ことば(5〜6こ。増やしすぎない)
    static let scenes = [String(localized: "朝"), String(localized: "散歩"), String(localized: "コーヒー"), String(localized: "電車"), String(localized: "ごはん"), String(localized: "夕方")]

    static var all: [String] { emotions + scenes }

    /// テープに出す文字。場面ことばだけ「#」をつける(タグの値には # を入れない)
    static func display(_ word: String) -> String {
        (scenes.contains(word) || TagWords.all.contains(word)) ? "#" + word : word
    }
}

// MARK: - L-3:いま人気の ことば(2列。あとで サーバーから 配れるよう、ここだけに まとめる)

/// いまの言葉と、ギャルっぽい言葉が中心。人を 傷つける ことば(悪口・見た目いじり・差別)は 入れない
/// (「きもい」ではなく「きもかわ」のように、やさしい形にする)。値には「#」を入れない(表示で つける)
enum TagWords {
    static let row1 = [
        String(localized: "エモい"), String(localized: "空"), String(localized: "ぴえん"), String(localized: "優勝"), String(localized: "散歩"), String(localized: "雨の日"), String(localized: "きもかわ"), String(localized: "夕焼け"), String(localized: "やばい"),
        String(localized: "放課後"), String(localized: "ごはん"), String(localized: "ねむい"), String(localized: "部活"), String(localized: "帰り道"), String(localized: "コーヒー"), String(localized: "テスト前"), String(localized: "いい匂い"),
    ]
    static let row2 = [
        String(localized: "チル"), String(localized: "尊い"), String(localized: "ガチ"), String(localized: "推ししか勝たん"), String(localized: "しんどい"), String(localized: "映え"), String(localized: "あざとい"), String(localized: "草"), String(localized: "まじむり"),
        String(localized: "ちょうどいい"), String(localized: "神"), String(localized: "わかる"), String(localized: "ウケる"), String(localized: "沼"), String(localized: "いとおかし"), String(localized: "ハピ"), String(localized: "ばえ"),
    ]
    static var all: Set<String> { Set(row1 + row2) }

    // v143:#設定の 3段(感情の ことば / 場面 / 時間や 場所)。値に「#」は 入れない・10文字まで
    static let feelings = [
        String(localized: "エモい"), String(localized: "しあわせ"), String(localized: "ぴえん"), String(localized: "最高"), String(localized: "つかれた"), String(localized: "ねむい"), String(localized: "わくわく"), String(localized: "ほっとした"), String(localized: "ぼんやり"), String(localized: "がんばった"),
        String(localized: "チル"), String(localized: "尊い"), String(localized: "しんどい"), String(localized: "ごきげん"), String(localized: "そわそわ"), String(localized: "おだやか"), String(localized: "ときめき"), String(localized: "じーん"),
    ]
    static let scenes = [
        String(localized: "帰り道"), String(localized: "放課後"), String(localized: "雨上がり"), String(localized: "電車"), String(localized: "教室"), String(localized: "コンビニ"), String(localized: "バイト"), String(localized: "推し活"), String(localized: "部活"), String(localized: "ごはん"), String(localized: "コーヒー"),
        String(localized: "散歩"), String(localized: "テスト前"), String(localized: "ライブ"), String(localized: "ひとり時間"), String(localized: "おやつ"),
    ]
    static let whenWhere = [
        String(localized: "朝"), String(localized: "昼休み"), String(localized: "夕方"), String(localized: "夜"), String(localized: "深夜"), String(localized: "週末"), String(localized: "休みの日"), String(localized: "海"), String(localized: "公園"), String(localized: "駅"), String(localized: "家"), String(localized: "カフェ"), String(localized: "学校"), String(localized: "屋上"), String(localized: "雨の日"), String(localized: "夕焼け"),
    ]

    /// 3段を つくる(v143:感情の ことば / 場面 / 時間や 場所)。毎回 少し ならびを かえる。
    /// 同じ ことばは 段を またいで 重ねない
    static func threeRows(shuffle: ([String]) -> [String] = { $0.shuffled() }) -> [[String]] {
        var seen = Set<String>()
        func unique(_ words: [String]) -> [String] {
            words.compactMap { word in
                let clean = TagRules.clean(word)
                guard !clean.isEmpty, !seen.contains(clean) else { return nil }
                seen.insert(clean)
                return clean
            }
        }
        let first = shuffle(unique(feelings))
        return [first, shuffle(unique(scenes)), shuffle(unique(whenWhere))]
    }

    /// 2列を つくる。毎回 少し ならびを かえる(いつも 同じ ことばが 先頭に ならない)。
    /// 同じものは 1回だけ・両方の列で 重ねない
    static func rows(shuffle: ([String]) -> [String] = { $0.shuffled() }) -> (first: [String], second: [String]) {
        var seen = Set<String>()
        func unique(_ words: [String]) -> [String] {
            words.compactMap { word in
                let clean = TagRules.clean(word)
                guard !clean.isEmpty, !seen.contains(clean) else { return nil }
                seen.insert(clean)
                return clean
            }
        }
        let first = shuffle(unique(row1))
        let second = shuffle(unique(row2))
        return (first, second)
    }
}

// MARK: - ルール

enum TagRules {
    /// 選べるタグの数(場所は別に自動で1つ)。v135〜:3つまで(v133 の「2つまで」は古い)
    static let maxCount = 3
    /// v143:10文字まで
    static let maxLength = 10

    /// 全角→半角(NFKC)・#/＃ を消す・空白を消す・10文字まで(打ったそばから直す)
    static func clean(_ raw: String) -> String {
        let normalized = raw.precomposedStringWithCompatibilityMapping
        let kept = normalized.unicodeScalars.filter { scalar in
            !(scalar == "#" || scalar == "＃" || CharacterSet.whitespacesAndNewlines.contains(scalar))
        }
        return String(String(String.UnicodeScalarView(kept)).prefix(maxLength))
    }

    /// 追加してよいか(からは追加しない・同じものは追加しない・上限まで)
    static func canAdd(_ tag: String, to tags: [String]) -> Bool {
        !tag.isEmpty && !tags.contains(tag) && tags.count < maxCount
    }

    enum AddResult: Equatable { case added, alreadyThere, full, empty }

    /// 足す。同じタグが もう ある 時は、その シールを ゆらして 知らせるだけ(.alreadyThere・コツ)。
    /// 4つ目は .full(できない:トン、トン + 欄が 横に ゆれる)。空は .empty(できない)
    static func add(_ raw: String, to tags: inout [String]) -> AddResult {
        let word = clean(raw)
        guard !word.isEmpty else { return .empty }
        if tags.contains(word) { return .alreadyThere }
        guard tags.count < maxCount else { return .full }
        tags.append(word)
        return .added
    }
}

// MARK: - その日の下書き(端末の中だけ)

enum TagDraft {
    private static var key: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return "later.tagDraft." + formatter.string(from: Date())
    }

    static func load() -> [String] {
        Array((UserDefaults.standard.stringArray(forKey: key) ?? []).prefix(TagRules.maxCount))
    }

    static func save(_ tags: [String]) {
        UserDefaults.standard.set(tags, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}


// MARK: - 場所(市区町村だけ)

/// 現在地から市区町村の名前だけを取る。緯度経度は、どこにも保存しない(ここでも持ちつづけない)。
/// 許可がない・取れないときは nil のまま(止めない・エラーも出さない)。
final class CapturePlaceProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// いまいる 市区町村(例:目黒区)と、もっと 大まかな 地域(例:東京都)。緯度経度は 持たない
    @Published private(set) var cityName: String?
    @Published private(set) var areaName: String?
    /// 段階64:位置の 許可(場所の シートで「位置情報をつかう」/ 設定へ /「もう一度さがす」を 出し分ける)
    @Published private(set) var access: PlaceAccessS64 = .notAsked
    /// v143:写真に つける 場所の えらびかた(いつもの 設定。端末の 中だけ)
    @Published var choice: PlaceChoiceV143 = PlaceChoiceStore.load() { didSet { PlaceChoiceStore.save(choice) } }
    /// 写真に つける 場所の 名前(えらびかたに 合わせる)。つけない 時は nil
    var placeName: String? {
        switch choice {
        case .city: return cityName
        case .region: return areaName
        case .words(let text): return text.isEmpty ? nil : text
        case .none: return nil
        }
    }

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var requested = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        access = PlaceAccessS64(manager.authorizationStatus)
    }

    /// 段階64:場所の シートから(タグ画面の 📍 は 位置が とれなくても ひらく)。まだ 聞いて いない → 許可の ダイアログ ・
    /// 許可 あり(圏外 ・ まだ とれて いない)→ もう一度 さがす。ことわった 人は シートの ボタンで 設定へ(ここでは 何も しない)
    func askAgain() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    func request() {
        guard !requested else { return }
        requested = true
        #if DEBUG
        if UserDefaults.standard.string(forKey: "debugRoute") != nil { return }      // 画面の 確認中は 許可ダイアログを 出さない(DEBUG だけ)
        #endif
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        let access = PlaceAccessS64(status)
        Task { @MainActor [weak self] in if self?.access != access { self?.access = access } }
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        manager.requestLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor [weak self] in
            // v144 F1-5:日本語の 端末では 日本語で(「目黒区」)。英語の 端末では 英語。区・市・町・村までで、都道府県は 出さない
            let locale = LTLang.locale
            self?.geocoder.reverseGeocodeLocation(location, preferredLocale: locale) { placemarks, error in
                guard error == nil, let placemark = placemarks?.first else { return }
                let name = CapturePlaceNaming.cityName(locality: placemark.locality, subLocality: placemark.subLocality,
                                                       subAdministrativeArea: placemark.subAdministrativeArea, administrativeArea: placemark.administrativeArea)
                let area = placemark.administrativeArea
                Task { @MainActor [weak self] in self?.cityName = name; self?.areaName = area }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    #if DEBUG
    /// S107:場所の シートの 見本どり だけ
    func debugSet(city: String?, area: String?, access: PlaceAccessS64) { cityName = city; areaName = area; self.access = access }
    #endif
}

/// 段階64:位置の 許可(場所の シートの ボタンを 出し分ける)
nonisolated enum PlaceAccessS64: Equatable, Sendable {
    /// まだ 聞いて いない → 許可の ダイアログ
    case notAsked
    /// ことわった ・ 使えない → 設定で オンに する
    case denied
    /// 許可 あり(とれない 時は 圏外 など → もう一度 さがす)
    case allowed

    init(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .authorizedWhenInUse, .authorizedAlways: self = .allowed
        default: self = .denied
        }
    }
}

// MARK: - 白と黒の部品(タグ画面と、撮影画面へ ひろがる カードのコピーで使う)

/// 背景:#0B0B0D に、上だけ ごく うすく #202023
struct TagScreenBackground: View {
    var body: some View {
        ZStack {
            Color(hex: "0B0B0D")
            RadialGradient(colors: [Color(hex: "202023"), Color(hex: "0B0B0D").opacity(0)], center: .top, startRadius: 0, endRadius: 420)
                .scaleEffect(x: 1.8, y: 1, anchor: .top)
        }
    }
}

/// ガラスのカードの地(白 6% ・ 白 14% の細いふち ・ 細かい ノイズ)
struct TagGlassCardBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        ZStack {
            shape.fill(.white.opacity(0.06))
            TagNoise().opacity(0.07).clipShape(shape)
            shape.strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
        .background(.ultraThinMaterial.opacity(0.4), in: shape)
        .allowsHitTesting(false)
    }
}

/// こまかい 白の つぶ(固定の たね)
private struct TagNoise: View {
    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: 9)
            var path = Path()
            let count = Int(size.width * size.height / 30)
            for _ in 0..<count {
                let x = Double(rng.next() % 10_000) / 10_000 * size.width
                let y = Double(rng.next() % 10_000) / 10_000 * size.height
                path.addRect(CGRect(x: x, y: y, width: 1, height: 1))
            }
            ctx.fill(path, with: .color(.white))
        }
    }
}

/// タグの まる(白=黒い字 / 黒=白い字・白いふち / ガラス=流れる ことば / 場所=うすい白)
struct TagGlassChip: View {
    enum Style { case white, black, glass, place }
    let text: String
    let style: Style
    var large = false
    /// 高さを 決めるとき(流れる列が 低いとき)。nil なら いつもの高さ
    var height: CGFloat? = nil

    var body: some View {
        HStack(spacing: 4) {
            if style == .place {
                Image(systemName: "mappin").font(.system(size: 10, weight: .bold))
            }
            Text(text).lineLimit(1)
        }
        .font(.system(size: large ? 16 : (style == .place ? 12 : 12.5), weight: .heavy))
        .foregroundStyle(style == .white ? Color(hex: "111111") : .white)
        .padding(.horizontal, large ? 20 : (style == .place ? 9 : 10))
        .frame(height: height ?? (large ? 44 : 30))
        .background {
            switch style {
            case .white: Capsule().fill(Color(hex: "F4F4F6"))
            case .black: Capsule().fill(Color(hex: "141416")).overlay(Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 1.3))
            case .glass: Capsule().fill(.white.opacity(0.1)).overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))   // 段階49:見本の ふちが 見える 黒い まる
            case .place: Capsule().fill(.white.opacity(0.12))
            }
        }
        .fixedSize()
    }
}

/// カードの上の 1行:場所(自動)+ えらんだタグ(白と黒を 交互)
struct TagChipRow: View {
    let place: String?
    let tags: [String]
    var hidden: Set<String> = []
    var onTapTag: ((String) -> Void)?

    var body: some View {
        HStack(spacing: 5) {
            if let place {
                TagGlassChip(text: place, style: .place)
                    .accessibilityLabel("場所\(place)")
            }
            ForEach(Array(tags.enumerated()), id: \.element) { index, tag in
                TagGlassChip(text: TagDictionary.display(tag), style: index % 2 == 0 ? .white : .black)
                    .opacity(hidden.contains(tag) ? 0 : 1)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .ltOnTap(haptic: onTapTag == nil ? nil : .select) { onTapTag?(tag) }
                    .accessibilityLabel("\(tag)。タップではずす")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .frame(height: 30)
    }
}

/// 撮影画面へ ひろがる カードのコピー(中身は 見た目だけ)
struct TagCardFace: View {
    let place: String?
    let tags: [String]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: "0B0B0D")
            TagGlassCardBackground()
            TagChipRow(place: place, tags: tags)
                .padding(.horizontal, 18)
                .padding(.top, 14)
        }
    }
}


// MARK: - v143:場所の えらびかた(#設定の 右上「📍」)

/// 写真に つける 場所。いつもの 設定として 端末の 中に 残す(CloudKit も Worker も 変えない)
enum PlaceChoiceV143: Equatable {
    case city            // いまいる 区・市・町・村
    case region          // もっと 大まかに(都道府県)
    case words(String)   // ことばで 書く(地図には 出ない)
    case none            // 場所を つけない
}

enum PlaceChoiceStore {
    private static let key = "capturePlaceChoice.v143"
    static let maxWordsLength = 14

    static func load() -> PlaceChoiceV143 { decode(UserDefaults.standard.string(forKey: key)) }
    static func save(_ c: PlaceChoiceV143) { UserDefaults.standard.set(encode(c), forKey: key) }

    static func encode(_ c: PlaceChoiceV143) -> String {
        switch c {
        case .city: return "city"
        case .region: return "region"
        case .none: return "none"
        case .words(let t): return "words:" + t
        }
    }

    static func decode(_ raw: String?) -> PlaceChoiceV143 {
        guard let raw else { return .city }
        switch raw {
        case "city": return .city
        case "region": return .region
        case "none": return .none
        default:
            if raw.hasPrefix("words:") { return .words(clean(String(raw.dropFirst(6)))) }
            return .city
        }
    }

    /// 前後の 空白を 取り、14文字まで
    static func clean(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxWordsLength))
    }
}


/// 写真に つける 市区町村の 名前の えらびかた。英語の 端末では 東京の 区が 「Tokyo」(都道府県と 同じ)で 返る ことが ある ので、
/// 都道府県と 同じ 名前の 時は つぎの 候補(市町村 → 地区)を 使う
enum CapturePlaceNaming {
    static func cityName(locality: String?, subLocality: String?, subAdministrativeArea: String?, administrativeArea: String?) -> String? {
        let candidates = [locality, subAdministrativeArea, subLocality].compactMap { $0 }.filter { !$0.isEmpty }
        if let ok = candidates.first(where: { $0 != administrativeArea }) { return ok }
        return candidates.first
    }
}
