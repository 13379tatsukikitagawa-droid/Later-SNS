import CloudKit
import CoreImage.CIFilterBuiltins
import Photos
import Security
import SwiftData
import SwiftUI
import UIKit

// MARK: - 設定

/// グループの招待(リンク・パスワード・QR)。
///
/// - リンク:later://join?shareUrl=<CKShare の URL>(GroupJoinLink)。CKShare をそのまま使う
/// - パスワード:「hikari-2741」の形。CloudKit 公開 DB の invite_<パスワード> に、CKShare の URL を置く(重複したら選びなおす)
/// - QR:中身はリンクと同じ URL
enum InviteConfig {
    /// 共有シートに渡す文面(あおる言葉は入れない)
    /// 日本語の 文面は 変えない。アプリを 英語で 使っている 人が 送る ときだけ 英語版
    static func shareMessage(groupName: String, url: URL, english: Bool = AppLanguage.isEnglish) -> String {
        if english {
            return "You're invited to \"\(groupName)\". Open yesterday together on Lattag.\n\(url.absoluteString)"
        }
        return String(localized: "「\(groupName)」に招待されました。Lattagで、昨日をひらきあいましょう。\n\(url.absoluteString)")
    }

    /// CKShare の URL → 招待リンク(アプリを直接ひらく later://join)
    static func joinLink(shareURL: URL) -> URL {
        GroupJoinLink.buildURL(shareURL: shareURL) ?? shareURL
    }

    /// 招待リンク(later://join・CKShare の URL)から、CKShare の URL を取り出す。ちがう URL なら nil
    static func shareURL(from url: URL) -> URL? {
        if let shareURL = GroupJoinLink.extractShareURL(from: url) { return shareURL }
        return GroupJoinLink.isCKShareURL(url) ? url : nil
    }
}

extension Notification.Name {
    /// 指定のグループ(object: UUID)の画面をひらく
    static let openGroupRequested = Notification.Name("openGroupRequested")
}

// MARK: - v46:パスワードの 英語の ことば

/// やさしい 英語の ことば(4〜6文字)。食べ物・空・色・もの・生きもの・自然 など、意味が はっきりして
/// 悪い意味に ならない ものだけ。パスワード「#peach408」の 「peach」の ぶぶんに 使う
enum GroupPassphraseWords {
    static let list = [
        // 食べ物
        "peach", "mango", "apple", "grape", "melon", "lemon", "berry", "cherry", "olive", "guava",
        "mochi", "udon", "curry", "bento", "cocoa", "honey", "syrup", "bagel", "pasta", "pizza",
        "bread", "toast", "candy", "cookie", "donut", "waffle", "yogurt", "sushi", "ramen", "soba",
        // 空・天気
        "cloud", "storm", "sunny", "windy", "rainy", "snowy", "misty", "frost", "shine", "spark",
        "light", "dawn", "dusk", "noon", "tide", "ocean", "river", "lake", "pond", "creek",
        "shore", "beach", "coral", "pearl", "stone", "sand", "dune", "cliff", "cave", "hill",
        "peak", "ridge", "grove", "forest", "woods", "field", "trail", "comet", "planet", "galaxy",
        "nebula", "aurora", "meteor", "cosmos",
        // 色
        "mint", "teal", "navy", "gold", "cream", "beige", "khaki", "rose", "lilac", "azure",
        "slate", "amber", "ivory", "bronze",
        // 生きもの
        "otter", "panda", "koala", "tiger", "zebra", "camel", "llama", "bunny", "puppy", "kitty",
        "robin", "swan", "crane", "heron", "finch", "falcon", "eagle", "beaver", "rabbit", "turtle",
        "whale", "shark", "salmon", "trout", "perch", "gecko", "mouse", "squid", "crab", "shrimp",
        // もの
        "candle", "pillow", "basket", "ribbon", "button", "pocket", "ticket", "ladder", "mirror", "window",
        "garden", "meadow", "bridge", "cabin", "tent", "kite", "swing", "bench", "chair", "table",
        "plate", "spoon", "bowl", "vase", "frame", "clock", "lamp", "paper", "pencil", "crayon",
        // 自然・植物
        "dream", "magic", "charm", "gleam", "bloom", "petal", "leaf", "branch", "stem", "seed",
        "valley", "canyon", "desert", "island", "sunset", "autumn", "winter", "spring", "summer", "maple",
        "pine", "cedar", "birch", "willow", "lotus", "daisy", "tulip", "violet", "orchid", "cotton",
        "velvet", "denim", "linen", "wool", "satin", "clover", "acorn", "pebble", "ripple", "breeze",
    ]
}

// MARK: - リンク・パスワード

@MainActor
enum GroupInviteService {
    enum InviteError: Error {
        case notReady
        case notFound
        case rateLimited      // サーバーが まちがいの 回数で 止めた(429)
        case notOwner         // Trip を 作った 人 では ない(KEY を 作りなおせない)
    }

    /// グループの招待リンク(CKShare の URL を later://join で包んだもの)
    static func link(for group: LaterGroup, context: ModelContext) async throws -> URL {
        guard let cloudKitManager = CloudKitManager.current else { throw InviteError.notReady }
        let sharing = GroupSharingService(container: cloudKitManager.container, modelContext: context, cloudKitManager: cloudKitManager)
        let shareURL = try await sharing.fetchOrCreateShareURL(for: group)
        return InviteConfig.joinLink(shareURL: shareURL)
    }

    /// パスワードの形。新しい形(v46:peach408・ハイフンなし・数字2〜3桁)と、
    /// 古い形(hikari-2741・ハイフン+4桁)の どちらも 受けつける
    static func isPassphrase(_ code: String) -> Bool {
        isLongPassphrase(code)
            || code.range(of: #"^[a-z]+-\d{4}$"#, options: .regularExpression) != nil
            || code.range(of: #"^[a-z]+\d{2,3}$"#, options: .regularExpression) != nil
    }

    /// 2026-12-01:新しい 合言葉は 長い 形「peach-meadow-river-3827」(ことば 3つ + 数字 4桁・2〜9だけ)。
    /// 組み合わせは 188³ × 8⁴ ≒ 2.7×10¹⁰(100億 以上)。公開DB の 記録名 `invite_<合言葉>` を 総当たりで 当てられない ように する。
    /// 前の 形(peach408・hikari-2741)は これまで どおり 使える(isPassphrase が 両方 受けつける)
    static let longPassphrasePattern = #"^[a-z]+(-[a-z]+){2}-[2-9]{4}$"#
    static func isLongPassphrase(_ code: String) -> Bool { code.range(of: longPassphrasePattern, options: .regularExpression) != nil }

    /// 新しい 合言葉を つくる(乱数と ことばの 一覧を わたせる ように した 純粋な 関数。テスト用)
    static func makeLongPassphrase(words: [String], pick: (Int) -> Int = { Int.random(in: 0..<$0) }, digit: () -> Int = { Int.random(in: 2...9) }) -> String {
        let w = (0..<3).map { _ in words[pick(words.count)] }
        let d = (0..<4).map { _ in String(digit()) }.joined()
        return w.joined(separator: "-") + "-" + d
    }

    /// v46:やさしい 英語の ことば(4〜6文字・食べ物・空・色・もの など)。パスワード「#peach408」に 使う
    private static let words = GroupPassphraseWords.list

    /// v46:数字は 2〜3桁・2〜9だけ(0・1は o・l・i と まぎらわしいので 使わない)
    private static func randomDigits() -> String {
        let length = Int.random(in: 2...3)
        return (0..<length).map { _ in String(Int.random(in: 2...9)) }.joined()
    }

    /// このアプリの 実行中に、サーバーへ 登録(期限の 更新)を 済ませた Trip
    private static var registeredThisRun = Set<UUID>()

    /// グループのパスワード。
    /// サーバー(lattag-server)を 使う 時:持ち主が 登録して、同じ 実行中は 1回 だけ 期限を 更新する。公開DB には 書かない。
    /// 使わない 時(Release の 今): まだ 登録して いなければ、公開 DB の invite_<パスワード> に 登録する(重複したら 選びなおす)
    static func passphrase(for group: LaterGroup, context: ModelContext) async throws -> String {
        if TripInviteAPI.enabled { return try await serverPassphrase(for: group, context: context) }
        if isPassphrase(group.inviteCode) { return group.inviteCode }
        guard let cloudKitManager = CloudKitManager.current else { throw InviteError.notReady }
        let sharing = GroupSharingService(container: cloudKitManager.container, modelContext: context, cloudKitManager: cloudKitManager)
        let shareURL = try await sharing.fetchOrCreateShareURL(for: group)
        let database = cloudKitManager.container.publicCloudDatabase
        for _ in 0..<6 {
            let code = makeLongPassphrase(words: words)       // 新しい 合言葉は 長い 形(すでに 配った 合言葉は そのまま 使える)
            let record = CKRecord(recordType: AppRecordType.groupInvite, recordID: CKRecord.ID(recordName: "invite_\(code)"))
            record["shareURL"] = shareURL.absoluteString
            record["groupID"] = group.id.uuidString
            do {
                // 同じパスワードのレコードがすでにあれば失敗する保存で、重複を防ぐ
                let (results, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
                if case .failure(let error) = results[record.recordID] {
                    if let ckError = error as? CKError, ckError.code == .serverRecordChanged { continue }
                    throw error
                }
            } catch let error as CKError where error.code == .serverRecordChanged {
                continue
            }
            group.inviteCode = code
            try? context.save()
            cloudKitManager.markForUpload(group: group)
            return code
        }
        throw InviteError.notFound
    }

    /// サーバー版。持ち主でない 人(参加者)は 手元の 合言葉を 返す だけ(登録は 持ち主だけ)
    private static func serverPassphrase(for group: LaterGroup, context: ModelContext) async throws -> String {
        let have = isPassphrase(group.inviteCode) ? group.inviteCode : nil
        guard TripCodeV148.isMaker(group) else {
            if let have { return have }
            throw InviteError.notReady
        }
        if let have, registeredThisRun.contains(group.id) { return have }
        guard let cloudKitManager = CloudKitManager.current else { if let have { return have }; throw InviteError.notReady }
        let sharing = GroupSharingService(container: cloudKitManager.container, modelContext: context, cloudKitManager: cloudKitManager)
        let shareURL = try await sharing.fetchOrCreateShareURL(for: group)
        for _ in 0..<6 {
            let code = have ?? makeLongPassphrase(words: words)
            switch await TripInviteAPI.put(tripID: SocialClient.tripID(group), code: code, shareURL: shareURL, groupName: group.name, memberCount: group.members.count, endsAt: group.tripEnd) {
            case .ok:
                registeredThisRun.insert(group.id)
                if group.inviteCode != code { group.inviteCode = code; try? context.save(); cloudKitManager.markForUpload(group: group) }
                return code
            case .codeTaken:
                if have != nil { throw InviteError.notFound }      // 前に 配った 合言葉が ほかの Trip と かさった(ほぼ ない)→ 呼ぶ 側で 作りなおし
                continue
            case .limited, .notOwner, .failed:
                if let have { return have }                         // つながらない 間は 手元の 合言葉を そのまま 見せる
                throw InviteError.notReady
            }
        }
        throw InviteError.notFound
    }

    /// 持ち主が 合言葉(KEY)を 作りなおす(前の KEY と /t/<前の KEY> は すぐ 使えなく なる)。サーバーを 使う 時だけ。
    /// 呼ぶのは TripCodeV148.regenerateKey(設定の「招待コードを作り直す」・QR の「…」)
    static func regeneratePassphrase(for group: LaterGroup, context: ModelContext) async throws -> String {
        guard TripInviteAPI.enabled else { throw InviteError.notReady }
        guard TripCodeV148.isMaker(group) else { throw InviteError.notOwner }
        guard let cloudKitManager = CloudKitManager.current else { throw InviteError.notReady }
        let sharing = GroupSharingService(container: cloudKitManager.container, modelContext: context, cloudKitManager: cloudKitManager)
        let shareURL = try await sharing.fetchOrCreateShareURL(for: group)
        for _ in 0..<6 {
            let code = TripKeyRegenRules.nextKey(current: group.inviteCode) { makeLongPassphrase(words: words) }
            switch await TripInviteAPI.rotate(tripID: SocialClient.tripID(group), code: code, shareURL: shareURL, groupName: group.name, memberCount: group.members.count, endsAt: group.tripEnd) {
            case .ok:
                registeredThisRun.insert(group.id)
                group.inviteCode = code; try? context.save(); cloudKitManager.markForUpload(group: group)
                return code
            case .codeTaken: continue
            case .notOwner: throw InviteError.notOwner
            case .limited: throw InviteError.rateLimited
            case .failed: throw InviteError.notReady
            }
        }
        throw InviteError.notFound
    }

    /// 入力を照合できる形にそろえる:全角・半角(NFKC)/ 空白と「#」「＃」を取る / カタカナ → ひらがな → ローマ字
    /// (古いパスワードの単語はローマ字なので、「ひかり」「ヒカリ」も「hikari」になる)/ 小文字 /
    /// 単語と数字のあいだの「-」が抜けていれば補う(古い形だけ。「hikari 2741」「hikari2741」)。
    /// v46:新しい形(peach408)は「#」つき(「#peach408」)で表示するので、前後の「#」「＃」も取りのぞく
    static func normalizePassphrase(_ input: String) -> String {
        // 新しい 長い 形(peach-meadow-river-3827):空白で 区切って 打たれても「-」に そろえる。ほかの 形は 下の 今までの 処理
        let spaced = input.precomposedStringWithCompatibilityMapping.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: "-")
            .replacingOccurrences(of: "#", with: "").replacingOccurrences(of: "＃", with: "").replacingOccurrences(of: "ー", with: "-").replacingOccurrences(of: "‐", with: "-").lowercased()
        if isLongPassphrase(spaced) { return spaced }
        var text = input.precomposedStringWithCompatibilityMapping
        text = text.components(separatedBy: .whitespacesAndNewlines).joined()
        text = text.replacingOccurrences(of: "#", with: "").replacingOccurrences(of: "＃", with: "")
        text = text.applyingTransform(.hiraganaToKatakana, reverse: true) ?? text
        text = text.applyingTransform(.latinToHiragana, reverse: true) ?? text
        text = text.replacingOccurrences(of: "ー", with: "-").replacingOccurrences(of: "‐", with: "-").lowercased()
        if let range = text.range(of: #"^[a-z]+\d{4}$"#, options: .regularExpression), range == text.startIndex..<text.endIndex,
           let digits = text.firstIndex(where: \.isNumber) {
            text.insert("-", at: digits)
        }
        return text
    }

    /// パスワード → CKShare の URL。`timeout` 秒で返らなければ通信の失敗として扱う
    static func resolve(passphrase input: String, timeout: Double) async throws -> URL {
        try await withThrowingTaskGroup(of: URL.self) { group in
            group.addTask { try await resolve(passphrase: input) }
            group.addTask {
                try await Task.sleep(for: .seconds(timeout))
                throw InviteError.notReady
            }
            defer { group.cancelAll() }
            guard let url = try await group.next() else { throw InviteError.notReady }
            return url
        }
    }

    /// パスワード → CKShare の URL
    static func resolve(passphrase input: String) async throws -> URL {
        guard let cloudKitManager = CloudKitManager.current else { throw InviteError.notReady }
        let code = normalizePassphrase(input)
        guard isPassphrase(code) else { throw InviteError.notFound }
        if TripInviteAPI.enabled {
            switch await TripInviteAPI.resolve(code: code) {
            case .found(let url): return url
            case .rateLimited: throw InviteError.rateLimited
            case .failed: throw InviteError.notReady
            case .notFound: if !TripInviteAPI.legacyPublicFallback { throw InviteError.notFound }   // 前の 公開DB の 記録は もう少し 読む
            }
        }
        do {
            let record = try await cloudKitManager.container.publicCloudDatabase.record(for: CKRecord.ID(recordName: "invite_\(code)"))
            guard let string = record["shareURL"] as? String, let url = URL(string: string) else { throw InviteError.notFound }
            return url
        } catch let error as CKError where error.code == .unknownItem {
            throw InviteError.notFound
        }
    }

    /// 招待を受ける画面に出すもの(CKShare とグループのレコードから。投稿の中身は読まない)
    struct Invitation {
        let shareURL: URL
        let groupName: String
        let memberLimit: Int
        let colorIndex: Int
        let iconData: Data?
    }
}

// MARK: - QR

enum InviteQR {
    /// 明るい面に濃い点・誤り訂正 H(中央の丸のぶんを逃がす)。拡大はぼかさない。
    static func image(for url: URL, size: CGFloat = 460) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "H"
        guard let output = filter.outputImage else { return nil }
        let scale = (size / output.extent.width).rounded(.down)
        let scaled = output.transformed(by: CGAffineTransform(scaleX: max(1, scale), y: max(1, scale)))
        guard let cgImage = CIContext(options: [.useSoftwareRenderer: false]).createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

// 段階58:古い「TRIP PASS」の 券(InviteQROverlay)は 消した。Trip の QR は TripQRChekiHostV147(SelfQRChekiV92View の Trip 版)1つ。
