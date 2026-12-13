// S116:Lattag に いる 人(友だち 0人の Home ・ ユーザーの 決定 2026-12-13「今 アプリを 使って いる 人を 全員 表示」)。
// GET /v1/users/discover?cursor=  → { users: [{ uid, handle, name, avatarUrl }], next: string | null }
// 出す 人:「名前で 見つかる」(discoverable = 1)・ 設定を 終えて Home に 来た 人(active_day が ある)・ ACTIVE_WINDOW_DAYS 日 以内に 来た 人。
// 出さない 人:自分 ・ もう 友だち ・ 申請中 / 断った(どちら向きも)・ ブロック(どちら向きも)・ ミュート(どちら向きも)・ 退会 / BAN ・ ×で 消した 人。
// 順:最近 Home に 来た 日(日 だけ)→ 新しく 入った 順 → uid。ページは cursor(前の ページの 最後の 人)。人数 ・ 合計は 返さない。
// 友だち前 なので タグ ・ カバーは 出さない(userCardFor の "none")。
import { Hono } from "hono";
import type { AppEnv, Env } from "../types.ts";
import { iso } from "../types.ts";
import { err } from "../util.ts";
import { hit } from "../limits.ts";
import { userCardFor, type UserRow } from "../profile.ts";

export const discoverRoutes = new Hono<AppEnv>();

export const DISCOVER_PAGE = 20, ACTIVE_WINDOW_DAYS = 60;

/** UTC の 日(YYYY-MM-DD)。時刻は 持たない */
export const activeDayOf = (now: Date) => iso(now).slice(0, 10);

/** Home を ひらいた(GET /v1/feed)。1日 1回 だけ 書く。列が まだ 無い(migration 前)時も 本体を 止めない */
export async function touchActive(env: Env, uid: string, now: Date): Promise<void> {
  const day = activeDayOf(now);
  try {
    await env.DB.prepare("UPDATE users SET active_day = ?2 WHERE uid = ?1 AND (active_day IS NULL OR active_day < ?2)").bind(uid, day).run();
  } catch { /* 0022 より 前の DB */ }
}

type Cursor = { d: string; c: string; u: string };
export function encodeCursor(x: Cursor): string {
  return btoa(JSON.stringify([x.d, x.c, x.u])).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
export function decodeCursor(raw: string): Cursor | null {
  if (raw.length > 400 || !/^[A-Za-z0-9_-]+$/.test(raw)) return null;
  try {
    const a = JSON.parse(atob(raw.replace(/-/g, "+").replace(/_/g, "/")));
    if (!Array.isArray(a) || a.length !== 3 || !a.every((s) => typeof s === "string" && s.length > 0 && s.length <= 160)) return null;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(a[0])) return null;
    return { d: a[0], c: a[1], u: a[2] };
  } catch { return null; }
}

const SQL = `
SELECT u.uid, u.handle, u.display_name, u.avatar_key, u.avatar_updated_at, u.tags_json, u.tz, u.created_at, u.cover_shot_id, u.name_emoji, u.active_day
  FROM users u
 WHERE u.uid <> ?1 AND u.deleted_at IS NULL AND u.banned_at IS NULL AND u.discoverable = 1
   AND u.active_day IS NOT NULL AND u.active_day >= ?2 AND TRIM(u.display_name) <> ''
   AND (?3 = '' OR u.active_day < ?3 OR (u.active_day = ?3 AND (u.created_at < ?4 OR (u.created_at = ?4 AND u.uid > ?5))))
   AND NOT EXISTS (SELECT 1 FROM friendships x WHERE (x.uid_a = ?1 AND x.uid_b = u.uid) OR (x.uid_a = u.uid AND x.uid_b = ?1))
   AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker = ?1 AND b.blocked = u.uid) OR (b.blocker = u.uid AND b.blocked = ?1))
   AND NOT EXISTS (SELECT 1 FROM mutes t WHERE (t.muter = ?1 AND t.muted = u.uid) OR (t.muter = u.uid AND t.muted = ?1))
   AND NOT EXISTS (SELECT 1 FROM friend_requests q WHERE q.status IN ('pending','declined')
                      AND ((q.from_uid = ?1 AND q.to_uid = u.uid) OR (q.from_uid = u.uid AND q.to_uid = ?1)))
   AND NOT EXISTS (SELECT 1 FROM suggestion_dismissals d WHERE d.uid = ?1 AND d.other = u.uid)
 ORDER BY u.active_day DESC, u.created_at DESC, u.uid ASC
 LIMIT ?6`;

discoverRoutes.get("/users/discover", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const raw = c.req.query("cursor") ?? "";
  const cur = raw ? decodeCursor(raw) : null;
  if (raw && !cur) return err(c, 400, "bad_cursor");
  if (!(await hit(c.env, "discover", me, now))) return err(c, 429, "rate_limited");
  await touchActive(c.env, me, now);                                             // 一覧を 見て いる 人も 使って いる 人
  const since = activeDayOf(new Date(now.getTime() - ACTIVE_WINDOW_DAYS * 86_400_000));
  const rows = (await c.env.DB.prepare(SQL).bind(me, since, cur?.d ?? "", cur?.c ?? "", cur?.u ?? "", DISCOVER_PAGE + 1)
    .all<UserRow & { active_day: string }>()).results ?? [];
  const page = rows.slice(0, DISCOVER_PAGE);
  const users = await Promise.all(page.map(async (r) => {
    const card = await userCardFor(c.env, r, now, "none");
    return { uid: card.uid, handle: card.handle, name: card.name, avatarUrl: card.avatarUrl };
  }));
  const last = page[page.length - 1];
  const next = rows.length > DISCOVER_PAGE && last ? encodeCursor({ d: last.active_day, c: last.created_at, u: last.uid }) : null;
  return c.json({ users, next });
});
