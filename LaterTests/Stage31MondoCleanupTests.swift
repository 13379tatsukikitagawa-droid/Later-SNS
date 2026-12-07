import Foundation
import Testing
import UIKit
@testable import Later_再度

private enum Stage31Source {
    static func text(_ path: String) -> String? {
        guard Stage03aSource.available else { return nil }
        return try? String(contentsOf: Stage03aSource.root.appendingPathComponent(path), encoding: .utf8)
    }
}

/// 段階31:Mondo(v110 で なくした)の 使われない コードと、どこからも 開かない 画面を 消す。
/// 退会 ・ 削除の 時の 取り下げ(withdrawAll ・ MondoPhoto の 削除)は のこす。
@MainActor
struct Stage31MondoCleanupTests {
    @Test("退会の 時に 前に 出した Mondo の 写真(MondoPhoto)を 取り下げる 処理は のこって いる")
    func withdrawalOnAccountDeletionStays() {
        guard let deletion = Stage31Source.text("CloudKit/AccountDeletionService.swift"),
              let service = Stage31Source.text("Today/MondoService.swift"),
              let exposure = Stage31Source.text("Camera/Services/DailyExposure.swift") else { return }
        #expect(deletion.contains("await MondoService.shared.withdrawAll()"))
        #expect(deletion.contains("MondoService.isPublic = false"))
        #expect(service.contains("func withdrawAll() async"))
        #expect(service.contains("modifyRecords(saving: [], deleting: ids)"))
        #expect(service.contains("MondoLocalStore.removePublished(recordNames)"))
        #expect(service.contains("publicCloudDatabase"))
        // 自分の 写真を 消す 時も、その日に 出した 1枚を 取り下げる
        #expect(exposure.contains("MondoService.shared.withdraw(records)"))
        #expect(exposure.contains("MondoIdentity.recordName(mondoID: mondoID, dayKey: $0)"))
    }

    @Test("公開 ・ 取得 ・ 通報 ・ ブロック ・ 数の 置き場は もう ない")
    func deadMondoCodeIsGone() {
        guard let service = Stage31Source.text("Today/MondoService.swift"),
              let model = Stage31Source.text("Today/MondoModel.swift") else { return }
        for word in ["publishIfEnabled", "retryPending", "fetchDay", "WorldCountStore", "MondoImageCache", "func report(", "func block(", "thumbnail(for"] {
            #expect(!service.contains(word), "\(word)")
        }
        for word in ["MondoNotice", "MondoEntry", "MondoPlace", "MondoTags", "MondoConfig", "MondoPublishQueue", "mondoGate", "MondoImageSanitizer"] {
            #expect(!model.contains(word), "\(word)")
        }
    }

    @Test("どこからも 開かない 画面の ファイルは 消した")
    func unreachableScreensAreDeleted() {
        guard Stage03aSource.available else { return }
        for path in ["Today/V134/ContactFinderV143.swift", "Profile/Views/ProfileImmersiveView.swift",
                     "Profile/Views/ProfileDayViewer.swift", "Profile/Views/ProfileStarScene.swift", "Profile/Views/ProfileWeekDots.swift"] {
            #expect(!FileManager.default.fileExists(atPath: Stage03aSource.root.appendingPathComponent(path).path), "\(path)")
        }
        guard let pbx = Stage31Source.text("Later 再度.xcodeproj/project.pbxproj") else { return }
        for name in ["ContactFinderV143.swift", "ProfileImmersiveView.swift", "ProfileDayViewer.swift", "ProfileStarScene.swift", "ProfileWeekDots.swift"] {
            #expect(!pbx.contains(name), "\(name)")
        }
    }

    @Test("画面に 出る 文に Mondo は 0(のこりは 保存の キー ・ 前の リンクの 行き先 ・ ログ だけ)")
    func noMondoInShownStrings() throws {
        guard Stage03aSource.available else { return }
        // キー(UserDefaults ・ レコード名)・ 前の ウィジェット / リンクの 行き先 ・ DEBUG の ログ だけ
        let allowed: Set<String> = ["Today/MondoModel.swift", "Today/MondoService.swift", "App/Services/WidgetSnapshotWriter.swift"]
        var found: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() where !allowed.contains(path) {
            for line in lines where !Stage03aSource.isCommentLine(line) {
                for lit in CopyScan.literals(Stage03aSource.codePart(line)) where lit.range(of: "mondo", options: .caseInsensitive) != nil {
                    found.append("\(path): \(lit)")
                }
            }
        }
        #expect(found.isEmpty, "\(found.prefix(10))")
        let copy = try String(contentsOf: Stage03aSource.root.appendingPathComponent("lattag-server/src/copy.ja.json"), encoding: .utf8)
        #expect(copy.range(of: "mondo", options: .caseInsensitive) == nil)
        // きのうの ビューアの 範囲 ・ 空の 画面にも Mondo は ない
        for path in ["Today/YesterdayViewer.swift", "Today/EmptyYesterdayView.swift", "Today/UnlockPostView.swift", "Profile/Views/ProfileShot.swift"] {
            let text = try #require(Stage31Source.text(path))
            #expect(text.range(of: "mondo", options: .caseInsensitive) == nil, "\(path)")
        }
    }

    @Test("ことばは 1枚 撮って から(夜の 撮らなかった 日は ひらかない)・ 前の mondoGate と 同じ")
    func wordsUnlockKeepsTheOldGate() {
        let shot = Date()
        #expect(!HomeLayerRules.wordsUnlocked(state: .rest, shotsToday: 1))
        #expect(HomeLayerRules.wordsUnlocked(state: .night, shotsToday: 1))
        #expect(HomeLayerRules.wordsUnlocked(state: .deciding(shotAt: shot), shotsToday: 1))
        #expect(HomeLayerRules.wordsUnlocked(state: .dawn, shotsToday: 1))
        #expect(!HomeLayerRules.wordsUnlocked(state: .dawn, shotsToday: 0))
    }

    @Test("種つきの 並べかえは 同じ 種で 同じ 並び")
    func seededShuffleIsStable() {
        let items = Array(0..<20)
        let a = SeededGenerator.shuffle(items, seed: "home-layer-2026-10-02")
        #expect(a == SeededGenerator.shuffle(items, seed: "home-layer-2026-10-02"))
        #expect(a.sorted() == items)
        #expect(a != SeededGenerator.shuffle(items, seed: "home-layer-2026-10-03"))
    }

    @Test("平均の 色(モザイクの 代わり)は 写真の 色")
    func averageColorFromTiny() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let data = try #require(image.pngData())
        let hex = try #require(MosaicRenderer.averageColorHex(data))
        #expect(hex.count == 6)
        #expect(hex.hasPrefix("FF") || hex.hasPrefix("FE"))
        #expect(hex.hasSuffix("00") || hex.hasSuffix("01"))
    }

    @Test("取り下げの 記録:消した 名前だけ 外す")
    func localStoreRemovesOnlyGivenNames() {
        let key = "mondoPublishedRecords"
        let saved = UserDefaults.standard.stringArray(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        UserDefaults.standard.set(["mondo_a_2026-10-01", "mondo_a_2026-10-02"], forKey: key)
        MondoLocalStore.removePublished(["mondo_a_2026-10-01"])
        #expect(MondoLocalStore.published == ["mondo_a_2026-10-02"])
    }
}
