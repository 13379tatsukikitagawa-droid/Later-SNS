import Testing
import Foundation
import UIKit
@testable import Later_再度

private func source(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

/// 段階96:「投稿する」の 部品 ・ ことば ・ 予告の ストーリー ・ プロフィールの 編集(カバーを 写真から)
@MainActor
struct Stage96PostEditTests {
    @Test("ことば:画面に 出る「のせる」は「投稿する」へ(のこるのは Trip の 搭乗「友だちをのせよう」だけ)・ 通知は「写真を投稿しました」(S118M)")
    func wording() {
        let left = LTCopy.table.filter { $0.value.contains("のせ") || $0.value.contains("載せ") }.map(\.key).sorted()
        #expect(left == ["trip.boarding.title"], "\(left)")
        #expect(LTCopy.pushFPost == "写真を投稿しました" && LTCopy.pushFPostVideo == "動画を投稿しました")     // S118M:First Take は push.f.postFirstTake
        #expect(LTCopy.s96PostCta == "投稿する" && LTCopy.s96PostStop == "投稿をやめる" && LTCopy.s59ShareTitle == "ストーリーに投稿")
        #expect(LTCopy.s95TeaserPosted == "投稿しました" && LTCopy.s95TeaserPost == "ストーリーに投稿")
        #expect(LTCopy.s96PostDone(friend: "友だち") == "友だちのHomeに投稿しました")
    }

    @Test("アプリの 字(Swift の 文字列)に「のせる / のせた / のせました」を のこさない")
    func noNoseInSources() throws {
        let files = ["Today/V64/ReleaseRevealV89View.swift", "Today/V134/MyYesterdayViewerV143.swift", "Today/V134/PostSafetyV143.swift", "Today/V134/SettingsV143.swift",
                     "Today/V134/ProfileV143.swift", "Today/V147/MyPinsV147.swift", "Today/V152/RecapV152.swift", "Today/TodayView.swift", "Today/V152/TeaserV152.swift"]
        let lit = try NSRegularExpression(pattern: "\"[^\"\\n]*のせ[^\"\\n]*\"")
        for f in files {
            let src = try source(f)
            let code = src.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.map { $0.components(separatedBy: "//").first ?? "" }.joined(separator: "\n")
            let hits = lit.matches(in: code, range: NSRange(code.startIndex..., in: code)).map { (code as NSString).substring(with: $0.range) }
            #expect(hits.isEmpty, "\(f): \(hits)")
        }
    }

    @Test("ひらいた 画面 ・ 自分の きのうの ストーリーは 同じ 部品(主 = ライムの 投稿する 1つ ・ 2番目は ライムに しない)")
    func postChoiceShared() throws {
        let reveal = try source("Today/V64/ReleaseRevealV89View.swift")
        #expect(reveal.contains("PostButtonS96 { publish(true) }") && reveal.contains("PostQuietButtonS96(title: LTCopy.s96PostPrivate"))
        #expect(!reveal.contains(".frame(width: 130)"), "2:1 の 横ならびは やめた")
        let story = try source("Today/V134/MyYesterdayViewerV143.swift")
        #expect(story.contains("PostButtonS96 { postCurrent() }") && story.contains("PostQuietButtonS96(title: LTCopy.s96PostStop"))
        #expect(story.contains("PostStatusLineS96("))
        #expect(PostChoiceRulesS96.height >= 44 && PostChoiceRulesS96.textButtonHeight >= 44)
        let buttons = try source("DesignSystem/LTButtons.swift")
        let quiet = buttons.components(separatedBy: "struct PostQuietButtonS96").last?.components(separatedBy: "struct PostStatusLineS96").first ?? ""
        #expect(!quiet.contains("LTColor.lime"), "2番目の ボタンは ライムに しない")
    }

    @Test("予告の ストーリー:枠いっぱい(上下の 余白で 小さく しない)・ 下の 列が ない 時は あけない ・ 自分の 予告は「予告をやめる」")
    func teaserFills() throws {
        let story = try source("Today/V134/StoryV134.swift")
        #expect(!story.contains("TeaserStoryCardV175(teaser: t).padding(.top, 70)"))
        #expect(story.contains("if hasBottomRow { replyRow"))
        #expect(story.contains("LTCopy.s96TeaserStop"))
        #expect(!story.contains("} else { Color.clear.frame(height: 52) }"))
        #expect(TeaserStoryLayoutS96.scale(width: 390, height: 600) <= 1.2)
        #expect(TeaserStoryLayoutS96.scale(width: 320, height: 380) == 0.7)
        #expect(LTCopy.s96TeaserLeft(time: "11時間38分") == "あと11時間38分")
    }

    @Test("編集:かわった 時 だけ 保存できる(名前 ・ タグ ・ カバー ・ 絵文字 ・ 写真から えらんだ ・ 打ちかけの タグ)")
    func editChanged() {
        func c(name: String = "ゆい", tags: [String] = ["a"], cover: String? = "c0", emoji: String = "", picked: Bool = false, pending: String = "") -> Bool {
            ProfileEditRulesS96.changed(name: (name, "ゆい"), tags: (tags, ["a"]), cover: (cover, "c0"), emoji: (emoji, ""), picked: picked, pendingTag: pending)
        }
        #expect(!c())
        #expect(c(name: "ゆいこ") && c(tags: []) && c(cover: nil) && c(cover: ProfileEditRulesS96.libraryID) && c(emoji: "🌙") && c(picked: true) && c(pending: "旅"))
        #expect(ProfileEditRulesS96.emojiSize * 7 <= 343 && ProfileEditRulesS96.emojiSize >= 44, "名前の となりの 丸 7つが SE の 幅に 入る ・ 44pt 以上")
        #expect(ProfileEditRulesS96.rowHeight >= 44)
    }

    @Test("カバーを 写真から:まんなかを 3:4 に 切る ・ 長い 辺 1440 まで ・ JPEG は 2MB 未満(サーバーの 上限)")
    func coverCrop() throws {
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 2000), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { ctx in
            UIColor.orange.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 4000, height: 2000))
        }
        let cut = CoverUploadS96.centerCrop(wide)
        #expect(abs(cut.size.width / cut.size.height - 0.75) < 0.01)
        #expect(cut.size.height <= 1440)
        let tall = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 1600), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { _ in }
        let cut2 = CoverUploadS96.centerCrop(tall)
        #expect(abs(cut2.size.width / cut2.size.height - 0.75) < 0.01 && cut2.size.width == 600)
        let jpeg = try #require(CoverUploadS96.jpeg(cut))
        #expect(jpeg.count <= CoverUploadS96.maxBytes && CoverUploadS96.maxBytes < 2_000_000)
        #expect(ProfileEditRulesS96.libraryID == CoverUploadS96.id)
    }

    @Test("カバーの 同期:写真から えらんだ 時は PUT /v1/me/cover ・ PATCH に カバーの ID を 入れない(サーバーが はずさない)")
    func coverSync() throws {
        let friends = try source("CloudKit/LattagFriends.swift")
        #expect(friends.contains("\"PUT\", \"/v1/me/cover\""))
        #expect(friends.contains("if includesCover { body[\"coverPhotoId\"]"))
        let host = try source("Today/V64/ProfileV82View.swift")
        #expect(host.contains("syncCover(coverClientID: nil, nameEmoji: emo, includesCover: false)"))
        #expect(host.contains("LattagFriends.uploadCover(jpeg)"))
        let sheet = try source("Today/V134/ProfileV143.swift")
        #expect(sheet.contains("PhotosPicker(selection: $pickerItem, matching: .images"))
        #expect(sheet.contains("TagCandidateFlow(spacing: 8, lineSpacing: 8)") && sheet.contains(".lineLimit(1).fixedSize()"), "タグは 1行の チップ ・ チップごと 折りかえす")
        #expect(sheet.contains(".safeAreaInset(edge: .bottom, spacing: 0) { saveBar }") && sheet.contains("@FocusState"))
    }
}
