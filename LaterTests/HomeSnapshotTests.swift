import SwiftUI
import Testing
@testable import Later_再度

/// 見た目の確認用:現像シートを 画像に 書き出す(LATER_SNAPSHOT_DIR が設定されている時だけ)。F-Z-20:古い Home の 書き出しは 消した。
/// 実行例:TEST_RUNNER_LATER_SNAPSHOT_DIR=/tmp/snaps xcodebuild test -only-testing:LaterTests ...
@MainActor
struct HomeSnapshotTests {
    static var outputDirectory: URL? {
        ProcessInfo.processInfo.environment["LATER_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) }
    }

    static func date(_ dayOffset: Int, _ hour: Int, _ minute: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: Date()))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    @Test(arguments: [false, true])
    func renderDevelopSheet(_ developed: Bool) throws {
        guard let dir = Self.outputDirectory else { return }
        let captured = developed ? Self.date(-1, 9, 8) : Self.date(0, 9, 8)
        let view = DevelopSheet(capturedAt: captured, isDeveloped: developed, now: developed ? Self.date(0, 9, 30) : Self.date(0, 16, 50),
                                texture: nil, haptics: ExposureHaptics(), playsEntrance: false)
            .frame(width: 390, height: 744)
            .background(LinearGradient(colors: [Color(hex: "1B1B1F"), Color(hex: "0C0C0E")], startPoint: .top, endPoint: .bottom))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try #require(image.pngData()).write(to: dir.appendingPathComponent("develop_sheet_\(developed ? "ready" : "developing").png"))
    }
}
