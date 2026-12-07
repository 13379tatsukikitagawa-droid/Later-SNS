#!/usr/bin/env python3
"""Lattag の 文字列表(1つ)から アプリの Swift を 作る(F-Z-05)。

表は lattag-server/src/copy.ja.json の 1つ だけ。サーバー(push.ts)は この JSON を そのまま 読む。
アプリは この スクリプトで 作る Shared/LTCopy.swift を 使う(手で 直さない)。
LaterTests/Stage03bCopyTests.swift が、Swift の 表と JSON が 同じかを 見る。

usage: python3 -I scripts/gen_copy.py            (書く)
       python3 -I scripts/gen_copy.py --check    (同じなら 0、ちがえば 1)
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "lattag-server", "src", "copy.ja.json")
OUT = os.path.join(ROOT, "Shared", "LTCopy.swift")
PLACE = re.compile(r"\{([a-zA-Z]+)\}")


def swift_name(key: str) -> str:
    parts = re.split(r"[._]", key)
    head, rest = parts[0], parts[1:]
    return head + "".join(p[:1].upper() + p[1:] for p in rest)


def swift_lit(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def render(table: dict) -> str:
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
        "    /// 表の 文に 値を 1回で 差しこむ(値の 中の {…} は そのまま)",
        "    static func text(_ key: String, _ values: [String: String] = [:]) -> String {",
        "        let s = table[key] ?? key",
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
            out.append(f"    static func {swift_name(k)}({params}) -> String {{ text({swift_lit(k)}, [{values}]) }}")
        else:
            out.append(f"    static var {swift_name(k)}: String {{ text({swift_lit(k)}) }}")
    out += ["}", ""]
    return "\n".join(out)


def main() -> int:
    with open(SRC, encoding="utf-8") as f:
        table = json.load(f)
    text = render(table)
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
