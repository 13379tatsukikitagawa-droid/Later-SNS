import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { HANDLE_RE } from "../types.ts";
import { body, err } from "../util.ts";
import { userCardFor, type UserRow } from "../profile.ts";
import { hit } from "../limits.ts";
import { likeEscape, MAX_QUERY_LENGTH, minQueryLength, nameKey, SEARCH_LIMIT } from "../namesearch.ts";

// 名前 か @ID で さがす(0014 ・ v94:名前で 見つかるのは「名前で 見つかる」が オンの 人 だけ)。
// ・@ID ぴったりは いつでも(by-handle と 同じ)。@ID の 前方一致と 名前は discoverable = 1 の 人 だけ
// ・自分 ・ ブロック(どちら から でも)・ BAN ・ 退会 は 出さない。タグは 友だち だけ(userCardFor)
// ・1回 最大 20人。合計の 人数は 返さない。回数は userSearch(時間ごと)
// /users/:uid より 先に つなぐ(app.ts)
export const searchRoutes = new Hono<AppEnv>();

type Row = UserRow & { rank: number; is_friend: number; out_req: number; in_req: number };

searchRoutes.get("/users/search", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const raw = (c.req.query("q") ?? "").trim();
  const idOnly = raw.startsWith("@");                                     // @ から 打ったら @ID だけ
  const q = raw.replace(/^@+/, "").slice(0, MAX_QUERY_LENGTH);
  const key = nameKey(q);
  if (key.length < minQueryLength(key)) return c.json({ users: [], tooShort: true });   // 短い 時は 数えない ・ さがさない
  if (!(await hit(c.env, "userSearch", me, now))) return err(c, 429, "rate_limited");

  const h = q.toLowerCase();
  const handleLike = /^[a-z0-9._]+$/.test(h);
  const exact = handleLike && HANDLE_RE.test(h) ? h : "";                 // '' は だれとも 合わない(handle は 3字 以上)
  const handlePrefix = handleLike && h.length >= 2 ? likeEscape(h) + "%" : "";
  const useName = !idOnly;
  const namePrefix = useName ? likeEscape(key) + "%" : "";
  // 名前の 中ほども(2字 から)。1字は 前方一致 だけ
  const nameAny = useName ? (key.length >= 2 ? "%" + likeEscape(key) + "%" : namePrefix) : "";
  const nk = "COALESCE(u.name_key, lower(u.display_name))";                 // 0014 より 前の 行(cron が 埋める まで)
  const rows = (await c.env.DB.prepare(
    `SELECT u.uid, u.handle, u.display_name, u.avatar_key, u.avatar_updated_at, u.tags_json, u.tz, u.created_at, u.cover_shot_id, u.name_emoji,
        CASE WHEN u.handle = ?2 THEN 0
             WHEN ?3 != '' AND u.handle LIKE ?3 ESCAPE '\\' THEN 1
             WHEN ?4 != '' AND ${nk} LIKE ?4 ESCAPE '\\' THEN 2
             ELSE 3 END AS rank,
        EXISTS(SELECT 1 FROM friendships f WHERE (f.uid_a = ?1 AND f.uid_b = u.uid) OR (f.uid_b = ?1 AND f.uid_a = u.uid)) AS is_friend,
        EXISTS(SELECT 1 FROM friend_requests r WHERE r.from_uid = ?1 AND r.to_uid = u.uid AND r.status = 'pending') AS out_req,
        EXISTS(SELECT 1 FROM friend_requests r WHERE r.from_uid = u.uid AND r.to_uid = ?1 AND r.status = 'pending') AS in_req
       FROM users u
      WHERE u.banned_at IS NULL AND u.deleted_at IS NULL AND u.uid != ?1
        AND u.uid NOT IN (SELECT blocked FROM blocks WHERE blocker = ?1)
        AND u.uid NOT IN (SELECT blocker FROM blocks WHERE blocked = ?1)
        AND (u.handle = ?2
             OR (u.discoverable = 1 AND ((?3 != '' AND u.handle LIKE ?3 ESCAPE '\\') OR (?5 != '' AND ${nk} LIKE ?5 ESCAPE '\\'))))
      ORDER BY rank, u.display_name, u.uid LIMIT ${SEARCH_LIMIT}`)
    .bind(me, exact, handlePrefix, namePrefix, nameAny).all<Row>()).results ?? [];

  const users = await Promise.all(rows.map(async (r) => {
    const rel = r.is_friend ? "friend" : r.out_req ? "requested" : r.in_req ? "incoming" : "none";
    return { ...(await userCardFor(c.env, r, now, rel)), relation: rel, match: r.rank === 0 ? "exact" : r.rank === 1 ? "handle" : "name" };
  }));
  return c.json({ users });
});

// 「名前で 見つかる」(初期 オン = アプリの privacy.discoverableByName と 同じ)。オフ でも @ID ぴったり では 見つかる
searchRoutes.get("/me/discoverable", async (c) => {
  const r = await c.env.DB.prepare("SELECT discoverable FROM users WHERE uid = ?1").bind(c.get("uid")).first<{ discoverable: number }>();
  return c.json({ discoverable: (r?.discoverable ?? 1) !== 0 });
});
const discBody = z.object({ discoverable: z.boolean() });
searchRoutes.put("/me/discoverable", async (c) => {
  const b = await body(c, discBody);
  if (!b) return err(c, 400, "bad_input");
  await c.env.DB.prepare("UPDATE users SET discoverable = ?2 WHERE uid = ?1").bind(c.get("uid"), b.discoverable ? 1 : 0).run();
  return c.json({ discoverable: b.discoverable });
});
