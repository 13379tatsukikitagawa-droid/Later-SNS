// 文字列表(1つ):copy.ja.json。アプリ(Shared/LTCopy.swift は scripts/gen_copy.py で 作る)と 同じ 表を 使う(F-Z-05)。
import table from "./copy.ja.json" with { type: "json" };

export type CopyKey = Exclude<keyof typeof table, `_${string}`>;
export const COPY_TABLE: Readonly<Record<string, string>> = table;

/** 表の 文に 値を 1回で 差しこむ(値の 中の {…} は そのまま) */
export function copy(key: CopyKey, values: Record<string, string> = {}): string {
  return table[key].replace(/\{([a-zA-Z]+)\}/g, (m, k: string) => (k in values ? values[k] : m));
}
