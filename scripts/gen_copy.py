#!/usr/bin/env python3
"""Lattag の 文字列表(1つ)から アプリの Swift を 作る(F-Z-05)。

表は lattag-server/src/copy.ja.json の 1つ だけ。サーバー(push.ts)は この JSON を そのまま 読む。
英語の 表 copy.en.json は 同じ キー(アプリ だけが 使う ・ サーバーは 読まない)。
アプリは この スクリプトで 作る Shared/LTCopy.swift を 使う(手で 直さない)。
LaterTests/Stage03bCopyTests.swift が、Swift の 表と JSON が 同じかを 見る。

usage: python3 -I scripts/gen_copy.py            (書く)
       python3 -I scripts/gen_copy.py --check    (同じなら 0、ちがえば 1)
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "lattag-server", "src", "copy.ja.json")
SRC_EN = os.path.join(ROOT, "lattag-server", "src", "copy.en.json")
OUT = os.path.join(ROOT, "Shared", "LTCopy.swift")
PLACE = re.compile(r"\{([a-zA-Z]+)\}")


def swift_name(key: str) -> str:
    parts = re.split(r"[._]", key)
    head, rest = parts[0], parts[1:]
    return head + "".join(p[:1].upper() + p[1:] for p in rest)


def swift_lit(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def render(table: dict, table_en: dict) -> str:
    out = [
        "// 自動で 作る ファイル(手で 直さない)。もと:lattag-server/src/copy.ja.json → python3 -I scripts/gen_copy.py",
        "// アプリと サーバー(push.ts)は 同じ 表を 使う(F-Z-05)。LaterTests/Stage03bCopyTests が 表と 同じかを 見る。",
        "import Foundation",
        "",
        "nonisolated enum LTCopy {      // 段階54:どこからでも 呼べる(表は 変わらない 値)",
        "    /// 表(キー → 文)。{name} などは 差しこむ 所",
        "    static let table: [String: String] = [",
    ]
    keys = [k for k in table if not k.startswith("_")]
    for k in keys:
        out.append(f"        {swift_lit(k)}: {swift_lit(table[k])},")
    out += [
        "    ]",
        "",
        "    /// 英語の 表(copy.en.json ・ 同じ キー)。英語の 時は こちら、無い キーは 日本語",
        "    static let tableEN: [String: String] = [",
    ]
    for k in keys:
        if k in table_en:
            out.append(f"        {swift_lit(k)}: {swift_lit(table_en[k])},")
    out += [
        "    ]",
        "",
        "    /// いまの 言語の 文(英語なら tableEN、無ければ 日本語、それも 無ければ キー)",
        "    static func raw(_ key: String, english: Bool = LTLang.isEnglish) -> String {",
        "        (english ? tableEN[key] : nil) ?? table[key] ?? key",
        "    }",
        "",
        "    /// 表の 文に 値を 1回で 差しこむ(値の 中の {…} は そのまま)",
        "    static func text(_ key: String, _ values: [String: String] = [:], english: Bool = LTLang.isEnglish) -> String {",
        "        let s = raw(key, english: english)",
        "        var out = \"\"",
        "        var i = s.startIndex",
        "        while i < s.endIndex {",
        "            if s[i] == \"{\", let close = s[i...].firstIndex(of: \"}\"), let v = values[String(s[s.index(after: i)..<close])] {",
        "                out += v",
        "                i = s.index(after: close)",
        "            } else {",
        "                out.append(s[i])",
        "                i = s.index(after: i)",
        "            }",
        "        }",
        "        return out",
        "    }",
        "",
        "    // MARK: 時間の 書き方(段階54 ・ アプリ全体で これ 1つ。ウィジェットも 同じ)",
        "",
        "    /// のこり時間。1時間 以上 =「19時間59分」(分は 切りすて ・ ちょうどは「19時間」)、1時間 未満 =「59:12」(分:秒)",
        "    static func remaining(_ seconds: TimeInterval) -> String {",
        "        let s = max(0, Int(seconds))",
        "        guard s >= 3600 else { return String(format: \"%d:%02d\", s / 60, s % 60) }",
        "        let h = s / 3600, m = (s % 3600) / 60",
        "        return m == 0 ? s54TimeH(h: \"\\(h)\") : s54TimeHm(h: \"\\(h)\", m: \"\\(m)\")",
        "    }",
        "",
        "    /// 時刻は H:mm(先頭の 0 なし ・ 12時間制の 端末でも 24時間 ・「午前」を 出さない)。例「9:12」「16:42」",
        "    static func clock(_ date: Date, timeZone: TimeZone = .current) -> String {",
        "        var cal = Calendar(identifier: .gregorian)",
        "        cal.timeZone = timeZone",
        "        let c = cal.dateComponents([.hour, .minute], from: date)",
        "        return \"\\(c.hour ?? 0):\" + String(format: \"%02d\", c.minute ?? 0)",
        "    }",
        "",
    ]
    for k in keys:
        v = table[k]
        names = list(dict.fromkeys(PLACE.findall(v)))
        doc = v.replace("\n", "⏎")
        out.append(f"    /// {doc}")
        if names:
            params = ", ".join(f"{n}: String" for n in names)
            values = ", ".join(f"{swift_lit(n)}: {n}" for n in names)
            call = "Self.text" if "text" in names else "text"      # 差しこむ 所が {text} の 時は 引数と 名前が かさなる
            out.append(f"    static func {swift_name(k)}({params}) -> String {{ {call}({swift_lit(k)}, [{values}]) }}")
        else:
            out.append(f"    static var {swift_name(k)}: String {{ text({swift_lit(k)}) }}")
    out += ["}", ""]
    out += [
        "/// アプリの 言語(日本語 / English)。iOS が この アプリに えらんだ 言語(設定 > Lattag > 言語 ・ 端末の 言語の 順)と 同じ。",
        "/// Localizable.xcstrings(Text の 文)と LTCopy の 表が いつも 同じ 言語に なる。ウィジェットでも 同じ 決め方。",
        "/// 言語を 変えると iOS が アプリを 開きなおすので、1回 決めたら 変わらない(テストは `override` で 切りかえる)",
        "nonisolated enum LTLang {",
        "    /// テスト用(nil = 端末の 言語)",
        "    nonisolated(unsafe) static var override: Bool?",
        "    private static let resolved: Bool = isEnglish(preferred: Locale.preferredLanguages)",
        "    static var isEnglish: Bool { override ?? resolved }",
        "    /// 日付の 書き方に 使う ロケール(曜日 ・ 月の 名前)",
        "    static var locale: Locale { Locale(identifier: isEnglish ? \"en_US\" : \"ja_JP\") }",
        "",
        "    /// 日本語 か 英語 の うち、iOS の 言語の 順で 先に 来る 方(どちらも 無い = 英語 ・ 開発言語)",
        "    static func isEnglish(preferred: [String]) -> Bool {",
        "        let pick = Bundle.preferredLocalizations(from: [\"en\", \"ja\"], forPreferences: preferred).first ?? \"en\"",
        "        return !pick.lowercased().hasPrefix(\"ja\")",
        "    }",
        "}",
        "",
    ]
    return "\n".join(out)


def main() -> int:
    with open(SRC, encoding="utf-8") as f:
        table = json.load(f)
    with open(SRC_EN, encoding="utf-8") as f:
        table_en = json.load(f)
    ja_keys = {k for k in table if not k.startswith("_")}
    en_keys = {k for k in table_en if not k.startswith("_")}
    if ja_keys != en_keys:
        print("copy.en.json の キーが ちがう:", sorted(ja_keys ^ en_keys), file=sys.stderr)
        return 1
    for k in ja_keys:
        if set(PLACE.findall(table[k])) != set(PLACE.findall(table_en[k])):
            print("差しこみが ちがう:", k, file=sys.stderr)
            return 1
    text = render(table, table_en)
    if "--check" in sys.argv:
        try:
            with open(OUT, encoding="utf-8") as f:
                return 0 if f.read() == text else 1
        except FileNotFoundError:
            return 1
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(text)
    print("wrote", os.path.relpath(OUT, ROOT), len([k for k in table if not k.startswith("_")]), "keys")
    return 0


if __name__ == "__main__":
    sys.exit(main())
