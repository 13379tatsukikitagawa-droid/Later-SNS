import Foundation
import Testing
@testable import Later_再度

/// 段階33:いつも 空だった「昨日の 世界の ことば」(WorldWordsStore)を 消す。
/// 書いて いたのは Mondo(v110 で なくした)だけで、仕様(v143 の #設定 = 感情 / 場面 / 時間や 場所 の 3段)にも
/// 自分 ・ 友だちの 実データから 出す 決まりは ない。候補は 決まった ことばの 表 だけに する。
@MainActor
struct Stage33WorldWordsTests {
    @Test("#設定の 3段は 感情 / 場面 / 時間や 場所 の 表 だけで できて いる(よその ことばを まぜない)")
    func threeRowsComeOnlyFromTheTables() {
        let rows = TagWords.threeRows(shuffle: { $0 })
        #expect(rows.count == 3)
        let tables = [TagWords.feelings, TagWords.scenes, TagWords.whenWhere]
        for (row, table) in zip(rows, tables) {
            #expect(Set(row).isSubset(of: Set(table.map(TagRules.clean))))
        }
        let flat = rows.flatMap { $0 }
        #expect(Set(flat).count == flat.count)
        #expect(Set(TagWords.feelings).isSubset(of: Set(rows[0])))    // 1段目は 感情の ことばが ぜんぶ 出る
    }

    @Test("いま人気の 2列も 表 だけ")
    func twoRowsComeOnlyFromTheTables() {
        let rows = TagWords.rows(shuffle: { $0 })
        #expect(Set(rows.first) == Set(TagWords.row1))
        #expect(Set(rows.second) == Set(TagWords.row2).subtracting(TagWords.row1))
    }

    @Test("Home の 区画に「ことば」は もう ない")
    func homeHasNoWordsSection() {
        #expect(!HomeV17Section.allCases.map(\.rawValue).contains("words"))
        let shot = Date()
        for state in [HomeState.first, .dawn, .night, .rest, .deciding(shotAt: shot), .ready(shotAt: shot), .opened(shotAt: shot)] {
            #expect(HomeV17Rules.order(state).first == .film)
        }
    }

    @Test("WorldWordsStore ・ MondoWindow を どこからも 読まない(退会時の Mondo の 取り下げは のこる)")
    func noWorldWordsLeft() throws {
        guard Stage03aSource.available else { return }
        var found: [String] = []
        for file in Stage03aSource.swiftFiles() {
            for line in file.lines where !Stage03aSource.isCommentLine(line) {
                let code = Stage03aSource.codePart(line)
                if code.contains("WorldWordsStore") || code.contains("MondoWindow") || code.contains("worldWords") {
                    found.append(file.path)
                }
            }
        }
        #expect(found.isEmpty, "\(found)")
        let mondo = try #require(try? String(contentsOf: Stage03aSource.root.appendingPathComponent("Today/MondoModel.swift"), encoding: .utf8))
        #expect(mondo.contains("enum MondoIdentity"))
        #expect(mondo.contains("enum MondoLocalStore"))
        let deletion = try #require(try? String(contentsOf: Stage03aSource.root.appendingPathComponent("CloudKit/AccountDeletionService.swift"), encoding: .utf8))
        #expect(deletion.contains("MondoService.shared.withdrawAll()"))
    }
}
