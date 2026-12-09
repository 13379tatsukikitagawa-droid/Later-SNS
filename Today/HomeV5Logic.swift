import CoreGraphics
import Foundation

// F-Z-20 の のこり:Home v5 の 画面は 消した。のこりは 今の 画面が 使う きまりだけ。
// Home v5(撮影後の Home:MONDO / GROUP の2画面)の、見た目に依存しない決めごと。
// 配置・判定・順番・段階は、テストしやすいようにここへ集める。

// MARK: - どの状態で v5 を出すか

extension HomeState {
    /// 撮影後の Home(v5)を出す状態。撮った(ready)・昨日をひらいた(opened)・まだ撮れる(more)。
    /// それより前の状態(first / dawn / night / rest / deciding)の Home は、今回は触らない。
    var usesGroupHome: Bool {
        switch self {
        case .ready, .opened, .more: return true
        default: return false
        }
    }
}

// MARK: - 昨日の写真の解禁(GROUP)

/// モザイクの段階。L0 は 6×13、L1 は 11×24、L2 は 22×48(mosaicTiny そのまま)、L3 は本物の写真。
enum MosaicLevel: Int, CaseIterable, Comparable {
    case l0, l1, l2, l3

    static func < (a: MosaicLevel, b: MosaicLevel) -> Bool { a.rawValue < b.rawValue }

    /// ドットの数(横×縦)。L3 は写真なので nil
    var grid: (columns: Int, rows: Int)? {
        switch self {
        case .l0: return (6, 13)
        case .l1: return (11, 24)
        case .l2: return (22, 48)
        case .l3: return nil
        }
    }
}

/// 触覚の「長さ(ms)」のならび。偶数番目が鳴る長さ、奇数番目があき。新しい種類は増やさず、
/// 第8章の表の数字をそのまま持つ。
enum HomeHapticPattern {
    /// 画面をダブルタップで切りかえ:トトッ
    static let switchScreen = [10, 60, 16]
    /// 撮影画面をひらく:トトン
    static let openShoot = [16, 70, 26]
    /// 昨日の写真が1枚ひらく:ぱら…(モザイク4段)
    static let unlockTile = [8, 70, 10, 70, 14, 70, 24]
    /// グループの人が撮った:ぽっ
    static let groupShot = [10, 70, 6]
    /// 全画面のビューアをひらく:じわっと → トン
    static let openViewer = [4, 50, 8, 50, 14, 50, 26]
    /// 縦に1枚止まる:カチッ
    static let pageStop = [9]
    /// 地球をなぞる(約12°ごと):カチッ
    static let globeTick = [9]
    /// ごく軽く1回
    static let light = [10]

    /// 鳴らす位置(秒)と強さ。長さが長いほど、少し強い。
    static func pulses(_ pattern: [Int]) -> [(time: TimeInterval, intensity: Float)] {
        var result: [(TimeInterval, Float)] = []
        var cursor = 0
        for (index, ms) in pattern.enumerated() {
            if index.isMultiple(of: 2) {
                result.append((TimeInterval(cursor) / 1000, min(1, 0.25 + Float(ms) / 40)))
            }
            cursor += ms
        }
        return result
    }
}

// MARK: - 位置の共有

/// 位置の共有のモード。初期値はオフ。
enum GroupLocationMode: String, CaseIterable, Codable {
    case off
    /// 写真を撮った場所だけ、そのグループの人に見える
    case shotPlace
    /// いまの場所(おおまか)が見える
    case now

    var title: String {
        switch self {
        case .off: return String(localized: "オフ")
        case .shotPlace: return String(localized: "撮った場所")
        case .now: return String(localized: "いま")
        }
    }

    /// 選べるモード。「いま」は、方針が決まるまで出さない(LocationPolicy.nowModeEnabled)。
    static var available: [GroupLocationMode] {
        LocationPolicy.nowModeEnabled ? allCases : [.off, .shotPlace]
    }

    /// ボタンを押したときの次のモード(オフ → 撮った場所 → いま → オフ)
    func next(available: [GroupLocationMode] = GroupLocationMode.available) -> GroupLocationMode {
        guard let index = available.firstIndex(of: self) else { return available.first ?? .off }
        return available[(index + 1) % available.count]
    }
}

enum LocationPolicy {
    /// 丸める格子(度)。0.005° はおよそ500m
    static let gridStep = 0.005
    /// 「いま」モードを今回入れるか。10代の利用者が多い可能性があるため、確認が取れるまで入れない。
    static let nowModeEnabled = false
    /// 「いま」の更新が無いまま、ピンをうすくして消すまで(秒)
    static let staleAfter: TimeInterval = 60 * 60
    /// ピンをうすくし始める割合
    static func pinOpacity(updatedAt: Date, now: Date) -> Double {
        let age = now.timeIntervalSince(updatedAt)
        if age >= staleAfter { return 0 }
        if age <= staleAfter / 2 { return 1 }
        return 1 - (age - staleAfter / 2) / (staleAfter / 2)
    }
}

/// 緯度経度を、約500mの格子に丸める。正確な GPS は、どこにも保存・送信しない。
enum LocationRounding {
    /// 1つの値を格子に丸める(小数第3位まで)
    static func round(_ value: Double, step: Double = LocationPolicy.gridStep) -> Double {
        let snapped = (value / step).rounded() * step
        return (snapped * 1000).rounded() / 1000
    }

    static func cell(latitude: Double, longitude: Double) -> (latitude: Double, longitude: Double) {
        (round(latitude), round(longitude))
    }

    /// 2点の距離(km)。丸めた位置どうしで測る
    static func distanceKm(from a: (latitude: Double, longitude: Double), to b: (latitude: Double, longitude: Double)) -> Double {
        let radius = 6371.0
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let la1 = a.latitude * .pi / 180, la2 = b.latitude * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(la1) * cos(la2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, h.squareRoot()))
    }

    /// 「0.6 km」
    static func distanceText(_ km: Double) -> String {
        String(format: "%.1f km", km)
    }
}

// MARK: - はじめての説明

enum FirstGuide {
    /// 端末の中だけ(CloudKit には送らない)
    static let seenKey = "homeV5GuideSeen"

    /// 撮影後の Home をはじめて開いたとき、1回だけ出す。見たことがあれば出さない。他の画面が重なっている・もう出ている間も出さない。
    static func shouldShow(seen: Bool, isCovered: Bool, isAlreadyShowing: Bool = false) -> Bool {
        !seen && !isCovered && !isAlreadyShowing
    }
}

// MARK: - 撮影のあとの合図
