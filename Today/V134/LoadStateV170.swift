import SwiftUI
import UIKit
internal import Combine

// F-G-04:読みこみの 失敗と 空を 分ける ・ 電波なしを Home の 上に 出す。
// ・失敗(nil)は「まだありません」と 言わない。前に 読めた 分を のこして 上に 小さく「読みこめませんでした」［もう一度］
// ・電波なしは Home の いちばん 上に「オフライン・〇時〇分の分」(VoiceOver にも 1回 読む)。もどったら 自動で 取りなおす
enum LoadStateRulesV170 {
    static let failedTitle = "読みこめませんでした"
    static let retry = "もう一度"

    /// 失敗した 時は 前に 読めた 分を のこす(空で 上書きしない)。失敗の しるしは failed
    static func merge<T: Equatable>(previous: T?, result: T?) -> (value: T?, failed: Bool) {
        if let result { return (result, false) }
        return (previous, true)
    }

    /// 空の 案内(「まだ通知はありません」など)を 出して よいか:読めて、しかも 本当に 空の 時だけ
    static func showsEmpty(isEmpty: Bool, failed: Bool) -> Bool { isEmpty && !failed }

    /// Home の 上の「読みこめませんでした」:サーバーを 使う 版で、さいごの 読みこみが 失敗し、しかも 電波は ある 時(電波なしは 帯で 知らせる)
    static func showsFeedFailure(isAPI: Bool, failed: Bool, offline: Bool) -> Bool { isAPI && failed && !offline }

    /// 「オフライン・12時05分の分」。時刻は 画面の 中身を 最後に 読めた 時刻(FriendFeedStore.lastUpdated)。分からなければ「オフライン」だけ
    static func offlineLine(asOf: Date?, calendar: Calendar = .current) -> String {
        guard let asOf else { return "オフライン" }
        let c = calendar.dateComponents([.hour, .minute], from: asOf)
        return "オフライン・\(c.hour ?? 0)時\(String(format: "%02d", c.minute ?? 0))分の分"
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

/// Home の いちばん 上の 小さな 帯「オフライン・〇時〇分の分」
struct OfflineBandV170: View {
    /// 画面の 中身を 最後に 読めた 時刻
    let asOf: Date?
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "wifi.slash").font(.system(size: 12, weight: .bold))
            Text(LoadStateRulesV170.offlineLine(asOf: asOf)).font(LTFont.ui(13, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(LTColor.ink2)
        .padding(.horizontal, 14).frame(height: 30)
        .background(LTColor.surface2, in: Capsule())
        .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 0.8))
        .frame(maxWidth: .infinity).padding(.vertical, 6)
        .background(LTColor.bg)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.offlineBand")
    }
}

/// 一覧の 上の 小さな「読みこめませんでした」［もう一度］(前に 読めた 分は その 下に のこす)
struct LoadFailedBarV170: View {
    var onRetry: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 14, weight: .bold)).foregroundStyle(LTColor.ink2)
            Text(LoadStateRulesV170.failedTitle).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Button { LTHaptics.play(.tap); onRetry() } label: {
                Text(LoadStateRulesV170.retry).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .padding(.horizontal, 14).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(.leading, 14).padding(.trailing, 2)
        .background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("loadFailedBar")
    }
}
