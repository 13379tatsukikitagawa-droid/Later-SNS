import SwiftUI
import UIKit
internal import Combine

// F-G-04:読みこみの 失敗と 空を 分ける ・ 電波なしを Home の 上に 出す。
// ・失敗(nil)は「まだありません」と 言わない。前に 読めた 分を のこして 上に 小さく「読みこめませんでした」［もう一度］
// ・電波なしは Home の いちばん 上に「オフライン・〇時〇分の分」(VoiceOver にも 1回 読む)。もどったら 自動で 取りなおす
enum LoadStateRulesV170 {
    static let failedTitle = String(localized: "読みこめませんでした")
    static let retry = String(localized: "もう一度")

    /// 失敗した 時は 前に 読めた 分を のこす(空で 上書きしない)。失敗の しるしは failed
    static func merge<T: Equatable>(previous: T?, result: T?) -> (value: T?, failed: Bool) {
        if let result { return (result, false) }
        return (previous, true)
    }

    /// 空の 案内(「まだ通知はありません」など)を 出して よいか:読めて、しかも 本当に 空の 時だけ
    static func showsEmpty(isEmpty: Bool, failed: Bool) -> Bool { isEmpty && !failed }

    /// Home の 上の「読みこめませんでした」:サーバーを 使う 版で、さいごの 読みこみが 失敗し、しかも 電波は ある 時(電波なしは 帯で 知らせる)
    static func showsFeedFailure(isAPI: Bool, failed: Bool, offline: Bool) -> Bool { isAPI && failed && !offline }

    /// 「オフライン・12:05時点」。時刻は 画面の 中身を 最後に 読めた 時刻(FriendFeedStore.lastUpdated)。分からなければ「オフライン」だけ
    static func offlineLine(asOf: Date?, calendar: Calendar = .current) -> String {
        guard let asOf else { return String(localized: "オフライン") }
        let c = calendar.dateComponents([.hour, .minute], from: asOf)
        return String(localized: "オフライン・\(c.hour ?? 0):\(String(format: "%02d", c.minute ?? 0))時点")
    }
}

/// 電波の 状態(画面用)。ConnectivityMonitor の 知らせを main で 受ける。オフラインに なった 時に VoiceOver で 1回 読む
@MainActor
final class OfflineStateV170: ObservableObject {
    static let shared = OfflineStateV170()
    @Published private(set) var offline = !ConnectivityMonitor.shared.isOnline
    private var token: NSObjectProtocol?

    private init() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugOffline") { offline = true }   // 見本どり 用(-debugOffline YES)
        #endif
        token = NotificationCenter.default.addObserver(forName: ConnectivityMonitor.changed, object: nil, queue: .main) { [weak self] n in
            let online = n.userInfo?["online"] as? Bool ?? true
            MainActor.assumeIsolated { self?.update(online: online) }
        }
    }

    private func update(online: Bool) {
        guard offline == online else { return }        // 変わった 時だけ
        offline = !online
        if !online { UIAccessibility.post(notification: .announcement, argument: LoadStateRulesV170.offlineLine(asOf: FriendFeedStore.shared.lastUpdated)) }   // 1回だけ 読む
    }

}

/// Home の 上の バーの すぐ 下に 重ねる 小さな 札「オフライン・〇時〇分の分」。
/// 段階55:レイアウトに 入れない(バーと 中身を 動かさない)ので、横いっぱいの 黒い 地は 持たない
struct OfflineBandV170: View {
    /// 画面の 中身を 最後に 読めた 時刻
    let asOf: Date?
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "wifi.slash").font(LTFont.fixed(12, weight: .bold))
            Text(LoadStateRulesV170.offlineLine(asOf: asOf)).font(LTFont.ui(13, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(LTColor.ink)
        .padding(.horizontal, 14).frame(minHeight: 30)
        .background(LTColor.surface3, in: Capsule())
        .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 0.8))
        .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.offlineBand")
    }
}

/// 一覧の 上の 小さな「読みこめませんでした」［もう一度］。段階53:部品は DesignSystem/LTStates.swift の LTErrorRow(見た目は 同じ)
typealias LoadFailedBarV170 = LTErrorRow
