import Testing
import UIKit
@testable import Later_再度

// 段階79:アイコンが かならず 友だちに 出る 仕組み ・ リンク / QR は かならず 申請 → 承認

private enum Stage79Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

@Suite(.serialized)
struct Stage79AvatarSyncTests {
    /// カメラの 写真 くらいの 大きさ ・ 細かい 模様(JPEG が 大きく なる 絵)
    static func noisyPhoto(width: Int = 1500, height: Int = 2000) -> Data {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: f).image { c in
            var g = SystemRandomNumberGenerator()
            for y in stride(from: 0, to: height, by: 4) {
                for x in stride(from: 0, to: width, by: 4) {
                    UIColor(red: .random(in: 0...1, using: &g), green: .random(in: 0...1, using: &g), blue: .random(in: 0...1, using: &g), alpha: 1).setFill()
                    c.fill(CGRect(x: x, y: y, width: 4, height: 4))
                }
            }
        }
        return img.jpegData(compressionQuality: 0.95)!
    }

    @Test("原因:UIImage.jpegData は 小さな Exif を 入れる(サーバーは Exif つきを 断って いた)→ 送る 形には Exif が 無い ・ 上限 未満")
    func uploadJPEGHasNoExifAndFits() throws {
        let raw = Self.noisyPhoto()
        let rawHasExif = ShotImagePrep.hasExif(raw)
        print("[Stage79] UIImage.jpegData の Exif = \(rawHasExif) ・ \(raw.count) bytes")
        let old = try #require(FeedImageCache.decode(raw, maxPixel: 512)?.jpegData(compressionQuality: 0.8))   // 前の 送る 形
        print("[Stage79] 前の 送る 形の Exif = \(ShotImagePrep.hasExif(old)) ・ \(old.count) bytes")
        let jpeg = try #require(AvatarSyncS79.uploadJPEG(raw))
        #expect(!ShotImagePrep.hasExif(jpeg), "サーバーの hasExif と 同じ 見方で Exif なし")
        #expect(jpeg.count < AvatarSyncS79.maxBytes)
        #expect(AvatarSyncS79.maxBytes == MeSyncV25.avatarMaxBytes)
        let img = try #require(UIImage(data: jpeg))
        #expect(max(img.size.width, img.size.height) <= 512)
        // 小さい 上限でも 段を 下げて 入る(だめなら nil で、送れない ことを ログに 出す)
        if let small = AvatarSyncS79.uploadJPEG(raw, maxBytes: 40_000) { #expect(small.count < 40_000 && !ShotImagePrep.hasExif(small)) }
        #expect(AvatarSyncS79.uploadJPEG(Data([1, 2, 3])) == nil)
    }

    @Test("元の 写真の 印:32字の 16進 ・ 同じ 写真は 同じ ・ ちがう 写真は ちがう")
    func srcIsStable() {
        let a = AvatarSyncS79.src(Data([1, 2, 3])), b = AvatarSyncS79.src(Data([1, 2, 4]))
        #expect(a.count == 32 && a.allSatisfy { $0.isHexDigit && !$0.isUppercase })
        #expect(a == AvatarSyncS79.src(Data([1, 2, 3])) && a != b)
    }

    @Test("送るか:サーバーに 無い ・ 印が ちがう → 送る ・ 同じ → 送らない ・ 運営が 消した 同じ 絵は 送らない ・ 見て いない 時は 端末の 印")
    func decision() {
        typealias S = AvatarSyncS79.Server
        #expect(!AvatarSyncS79.needsUpload(local: nil, server: S(hasAvatar: false, src: nil, cleared: false), markSaysSent: false))
        // サーバーを 見て いない(10分 以内 ・ 読めない)
        #expect(AvatarSyncS79.needsUpload(local: "a", server: nil, markSaysSent: false))
        #expect(!AvatarSyncS79.needsUpload(local: "a", server: nil, markSaysSent: true))
        // 端末は 送った つもり でも サーバーに 無い(前の 400 ・ dev → 本番 ・ サーバーの やりなおし)→ 送る
        #expect(AvatarSyncS79.needsUpload(local: "a", server: S(hasAvatar: false, src: nil, cleared: false), markSaysSent: true))
        // 印つき
        #expect(!AvatarSyncS79.needsUpload(local: "a", server: S(hasAvatar: true, src: "a", cleared: false), markSaysSent: false))
        #expect(AvatarSyncS79.needsUpload(local: "b", server: S(hasAvatar: true, src: "a", cleared: false), markSaysSent: true))
        // 印の ない 古い 絵
        #expect(!AvatarSyncS79.needsUpload(local: "a", server: S(hasAvatar: true, src: nil, cleared: false), markSaysSent: true))
        #expect(AvatarSyncS79.needsUpload(local: "a", server: S(hasAvatar: true, src: nil, cleared: false), markSaysSent: false))
        // 運営が 消した:同じ 絵は 送らない ・ 新しい 絵は 送る
        #expect(!AvatarSyncS79.needsUpload(local: "a", server: S(hasAvatar: false, src: nil, cleared: true), markSaysSent: true))
        #expect(AvatarSyncS79.needsUpload(local: "b", server: S(hasAvatar: false, src: nil, cleared: true), markSaysSent: false))
    }

    @Test("GET /v1/me の 読み方(古い サーバーは 印も 消した 印も 無い)")
    func serverDecode() {
        #expect(AvatarSyncS79.server(from: Data(#"{"uid":"u","avatarUrl":"https://x/m/a","avatarSrc":"abc","avatarCleared":false}"#.utf8)) == .init(hasAvatar: true, src: "abc", cleared: false))
        #expect(AvatarSyncS79.server(from: Data(#"{"uid":"u","avatarUrl":null}"#.utf8)) == .init(hasAvatar: false, src: nil, cleared: false))
        #expect(AvatarSyncS79.server(from: Data(#"{"uid":"u","avatarUrl":null,"avatarSrc":null,"avatarCleared":true}"#.utf8)) == .init(hasAvatar: false, src: nil, cleared: true))
        #expect(AvatarSyncS79.server(from: Data("x".utf8)) == nil)
    }

    @Test("サーバーを 見に 行くのは 同じ 印で 10分に 1回(forget で すぐ もう一度)")
    func throttle() {
        let k = "stage79-\(UUID().uuidString)", t = Date()
        #expect(AvatarSyncS79.due(k, now: t))
        #expect(!AvatarSyncS79.due(k, now: t.addingTimeInterval(60)))
        #expect(AvatarSyncS79.due(k, now: t.addingTimeInterval(AvatarSyncS79.checkInterval + 1)))
        AvatarSyncS79.forget(k)
        #expect(AvatarSyncS79.due(k, now: t.addingTimeInterval(AvatarSyncS79.checkInterval + 2)))
    }

    @Test("送った 印は つなぐ 先の サーバーごと(dev に 送った 印で 本番を とばさない)")
    func markIncludesHost() {
        let host = LattagAPI.baseURL?.host ?? ""
        #expect(AvatarSyncMarkV12.account.hasPrefix("\(host)|"))
    }

    @Test("アイコンの 道:サーバーの 様子を 見て 送る ・ 印は 送れた あと ・ X-Avatar-Src ・ 変えたら すぐ ・ 登録の あと すぐ")
    func wiring() {
        guard let store = Stage79Source.text("CloudKit/FriendFeedStore.swift"), let friends = Stage79Source.text("CloudKit/LattagFriends.swift"),
              let profile = Stage79Source.text("Today/V64/ProfileV82View.swift"), let app = Stage79Source.text("App/Views/LaterApp.swift") else { return }
        #expect(store.contains("AvatarSyncS79.needsUpload(local: src, server: server"))
        #expect(store.contains("LattagAPI.call(\"GET\", \"/v1/me\")"))
        #expect(store.contains("AvatarSyncS79.uploadJPEG(data)"))
        #expect(!store.contains("jpegData(compressionQuality: 0.8)\n    }"), "Exif が 入る 前の 形で 送らない")
        #expect(friends.contains("\"X-Avatar-Src\""))
        #expect(profile.contains("FriendFeedStore.shared.syncMyAvatarNow()"))
        #expect(app.contains("await FriendFeedStore.shared.syncMyAvatarNow()"))
    }

    @Test("友だちの アイコンの キャッシュは 絵ごと(相手が かえたら 読みなおす)")
    func versionedAvatarKeys() {
        guard let loader = Stage79Source.text("Today/V153/ProfileLoaderV153.swift"), let dir = Stage79Source.text("CloudKit/UserDirectoryService.swift") else { return }
        #expect(!loader.contains("-profile\""))
        #expect(loader.contains("FriendFeedStore.avatarKey("))
        #expect(loader.contains("hasAvatar: avatarURL != nil"))
        #expect(!dir.contains("-search\""))
        let p1 = RosterCache.Person(uid: "u", handle: "h", name: "n", avatarUrl: "https://api.test/m/YXZhdGFycy91LzEuanBn?e=1&s=x")
        let p2 = RosterCache.Person(uid: "u", handle: "h", name: "n", avatarUrl: "https://api.test/m/YXZhdGFycy91LzIuanBn?e=1&s=x")
        let p1b = RosterCache.Person(uid: "u", handle: "h", name: "n", avatarUrl: "https://api.test/m/YXZhdGFycy91LzEuanBn?e=999&s=y")
        #expect(FriendFeedStore.avatarKey(p1) != FriendFeedStore.avatarKey(p2), "新しい 絵 = 新しい キー")
        #expect(FriendFeedStore.avatarKey(p1) == FriendFeedStore.avatarKey(p1b), "署名だけ ちがう(同じ 絵)は 同じ キー")
    }

    @MainActor @Test("人の アイコンを 消す:サーバーに 無い 時だけ(取れなかった だけ なら 前の 絵を のこす)")
    func peopleStoreClearsAvatar() {
        let store = PeopleStoreV147.shared, id = "stage79-\(UUID().uuidString)"
        let img = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        store.upsert(PersonV147(id: id, name: "や", handle: "yama", avatar: img, tags: [], relation: .friend))
        store.setImages(id, avatar: nil, cover: nil, hasCover: false)
        #expect(store.person(id)?.avatar != nil)
        store.setImages(id, avatar: nil, cover: nil, hasCover: false, hasAvatar: false)
        #expect(store.person(id)?.avatar == nil)
    }
}

@Suite(.serialized)
struct Stage79FriendLinkTests {
    @Test("ログイン前の /u/<ID> を 控える ・ 1回 だけ 取りだす ・ 正しく ない ID は 控えない")
    func pendingHandle() {
        let d = UserDefaults(suiteName: "stage79-\(UUID().uuidString)")!
        FriendLinkPendingS79.set("@Yama_Chi", defaults: d)
        #expect(FriendLinkPendingS79.handle(defaults: d) == "yama_chi")
        #expect(d.bool(forKey: LattagInvitePending.pastePromptKey))
        #expect(FriendLinkPendingS79.take(defaults: d) == "yama_chi")
        #expect(FriendLinkPendingS79.take(defaults: d) == nil)
        FriendLinkPendingS79.set("x", defaults: d)
        #expect(FriendLinkPendingS79.handle(defaults: d) == nil)
    }

    @Test("リンク / QR の 道:API の 版は 控えて 設定の あとに カード ・ つながらない 時は「見つからない」に しない ・ 申請ずみ / 友だちを 出す")
    func wiring() {
        guard let app = Stage79Source.text("App/Views/LaterApp.swift"), let sheet = Stage79Source.text("Today/V64/FriendLinkSheetV108.swift"),
              let qr = Stage79Source.text("Today/FriendQRScanView.swift"), let account = Stage79Source.text("CloudKit/LattagAccount.swift") else { return }
        #expect(app.contains("if SocialBackend.isAPI { FriendLinkPendingS79.set(handle); return }"))
        #expect(app.contains("FriendLinkPendingS79.take()"))
        #expect(sheet.contains("case .failed: state = .failed; return"))
        #expect(sheet.contains("profile?.relation == \"incoming\""))
        #expect(qr.contains("p?.relation == \"friend\""))
        #expect(qr.contains("sent = p.relation == \"requested\""))
        #expect(account.contains("FriendLinkPendingS79.clear()"))
    }

    @Test("招待の カードと 設定の 行は 招待した 人の アイコンを 出す")
    func inviteCardShowsAvatar() {
        guard let sheet = Stage79Source.text("Today/V153/InviteLinkSheetV153.swift"), let ob = Stage79Source.text("Onboarding/V64/OnboardingV64View.swift") else { return }
        #expect(sheet.contains("image: face, mutualNames:") && sheet.contains("line: InviteLinkRulesV170.how(story: story, name: name)"))   // S118I:人の ページ
        #expect(sheet.contains("InviteLinkRulesV170.avatar(code: code, handle: h)"))
        #expect(ob.contains("image: codeInviteFace"))
        #expect(LattagInvite.previewAvatarURL(code: "ZZZZZZZZZZZZ") == nil)
    }

    @Test("LINE ・ QR の リンクも 申請の 言葉(すぐ友だちと 言わない)")
    func requestCopy() {
        #expect(InviteLinkRulesV170.how(story: false, name: "や") == InviteLinkRulesV170.how(story: true, name: "や"))
        #expect(InviteLinkRulesV170.button(story: false) == LTCopy.actionRequest)
        for t in [LTCopy.inviteLinkHowDirect, LTCopy.invitePageDirect(name: "や"), LTCopy.inviteSheetSub, LTCopy.inviteSheetDirect, LTCopy.zeroHint] {
            #expect(!t.contains("すぐ"), "\(t)")
            #expect(!t.contains(" "), "空白を 入れない:\(t)")
        }
    }
}
