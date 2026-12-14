// おすすめの 友だち(知り合いかも ・ 2026-12-09 の 決定):Friends の 画面と Home に 出す。
// 候補 = 友だちの 友だち(共通の 友だちが 多い 順)。Trip の メンバーは サーバーに 無い(CloudKit の 共有ゾーン)ので 使わない。
// 出さない 人:自分 ・ もう 友だち ・ 申請中(どちら向きも)・ 断った / 断られた ・ ブロック(どちら向きも)・ ミュート(どちら向きも)
//            ・ 退会 / BAN ・ ×で 消した 人(0011 の suggestion_dismissals)。
// 返すのは 名前 ・ @ID ・ アイコン ・ 共通の 友だちの 数 ・ 共通の 友だちの 名前 2人まで(S110 ・ BeReal 型の「〇〇と友だち」)。人の 総数は 返さない。
// S110:「名前で 見つかる」を オフに した 人(discoverable = 0)は 候補にも 出さず、共通の 友だちとして 名前も 出さない。
// 重さ:友だちは 新しい 順に FRIEND_CAP 人 ・ 友だちの 友だちの 組は PAIR_CAP 本 まで 見る(1回の 読みこみの 上限)
import { Hono } from "hono";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { err } from "../util.ts";
import { hit } from "../limits.ts";
import { userCardFor, type UserRow } from "../profile.ts";

export const suggestRoutes = new Hono<AppEnv>();

export const SUGGEST_MAX = 10, FRIEND_CAP = 100, PAIR_CAP = 5000;

const MINE = `mine AS (
  SELECT CASE WHEN f.uid_a = ?1 THEN f.uid_b ELSE f.uid_a END AS fid, f.created_at AS since
    FROM friendships f JOIN users v ON v.uid = (CASE WHEN f.uid_a = ?1 THEN f.uid_b ELSE f.uid_a END)
   WHERE (f.uid_a = ?1 OR f.uid_b = ?1) AND v.deleted_at IS NULL AND v.banned_at IS NULL
   ORDER BY f.created_at DESC LIMIT ?2
)`;

/** 共通の 友だちの 名前(1人に 2人まで ・ 自分と 新しく 友だちに なった 順) */
export const MUTUAL_NAMES_MAX = 2;

const SQL = `
WITH ${MINE},
pairs AS (
  SELECT CASE WHEN g.uid_a = m.fid THEN g.uid_b ELSE g.uid_a END AS cand, m.fid AS via
    FROM mine m JOIN friendships g ON (g.uid_a = m.fid OR g.uid_b = m.fid)
   LIMIT ?3
),
ranked AS (
  SELECT cand, COUNT(DISTINCT via) AS n FROM pairs WHERE cand <> ?1 GROUP BY cand
)
SELECT u.uid, u.handle, u.display_name, u.avatar_key, u.avatar_updated_at, u.tags_json, u.tz, u.created_at, r.n AS mutual_count
  FROM ranked r JOIN users u ON u.uid = r.cand
 WHERE u.deleted_at IS NULL AND u.banned_at IS NULL AND u.discoverable = 1
   AND NOT EXISTS (SELECT 1 FROM friendships x WHERE (x.uid_a = ?1 AND x.uid_b = u.uid) OR (x.uid_a = u.uid AND x.uid_b = ?1))
   AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker = ?1 AND b.blocked = u.uid) OR (b.blocker = u.uid AND b.blocked = ?1))
   AND NOT EXISTS (SELECT 1 FROM mutes t WHERE (t.muter = ?1 AND t.muted = u.uid) OR (t.muter = u.uid AND t.muted = ?1))
   AND NOT EXISTS (SELECT 1 FROM friend_requests q WHERE q.status IN ('pending','declined')
                      AND ((q.from_uid = ?1 AND q.to_uid = u.uid) OR (q.from_uid = u.uid AND q.to_uid = ?1)))
   AND NOT EXISTS (SELECT 1 FROM suggestion_dismissals d WHERE d.uid = ?1 AND d.other = u.uid)
 ORDER BY r.n DESC, u.created_at DESC, u.uid
 LIMIT ?4`;

suggestRoutes.get("/friends/suggestions", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "suggest", me, now))) return err(c, 429, "rate_limited");
  const rows = (await c.env.DB.prepare(SQL).bind(me, FRIEND_CAP, PAIR_CAP, SUGGEST_MAX).all<UserRow & { mutual_count: number }>()).results ?? [];
  const names = await mutualNames(c.env.DB, me, rows.map((r) => r.uid));
  const suggestions = await Promise.all(rows.map(async (r) => {
    const card = await userCardFor(c.env, r, now, "none");                      // 友だち前:タグは 出さない
    return { uid: card.uid, handle: card.handle, name: card.name, avatarUrl: card.avatarUrl, mutualCount: Number(r.mutual_count),
             mutualNames: names.get(r.uid) ?? [] };
  }));
  return c.json({ suggestions });
});

/** 候補ごとの 共通の 友だちの 名前(自分の 友だち = 自分は もう 知って いる 人 だけ ・ discoverable の 人 だけ ・ 空の 名前は 飛ばす) */
async function mutualNames(db: D1Database, me: string, cands: string[]): Promise<Map<string, string[]>> {
  const out = new Map<string, string[]>();
  if (cands.length === 0) return out;
  const marks = cands.map((_, i) => `?${i + 3}`).join(",");
  const sql = `
WITH ${MINE}
SELECT CASE WHEN g.uid_a = m.fid THEN g.uid_b ELSE g.uid_a END AS cand, v.display_name AS name
  FROM mine m JOIN friendships g ON (g.uid_a = m.fid OR g.uid_b = m.fid) JOIN users v ON v.uid = m.fid
 WHERE (CASE WHEN g.uid_a = m.fid THEN g.uid_b ELSE g.uid_a END) IN (${marks})
   AND v.discoverable = 1 AND TRIM(v.display_name) <> ''
 ORDER BY m.since DESC, v.uid`;
  const rows = (await db.prepare(sql).bind(me, FRIEND_CAP, ...cands).all<{ cand: string; name: string }>()).results ?? [];
  for (const r of rows) {
    const list = out.get(r.cand) ?? [];
    if (list.length < MUTUAL_NAMES_MAX) { list.push(r.name.trim()); out.set(r.cand, list); }
  }
  return out;
}

// ×:もう 出さない。相手が いるか どうかは 教えない(いつも 200)。相手には 知らせない
const UID_RE = /^[A-Za-z0-9_.:-]{1,128}$/;
suggestRoutes.post("/friends/suggestions/:uid/dismiss", async (c) => {
  const me = c.get("uid"), now = c.get("now"), other = c.req.param("uid");
  if (!UID_RE.test(other) || other === me) return err(c, 400, "bad_input");
  if (!(await hit(c.env, "suggestDismiss", me, now))) return err(c, 429, "rate_limited");
  await c.env.DB.prepare("INSERT OR IGNORE INTO suggestion_dismissals (uid, other, created_at) VALUES (?1,?2,?3)").bind(me, other, iso(now)).run();
  return c.json({ ok: true });
});
