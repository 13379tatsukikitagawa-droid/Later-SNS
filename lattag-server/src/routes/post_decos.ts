import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv, Env } from "../types.ts";
import { iso, uuid } from "../types.ts";
import { body, clean, err } from "../util.ts";
import type { ShotRow } from "../policy.ts";
import { hit } from "../limits.ts";
import { sendFriendPush } from "../push.ts";
import { copy } from "../copy.ts";
import { userRow } from "../profile.ts";
import { signedUrl } from "../signing.ts";
import { canSeePostSocial, shotRow } from "./post_social.ts";

// 段階109:デコる(プリクラの ように 友だちの のせた 写真に 貼る)。
//  ・貼れる 人 = その 投稿が 見える 人(コメントと 同じ 決まり ・ 持ち主 自身は 貼らない)。見える 人 みんなに 見える
//  ・1人 3つ / 写真 ・ 写真ごと 30 まで。消せるのは 貼った 人 と 投稿の 持ち主
//  ・種類:stamp(決まった 12種)・ text(1行 20字)・ pen(手がき の 線 ・ 点を へらした 物)
//  ・位置:x / y = 写真の 中の 0〜1 ・ scale 0.4〜3 ・ rot -180〜180°。pen の 点は (x, y) から の ずれ(写真の 幅 = 1)
// 古い アプリは デコを 知らない(フィードの decos キーは 無視される)。
export const postDecoRoutes = new Hono<AppEnv>();

export const DECO_PER_AUTHOR = 3;
export const DECO_PER_SHOT = 30;
export const DECO_TEXT_MAX = 20;
export const DECO_STAMPS = ["heart", "burst", "saiko", "emo", "wakaru", "matteta", "tape", "date", "sparkle", "arrow", "circle", "star"] as const;
export const DECO_COLORS = ["lime", "pink", "sky", "sun", "white"] as const;
export const DECO_PEN_MAX_POINTS = 80;

const num = (lo: number, hi: number) => z.number().finite().min(lo).max(hi);
const color = z.enum(DECO_COLORS);
const graphemes = (s: string) => {
  try { return Array.from(new Intl.Segmenter("ja", { granularity: "grapheme" }).segment(s)).length; } catch { return Array.from(s).length; }
};

const stampPayload = z.object({ id: z.enum(DECO_STAMPS), color: color.optional() }).strict();
const textPayload = z.object({ text: z.string().min(1).max(80), style: z.enum(["pen", "sticker"]), color }).strict();
const penPayload = z.object({ points: z.array(num(-1.5, 1.5)).min(4).max(DECO_PEN_MAX_POINTS * 2), width: z.union([z.literal(1), z.literal(2), z.literal(3)]), color }).strict();

const piece = z.object({
  kind: z.enum(["stamp", "text", "pen"]),
  payload: z.record(z.unknown()),
  x: num(0, 1), y: num(0, 1), scale: num(0.4, 3), rot: num(-180, 180),
}).strict();

const postBody = z.object({ client_id: z.string().min(8).max(64), decos: z.array(piece).min(1).max(DECO_PER_AUTHOR) }).strict();

/** 中身を 決まった 形に して JSON の 文字に(だめなら null)。文字は 制御文字を 消して 1行 ・ 20字 まで */
export function decoPayload(kind: string, raw: unknown): string | null {
  if (kind === "stamp") { const r = stampPayload.safeParse(raw); return r.success ? JSON.stringify(r.data) : null; }
  if (kind === "text") {
    const r = textPayload.safeParse(raw);
    if (!r.success) return null;
    const text = clean(r.data.text).replace(/[\r\n\u2028\u2029]/g, " ").trim();
    if (!text || graphemes(text) > DECO_TEXT_MAX) return null;
    return JSON.stringify({ text, style: r.data.style, color: r.data.color });
  }
  if (kind === "pen") {
    const r = penPayload.safeParse(raw);
    if (!r.success || r.data.points.length % 2 !== 0) return null;
    return JSON.stringify({ points: r.data.points.map((v) => Math.round(v * 1000) / 1000), width: r.data.width, color: r.data.color });
  }
  return null;
}

/** 見る 人から 見て ブロック どうしの 人 ・ 退会 / BAN の 人を のぞく(?2 = 見る 人)。コメントと 同じ */
const VISIBLE_AUTHOR = "author_uid NOT IN (SELECT blocked FROM blocks WHERE blocker = ?2) AND author_uid NOT IN (SELECT blocker FROM blocks WHERE blocked = ?2) AND author_uid IN (SELECT uid FROM users WHERE banned_at IS NULL AND deleted_at IS NULL)";

/** その 写真の デコ(古い 順 ・ 見る 人に 見せて よい 物 だけ)。見えるかの たしかめは 呼ぶ 側 */
export async function decosOf(env: Env, viewer: string, s: ShotRow, now: Date) {
  const rows = (await env.DB.prepare(`SELECT id, author_uid, kind, payload, x, y, scale, rot, created_at FROM post_decos WHERE shot_id = ?1 AND ${VISIBLE_AUTHOR} ORDER BY created_at ASC, rowid ASC LIMIT ${DECO_PER_SHOT}`)
    .bind(s.id, viewer).all<any>()).results ?? [];
  const cache = new Map<string, any>();
  const out = [];
  for (const r of rows) {
    let payload: unknown;
    try { payload = JSON.parse(r.payload); } catch { continue; }
    if (!cache.has(r.author_uid)) {
      const u = await userRow(env, r.author_uid);
      cache.set(r.author_uid, { uid: r.author_uid, name: u?.display_name ?? copy("word.friend"),
        avatarUrl: u?.avatar_key ? await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, u.avatar_key, now) : null });
    }
    out.push({ id: r.id, kind: r.kind, payload, x: r.x, y: r.y, scale: r.scale, rot: r.rot, createdAt: r.created_at, author: cache.get(r.author_uid),
      mine: r.author_uid === viewer, canDelete: r.author_uid === viewer || s.owner_uid === viewer });
  }
  return out;
}

/** フィードの 1枚に 足す(無い 時は キーを 付けない = 今の 返事を 変えない) */
export async function decoSummary(env: Env, viewer: string, s: ShotRow, now: Date) {
  const decos = await decosOf(env, viewer, s, now);
  return decos.length ? { decos } : {};
}

postDecoRoutes.get("/shots/:id/decos", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const s = await shotRow(c.env, c.req.param("id"));
  if (!s || !(await canSeePostSocial(c.env, me, s, now))) return err(c, 404, "not_found");
  return c.json({ decos: await decosOf(c.env, me, s, now) });
});

postDecoRoutes.post("/shots/:id/decos", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, postBody);
  if (!b) return err(c, 400, "bad_input");
  const pieces = [];
  for (const p of b.decos) {
    const payload = decoPayload(p.kind, p.payload);
    if (!payload) return err(c, 400, "bad_input");
    pieces.push({ ...p, payload });
  }
  const s = await shotRow(c.env, c.req.param("id"));
  if (!s || !(await canSeePostSocial(c.env, me, s, now))) return err(c, 404, "not_found");
  if (s.owner_uid === me) return err(c, 403, "own_post");                                  // 持ち主は 自分の 写真を デコらない(友だちが 貼る 物)
  const prefix = `${b.client_id}:`;
  if (await c.env.DB.prepare("SELECT 1 x FROM post_decos WHERE author_uid = ?1 AND client_id LIKE ?2 LIMIT 1").bind(me, prefix + "%").first()) {
    return c.json({ decos: await decosOf(c.env, me, s, now) });                            // 二重送信
  }
  if (!(await hit(c.env, "deco", me, now)) || !(await hit(c.env, "decoMinute", me, now))) return err(c, 429, "rate_limited");
  const counts = await c.env.DB.prepare("SELECT COUNT(*) total, SUM(CASE WHEN author_uid = ?2 THEN 1 ELSE 0 END) mine FROM post_decos WHERE shot_id = ?1").bind(s.id, me).first<{ total: number; mine: number | null }>();
  const mine = Number(counts?.mine ?? 0), total = Number(counts?.total ?? 0);
  if (mine + pieces.length > DECO_PER_AUTHOR || total + pieces.length > DECO_PER_SHOT) {
    return c.json({ error: "deco_limit", mineLeft: Math.max(0, DECO_PER_AUTHOR - mine), totalLeft: Math.max(0, DECO_PER_SHOT - total) }, 409);
  }
  const created = iso(now);
  // 1つの まとまりで 入れる(同時に 来ても 上限を こえない ように 1行ずつ 数を 見る)
  await c.env.DB.batch(pieces.map((p, i) => c.env.DB.prepare(
    `INSERT INTO post_decos (id, shot_id, owner_uid, author_uid, client_id, kind, payload, x, y, scale, rot, created_at)
     SELECT ?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12
     WHERE (SELECT COUNT(*) FROM post_decos WHERE shot_id = ?2 AND author_uid = ?4) < ${DECO_PER_AUTHOR} AND (SELECT COUNT(*) FROM post_decos WHERE shot_id = ?2) < ${DECO_PER_SHOT}`)
    .bind(uuid(), s.id, s.owner_uid, me, prefix + i, p.kind, p.payload, p.x, p.y, p.scale, p.rot, created)));
  // 持ち主へ(人の 通知の 形 ・ 設定の「友だちの投稿」で 止まる ・ ミュート ・ ブロックは sendFriendPush が 見る)。投稿ごとに まとめる
  await sendFriendPush(c, s.owner_uid, { kind: "deco", fromUid: me, body: copy("push.f.deco"), threadId: `post.${s.id}`, data: { shotId: s.id } });
  return c.json({ decos: await decosOf(c.env, me, s, now) }, 201);
});

postDecoRoutes.delete("/shots/:id/decos/:did", async (c) => {
  const me = c.get("uid");
  const r = await c.env.DB.prepare("DELETE FROM post_decos WHERE id = ?1 AND shot_id = ?2 AND (author_uid = ?3 OR owner_uid = ?3)").bind(c.req.param("did"), c.req.param("id"), me).run();
  return (r.meta?.changes ?? 0) ? new Response(null, { status: 204 }) : err(c, 404, "not_found");
});
