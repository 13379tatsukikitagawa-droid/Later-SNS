import Testing
import Foundation
@testable import Later_再度

/// S118N(2026-12-14 ユーザーの依頼):画面の日本語は BeReal と同じ、漢字まじりの自然な書き方。
/// ・漢字で書く言葉(昨日・今日・明日・開く・友達・選ぶ・探す…)をひらがなで書かない
/// ・日本語の間に空白を入れない(分かち書きしない)
/// アプリ・ウィジェット・Live Activity のソース(文字列だけ。コメント・ログは見ない)、文字列カタログ(キーと ja)、
/// InfoPlist のカタログ、サーバーと同じ文字列表(LTCopy.table)を見る。
struct NaturalJapaneseS118Tests {
    /// ひらがなで書かない言葉(名前・気持ちのタグ「ねむい」などは入れない)
    static let kanaWords = #"きのう|きょう(?!だい)|あした|ひら[いかきくけこ]|友だち|ともだち|えら[ばびぶべぼん]|さが[さしすせそ]|とじ[てたるま]|つく[らりるれろっ]|ぬけ|のこ[らりるれろっ]|もど[らりるれろっすしせさ]|いっしょ|ぜんぶ|つづ[かきくけい]|だれ[かもでにとがの]|まちが[いえ]"#
    private static let ja = #"[\u3040-\u30FA\u30FC-\u30FF\u3400-\u9FFF\uFF66-\uFF9F々〆]"#
    /// 分かち書き:日本語と日本語の間、ひらがな(助詞)と英数字の間、英数字とひらがなの間の空白
    static let spaced = "\(ja)[ \\u3000]+\(ja)|[ぁ-ゖ][ \\u3000]+[A-Za-z0-9]|[A-Za-z0-9)}@][ \\u3000]+[ぁ-ゖ]"
    /// 空白が区切りの見本の文(名前・旅の名前)
    static let allowed: Set<String> = ["卒業旅行 大阪 食べ歩きと温泉めぐりの旅", "名前 名前"]

    static func bad(_ s: String) -> [String] {
        guard !allowed.contains(s) else { return [] }
        var out: [String] = []
        if CopyScan.has(kanaWords, s) { out.append("ひらがな") }
        if CopyScan.has(spaced, s) { out.append("空白") }
        return out
    }

    @Test("ソースの画面の文:漢字で書く言葉をひらがなで書かない・分かち書きしない")
    func sources() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for (path, lines) in Stage03aSource.swiftFiles() {
            for (n, line) in lines.enumerated() where !Stage03aSource.isCommentLine(line) && !CopyScan.logMarks.contains(where: { line.contains($0) }) {
                if line.contains("static let banned") { continue }                    // チャットの禁止語の表(ひらがなの形も見る)
                for lit in CopyScan.literals(Stage03aSource.codePart(line)) {
                    let b = Self.bad(lit)
                    if !b.isEmpty { hits.append("\(path):\(n + 1) \(b) \(lit.prefix(40))") }
                }
            }
        }
        #expect(hits.isEmpty, "\(hits.count)件: \(hits.prefix(12))")
    }

    @Test("文字列カタログ(キー・ja)と InfoPlist:漢字で書く言葉をひらがなで書かない・分かち書きしない")
    func catalogs() throws {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for file in ["Localizable.xcstrings", "InfoPlist.xcstrings"] {
            let data = try Data(contentsOf: Stage03aSource.root.appendingPathComponent(file))
            let strings = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any] ?? [:]
            for (key, raw) in strings {
                let entry = raw as? [String: Any] ?? [:]
                if (entry["extractionState"] as? String) == "stale" { continue }          // もう使っていない
                let ja = ((((entry["localizations"] as? [String: Any])?["ja"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String) ?? ""
                for s in [file == "Localizable.xcstrings" ? key : "", ja] where !s.isEmpty {
                    let b = Self.bad(s)
                    if !b.isEmpty { hits.append("\(file) \(b) \(s.prefix(40))") }
                }
            }
        }
        #expect(hits.isEmpty, "\(hits.count)件: \(hits.prefix(12))")
    }

    @Test("サーバーと同じ文字列表(LTCopy.table):漢字で書く言葉をひらがなで書かない・分かち書きしない")
    func copyTable() {
        let hits = LTCopy.table.filter { !$0.key.hasPrefix("_") && !Self.bad($0.value).isEmpty }.map { "\($0.key): \($0.value)" }.sorted()
        #expect(hits.isEmpty, "\(hits.prefix(12))")
    }

    @Test("見本:ひらがな・分かち書きを見つける/ふつうの文は通す")
    func detector() {
        for s in ["きのうの写真", "9:00にひらく", "友だちを招待", "Tripを つくる", "Lattag を開く", "名前か@IDでさがす", "撮る 前に"] {
            #expect(!Self.bad(s).isEmpty, "\(s)")
        }
        for s in ["昨日の写真", "9:00に開く", "友達を招待", "Tripを作る", "Lattagを開く", "名前か@IDで探す", "1日目 11.25", "ねむい", "あと5分", "もう一度", "REC ・ YESTERDAY"] {
            #expect(Self.bad(s).isEmpty, "\(s)")
        }
    }
}
