import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv, Env } from "../types.ts";
import { iso } from "../types.ts";
import { body, err } from "../util.ts";
import { hit } from "../limits.ts";
import { signedUrl } from "../signing.ts";

// 段階95:予告(Lattag の ストーリー)。現像中の「予告する」→「ストーリーにのせる」で、まだ ひらいて いない 自分の 1枚を
// 友だちの Home の 丸に 出す(Instagram へは 出さない)。
// ・写真は 受けとらない。撮った 時に のせた 32px 以下の ぼかし(shots.blur_key)を そのまま 使う。本物の 写真の URL は 返さない
// ・1人 1つ(のせなおすと 置きかえ)。ひらく 時刻(unlock_at = 次の 9:00)で 切れる。写真を 消した ・ 退会 ・ 7日の 片づけ(cron)でも 消える
// ・見えるのは 友だち だけ(ブロックは どちら向きも ・ ミュートした 人 ・ 止められた 人は 出さない)。通知は 送らない(静かに のせる)

export const teaserRoutes = new Hono<AppEnv>();

const postTeaser = z.object({
  shot_id: z.string().min(8).max(64).optional(),
  client_shot_id: z.string().min(8).max(64).optional(),        // アプリは 端末の ID で 送る(サーバーの ID を 知らない 時も のせられる)
  kind: z.enum(["sealed", "guess"]).default("sealed"),
});

teaserRoutes.post("/teasers", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, postTeaser);
  if (!b || (!b.shot_id && !b.client_shot_id)) return err(c, 400, "bad_input");
  if (!(await hit(c.env, "teaser", me, now))) return err(c, 429, "rate_limited");
  const s = await c.env.DB.prepare(`SELECT id, state, unlock_at FROM shots WHERE owner_uid = ?1 AND ${b.shot_id ? "id" : "client_shot_id"} = ?2`)
    .bind(me, b.shot_id ?? b.client_shot_id).first<{ id: string; state: string; unlock_at: string }>();
  if (!s || s.state !== "sealed") return err(c, 404, "not_found");                     // ひらいた ・ 消した 1枚は のせない
  if (new Date(s.unlock_at) <= now) return err(c, 409, "already_open");
  await c.env.DB.prepare(
    `INSERT INTO teasers (owner_uid, shot_id, kind, created_at, expires_at) VALUES (?1, ?2, ?3, ?4, ?5)
     ON CONFLICT(owner_uid) DO UPDATE SET shot_id = excluded.shot_id, kind = excluded.kind, created_at = excluded.created_at, expires_at = excluded.expires_at`,
  ).bind(me, s.id, b.kind, iso(now), s.unlock_at).run();
  return c.json({ teaser: { shotId: s.id, kind: b.kind, opensAt: s.unlock_at } }, 201);
});

teaserRoutes.delete("/teasers", async (c) => {
  await c.env.DB.prepare("DELETE FROM teasers WHERE owner_uid = ?1").bind(c.get("uid")).run();
  return new Response(null, { status: 204 });
});

/** 自分の 今の 予告(フィードの myTeaser)。切れた ・ ひらいた ・ 消した 1枚は null */
export async function myTeaser(env: Env, me: string, now: Date) {
  const r = await env.DB.prepare(
    "SELECT t.kind, t.expires_at, s.id, s.client_shot_id FROM teasers t JOIN shots s ON s.id = t.shot_id AND s.owner_uid = t.owner_uid WHERE t.owner_uid = ?1 AND t.expires_at > ?2 AND s.state = 'sealed'",
  ).bind(me, iso(now)).first<{ kind: string; expires_at: string; id: string; client_shot_id: string }>();
  return r ? { shotId: r.id, clientShotId: r.client_shot_id, kind: r.kind, opensAt: r.expires_at } : null;
}

/** 友だちの 予告(フィードの teasers)。友だち だけ ・ ブロック(どちら向き)・ ミュート ・ 止められた 人は 出さない */
export async function friendTeasers(env: Env, me: string, now: Date, ownerCard: (uid: string) => Promise<any>) {
  const rows = (await env.DB.prepare(
    `SELECT t.owner_uid, t.kind, t.created_at, s.id, s.blur_key, s.taken_at, s.unlock_at, s.tags_json, s.place_label
       FROM teasers t JOIN shots s ON s.id = t.shot_id AND s.owner_uid = t.owner_uid
      WHERE t.owner_uid IN (SELECT CASE WHEN uid_a = ?1 THEN uid_b ELSE uid_a END FROM friendships WHERE uid_a = ?1 OR uid_b = ?1)
        AND t.expires_at > ?2 AND s.state = 'sealed'
        AND t.owner_uid NOT IN (SELECT muted FROM mutes WHERE muter = ?1)
        AND t.owner_uid NOT IN (SELECT blocked FROM blocks WHERE blocker = ?1)
        AND t.owner_uid NOT IN (SELECT blocker FROM blocks WHERE blocked = ?1)
      ORDER BY t.created_at DESC LIMIT 50`,
  ).bind(me, iso(now)).all<any>()).results ?? [];
  const out = [];
  for (const r of rows) {
    const owner = await ownerCard(r.owner_uid);
    if (!owner) continue;                                                                // 止められた ・ 退会した 人
    out.push({
      id: r.id, owner, kind: r.kind, takenAt: r.taken_at, opensAt: r.unlock_at,
      blurUrl: r.blur_key ? await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, r.blur_key, now) : null,
      tags: JSON.parse(r.tags_json ?? "[]"), place: r.place_label,
    });
  }
  return out;
}
