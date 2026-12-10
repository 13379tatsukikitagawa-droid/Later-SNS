import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv, Env } from "../types.ts";
import { iso, uuid } from "../types.ts";
import { body, clean, err } from "../util.ts";
import type { Ctx } from "../util.ts";
import { areFriends, canSeeShotFull, viewerInDaylight, type ShotRow } from "../policy.ts";
import { hit } from "../limits.ts";
import { notify, type PushKind } from "../push.ts";
import { copy } from "../copy.ts";
import { userRow } from "../profile.ts";
import { signedUrl } from "../signing.ts";

// 段階91:友だちの 投稿の 右下の 縦の 列(BeReal の 形)。
//  ・コメント:その 投稿が 見える 人 みんなに 見える(300字 ・ 消せるのは 書いた 人 と 投稿の 持ち主)
//  ・シール:1人 1枚 / 投稿(形 + 短い ことば)。写真の 上の 好きな 位置に 貼る ・ 自分の 1枚は はがせる
//  ・チャットで 送る(DM の postRef):dm.ts。見る 時に 受けた 人が 見られるかを ここの canSeePostSocial で たしかめる
// 見える 決まりは フィードと 同じ:のせた(posted)1枚 ・ 持ち主の 友だち ・ ブロック なし ・ 見る 人の 9:00〜24:00(持ち主は いつも)。
export const postSocialRoutes = new Hono<AppEnv>();

export const COMMENT_MAX = 300;
/** シールの 種類(アプリの PostStickerKindV91 と 同じ 名前) */
export const STICKER_KINDS = ["suki", "saiko", "tensai", "emoi", "wakaru", "matteta"] as const;

const avatarUrl = (env: Env, key: string | null | undefined, now: Date) => (key ? signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, key, now) : Promise.resolve(null));

export async function shotRow(env: Env, id: string): Promise<(ShotRow & Record<string, any>) | null> {
  return await env.DB.prepare("SELECT * FROM shots WHERE id = ?1 AND state != 'deleted'").bind(id).first<any>();
}

/** この 人に この 投稿(コメント ・ シール ・ 送られた 投稿)を 見せて よいか。フィードの 友だちの posted と 同じ 決まり */
export async function canSeePostSocial(env: Env, viewer: string, s: (ShotRow & Record<string, any>) | null, now: Date): Promise<boolean> {
  if (!s || s.state !== "posted" || !s.full_key) return false;
  if (viewer === s.owner_uid) return true;
  if (!(await areFriends(env, viewer, s.owner_uid))) return false;          // 公開垢の フォローの 道では 出さない(友だち だけ)
  if (!(await canSeeShotFull(env, viewer, s, now))) return false;          // 期限 ・ ブロック
  return await viewerInDaylight(env, viewer, now);                         // 0:00〜9:00 は フィードも 何も 返さない
}

/** 見る 人から 見て ブロック どうしの 人 ・ 退会 / BAN の 人を のぞく SQL(?2 = 見る 人) */
const VISIBLE_AUTHOR = "author_uid NOT IN (SELECT blocked FROM blocks WHERE blocker = ?2) AND author_uid NOT IN (SELECT blocker FROM blocks WHERE blocked = ?2) AND author_uid IN (SELECT uid FROM users WHERE banned_at IS NULL AND deleted_at IS NULL)";

async function author(env: Env, uid: string, now: Date) {
  const u = await userRow(env, uid);
  return { uid, name: u?.display_name ?? copy("word.friend"), avatarUrl: await avatarUrl(env, u?.avatar_key, now) };
}

export async function commentsOf(env: Env, viewer: string, s: ShotRow, now: Date) {
  const rows = (await env.DB.prepare(`SELECT id, author_uid, text, created_at FROM post_comments WHERE shot_id = ?1 AND ${VISIBLE_AUTHOR} ORDER BY created_at ASC, id ASC LIMIT 200`)
    .bind(s.id, viewer).all<any>()).results ?? [];
  const cache = new Map<string, any>();
  const out = [];
  for (const r of rows) {
    if (!cache.has(r.author_uid)) cache.set(r.author_uid, await author(env, r.author_uid, now));
    out.push({ id: r.id, author: cache.get(r.author_uid), text: r.text, createdAt: r.created_at, mine: r.author_uid === viewer, canDelete: r.author_uid === viewer || s.owner_uid === viewer });
  }
  return out;
}

export async function commentCount(env: Env, viewer: string, shotId: string): Promise<number> {
  return (await env.DB.prepare(`SELECT COUNT(*) n FROM post_comments WHERE shot_id = ?1 AND ${VISIBLE_AUTHOR}`).bind(shotId, viewer).first<{ n: number }>())?.n ?? 0;
}

export async function stickersOf(env: Env, viewer: string, shotId: string, now: Date) {
  const rows = (await env.DB.prepare(`SELECT author_uid, kind, x, y, rot, created_at FROM post_stickers WHERE shot_id = ?1 AND ${VISIBLE_AUTHOR} ORDER BY created_at ASC LIMIT 100`)
    .bind(shotId, viewer).all<any>()).results ?? [];
  return await Promise.all(rows.map(async (r) => ({ author: await author(env, r.author_uid, now), kind: r.kind, x: r.x, y: r.y, rot: r.rot, createdAt: r.created_at, mine: r.author_uid === viewer })));
}

/** フィードの 1枚に 足す(コメントの 数 ・ シール) */
export async function socialSummary(env: Env, viewer: string, shotId: string, now: Date) {
  return { comments: await commentCount(env, viewer, shotId), stickers: await stickersOf(env, viewer, shotId, now) };
}

/** 投稿が 消えた:コメント ・ シールも 消す(where は shots の 条件 ・ 例「state = 'deleted'」) */
export async function deletePostSocial(env: Env, shotWhere: string, ...args: unknown[]): Promise<void> {
  await env.DB.prepare(`DELETE FROM post_comments WHERE shot_id IN (SELECT id FROM shots WHERE ${shotWhere})`).bind(...args).run();
  await env.DB.prepare(`DELETE FROM post_stickers WHERE shot_id IN (SELECT id FROM shots WHERE ${shotWhere})`).bind(...args).run();
}

/**
 * 段階91:持ち主への 通知(コメント ・ シール)。DM と 同じ 形:題 = 送った 人の 名前 ・ 本文 = 中身 ・ 投稿ごとに まとめる ・
 * mutable-content で 端末の 拡張が 顔を つける(senderName ・ senderAvatar)。あとで 共通の 通知の 道に かえる 時は ここ 1か所。
 */
export async function notifyPostOwner(c: Ctx, s: ShotRow, kind: Extract<PushKind, "comment" | "sticker">, fromUid: string, text: string | null): Promise<void> {
  if (s.owner_uid === fromUid) return;
  const job = (async () => {
    try {
      const now = new Date(), from = await userRow(c.env, fromUid);
      const name = from?.display_name ?? copy("word.friend");
      const avatar = from?.avatar_key ? await signedUrl(c.env.API_ORIGIN, c.env.MEDIA_SIGNING_SECRET, from.avatar_key, now) : null;
      const t = Array.from((text ?? "").trim());
      const bodyText = kind === "comment" ? copy("push.comment", { text: t.length > 120 ? t.slice(0, 119).join("") + "…" : t.join("") }) : copy("push.sticker");
      const thread = `post.${s.id}`;
      // 拡張が 読む 値:今の DM と 同じ senderName ・ senderAvatar と、共通の 形の lt.*(段階91 の 人の 通知)
      await notify(c.env, s.owner_uid, kind, name, fromUid, now, { text: { title: name, body: bodyText }, threadId: thread, mutable: true,
        data: { senderName: name, shotId: s.id, "lt.kind": kind, "lt.from": fromUid, "lt.name": name, "lt.thread": thread,
          ...(avatar ? { senderAvatar: avatar, "lt.avatar": avatar } : {}) } });
    } catch (e) { console.error(JSON.stringify({ r: "push_err", kind, msg: String((e as any)?.message ?? e).slice(0, 120) })); }
  })();
  let ctx: { waitUntil(p: Promise<unknown>): void } | null = null;
  try { ctx = c.executionCtx; } catch { ctx = null; }
  if (ctx) ctx.waitUntil(job); else await job;
}

// ---- コメント ----

postSocialRoutes.get("/shots/:id/comments", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const s = await shotRow(c.env, c.req.param("id"));
  if (!s || !(await canSeePostSocial(c.env, me, s, now))) return err(c, 404, "not_found");
  const comments = await commentsOf(c.env, me, s, now);
  return c.json({ comments, count: comments.length });
});

const commentBody = z.object({ client_id: z.string().min(8).max(64), text: z.string() }).strict();

postSocialRoutes.post("/shots/:id/comments", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, commentBody);
  if (!b) return err(c, 400, "bad_input");
  const text = clean(b.text).trim();
  if (!text || Array.from(text).length > COMMENT_MAX) return err(c, 400, "bad_input");
  const s = await shotRow(c.env, c.req.param("id"));
  if (!s || !(await canSeePostSocial(c.env, me, s, now))) return err(c, 404, "not_found");
  const prev = await c.env.DB.prepare("SELECT id, created_at FROM post_comments WHERE author_uid = ?1 AND client_id = ?2").bind(me, b.client_id).first<{ id: string; created_at: string }>();
  if (prev) return c.json({ comment: { id: prev.id, author: await author(c.env, me, now), text, createdAt: prev.created_at, mine: true, canDelete: true } });   // 二重送信
  if (!(await hit(c.env, "comment", me, now)) || !(await hit(c.env, "commentMinute", me, now))) return err(c, 429, "rate_limited");
  const id = uuid(), created = iso(now);
  try {
    await c.env.DB.prepare("INSERT INTO post_comments (id, shot_id, owner_uid, author_uid, client_id, text, created_at) VALUES (?1,?2,?3,?4,?5,?6,?7)")
      .bind(id, s.id, s.owner_uid, me, b.client_id, text, created).run();
  } catch {
    const p2 = await c.env.DB.prepare("SELECT id, created_at FROM post_comments WHERE author_uid = ?1 AND client_id = ?2").bind(me, b.client_id).first<{ id: string; created_at: string }>();
    return c.json({ comment: { id: p2?.id, author: await author(c.env, me, now), text, createdAt: p2?.created_at, mine: true, canDelete: true } });
  }
  await notifyPostOwner(c, s, "comment", me, text);
  return c.json({ comment: { id, author: await author(c.env, me, now), text, createdAt: created, mine: true, canDelete: true } }, 201);
});

postSocialRoutes.delete("/shots/:id/comments/:cid", async (c) => {
  const me = c.get("uid");
  const r = await c.env.DB.prepare("DELETE FROM post_comments WHERE id = ?1 AND shot_id = ?2 AND (author_uid = ?3 OR owner_uid = ?3)").bind(c.req.param("cid"), c.req.param("id"), me).run();
  return (r.meta?.changes ?? 0) ? new Response(null, { status: 204 }) : err(c, 404, "not_found");
});

// ---- シール ----

postSocialRoutes.get("/shots/:id/stickers", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const s = await shotRow(c.env, c.req.param("id"));
  if (!s || !(await canSeePostSocial(c.env, me, s, now))) return err(c, 404, "not_found");
  return c.json({ stickers: await stickersOf(c.env, me, s.id, now) });
});

const stickerBody = z.object({ kind: z.enum(STICKER_KINDS), x: z.number().min(0).max(1), y: z.number().min(0).max(1), rot: z.number().min(-20).max(20) }).strict();

postSocialRoutes.put("/shots/:id/stickers/mine", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, stickerBody);
  if (!b) return err(c, 400, "bad_input");
  const s = await shotRow(c.env, c.req.param("id"));
  if (!s || !(await canSeePostSocial(c.env, me, s, now))) return err(c, 404, "not_found");
  if (!(await hit(c.env, "sticker", me, now))) return err(c, 429, "rate_limited");
  const had = await c.env.DB.prepare("SELECT 1 x FROM post_stickers WHERE shot_id = ?1 AND author_uid = ?2").bind(s.id, me).first();
  // 1人 1枚:前の 1枚は 貼りかえ(通知は はじめて 貼った 時 だけ)
  await c.env.DB.prepare(`INSERT INTO post_stickers (shot_id, owner_uid, author_uid, kind, x, y, rot, created_at) VALUES (?1,?2,?3,?4,?5,?6,?7,?8)
      ON CONFLICT (shot_id, author_uid) DO UPDATE SET kind = excluded.kind, x = excluded.x, y = excluded.y, rot = excluded.rot`)
    .bind(s.id, s.owner_uid, me, b.kind, b.x, b.y, b.rot, iso(now)).run();
  if (!had) await notifyPostOwner(c, s, "sticker", me, null);
  return c.json({ sticker: { author: await author(c.env, me, now), kind: b.kind, x: b.x, y: b.y, rot: b.rot, createdAt: iso(now), mine: true } }, had ? 200 : 201);
});

postSocialRoutes.delete("/shots/:id/stickers/mine", async (c) => {
  const r = await c.env.DB.prepare("DELETE FROM post_stickers WHERE shot_id = ?1 AND author_uid = ?2").bind(c.req.param("id"), c.get("uid")).run();
  return (r.meta?.changes ?? 0) ? new Response(null, { status: 204 }) : err(c, 404, "not_found");
});

// ---- チャットで 送った 投稿(dm.ts から) ----

/** DM の 1通に 付いた 投稿。見る 人が 見られる 時 だけ 写真の URL(見られない = unavailable ・ URL も 持ち主も 出さない) */
export async function postRefJson(env: Env, viewer: string, shotId: string, now: Date) {
  const s = await shotRow(env, shotId);
  if (!s || !(await canSeePostSocial(env, viewer, s, now))) return { shotId, unavailable: true as const };
  const o = await userRow(env, s.owner_uid);
  return { shotId, ownerUid: s.owner_uid, ownerName: o?.display_name ?? copy("word.friend"), ownerAvatarUrl: await avatarUrl(env, o?.avatar_key, now),
    url: await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, s.full_key!, now), kind: s.kind === "video" ? "video" : "photo", takenAt: s.taken_at };
}
