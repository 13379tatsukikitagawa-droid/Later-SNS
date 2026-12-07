import SwiftUI
import Testing
@testable import Later_再度

/// 見た目の確認用:Homeのグループの列・招待カード・QR(LATER_SNAPSHOT_DIR が設定されている時だけ)
@MainActor
struct GroupSnapshotTests {
    private var dir: URL? { ProcessInfo.processInfo.environment["LATER_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) } }

    private func write<V: View>(_ view: V, size: CGSize, name: String) throws {
        guard let dir else { return }
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).background(Color.black).environment(\.colorScheme, .dark))
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try #require(image.pngData()).write(to: dir.appendingPathComponent("\(name).png"))
    }

    @Test(arguments: [4, 10])
    func addSheet(_ count: Int) throws {
        let view = GroupAddSheet(groupCount: count, onJoin: {}, onCreate: {})
            .background(Color(hex: "1C1C1E"))
            .frame(maxHeight: .infinity, alignment: .top)
        try write(view, size: CGSize(width: 390, height: 300), name: "group_add_sheet_\(count)")
        try write(view.environment(\.dynamicTypeSize, .accessibility1), size: CGSize(width: 390, height: 420), name: "group_add_sheet_\(count)_ax1")
    }

    @Test func qr() throws {
        let group = LaterGroup(name: "京都")
        let view = InviteQROverlay(group: group, url: InviteConfig.joinLink(shareURL: URL(string: "https://www.icloud.com/share/0abcDEF123#Later")!), auraIndex: 1, memberCount: 4, onClose: {})
        try write(view, size: CGSize(width: 390, height: 844), name: "invite_qr")
    }
}
