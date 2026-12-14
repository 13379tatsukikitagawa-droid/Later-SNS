import Foundation
import Testing

/// S118(ユーザー:「細い 字は 小さな 字 だけ。大きな 字(カウントダウン ・ 大きな 数字 ・ 時計 ・ 題)は 太くて 読みやすく」)。
/// 出す ソース(テスト ・ Debug ・ Design を のぞく。ウィジェットも 入る)に、17pt より 大きな 字で
/// light / thin / ultraLight の 太さが ない。大きさが 書いて いない(変数の)細い 太さも だめ(大きく なる かも しれない)。
/// 大きな 字は システム書体の `.bold`(変わる 数字は `.monospacedDigit()`)。
enum S118ThinText {
    /// 細い 太さの 書き方(バイブの `impact(weight: .light)` は 字では ない ので のぞく)
    static let thinPattern = #"(?:weight:\s*|\.fontWeight\(\s*|\.weight\(\s*|Font\.Weight\s*=\s*|UIFont\.Weight\.)\.?(light|thin|ultraLight)\b"#
    /// これ より 大きい 字は 細く しない
    static let maxThinSize: Double = 17

    /// 1行の 中の だめな 所(細い 太さの 前 80字に ある 数字の いちばん 大きい 値が 17 を こえる ・ 数字が ない)
    static func violations(in line: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: thinPattern) else { return [] }
        let ns = line as NSString
        var out: [String] = []
        for m in re.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
            let before = ns.substring(to: m.range.location)
            if before.hasSuffix("impact(") || before.range(of: #"impact\(\s*$"#, options: .regularExpression) != nil { continue }
            let window = String(before.suffix(80))
            // 細い 太さが かかる 呼び出しの 中の 数字(`size: 40` ・ `fixed(64,` ・ `ofSize: 36` ・ `compact ? 40 : 48`)
            let call = window.components(separatedBy: CharacterSet(charactersIn: ";{}")).last ?? window
            let nums = (try? NSRegularExpression(pattern: #"(?<![\w.])(\d+(?:\.\d+)?)(?![\w])"#))?
                .matches(in: call, range: NSRange(location: 0, length: (call as NSString).length))
                .compactMap { Double((call as NSString).substring(with: $0.range(at: 1))) } ?? []
            if let mx = nums.max() {
                if mx > maxThinSize { out.append("\(Int(mx))pt で \(ns.substring(with: m.range(at: 1)))") }
            } else {
                out.append("大きさの わからない \(ns.substring(with: m.range(at: 1)))")
            }
        }
        return out
    }
}

@Suite struct S118NoThinLargeTextTests {
    @Test("見つけ方:大きな 細い 字は だめ ・ 小さな 細い 字と バイブは よい")
    func detector() {
        #expect(!S118ThinText.violations(in: #"FilmCountdownBlockV170(lead: l, target: t, font: LTFont.fixed(64, weight: .light), style: s)"#).isEmpty)
        #expect(!S118ThinText.violations(in: #".font(.system(size: 36, weight: .light, design: .monospaced))"#).isEmpty)
        #expect(!S118ThinText.violations(in: #"font: LTFont.fixed(compact ? 40 : 48, weight: .thin)"#).isEmpty)
        #expect(!S118ThinText.violations(in: #"Text("9:00").font(.system(size: 40).weight(.ultraLight))"#).isEmpty)
        #expect(!S118ThinText.violations(in: #"var wordmarkWeight: Font.Weight = .light"#).isEmpty)
        #expect(!S118ThinText.violations(in: #"let f = UIFont.systemFont(ofSize: 34, weight: UIFont.Weight.thin)"#).isEmpty)
        #expect(S118ThinText.violations(in: #"Text("a").font(.system(size: 13, weight: .light))"#).isEmpty)
        #expect(S118ThinText.violations(in: #".sensoryFeedback(.impact(weight: .light), trigger: x)"#).isEmpty)
        #expect(S118ThinText.violations(in: #"Text("9:00").font(LTFont.fixed(64, weight: .bold)).monospacedDigit()"#).isEmpty)
        #expect(S118ThinText.violations(in: #"Text("a").font(LTFont.ui(22, weight: .regular))"#).isEmpty)
    }

    @Test("出す ソースに 17pt より 大きな light / thin / ultraLight が ない(カウントダウン ・ 大きな 数字 ・ 時計 ・ 題は 太字)")
    func noThinLargeText() {
        guard Stage03aSource.available else { return }
        var hits: [String] = []
        for f in Stage03aSource.swiftFiles() {
            for (i, raw) in f.lines.enumerated() where !Stage03aSource.isCommentLine(raw) {
                for v in S118ThinText.violations(in: Stage03aSource.codePart(raw)) { hits.append("\(f.path):\(i + 1) \(v)") }
            }
        }
        #expect(hits.isEmpty, "\(hits.joined(separator: "\n"))")
    }
}
