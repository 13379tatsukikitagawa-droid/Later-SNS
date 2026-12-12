import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { HANDLE_RE, RESERVED_HANDLES, iso } from "../types.ts";
import { body, clean, err, tagsSchema } from "../util.ts";
import { deleteCards } from "../invite_card.ts";
import { COVER_STATE_SQL, coverOf, deletePrefix, isNameEmoji, userCard, userRow } from "../profile.ts";
import { hasExif, isJpeg, stripJpegMetadata } from "../exif.ts";
import { hit } from "../limits.ts";
import { signedUrl } from "../signing.ts";
import { sendPushDetailed } from "../apns.ts";
import { deleteDmImages } from "./dm.ts";
import { PREF_KEYS, readPrefsWithTime, writePrefs } from "../prefs.ts";
import { setNameKey } from "../namesearch.ts";
import type { Ctx } from "../util.ts";
import { isAdultBirthYear, isBirthYear, isReservedName, saveBirthYear } from "../safety.ts";

export const meRoutes = new Hono<AppEnv>();

const TERMS_VERSION_RE = /^\d{4}-\d{2}-\d{2}$/;
const tagObj = z.object({ t: z.string().min(1).max(10), c: z.string().max(2).optional() });
const createMe = z.object({ handle: z.string(), display_name: z.string().min(1).max(20), tags: z.array(tagObj).max(3).default([]), terms_version: z.string().regex(TERMS_VERSION_RE) });

const handleOk = (h: string) => HANDLE_RE.test(h) && !RESERVED_HANDLES.has(h);

meRoutes.get("/handles/:handle/available", async (c) => {
  const h = c.req.param("handle").toLowerCase();
  if (!handleOk(h)) return c.json({ available: false, reason: "invalid" });
  const r = await c.env.DB.prepare("SELECT 1 x FROM users WHERE handle = ?1").bind(h).first();
  return c.json({ available: !r });
});

// はじめての 設定。規約に 同意して いないと 作れない
meRoutes.post("/me", async (c) => {
  const uid = c.get("uid");
  const b = await body(c, createMe);
  if (!b) return err(c, 400, "bad_input");
  const handle = b.handle.toLowerCase();
  if (!handleOk(handle)) return err(c, 400, "bad_handle");
  const name = clean(b.display_name).trim();
  if (!name) return err(c, 400, "bad_input");
  if (isReservedName(name)) return err(c, 400, "reserved_name");                         // 段階52:「Lattag」「運営」「公式」「admin」を ふくむ 名前は 運営に 見えるので 使えない
  const exists = await c.env.DB.prepare("SELECT 1 x FROM users WHERE uid = ?1").bind(uid).first();
  if (exists) return err(c, 409, "already_created");
  try {
    await c.env.DB.prepare("INSERT INTO users (uid, handle, display_name, tags_json, terms_version, created_at) VALUES (?1,?2,?3,?4,?5,?6)")
      .bind(uid, handle, name, JSON.stringify(b.tags), b.terms_version, iso(c.get("now"))).run();
  } catch { return err(c, 409, "handle_taken"); }
  await setNameKey(c.env, uid, name);                                       // 0014:名前で さがす 用の 形
  return c.json({ uid, handle, name }, 201);
});

meRoutes.get("/me", async (c) => {
  const uid = c.get("uid"), now = c.get("now");
  const u = await userRow(c.env, uid);
  if (!u) return err(c, 404, "not_found");
  const rows = (await c.env.DB.prepare("SELECT id, full_key, taken_at, tags_json, place_label, pinned_at, kept_at FROM shots WHERE owner_uid = ?1 AND state != 'deleted' AND (pinned_at IS NOT NULL OR kept_at IS NOT NULL) AND full_key IS NOT NULL ORDER BY taken_at DESC").bind(uid).all<any>()).results ?? [];
  const mk = async (r: any) => ({ id: r.id, url: await signedUrl(c.env.API_ORIGIN, c.env.MEDIA_SIGNING_SECRET, r.full_key, now), takenAt: r.taken_at, tags: JSON.parse(r.tags_json), place: r.place_label });
  const cover = await coverOf(c.env, u, now);                              // 出せない カバー(のせて いない・ない 写真)は ID も null(見えない カバーを 指さない)
  const extra = await c.env.DB.prepare("SELECT visibility, birth_year FROM users WHERE uid = ?1").bind(uid).first<{ visibility: string; birth_year: number | null }>();
  // 公開垢の 時 だけ 付く(鍵は キーなし)。生まれ年で 18歳 以上と 言えない 人は 公開に 見えないので 付けない(policy.ts の isPublicAccount と 同じ)。
  // アプリは 鍵と 出し、公開に する 時に 生まれ年を 聞く(PUT /me/visibility が 403 age ・ needsBirthYear)
  const pub = extra?.visibility === "public" && isAdultBirthYear(extra.birth_year, now) ? { visibility: "public" as const } : {};
  const by = extra?.birth_year != null ? { birthYear: extra.birth_year } : {};            // 段階52:入れた 人 だけ(本人に だけ 返す ・ 公開の 切りかえで 聞くか 決める)
  // 段階79:アイコンの 元の 印(アプリが 送った X-Avatar-Src)と、運営が 消した か(avatarCleared)。アプリは これで「サーバーに 無い ・ 古い」を 見て 送りなおす
  return c.json({ ...(await userCard(c.env, u, now)), avatarSrc: avatarSrcOf(u.avatar_key), avatarCleared: !u.avatar_key && !!u.avatar_updated_at, nameEmoji: u.name_emoji, coverPhotoId: cover.coverUrl && !u.cover_key ? u.cover_shot_id : null, coverUploaded: !!u.cover_key, ...cover, tz: u.tz, createdAt: u.created_at, pins: await Promise.all(rows.filter((r) => r.pinned_at).map(mk)), kept: await Promise.all(rows.filter((r) => r.kept_at).map(mk)), ...pub, ...by });
});

const patchMe = z.object({ display_name: z.string().min(1).max(20).optional(), tags: z.array(tagObj).max(3).optional(), handle: z.string().optional(),
  coverPhotoId: z.string().max(64).nullable().optional(), nameEmoji: z.string().max(8).optional(), setup: z.boolean().optional(),
  birth_year: z.number().int().optional() });                                                 // 段階52(決定 6):公開に する 前に 1回 だけ(書きかえは 409)
const HANDLE_CHANGE_DAYS = 14;
/** はじめての 設定の とちゅうと みなす 長さ(登録 = POST /me から) */
export const SETUP_WINDOW_HOURS = 24;
/** アプリの HandleService.claim(initialSetup:)と 同じ 考え:はじめての 設定の とちゅうの 変更は 14日の 数に 入れない。
 *  アプリが setup: true を 送り、まだ 1回も @ID を 変えて いない(handle_changed_at が 空)・登録から SETUP_WINDOW_HOURS 以内 の 時だけ */
export const isSetupChange = (setup: boolean | undefined, u: { handle_changed_at: string | null; created_at: string }, now: Date) => {
  if (setup !== true || u.handle_changed_at) return false;
  const age = now.getTime() - new Date(u.created_at).getTime();
  return Number.isFinite(age) && age >= 0 && age < SETUP_WINDOW_HOURS * 3_600_000;
};
meRoutes.patch("/me", async (c) => {
  const uid = c.get("uid");
  const b = await body(c, patchMe);
  if (!b) return err(c, 400, "bad_input");
  // 段階52:先に ぜんぶ 確かめる(だめなら 何も 書かない)。名前 ・ タグは 変わる 時だけ 数える(同じ 値の 送りなおしは 数えない)
  const newName = b.display_name !== undefined ? clean(b.display_name).trim() : undefined;
  if (newName !== undefined && !newName) return err(c, 400, "bad_input");
  const prof = await c.env.DB.prepare("SELECT display_name, tags_json, birth_year FROM users WHERE uid = ?1").bind(uid).first<{ display_name: string; tags_json: string; birth_year: number | null }>();
  const nameChanges = newName !== undefined && newName !== prof?.display_name;
  const tagsChange = b.tags !== undefined && JSON.stringify(b.tags) !== prof?.tags_json;
  if (nameChanges && isReservedName(newName!)) return err(c, 400, "reserved_name");
  if (b.birth_year !== undefined && !isBirthYear(b.birth_year, c.get("now"))) return err(c, 400, "bad_birth_year");          // 4桁 ・ 1900〜今年
  if (b.birth_year !== undefined && prof?.birth_year != null && prof.birth_year !== b.birth_year) return err(c, 409, "birth_year_locked");   // 1回 だけ
  if ((nameChanges || tagsChange) && !(await hit(c.env, "profileEdit", uid, c.get("now")))) return err(c, 429, "rate_limited");
  if (b.handle !== undefined) {                                           // @ID を かえる(14日に 1回・ほかの 人と かぶらない)
    const handle = b.handle.toLowerCase();
    if (!handleOk(handle)) return err(c, 400, "bad_handle");
    const cur = await c.env.DB.prepare("SELECT handle, handle_changed_at, created_at FROM users WHERE uid = ?1").bind(uid).first<{ handle: string; handle_changed_at: string | null; created_at: string }>();
    if (cur && cur.handle !== handle) {
      const now = c.get("now");
      if (isSetupChange(b.setup, cur, now)) {                              // はじめての 設定の とちゅう:too_soon も 出さず、14日の 数も 始めない
        try { await c.env.DB.prepare("UPDATE users SET handle = ?2 WHERE uid = ?1").bind(uid, handle).run(); }
        catch { return err(c, 409, "handle_taken"); }
      } else {
        if (cur.handle_changed_at && now.getTime() - new Date(cur.handle_changed_at).getTime() < HANDLE_CHANGE_DAYS * 86_400_000) return err(c, 409, "too_soon");
        try { await c.env.DB.prepare("UPDATE users SET handle = ?2, handle_changed_at = ?3 WHERE uid = ?1").bind(uid, handle, iso(now)).run(); }
        catch { return err(c, 409, "handle_taken"); }
      }
    }
  }
  // v161:カバーは「自分が のせた 写真」だけ(shots.id か、アプリの 写真の ID = client_shot_id)。F-E-01:posted だけ(自分だけ・ひらいただけは 不可)。nameEmoji は 決まった 6つか 空だけ
  if (b.nameEmoji !== undefined && !isNameEmoji(b.nameEmoji)) return err(c, 400, "bad_emoji");
  let coverId: string | null | undefined, coverRejected = false;
  if (b.coverPhotoId !== undefined) {
    if (b.coverPhotoId === null) coverId = null;
    else {
      const s = await c.env.DB.prepare(`SELECT id FROM shots WHERE owner_uid = ?1 AND (id = ?2 OR client_shot_id = ?2) AND ${COVER_STATE_SQL}`).bind(uid, b.coverPhotoId).first<{ id: string }>();
      if (s) coverId = s.id;
      else coverRejected = true;                                                 // ほかの 人の 写真・ない 写真・のせて いない 写真は カバーに しない。ほかの 項目の 保存は 止めない(今の カバーは そのまま)
    }
  }
  if (coverId !== undefined) {                                                  // 段階96:のせた 写真に する / はずす と、写真から えらんだ カバーは 消す(どちらか 1つ)
    const old = await c.env.DB.prepare("SELECT cover_key FROM users WHERE uid = ?1").bind(uid).first<{ cover_key: string | null }>();
    await c.env.DB.prepare("UPDATE users SET cover_shot_id = ?2, cover_key = NULL WHERE uid = ?1").bind(uid, coverId).run();
    if (old?.cover_key) await c.env.MEDIA.delete(old.cover_key);
  }
  if (b.nameEmoji !== undefined) await c.env.DB.prepare("UPDATE users SET name_emoji = ?2 WHERE uid = ?1").bind(uid, b.nameEmoji).run();
  if (nameChanges) { await c.env.DB.prepare("UPDATE users SET display_name = ?2 WHERE uid = ?1").bind(uid, newName).run(); await setNameKey(c.env, uid, newName!); }
  if (tagsChange) await c.env.DB.prepare("UPDATE users SET tags_json = ?2 WHERE uid = ?1").bind(uid, JSON.stringify(b.tags)).run();
  if (b.birth_year !== undefined) {                                                              // 公開垢が 18歳未満の 年を 入れたら 鍵に もどる(safety.ts)
    const bad = await saveBirthYear(c.env, uid, b.birth_year, c.get("now"));
    if (bad) return err(c, bad === "birth_year_locked" ? 409 : 400, bad);
  }
  return c.json(coverRejected ? { ok: true, coverRejected: true } : { ok: true });            // 古い アプリは coverRejected を 見ない(ok だけ 見る)
});

meRoutes.put("/me/avatar", async (c) => {
  const uid = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "upload", uid, now))) return err(c, 429, "rate_limited");
  if (!(c.req.header("content-type") ?? "").startsWith("image/jpeg")) return err(c, 400, "bad_type");
  const raw = new Uint8Array(await c.req.arrayBuffer());
  if (raw.length > 2_000_000) return err(c, 413, "too_large");
  if (!isJpeg(raw)) return err(c, 400, "bad_type");
  // 段階79:アイコンは Exif を 断らずに 取りのぞく(iOS の JPEG には いつも 小さな Exif が 入る → 前は 400 で 1枚も のらなかった)
  const buf = hasExif(raw) ? stripJpegMetadata(raw) : raw;
  if (!buf || hasExif(buf)) return err(c, 400, "exif_not_allowed");
  const u = await userRow(c.env, uid);
  const version = now.getTime();
  const src = avatarSrcHeader(c.req.header("x-avatar-src"));
  const key = `avatars/${uid}/${version}${src ? `-${src}` : ""}.jpg`;
  await c.env.MEDIA.put(key, buf, { httpMetadata: { contentType: "image/jpeg" } });
  if (u?.avatar_key && u.avatar_key !== key) await c.env.MEDIA.delete(u.avatar_key);   // 古い ものは 消す
  await c.env.DB.prepare("UPDATE users SET avatar_key = ?2, avatar_updated_at = ?3 WHERE uid = ?1").bind(uid, key, iso(now)).run();
  return c.json({ ok: true, avatarSrc: src });
});

/** 段階96:カバーを 写真(端末の ライブラリ)から。JPEG ・ 2MB まで ・ Exif は 取りのぞく。のせた 写真の カバーは はずす(どちらか 1つ)。
 *  見せるのは 本人と Friend だけ(coverForViewer)。前の ファイルは 消す */
meRoutes.put("/me/cover", async (c) => {
  const uid = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "upload", uid, now))) return err(c, 429, "rate_limited");
  if (!(c.req.header("content-type") ?? "").startsWith("image/jpeg")) return err(c, 400, "bad_type");
  const raw = new Uint8Array(await c.req.arrayBuffer());
  if (raw.length > 2_000_000) return err(c, 413, "too_large");
  if (!isJpeg(raw)) return err(c, 400, "bad_type");
  const buf = hasExif(raw) ? stripJpegMetadata(raw) : raw;
  if (!buf || hasExif(buf)) return err(c, 400, "exif_not_allowed");
  const old = await c.env.DB.prepare("SELECT cover_key FROM users WHERE uid = ?1").bind(uid).first<{ cover_key: string | null }>();
  const key = `covers/${uid}/${now.getTime()}.jpg`;
  await c.env.MEDIA.put(key, buf, { httpMetadata: { contentType: "image/jpeg" } });
  await c.env.DB.prepare("UPDATE users SET cover_key = ?2, cover_shot_id = NULL WHERE uid = ?1").bind(uid, key).run();
  if (old?.cover_key && old.cover_key !== key) await c.env.MEDIA.delete(old.cover_key);
  return c.json({ ok: true });
});

/** 段階79:アプリが 送る アイコンの 元の 印(元の 写真の SHA-256 の 頭 32字 ・ 16進)。形が ちがえば 無し */
export const avatarSrcHeader = (h: string | undefined): string | null => {
  const s = (h ?? "").trim().toLowerCase();
  return /^[0-9a-f]{16,64}$/.test(s) ? s.slice(0, 32) : null;
};
/** R2 の キー(avatars/<uid>/<時刻>-<印>.jpg)から 印を 読む。古い キー(印 なし)は null */
export const avatarSrcOf = (key: string | null): string | null => (key ? /\/\d+-([0-9a-f]{16,32})\.jpg$/.exec(key)?.[1] ?? null : null);

meRoutes.delete("/devices", async (c) => {                                  // ログアウトで この 端末への 通知を 止める
  const b = await body(c, z.object({ token: z.string().min(16).max(200) }));
  if (!b) return err(c, 400, "bad_input");
  await c.env.DB.prepare("DELETE FROM devices WHERE uid = ?1 AND token = ?2").bind(c.get("uid"), b.token).run();
  return c.json({ ok: true });
});

const deviceBody = z.object({ token: z.string().min(16).max(200), env: z.enum(["development", "production"]).default("production") });
meRoutes.post("/devices", async (c) => {
  const b = await body(c, deviceBody);
  if (!b) return err(c, 400, "bad_input");
  await c.env.DB.prepare("INSERT INTO devices (uid, token, env, updated_at) VALUES (?1,?2,?3,?4) ON CONFLICT(uid, token) DO UPDATE SET env = ?3, updated_at = ?4")
    .bind(c.get("uid"), b.token, b.env, iso(c.get("now"))).run();
  return c.json({ ok: true });
});

// F-G-02:通知の 種類ごとの オン・オフ。GET = 今の 値(行が なければ 初期値)。PUT / POST = 来た キーだけ 上書き(アプリは POST を 使う)
const prefsBody = z.object(Object.fromEntries(PREF_KEYS.map((k) => [k, z.boolean().optional()])) as Record<(typeof PREF_KEYS)[number], z.ZodOptional<z.ZodBoolean>>);
// updatedAt:一度も 保存して いない 人は null(アプリが「まだ 決めて いない」と「ぜんぶ オン」を 見分けて、端末の スイッチを 上書きしない ため)
meRoutes.get("/prefs", async (c) => c.json(await readPrefsWithTime(c.env, c.get("uid"))));
const savePrefs = async (c: Ctx) => {
  const b = await body(c, prefsBody);
  if (!b) return err(c, 400, "bad_input");
  const patch: Partial<Record<(typeof PREF_KEYS)[number], boolean>> = {};
  for (const k of PREF_KEYS) { const v = b[k]; if (v !== undefined) patch[k] = v; }
  const at = iso(c.get("now"));
  return c.json({ ...(await writePrefs(c.env, c.get("uid"), patch, at)), updatedAt: at });
};
meRoutes.put("/prefs", savePrefs);
meRoutes.post("/prefs", savePrefs);

// アカウントを 消す。R2 → D1 の ぜんぶ(DM も)→ users。Firebase の ユーザー削除・Apple の トークン失効は アプリ側
meRoutes.delete("/me", async (c) => {
  const uid = c.get("uid");
  console.log(JSON.stringify({ r: "delete_account", uid }));
  await deletePrefix(c.env, `shots/${uid}/`);
  await deletePrefix(c.env, `avatars/${uid}/`);
  await deletePrefix(c.env, `covers/${uid}/`);                                // 段階96:写真から えらんだ カバー
  const db = c.env.DB;
  const run = (sql: string) => db.prepare(sql).bind(uid).run();
  await run("DELETE FROM tag_replies WHERE shot_id IN (SELECT id FROM shots WHERE owner_uid = ?1)");
  await run("DELETE FROM tag_replies WHERE from_uid = ?1");
  await run("DELETE FROM post_comments WHERE owner_uid = ?1 OR author_uid = ?1");     // 段階91
  await run("DELETE FROM post_stickers WHERE owner_uid = ?1 OR author_uid = ?1");
  await run("DELETE FROM post_decos WHERE owner_uid = ?1 OR author_uid = ?1").catch(() => {});      // 段階109(0021 の まえの DB でも 退会を 止めない)
  await run("DELETE FROM teasers WHERE owner_uid = ?1").catch(() => {});              // 段階95:予告(0018 の まえの DB でも 退会を 止めない)
  await run("DELETE FROM shots WHERE owner_uid = ?1");
  await run("DELETE FROM friendships WHERE uid_a = ?1 OR uid_b = ?1");
  await run("DELETE FROM friend_requests WHERE from_uid = ?1 OR to_uid = ?1");
  await run("DELETE FROM blocks WHERE blocker = ?1 OR blocked = ?1");
  await run("DELETE FROM mutes WHERE muter = ?1 OR muted = ?1");
  await run("DELETE FROM follows WHERE follower = ?1 OR followee = ?1");             // 公開垢の フォロー(両方向)
  await deleteDmImages(c.env, "sender_uid = ?1 OR receiver_uid = ?1", uid);           // 段階82:DM の 写真(送った ・ 受けた)
  await deletePrefix(c.env, `dm/${uid}/`);                                             // 行の ない 送りかけの 写真も
  await run("DELETE FROM messages WHERE sender_uid = ?1 OR receiver_uid = ?1");
  await deleteCards(c.env, ((await db.prepare("SELECT code FROM invites WHERE owner_uid = ?1").bind(uid).all<{ code: string }>()).results ?? []).map((r) => r.code));   // 招待の カード(R2)
  await run("DELETE FROM invites WHERE owner_uid = ?1");
  await run("DELETE FROM invite_uses WHERE uid = ?1");
  await run("DELETE FROM trip_invites WHERE owner_uid = ?1");
  await run("DELETE FROM trip_friend_invites WHERE from_uid = ?1 OR to_uid = ?1").catch(() => {});   // 段階80(0012 の まえの DB でも 退会を 止めない)
  await run("DELETE FROM devices WHERE uid = ?1");
  await run("DELETE FROM notif_prefs WHERE uid = ?1").catch(() => {});                // 0007 の まえの DB でも 退会を 止めない
  await run("DELETE FROM reports WHERE reporter_uid = ?1");
  await run("DELETE FROM support_messages WHERE uid = ?1");                            // 段階52:問い合わせ
  await run("DELETE FROM push_queue WHERE to_uid = ?1 OR from_uid = ?1");               // 段階52:夜に ためた 通知
  await run("DELETE FROM suggestion_dismissals WHERE uid = ?1 OR other = ?1").catch(() => {});   // おすすめを ×で 消した 記録(0011 の まえの DB でも 退会を 止めない)
  await run("DELETE FROM ck_links WHERE uid = ?1");
  await run("DELETE FROM ck_friend_claims WHERE uid = ?1");
  await run("DELETE FROM users WHERE uid = ?1");
  return new Response(null, { status: 204 });
});

// dev だけ:自分の 端末に APNs の テスト通知を 送って、結果(ok / gone / fail と APNs の 理由)を 返す。production では 404。
// 「dev の Worker から 実機に 通知が 本当に 届くか」を 先に たしかめる ための もの。
meRoutes.post("/dev/push-test", async (c) => {
  if (c.env.ENV !== "dev") return err(c, 404, "not_found");
  const rows = (await c.env.DB.prepare("SELECT token, env FROM devices WHERE uid = ?1").bind(c.get("uid")).all<{ token: string; env: string }>()).results ?? [];
  if (!rows.length) return c.json({ devices: 0, results: [] });
  const results = [];
  for (const d of rows) results.push(await sendPushDetailed(c.env, d, { title: "Lattag", body: "dev からの テスト通知です", kind: "test" }));
  return c.json({ devices: rows.length, results });
});
