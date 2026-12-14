import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv, Env } from "../types.ts";
import { iso, uuid } from "../types.ts";
import { addDays, at, dayOf, isShootingWindow } from "../clock.ts";
import { body, clean, err, tagsSchema } from "../util.ts";
import { canSeeShotLocked, canSeeShotFull, canSeeShotPublic, areFriends, isPublicAccount, publicAccountSql, type ShotRow } from "../policy.ts";
import { hit } from "../limits.ts";
import { maxAdultBirthYear } from "../safety.ts";
import { signedUrl } from "../signing.ts";
import { hasExif, isJpeg, jpegSize } from "../exif.ts";
import { hasMp4Location, isMp4 } from "../mp4.ts";
import { userCard, userCardFor, userRow } from "../profile.ts";
import { publicShotJson } from "../public.ts";
import { deletePostSocial, socialSummary } from "./post_social.ts";
import { decoSummary } from "./post_decos.ts";
import { notifyFriendsPosted } from "../push.ts";
import { friendTeasers, myTeaser } from "./teasers.ts";
import { touchActive } from "./discover.ts";
import { momentFeaturesOn, momentWindow, syncPairs, takenInMoment } from "../moment.ts";

export const shotRoutes = new Hono<AppEnv>();
const TZ_DEFAULT = "Asia/Tokyo";
const DAILY_MAX = 3;
const KEEP_MS = 365 * 86_400_000;
/** 段階86:「まだ」の ぼかしの 絵の 一番 長い 辺(アプリは 24×32 を 送る)。これより 大きい 絵は 受けとらない(写真が もれない ように) */
export const BLUR_MAX_SIDE = 32;
/** 段階98:ひとことの 上限(字 = コードポイント。アプリの 欄と 同じ) */
export const CAPTION_MAX = 140;
/** 段階98:ひとことを 1行に そろえる(制御文字を けす ・ 改行 ・ タブは 空白 ・ 前後の 空白を けす ・ 140字で 切る)。空は null */
export function cleanCaption(raw: string | undefined | null): string | null {
  if (raw == null) return null;
  const one = clean(raw).replace(/[\t\n\r\u2028\u2029]+/g, " ").trim();
  const cut = Array.from(one).slice(0, CAPTION_MAX).join("").trim();
  return cut || null;
}
/** フィードに 付ける ひとこと(無い 時は キーを 付けない = 今の 返事を 変えない) */
const captionKey = (c: string | null | undefined) => (c ? { caption: c } : {});

/** 動画の 上限(720×960 ・ 約3.5Mbps ・ 10秒 約4.5MB に 余裕) */
export const VIDEO_MAX_BYTES = 6_000_000;

async function tzOf(env: Env, uid: string): Promise<string> { return (await env.DB.prepare("SELECT tz FROM users WHERE uid = ?1").bind(uid).first<{ tz: string }>())?.tz ?? TZ_DEFAULT; }
const url = (env: Env, key: string, now: Date) => signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, key, now);
const SHOT_COLS = "id, owner_uid, state, unlock_at, open_until, expires_at, full_key, blur_key, kept_until, pinned_at, taken_at, taken_day, tags_json, place_label, song_json, opened_at, posted_at, kept_at, kind, video_key, duration_ms, audience, public_hidden_at, caption, prompt_key";

async function myShot(env: Env, uid: string, id: string) {
  return await env.DB.prepare(`SELECT ${SHOT_COLS} FROM shots WHERE id = ?1 AND owner_uid = ?2 AND state != 'deleted'`).bind(id, uid).first<any>();
}

const createShot = z.object({ client_shot_id: z.string().min(8).max(64), tags: tagsSchema.default([]), place_label: z.string().max(20).optional(),
  song: z.object({ id: z.string().max(64), title: z.string().max(100), artist: z.string().max(100) }).optional(),
  // 動画(新しい アプリだけ 送る。送らない 古い アプリは 写真の まま)
  kind: z.enum(["photo", "video"]).default("photo"), durationMs: z.number().int().min(0).max(120_000).optional(),
  // 公開垢(0009):1枚ごとの 公開範囲。鍵垢は いつも friends(送っても 無視)・ 公開垢で 省略は public
  audience: z.enum(["friends", "public"]).optional(),
  // 段階98:ひとこと(1行 ・ 140字。古い アプリは 送らない)。長すぎる 生の 字は 断り、制御文字 ・ 改行を けして 140字で 切る
  caption: z.string().max(CAPTION_MAX * 4).optional(),
  // S118L:「お題で撮る」の お題の 日(YYYY-MM-DD)。撮った 日と 同じ 時 だけ のこす(ちがう 日 ・ 古い アプリは なし)
  promptKey: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional() });
/** S118L:のこす お題の 日(撮った 日と 同じ 時 だけ) */
export const promptKeyFor = (asked: string | undefined, day: string) => (asked && asked === day ? asked : null);
/** S118L:お題の 印(無い 時は キーを 付けない = 今の 返事を 変えない) */
const promptKeyOut = (k: string | null | undefined) => (k ? { promptKey: k } : {});
const audienceSchema = z.enum(["friends", "public"]);
/** 持ち主の 今の 公開 / 鍵 で 決まる 公開範囲(鍵垢は いつも friends) */
async function audienceFor(env: Env, owner: string, asked: "friends" | "public" | undefined, now: Date): Promise<"friends" | "public"> {
  if (!(await isPublicAccount(env, owner, now))) return "friends";
  return asked ?? "public";
}
/** 公開の 時 だけ 付ける キー(友だちだけ は キーなし = 鍵垢の 返事を 変えない) */
const audienceKey = (a: string | null | undefined) => (a === "public" ? { audience: "public" as const } : {});

// シャッターを 押した 時。サーバーの 時刻で 9:00〜24:00・今日 3枚までを 確かめる
shotRoutes.post("/shots", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, createShot);
  if (!b) return err(c, 400, "bad_input");
  const tz = await tzOf(c.env, me);
  // 二重送信は 時刻に かかわらず 同じ shot を 返す(24:00 の 直前に 作れたのに 返事が 届かず、0:00 すぎに 送りなおした 1枚が
  // lights_off で 黙って 消えない ように。F-G-01)。まだ ない 1枚だけ、撮れる 時間かを 見る
  const prev = await c.env.DB.prepare("SELECT id, unlock_at FROM shots WHERE owner_uid = ?1 AND client_shot_id = ?2").bind(me, b.client_shot_id).first<{ id: string; unlock_at: string }>();
  if (prev) return c.json({ shot_id: prev.id, unlock_at: prev.unlock_at });          // 二重送信
  if (!isShootingWindow(now, tz)) return err(c, 409, "lights_off");
  const day = dayOf(now, tz);
  const n = (await c.env.DB.prepare("SELECT COUNT(*) n FROM shots WHERE owner_uid = ?1 AND taken_day = ?2").bind(me, day).first<{ n: number }>())?.n ?? 0;
  if (n >= DAILY_MAX) return err(c, 409, "daily_limit");
  const id = uuid();
  const unlock = at(addDays(day, 1), "09:00", tz), openUntil = at(addDays(day, 1), "24:00", tz);
  const audience = await audienceFor(c.env, me, b.audience, now);
  await c.env.DB.prepare("INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, place_label, song_json, state, kind, duration_ms, audience, caption, prompt_key) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,'sealed',?12,?13,?14,?15,?16)")
    .bind(id, me, b.client_shot_id, iso(now), day, iso(unlock), iso(openUntil), iso(new Date(now.getTime() + 7 * 86_400_000)),
      JSON.stringify(b.tags.map((t) => clean(t))), b.place_label ? clean(b.place_label) : null, b.song ? JSON.stringify(b.song) : null,
      b.kind, b.kind === "video" ? (b.durationMs ?? null) : null, audience, cleanCaption(b.caption), promptKeyFor(b.promptKey, day)).run();
  return c.json({ shot_id: id, unlock_at: iso(unlock), ...audienceKey(audience) }, 201);
});

async function upload(c: any, which: "full" | "blur") {
  const me = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "upload", me, now))) return err(c, 429, "rate_limited");
  const s = await myShot(c.env, me, c.req.param("id"));
  if (!s || s.state === "deleted") return err(c, 404, "not_found");
  if (!(c.req.header("content-type") ?? "").startsWith("image/jpeg")) return err(c, 400, "bad_type");
  const buf = new Uint8Array(await c.req.arrayBuffer());
  if (buf.length > (which === "full" ? 4_000_000 : 16_000)) return err(c, 413, "too_large");
  if (!isJpeg(buf)) return err(c, 400, "bad_type");
  if (hasExif(buf)) return err(c, 400, "exif_not_allowed");                      // 位置情報が まざらない ように
  if (which === "blur") { const d = jpegSize(buf); if (d && Math.max(d.w, d.h) > BLUR_MAX_SIDE) return err(c, 413, "too_large"); }   // 段階86:友だちに 先に 見せる 絵は 小さい ものだけ
  const key = `shots/${me}/${s.id}/${which}.jpg`;
  await c.env.MEDIA.put(key, buf, { httpMetadata: { contentType: "image/jpeg" } });
  await c.env.DB.prepare(`UPDATE shots SET ${which}_key = ?2 WHERE id = ?1`).bind(s.id, key).run();
  return c.json({ ok: true });
}
shotRoutes.put("/shots/:id/full", (c) => upload(c, "full"));
shotRoutes.put("/shots/:id/blur", (c) => upload(c, "blur"));

// 動画の 本体(焼いた RETRO-8 の mp4)。本人の kind=video の 1枚だけ。full / blur は 今までどおり ポスターの JPEG。
// 2重(前と 裏で 2回 など)は 上書き しない(先に 置いた 1つの まま ・ 同じ 返事)
shotRoutes.put("/shots/:id/video", async (c) => {
  const me = c.get("uid");
  if (!(await hit(c.env, "upload", me, c.get("now")))) return err(c, 429, "rate_limited");
  const s = await myShot(c.env, me, c.req.param("id"));
  if (!s || s.kind !== "video") return err(c, 404, "not_found");
  if (!(c.req.header("content-type") ?? "").startsWith("video/mp4")) return err(c, 400, "bad_type");
  if (Number(c.req.header("content-length") ?? 0) > VIDEO_MAX_BYTES) return err(c, 413, "too_large");    // 読む 前に 断る
  if (s.video_key) return c.json({ ok: true });
  const buf = new Uint8Array(await c.req.arrayBuffer());
  if (buf.length > VIDEO_MAX_BYTES) return err(c, 413, "too_large");
  if (!isMp4(buf)) return err(c, 400, "bad_type");
  if (hasMp4Location(buf)) return err(c, 400, "location_not_allowed");             // 位置情報が まざらない ように
  const key = `shots/${me}/${s.id}/video.mp4`;
  await c.env.MEDIA.put(key, buf, { httpMetadata: { contentType: "video/mp4" } });
  await c.env.DB.prepare("UPDATE shots SET video_key = ?2 WHERE id = ?1 AND video_key IS NULL").bind(s.id, key).run();
  return c.json({ ok: true });
});

// 今日の 1枚を 撮った あと。ひらける 枚数 = 今日 撮った 枚数 − きのうから もう ひらいた 枚数
shotRoutes.post("/shots/open", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const tz = await tzOf(c.env, me);
  if (!isShootingWindow(now, tz)) return err(c, 409, "too_early");                 // 9:00 前は ひらけない
  const today = dayOf(now, tz), yday = addDays(today, -1);
  const took = (await c.env.DB.prepare("SELECT COUNT(*) n FROM shots WHERE owner_uid = ?1 AND taken_day = ?2").bind(me, today).first<{ n: number }>())?.n ?? 0;
  const opened = (await c.env.DB.prepare("SELECT COUNT(*) n FROM shots WHERE owner_uid = ?1 AND taken_day = ?2 AND opened_at IS NOT NULL").bind(me, yday).first<{ n: number }>())?.n ?? 0;
  if (took - opened <= 0) return c.json({ opened: null });
  const pool = (await c.env.DB.prepare("SELECT id FROM shots WHERE owner_uid = ?1 AND taken_day = ?2 AND state = 'sealed' AND full_key IS NOT NULL AND unlock_at <= ?3 AND open_until > ?3").bind(me, yday, iso(now)).all<{ id: string }>()).results ?? [];
  if (!pool.length) return c.json({ opened: null });
  const pick = pool[crypto.getRandomValues(new Uint32Array(1))[0] % pool.length];            // どれが ひらくかは ランダム
  await c.env.DB.prepare("UPDATE shots SET state = 'opened', opened_at = ?2 WHERE id = ?1").bind(pick.id, iso(now)).run();
  const s = await myShot(c.env, me, pick.id);
  return c.json({ opened: await shotJson(c.env, me, s, now) });
});

/** 動画の 3つの 項目。videoUrl は 写真の url と 同じ 見える 決まり(full が 見える 時 だけ ・ ぼかしの 間 ・ 友だち前 ・ 9:00 前 は null) */
async function videoFields(env: Env, s: any, fullVisible: boolean, now: Date) {
  const video = s.kind === "video";
  return { kind: video ? "video" : "photo", durationMs: video ? (s.duration_ms ?? null) : null,
    videoUrl: video && fullVisible && s.video_key ? await url(env, s.video_key, now) : null };
}

async function shotJson(env: Env, viewer: string, s: any, now: Date) {
  const full = await canSeeShotFull(env, viewer, s as ShotRow, now);
  return { id: s.id, state: s.state, takenAt: s.taken_at, unlockAt: s.unlock_at, tags: JSON.parse(s.tags_json), place: s.place_label,
    url: full && s.full_key ? await url(env, s.full_key, now) : null, pinned: !!s.pinned_at, kept: !!s.kept_at, ...(await videoFields(env, s, full, now)), ...audienceKey(s.audience),
    ...(viewer === s.owner_uid && s.public_hidden_at ? { publicHidden: true as const } : {}),
    ...(viewer === s.owner_uid ? captionKey(s.caption) : {}),
    ...(viewer === s.owner_uid ? promptKeyOut(s.prompt_key) : {}),                // S118L:自分の 1枚の お題
    ...(viewer === s.owner_uid && s.state === "posted" ? await decoSummary(env, viewer, s, now) : {}) };     // 段階109:自分の のせた 1枚の デコ(ある 時 だけ)          // 段階98:自分の 1枚の ひとこと   // 段階52:通報で 公開から 外れた 1枚(本人 だけ ・ 友だちには 見える まま)
}

shotRoutes.get("/shots/mine", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const day = c.req.query("day") ?? dayOf(now, await tzOf(c.env, me));
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) return err(c, 400, "bad_input");
  const rows = (await c.env.DB.prepare(`SELECT ${SHOT_COLS} FROM shots WHERE owner_uid = ?1 AND taken_day = ?2 AND state != 'deleted' ORDER BY taken_at`).bind(me, day).all<any>()).results ?? [];
  return c.json({ shots: await Promise.all(rows.map(async (r) => ({ ...(await shotJson(c.env, me, r, now)), hasFull: !!r.full_key, hasBlur: !!r.blur_key }))) });           // sealed は URL なし
});

function stateRoute(path: string, from: string[], to: string, extra: (c: any, s: any) => Promise<void> | void = () => {}) {
  shotRoutes.post(path, async (c) => {
    const me = c.get("uid"), now = c.get("now");
    const s = await myShot(c.env, me, String((c.req as any).param("id")));
    if (!s || !from.includes(s.state) || new Date(s.expires_at) <= now) return err(c, 404, "not_found");
    await extra(c, s);
    await c.env.DB.prepare(`UPDATE shots SET state = ?2${to === "posted" ? ", posted_at = ?3" : ""} WHERE id = ?1`).bind(...(to === "posted" ? [s.id, to, iso(now)] : [s.id, to])).run();
    return c.json({ ok: true });
  });
}
// のせた 時刻 = Friend に 出る 時刻。本文の audience(省略可)で その 1枚の 公開範囲も 決める(鍵垢の public は friends)
stateRoute("/shots/:id/post", ["opened", "private"], "posted", async (c, s) => {
  const raw = await c.req.json().catch(() => null);
  const asked = audienceSchema.safeParse(raw?.audience);
  if (asked.success) await c.env.DB.prepare("UPDATE shots SET audience = ?2 WHERE id = ?1").bind(s.id, await audienceFor(c.env, s.owner_uid, asked.data, c.get("now"))).run();   // 省略 ・ {} ・ 本文なし は 今の 値の まま
  if (!s.posted_at) await notifyFriendsPosted(c, s.owner_uid, s);            // 段階91:はじめて のせた 時 だけ 友だちへ(写真は 入れない)
});
stateRoute("/shots/:id/unpost", ["posted"], "private");
shotRoutes.post("/shots/:id/private", async (c) => {                                                       // 自分だけ:ぼかしも すぐ 消す
  const me = c.get("uid"), s = await myShot(c.env, me, c.req.param("id"));
  if (!s || !["opened", "posted", "private"].includes(s.state)) return err(c, 404, "not_found");
  if (s.blur_key) await c.env.MEDIA.delete(s.blur_key);
  await c.env.DB.prepare("UPDATE shots SET state = 'private', blur_key = NULL, pinned_at = NULL WHERE id = ?1").bind(s.id).run();
  return c.json({ ok: true });
});

// 1枚の 公開範囲を あとから 変える(本人 ・ opened / posted / private ・ 7日 以内)。鍵垢は public に できない
shotRoutes.post("/shots/:id/audience", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, z.object({ audience: audienceSchema }));
  if (!b) return err(c, 400, "bad_input");
  const s = await myShot(c.env, me, c.req.param("id"));
  if (!s || !["opened", "posted", "private"].includes(s.state) || new Date(s.expires_at) <= now) return err(c, 404, "not_found");
  if (b.audience === "public" && !(await isPublicAccount(c.env, me, now))) return err(c, 409, "private_account");
  await c.env.DB.prepare("UPDATE shots SET audience = ?2 WHERE id = ?1").bind(s.id, b.audience).run();
  return c.json({ ok: true, audience: b.audience });
});

shotRoutes.delete("/shots/:id", async (c) => {
  const me = c.get("uid"), s = await myShot(c.env, me, c.req.param("id"));
  if (!s) return err(c, 404, "not_found");
  const keys = [s.full_key, s.blur_key, s.video_key].filter((k: string | null): k is string => !!k);
  if (keys.length) await c.env.MEDIA.delete(keys);
  await c.env.DB.prepare("UPDATE shots SET state = 'deleted', full_key = NULL, blur_key = NULL, video_key = NULL, pinned_at = NULL, deleted_at = ?2 WHERE id = ?1").bind(s.id, iso(c.get("now"))).run();
  await deletePostSocial(c.env, "id = ?1", s.id);                                   // 段階91:コメント ・ シールも
  await c.env.DB.prepare("DELETE FROM teasers WHERE shot_id = ?1").bind(s.id).run();    // 段階95:予告も
  return new Response(null, { status: 204 });
});

// ピン(posted の 写真だけ・3枚まで)
shotRoutes.post("/shots/:id/pin", async (c) => {
  const me = c.get("uid"), s = await myShot(c.env, me, c.req.param("id"));
  if (!s || s.state !== "posted") return err(c, 404, "not_found");
  const n = (await c.env.DB.prepare("SELECT COUNT(*) n FROM shots WHERE owner_uid = ?1 AND pinned_at IS NOT NULL AND state = 'posted' AND id != ?2").bind(me, s.id).first<{ n: number }>())?.n ?? 0;
  if (n >= 3) return err(c, 409, "pin_limit");
  await c.env.DB.prepare("UPDATE shots SET pinned_at = ?2 WHERE id = ?1").bind(s.id, iso(c.get("now"))).run();
  return c.json({ ok: true });
});
shotRoutes.delete("/shots/:id/pin", async (c) => { await c.env.DB.prepare("UPDATE shots SET pinned_at = NULL WHERE id = ?1 AND owner_uid = ?2").bind(c.req.param("id"), c.get("uid")).run(); return new Response(null, { status: 204 }); });

// 1年のこす(1日1枚・自分だけ)
shotRoutes.post("/shots/:id/keep", async (c) => {
  const me = c.get("uid"), now = c.get("now"), s = await myShot(c.env, me, c.req.param("id"));
  if (!s || !["opened", "posted", "private"].includes(s.state)) return err(c, 404, "not_found");
  await c.env.DB.prepare("UPDATE shots SET kept_at = NULL, kept_until = NULL WHERE owner_uid = ?1 AND taken_day = ?2 AND id != ?3 AND kept_at IS NOT NULL").bind(me, s.taken_day, s.id).run();   // その日の ★は 移る
  await c.env.DB.prepare("UPDATE shots SET kept_at = ?2, kept_until = ?3 WHERE id = ?1").bind(s.id, iso(now), iso(new Date(now.getTime() + KEEP_MS))).run();
  return c.json({ ok: true });
});
shotRoutes.delete("/shots/:id/keep", async (c) => { await c.env.DB.prepare("UPDATE shots SET kept_at = NULL, kept_until = NULL WHERE id = ?1 AND owner_uid = ?2").bind(c.req.param("id"), c.get("uid")).run(); return new Response(null, { status: 204 }); });

// #で返す(Friend の posted の 写真だけ・数は 出さない)。公開の 道(フォロー ・ 知らない 人)では 返せない
shotRoutes.post("/shots/:id/replies", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, z.object({ tag: z.string().min(1).max(10) }));
  if (!b) return err(c, 400, "bad_input");
  const s = await c.env.DB.prepare(`SELECT ${SHOT_COLS} FROM shots WHERE id = ?1`).bind(c.req.param("id")).first<any>();
  if (!s || s.owner_uid === me || !(await areFriends(c.env, me, s.owner_uid)) || !(await canSeeShotFull(c.env, me, s, now))) return err(c, 404, "not_found");
  if (!(await hit(c.env, "reply", me, now))) return err(c, 429, "rate_limited");          // 段階52:#返しの 送りつけを 止める(60回/時)
  await c.env.DB.prepare("INSERT INTO tag_replies (id, shot_id, from_uid, tag, created_at) VALUES (?1,?2,?3,?4,?5)").bind(uuid(), s.id, me, clean(b.tag), iso(now)).run();
  return c.json({ ok: true }, 201);
});
shotRoutes.get("/shots/:id/replies", async (c) => {
  const me = c.get("uid");
  const s = await c.env.DB.prepare("SELECT owner_uid FROM shots WHERE id = ?1").bind(c.req.param("id")).first<{ owner_uid: string }>();
  if (!s) return err(c, 404, "not_found");
  const rows = (s.owner_uid === me
    ? await c.env.DB.prepare("SELECT id, tag, created_at, from_uid FROM tag_replies WHERE shot_id = ?1 ORDER BY created_at").bind(c.req.param("id")).all<any>()
    : await c.env.DB.prepare("SELECT id, tag, created_at, from_uid FROM tag_replies WHERE shot_id = ?1 AND from_uid = ?2 ORDER BY created_at").bind(c.req.param("id"), me).all<any>()).results ?? [];
  return c.json({ replies: rows.map((r) => ({ id: r.id, tag: r.tag, createdAt: r.created_at, from: s.owner_uid === me ? r.from_uid : "me" })) });
});

// ---- フィード ----
shotRoutes.get("/feed", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  await touchActive(c.env, me, now);                                                 // S116:Home を ひらいた 日(Lattag に いる 人の 順)
  const tz = await tzOf(c.env, me);
  if (!isShootingWindow(now, tz)) return c.json({ lights_off: true });                 // 0:00〜9:00 は 何も 返さない
  const today = dayOf(now, tz), yday = addDays(today, -1);
  const offset = Math.max(0, Number(c.req.query("cursor") ?? 0) || 0);
  const friendSql = "SELECT CASE WHEN uid_a = ?1 THEN uid_b ELSE uid_a END FROM friendships WHERE uid_a = ?1 OR uid_b = ?1";
  const hidden = "AND s.owner_uid NOT IN (SELECT muted FROM mutes WHERE muter = ?1) AND s.owner_uid NOT IN (SELECT blocked FROM blocks WHERE blocker = ?1) AND s.owner_uid NOT IN (SELECT blocker FROM blocks WHERE blocked = ?1)";
  const cols = SHOT_COLS.split(", ").map((x) => "s." + x).join(", ");

  const mine = (await c.env.DB.prepare(`SELECT ${SHOT_COLS} FROM shots WHERE owner_uid = ?1 AND taken_day = ?2 AND state != 'deleted' ORDER BY taken_at`).bind(me, yday).all<any>()).results ?? [];
  const posted = (await c.env.DB.prepare(`SELECT ${cols} FROM shots s WHERE s.owner_uid IN (${friendSql}) AND s.taken_day = ?2 AND s.state = 'posted' AND s.posted_at >= ?3 ${hidden} ORDER BY s.posted_at ASC LIMIT 31 OFFSET ?4`)
    .bind(me, yday, iso(at(today, "00:00", tz)), offset).all<any>()).results ?? [];
  const pending = (await c.env.DB.prepare(`SELECT ${cols} FROM shots s WHERE s.owner_uid IN (${friendSql}) AND s.taken_day = ?2 AND s.state IN ('sealed','opened') ${hidden} ORDER BY s.owner_uid, s.taken_at LIMIT 31 OFFSET ?3`)
    .bind(me, yday, offset).all<any>()).results ?? [];

  // S118L:First Take(撮った 人の tz の その 日の 10分 ・ 最初の 1枚)・ Sync(自分の ひらいた 1枚と 3分 以内 ・ 2人まで)。無い 時は キーを 付けない
  const tzCache = new Map<string, string>();
  const ownerTz = async (uid: string) => { if (!tzCache.has(uid)) tzCache.set(uid, await tzOf(c.env, uid)); return tzCache.get(uid)!; };
  const featureOn = momentFeaturesOn();
  // First Take に なるのは その 人の 10分の 中の 最初の 1枚 だけ(2枚目 以降は ふつうの 1枚)
  const firstIn = new Map<string, string | null>();
  const firstTakeId = async (uid: string, day: string) => {
    const k = uid + "|" + day;
    if (!firstIn.has(k)) {
      const w = momentWindow(day, await ownerTz(uid));
      const r = await c.env.DB.prepare("SELECT id FROM shots WHERE owner_uid = ?1 AND taken_day = ?2 AND taken_at >= ?3 AND taken_at < ?4 AND state != 'deleted' ORDER BY taken_at, id LIMIT 1")
        .bind(uid, day, iso(w.start), iso(w.end)).first<{ id: string }>();
      firstIn.set(k, r?.id ?? null);
    }
    return firstIn.get(k);
  };
  const momentKey = async (s: any) => (featureOn && s.taken_at && s.taken_day && takenInMoment(s.taken_at, s.taken_day, await ownerTz(s.owner_uid)) && (await firstTakeId(s.owner_uid, s.taken_day)) === s.id ? { inMoment: true as const } : {});
  const syncs = featureOn ? syncPairs(mine.filter((m) => ["opened", "posted", "private"].includes(m.state)), posted.slice(0, 30)) : new Map();
  const syncKey = (id: string) => { const m = syncs.get(id); return m ? { syncWith: m.id, syncAt: m.taken_at } : {}; };
  const owners = new Map<string, any>();
  const ownerCard = async (uid: string) => { if (!owners.has(uid)) { const u = await userRow(c.env, uid); owners.set(uid, u ? await userCard(c.env, u, now) : null); } return owners.get(uid); };
  const postedOut = [];
  for (const s of posted.slice(0, 30)) {
    if (!(await canSeeShotFull(c.env, me, s, now))) continue;
    postedOut.push({ id: s.id, owner: await ownerCard(s.owner_uid), url: await url(c.env, s.full_key, now), takenAt: s.taken_at, postedAt: s.posted_at, tags: JSON.parse(s.tags_json), place: s.place_label, song: s.song_json ? JSON.parse(s.song_json) : null,
      ...(await videoFields(c.env, s, true, now)), ...(await socialSummary(c.env, me, s.id, now)), ...captionKey(s.caption), ...(await decoSummary(c.env, me, s, now)),
      ...(await momentKey(s)), ...promptKeyOut(s.prompt_key), ...syncKey(s.id) });      // S118L     // 段階109:デコ(ある 時 だけ)     // 段階91:コメントの 数
  }
  const pendingOut = [];
  for (const s of pending.slice(0, 30)) {
    if (!(await canSeeShotLocked(c.env, me, s, now))) continue;
    // 段階86(F-C-05 を 上書き):まだの 1枚は BeReal の ように 写真だけ かくし、撮った 時刻 ・ タグ ・ 場所 ・ 曲は 先に 見せる。
    // 写真は 32px 以下の ぼかしの 絵(blurUrl)だけ。本物の url ・ 動画の URL は ひらく まで 出さない(▶ の 印の ため kind ・ 秒数 だけ)。
    // ぼかしが まだ 無い 1枚は blurUrl = null(アプリは 色の グラデーション)
    pendingOut.push({ id: s.id, owner: await ownerCard(s.owner_uid), blurUrl: s.blur_key ? await url(c.env, s.blur_key, now) : null, takenAt: s.taken_at,
      tags: JSON.parse(s.tags_json ?? "[]"), place: s.place_label, song: s.song_json ? JSON.parse(s.song_json) : null, ...(await videoFields(c.env, s, false, now)),
      ...captionKey(s.caption), ...(await momentKey(s)), ...promptKeyOut(s.prompt_key) });      // 段階98:ひとことも タグ ・ 曲と 同じく 先に 見せる ・ S118L
  }
  const more = posted.length > 30 || pending.length > 30;
  const meOut = await Promise.all(mine.map(async (s) => ({ ...(await shotJson(c.env, me, s, now)), ...(await momentKey(s)) })));
  const out: Record<string, unknown> = { me: meOut, posted: postedOut, pending: pendingOut, next: more ? String(offset + 30) : null };
  // S118L:きのうの First Take の 10分(だれかの 1枚が 入った 時 だけ ・ 見る 人の tz)
  if ([...meOut, ...postedOut, ...pendingOut].some((x: any) => x.inMoment)) { const w = momentWindow(yday, tz); out.moment = { day: yday, startAt: iso(w.start), endAt: iso(w.end) }; }
  // 段階95:予告(Home の 丸)。友だちの 分と 自分の 分(写真は 32px の ぼかし だけ ・ 1ページ目 だけ)。無い 時は キーを 付けない(今の 返事を 変えない)
  if (offset === 0) {
    const teasers = await friendTeasers(c.env, me, now, ownerCard), mineT = await myTeaser(c.env, me, now);
    if (teasers.length) out.teasers = teasers;
    if (mineT) out.myTeaser = mineT;
  }

  // 公開垢(0009):フォロー中で 友だちで ない 公開垢の、きのう 撮って 今日 のせた 公開の 写真(別の 配列 ・ 友だちの posted に まぜない)。
  // だれも フォローして いない 人には キーを 付けない(鍵垢の 返事を 変えない)
  if (await c.env.DB.prepare("SELECT 1 x FROM follows WHERE follower = ?1 LIMIT 1").bind(me).first()) {
    const fOffset = Math.max(0, Number(c.req.query("followedCursor") ?? 0) || 0);
    const followed = (await c.env.DB.prepare(`SELECT ${cols} FROM shots s WHERE s.owner_uid IN (SELECT followee FROM follows WHERE follower = ?1) AND s.owner_uid NOT IN (${friendSql})
        AND s.owner_uid IN (SELECT uid FROM users WHERE ${publicAccountSql("", "?5")})
        AND s.taken_day = ?2 AND s.state = 'posted' AND s.audience = 'public' AND s.public_hidden_at IS NULL AND s.full_key IS NOT NULL AND s.posted_at >= ?3 ${hidden} ORDER BY s.posted_at ASC, s.id ASC LIMIT 31 OFFSET ?4`)
      .bind(me, yday, iso(at(today, "00:00", tz)), fOffset, maxAdultBirthYear(now)).all<any>()).results ?? [];
    const pubOwners = new Map<string, any>();
    const pubCard = async (uid: string) => { if (!pubOwners.has(uid)) { const u = await userRow(c.env, uid); pubOwners.set(uid, u ? await userCardFor(c.env, u, now, "none") : null); } return pubOwners.get(uid); };   // 友だちで ない → タグは 空
    const followedOut = [];
    for (const s of followed.slice(0, 30)) {
      if (!(await canSeeShotPublic(c.env, me, s, now))) continue;
      const owner = await pubCard(s.owner_uid);
      if (!owner) continue;
      const { id, ...rest } = await publicShotJson(c.env, s, now);                                       // place は null
      followedOut.push({ id, owner, ...rest, comments: 0 });                                             // キーの 並びは posted と 同じ(段階91:フォロー中は コメントを 出さない)
    }
    out.followed = followedOut;
    out.followedNext = followed.length > 30 ? String(fOffset + 30) : null;
  }
  return c.json(out);
});
