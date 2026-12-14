import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { convId, iso, uuid } from "../types.ts";
import { body, clean, err } from "../util.ts";
import { areFriends, canReadConversation, canSeeProfile, canSendDM } from "../policy.ts";
import { hit } from "../limits.ts";
import { notifyLater } from "../push.ts";
import { userRow } from "../profile.ts";
import { isJpeg, stripJpegMetadata } from "../exif.ts";
import { jpegSize } from "../invite_card.ts";
import { signedUrl } from "../signing.ts";
import type { Env } from "../types.ts";
import { canSeePostSocial, postRefJson, shotRow } from "./post_social.ts";
import { copy } from "../copy.ts";

// 1対1の DM。Friend どうしだけ・読めるのは 送った 人と 受けとった 人だけ・送ってから 7日で 本当に 消える。
// 送り主は サーバーが ログインから 決める(端末から sender は 受けとらない=送ってきたら 400)。既読・入力中は 作らない。
// 段階82:写真(POST /dm/:uid/image ・ JPEG 1枚)。R2 の dm/<送った人>/<id>.jpg に 置き、読む 時に 2人 だけに 10分の 署名つき URL を 出す。
export const dmRoutes = new Hono<AppEnv>();
export const DM_TTL_MS = 7 * 86_400_000;
/** 段階82:DM の 写真の 上限(アプリは 長い 辺 1440px ・ 品質 0.8 で 1MB 前後) */
export const DM_IMAGE_MAX_BYTES = 3_000_000;

const imageUrl = (env: Env, key: string, now: Date) => signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, key, now);

/** 段階82:R2 の 写真を 消す(行を 消す 前に 呼ぶ)。読む 条件は 呼ぶ 側の SQL */
export async function deleteDmImages(env: Env, where: string, ...args: unknown[]): Promise<number> {
  const keys = ((await env.DB.prepare(`SELECT image_key FROM messages WHERE image_key IS NOT NULL AND (${where})`).bind(...args).all<{ image_key: string }>()).results ?? []).map((r) => r.image_key);
  if (keys.length) await env.MEDIA.delete(keys);
  return keys.length;
}

// 段階91:post = チャットで 送る 投稿(本文は 空 で よい)。送る 人と 受ける 人の 両方が 見られる 投稿 だけ
const sendBody = z.object({ client_msg_id: z.string().min(8).max(64), body: z.string(), post: z.object({ shotId: z.string().min(1).max(64) }).strict().optional() }).strict();      // strict:sender などの よけいな 項目は 400

dmRoutes.get("/dm", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const rows = (await c.env.DB.prepare(
    `SELECT m.conv_id, m.sender_uid, m.receiver_uid, m.body, m.image_key, m.post_shot_id, m.unsent_at, m.created_at FROM messages m
       JOIN (SELECT conv_id, MAX(created_at) AS t FROM messages WHERE (sender_uid = ?1 OR receiver_uid = ?1) AND expires_at > ?2 GROUP BY conv_id) l ON l.conv_id = m.conv_id AND l.t = m.created_at
       WHERE m.expires_at > ?2 ORDER BY m.created_at DESC LIMIT 100`).bind(me, iso(now)).all<any>()).results ?? [];
  const out = [];
  for (const r of rows) {
    const other = r.sender_uid === me ? r.receiver_uid : r.sender_uid;
    const u = await userRow(c.env, other);
    if (!u || !(await canSeeProfile(c.env, me, other))) continue;
    // 段階82:お知らせの「メッセージ」の 行(顔 ・ 最後の 1行 ・ 最後が 相手か ・ 写真か)
    out.push({ uid: other, name: u.display_name, handle: u.handle, lastAt: r.created_at, preview: Array.from(r.body as string).slice(0, 40).join(""),
      from: r.sender_uid === me ? "me" : "them", image: !!r.image_key, ...(r.post_shot_id ? { post: true } : {}), ...(r.unsent_at ? { unsent: true } : {}), avatarUrl: u.avatar_key ? await imageUrl(c.env, u.avatar_key, now) : null });
  }
  return c.json({ conversations: out });
});

dmRoutes.get("/dm/:uid", async (c) => {
  const me = c.get("uid"), other = c.req.param("uid"), now = c.get("now");
  // Friend どうしの 会話だけ(Friend を やめたら DM は 消える ので、Friend でない 人との 会話は 存在しない)
  if (!canReadConversation(me, other) || !(await canSeeProfile(c.env, me, other)) || !(await areFriends(c.env, me, other))) return err(c, 404, "not_found");
  const after = c.req.query("after") ?? "";
  const limit = Math.min(50, Math.max(1, Number(c.req.query("limit") ?? 50) || 50));
  const rows = (await c.env.DB.prepare("SELECT id, sender_uid, body, image_key, image_w, image_h, post_shot_id, unsent_at, created_at FROM messages WHERE conv_id = ?1 AND expires_at > ?2 AND created_at > ?3 ORDER BY created_at ASC LIMIT ?4")
    .bind(convId(me, other), iso(now), after, limit).all<any>()).results ?? [];
  // 段階91:取り消した 1通(after より 前の 分も)。端末は この id を 消して「取り消しました」の 行に する
  const unsent = (await c.env.DB.prepare("SELECT id, sender_uid, unsent_at FROM messages WHERE conv_id = ?1 AND expires_at > ?2 AND unsent_at IS NOT NULL ORDER BY unsent_at ASC LIMIT 500")
    .bind(convId(me, other), iso(now)).all<any>()).results ?? [];
  return c.json({ unsent: unsent.map((r) => ({ id: r.id, from: r.sender_uid === me ? "me" : "them", unsentAt: r.unsent_at })),
    messages: await Promise.all(rows.map(async (r) => r.unsent_at ? { id: r.id, from: r.sender_uid === me ? "me" : "them", body: "", createdAt: r.created_at, unsent: true } : ({ id: r.id, from: r.sender_uid === me ? "me" : "them", body: r.body, createdAt: r.created_at,
    ...(r.image_key ? { image: { url: await imageUrl(c.env, r.image_key, now), w: r.image_w ?? 0, h: r.image_h ?? 0 } } : {}),
    ...(r.post_shot_id ? { post: await postRefJson(c.env, me, r.post_shot_id, now) } : {}) }))) });     // 段階91:見られない 投稿は unavailable(URL なし)
});

dmRoutes.post("/dm/:uid", async (c) => {
  const me = c.get("uid"), other = c.req.param("uid"), now = c.get("now");
  const b = await body(c, sendBody);
  if (!b) return err(c, 400, "bad_input");
  const text = clean(b.body);
  if ((!text.trim() && !b.post) || Array.from(text).length > 500) return err(c, 400, "bad_input");
  if (!(await canSendDM(c.env, me, other))) return err(c, 404, "not_found");
  // 段階91:送る 投稿は 送る 人に 見えて いて、受ける 人にも 見える 時 だけ(持ち主の 友だち でない 人には 送れない)
  const post = b.post ? await shotRow(c.env, b.post.shotId) : null;
  if (b.post && !(await canSeePostSocial(c.env, me, post, now))) return err(c, 404, "post_not_found");
  if (b.post && !(await canSeePostSocial(c.env, other, post, now))) return err(c, 409, "post_not_visible");
  if (!(await hit(c.env, "dmDay", me, now)) || !(await hit(c.env, "dmMinute", me, now))) return err(c, 429, "rate_limited");
  const id = uuid();
  const created = iso(now), expires = iso(new Date(now.getTime() + DM_TTL_MS));
  try {
    await c.env.DB.prepare("INSERT INTO messages (id, conv_id, sender_uid, receiver_uid, client_msg_id, body, created_at, expires_at, post_shot_id, post_owner_uid) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10)")
      .bind(id, convId(me, other), me, other, b.client_msg_id, text, created, expires, post?.id ?? null, post?.owner_uid ?? null).run();
  } catch {                                                                    // 二重送信:前に 作った 1通を 返す
    const prev = await c.env.DB.prepare("SELECT id, created_at FROM messages WHERE sender_uid = ?1 AND client_msg_id = ?2").bind(me, b.client_msg_id).first<{ id: string; created_at: string }>();
    return c.json({ id: prev?.id, createdAt: prev?.created_at });
  }
  await notifyLater(c, other, "dm", me, { dmText: text.trim() ? text : copy("push.dmPost") });      // 段階82:本文を 入れる(200字まで)・ 段階91:投稿 だけ =「投稿を送りました」
  return c.json({ id, createdAt: created, ...(post ? { post: await postRefJson(c.env, me, post.id, now) } : {}) }, 201);
});

// 段階82:写真 1枚を 送る。本文は JPEG そのもの(Content-Type: image/jpeg)・ 送る 1通の 印は X-Client-Msg-Id(同じ 印は 2通に しない)。
// Exif ・ XMP ・ IPTC は ここでも 取る(位置情報を 2人の 外に 出さない)・ 縦横は JPEG から 読む ・ 3MB まで
dmRoutes.post("/dm/:uid/image", async (c) => {
  const me = c.get("uid"), other = c.req.param("uid"), now = c.get("now");
  const clientId = c.req.header("x-client-msg-id") ?? "";
  if (clientId.length < 8 || clientId.length > 64) return err(c, 400, "bad_input");
  if (!(c.req.header("content-type") ?? "").startsWith("image/jpeg")) return err(c, 400, "bad_type");
  if (Number(c.req.header("content-length") ?? 0) > DM_IMAGE_MAX_BYTES) return err(c, 413, "too_large");      // 読む 前に 断る
  if (!(await canSendDM(c.env, me, other))) return err(c, 404, "not_found");
  const prev = await c.env.DB.prepare("SELECT id, created_at FROM messages WHERE sender_uid = ?1 AND client_msg_id = ?2").bind(me, clientId).first<{ id: string; created_at: string }>();
  if (prev) return c.json({ id: prev.id, createdAt: prev.created_at });                    // 二重送信:R2 に 2回 置かない
  const raw = new Uint8Array(await c.req.arrayBuffer());
  if (raw.length > DM_IMAGE_MAX_BYTES) return err(c, 413, "too_large");
  if (!isJpeg(raw)) return err(c, 400, "bad_type");
  const jpeg = stripJpegMetadata(raw);
  const size = jpeg ? jpegSize(jpeg) : null;
  if (!jpeg || !size || size.w <= 0 || size.h <= 0) return err(c, 400, "bad_type");
  if (!(await hit(c.env, "dmImage", me, now)) || !(await hit(c.env, "dmDay", me, now)) || !(await hit(c.env, "dmMinute", me, now))) return err(c, 429, "rate_limited");
  const id = uuid(), key = `dm/${me}/${id}.jpg`;
  const created = iso(now), expires = iso(new Date(now.getTime() + DM_TTL_MS));
  await c.env.MEDIA.put(key, jpeg, { httpMetadata: { contentType: "image/jpeg" } });
  try {
    await c.env.DB.prepare("INSERT INTO messages (id, conv_id, sender_uid, receiver_uid, client_msg_id, body, image_key, image_w, image_h, created_at, expires_at) VALUES (?1,?2,?3,?4,?5,'',?6,?7,?8,?9,?10)")
      .bind(id, convId(me, other), me, other, clientId, key, size.w, size.h, created, expires).run();
  } catch {                                                                    // 同時に 2回 来た:先の 1通を 返し、置いた 写真は 消す
    await c.env.MEDIA.delete(key);
    const p2 = await c.env.DB.prepare("SELECT id, created_at FROM messages WHERE sender_uid = ?1 AND client_msg_id = ?2").bind(me, clientId).first<{ id: string; created_at: string }>();
    return c.json({ id: p2?.id, createdAt: p2?.created_at });
  }
  await notifyLater(c, other, "dm", me, { dmText: null });                    // 通知の 本文は「写真」
  return c.json({ id, createdAt: created, image: { url: await imageUrl(c.env, key, now), w: size.w, h: size.h } }, 201);
});

// 段階91:送信取り消し(送った 人 だけ ・ 時間の 制限なし)。本文 ・ 写真(R2)・ 送った 投稿を 消し、行は 取り消しの 印 として 7日 のこす。
// 届いた 通知は 取り消さない(APNs に 消す 道が なく、裏の 通知で 消す には アプリの 起こし方を 変える 必要が ある)
dmRoutes.delete("/dm/messages/:id", async (c) => {
  const me = c.get("uid"), id = c.req.param("id");
  await deleteDmImages(c.env, "id = ?1 AND sender_uid = ?2", id, me);   // 段階82:写真も
  const r = await c.env.DB.prepare("UPDATE messages SET body = '', image_key = NULL, image_w = NULL, image_h = NULL, post_shot_id = NULL, post_owner_uid = NULL, unsent_at = ?3 WHERE id = ?1 AND sender_uid = ?2 AND unsent_at IS NULL")
    .bind(id, me, iso(c.get("now"))).run();
  return (r.meta?.changes ?? 0) ? new Response(null, { status: 204 }) : err(c, 404, "not_found");
});
