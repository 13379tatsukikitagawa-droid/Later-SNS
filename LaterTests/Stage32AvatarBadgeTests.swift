import Foundation
import Testing
@testable import Later_再度

/// 段階32:Home の 自分の アイコンの 白い 点(AvatarBadge)を まるごと 消した。
/// 点は「あずけた 1枚の 現像が 100% に なった」(古い 月と 現像の Home)の しるしで、
/// 消す 処理は 消えた ProfileImmersiveView に だけ あった。今の 上の バー(DESIGN_SPEC_final 8.6)に 点は ない。
/// 立てる だけで 見えない ・ 消えない 値を のこさない。
@MainActor
struct Stage32AvatarBadgeTests {
    @Test("点の 仕組み(AppStorage の キー ・ 引数 ・ 立てる 処理)は どの ソースにも のこって いない")
    func avatarBadgeIsGone() {
        guard Stage03aSource.available else { return }
        let words = ["AvatarBadge", "avatarBadge", "showsAvatarBadge", "reportDevelopFinishedIfNeeded", "developContent"]
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where !path.hasPrefix("LaterTests/") {
            for line in lines where words.contains(where: { line.contains($0) }) { hits.append(path) }
        }
        #expect(hits.isEmpty, "のこって いる: \(Set(hits).sorted())")
    }

    @Test("点の ためだけに あった 古い 現像カード(HomeDevelopCard)の ファイルと 登録も ない")
    func oldDevelopCardIsDeleted() throws {
        guard Stage03aSource.available else { return }
        let root = Stage03aSource.root
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("Today/HomeDevelopCard.swift").path))
        let project = try String(contentsOf: root.appendingPathComponent("Later 再度.xcodeproj/project.pbxproj"), encoding: .utf8)
        #expect(!project.contains("HomeDevelopCard.swift"))
    }

    @Test("Home の 入力に 点の 値は ない(アイコンは 写真か 名前の 1文字 だけ)")
    func homeInputHasNoBadge() {
        let mirror = Mirror(reflecting: HomeV64Input())
        let names = mirror.children.compactMap(\.label)
        #expect(names.contains("avatar"))
        #expect(!names.contains(where: { $0.lowercased().contains("badge") && $0.lowercased().contains("avatar") }))
    }
}
