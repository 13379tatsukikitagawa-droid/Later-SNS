import type { Env } from "./types.ts";

// 名前で さがす(0014)。名前は「さがす 用の 形」(name_key)に して users に のこす。
// NFKC(全角 ・ 半角を そろえる)→ 小文字 → カタカナ を ひらがな → 空白を 取る。アプリの DirectoryNameKey と 同じ 考え(空白だけ 足した)。

/** 名前 ・ 入力を さがす 用の 形に する */
export function nameKey(s: string): string {
  return s.normalize("NFKC").toLowerCase()
    .replace(/[ァ-ヶ]/g, (ch) => String.fromCharCode(ch.charCodeAt(0) - 0x60))     // ァ〜ヶ → ぁ〜ゖ
    .replace(/\s+/g, "");
}

/** 英数字 ・ 記号 だけ(ラテン)の 入力か。ラテンは 2字 から(1字だと 多すぎる)・ 日本語は 1字 から */
export const isLatinQuery = (key: string) => /^[\x00-\x7f]*$/.test(key);
export const minQueryLength = (key: string) => (isLatinQuery(key) ? 2 : 1);
export const MAX_QUERY_LENGTH = 40;
export const SEARCH_LIMIT = 20;

/** LIKE の % _ \ を 字と して あつかう(ESCAPE '\') */
export const likeEscape = (s: string) => s.replace(/[\\%_]/g, (m) => "\\" + m);

/** 名前を 変えた 時に 呼ぶ(POST /me ・ PATCH /me ・ 運営の 名前の もどし ・ dev の bot) */
export async function setNameKey(env: Env, uid: string, name: string): Promise<void> {
  await env.DB.prepare("UPDATE users SET name_key = ?2 WHERE uid = ?1").bind(uid, nameKey(name)).run();
}

/** 0014 より 前の 人(name_key が 空)を 少しずつ 埋める(cron)。埋まる までは 検索が lower(display_name) で 代わりに 見る */
export async function backfillNameKeys(env: Env, limit = 500): Promise<number> {
  const rows = (await env.DB.prepare("SELECT uid, display_name FROM users WHERE name_key IS NULL LIMIT ?1").bind(limit).all<{ uid: string; display_name: string }>()).results ?? [];
  for (const r of rows) await setNameKey(env, r.uid, r.display_name);
  return rows.length;
}
