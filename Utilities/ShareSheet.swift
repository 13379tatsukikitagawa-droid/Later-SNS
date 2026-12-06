import SwiftUI
import UIKit
import LinkPresentation

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    var applicationActivities: [UIActivity]? = nil
    /// 共有が完了した(true)/キャンセルされた(false)いずれの場合でも呼ばれる。
    /// 呼び出し側はここで画面を閉じる(dismiss)想定。
    var onCompletion: ((Bool) -> Void)? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: applicationActivities)
        if let onCompletion {
            controller.completionWithItemsHandler = { _, completed, _, _ in
                onCompletion(completed)
            }
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

enum LinkInviteGenerator {
    static func profileInviteURL(for id: UUID, code: String? = nil) -> URL {
        if let code, !code.isEmpty {
            return URL(string: "https://later.app/i/\(code)")!
        } else {
            return URL(string: "https://later.app/user/\(id.uuidString)")!
        }
    }
}

// MARK: - 共有の 中身(v111 §2 ・ Friend と Trip で 1つ)

/// 共有シートに 渡す 物。送る 中身は 文と URL のまま、共有シートの 左上の 絵だけ Lattag の アイコン(Assets の `AppIconShare` ・ 1024px ・ 角丸は iOS が つける)に する。
final class LattagShareItem: NSObject, UIActivityItemSource {
    let text: String
    let title: String
    let url: URL?
    /// F-D-03(決まり5):すぐ友だちに なる リンクの 文(text)は メッセージ・LINE・AirDrop・コピーにだけ。
    /// ほかの 行き先(SNS など)には この 申請の リンクの 文を わたす。nil = 行き先で 分けない(Trip・古い 版)
    let storyText: String?

    init(text: String, title: String, url: URL? = nil, storyText: String? = nil) {
        self.text = text
        self.title = title
        self.url = url ?? Self.firstURL(in: text)
        self.storyText = storyText
    }

    /// 友だちの 招待(API):行き先で direct / story の リンクを 分ける。題は v164 の「{名前}から Lattag の招待」
    static func friendInvite(name: String, direct: URL, story: URL) -> LattagShareItem {
        LattagShareItem(text: ShareCardRulesV164.friendText(name: name, link: direct), title: name.isEmpty ? "Lattag の招待" : ShareCardRulesV164.friendTitle(name: name),
                        url: direct, storyText: ShareCardRulesV164.friendText(name: name, link: story))
    }

    /// 行き先ごとの 文(テストでも 使う)
    func text(for activityType: UIActivity.ActivityType?) -> String {
        guard let storyText else { return text }
        return ShareTargetRulesV170.isDirect(activityType) ? text : storyText
    }

    /// 友だち(CloudKit の 古い 道):題は friendInvite と 同じ v164 の「{名前}から Lattag の招待」(Friend の 字は 使わない)
    static func friend(text: String, name: String) -> LattagShareItem {
        LattagShareItem(text: text, title: name.isEmpty ? "Lattag の招待" : ShareCardRulesV164.friendTitle(name: name))
    }

    /// Trip:「『修学旅行』の Trip に 招待」
    static func trip(text: String, groupName: String) -> LattagShareItem {
        LattagShareItem(text: text, title: "『\(groupName)』の Trip に 招待")
    }

    static func firstURL(in text: String) -> URL? {
        guard let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let r = NSRange(text.startIndex..., in: text)
        return d.firstMatch(in: text, options: [], range: r)?.url
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { text }

    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { text(for: activityType) }

    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String { title }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.originalURL = url
        metadata.url = url
        if let icon = UIImage(named: "AppIconShare") {
            metadata.iconProvider = NSItemProvider(object: icon)
            metadata.imageProvider = NSItemProvider(object: icon)
        }
        return metadata
    }
}
