import Testing
import Foundation
@testable import Later_再度

// 英語の 文:日本語と 同じ キー ・ 同じ {穴} ・ 英語の 値に 日本語を 入れない。
// 英語で ひらいた 時は LTCopy も 英語を 返す(端末の 言語は テストの 引数で 決める)
struct EnglishCopyTests {
    private static let jaChars = try! NSRegularExpression(pattern: #"[぀-ヿ㐀-鿿ｦ-ﾟ々〆]"#)
    /// 言語の 名前「日本語」だけは 英語の 文にも 出して よい(設定の 言語の 案内)
    private static func hasJapanese(_ s: String) -> Bool {
        let t = s.replacingOccurrences(of: "日本語", with: "")
        return jaChars.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
    }
    private static func holes(_ s: String) -> Set<String> {
        let re = try! NSRegularExpression(pattern: #"\{[A-Za-z0-9_]+\}"#)
        return Set(re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } })
    }
    /// %@ ・ %lld ・ %1$@ などの 数と 型(順番は 位置指定で 入れかえて よい)
    private static func specs(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"%(?:(\d+)\$)?(?:lld|ld|d|@|lf|f)"#)
        var out: [(Int, String)] = []
        for (i, m) in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).enumerated() {
            let whole = String(s[Range(m.range, in: s)!])
            let pos = Range(m.range(at: 1), in: s).flatMap { Int(s[$0]) } ?? (i + 1)
            let type = whole.replacingOccurrences(of: #"%(\d+\$)?"#, with: "", options: .regularExpression)
            out.append((pos, type == "ld" || type == "d" ? "lld" : type))
        }
        return out.sorted { $0.0 < $1.0 }.map(\.1)
    }
    private static func json(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Stage03aSource.root.appendingPathComponent(path))
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    @Test("copy.en.json と copy.ja.json は 同じ キー ・ 同じ {穴}")
    func jsonParity() throws {
        guard Stage03aSource.available else { return }
        let ja = try Self.json("lattag-server/src/copy.ja.json").filter { $0.key != "_about" }
        let en = try Self.json("lattag-server/src/copy.en.json").filter { $0.key != "_about" }
        #expect(Set(ja.keys) == Set(en.keys))
        for (k, v) in ja {
            guard let j = v as? String, let e = en[k] as? String else { continue }
            #expect(Self.holes(j) == Self.holes(e), "\(k)")
            #expect(!Self.hasJapanese(e), "\(k): \(e)")
        }
    }

    @Test("LTCopy の 英語の 表は 日本語の 表と 同じ キー ・ 同じ {穴} ・ 日本語なし")
    func tableParity() {
        #expect(Set(LTCopy.table.keys) == Set(LTCopy.tableEN.keys))
        for (k, j) in LTCopy.table {
            let e = LTCopy.tableEN[k] ?? ""
            #expect(!e.isEmpty, "\(k)")
            #expect(Self.holes(j) == Self.holes(e), "\(k)")
            #expect(!Self.hasJapanese(e), "\(k): \(e)")
        }
    }

    @Test("英語で ひらくと 英語 ・ 日本語で ひらくと 日本語")
    func textFollowsLanguage() {
        #expect(LTCopy.text("friend.became", ["name": "Yui"], english: true) == "You and Yui are now friends")
        #expect(LTCopy.text("friend.became", ["name": "ゆい"], english: false) == "ゆいと友だちになりました")
        #expect(LTCopy.raw("friend.became.short", english: true) == "You're now friends")
        #expect(LTCopy.raw("friend.became.short", english: false) == "友だちになりました")
        #expect(LTLang.isEnglish(preferred: ["en-US"]))
        #expect(!LTLang.isEnglish(preferred: ["ja-JP"]))
    }

    @Test("画面の 日本語の キーは ぜんぶ 英語が あり、%@ ・ %lld の 数と 型が 同じ")
    func catalogHasEnglish() throws {
        guard Stage03aSource.available else { return }
        for file in ["Localizable.xcstrings", "InfoPlist.xcstrings"] {
            let strings = try Self.json(file)["strings"] as? [String: Any] ?? [:]
            for (key, raw) in strings {
                if file == "InfoPlist.xcstrings", !key.hasSuffix("UsageDescription") { continue }
                let entry = raw as? [String: Any] ?? [:]
                let loc = entry["localizations"] as? [String: Any]
                let enLoc = loc?["en"] as? [String: Any]
                // 数で 形が かわる 物(1 day / 2 days)は plural の other を 見る
                let plural = (enLoc?["variations"] as? [String: Any])?["plural"] as? [String: Any]
                let enUnit = (enLoc?["stringUnit"] ?? (plural?["other"] as? [String: Any])?["stringUnit"]) as? [String: Any]
                let en = enUnit?["value"] as? String
                let hasSubstitutions = enLoc?["substitutions"] != nil
                let ja = ((loc?["ja"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                if let en {
                    #expect(!Self.hasJapanese(en), "\(file) \(key): \(en)")
                    let source = ja ?? key
                    if file == "Localizable.xcstrings", !hasSubstitutions { #expect(Self.specs(source) == Self.specs(en), "\(key) → \(en)") }
                }
                if file == "InfoPlist.xcstrings" { #expect(en != nil && ja != nil, "\(key)") }
                // 日本語の キーで、使われて いる(古くない)物は 英語が 要る
                if Self.hasJapanese(key), (entry["extractionState"] as? String) != "stale" {
                    #expect(en != nil, "英語が ない: \(key)")
                }
            }
        }
    }
}
